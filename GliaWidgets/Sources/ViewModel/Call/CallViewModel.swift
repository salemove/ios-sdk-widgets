@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation
import UIKit

class CallViewModel: EngagementViewModel, ViewModel {
    var action: ((Action) -> Void)?
    var delegate: ((DelegateEvent) -> Void)?

    private let call: Call
    private let startWith: StartAction
    private let durationCounter: CallDurationCounter
    private let unreadMessages: ObservableValue<Int>
    private var hasVideoChangedWhileViewInactive = false

    /// Speaker button state used for logging.
    private(set) var loggedSpeakerButtonOnState: Bool = false {
        didSet {
            guard loggedSpeakerButtonOnState != oldValue else { return }
            environment.log.prefixed(Self.self).info(
                "Speaker value changed to \(loggedSpeakerButtonOnState)",
                function: "\(\CallViewModel.loggedSpeakerButtonOnState)"
            )
        }
    }

    init(
        interactor: Interactor,
        environment: EngagementViewModel.Environment,
        call: Call,
        unreadMessages: ObservableValue<Int>,
        startWith: StartAction,
        replaceExistingEnqueueing: Bool
    ) {
        self.call = call
        self.startWith = startWith
        self.durationCounter = CallDurationCounter(environment: .create(with: environment))
        self.unreadMessages = unreadMessages
        super.init(
            interactor: interactor,
            replaceExistingEnqueueing: replaceExistingEnqueueing,
            environment: environment
        )
        unreadMessages.addObserver(self) { [weak self] unreadCount, _ in
            self?.action?(.setButtonBadge(.chat, itemCount: unreadCount))
        }
        self.call.kind.addObserver(self) { [weak self] kind, _ in
            self?.onKindChanged(kind)
        }
        self.call.state.addObserver(self) { [weak self] state, _ in
            self?.onStateChanged(state)
        }
        self.call.video.stream.addObserver(self) { [weak self] video, _ in
            self?.onVideoChanged(video)
        }
        self.call.audio.stream.addObserver(self) { [weak self] audio, _ in
            self?.onAudioChanged(audio)
        }
        self.call.isSpeakerOn.addObserver(self) { [weak self] _, _ in
            self?.updateSpeakerButton()
        }
        self.call.duration.addObserver(self) { [weak self] duration, _ in
            self?.onDurationChanged(duration)
        }
        self.call.isVisitorOnHold.addObserver(self) { [weak self] isOnHold, oldValue in
            guard isOnHold != oldValue else { return }

            self?.setVisitorOnHold(isOnHold)
        }
        isViewActive.addObserver(self) { [weak self] isViewActive, _ in
            if isViewActive {
                self?.environment.openTelemetry.logger.i(.callScreenShown)
            } else {
                self?.environment.openTelemetry.logger.i(.callScreenClosed)
            }
        }
    }

    deinit {
        environment.proximityManager.stop()
    }

    func asyncEvent(_ event: AsyncEvent) async {
        switch event {
        case .viewDidLoad:
            await start()
        }
    }

    func event(_ event: Event) {
        switch event {
        case .callButtonTapped(let button):
            callButtonTapped(button)
        }
    }

    @MainActor
    override func start() async {
        await super.start()

        subscribeOnNetworkReachabilityChanges()
        subscribeOnCallQualityChanges()

        environment.proximityManager.start()
        update(for: call.kind.value)

        // In the case when SDK is configured once and then
        // visitor has several Audio/Video engagements in a raw,
        // after ending each of them, `interactor.state` has `.ended` value,
        // which causes calling `call.end()` on the start of the next
        // Audio/Video engagement. That `call.end()` breaks the flow and SDK does not
        // handle `connected` state properly. So we need to skip handling `.ended` state
        // on the start of a new engagement.
        let stateOnStart = interactor.state
        switch stateOnStart {
        case .ended:
            break
        default:
            update(for: stateOnStart)
        }

        // The call can start while the Call screen is minimized and its view is not loaded yet;
        // the `.started` transition then happened with no view to update.
        if call.state.value == .started {
            showConnected()
        }

        switch startWith {
        case .engagement:
            break
        case .call(offer: let offer, answer: let answer):
            call.upgrade(to: offer)
            showConnecting()
            answer(true, nil)
        }

        await updateFollowUp(for: stateOnStart)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        guard hasVideoChangedWhileViewInactive else { return }
        hasVideoChangedWhileViewInactive = false
        reattachVideoStreams()
    }

    override func update(for state: InteractorState) {
        super.update(for: state)

        switch state {
        case .enqueueing:
            action?(.queue)
        case .engaged:
            showConnecting()
        case .ended:
            call.end()
        default:
            break
        }
    }

