"""Build a debug-only English preview from exact source matches in the tracked memory."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from build_english import build
from catalog_contract import merge_catalog


ROOT = Path(__file__).resolve().parents[2]
MEMORY = ROOT / "tools/localization/english/reviewed_catalog.json"
OUTPUT = ROOT / "tests/localization/english_preview.po"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--catalog", type=Path,
        default=ROOT / ".godot/localization-audit/source_catalog.json",
    )
    args = parser.parse_args()
    current = json.loads(args.catalog.read_text(encoding="utf-8"))
    previous = json.loads(MEMORY.read_text(encoding="utf-8"))
    sources = {row["key"]: row["zh_CN"] for row in current}
    if len(sources) != len(current):
        raise ValueError("duplicate source keys")
    rows, obsolete = merge_catalog(sources, previous)
    count = build(rows, OUTPUT, require_complete=False)
    print(f"PASS: preview {count}/{len(rows)}; stale={len(obsolete)}")
    if obsolete:
        print("Stale translations excluded; regenerate or review their sources.")


if __name__ == "__main__":
    main()
