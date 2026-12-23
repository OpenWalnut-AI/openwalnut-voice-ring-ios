# OpenWalnut Voice Ring iOS demo

[Entry point](Lab.swift) · [Setup](../../README.md) · [API](../../docs/api.md) · [Device checklist](../../docs/device-checklist.md)

Clone the entire repository. The demo uses the protected SDK under `sdk/` and the interface under `shared/`. Run these commands from the repository root. Choose the build target for your phone.

```sh
./scripts/build.sh test
./scripts/build.sh ios
```

## iPhone

The build command checks compilation without signing. Open `demos/ios/OpenWalnutVoiceRing.xcodeproj` in Xcode after the build. Select your development team, use a unique bundle identifier and run on a paired iPhone with Developer Mode enabled. Allow Bluetooth when prompted. The simulator cannot validate ring discovery. Device-specific signed IPAs stay local.

## Device check

1. Disconnect the ring from other apps and phones. Keep it awake and nearby.
2. Tap **Scan**, select your OpenWalnut Voice Ring and check the battery and firmware. Use **Reconnect** for a saved ring.
3. Tap **Run tests**. Enable the wear option only while wearing the ring. An empty history can cause a skipped check.
4. Use **Manual checks** for gestures and feedback. Recording requires separate consent. **Recording recovery** restarts the ring and changes its touch mode.
5. Export the JSON report before leaving. It contains check results without readings or audio. Tap **Disconnect** before trying another demo.

Use the top-right menu to switch between English and Simplified Chinese. The app remembers your selection.
