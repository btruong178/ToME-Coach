#!/usr/bin/env python3
# [Overview] Package the Lua files in tome-coach/ into tome-coach.teaa.
# Preserve the addon directory structure and print the finished archive's path.

"""Build the .teaa archive (ZIP with init.lua at its root)."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

# [Setup] Locate the addon source and output archive relative to this script.
root = Path(__file__).resolve().parent
source = root / "tome-coach"
dest = root / "tome-coach.teaa"

# [Build] Preserve Lua file paths relative to the addon so init.lua stays at the archive root.
with ZipFile(dest, "w", ZIP_DEFLATED) as archive:
    for path in sorted(source.rglob("*.lua")):
        archive.write(path, path.relative_to(source).as_posix())

# [Report] Print the archive path.
print(dest)
