"""补全项目已有音效的源记录，不改写原项目素材。"""
from pathlib import Path
import hashlib, json
root = Path(__file__).parent  # 自己的音频目录。
source_file = root / "sources.json"  # 可机读来源清单。
entries = json.loads(source_file.read_text(encoding="utf-8"))
for item in entries:
    if item["name"].endswith(".wav"):
        item["kind"] = "published mechanical impacts and ratchets; recording method unspecified"
extra = [
    {"name":"project_impact.ogg", "author":"Kodack; Za-Games; project mix",
     "page":["https://freesound.org/people/Kodack/sounds/258195/","https://freesound.org/people/Za-Games/sounds/539968/"],
     "project_origin":"assets/adventure/zombies/arbiter_x/audio/impact_explosion.ogg"},
    {"name":"project_scrape.ogg", "author":"magnuswaker; project edit",
     "page":"https://freesound.org/people/magnuswaker/sounds/530075/",
     "project_origin":"assets/adventure/zombies/arbiter_x/audio/touchdown_scrape.ogg"}
]
for item in extra:
    data = (root/"sources"/item["name"]).read_bytes()
    item.update(license="CC0-1.0", bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
    if not any(old["name"] == item["name"] for old in entries):
        entries.append(item)
source_file.write_text(json.dumps(entries, ensure_ascii=False, indent=2), encoding="utf-8")
fetch = root/"fetch_sources.py"
fetch.write_text(fetch.read_text(encoding="utf-8").replace("recorded mechanical foley",
    "published mechanical impacts and ratchets; recording method unspecified"), encoding="utf-8")
print("Recorded 14 source files and explicit provenance.")
