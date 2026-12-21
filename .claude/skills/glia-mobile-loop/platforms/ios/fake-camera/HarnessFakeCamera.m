// Fake camera for the harness simulator. Not part of the app or the SDKs: device-prepare builds this
// file into a dylib and injects it at launch with DYLD_INSERT_LIBRARIES (simulator only).
//
// Core SDK compiles the camera capturer out on simulator builds: it creates an RTCVideoSource and a
// track and never feeds them. This library hooks -[RTCPeerConnectionFactory videoSource] and feeds
// every source created from Core's camera provider with generated frames (a moving bar and a frame
// counter), so the visitor preview shows a picture and real frames reach the operator.
// WebRTC is reached through the Objective-C runtime only; nothing here links against it.

#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>

static const int32_t kWidth = 480;
static const int32_t kHeight = 640;
static const int64_t kFramesPerSecond = 15;

static os_log_t HarnessLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("com.glia.harness", "fake-camera"); });
    return log;
}

// Selectors of the WebRTC classes used below, declared so the compiler knows their signatures.
@protocol HarnessWebRTCShapes
- (instancetype)initWithDelegate:(id)delegate;
- (instancetype)initWithPixelBuffer:(CVPixelBufferRef)pixelBuffer;
- (instancetype)initWithBuffer:(id)buffer rotation:(NSInteger)rotation timeStampNs:(int64_t)timeStampNs;
- (void)capturer:(id)capturer didCaptureVideoFrame:(id)frame;
@end

@interface HarnessFrameFeeder : NSObject
- (instancetype)initWithSource:(id)source;
- (BOOL)ownsCapturer:(id)capturer;
@end

@implementation HarnessFrameFeeder {
    __weak id _source;
    id _capturer;
    dispatch_source_t _timer;
    CVPixelBufferPoolRef _pool;
    int64_t _frameIndex;
}

- (instancetype)initWithSource:(id)source {
    self = [super init];
    if (!self) { return nil; }
    _source = source;
    _capturer = [(id<HarnessWebRTCShapes>)[NSClassFromString(@"RTCVideoCapturer") alloc] initWithDelegate:source];

    NSDictionary *attributes = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferWidthKey: @(kWidth),
        (id)kCVPixelBufferHeightKey: @(kHeight),
        (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
        (id)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES,
    };
    CVPixelBufferPoolCreate(kCFAllocatorDefault, NULL, (__bridge CFDictionaryRef)attributes, &_pool);

    dispatch_queue_t queue = dispatch_queue_create("com.glia.harness.fake-camera", DISPATCH_QUEUE_SERIAL);
    _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
    dispatch_source_set_timer(_timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / kFramesPerSecond, NSEC_PER_MSEC);
    __weak HarnessFrameFeeder *weakSelf = self;
    dispatch_source_set_event_handler(_timer, ^{ [weakSelf sendFrame]; });
    dispatch_resume(_timer);
    return self;
}

- (BOOL)ownsCapturer:(id)capturer {
    return capturer == _capturer;
}

- (void)dealloc {
    if (_timer) { dispatch_source_cancel(_timer); }
    if (_pool) { CVPixelBufferPoolRelease(_pool); }
}

- (void)sendFrame {
    id source = _source;
    if (!source || !_pool) { return; }

    CVPixelBufferRef pixelBuffer = NULL;
    if (CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, _pool, &pixelBuffer) != kCVReturnSuccess) { return; }
    [self drawFrame:_frameIndex into:pixelBuffer];

    id buffer = [(id<HarnessWebRTCShapes>)[NSClassFromString(@"RTCCVPixelBuffer") alloc] initWithPixelBuffer:pixelBuffer];
    int64_t timeStampNs = (int64_t)(CACurrentMediaTime() * NSEC_PER_SEC);
    id frame = [(id<HarnessWebRTCShapes>)[NSClassFromString(@"RTCVideoFrame") alloc] initWithBuffer:buffer
                                                                                         rotation:0
                                                                                      timeStampNs:timeStampNs];
    CVPixelBufferRelease(pixelBuffer);
    [(id<HarnessWebRTCShapes>)source capturer:_capturer didCaptureVideoFrame:frame];
    _frameIndex += 1;
}

- (void)drawFrame:(int64_t)index into:(CVPixelBufferRef)pixelBuffer {
    CVPixelBufferLockBaseAddress(pixelBuffer, 0);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        CVPixelBufferGetBaseAddress(pixelBuffer), kWidth, kHeight, 8, CVPixelBufferGetBytesPerRow(pixelBuffer),
        colorSpace, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(colorSpace);
    if (context) {
        CGContextSetRGBFillColor(context, 0.05, 0.35, 0.75, 1);
        CGContextFillRect(context, CGRectMake(0, 0, kWidth, kHeight));

        CGFloat barY = (CGFloat)((index * 8) % kHeight);
        CGContextSetRGBFillColor(context, 1, 0.8, 0.1, 1);
        CGContextFillRect(context, CGRectMake(0, barY, kWidth, 40));

        // UIKit text drawing expects a top-left origin.
        CGContextTranslateCTM(context, 0, kHeight);
        CGContextScaleCTM(context, 1, -1);
        UIGraphicsPushContext(context);
        NSDictionary *attributes = @{
            NSFontAttributeName: [UIFont boldSystemFontOfSize:44],
            NSForegroundColorAttributeName: UIColor.whiteColor,
        };
        [@"HARNESS CAMERA" drawAtPoint:CGPointMake(40, 240) withAttributes:attributes];
        NSString *counter = [NSString stringWithFormat:@"frame %lld", index];
        [counter drawAtPoint:CGPointMake(40, 310) withAttributes:attributes];
        UIGraphicsPopContext();
        CGContextRelease(context);
    }
    CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);
}

