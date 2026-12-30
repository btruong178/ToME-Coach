#!/usr/bin/env python3
# [Overview] Run each test_*.lua file under tests/ in a separate Lua process.
# Report all results and return a nonzero status if any file fails or none are found.

"""Discover and run standalone Lua tests from the tests directory."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
TESTS = ROOT / "tests"


# [Main] Run the Lua test suite and return its exit status.
def main() -> int:
    # [Setup] Locate the requested Lua interpreter, defaulting to LuaJIT.
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", default="luajit",
                        help="Lua executable to use (default: luajit).")
    args = parser.parse_args()

    interpreter = shutil.which(args.lua)
    if not interpreter:
        parser.error(f"Lua executable not found: {args.lua}")

    # [Discovery] Find test files recursively and sort them for a consistent run order.
    tests = sorted(path for path in TESTS.rglob("test_*.lua") if path.is_file())
    if not tests:
        print("No test_*.lua files found in tests/.", file=sys.stderr)
        return 1

    # [Execution] Run each file in a separate Lua process from the repository root.
    failed = []
    for test in tests:
        name = test.relative_to(ROOT).as_posix()
        print(f"Running {name}", flush=True)
        result = subprocess.run([interpreter, str(test)], cwd=ROOT)
        if result.returncode != 0:
            failed.append(name)
            print(f"FAIL: {name} (exit {result.returncode})", flush=True)
        else:
            print(f"PASS: {name}", flush=True)

    # [Report] Summarize the results and list any failed files.
    print(f"\n{len(tests) - len(failed)}/{len(tests)} test files passed.")
    if failed:
        print("Failed tests:", *failed, sep="\n  ")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