    @MainActor
    override func updateFollowUp(for state: InteractorState) async {
        await super.updateFollowUp(for: state)
        guard case .engaged = state else { return }
        await showSnackBarIfNeeded()
    }

    private func setVisitorOnHold(_ isOnHold: Bool) {
        if isOnHold {
            call.video.stream.value.localStream?.pause()
            action?(.setButtonState(.mute, state: .active))
        } else {
            if !call.hasVisitorMutedAudio {
                call.audio.stream.value.localStream?.unmute()
                action?(.setButtonState(.mute, state: .inactive))
            } else {
                action?(.setButtonState(.mute, state: .active))
            }

            if !call.hasVisitorTurnedOffVideo {
                call.video.stream.value.localStream?.resume()
                action?(.setButtonState(.video, state: .active))
            } else {
                action?(.setButtonState(.video, state: .inactive))
            }
        }

        action?(.setButtonEnabled(.mute, enabled: !isOnHold))
        action?(.setButtonEnabled(.video, enabled: !isOnHold))
        action?(.setVisitorOnHold(isOnHold: isOnHold))

        delegate?(.visitorOnHoldUpdated(isOnHold: isOnHold))
    }

    private func update(for callKind: CallKind) {
        switch callKind {
        case .audio:
            action?(.setTitle(Localization.Engagement.Audio.title))
            action?(.setTopTextHidden(true))
        case .video(let direction):
            switch direction {
            case .oneWay:
                action?(.setTopTextHidden(false))

            default:
                action?(.setTopTextHidden(true))
            }

            action?(.setTitle(Localization.Engagement.Video.title))
        }
        updateButtons()
    }

    private func showConnecting() {
        action?(
            .connecting(
                name: interactor.engagedOperator?.firstName,
                imageUrl: interactor.engagedOperator?.picture?.url
            )
        )

        switch call.kind.value {
        case .audio:
            action?(.setTopTextHidden(true))

        case .video(let direction):
            switch direction {
            case .oneWay:
                action?(.setTopTextHidden(false))

            default:
                action?(.setTopTextHidden(true))
            }
        }
    }

    private func showConnected() {
        action?(
            .connected(
                name: interactor.engagedOperator?.firstName,
                imageUrl: interactor.engagedOperator?.picture?.url
            )
        )

        action?(.setTopTextHidden(true))
        action?(.setBottomTextHidden(true))

        switch call.kind.value {
        case .video(let direction):
            switch direction {
            case .twoWay:
                call.video.stream.value.localStream.map {
                    showLocalVideo(with: $0)
                }

            default:
                break
            }

        case .audio:
            break
        }
    }

    @MainActor
    func showSnackBarIfNeeded() async {
        do {
            let site = try await environment.fetchSiteConfigurations()
            guard site.mobileObservationEnabled == true else { return }
            guard site.mobileObservationIndicationEnabled == true else { return }
            let style = self.environment.viewFactory.theme.call.snackBar
            self.engagementAction?(.showSnackBarView(dismissTiming: .default, style: style))
        } catch {}
    }

    override func interactorEvent(_ event: InteractorEvent) {
        super.interactorEvent(event)

        switch event {
        case .audioStreamAdded(let stream):
            call.updateAudioStream(with: stream)
        case .videoStreamAdded(let stream):
            call.updateVideoStream(with: stream)
        case let .audioStreamError(error):
            engagementAction?(.showAlert(error.isMediaPermissionDenied ? .microphoneSettings() : .error(error: error)))
        case let .videoStreamError(error):
            engagementAction?(.showAlert(error.isMediaPermissionDenied ? .cameraSettings() : .error(error: error)))
        case .upgradeOffer(let offer, answer: let answer):
            offerMediaUpgrade(offer, answer: answer)
        case .updateOffer(let offer):
            call.upgrade(to: offer)
        case .engagementTransferring:
            onEngagementTransferring()
        default:
            break
        }
    }
}

extension CallViewModel {
    private func onEngagementTransferring() {
        environment.log.prefixed(Self.self).info("Transfer the call")
        call.transfer()
        durationCounter.stop()
        action?(.transferring)
    }
}

extension CallViewModel {
    private func offerMediaUpgrade(
        _ offer: CoreSdkClient.MediaUpgradeOffer,
        answer: @escaping CoreSdkClient.AnswerWithSuccessBlock
    ) {
        environment.alertManager.present(
            in: .global,
            as: .mediaUpgrade(
                operators: interactor.engagedOperator?.firstName ?? "",
                offer: offer,
                accepted: { [weak self] in
                    self?.call.upgrade(to: offer)
                },
                answer: answer
            )
        )
    }
}

