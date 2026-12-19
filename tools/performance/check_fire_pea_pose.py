"""Check the shipped fire-pea pose against its source art and restore a missing compiled resource."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REFERENCE = ROOT / "docs/adventure/performance_baselines/projectile_gpu_lab_20261202/native_visual_candidate.json"
SOURCES = {
    "shaders/adventure/torchwood_flame_color.gdshaderinc": "732d0772d2e2b156d0436395ee5bc9ea7dc7a8cc6a05a0f7b4a67fd78cd6c752",
    "resources/fx/fire_pea_pose_ink.tres": "c2005571c7474a7862b7cd1a9383cfc0437358a6ed103e34708395b62f0a7455",
    "scenes/fx/fire_pea_flight_parts.tscn": "ec0aeaa298bb2ab5fa1cc50c4386c08412975942e7c20e24e35ca3c9044a120d",
    "scripts/fx/bullet_effect/fire_pea_flight_pose.gd": "d858d28a19f494ac4f06b14af26ab3b3d7e3c22e68e34a9a1e1c6fa06c79e9f2",
    "shaders/adventure/fire_pea_native_pose.gdshader": "fe58fb45fb68daf27dfe2ab6ebe3c3ceb60155b3828f27494acad55f959a1992",
    "assets/reanim/FirePea_spark.png": "ca5b6c467fbd539f2c92457ee42d82944f1200ef1fd40232c5098a33bd1a586d",
    "assets/reanim/FirePea_flame1.png": "39a6b88c5916129f53b6a72461bd64bc0a3e7a68be3234d13dd8cc0df19c65d3",
    "assets/reanim/FirePea.png": "a7e2698851015ceab73e7b57313ef35b0029978a2bc03cd4d0a13c7b0dfbd603",
    "assets/reanim/FirePea_flame2.png": "46c10b6377654c2a39ecadc7300fd33f27d4ff9c9e82b7852b827d4ce8f8e812",
    "assets/reanim/FirePea_flame3.png": "cf439977730023e3d5bccaaf3c18fb2f822cee609ad7fe44322a34e1ce0056b3"
}
COMPILED = {
    "resources/fx/fire_pea_pose_mesh.res": "4c912c9852e4d0a3835cb3b0b5d84899b5262c0db32cd2698759c43e8407b86d",
    "resources/fx/fire_pea_pose_keys.res": "c4a9eec20e6898d633156343d9722048c8a10cd90812de395628fbb109b80342",
    "resources/fx/fire_pea_pose_atlas.res": "fa47d0bc9a614e4fbeec2ae37e2b4b7d7852a608812f0f938f1411478798e846"
}


def fingerprint(path: Path) -> str:
    data = path.read_bytes()
    if path.suffix in (".tscn", ".tres", ".gd", ".gdshader", ".gdshaderinc"):
        data = data.replace(b"\r\n", b"\n")
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--restore-missing", action="store_true", help="restore a missing validated binary from the repository archive")
    args = parser.parse_args()
    changed = [name for name, digest in SOURCES.items() if not (ROOT / name).is_file() or fingerprint(ROOT / name) != digest]
    if changed:
        raise SystemExit("Pose source changed. Recompile or requalify the affected geometry, atlas, keys or timing.\n" + "\n".join(changed))
    archive = json.loads(REFERENCE.read_text(encoding="utf-8")) if args.restore_missing else {}
    for name, digest in COMPILED.items():
        path = ROOT / name
        if not path.is_file() and args.restore_missing:
            item = archive[name]
            data = base64.b64decode(item["content"], validate=True)
            if item["sha256"] != digest or hashlib.sha256(data).hexdigest() != digest:
                raise SystemExit("Archived output mismatch: " + name)
            path.write_bytes(data)
        if not path.is_file() or fingerprint(path) != digest:
            raise SystemExit("Compiled pose mismatch: " + name)
    print("FIRE_PEA_POSE_SOURCES_PASS", len(SOURCES), len(COMPILED))


if __name__ == "__main__":
    main()
