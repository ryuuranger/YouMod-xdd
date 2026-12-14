#!/usr/bin/env python3
"""Embed a prepared OpenYoutubeAndShorts Safari extension into a personal IPA.
The supplied IPA must already include the desired playback tweaks.
AltStore must re-sign the app and retain the extension.
"""
import argparse,json,plistlib,re,shutil,stat,zipfile
from pathlib import Path,PurePosixPath

def embed(base,extension,output):
    with zipfile.ZipFile(base) as src,zipfile.ZipFile(extension) as ext:
        if ext.testzip(): raise ValueError("Corrupt extension archive")
        apps=[n for n in src.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist",n)]
        if len(apps)!=1: raise ValueError("Expected one main app")
        info=plistlib.loads(src.read(apps[0]))
        root=apps[0].rsplit("/",1)[0]+"/"
        candidates=[]
        for n in ext.namelist():
            if re.fullmatch(r"[^/]+\.appex/Info\.plist",n):
                p=plistlib.loads(ext.read(n))
                if p.get("NSExtension",{}).get("NSExtensionPointIdentifier")=="com.apple.Safari.web-extension":
                    candidates.append((n,p))
        if len(candidates)!=1: raise ValueError("Expected one Safari extension")
        n,p=candidates[0]; prefix=n.rsplit("/",1)[0]+"/"
        executable=p["CFBundleExecutable"]
        if "/" in executable or ext.read(prefix+executable)[:4] not in (b"\xcf\xfa\xed\xfe",b"\xca\xfe\xba\xbe",b"\xca\xfe\xba\xbf"): raise ValueError("Unexpected extension executable")
        manifest=json.loads(ext.read(prefix+"manifest.json"))
        if manifest["manifest_version"] not in (2,3): raise ValueError("Invalid manifest")
        p.update(CFBundleIdentifier=info["CFBundleIdentifier"]+".XDDOpenYoutubeAndShorts",CFBundleDisplayName="Open in YouTube",CFBundleShortVersionString=info["CFBundleShortVersionString"],CFBundleVersion=info["CFBundleVersion"])
        dest=root+"PlugIns/"+prefix
        removed=[]
        for n in src.namelist():
            if re.fullmatch(re.escape(root)+r"PlugIns/[^/]+\.appex/Info\.plist",n):
                old=plistlib.loads(src.read(n))
                if old.get("NSExtension",{}).get("NSExtensionPointIdentifier")=="com.apple.Safari.web-extension":
                    removed.append(n.rsplit("/",1)[0]+"/")
        with zipfile.ZipFile(output,"x",compression=zipfile.ZIP_DEFLATED,compresslevel=3) as out:
            for z in src.infolist():
                if any(z.filename.startswith(x) for x in removed): continue
                with src.open(z) as r,out.open(z,"w") as w: shutil.copyfileobj(r,w,1024*1024)
            for z in ext.infolist():
                if not z.filename.startswith(prefix) or z.is_dir(): continue
                rel=z.filename[len(prefix):]; parts=PurePosixPath(rel).parts
                if not parts or ".." in parts or rel.startswith("/") or "\\" in rel or stat.S_ISLNK(z.external_attr>>16): raise ValueError("Unsafe extension path")
                if "_CodeSignature" in parts or rel=="embedded.mobileprovision": continue
                target=zipfile.ZipInfo(dest+rel);target.create_system=3;target.compress_type=zipfile.ZIP_DEFLATED
                target.external_attr=(0o100755 if rel==executable else 0o100644)<<16
                out.writestr(target,plistlib.dumps(p) if rel=="Info.plist" else ext.read(z),compresslevel=3)
    with zipfile.ZipFile(output) as z:
        if z.testzip(): raise ValueError("Corrupt output archive")
        assert z.read(dest+executable)
    print(output,output.stat().st_size,"bytes; re-sign with AltStore")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("base","extension","output"): p.add_argument(k,type=Path)
    a=p.parse_args();embed(a.base,a.extension,a.output)
