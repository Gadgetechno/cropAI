"""Copy the single-source-of-truth JSON files from /shared into the Flutter assets.

Cross-platform replacement for sync_shared.sh (which needs a POSIX shell and `cp`; running it from
PowerShell/cmd on Windows fails with exit code 127 "command not found").

  python mobile/tool/sync_shared.py          # copy
  python mobile/tool/sync_shared.py --check  # exit 1 if the copies drifted (CI)

Backend tests fail if these copies drift (backend/tests/test_shared_sync.py).
"""

import argparse
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "shared"
DST = ROOT / "mobile" / "assets" / "shared"


def _norm(b: bytes) -> bytes:
    return b.replace(b"\r\n", b"\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="only verify, do not copy")
    args = ap.parse_args()

    files = sorted(SRC.glob("*.json"))
    if not files:
        print(f"no JSON files in {SRC}", file=sys.stderr)
        return 1

    if args.check:
        drifted = [f.name for f in files
                   if not (DST / f.name).is_file() or _norm((DST / f.name).read_bytes()) != _norm(f.read_bytes())]
        if drifted:
            print("drifted: " + ", ".join(drifted), file=sys.stderr)
            return 1
        print("shared assets in sync")
        return 0

    DST.mkdir(parents=True, exist_ok=True)
    for f in files:
        shutil.copyfile(f, DST / f.name)
    print("synced: " + ", ".join(f.name for f in files))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
