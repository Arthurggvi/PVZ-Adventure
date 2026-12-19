"""Blender --background --python build_and_bake.py -- --assets hotel,player_platform。"""
import argparse
import importlib
import json
import sys
from pathlib import Path

# 命令行目录只归本关资产，默认输出在脚本上层，不覆盖其他项目。
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).parent))
import pipeline_common as C

parser = argparse.ArgumentParser()
parser.add_argument("--assets", default="all", help="以逗号分隔的资产ID")
parser.add_argument("--output", default=str(ROOT / "bakes"))
parser.add_argument("--source", default=str(ROOT / "models"))
parser.add_argument("--passes", default="base,normal,mask,emission")
parser.add_argument("--construct-only", action="store_true")
parser.add_argument("--save-sources", action="store_true", help="只保存可编辑模型，不重渲运行贴图")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
builders = []
for module_name in ("build_architecture", "build_vehicles"):
    try:
        builders.append(importlib.import_module(module_name))
    except ModuleNotFoundError as error:
        if error.name != module_name:
            raise
        print("BUILDER_NOT_READY", module_name)
selected = args.assets.split(",")
manifest = {"version": "0.3.0", "camera_elevation": 30.0, "assets": {}}
for builder in builders:
    for asset_id in builder.ASSET_IDS:
        if selected != ["all"] and asset_id not in selected:
            continue
        C.clear_scene()
        print("ASSET_BEGIN", asset_id, flush=True)
        result = builder.build_asset(asset_id)
        if args.construct_only or args.save_sources:
            if args.save_sources:
                import bpy
                C.configure_render()
                C.frame_asset(result["objects"],float(result.get("ppm",16.0)))
                Path(args.source).mkdir(parents=True,exist_ok=True)
                bpy.context.scene.render.filepath = "//preview_" + asset_id + ".png"
                bpy.ops.wm.save_as_mainfile(filepath=str((Path(args.source)/(asset_id+".blend")).resolve()),compress=True)
            print("ASSET_CONSTRUCTED", asset_id, len(result["objects"]), flush=True)
            continue
        manifest["assets"][asset_id] = C.bake_asset(asset_id, result, args.output, args.source, tuple(p for p in args.passes.split(",") if p != "none"))
        print("ASSET_COMPLETE", asset_id, manifest["assets"][asset_id]["image_size"], flush=True)
Path(args.output).mkdir(parents=True, exist_ok=True)
manifest_path = Path(args.output) / "manifest.json"
if manifest_path.exists():
    previous = json.loads(manifest_path.read_text(encoding="utf-8"))
    previous["assets"].update(manifest["assets"])
    manifest = previous
manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
print("BUILD_FINISHED", list(manifest["assets"]), flush=True)
