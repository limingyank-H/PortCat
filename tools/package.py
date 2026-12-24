"""Collect local build outputs for a release. Run in the repository root."""
import hashlib
import shutil
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

out = Path("downloads")
out.mkdir(exist_ok=True)
mac = out / "PortLamp-macOS-Universal.zip"
win = out / "PortLamp-Windows.zip"
shutil.copyfile(Path("build") / mac.name, mac)
with ZipFile(win, "w", compression=ZIP_DEFLATED, compresslevel=9) as z:
    z.write("build/PortLamp.exe", "PortLamp/PortLamp.exe")
    z.write("LICENSE", "PortLamp/LICENSE.txt")
    z.writestr("PortLamp/START.txt",Path("windows/START.txt").read_text(encoding="utf8").replace("\n","\r\n").encode("utf-8-sig"))
# Compatibility for direct downloads shared before the rebrand.
for package in (mac,win):
    shutil.copyfile(package, out / package.name.replace("PortLamp-", "PortCat-"))
lines = []
for path in (mac, win):
    with ZipFile(path) as z:
        assert z.testzip() is None
        assert all(".." not in Path(name).parts and not Path(name).is_absolute() for name in z.namelist())
    lines.append(hashlib.sha256(path.read_bytes()).hexdigest()+"  "+path.name+"\n")
(out / "SHA256SUMS.txt").write_text("".join(lines),encoding="ascii")
print("".join(lines),end="")
