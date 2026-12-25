#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

PY=python3
"$PY" -c '' 2>/dev/null || PY=python

"$PY" - <<'PY'
import gzip, hashlib, io, lzma, pathlib, re, tarfile
from email.utils import formatdate

def read_control(path):
    data = path.read_bytes()
    if data[:8] != b"!<arch>\n":
        raise ValueError(path)
    pos = 8
    while pos + 60 <= len(data):
        name = data[pos:pos + 16].decode().strip().rstrip("/")
        size = int(data[pos + 48:pos + 58])
        body = data[pos + 60:pos + 60 + size]
        pos += 60 + size + size % 2
        if name.startswith("control.tar"):
            with tarfile.open(fileobj=io.BytesIO(body)) as tar:
                for member in tar:
                    if member.name.lstrip("./") == "control":
                        return tar.extractfile(member).read().decode().strip()
    raise ValueError(path)

entries = []
for deb in sorted(pathlib.Path("debs").glob("*.deb")):
    data = deb.read_bytes()
    control = read_control(deb)
    package = re.search(r"^Package: *(\S+)", control, re.M).group(1)
    icon = pathlib.Path("icons", f"{package}.png")
    if icon.exists() and not re.search(r"^Icon:", control, re.M):
        control += f"\nIcon: https://panedivitasei.github.io/repo/{icon.as_posix()}"
    entries.append("\n".join([
        control,
        f"Filename: {deb.as_posix()}",
        f"Size: {len(data)}",
        f"MD5sum: {hashlib.md5(data).hexdigest()}",
        f"SHA256: {hashlib.sha256(data).hexdigest()}",
    ]))
if not entries:
    raise FileNotFoundError("debs")

packages = ("\n\n".join(entries) + "\n").encode()
indexes = {
    "Packages": packages,
    "Packages.gz": gzip.compress(packages, 9, mtime=0),
    "Packages.xz": lzma.compress(packages),
}
for name, data in indexes.items():
    pathlib.Path(name).write_bytes(data)

release = [
    "Origin: panedivitasei",
    "Label: panedivitasei",
    "Suite: stable",
    "Version: 1.0",
    "Codename: ios",
    "Architectures: iphoneos-arm64 iphoneos-arm64e",
    "Components: main",
    "Description: panedivitasei",
    f"Date: {formatdate(usegmt=True)}",
    "SHA256:",
]
release += [f" {hashlib.sha256(d).hexdigest()} {len(d)} {n}" for n, d in indexes.items()]
pathlib.Path("Release").write_bytes(("\n".join(release) + "\n").encode())
PY
