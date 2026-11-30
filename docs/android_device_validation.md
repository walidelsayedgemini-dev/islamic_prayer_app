# Android device validation matrix

**Status:** Manual physical-device validation has not been performed. The CI emulator smoke is a functional check, not evidence of behavior across real hardware, vendors, battery states, or thermal conditions. Record results below when devices are available; do not infer a pass from CI.

Run the current release APK on at least one low-memory device and one current physical Android device from a different device/vendor family. Use the app's normal permission and notification settings. Record the device model, Android version, available RAM category, app/build identifier, date, and observed result. These are qualitative checks, not fixed performance limits.

| Device / scenario | Manual checks | Record as a concern if… |
| --- | --- | --- |
| Low-RAM physical device (preferably 2–4 GB RAM) | Cold launch; open and search the main screens; switch between screens; leave the app under ordinary memory pressure and return. Repeat after the OS has reclaimed background apps. | The app repeatedly fails to launch, loses essential state unexpectedly, freezes, or is killed during ordinary navigation. Note whether relaunch restores a usable state. |
| Current physical Android device | Repeat cold/warm launch and core navigation on a current Android release, ideally from another vendor; verify layout, touch targets, and text remain usable. | A vendor/OS-specific rendering, navigation, permission, or startup problem appears. |
| Battery and thermal conditions | Compare a short normal-use session on battery with a longer session on battery while the device is already warm. Observe heat, responsiveness, and battery behavior without asserting a universal numeric threshold. | Responsiveness degrades materially, the app becomes unusable, or unusually high battery/heat is observed. Record duration, charging state, and device temperature context if available. |
| Interruptions and permission prompts | During navigation/search, open the notification shade, accept or deny relevant runtime permissions, and simulate an incoming call or equivalent interruption where practical. Resume the app. | Input is lost in a way that blocks use, the UI remains stuck, or permissions cannot be revisited through normal Android settings. |
| Notifications | On a device with notifications permitted, schedule/receive a prayer notification and tap it; repeat with notification permission denied, then enabled. Check the displayed content and destination. | Notifications are missing or misleading, tapping opens the wrong screen, or denial/reenabling leaves notification behavior inconsistent. Allow for device-specific battery restrictions and document them. |
| Lifecycle: background, lock, and process recreation | Background and resume the app, lock/unlock the screen, and use Android's app switcher. Where practical, terminate the background process or apply memory pressure, then relaunch. | The app cannot recover to a usable screen, unexpectedly repeats a blocking flow, or loses state that should have been retained. Distinguish expected process recreation from a crash. |

## Result record

| Date | Device / Android version | Build identifier | Scenarios completed | Outcome / observations |
| --- | --- | --- | --- | --- |
| Not run | Physical-device validation not yet performed | — | — | No hardware result is claimed. |
