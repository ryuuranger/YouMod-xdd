# HarryMusicFix
Experimental iOS 9 ARMv7 landscape-only SpringBoard patch. Moves existing media controls 28 points above bottom, hides lockscreen wallpaper blur and now-playing plugin artwork where present. No custom player or preference pane. Uses runtime checks and restores changes outside landscape music mode. Disable competing music tweaks before testing. Private API references: https://github.com/coolstar/iOS-9.3-SpringBoard-Headers (SBLockScreenView, SBLockScreenViewController). Not device-tested. Uninstall via Zebra if needed.

Version 0.2.0 adds a 90-point album thumbnail, 20-point spacing and centers the combined group when sufficient width is available. Artwork from MediaRemote or native plugin fallback. No new player. Previous .deb retained.

0.2.1: handle full-width iPad media containers, native media info artwork fallback, and scoped lockscreen dim overlays. Does not change hardware brightness or idle timer.

0.2.2: position actual controls after native layout and scope wallpaper alpha override to landscape music lockscreen; remove zoom-overlay requester that could trigger layout resets.
