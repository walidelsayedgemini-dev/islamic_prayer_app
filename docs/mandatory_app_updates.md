# Mandatory mobile updates

On Android and iOS, Firdaws checks the public `app_update.json` policy when the app starts and when it returns to the foreground. If the installed version or build number is below the policy's `latestVersion` / `latestBuildNumber`, the app shows a blocking Arabic update screen with no skip or back action. The update button opens the policy's HTTPS `updateUrl`.

The check sends no account or device details. It downloads only the public policy. When the request times out, fails, or returns a non-200 status, the app applies its last valid cached policy if one exists; without a valid cache, startup continues normally. A successful response containing an invalid policy is ignored and startup fails open. This preserves an already-published mandatory update during an outage without locking out users who have no valid cached policy.

## Publishing each required update

1. Increment `version` in `pubspec.yaml` (the current Android release candidate is `1.0.5+6`).
2. Sign Android releases with the same persistent upload/release key used for previous installs. Never publish the debug-key APK produced by normal CI. Configure the four `FIRDAWS_ANDROID_*` repository Actions secrets described in [the Android release-channel guide](android_release_channel.md).
3. From `main`, manually run **Publish Android Release to GitHub Releases**, enter the matching tag (for example, `v1.0.5`), and type `PUBLISH`. The workflow verifies and publishes the signed APK before advancing `app_update.json` to the new version and release URL.
4. If the workflow fails before a public release exists, fix the cause and rerun only if neither the tag nor release was created. If a public release exists but the policy commit fails, do not rerun the workflow: its tag/release guards intentionally prevent republishing. Confirm both the APK and SHA-256 file are available from the release; repair missing release assets before advancing the policy. Then update `latestVersion`, `latestBuildNumber`, and `updateUrl` in the root `app_update.json` on the latest `main` and push that policy change. Do not advance the policy while the package is unavailable.
5. If the app moves to Google Play or the App Store, change `updateUrl` to the official store listing before advancing the policy; those store distribution and signing setups are not included in the GitHub APK workflow.

The current policy still matches `1.0.4+5`, so it does not block that build. The repository has no published GitHub Releases or store listing yet. App versions built before the mandatory-check code cannot be forced to update retroactively because they do not contain the checker; users must adopt the first build that includes it through the normal distribution channel. Subsequent releases can be enforced by advancing the policy after a usable signed package is public.
