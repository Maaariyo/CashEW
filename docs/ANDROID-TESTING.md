# Testing on Android with mobile-mcp

[mobile-mcp](https://github.com/mobile-next/mobile-mcp) lets an AI agent drive an Android emulator
or phone: install the APK, tap, type, take screenshots and read crash logs. The repository's
`.mcp.json` registers it for Claude Code (pinned version, telemetry off); Claude Code asks you to
approve it the first time.

## On a computer with Android Studio

1. Start an emulator from Android Studio (any Android 8+ image), or plug in a phone with USB
   debugging on. `adb devices` should list it.
2. Open Claude Code in this repository and approve the `mobile-mcp` server.
3. Ask it to install `Cashew-Wise-…-x86_64.apk` (emulator) or `…-arm64-v8a.apk` (phone) from the
   latest release and test a flow.

## In a cloud container without hardware virtualization

This is how v5.4.3-ew.9 was tested. It works, but it's slow (every screen takes 20–45 seconds):

```sh
sdkmanager "platform-tools" "emulator" "system-images;android-30;aosp_atd;x86_64"
avdmanager create avd -n cashew -k "system-images;android-30;aosp_atd;x86_64" -d pixel_5
# Smaller screen = faster software rendering: hw.lcd.width=720, hw.lcd.height=1560, hw.lcd.density=320
ANDROID_I_WANT_MY_TCG=yes emulator -avd cashew -accel off -no-window -no-audio -no-snapshot \
  -gpu swiftshader_indirect
```

Three things that aren't obvious:

- **Start the app with Flutter's software renderer**, or it never draws a frame (GPU emulation on
  top of CPU emulation is too slow):
  `adb shell am start -n io.github.maaariyo.cashewew/com.budget.tracker_app.MainActivity --ez enable-software-rendering true`
- **Run mobile-mcp with `MOBILEMCP_LEGACY_ROBOT=1`.** Its on-device helper doesn't start within its
  5 second limit on an emulated CPU; the legacy mode taps and types through adb directly.
- **Typed text arrives late.** Wait 20–40 seconds before checking a screenshot after typing.

Known limits of this setup: swipe gestures don't scroll (touch scrolling works on real devices and
in the touch-emulated web build), and the ATD image has no UI tree dump, so taps use coordinates
from screenshots.
