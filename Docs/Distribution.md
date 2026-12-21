# Distributing TeXWren for Mac

## Source repository

The [MIT License](../LICENSE) covers the original TeXWren materials, including the [icon](Icon.md) to the extent the contributors hold rights in it. The source repository contains a small example. The build downloads the compiler separately. Keep local documents, signing credentials and generated archives out of Git.

## Third-party software

The macOS build uses the [Tectonic 0.17.0 Apple Silicon release](https://github.com/tectonic-typesetting/tectonic/releases/tag/tectonic%400.17.0). The [upstream license](https://github.com/tectonic-typesetting/tectonic/blob/tectonic%400.17.0/LICENSE) is included in the app resources. Tectonic identifies its own code as MIT licensed and notes that its underlying components use a range of licenses.

Before distributing a compiled app, inventory the libraries included in that particular executable and collect their notices and any further required materials. Review the terms of any bundled TeX resources and fonts separately. The current build fetches TeX resources on demand only when the user selects the corresponding build command. It does not ship a TeX package cache.

## Standalone Mac release

These instructions produce a ZIP containing `TeXWren.app` for Apple Silicon Macs running macOS 14 or later. The ordinary build uses an ad hoc signature. The following steps sign a separate copy for direct distribution. Run the commands in order from the repository root in the same Terminal window. Stop if any command fails.

### 1. Set up the signing Mac once

Use the full Xcode installation and an [Apple Developer Program](https://developer.apple.com/programs/enroll/) team. In **Xcode → Settings → Accounts**, select the Apple Account and team, then **Manage Certificates**. If there is no usable [Developer ID Application](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) identity, the Account Holder can create one with **+**. A local identity needs its matching private key. Keep a secure backup outside the repository.

```sh
security find-identity -v -p codesigning
xcrun notarytool store-credentials "TeXWren-notary"
```

Confirm that the first command lists the intended Developer ID Application identity. For Apple Account authentication, use the second command's interactive prompts to enter the account, Team ID and an [app-specific password](https://support.apple.com/en-us/102654). Skip the API key prompt for this method. Subsequent commands refer to the saved Keychain profile by name.

### 2. Build and test a release candidate

Finish the third-party review above and include the required materials in the build before signing. Check the version and build number in [Info.plist](../Resources/Info.plist). Use a clean checkout of the intended commit. If the TeX cache is empty, [typeset the example once](../README.md#build-and-try-the-example) before running the tests.

```sh
git status --short
git rev-parse HEAD
bash Scripts/build.sh
bash Scripts/test.sh --gui
```

### 3. Sign the helper, then the app

Replace the value of `identity` with the 40-character fingerprint next to the chosen Developer ID Application identity from step 1. The build verifies the upstream Tectonic checksum **before** signing. Signing changes the helper's bytes, so work on a copy. Both executables need the hardened runtime and a secure timestamp. Use `--deep` only for verification, following [Apple's signing guide](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac).

```sh
identity='REPLACE_WITH_CERTIFICATE_FINGERPRINT'
work=$(mktemp -d "$PWD/.build/release.XXXXXXXX")
app="$work/TeXWren.app"
ditto .build/TeXWren.app "$app"
codesign --force --sign "$identity" --timestamp --options runtime \
  --identifier io.github.ddy6.texwren.tectonic "$app/Contents/MacOS/tectonic"
codesign --force --sign "$identity" --timestamp --options runtime "$app"
codesign --verify --deep --strict --verbose=2 "$app"
codesign --display --verbose=4 "$app/Contents/MacOS/tectonic"
codesign --display --verbose=4 "$app"
```

Check both reports for the expected Developer ID Application authority, the same Team ID, a timestamp and the `runtime` flag.

### 4. Submit a temporary ZIP to Apple

```sh
ditto -c -k --keepParent "$app" "$work/submission.zip"
xcrun notarytool submit "$work/submission.zip" --keychain-profile "TeXWren-notary" --wait
```

Record the submission ID. Continue only when Apple reports **Accepted**. To check a pending submission, run `xcrun notarytool info SUBMISSION_ID --keychain-profile "TeXWren-notary"`. Inspect warnings or errors with `xcrun notarytool log SUBMISSION_ID --keychain-profile "TeXWren-notary"`. Replace `SUBMISSION_ID` with the actual ID.

### 5. Staple the ticket and package the download

Apple's [notarization guide](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) explains why a ZIP needs to be rebuilt after the ticket is attached to the app. Check the app again after extracting the final ZIP.

```sh
xcrun stapler staple "$app"
xcrun stapler validate "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
archive="TeXWren-$version-macOS-arm64.zip"
ditto -c -k --keepParent "$app" "$work/$archive"
ditto -x -k "$work/$archive" "$work/check"
check="$work/check/TeXWren.app"
codesign --verify --deep --strict --verbose=2 "$check"
xcrun stapler validate "$check"
syspolicy_check distribution "$check"
(cd "$work" && shasum -a 256 "$archive" > "$archive.sha256" && shasum -a 256 -c "$archive.sha256")
printf 'Release files in %s\n' "$work"
```

### 6. Test the download and publish

Create a [draft GitHub release](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) for the exact commit recorded in step 2. Use a tag matching the app version, such as `v0.1.0`. Attach only the final versioned ZIP and its `.sha256` file. Keep `submission.zip` private.

Download the draft asset in a browser on a separate Apple Silicon Mac or clean VM. Verify the checksum, unzip in Finder, move the app to Applications and launch it offline to check Gatekeeper. Reconnect, create the example, and choose **Build → Typeset and Fetch Missing Packages**. Confirm that an edit and **⌘S** work offline afterward. Also check a failed build, unsaved edits and recovery from `Versions/`. Publish the draft once these checks pass. Include the macOS and hardware requirements and first-build instructions in the release notes.

## Mac App Store

A store build needs its own Xcode packaging and signing configuration. Apple's [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) cover sandboxing and self-contained packaging in §2.4.5 and limit downloaded code that changes functionality in §2.5.2.

- Enable the App Sandbox and restrict file access to the chosen project and the app's own working directories. Review [Apple's file access guidance](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox).
- Treat Tectonic as an embedded helper. Check its signature and inherited entitlements against [Apple's helper tool instructions](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app). Test from an archived build with a fresh container.
- Establish whether on-demand TeX resources are compatible with review. Evaluate a fixed, locally bundled set of licensed resources if necessary. A working command-line build leaves this question open.
- Test first launch, cancellation and error recovery, document how network requests and project files are handled, and prepare store privacy information, support details and screenshots using the example.

The source build does not target the Mac App Store.