extension CallViewModel {
    private func showRemoteVideo(with stream: CoreSdkClient.VideoStreamable) {
        environment.openTelemetry.logger.i(.callScreenOperatorVideoShown)
        action?(.switchToVideoMode)
        action?(.setRemoteVideo(stream.getStreamView()))
        stream.playVideo()
    }

    private func showLocalVideo(with stream: CoreSdkClient.VideoStreamable) {
        action?(.switchToVideoMode)
        action?(.setLocalVideo(stream.getStreamView()))
        guard call.isVisitorOnHold.value == false else { return }
        environment.openTelemetry.logger.i(.callScreenVisitorVideoShown)
        stream.playVideo()
        // For now, camera manager is available only when corresponding
        // local stream is available, that is why camera button presence
        // is initiated here.
        Self.setFlipCameraButtonVisible(
            true,
            getCameraDeviceManager: environment.cameraDeviceManager,
            log: environment.log,
            flipCameraButtonStyle: environment.flipCameraButtonStyle,
            openTelemetry: environment.openTelemetry
        ) { [weak self] flipCameraAccLabelWithCallback in
            self?.action?(.setCameraFlip(flipCameraAccLabelWithCallback))
        }
    }

    private func hideRemoteVideo() {
        action?(.setRemoteVideo(nil))
    }

    private func hideLocalVideo() {
        action?(.setLocalVideo(nil))
        Self.setFlipCameraButtonVisible(
            false,
            getCameraDeviceManager: environment.cameraDeviceManager,
            log: environment.log,
            flipCameraButtonStyle: environment.flipCameraButtonStyle,
            openTelemetry: environment.openTelemetry
        ) { [weak self] flipCameraAccLabelWithCallback in
            self?.action?(.setCameraFlip(flipCameraAccLabelWithCallback))
        }
    }

    private func updateRemoteVideoVisible() {
        if let remoteStream = call.video.stream.value.remoteStream {
            showRemoteVideo(with: remoteStream)
        } else {
            hideRemoteVideo()
        }
    }

    private func updateLocalVideoVisible() {
        if let localStream = call.video.stream.value.localStream,
           !localStream.isPaused {
            showLocalVideo(with: localStream)
        } else {
            hideLocalVideo()
        }
    }

    /// Video streams that arrive while the Call screen is minimized are attached to an off-screen
    /// view, or dropped when the view is not loaded yet, and do not render once the screen is shown.
    /// Re-attaching resets the local video preview to its default corner, so it is done only when
    /// the streams changed while the screen was not visible.
    private func reattachVideoStreams() {
        let video = call.video.stream.value
        guard video.hasRemoteStream || video.hasLocalStream else { return }
        updateRemoteVideoVisible()
        updateLocalVideoVisible()
    }
}

extension CallViewModel {
    private func onStateChanged(_ state: CallState) {
        switch state {
        case .none:
            break
        case .started:
            environment.log.prefixed(Self.self).info("Audio or video call started")
            showConnected()
            durationCounter.start { [weak self] duration in
                guard self?.call.state.value == .started else { return }
                self?.call.duration.value = duration
            }
        case .connecting:
            action?(.switchToUpgradeMode)
            showConnecting()
        case .ended:
            durationCounter.stop()
        }
        updateButtons()
    }

    private func onKindChanged(_ kind: CallKind) {
        update(for: kind)
    }

    private func onAudioChanged(_ stream: MediaStream<CoreSdkClient.AudioStreamable>) {
        updateButtons()
    }

    private func onVideoChanged(_ stream: MediaStream<CoreSdkClient.VideoStreamable>) {
        if !isViewActive.value {
            hasVideoChangedWhileViewInactive = true
        }
        updateButtons()
        updateRemoteVideoVisible()
        updateLocalVideoVisible()
    }

    private func onDurationChanged(_ duration: Int) {
        let text = duration.asDurationString
        action?(.setCallDurationText(text))
    }
}

extension CallViewModel {
    private func updateButtons() {
        updateVisibleButtons()
        updateChatButton()
        updateVideoButton()
        updateMuteButton()
        updateSpeakerButton()
        updateMinimizeButton()
    }

    private func updateVisibleButtons() {
        let buttons = self.buttons(for: call)
        action?(.showButtons(buttons))
    }

    private func buttons(for call: Call) -> [CallButton] {
        switch call.kind.value {
        case .audio:
            return [.chat, .mute, .speaker, .minimize]
        case .video:
            return [.chat, .video, .mute, .speaker, .minimize]
        }
    }

    private func updateChatButton() {
        let enabled = interactor.isEngaged
        let unreadMessagesCount = unreadMessages.value

        action?(.setButtonBadge(.chat, itemCount: unreadMessagesCount))
        action?(.setButtonEnabled(.chat, enabled: enabled))
    }

