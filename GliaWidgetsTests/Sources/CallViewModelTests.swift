@_spi(GliaWidgets) internal import GliaCoreSDK
import XCTest
@testable import GliaWidgets

// swiftlint:disable type_body_length
class CallViewModelTests: XCTestCase {
    var viewModel: CallViewModel!
    var call: Call!

    // swiftlint:disable function_body_length
    func test_setCallOnHoldPausesLocalVideoAndMutesLocalAudio() throws {
        var isVideoButtonEnabled: Bool = true
        var isMuteButtonEnabled: Bool = true
        var isLocalAudioStreamMuted: Bool = false
        var isLocalVideoStreamPaused: Bool = false

        call = .init(
            .video(direction: .twoWay),
            environment: .mock
        )

        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        viewModel.action = {
            switch $0 {
            case .setButtonEnabled(let button, let isEnabled):
                switch button {
                case .video:
                    isVideoButtonEnabled = isEnabled

                case .mute:
                    isMuteButtonEnabled = isEnabled

                default:
                    break
                }
            default:
                break
            }
        }

        let remoteAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let remoteVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let localAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: { isLocalAudioStreamMuted = true },
            unmuteFunc: { isLocalAudioStreamMuted = false },
            getIsMutedFunc: { isLocalAudioStreamMuted },
            setIsMutedFunc: { isLocalAudioStreamMuted = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: { isLocalVideoStreamPaused = true },
            resumeFunc: { isLocalVideoStreamPaused = false },
            stopFunc: {},
            getIsPausedFunc: { isLocalVideoStreamPaused },
            setIsPausedFunc: { isLocalVideoStreamPaused = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call.updateAudioStream(with: remoteAudioStream)
        call.updateVideoStream(with: remoteVideoStream)
        call.updateAudioStream(with: localAudioStream)
        call.updateVideoStream(with: localVideoStream)

        remoteVideoStream.onHold?(true)

        XCTAssertFalse(isVideoButtonEnabled)
        XCTAssertFalse(isMuteButtonEnabled)
        XCTAssertTrue(isLocalVideoStreamPaused)
        XCTAssertFalse(isLocalAudioStreamMuted)
    }

    func test_localVideoIsNotEnabledWhenUpgradingFromAudioToVideoWhileOnHold() throws {
        var isLocalVideoStreamPaused: Bool = false

        call = .init(
            .audio,
            environment: .mock
        )

        let interactor: Interactor = .mock()

        viewModel = .init(
            interactor: interactor,
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        let remoteVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: { isLocalVideoStreamPaused = true },
            resumeFunc: { isLocalVideoStreamPaused = false },
            stopFunc: {},
            getIsPausedFunc: { isLocalVideoStreamPaused },
            setIsPausedFunc: { isLocalVideoStreamPaused = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call.updateVideoStream(with: remoteVideoStream)
        call.updateVideoStream(with: localVideoStream)

        remoteVideoStream.onHold?(true)

        XCTAssertTrue(isLocalVideoStreamPaused)

        let offer = try CoreSdkClient.MediaUpgradeOffer(type: .video, direction: .twoWay)

        interactor.notify(.updateOffer(offer))

        XCTAssertTrue(isLocalVideoStreamPaused)
    }

    // swiftlint:disable function_body_length
    func test_toggleCallOnHoldRestoresPreviousLocalVideoAndAudioState() throws {
        var isLocalAudioStreamMuted: Bool = false
        var isLocalVideoStreamPaused: Bool = false

        call = .init(
            .video(direction: .twoWay),
            environment: .mock
        )

        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        let remoteAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let remoteVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let localAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: { isLocalAudioStreamMuted = true },
            unmuteFunc: { isLocalAudioStreamMuted = false },
            getIsMutedFunc: { isLocalAudioStreamMuted },
            setIsMutedFunc: { isLocalAudioStreamMuted = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: { isLocalVideoStreamPaused = true },
            resumeFunc: { isLocalVideoStreamPaused = false },
            stopFunc: {},
            getIsPausedFunc: { isLocalVideoStreamPaused },
            setIsPausedFunc: { isLocalVideoStreamPaused = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call.updateAudioStream(with: remoteAudioStream)
        call.updateVideoStream(with: remoteVideoStream)
        call.updateAudioStream(with: localAudioStream)
        call.updateVideoStream(with: localVideoStream)

        XCTAssertFalse(isLocalAudioStreamMuted)
        XCTAssertFalse(isLocalVideoStreamPaused)

        viewModel.event(.callButtonTapped(.mute))
        viewModel.event(.callButtonTapped(.video))

        XCTAssertTrue(isLocalAudioStreamMuted)
        XCTAssertTrue(isLocalVideoStreamPaused)

        remoteAudioStream.onHold?(true)
        remoteAudioStream.onHold?(false)

        XCTAssertTrue(isLocalAudioStreamMuted)
        XCTAssertTrue(isLocalVideoStreamPaused)
    }

    func test_engagementTransferringReleasesRemoteAndLocalVideoAndShowsConnectingState() throws {
        enum Calls { case showConnecting }
        var calls: [Calls] = []

        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        let interactor: Interactor = .mock(environment: interactorEnv)

        call = .init(
            .video(direction: .twoWay),
            environment: .mock
        )

        viewModel = .init(
            interactor: interactor,
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        viewModel.action = { action in
            switch action {
            case .connecting:
                calls.append(.showConnecting)

            case .setRemoteVideo(let video):
                XCTAssertNil(video)

            case .setLocalVideo(let video):
                XCTAssertNil(video)

            default:
                break
            }
        }

        interactor.notify(.engagementTransferring)

        XCTAssertEqual([.showConnecting], calls)
    }

    /// After a transfer the new call starts on the earpiece until Core puts the speaker back, so
    /// the button follows the route Core reports rather than the last tap.
    @MainActor
    func test_speakerButtonFollowsTheRouteCoreReportsAcrossATransfer() async {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        let interactor: Interactor = .mock(environment: interactorEnv)
        var route: CoreSdkClient.AudioOutputRoute = .receiver
        var speakerChoices: [Bool] = []
        var callEnv: Call.Environment = .mock
        callEnv.audioSession = .init(
            setSpeakerEnabled: { isEnabled in
                speakerChoices.append(isEnabled)
                route = isEnabled ? .speaker : .receiver
                return route
            },
            currentOutputRoute: { route }
        )
        let remoteAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )
        call = .init(.audio, environment: callEnv)
        viewModel = .init(
            interactor: interactor,
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .audio),
            replaceExistingEnqueueing: false
        )
        var speakerButtonState: CallViewModel.CallButtonState?
        viewModel.action = { action in
            if case .setButtonState(.speaker, state: let state) = action {
                speakerButtonState = state
            }
        }
        call.updateAudioStream(with: remoteAudioStream)
        await waitUntil { speakerButtonState == .inactive }

        viewModel.event(.callButtonTapped(.speaker))
        await waitUntil { speakerButtonState == .active }

        route = .receiver
        interactor.notify(.engagementTransferring)
        await waitUntil { speakerButtonState == .inactive }

        route = .speaker
        call.updateAudioStream(with: remoteAudioStream)
        await waitUntil { speakerButtonState == .active }

        viewModel.event(.callButtonTapped(.speaker))
        await waitUntil { speakerButtonState == .inactive }
        XCTAssertEqual(speakerChoices, [true, false])
    }

    // swiftlint:disable function_body_length
    func test_engagementTransferringReleasesStreams() throws {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        let interactor: Interactor = .mock(environment: interactorEnv)
        let remoteAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )
        let remoteVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )
        let localAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )
        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call = .init(
            .video(direction: .twoWay),
            environment: .mock
        )

        viewModel = .init(
            interactor: interactor,
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        call.updateVideoStream(with: localVideoStream)
        call.updateVideoStream(with: remoteVideoStream)
        call.updateAudioStream(with: localAudioStream)
        call.updateAudioStream(with: remoteAudioStream)

        XCTAssertEqual(call.state.value, .started)
        XCTAssertFalse(call.audio.stream.value.localStream == nil)
        XCTAssertFalse(call.audio.stream.value.remoteStream == nil)
        XCTAssertFalse(call.video.stream.value.localStream == nil)
        XCTAssertFalse(call.video.stream.value.remoteStream == nil)

        interactor.notify(.engagementTransferring)

        XCTAssertNil(call.video.stream.value.localStream)
        XCTAssertNil(call.video.stream.value.remoteStream)
        XCTAssertNil(call.audio.stream.value.localStream)
        XCTAssertNil(call.audio.stream.value.remoteStream)
    }

    func test_interactorEventUpdatesCallMediaState() throws {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        let interactor: Interactor = .mock(environment: interactorEnv)

        let offer = try CoreSdkClient.MediaUpgradeOffer(type: .audio, direction: .oneWay)

        call = .init(
            .video(direction: .twoWay),
            environment: .mock
        )

        viewModel = .init(
            interactor: interactor,
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        XCTAssertEqual(call.kind.value, .video(direction: .twoWay))

        interactor.notify(.updateOffer(offer))

        XCTAssertEqual(call.kind.value, .audio)
    }

    func test_startMethodDoesNotHandleInteractorStateEnded() async {
        let interactor: Interactor = .mock()
        interactor.state = .ended(.byOperator)
        let call: Call = .mock()
        let viewModel: CallViewModel = .mock(interactor: interactor, call: call)

        XCTAssertEqual(call.state.value, .none)
        await viewModel.start()

        XCTAssertEqual(call.state.value, .none)
    }
    func test_viewModelStartDoesNotInitiateEnqueuingWithStartActionAsEngagement() async {
        let viewModel: CallViewModel = .mock()
        await viewModel.start()

        XCTAssertEqual(viewModel.interactor.state, .none)
    }

    func test_liveObservationAlertPresentationInitiatedWhenInteractorStateIsEnqueuing() async throws {
        enum Call {
            case showLiveObservationAlert
        }
        var calls: [Call] = []
        let interactor: Interactor = .mock()
        let site: CoreSdkClient.Site = try .mock()

        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )
        viewModel.engagementAction = { action in
            switch action {
            case .showLiveObservationConfirmation:
                calls.append(.showLiveObservationAlert)
            default:
                XCTFail("Unexpected action: \(action)")
            }
        }
        interactor.state = .enqueueing(.audioCall)

        // Will be removed when async state observing is implemented
        await waitUntil {
            calls == [.showLiveObservationAlert]
        }
        XCTAssertEqual(calls, [.showLiveObservationAlert])
    }

    func test_liveObservationAllowTriggersEnqueue() async throws {
        var interactorEnv: Interactor.Environment = .mock
        interactorEnv.coreSdk.queueForEngagement = { _, _ in .mock }

        let interactor: Interactor = .mock(environment: interactorEnv)
        var alertConfig: GliaWidgets.LiveObservation.Confirmation?
        let site: CoreSdkClient.Site = try .mock()

        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )
        viewModel.engagementAction = { action in
            switch action {
            case let .showLiveObservationConfirmation(link, accepted, declined):
                alertConfig = .init(
                    link: link,
                    accepted: accepted,
                    declined: declined
                )
            default:
                XCTFail("Unexpected action \(action).")
            }
        }
        await viewModel.start()
        interactor.state = .enqueueing(.audioCall)

        // Will be removed when async state observing is implemented
        await waitUntil {
            alertConfig != nil
        }
        await alertConfig?.accepted()
        XCTAssertEqual(interactor.state, .enqueued(.mock, .audioCall))
    }

    func test_liveObservationDeclineTriggersNone() async throws {
        enum Call {
            case queueForEngagement
        }
        var calls: [Call] = []
        var interactorEnv: Interactor.Environment = .mock
        interactorEnv.coreSdk.queueForEngagement = { _, _ in
            calls.append(.queueForEngagement)
            return .mock
        }

        let interactor: Interactor = .mock(environment: interactorEnv)
        var alertConfig: GliaWidgets.LiveObservation.Confirmation?
        let site: CoreSdkClient.Site = try .mock()

        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )
        viewModel.engagementAction = { action in
            switch action {
            case let .showLiveObservationConfirmation(link, accepted, declined):
                alertConfig = .init(
                    link: link,
                    accepted: accepted,
                    declined: declined
                )
            default:
                XCTFail("Unexpected action \(action).")
            }
        }
        interactor.state = .enqueueing(.audioCall)

        // Will be removed when async state observing is implemented
        await waitUntil {
            alertConfig != nil
        }
        await alertConfig?.declined()

        XCTAssertEqual(interactor.state, .ended(.byVisitor))
        XCTAssertTrue(calls.isEmpty)
    }

    func test_proximityManagerStartsAndStops() async {
        enum Call: Equatable { case isIdleTimerDisabled(Bool), isProximityMonitoringEnabled(Bool) }
        var calls: [Call] = []
        var env = CallViewModel.Environment.failing()

        var cameraDeviceManager = CoreSdkClient.CameraDeviceManageableClient.failing
        cameraDeviceManager.cameraDevices = { [] }
        env.cameraDeviceManager = { cameraDeviceManager }
        var proximityManagerEnv = ProximityManager.Environment.failing
        proximityManagerEnv.gcd = .mock
        proximityManagerEnv.uiApplication.isIdleTimerDisabled = { value in
            calls.append(.isIdleTimerDisabled(value))
        }
        proximityManagerEnv.uiDevice.isProximityMonitoringEnabled = { value in
            calls.append(.isProximityMonitoringEnabled(value))
        }
        env.proximityManager = .init(environment: proximityManagerEnv)
        var viewModel: CallViewModel? = .init(
            interactor: .mock(),
            environment: env,
            call: .mock(),
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        await viewModel?.asyncEvent(.viewDidLoad)

        XCTAssertEqual(calls, [
            .isIdleTimerDisabled(true),
            .isProximityMonitoringEnabled(true)
        ])

        viewModel?.interactorEvent(.stateChanged(.ended(.byVisitor)))
        viewModel = nil

        let expectedCalls: [Call] = [
            .isIdleTimerDisabled(true),
            .isProximityMonitoringEnabled(true),
            .isIdleTimerDisabled(false),
            .isProximityMonitoringEnabled(false)
        ]

        await waitUntil {
            calls == expectedCalls
        }

        XCTAssertEqual(calls, expectedCalls)
    }

    func test_showLocalVideAssignsOnHoldCallbackThatWeaklyCapturesVideoStream() {
        var videoStreamable = CoreSdkClient.MockVideoStreamable.mock()
        weak var weakVideoStreamable = videoStreamable
        let sdk = CallViewModel.mock()
        sdk.callShowLocalVideoForTesting(videoStreamable)
        videoStreamable = .mock()
        XCTAssertNil(weakVideoStreamable)
    }

    func test_localVideoIsPausedWhenUpgradingFromAudioDuringOnHold() throws {
        var isLocalVideoStreamPaused: Bool = false

        call = .init(
            .audio,
            environment: .mock
        )

        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .audio),
            replaceExistingEnqueueing: false
        )

        let remoteAudioStream = CoreSdkClient.MockAudioStreamable.mock(
            muteFunc: {},
            unmuteFunc: {},
            getIsMutedFunc: { false },
            setIsMutedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let remoteVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { true },
            setIsRemoteFunc: { _ in }
        )

        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: { isLocalVideoStreamPaused = true },
            resumeFunc: { isLocalVideoStreamPaused = false },
            stopFunc: {},
            getIsPausedFunc: { isLocalVideoStreamPaused },
            setIsPausedFunc: { isLocalVideoStreamPaused = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call.updateAudioStream(with: remoteAudioStream)
        call.updateVideoStream(with: remoteVideoStream)
        call.updateVideoStream(with: localVideoStream)

        remoteAudioStream.onHold?(true)
        remoteVideoStream.onHold?(true)

        viewModel.interactorEvent(.updateOffer(try .init(type: .video, direction: .twoWay)))

        XCTAssertTrue(isLocalVideoStreamPaused)
    }

    func test_localVideoIsPresentImmediatelyAfterTwoWayVideoUpgrade() throws {
        var isLocalVideoStreamPaused: Bool = false

        call = .init(
            .audio,
            environment: .mock
        )

        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        let localVideoStream = CoreSdkClient.MockVideoStreamable.mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: {},
            pauseFunc: { isLocalVideoStreamPaused = true },
            resumeFunc: { isLocalVideoStreamPaused = false },
            stopFunc: {},
            getIsPausedFunc: { isLocalVideoStreamPaused },
            setIsPausedFunc: { isLocalVideoStreamPaused = $0 },
            getIsRemoteFunc: { false },
            setIsRemoteFunc: { _ in }
        )

        call.updateVideoStream(with: localVideoStream)
        viewModel.interactorEvent(.updateOffer(try .init(type: .video, direction: .twoWay)))

        XCTAssertFalse(isLocalVideoStreamPaused)
    }

