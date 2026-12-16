// swift-tools-version:5.9

import PackageDescription

// GliaCoreSDK and the binaries it links, for the targets in GliaWidgets.xcodeproj.
//
// The project references this as a local package and links its `GliaCore` product.
//
// The url and checksum pairs mirror the Package.swift of the ios-bundle release
// named in the GliaCoreSDK url, and have to move together with it. They are
// declared here rather than pulled in through the ios-bundle package because
// that repository keeps every released xcframework in its history, which makes
// it a 650 MB clone.
//
// To build GliaCoreSDK from a local ios-sdk checkout instead, run
// `scripts/local-core enable`. It writes an untracked manifest next to this one
// that SwiftPM prefers over this file.
let package = Package(
    name: "WidgetsDependencies",
    platforms: [
        .iOS("15.1")
    ],
    products: [
        .library(
            name: "GliaCore",
            targets: [
                "GliaCoreSDK",
                "TwilioVoice",
                "WebRTC",
                "PhoenixChannelsClient",
                "GliaOpenTelemetry"
            ]
        )
    ],
    targets: [
        .binaryTarget(
            name: "GliaCoreSDK",
            url: "https://github.com/salemove/ios-bundle/releases/download/4.1.2/GliaCoreSDK.xcframework.zip",
            checksum: "6bf43be1e0076322d02aabda1d05f7c48f2a68572c782caa710fbddf30b17623"
        ),
        .binaryTarget(
            name: "TwilioVoice",
            url: "https://github.com/twilio/twilio-voice-ios/releases/download/7.1.0/TwilioVoice.xcframework.zip",
            checksum: "aefed136b4db8a7a525f72b1ed4bda6e09b6fd637ad1c11d06020f15f0ba63bd"
        ),
        .binaryTarget(
            name: "WebRTC",
            url: "https://github.com/stasel/WebRTC/releases/download/149.0.0/WebRTC-M149.xcframework.zip",
            checksum: "79c5a3e49a68de30a99baabaf5b4c0067dd7a0b66fdd4b8afb8ec337e746abba"
        ),
        .binaryTarget(
            name: "PhoenixChannelsClient",
            url: "https://github.com/salemove/phoenix-channels-kmm-bundle/releases/download/2.0.0/PhoenixChannelsClient.xcframework.zip",
            checksum: "2a04b76aeb443f4bdf39129ad8dd5af02bf5206e0bb7f82da4230e54a4f058b1"
        ),
        .binaryTarget(
            name: "GliaOpenTelemetry",
            url: "https://github.com/salemove/ios-telemetry-bundle/releases/download/1.1.1/GliaOpenTelemetry.xcframework.zip",
            checksum: "89914f3366e686991f96454b5e0c970a31a1e84c58d62704bf3f94cb84349d48"
        )
    ]
)
