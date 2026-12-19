"""Build an English gettext resource from the reviewed offline catalog; never auto-translate."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from catalog_contract import validated_translations


def build(rows: list[dict], output: Path, require_complete: bool = True) -> int:
    entries = validated_translations(rows, require_complete)
    lines = ['msgid ""', 'msgstr ""', '"Project-Id-Version: PVZ-Adventure\\n"',
             '"Language: en\\n"', '"Content-Type: text/plain; charset=UTF-8\\n"',
             '"Content-Transfer-Encoding: 8bit\\n"', '']
    for key, target in entries:
        lines.extend(["msgid " + json.dumps(key, ensure_ascii=False),
                      "msgstr " + json.dumps(target, ensure_ascii=False), ""])
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    return len(entries)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("catalog", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--allow-incomplete", action="store_true", help="Development preview only")
    args = parser.parse_args()
    rows = json.loads(args.catalog.read_text(encoding="utf-8"))
    count = build(rows, args.output, not args.allow_incomplete)
    print(f"PASS: wrote {count} validated English translations to {args.output}")


if __name__ == "__main__":
    main()
