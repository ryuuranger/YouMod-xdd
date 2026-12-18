# HarryAlwaysOn 0.1.0 beta
Experimental SpringBoard-only tweak for iOS 9 (ARMv7). Resets lock-screen idle timer every two seconds when locked and the screen is on. No wallpaper modifications. Not yet tested on physical hardware.
Disable DimMe before testing. Respring after installation. Test idle timeout and manual power button. Uninstall in Zebra or disable in iCleaner if needed. If necessary boot without Substrate tweaks (hold Volume Up while activating jailbreak/respring, depending on device).
Optional /var/mobile/Library/Preferences/com.ryuuranger.harryalwayson.plist keys: Enabled (bool, default true), UseCancel (bool, default false). Respring after edits. Unknown private selectors cause a no-op.
Workflow builds using iOS 10.3 SDK with an iOS 9.0 deployment target and verifies ARMv7 before publishing to zebra. This only validates packaging, not runtime compatibility.
