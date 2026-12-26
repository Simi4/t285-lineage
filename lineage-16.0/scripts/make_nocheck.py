#!/usr/bin/env python3
import glob
import os
import sys
import zipfile

src = sys.argv[1]
dst = src.replace(".zip", "-nocheck.zip")
sig_files = {"META-INF/MANIFEST.MF", "META-INF/CERT.SF", "META-INF/CERT.RSA", "META-INF/CERT.DSA"}

with zipfile.ZipFile(src, "r") as zin, zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_STORED) as zout:
    for item in zin.infolist():
        name = item.filename
        if name in sig_files or (name.startswith("META-INF/") and name.endswith((".SF", ".RSA", ".DSA"))):
            continue
        data = zin.read(name)
        if name == "META-INF/com/google/android/updater-script":
            lines = [l for l in data.decode("utf-8").splitlines() if not l.startswith("assert(getprop(")]
            data = ("\n".join(lines) + "\n").encode("utf-8")
        zout.writestr(item, data)

with zipfile.ZipFile(dst, "r") as z:
    assert z.testzip() is None
    assert b"assert(getprop(" not in z.read("META-INF/com/google/android/updater-script")
print(f"OK: {dst} ({os.path.getsize(dst)/1024/1024:.1f} MB)")