@end

static id (*originalVideoSource)(id, SEL);
static id (*originalCapturerInit)(id, SEL);
static void (*originalDidCapture)(id, SEL, id, id);
static char kFeederKey;
static char kRealCapturerKey;
static NSString *const kPendingSourceKey = @"com.glia.harness.fake-camera.pending-source";
static NSString *const kPendingTimeKey = @"com.glia.harness.fake-camera.pending-time";
static NSString *const kOwnCapturerKey = @"com.glia.harness.fake-camera.own-capturer";

// Screen sharing and live observation create their sources through the same factory method, and
// they must stay untouched. Core's symbols are stripped, so the caller cannot be told from the call
// stack. What differs: Core's screen provider creates a plain RTCVideoCapturer right after asking
// for the source, on the same thread, while its simulator camera path never creates a capturer.
// So a new source is only marked here, and gets a feeder a moment later if no capturer followed.
static id HarnessVideoSource(id self, SEL _cmd) {
    id source = originalVideoSource(self, _cmd);
    if (!source) { return source; }

    NSThread.currentThread.threadDictionary[kPendingSourceKey] = [NSValue valueWithNonretainedObject:source];
    NSThread.currentThread.threadDictionary[kPendingTimeKey] = @(CACurrentMediaTime());
    __weak id weakSource = source;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        id pending = weakSource;
        if (!pending || objc_getAssociatedObject(pending, &kRealCapturerKey)) { return; }
        HarnessFrameFeeder *feeder;
        NSThread.currentThread.threadDictionary[kOwnCapturerKey] = @YES;
        feeder = [[HarnessFrameFeeder alloc] initWithSource:pending];
        [NSThread.currentThread.threadDictionary removeObjectForKey:kOwnCapturerKey];
        objc_setAssociatedObject(pending, &kFeederKey, feeder, OBJC_ASSOCIATION_RETAIN);
        os_log(HarnessLog(), "feeding generated frames into a camera video source");
    });
    return source;
}

static id HarnessCapturerInit(id self, SEL _cmd) {
    NSMutableDictionary *thread = NSThread.currentThread.threadDictionary;
    NSValue *pending = thread[kPendingSourceKey];
    // Only a capturer created right after the source belongs to it.
    BOOL recent = CACurrentMediaTime() - [thread[kPendingTimeKey] doubleValue] < 0.05;
    if (pending && recent && !thread[kOwnCapturerKey]) {
        objc_setAssociatedObject(pending.nonretainedObjectValue, &kRealCapturerKey, @YES, OBJC_ASSOCIATION_RETAIN);
        [thread removeObjectForKey:kPendingSourceKey];
        os_log(HarnessLog(), "left a video source alone: it has a real capturer (screen sharing)");
    }
    return originalCapturerInit(self, _cmd);
}

// Safety net: a source that receives frames from anyone else stops getting generated ones.
static void HarnessDidCapture(id self, SEL _cmd, id capturer, id frame) {
    HarnessFrameFeeder *feeder = objc_getAssociatedObject(self, &kFeederKey);
    if (feeder && ![feeder ownsCapturer:capturer]) {
        objc_setAssociatedObject(self, &kRealCapturerKey, @YES, OBJC_ASSOCIATION_RETAIN);
        objc_setAssociatedObject(self, &kFeederKey, nil, OBJC_ASSOCIATION_RETAIN);
        os_log(HarnessLog(), "stopped generated frames: the source receives real ones");
    }
    originalDidCapture(self, _cmd, capturer, frame);
}

// class_replaceMethod adds the method when the class only inherits it, so a superclass is never patched.
static IMP Hook(Class cls, SEL selector, IMP replacement) {
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) { return NULL; }
    IMP original = method_getImplementation(method);
    class_replaceMethod(cls, selector, replacement, method_getTypeEncoding(method));
    return original;
}

static BOOL InstallHook(void) {
    Class factory = NSClassFromString(@"RTCPeerConnectionFactory");
    Class capturer = NSClassFromString(@"RTCVideoCapturer");
    Class source = NSClassFromString(@"RTCVideoSource");
    if (!factory || !capturer || !source) { return NO; }
    if (![factory instancesRespondToSelector:NSSelectorFromString(@"videoSource")]) { return NO; }

    originalCapturerInit = (id (*)(id, SEL))Hook(capturer, @selector(init), (IMP)HarnessCapturerInit);
    originalDidCapture = (void (*)(id, SEL, id, id))Hook(source, @selector(capturer:didCaptureVideoFrame:), (IMP)HarnessDidCapture);
    originalVideoSource = (id (*)(id, SEL))Hook(factory, NSSelectorFromString(@"videoSource"), (IMP)HarnessVideoSource);
    if (!originalCapturerInit || !originalDidCapture || !originalVideoSource) { return NO; }
    os_log(HarnessLog(), "installed: RTCPeerConnectionFactory.videoSource is hooked");
    return YES;
}

__attribute__((constructor)) static void HarnessFakeCameraLoad(void) {
    if (InstallHook()) { return; }
    // WebRTC was not loaded yet when this library was initialised; try again once the app is up.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!InstallHook()) {
            os_log_error(HarnessLog(), "not installed: the WebRTC classes to hook were not found");
        }
    });
}
