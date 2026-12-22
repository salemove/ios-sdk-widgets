# GliaWidgets iOS SDK

GliaWidgets SDK is a simple and customisable framework built on top of [GliaSDK](https://github.com/salemove/ios-bundle). It provides all the necessary UI components to quickly integrate GliaSDK into your project.

## Author

Glia Technologies

## Requirements

- iOS 15.1+
- [Xcode 26+](https://developer.apple.com/xcode/)
- Swift 6.2+
- [Git LFS](https://git-lfs.github.com/)

To build the Example application, follow the instructions below:

```sh
git clone --depth 1 git@github.com:salemove/ios-sdk-widgets.git
cd ios-sdk-widgets
make clone-snapshots
make integrate-githooks
xed GliaWidgets.xcworkspace
```

Xcode resolves the dependencies through Swift Package Manager when the workspace opens.

### Building against a local GliaCoreSDK

By default the project links the released GliaCoreSDK xcframework. To build it from a local
[ios-sdk](https://github.com/salemove/ios-sdk) checkout instead:

```sh
scripts/local-core enable ../ios-sdk   # build GliaCoreSDK from sources
scripts/local-core disable             # back to the released xcframework
scripts/local-core status
```

After switching, resolve packages again (File > Packages > Resolve Package Versions) and clean the build folder.

### Testing the app with an agent

The `test-app` Claude skill builds GliaTestApp, runs it on a simulator and drives it with [AXe](https://github.com/cameroncooke/AXe):

```sh
brew install cameroncooke/axe/axe
brew pin axe
```

We pin AXe because it comes from a third-party tap with a single maintainer. Upgrade it only after reading the release notes.

The skill reads the test site from `local.properties` at the repository root (gitignored), or from environment variables of the same names: `GLIA_SITE_ID`, `GLIA_QUEUE_ID`, `GLIA_REGION`, `GLIA_JWT` and `GLIA_HUB_URL`. The file uses the same format and keys as in the Android Widgets repository, one `KEY=value` per line, so you can copy it from there. Create `local.properties` in a terminal or a text editor, not in Xcode. Xcode adds a new file to the selected target, and the app would then carry the secrets. It starts with `.claude/skills/test-app/scripts/check-env.sh`, which you can also run yourself. To authenticate, it runs `.claude/skills/test-app/scripts/authenticate.sh`, which types `GLIA_JWT` into the app's JWT alert and prints only its status.

## Swift Package Manager

To integrate `GliaWidgets` into your project via [Swift Package Manager](https://www.swift.org/package-manager/), add the following dependency: `https://github.com/salemove/ios-sdk-widgets`

## Communication

If you have any questions regarding our developer documentation, please submit a ticket to the [Glia Service Desk](https://salemove.atlassian.net/servicedesk/customer/portal/1). If you do not have access to it, contact your Customer Success Manager for access.

## License

Glia SDK (Salemove SDK) is available under the MIT license. See the [LICENSE file](LICENSE) for more information.
