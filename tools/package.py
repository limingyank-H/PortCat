"""Collect local build outputs for a release. Run in the repository root."""
import hashlib
import shutil
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

out = Path("downloads")
out.mkdir(exist_ok=True)
mac = out / "PortCat-macOS-Universal.zip"
win = out / "PortCat-Windows.zip"
shutil.copyfile(Path("build") / mac.name, mac)
with ZipFile(win, "w", compression=ZIP_DEFLATED, compresslevel=9) as z:
    z.write("build/PortCat.exe", "PortCat/PortCat.exe")
    z.write("LICENSE", "PortCat/LICENSE.txt")
    z.writestr("PortCat/START.txt",Path("windows/START.txt").read_text(encoding="utf8").replace("\n","\r\n").encode("utf-8-sig"))
lines = []
for path in (mac, win):
    with ZipFile(path) as z:
        assert z.testzip() is None
        assert all(".." not in Path(name).parts and not Path(name).is_absolute() for name in z.namelist())
    lines.append(hashlib.sha256(path.read_bytes()).hexdigest()+"  "+path.name+"\n")
(out / "SHA256SUMS.txt").write_text("".join(lines),encoding="ascii")
print("".join(lines),end="")
