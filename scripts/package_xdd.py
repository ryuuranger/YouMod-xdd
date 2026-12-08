#!/usr/bin/env python3
"""Package a compatible, authorized base IPA with the compiled XDD add-ons."""
import argparse, io, plistlib, shutil, struct, subprocess, tempfile, zipfile
from pathlib import Path

def commands(b):
    if len(b)<32 or struct.unpack_from("<I",b)[0]!=0xfeedfacf:
        raise ValueError("Expected thin 64-bit Mach-O")
    n,size=struct.unpack_from("<II",b,16)
    off=32
    for _ in range(n):
        cmd,length=struct.unpack_from("<II",b,off)
        if length<8 or length%8 or off+length>32+size: raise ValueError("Invalid command")
        yield cmd,off,length
        off+=length
    if off!=32+size: raise ValueError("Invalid command size")

def cstring(b,off,length):
    idx=struct.unpack_from("<I",b,off+8)[0]
    return bytes(b[off+idx:off+length]).split(b"\0",1)[0],idx

def fix_dylib(b,name):
    b=bytearray(b)
    for cmd,off,length in list(commands(b)):
        if cmd not in (0xd,0xc,0x80000018): continue
        old,idx=cstring(b,off,length)
        new=b"@rpath/"+name.encode() if cmd==0xd else (b"@rpath/CydiaSubstrate.framework/CydiaSubstrate" if old==b"/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate" else old)
        if len(new)+1>length-idx: raise ValueError("No room for dylib path")
        b[off+idx:off+length]=new+b"\0"*(length-idx-len(new))
    return b

def inject(b,names):
    b=bytearray(b); n,size=struct.unpack_from("<II",b,16)
    offsets=[]; loaded=set()
    for cmd,off,length in commands(b):
        if cmd==0x2c and struct.unpack_from("<I",b,off+16)[0]!=0: raise ValueError("Encrypted base is unsupported")
        if cmd in (0xc,0x80000018): loaded.add(cstring(b,off,length)[0])
        if cmd==0x19:
            for j in range(struct.unpack_from("<I",b,off+64)[0]):
                pos=struct.unpack_from("<I",b,off+72+j*80+48)[0]
                if pos: offsets.append(pos)
    new=[]
    for name in names:
        path=b"@rpath/"+name.encode()+b"\0"
        if path[:-1] in loaded: continue
        length=(24+len(path)+7)//8*8
        new.append(struct.pack("<IIIIII",0x80000018,length,24,0,0,0)+path+b"\0"*(length-24-len(path)))
    extra=b"".join(new); start=32+size
    if not offsets or start+len(extra)>min(offsets) or any(b[start:start+len(extra)]): raise ValueError("Insufficient empty load-command space")
    b[start:start+len(extra)]=extra
    struct.pack_into("<II",b,16,n+len(new),size+len(extra))
    list(commands(b)); return b

def package(base,tweaks,output,build):
    if output.exists(): raise ValueError("Output already exists")
    with tempfile.TemporaryDirectory() as td, zipfile.ZipFile(tweaks) as az, zipfile.ZipFile(base) as src:
        root=Path(td); payloads={}
        for name,pkg in [("YouSpeed","com.ps.youspeed_"),("VolumeBoostYT","com.vasirakcalgux.volumeboostyt_")]:
            matches=[x for x in az.namelist() if x.startswith("packages/"+pkg) and x.endswith(".deb")]
            if len(matches)!=1: raise ValueError("Expected exactly one package: "+pkg)
            deb=root/(name+".deb");deb.write_bytes(az.read(matches[0]));dest=root/name;dest.mkdir()
            subprocess.run(["dpkg-deb","-x",str(deb),str(dest)],check=True)
            dylibs=list(dest.rglob(name+".dylib"))
            if len(dylibs)!=1: raise ValueError("Missing dylib "+name)
            payloads["Frameworks/"+name+".dylib"]=fix_dylib(dylibs[0].read_bytes(),name+".dylib")
            for bundle in dest.rglob(name+".bundle"):
                for f in bundle.rglob("*"):
                    if f.is_file(): payloads[bundle.name+"/"+f.relative_to(bundle).as_posix()]=f.read_bytes()
        candidates=[n for n in src.namelist() if n.startswith("Payload/") and n.endswith(".app/Info.plist") and n.count("/")==2]
        if len(candidates)!=1: raise ValueError("Expected one app")
        info=plistlib.loads(src.read(candidates[0]));prefix=candidates[0].rsplit("/",1)[0]+"/"
        exe=prefix+info["CFBundleExecutable"]
        for req in ["Frameworks/YouMod.dylib","Frameworks/YTVideoOverlay.dylib","Frameworks/CydiaSubstrate.framework/CydiaSubstrate"]:
            if prefix+req not in src.namelist(): raise ValueError("Base missing "+req)
        if b"registerTweak:metadata:" not in src.read(prefix+"Frameworks/YTVideoOverlay.dylib"): raise ValueError("Incompatible overlay")
        payloads={prefix+k:v for k,v in payloads.items()}
        payloads[exe]=inject(src.read(exe),["YouSpeed.dylib","VolumeBoostYT.dylib"])
        info["CFBundleVersion"]=build;payloads[candidates[0]]=plistlib.dumps(info)
        with zipfile.ZipFile(output,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=3,allowZip64=True) as out:
            for zi in src.infolist():
                if zi.filename in payloads: out.writestr(zi,payloads.pop(zi.filename),compresslevel=3)
                else:
                    with src.open(zi) as r,out.open(zi,"w") as w: shutil.copyfileobj(r,w,1024*1024)
            for path,data in payloads.items():
                zi=zipfile.ZipInfo(path);zi.compress_type=zipfile.ZIP_DEFLATED;zi.create_system=3
                zi.external_attr=(0o100755 if path.endswith(".dylib") else 0o100644)<<16
                out.writestr(zi,data,compresslevel=3)
    with zipfile.ZipFile(output) as z:
        if z.testzip(): raise ValueError("Invalid output archive")
    return info

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("base",type=Path);p.add_argument("tweaks",type=Path);p.add_argument("output",type=Path);p.add_argument("--build-version",required=True)
    a=p.parse_args();package(a.base,a.tweaks,a.output,a.build_version)
