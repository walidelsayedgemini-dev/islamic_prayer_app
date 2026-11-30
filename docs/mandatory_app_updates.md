# Mandatory mobile updates

On Android and iOS, Firdaws checks the public `app_update.json` policy when the app starts and when it returns to the foreground. If the installed version or build number is below the policy's `latestVersion` / `latestBuildNumber`, the app shows a blocking Arabic update screen with no skip or back action. The update button opens the policy's HTTPS `updateUrl`.

The check sends no account or device details. It downloads only the public policy. If the device is offline, GitHub is unavailable, or the policy is invalid, the app continues normally; this avoids locking users out during an outage.

## Publishing each required update

1. Increment `version` in `pubspec.yaml` (for example, `1.0.5+6`) and build the release.
2. Sign Android releases with the same persistent upload/release key used for previous installs. The debug-key APK produced by CI is for validation only and must never be published as an update. Publish the release asset first so the update link is usable.
3. After the signed release is available, change `latestVersion`, `latestBuildNumber`, and `updateUrl` in the root `app_update.json` to that release, then push the policy change to `main`. Old app builds that already contain the update checker will then be required to update.
4. If the app moves to Google Play or the App Store, change `updateUrl` to the official store listing before advancing the policy.

The current policy matches `1.0.4+5`, so it does not block that build. The repository currently has no published GitHub Releases or store listing; GitHub Releases is only the configured default destination. App versions built before this mandatory-check code cannot be forced to update retroactively because they do not contain the checker; users must adopt the first build that includes it once through the normal distribution channel. Subsequent releases can be enforced by advancing the policy as described above.
