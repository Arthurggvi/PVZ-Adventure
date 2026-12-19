"""Offline catalog contract: preserve reviewed translations and validate formatting tokens."""
from __future__ import annotations

import collections
import re

PRINTF = re.compile(r"%(?:[-+#0]*)(?:[0-9]+|\*)?(?:\.(?:[0-9]+|\*))?[diouxXfFeEgGcsvb]|%%")
NAMED = re.compile(r"(?<!\{)\{([A-Za-z_][A-Za-z0-9_.]*)\}(?!\})")


def validate_format(source: str, target: str) -> None:
    """Godot's percent formatter consumes positional arguments in source order."""
    source_tokens = PRINTF.findall(source)
    if any(token != "%%" for token in source_tokens) and source_tokens != PRINTF.findall(target):
        raise ValueError(f"printf placeholder mismatch: {source_tokens!r} vs {PRINTF.findall(target)!r}")
    if collections.Counter(NAMED.findall(source)) != collections.Counter(NAMED.findall(target)):
        raise ValueError("named placeholder mismatch")


def merge_catalog(messages: dict[str, str], previous: list[dict]) -> tuple[list[dict], list[dict]]:
    """Keep translations only for the exact same key and source. Return stale rows separately."""
    indexed: dict[str, dict] = {}
    for row in previous:
        key = row["key"]
        if key in indexed:
            raise ValueError(f"duplicate previous catalog key: {key}")
        indexed[key] = row
    result: list[dict] = []
    obsolete: list[dict] = []
    for key in sorted(messages):
        source = messages[key]
        old = indexed.pop(key, {})
        target = old.get("en", "")
        if old.get("zh_CN") != source:
            if target:
                obsolete.append(old)
            target = ""
        result.append({"key": key, "zh_CN": source, "en": target})
    obsolete.extend(row for row in indexed.values() if row.get("en", ""))
    return result, obsolete


def validated_translations(rows: list[dict], require_complete: bool = True) -> list[tuple[str, str]]:
    """Produce validated unique key/value pairs; blank entries are not installed."""
    result: list[tuple[str, str]] = []
    seen: set[str] = set()
    missing: list[str] = []
    for row in rows:
        key, source, target = row["key"], row["zh_CN"], row.get("en", "")
        if not isinstance(key, str) or not key or key in seen:
            raise ValueError(f"invalid or duplicate key: {key!r}")
        if not isinstance(source, str) or not isinstance(target, str):
            raise ValueError(f"non-string catalog field: {key}")
        seen.add(key)
        if not target.strip():
            missing.append(key)
            continue
        try:
            validate_format(source, target)
        except ValueError as error:
            raise ValueError(f"{key}: {error}") from error
        result.append((key, target))
    if require_complete and missing:
        raise ValueError(f"{len(missing)} untranslated keys; first: {missing[:5]}")
    if not result:
        raise ValueError("catalog contains no translated entries")
    return sorted(result)
