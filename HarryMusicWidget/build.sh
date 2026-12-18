#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
rm -rf stage out reference
mkdir -p stage/DEBIAN out reference
# Use the exact packaging layout of the known-working clock, not an assumed legacy layout.
git fetch origin zebra
git show FETCH_HEAD:debs/HarryHubClock_1.3.0_iphoneos-arm.deb > reference/clock.deb
dpkg-deb -x reference/clock.deb reference/root
find reference/root -type f | sort
python3 - <<'PY'
from pathlib import Path
import shutil
root=Path('reference/root')
entries=[p for p in root.rglob('*') if p.is_file() and p.name.lower() in ('widget.html','lockbackground.html','lockforeground.html','index.html')]
assert entries, 'No known widget entry found in clock package'
for parent in sorted(set(p.parent for p in entries)):
    dest=Path('stage')/parent.relative_to(root).parent/'Harry Music Widget Test'
    dest.mkdir(parents=True,exist_ok=True)
    for p in entries:
        if p.parent==parent: shutil.copyfile('Widget.html',dest/p.name)
    # Use documented legacy config.js editor instead of inherited settings.
    shutil.copyfile('config.js',dest/'config.js')
    # Preserve expected metadata shape, but never reuse clock preferences or scripts.
    for p in parent.iterdir():
        if p.is_file() and p.suffix.lower() in ('.plist','.json') and p.name.lower() not in ('options.plist','config.json'):
            import plistlib,json
            try:
                if p.suffix.lower()=='.plist':
                    obj=plistlib.loads(p.read_bytes())
                    if isinstance(obj,dict):
                        for k in list(obj):
                            if k.lower() in ('name','displayname','title'):obj[k]='Harry Music Widget Test'
                        if p.name.lower()=='widgetinfo.plist' and isinstance(obj,dict): obj['useOptionsPlist']=False
                        plistlib.dump(obj,(dest/p.name).open('wb'))
                else:
                    obj=json.loads(p.read_text())
                    if isinstance(obj,dict):
                        for k in list(obj):
                            if k.lower() in ('name','displayname','title'):obj[k]='Harry Music Widget Test'
                        # no clock-specific settings in the static test
                        for k in ('options','settings','preferences'):
                            if k in obj:obj[k]=[]
                        (dest/p.name).write_text(json.dumps(obj))
            except Exception as e: print('metadata skipped',p,e)
PY
cp control stage/DEBIAN/
dpkg-deb --root-owner-group -Zgzip --build stage out/HarryMusicWidget_1.1.3_iphoneos-arm.deb
dpkg-deb -c out/*.deb
