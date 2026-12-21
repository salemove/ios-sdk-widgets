// Harness network log: a diagnostic aid, injected into the test app only on request.
//
// Logs one line per finished HTTP request: method, host and path (no query), status code and
// duration. For a response with status 400 or above it also logs the first 600 characters of the
// response body. Request headers, request bodies and query strings are never logged, so tokens
// stay out of the log. WebSockets are not touched.
//
// How: every URLSessionConfiguration gets HarnessNetLogProtocol put first in its protocol
// classes. The protocol re-sends the request through its own plain session and passes the
// answer back unchanged. Nothing in the app or the SDKs is modified.
//
// Read with: xcrun simctl spawn <udid> log show --last 5m \
//   --predicate 'subsystem == "com.glia.harness" AND category == "net"'

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <os/log.h>

static NSString *const kHandledKey = @"HarnessNetLogHandled";

static os_log_t HarnessNetLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("com.glia.harness", "net"); });
    return log;
}

@interface HarnessNetLogProtocol : NSURLProtocol <NSURLSessionDataDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDataTask *task;
@property (nonatomic, strong) NSMutableData *body;
@property (nonatomic, strong) NSDate *started;
@end

@implementation HarnessNetLogProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    NSString *scheme = request.URL.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) { return NO; }
    return [NSURLProtocol propertyForKey:kHandledKey inRequest:request] == nil;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }

- (void)startLoading {
    NSMutableURLRequest *request = [self.request mutableCopy];
    [NSURLProtocol setProperty:@YES forKey:kHandledKey inRequest:request];
    // A request handed to a protocol carries its body as a stream; read it back into data.
    if (request.HTTPBody == nil && request.HTTPBodyStream != nil) {
        NSInputStream *stream = request.HTTPBodyStream;
        NSMutableData *data = [NSMutableData data];
        [stream open];
        uint8_t buffer[4096];
        NSInteger read;
        while ((read = [stream read:buffer maxLength:sizeof(buffer)]) > 0) {
            [data appendBytes:buffer length:(NSUInteger)read];
        }
        [stream close];
        request.HTTPBodyStream = nil;
        request.HTTPBody = data;
    }
    self.body = [NSMutableData data];
    self.started = [NSDate date];
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    self.session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:nil];
    self.task = [self.session dataTaskWithRequest:request];
    [self.task resume];
}

- (void)stopLoading {
    [self.task cancel];
    [self.session invalidateAndCancel];
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (self.body.length < 4096) { [self.body appendData:data]; }
    [self.client URLProtocol:self didLoadData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(request);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    NSURL *url = self.request.URL;
    NSString *where = [NSString stringWithFormat:@"%@ %@%@", self.request.HTTPMethod ?: @"GET", url.host ?: @"", url.path ?: @""];
    int milliseconds = (int)(-[self.started timeIntervalSinceNow] * 1000);
    if (error != nil) {
        os_log(HarnessNetLog(), "%{public}@ -> error %{public}@ %ld (%d ms)", where, error.domain, (long)error.code, milliseconds);
        [self.client URLProtocol:self didFailWithError:error];
    } else {
        NSInteger status = [task.response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)task.response).statusCode : 0;
        if (status >= 400) {
            NSString *text = [[NSString alloc] initWithData:self.body encoding:NSUTF8StringEncoding] ?: @"<not text>";
            if (text.length > 600) { text = [text substringToIndex:600]; }
            os_log(HarnessNetLog(), "%{public}@ -> %ld (%d ms) body: %{public}@", where, (long)status, milliseconds, text);
        } else {
            os_log(HarnessNetLog(), "%{public}@ -> %ld (%d ms)", where, (long)status, milliseconds);
        }
        [self.client URLProtocolDidFinishLoading:self];
    }
    [self.session finishTasksAndInvalidate];
}

@end

static IMP gOriginalProtocolClasses;

static NSArray *HarnessProtocolClassesGetter(id self, SEL _cmd) {
    NSArray *original = ((NSArray *(*)(id, SEL))gOriginalProtocolClasses)(self, _cmd) ?: @[];
    if ([original containsObject:HarnessNetLogProtocol.class]) { return original; }
    return [@[HarnessNetLogProtocol.class] arrayByAddingObjectsFromArray:original];
}

__attribute__((constructor)) static void HarnessNetLogLoad(void) {
    [NSURLProtocol registerClass:HarnessNetLogProtocol.class];
    Class configuration = NSClassFromString(@"__NSCFURLSessionConfiguration") ?: NSURLSessionConfiguration.class;
    Method method = class_getInstanceMethod(configuration, @selector(protocolClasses));
    if (method != NULL) {
        gOriginalProtocolClasses = method_setImplementation(method, (IMP)HarnessProtocolClassesGetter);
        os_log(HarnessNetLog(), "installed: HTTP requests are logged");
    } else {
        os_log(HarnessNetLog(), "NOT installed: protocolClasses getter not found");
    }
}
