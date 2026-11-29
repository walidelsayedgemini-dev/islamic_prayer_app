# Mobile device QA — الفردوس

This checklist is for physical Android and iOS devices. The Linux sandbox cannot run Xcode or Android SDK/emulator workloads, so none of the device-only items below should be marked complete based on local Flutter unit tests or CI simulator builds. Record the device, OS version, app commit, tester, and date for every run.

## Test record

| Field | Value |
|---|---|
| App commit / build |  |
| Android device + Android version |  |
| iPhone/iPad + iOS version |  |
| Tester + date |  |
| Outcome / issue links |  |

## Android and iOS functional checks

- [ ] Fresh install opens without a crash; Arabic RTL layouts and system font scaling remain usable at 1.0×, 1.5×, and the largest supported accessibility size.
- [ ] TalkBack / VoiceOver can identify the search box, selected source filters, result count/loading state, backup restore field, saved-city delete action, and Qibla compass direction. Selected chips are announced as selected; controls have practical 48 dp/pt touch targets.
- [ ] Search each source independently and together. Check Arabic hamza/alif normalization, diacritics, result order stability, highlighted text, tappable suggestions for no hits, and clearing/changing filters while a search is in flight.
- [ ] Start a khatma plan. Confirm automatic page recording is initially off. Cancel the enabling confirmation and verify it remains off; enable it and confirm that opening a surah, scrolling, and adding a bookmark do not record progress. Saving a verse position records its page once; repeat saves do not increase unique-page progress. Verify manual page recording still works with the option off.
- [ ] Export an unencrypted backup and an encrypted backup. The success date changes only after the output has been copied. Verify no cloud/network transfer occurs. Try a wrong password and malformed backup; neither should write preferences.
- [ ] Restore a valid backup and inspect the summary counts (new, changed, unchanged) without exposing preference values. Confirm unrelated keys stay untouched. Verify the optional reminder appears only inside the backup screen, after seven days, and is not an OS notification.
- [ ] Deny location permission, then use manual city selection. Confirm prayer times and Qibla do not silently rely on a default location. Grant foreground permission and confirm the iOS permission purpose text is clear.
- [ ] Qibla live heading is distinct from the manual simulation; rotate the phone, background/resume the app, and verify stale sensor data is not represented as live.
- [ ] Verify Android prayer notifications, exact-alarm permission guidance, audio playback, and home-screen widget update after app restart and device reboot. On iOS, verify notification permission behavior and the WidgetKit extension on a real device; check widget refresh and App Group data sharing.
- [ ] Airplane-mode pass: previously bundled Quran, search catalogs, prayer calculations, and saved settings remain available; any remote image/audio failures show a safe fallback.

## Repeatable performance checks

1. Use a mid-range Android phone and an iPhone supported by the release. Build/run in Flutter **profile** mode, not debug mode. Record device model, OS, battery state, thermal state, app version, and whether the run is cold or warm.
2. Force-stop the app, launch five times, and record time-to-first-interactive-screen. Report median and slowest run; do not compare a cold launch with a warm launch.
3. In the unified search screen, submit the same Arabic query five times with all sources selected, then repeat with one source selected. Record result count and cold/warm duration. Check that result keys/order remain identical for the same query and filter set.
4. Capture scrolling/frame jank on a long Quran page and a long search-result list using Android Studio/Perfetto or Xcode Instruments. Note missed frames, peak memory, and image/audio cache behavior.
5. Run the Android Emulator smoke with `flutter test integration_test/performance_smoke_test.dart -d <emulator-id>`. It prints `PERF_SMOKE` startup/cold-search/warm-search durations for trend tracking. It intentionally avoids an absolute millisecond threshold because shared CI emulator hosts vary.
6. Attach raw timings and profiler traces to the release QA record. A timing improvement is not accepted unless result equivalence and the functional checks above also pass.

## Current validation boundary

The sandbox has no Android SDK/emulator and no macOS/Xcode environment. Unit/widget tests and Linux web/build checks are not substitutes for real Android/iOS permission, sensor, notification, widget, audio, or accessibility testing. Keep device rows unchecked until a human completes them.


## Store-release preparation

- The current Android `applicationId` and iOS bundle identifier are intentionally unchanged. Confirm that they match the app records in Google Play Console and App Store Connect before changing either identifier; a new identifier can create a different app rather than an update.
- The default CI APK is signed with the Android debug key for build validation only. It is explicitly not a Play Store upload. A Play Store AAB is built only when all four protected repository secrets are configured: `FIRDAWS_ANDROID_KEYSTORE_BASE64`, `FIRDAWS_ANDROID_STORE_PASSWORD`, `FIRDAWS_ANDROID_KEY_ALIAS`, and `FIRDAWS_ANDROID_KEY_PASSWORD`. The keystore is decoded only into the runner's temporary directory; never commit it or its passwords.
- Verify the owner-controlled upload key certificate and alias locally before adding secrets. After the gated AAB build succeeds, inspect the AAB signature and install/update the signed build on a test device before using Play Console.
- The iOS simulator and device Release `--no-codesign` builds validate compilation only. A distributable archive still requires the owner's Apple Developer team, signing certificate, provisioning profile, and verified App Group/widget entitlements.

## Timezone and offline-data checks added to the app

- Automatic GPS may use the phone's IANA timezone when the location source provides none. Settings labels this as device-derived, not coordinate-derived. Confirm the phone's automatic timezone setting before relying on it for a city near a timezone boundary; a missing zone continues to show a warning.
- Cross-check dates immediately before and after DST changes in at least one DST-observing city and one city without DST. Confirm tomorrow's prayer calculations, native alarm timestamps, and widget labels use the selected location's civil date.
- On upgrade from an existing install, verify a previously saved offline book or story appears after the migration. Confirm that an interrupted write keeps the older valid copy, corrupt files are not shown as downloaded, removal frees storage, and the byte quota prevents a save without deleting another selection.
- The app's offline catalog is already bundled. The separate “save” action stores a durable local copy for its download status/workflow; it is not a cloud download or a guarantee that content is fetched from the internet.
