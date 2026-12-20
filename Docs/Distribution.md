# Distribution notes

## Source repository

The source tree contains the editor, a programmatic icon, scripts, tests and a small example. The build downloads a pinned compiler separately. Generated binaries, archives, local documents and version history do not belong in the source repository. Before posting a release, review the Git history as well as the current files.

The editor name and bundle identifier are provisional. A [Typst editor for Linux](https://flathub.org/en/apps/net.trowell.typesetter) already uses the name Typesetter. Check for confusion and choose the public identity before publishing. Select a license for the original code, documentation and example, and record the scope of the grant.

## Third-party software

The macOS build uses the [Tectonic 0.17.0 Apple Silicon release](https://github.com/tectonic-typesetting/tectonic/releases/tag/tectonic%400.17.0). The [upstream license](https://github.com/tectonic-typesetting/tectonic/blob/tectonic%400.17.0/LICENSE) is included in the app resources. Tectonic identifies its own code as MIT licensed and notes that its underlying components use a range of licenses.

Before distributing a compiled app, inventory the libraries included in that particular executable and collect their notices and any further required materials. Review the terms of any bundled TeX resources and fonts separately. The current build fetches TeX resources on demand only when the user selects the corresponding build command. It does not ship a TeX package cache.

## Direct distribution

The build script uses an ad hoc signature for a local build. Before offering a downloadable Mac app, arrange Developer ID signing, verify nested code and hardened runtime settings, and [notarize the app](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Test the downloaded artifact on a separate Mac with an empty TeX cache. Include offline behavior, a missing package, an interrupted build, an existing project with unsaved changes and restoring previous versions.

## Mac App Store

A store build needs its own Xcode packaging and signing configuration. Apple's [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) cover sandboxing and self-contained packaging in §2.4.5 and limit downloaded code that changes functionality in §2.5.2.

- Enable the App Sandbox and restrict file access to the chosen project and the app's own working directories. Review [Apple's file access guidance](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox).
- Treat Tectonic as an embedded helper. Check its signature and inherited entitlements against [Apple's helper tool instructions](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app). Test from an archived build with a fresh container.
- Establish whether on-demand TeX resources are compatible with review. Evaluate a fixed, locally bundled set of licensed resources if necessary. A working command-line build leaves this question open.
- Test first launch, cancellation and error recovery, document how network requests and project files are handled, and prepare store privacy information, support details and screenshots using the example.

The current build has not been submitted to Apple.
