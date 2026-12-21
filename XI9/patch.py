from pathlib import Path
import os, shutil
def edit(file,a,b):
    path=Path(file)
    s=path.read_text()
    assert a in s,a
    path.write_text(s.replace(a,b))
edit('Makefile','iphone:10.1:10.1','iphone:10.3:9.0')
edit('Makefile','armv7 armv7s arm64','armv7')
edit('Makefile','-Wl,-segalign,4000','-Wl,-ld_classic -Wl,-segalign,4000')
edit('Makefile','-fobjc-arc','-fobjc-arc -Wno-error -Wno-deprecated-declarations')
sdk=Path(os.environ['THEOS'])/'sdks/iPhoneOS10.3.sdk/usr/lib/libobjc.tbd'
if '_objc_msgSend_stret' not in sdk.read_text():edit(sdk,'_objc_msgSend,','_objc_msgSend, _objc_msgSend_stret,')
if Path('layout').exists():shutil.rmtree('layout')
Path('control').write_text("""Package: com.ryuuranger.xeninfo9
Name: XenInfo 9 (ARMv7 Test)
Version: 2.0.8-1
Architecture: iphoneos-arm
Author: JunesiPhone & Matchstic
Maintainer: Harry
Section: Tweaks
Depends: mobilesubstrate, firmware (>= 9.0), firmware (<< 10.0), com.matchstic.xenhtml
Conflicts: com.junesiphone.xeninfo
Provides: com.junesiphone.xeninfo
Description: Unofficial iOS 9 test. Disabled unless /var/mobile/Documents/XI9.once exists. Marker consumed before hooks. Do not remove other widgets or dependencies to install.
Homepage: https://github.com/JunesiPhone/XenInfo
""")
edit('Tweak/Tweak.xm','%ctor {','''#include <unistd.h>
%ctor {
    if (unlink("/var/mobile/Documents/XI9.once") != 0) return;
''')
for sel,default in [('currentDuration','0'),('currentElapsed','0'),('nowPlayingAppDisplayID','nil'),('currentNowPlayingInfo','nil')]:
    edit('Tweak/Music/XIMusic.m','[player '+sel+']','([player respondsToSelector:@selector('+sel+')] ? [player '+sel+'] : '+default+')')
