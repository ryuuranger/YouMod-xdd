#!/usr/bin/env python3
"""Generate an AltStore feed only after an authorized release is available."""
import argparse, datetime, json, plistlib, struct, zipfile
from pathlib import Path
from package_xdd import commands

def inspect(ipa):
    entitlements=set();privacy={};main=None
    with zipfile.ZipFile(ipa) as z:
        if z.testzip(): raise ValueError("Invalid IPA")
        for n in z.namelist():
            if not n.startswith("Payload/") or not n.endswith((".app/Info.plist",".appex/Info.plist")): continue
            info=plistlib.loads(z.read(n))
            if n.count("/")==2:
                if main is not None: raise ValueError("Multiple main apps")
                main=info
            for k,v in info.items():
                if "UsageDescription" in k and isinstance(v,str): privacy[k]=v
            b=z.read(n.rsplit("/",1)[0]+"/"+info["CFBundleExecutable"])
            for cmd,off,length in commands(b):
                if cmd!=0x1d: continue
                pos,size=struct.unpack_from("<II",b,off+8);sig=b[pos:pos+size]
                if not sig: continue
                if len(sig)<12 or struct.unpack_from(">I",sig)[0]!=0xfade0cc0: raise ValueError("Unknown signature")
                count=struct.unpack_from(">I",sig,8)[0];xml=False;der=False
                for i in range(count):
                    _,offset=struct.unpack_from(">II",sig,12+i*8)
                    magic,sz=struct.unpack_from(">II",sig,offset)
                    if offset+sz>len(sig): raise ValueError("Invalid signature blob")
                    if magic==0xfade7171:
                        entitlements.update(plistlib.loads(sig[offset+8:offset+sz]).keys());xml=True
                    elif magic==0xfade7172: der=True
                if der and not xml: raise ValueError("Unsupported DER-only entitlements")
    if main is None: raise ValueError("No main app")
    entitlements.difference_update({"application-identifier","com.apple.developer.team-identifier","com.app.developer.team-identifier"})
    return main,{"entitlements":sorted(entitlements),"privacy":privacy}

def main():
    p=argparse.ArgumentParser();p.add_argument("ipa",type=Path);p.add_argument("--repo",required=True);p.add_argument("--tag",required=True);p.add_argument("--key",required=True);p.add_argument("--sequence",type=int,required=True);p.add_argument("--icon-url",required=True);p.add_argument("--output",type=Path,default=Path("apps.json"));a=p.parse_args()
    info,perms=inspect(a.ipa)
    old=json.loads(a.output.read_text()) if a.output.exists() else {}
    url=f"https://github.com/{a.repo}/releases/download/{a.tag}/{a.ipa.name}"
    entry={"version":info["CFBundleShortVersionString"],"buildVersion":info["CFBundleVersion"],"date":datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),"localizedDescription":"YouMod-xdd: independent volume up to 200%, speaker button and playback speed up to 4x. Re-sign before installing.","downloadURL":url,"size":a.ipa.stat().st_size,"minOSVersion":info.get("MinimumOSVersion","17.0")}
    prior=old.get("apps",[{}])[0] if old.get("apps") else {}
    versions=[entry]+([v for v in prior.get("versions",[]) if v["downloadURL"]!=url][:2] if prior.get("appPermissions")==perms and prior.get("bundleIdentifier")==info["CFBundleIdentifier"] else [])
    app={"name":"YouMod-xdd","bundleIdentifier":info["CFBundleIdentifier"],"developerName":"YouMod / XDD","subtitle":"Playback customization","localizedDescription":"Modified YouMod base with open-source XDD playback add-ons. Not an official YouTube release.","iconURL":a.icon_url,"tintColor":"FF0000","screenshots":[],"versions":versions,"appPermissions":perms,"version":entry["version"],"versionDate":entry["date"],"versionDescription":entry["localizedDescription"],"downloadURL":url,"size":entry["size"]}
    data={"name":"YouMod-xdd","identifier":"com.ryuuranger.xdd.source","sourceURL":f"https://raw.githubusercontent.com/{a.repo}/main/apps.json","iconURL":a.icon_url,"apps":[app],"news":[],"xddSequence":a.sequence,"xddKey":a.key}
    tmp=a.output.with_suffix(".tmp");tmp.write_text(json.dumps(data,indent=2)+"\n");tmp.replace(a.output)
if __name__=="__main__": main()
