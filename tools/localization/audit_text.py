"""Offline source inventory, not a blind translation or replacement tool."""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import re
from pathlib import Path

from catalog_contract import merge_catalog

ROOT = Path(__file__).resolve().parents[2]
ROOTS = ("scripts", "scenes", "resources", "data", "level_game_para", "animation", "assets")
EXTENSIONS = {".gd", ".tscn", ".tres", ".json", ".txt", ".svg", ".gdshader", ".gdshaderinc"}
HAN = re.compile(r"[\u3400-\u9fff]")
# Preserve complete multiline GDScript strings, including embedded BBCode.
TOKEN = re.compile(r'(?P<comment>#[^\n]*)|(?P<quoted>["]{3}[\s\S]*?["]{3}|[\x27]{3}[\s\S]*?[\x27]{3}|"(?:\\.|[^"\\])*"|\x27(?:\\.|[^\x27\\])*\x27)')
LITERAL_CALL = re.compile(r'Global\.localization\.(text|format_text|revision_text)\(\s*("(?:\\.|[^"\\])*")\s*,\s*("(?:\\.|[^"\\])*")')


def decode(path: Path) -> str:
    data = path.read_bytes()
    return data.decode("utf-16" if data.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig")


def candidates(path: Path, content: str):
    """Return location-bearing candidates; Chinese schema keys and IDs still need review."""
    suffix = path.suffix.lower()
    if suffix in {".gd", ".tscn", ".tres", ".json", ".gdshader", ".gdshaderinc"}:
        for match in TOKEN.finditer(content):
            quoted = match.group("quoted")
            if quoted and HAN.search(quoted):
                raw = quoted[3:-3] if quoted.startswith(('"""', "\x27\x27\x27")) else quoted[1:-1]
                yield content.count("\n", 0, match.start()) + 1, raw, "quoted_candidate"
    else:
        for i, line in enumerate(content.splitlines(), 1):
            if HAN.search(line):
                yield i, line.strip(), "svg_review" if suffix == ".svg" else "text_candidate"


def merge_literal_messages(messages: dict[str, str], content: str) -> None:
    """Static exact-key calls supplement the runtime catalog; reject conflicting source text."""
    for match in LITERAL_CALL.finditer(content):
        mode, raw_key, raw_source = match.groups()
        key, source = json.loads(raw_key), json.loads(raw_source)
        if mode == "revision_text":
            key += "." + hashlib.sha256(source.encode("utf-8")).hexdigest()
        if not source:
            continue
        if key in messages and messages[key] != source:
            raise ValueError(f"Conflicting source for {key}")
        messages[key] = source


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime", type=Path, required=True, help="Isolated exporter JSON")
    parser.add_argument("--output", type=Path, default=ROOT / ".godot/localization-audit")
    parser.add_argument("--base-catalog", type=Path, help="Reviewed source catalog to merge without losing unchanged translations")
    args = parser.parse_args()
    messages = json.loads(args.runtime.read_text(encoding="utf-8"))
    output = args.output
    output.mkdir(parents=True, exist_ok=True)
    counts = collections.Counter()
    unique = set()
    files = 0
    undecoded = []
    with (output / "candidates.jsonl").open("w", encoding="utf-8", newline="\n") as out:
        for directory in ROOTS:
            for path in sorted((ROOT / directory).rglob("*")):
                if not path.is_file() or path.suffix.lower() not in EXTENSIONS:
                    continue
                try:
                    content = decode(path)
                except (OSError, UnicodeError):
                    undecoded.append(path.relative_to(ROOT).as_posix())
                    continue
                files += 1
                relative = path.relative_to(ROOT).as_posix()
                if path.suffix.lower() == ".gd":
                    merge_literal_messages(messages, content)
                for line, value, category in candidates(path, content):
                    counts[relative.split("/")[0]] += 1
                    unique.add(value)
                    out.write(json.dumps({"path": relative, "line": line, "text": value, "classification": category}, ensure_ascii=False) + "\n")
    # Runtime-ready entries are separated from the broad review inventory.
    catalog_path = output / "source_catalog.json"
    previous_path = args.base_catalog or catalog_path
    if args.base_catalog and not previous_path.is_file():
        raise FileNotFoundError(previous_path)
    previous = json.loads(previous_path.read_text(encoding="utf-8")) if previous_path.is_file() else []
    catalog, obsolete = merge_catalog(messages, previous)
    if obsolete:
        # Keep old reviewed text for human reconciliation; never apply it to changed sources.
        archive_path = output / "obsolete_translations.json"
        archive = json.loads(archive_path.read_text(encoding="utf-8")) if archive_path.is_file() else []
        unique_old = {(row["key"], row["zh_CN"], row["en"]): row for row in archive + obsolete}
        archive_path.write_text(json.dumps(list(unique_old.values()), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (output / "source_catalog.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    stats = {"scanned_files": files, "candidate_occurrences": sum(counts.values()), "unique_candidates": len(unique),
             "keyed_messages": len(catalog), "translated_messages": sum(bool(row["en"].strip()) for row in catalog),
             "obsolete_translations": len(obsolete), "by_root": dict(counts), "undecoded": undecoded}
    (output / "audit_summary.json").write_text(json.dumps(stats, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(stats, ensure_ascii=False))


if __name__ == "__main__":
    main()