    func test_viewWillAppearReattachesVideoStreamsAddedWhileCallScreenWasMinimized() {
        enum Attached: Equatable { case remoteVideo, localVideo }
        var attached: [Attached] = []
        var playedVideos: [String] = []

        call = .init(.video(direction: .twoWay), environment: .mock)
        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )

        call.updateVideoStream(with: Self.videoStream(isRemote: true) { playedVideos.append("remote") })
        call.updateVideoStream(with: Self.videoStream(isRemote: false) { playedVideos.append("local") })
        playedVideos.removeAll()

        viewModel.action = { action in
            switch action {
            case .setRemoteVideo(let streamView) where streamView != nil:
                attached.append(.remoteVideo)
            case .setLocalVideo(let streamView) where streamView != nil:
                attached.append(.localVideo)
            default:
                break
            }
        }
        viewModel.event(EngagementViewModel.Event.viewWillAppear)

        XCTAssertEqual(attached, [.remoteVideo, .localVideo])
        XCTAssertEqual(playedVideos, ["remote", "local"])
    }

    func test_viewWillAppearDoesNotReattachVideoStreamsAddedWhileCallScreenWasVisible() {
        var attachedVideosCount = 0

        call = .init(.video(direction: .twoWay), environment: .mock)
        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )
        viewModel.event(EngagementViewModel.Event.viewDidAppear)
        call.updateVideoStream(with: Self.videoStream(isRemote: true))
        call.updateVideoStream(with: Self.videoStream(isRemote: false))
        viewModel.event(EngagementViewModel.Event.viewDidDisappear)

        viewModel.action = { action in
            switch action {
            case .setRemoteVideo(let streamView) where streamView != nil,
                 .setLocalVideo(let streamView) where streamView != nil:
                attachedVideosCount += 1
            default:
                break
            }
        }
        viewModel.event(EngagementViewModel.Event.viewWillAppear)

        XCTAssertEqual(attachedVideosCount, 0)
    }

    func test_viewWillAppearWithoutVideoStreamsSendsNoVideoActions() {
        var videoActionsCount = 0

        call = .init(.audio, environment: .mock)
        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .audio),
            replaceExistingEnqueueing: false
        )
        viewModel.action = { action in
            switch action {
            case .setRemoteVideo, .setLocalVideo, .setCameraFlip:
                videoActionsCount += 1
            default:
                break
            }
        }

        viewModel.event(EngagementViewModel.Event.viewWillAppear)

        XCTAssertEqual(videoActionsCount, 0)
    }

    func test_startShowsConnectedStateWhenCallStartedBeforeViewLoaded() async {
        var isConnectedShown = false

        call = .init(.video(direction: .twoWay), environment: .mock)
        viewModel = .init(
            interactor: .mock(),
            environment: .mock,
            call: call,
            unreadMessages: .init(with: 0),
            startWith: .engagement(mediaType: .video),
            replaceExistingEnqueueing: false
        )
        call.updateVideoStream(with: Self.videoStream(isRemote: true))
        call.updateVideoStream(with: Self.videoStream(isRemote: false))
        XCTAssertEqual(call.state.value, .started)

        viewModel.action = { action in
            if case .connected = action {
                isConnectedShown = true
            }
        }
        await viewModel.start()

        XCTAssertTrue(isConnectedShown)
    }

    private static func videoStream(
        isRemote: Bool,
        onPlayVideo: @escaping () -> Void = {}
    ) -> CoreSdkClient.MockVideoStreamable {
        .mock(
            getStreamViewFunc: { .init() },
            playVideoFunc: onPlayVideo,
            pauseFunc: {},
            resumeFunc: {},
            stopFunc: {},
            getIsPausedFunc: { false },
            setIsPausedFunc: { _ in },
            getIsRemoteFunc: { isRemote },
            setIsRemoteFunc: { _ in }
        )
    }

    func test_setFlipCameraButtonVisibleWhenHasCameraDeviceManagerInvokesCallback() {
        var cameraDeviceManager = CoreSdkClient.CameraDeviceManageableClient.failing
        let frontCamera = CoreSdkClient.CameraDevice(
            mockName: "FrontCameraMock",
            mockFacing: .front
        )
        let backCamera = CoreSdkClient.CameraDevice(
            mockName: "BackCameraMock",
            mockFacing: .back
        )

        cameraDeviceManager.cameraDevices = {
            [frontCamera, backCamera]
        }

        cameraDeviceManager.currentCameraDevice = { backCamera }

        enum Call {
            case callback
        }

        var calls: [Call] = []

        CallViewModel.setFlipCameraButtonVisible(
            true,
            getCameraDeviceManager: { cameraDeviceManager },
            log: .failing,
            flipCameraButtonStyle: .nop,
            openTelemetry: .mock(configuration: .init(domain: "")),
            callback: { _ in
                calls.append(.callback)
            }
        )

        XCTAssertEqual(calls, [.callback])
    }

    func test_setFlipCameraButtonVisibleReceivesExpectedAccessibilityForCurrentDevice() {
        var cameraDeviceManager = CoreSdkClient.CameraDeviceManageableClient.failing
        let frontCamera = CoreSdkClient.CameraDevice(
            mockName: "FrontCameraMock",
            mockFacing: .front
        )
        let backCamera = CoreSdkClient.CameraDevice(
            mockName: "BackCameraMock",
            mockFacing: .back
        )

        cameraDeviceManager.cameraDevices = {
            [frontCamera, backCamera]
        }

        var style = FlipCameraButtonStyle.mock
        style.accessibility.switchToBackCameraAccessibilityLabel = "backCamaraLabel"
        style.accessibility.switchToBackCameraAccessibilityHint = "backCameraHint"
        style.accessibility.switchToFrontCameraAccessibilityLabel = "frontCameraLabel"
        style.accessibility.switchToFrontCameraAccessibilityHint = "frontCameraHint"

        cameraDeviceManager.currentCameraDevice = { backCamera }

        var accessibilities: [FlipCameraButton.Props.Accessibility] = []

        CallViewModel.setFlipCameraButtonVisible(
            true,
            getCameraDeviceManager: { cameraDeviceManager },
            log: .failing,
            flipCameraButtonStyle: style,
            openTelemetry: .mock(configuration: .init(domain: "")),
            callback: {
                if let accessibility = $0?.accessibility {
                    accessibilities.append(accessibility)
                }
            }
        )

        let backCameraExpectedAccessibility = FlipCameraButton.Props.Accessibility(
            accessibilityLabel: style.accessibility.switchToFrontCameraAccessibilityLabel,
            accessibilityHint: style.accessibility.switchToFrontCameraAccessibilityHint
        )

        cameraDeviceManager.currentCameraDevice = { frontCamera }

        CallViewModel.setFlipCameraButtonVisible(
            true,
            getCameraDeviceManager: { cameraDeviceManager },
            log: .failing,
            flipCameraButtonStyle: style,
            openTelemetry: .mock(configuration: .init(domain: "")),
            callback: {
                if let accessibility = $0?.accessibility {
                    accessibilities.append(accessibility)
                }
            }
        )

        let frontCameraExpectedAccessibility = FlipCameraButton.Props.Accessibility(
            accessibilityLabel: style.accessibility.switchToBackCameraAccessibilityLabel,
            accessibilityHint: style.accessibility.switchToBackCameraAccessibilityHint
        )

        XCTAssertEqual(accessibilities, [backCameraExpectedAccessibility, frontCameraExpectedAccessibility])
    }

    func test_setFlipCameraButtonVisibleGivenVisibleParamAsFalseReceivesNil() {
        var cameraDeviceManager = CoreSdkClient.CameraDeviceManageableClient.failing
        let frontCamera = CoreSdkClient.CameraDevice(
            mockName: "FrontCameraMock",
            mockFacing: .front
        )
        let backCamera = CoreSdkClient.CameraDevice(
            mockName: "BackCameraMock",
            mockFacing: .back
        )

        cameraDeviceManager.cameraDevices = {
            [frontCamera, backCamera]
        }

        var style = FlipCameraButtonStyle.mock
        style.accessibility.switchToBackCameraAccessibilityLabel = "backCamaraLabel"
        style.accessibility.switchToBackCameraAccessibilityHint = "backCameraHint"
        style.accessibility.switchToFrontCameraAccessibilityLabel = "frontCameraLabel"
        style.accessibility.switchToFrontCameraAccessibilityHint = "frontCameraHint"

        cameraDeviceManager.currentCameraDevice = { backCamera }

        var receivedAccessibilitiesWithCallbacks: [VideoStreamView.FlipCameraAccLabelWithTap?] = []

        CallViewModel.setFlipCameraButtonVisible(
            false,
            getCameraDeviceManager: { cameraDeviceManager },
            log: .failing,
            flipCameraButtonStyle: style,
            openTelemetry: .mock(configuration: .init(domain: "")),
            callback: {
                receivedAccessibilitiesWithCallbacks.append($0)
            }
        )

        XCTAssertEqual(receivedAccessibilitiesWithCallbacks[0]?.tapCallback, nil)
        XCTAssertEqual(receivedAccessibilitiesWithCallbacks[0]?.accessibility, nil)
    }

    func test_setFlipCameraButtonVisibleGivenThrowingGetCameraDeviceManagerLogsWarning() {
        _ = CoreSdkClient.CameraDeviceManageableClient.failing
        let style = FlipCameraButtonStyle.mock
        var receivedAccessibilitiesWithCallbacks: [VideoStreamView.FlipCameraAccLabelWithTap?] = []

        var warnings: [String] = []

        var log = CoreSdkClient.Logger.failing
        log.warningClosure = { warning, _, _, _ in
            warnings.append("\(warning)")
        }

        CallViewModel.setFlipCameraButtonVisible(
            false,
            getCameraDeviceManager: { throw CoreSdkClient.CameraDevice.Error.cameraIsNotAccessibleOnStream },
            log: log,
            flipCameraButtonStyle: style,
            openTelemetry: .mock(configuration: .init(domain: "")),
            callback: {
                receivedAccessibilitiesWithCallbacks.append($0)
            }
        )

        XCTAssertEqual(receivedAccessibilitiesWithCallbacks[0]?.tapCallback, nil)
        XCTAssertEqual(receivedAccessibilitiesWithCallbacks[0]?.accessibility, nil)
        XCTAssertEqual(warnings, ["Unable to access camera device manager: 'cameraIsNotAccessibleOnStream'."])
    }

    @MainActor
    func test_endSessionDoesNotFinishWhenEndingEngagementFails() async {
        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.endEngagement = {
            throw CoreSdkClient.GliaCoreError.mock()
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .engaged(.mock())
        viewModel = .mock(interactor: interactor)
        var isFinished = false
        viewModel.engagementDelegate = { event in
            if case .finished = event {
                isFinished = true
            }
        }

        await viewModel.endSession()

        XCTAssertFalse(isFinished)
    }

    @MainActor
    func test_endSessionFinishesWhenEndingEngagementSucceeds() async {
        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.endEngagement = { true }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .engaged(.mock())
        viewModel = .mock(interactor: interactor)
        var isFinished = false
        viewModel.engagementDelegate = { event in
            if case .finished = event {
                isFinished = true
            }
        }

        await viewModel.endSession()

        XCTAssertTrue(isFinished)
    }

    @MainActor
    func test_dismissingErrorAlertWhileEnqueueingEndsQueueingAndFinishes() async {
        let interactor = Interactor.mock()
        interactor.state = .enqueueing(.audioCall)
        viewModel = .mock(interactor: interactor)
        var errorAlertDismissed: (@MainActor () async -> Void)?
        viewModel.engagementAction = { action in
            if case let .showAlert(.error(_, dismissed)) = action {
                errorAlertDismissed = dismissed
            }
        }
        var isFinished = false
        viewModel.engagementDelegate = { event in
            if case .finished = event {
                isFinished = true
            }
        }

        viewModel.interactorEvent(.error(.mock()))
        await errorAlertDismissed?()

        XCTAssertEqual(interactor.state, .ended(.byVisitor))
        XCTAssertTrue(isFinished)
    }

    @MainActor
    func test_dismissingErrorAlertWhileEngagedFinishesWithoutEndingEngagement() async {
        var interactorEnv = Interactor.Environment.mock
        var isEndEngagementCalled = false
        interactorEnv.coreSdk.endEngagement = {
            isEndEngagementCalled = true
            return true
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        let engagedOperator: CoreSdkClient.Operator = .mock()
        interactor.state = .engaged(engagedOperator)
        viewModel = .mock(interactor: interactor)
        var errorAlertDismissed: (@MainActor () async -> Void)?
        viewModel.engagementAction = { action in
            if case let .showAlert(.error(_, dismissed)) = action {
                errorAlertDismissed = dismissed
            }
        }
        var isFinished = false
        viewModel.engagementDelegate = { event in
            if case .finished = event {
                isFinished = true
            }
        }

        viewModel.interactorEvent(.error(.mock()))
        await errorAlertDismissed?()

        XCTAssertEqual(interactor.state, .engaged(engagedOperator))
        XCTAssertFalse(isEndEngagementCalled)
        XCTAssertTrue(isFinished)
    }

    func test_deniedMicrophoneShowsMicrophoneSettingsAlert() {
        let error = CoreSdkClient.SalemoveError(reason: "denied", error: CoreSdkClient.MediaError.permissionDenied)

        XCTAssertEqual(shownAlert(for: .audioStreamError(error)), .microphoneSettings())
    }

    func test_otherAudioErrorShowsErrorAlert() {
        let error = CoreSdkClient.SalemoveError(reason: "unexpected status code: 403", error: CoreSdkClient.GeneralError.internalError)

        XCTAssertEqual(shownAlert(for: .audioStreamError(error)), .error(error: error))
    }

    func test_deniedCameraShowsCameraSettingsAlert() {
        let error = CoreSdkClient.SalemoveError(reason: "denied", error: CoreSdkClient.MediaError.permissionDenied)

        XCTAssertEqual(shownAlert(for: .videoStreamError(error)), .cameraSettings())
    }

    func test_otherVideoErrorShowsErrorAlert() {
        let error = CoreSdkClient.SalemoveError(reason: "network", error: CoreSdkClient.GeneralError.networkError)

        XCTAssertEqual(shownAlert(for: .videoStreamError(error)), .error(error: error))
    }
}

private extension CallViewModelTests {
    func shownAlert(for event: InteractorEvent) -> AlertInputType? {
        let viewModel: CallViewModel = .mock()
        var alert: AlertInputType?
        viewModel.engagementAction = { action in
            if case let .showAlert(input) = action {
                alert = input
            }
        }

        viewModel.interactorEvent(event)

        return alert
    }
}
