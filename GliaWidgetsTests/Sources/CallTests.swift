@testable import GliaWidgets
import XCTest

class CallTests: XCTestCase {
    func test_transfer() throws {
        let call: Call = .mock(kind: .video(direction: .twoWay), environment: .mock)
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

        XCTAssertEqual(call.state.value, .none)

        call.updateAudioStream(with: localAudioStream)
        call.updateAudioStream(with: remoteAudioStream)
        call.updateVideoStream(with: localVideoStream)
        call.updateVideoStream(with: remoteVideoStream)

        XCTAssertEqual(call.state.value, .started)
        XCTAssertFalse(call.audio.stream.value.isNone)
        XCTAssertFalse(call.video.stream.value.isNone)

        call.transfer()

        XCTAssertEqual(call.state.value, .connecting)
        XCTAssertTrue(call.audio.stream.value.isNone)
        XCTAssertTrue(call.video.stream.value.isNone)
    }

    func test_localVideoStreamReplacedDuringStartedCallIsPlayed() {
        let call = startedTwoWayVideoCall()
        var isPlayed = false

        call.updateVideoStream(with: CoreSdkClient.MockVideoStreamable.mock(playVideoFunc: { isPlayed = true }))

        XCTAssertTrue(isPlayed)
    }

    func test_localVideoStreamReplacedDuringStartedCallIsNotPlayedWhenVisitorTurnedOffVideo() {
        let call = startedTwoWayVideoCall()
        call.toggleVideo()
        var isPlayed = false

        call.updateVideoStream(with: CoreSdkClient.MockVideoStreamable.mock(playVideoFunc: { isPlayed = true }))

        XCTAssertFalse(isPlayed)
    }

    func test_localVideoStreamReplacedDuringStartedCallIsNotPlayedWhenVisitorIsOnHold() {
        let call = startedTwoWayVideoCall()
        call.isVisitorOnHold.value = true
        var isPlayed = false

        call.updateVideoStream(with: CoreSdkClient.MockVideoStreamable.mock(playVideoFunc: { isPlayed = true }))

        XCTAssertFalse(isPlayed)
    }

    private func startedTwoWayVideoCall() -> Call {
        let call: Call = .mock(kind: .video(direction: .twoWay), environment: .mock)
        call.updateVideoStream(with: CoreSdkClient.MockVideoStreamable.mock())
        call.updateVideoStream(with: CoreSdkClient.MockVideoStreamable.mock(getIsRemoteFunc: { true }))
        return call
    }
}