    private func updateVideoButton() {
        let enabled = call.video.stream.value.hasLocalStream
        let state: CallButtonState = call.video.stream.value.localStream.map {
            $0.isPaused ? .inactive : .active
        } ?? .inactive
        action?(.setButtonEnabled(.video, enabled: enabled))
        action?(.setButtonState(.video, state: state))
    }

    private func updateMuteButton() {
        let enabled = call.audio.stream.value.hasLocalStream
        let state: CallButtonState = call.audio.stream.value.localStream?.isMuted == true
            ? .active
            : .inactive
        action?(.setButtonEnabled(.mute, enabled: enabled))
        action?(.setButtonState(.mute, state: state))
    }

    private func updateSpeakerButton() {
        let enabled = call.audio.stream.value.hasRemoteStream
        let state: CallButtonState = call.isSpeakerOn.value
            ? .active
            : .inactive
        action?(.setButtonEnabled(.speaker, enabled: enabled))
        action?(.setButtonState(.speaker, state: state))
        self.loggedSpeakerButtonOnState = enabled
    }

    private func updateMinimizeButton() {
        let enabled = true
        action?(.setButtonEnabled(.minimize, enabled: enabled))
    }

    private func callButtonTapped(_ button: CallButton) {
        switch button {
        case .chat:
            logButtonClicked(.chat)
            delegate?(.chat)
        case .video:
            if call.hasVisitorTurnedOffVideo {
                logButtonClicked(.videoOn)
            } else {
                logButtonClicked(.videoOff)
            }
            toggleVideo()
        case .mute:
            logButtonClicked(.mute)
            toggleMute()
        case .speaker:
            if call.isSpeakerOn.value {
                logButtonClicked(.speakerOff)
            } else {
                logButtonClicked(.speakerOn)
            }
            toggleSpeaker()
        case .minimize:
            logButtonClicked(.minimize)
            delegate?(.minimize)
        }
    }

    private func toggleVideo() {
        call.toggleVideo()
        updateVideoButton()
        updateLocalVideoVisible()
    }

    private func toggleMute() {
        call.toggleMute()
        updateMuteButton()
    }

    private func toggleSpeaker() {
        call.toggleSpeaker()
    }
}

// MARK: - OpenTelemetry
extension CallViewModel {
    private func logButtonClicked(_ button: OtelButtonNames) {
        environment.openTelemetry.logger.i(.callScreenButtonClicked) {
            $0[.buttonName] = .string(button.rawValue)
        }
    }
}

extension CallViewModel {
    enum CallButton {
        case chat
        case video
        case mute
        case speaker
        case minimize
    }

    enum CallButtonState {
        case active
        case inactive
    }

    enum AsyncEvent {
        case viewDidLoad
    }

    enum Event {
        case callButtonTapped(CallButton)
    }

    enum Action {
        case queue
        case connecting(name: String?, imageUrl: String?)
        case connected(name: String?, imageUrl: String?)
        case transferring
        case setTopTextHidden(Bool)
        case setBottomTextHidden(Bool)
        case switchToVideoMode
        case switchToUpgradeMode
        case setCallDurationText(String)
        case setTitle(String)
        case showButtons([CallButton])
        case setButtonEnabled(CallButton, enabled: Bool)
        case setButtonState(CallButton, state: CallButtonState)
        case setButtonBadge(CallButton, itemCount: Int)
        case setRemoteVideo(CoreSdkClient.StreamView?)
        case setLocalVideo(CoreSdkClient.StreamView?)
        case setVisitorOnHold(isOnHold: Bool)
        case setCameraFlip(VideoStreamView.FlipCameraAccLabelWithTap?)
        case setPoorCallQualityIndicatorHidden(Bool)
    }

    enum DelegateEvent {
        case chat
        case minimize
        case visitorOnHoldUpdated(isOnHold: Bool)
    }

    enum StartAction {
        case engagement(mediaType: CoreSdkClient.MediaType)
        case call(offer: CoreSdkClient.MediaUpgradeOffer,
                  answer: CoreSdkClient.AnswerWithSuccessBlock)
    }
}

#if DEBUG
extension CallViewModel {
    func callShowLocalVideoForTesting(_ videoStreamable: CoreSdkClient.VideoStreamable) {
        self.showLocalVideo(with: videoStreamable)
    }
}
#endif

// Only a denied permission sends the visitor to Settings. Any other stream error, such as the
// backend refusing the media connection, gets the generic error alert.
private extension CoreSdkClient.SalemoveError {
    var isMediaPermissionDenied: Bool {
        error as? CoreSdkClient.MediaError == .permissionDenied
    }
}
