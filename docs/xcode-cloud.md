# Xcode Cloud

iGopherBrowser has an App Store Connect Xcode Cloud workflow:

- App Store Connect app ID: `6474638845`
- Bundle ID: `com.navanchauhan.iGopherBrowser`
- Workflow ID: `9732C072-1CF1-44CF-9A13-19F9CA3FF9BA`
- Workflow name: `Release`
- Repository: `https://github.com/navanchauhan/iGopherBrowser.git`
- Start condition: pushes to `main` that change `iGopherBrowser.xcodeproj/project.pbxproj`
  - The release workflow is file-filtered because `MARKETING_VERSION` currently lives in the Xcode project file. Bump the version before expecting Xcode Cloud to archive for App Store Connect.

Three more workflows only start by hand, from any branch:

- `App Store builds (manual)` (`b7d73a54-4b8a-4ab6-9c7c-6b94f5bea171`): iOS, macOS and visionOS builds that can be submitted
- `Internal TestFlight (iOS)` (`122537ab-deef-4698-a08c-94a57e3e1084`): builds for internal testers, which cannot be submitted
- `Tests (iPhone Duo, iPhone, iPad)` (`2872ce62-9451-452d-9239-7a09b58396ac`)

The repository includes Xcode Cloud custom scripts in `ci_scripts/`:

- `ci_post_clone.sh`: prints environment diagnostics and resolves Swift package dependencies.
- `ci_pre_xcodebuild.sh`: applies `CI_BUILD_NUMBER` to `CURRENT_PROJECT_VERSION` and prints key build settings.
- `ci_post_xcodebuild.sh`: prints result/archive/product paths after Xcode finishes.

Useful local App Store Connect CLI checks:

```sh
asc doctor
asc xcode-cloud workflows list --app 6474638845 --output table
asc xcode-cloud workflows view --id 9732C072-1CF1-44CF-9A13-19F9CA3FF9BA --pretty
asc xcode-cloud build-runs list --workflow-id 9732C072-1CF1-44CF-9A13-19F9CA3FF9BA --sort -number --limit 10 --output table
```

Manual run:

```sh
asc xcode-cloud run \
  --workflow-id 9732C072-1CF1-44CF-9A13-19F9CA3FF9BA \
  --branch main \
  --wait
```
