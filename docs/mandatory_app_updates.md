# Mandatory mobile updates

On Android and iOS, Firdaws checks the public `app_update.json` policy when the app starts and when it returns to the foreground. If the installed version or build number is below the policy's `latestVersion` / `latestBuildNumber`, the app shows a blocking Arabic update screen with no skip or back action. The update button opens the policy's HTTPS `updateUrl`.

The check sends no account or device details. It downloads only the public policy. If the device is offline, GitHub is unavailable, or the policy is invalid, the app continues normally; this avoids locking users out during an outage.

## Publishing each required update

1. Increment `version` in `pubspec.yaml` (the current Android release candidate is `1.0.5+6`).
2. Sign Android releases with the same persistent upload/release key used for previous installs. Never publish the debug-key APK produced by normal CI. Configure the four `FIRDAWS_ANDROID_*` repository Actions secrets described in [the Android release-channel guide](android_release_channel.md).
3. From `main`, manually run **Publish Android Release to GitHub Releases**, enter the matching tag (for example, `v1.0.5`), and type `PUBLISH`. The workflow verifies and publishes the signed APK before advancing `app_update.json` to the new version and release URL.
4. If the release publishes but the policy commit fails, confirm the APK is present first, then update `latestVersion`, `latestBuildNumber`, and `updateUrl` in the root `app_update.json` and push the policy change to `main`.
5. If the app moves to Google Play or the App Store, change `updateUrl` to the official store listing before advancing the policy; those store distribution and signing setups are not included in the GitHub APK workflow.

The current policy still matches `1.0.4+5`, so it does not block that build. The repository has no published GitHub Releases or store listing yet. App versions built before the mandatory-check code cannot be forced to update retroactively because they do not contain the checker; users must adopt the first build that includes it through the normal distribution channel. Subsequent releases can be enforced by advancing the policy after a usable signed package is public.
