# Releasing

The SDK source lives in the `fening/verifica` monorepo under `mobile/ios`. Cut a release by
exporting one committed revision with `mobile/scripts/export_native_sdk_candidate.py` (it sets
the version), replacing this repository's tree with the export, and adding a `CHANGELOG.md` entry.

A release is a git tag. Swift Package Manager resolves it directly, and CocoaPods users point
both pods at it with `:git` and `:tag`. A published tag is never moved; a bad build means a
new version.

CocoaPods Trunk became read-only on 2 December 2026 and accepts no new podspecs, so 0.2.0 is
the last version on Trunk and there is no `pod trunk push` step. The podspecs stay in the
repository for the Git-tag install. Pods: `Identified` and `IdentifiedCore` (the SDK is two
Swift modules; the first depends on the second). Both podspecs carry the same version, which
must equal the git tag.

## Each release

1. Bump `s.version` in both podspecs, update the README, merge to `main`, then tag the merge
   commit with the same version and push it: `git tag <version> && git push origin <version>`.
2. Lint: `pod lib lint Identified.podspec --include-podspecs=IdentifiedCore.podspec --allow-warnings`
   (also with `--use-libraries`). This checks the Git-tag CocoaPods install still builds. The
   warnings are two deprecated camera APIs in `CameraController.swift`; fix them in a
   hardware-tested change, not in a release commit.
3. Create the GitHub release for the tag with the `CHANGELOG.md` entry as its notes.
4. Confirm SwiftPM resolves the tag: in a scratch package depend on
   `.package(url: "https://github.com/fening/identified-ios-sdk.git", exact: "<version>")`
   and run `swift package resolve`.
5. Confirm the Git-tag pods install: a clean Podfile with both `:git`/`:tag` lines from the
   README, `pod install`, then build.
