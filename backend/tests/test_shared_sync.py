"""The mobile app ships copies of /shared/*.json as assets. They must stay byte-identical."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_mobile_shared_assets_match_source():
    src = sorted((ROOT / "shared").glob("*.json"))
    assert src, "no shared JSON files found"
    for f in src:
        copy = ROOT / "mobile" / "assets" / "shared" / f.name
        assert copy.exists(), f"missing mobile copy of {f.name}; run mobile/tool/sync_shared.sh"
        assert copy.read_bytes().replace(b"\r\n", b"\n") == f.read_bytes().replace(b"\r\n", b"\n"), (
            f"{f.name} drifted from shared/; run mobile/tool/sync_shared.sh"
        )
