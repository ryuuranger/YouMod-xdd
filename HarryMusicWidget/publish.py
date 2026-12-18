import bz2, gzip, hashlib, pathlib, re, subprocess, sys
from email.utils import formatdate
repo = pathlib.Path(sys.argv[1])
deb = pathlib.Path(sys.argv[2])
data = deb.read_bytes()
fields = subprocess.check_output(["dpkg-deb", "-f", str(deb)], text=True).strip()
pkg = subprocess.check_output(["dpkg-deb", "-f", str(deb), "Package"], text=True).strip()
assert pkg == "com.ryuuranger.harrymusicwidget"
assert subprocess.check_output(["dpkg-deb", "-f", str(deb), "Architecture"], text=True).strip() == "iphoneos-arm"
dest = repo / "debs" / deb.name
dest.parent.mkdir(exist_ok=True)
dest.write_bytes(data)
index = repo / "Packages"
existing = index.read_text()
stanzas = [s for s in re.split(r"\n\s*\n", existing.strip()) if s.strip() and not re.search(r"^Package: " + re.escape(pkg) + r"$", s, re.M)]
stanzas.append(fields + "\nFilename: debs/" + deb.name + "\nSize: " + str(len(data)) + "\n" + "\n".join(k + ": " + hashlib.new(a, data).hexdigest() for k, a in [("MD5sum","md5"),("SHA1","sha1"),("SHA256","sha256")]))
raw = ("\n\n".join(stanzas) + "\n\n").encode()
index.write_bytes(raw)
(repo / "Packages.gz").write_bytes(gzip.compress(raw, mtime=0))
(repo / "Packages.bz2").write_bytes(bz2.compress(raw))
release = repo / "Release"
header = re.split(r"(?m)^MD5Sum:\s*$", release.read_text(), maxsplit=1)[0].strip()
header = re.sub(r"(?m)^Date:.*$", "Date: " + formatdate(usegmt=True), header)
files = [repo / n for n in ("Packages", "Packages.bz2", "Packages.gz")]
parts = [header]
for k,a in [("MD5Sum","md5"),("SHA1","sha1"),("SHA256","sha256"),("SHA512","sha512")]:
    parts.append(k + ":\n" + "\n".join(" " + hashlib.new(a,p.read_bytes()).hexdigest() + " " + str(p.stat().st_size) + " " + p.name for p in files))
release.write_text("\n".join(parts) + "\n")
