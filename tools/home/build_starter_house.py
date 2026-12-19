"""重建全部室内 GLB 与共享材质。生产依赖 Python、Pillow 和 NumPy。"""
from pathlib import Path

from furniture_models import furniture_models
from interior_modules import build_attic, build_stairs, ground_modules
from starter_cartons import build_carton
from starter_chair import build_chair
from starter_floor import build_floor, build_floor_section
from starter_gltf import Scene
from starter_lamp import build_lamp
from starter_oak import write_oak
from starter_surfaces import write_atlas
from starter_walls import build_walls


def build():
    output = Path(__file__).resolve().parents[2] / "assets" / "home" / "models" / "starter"
    output.mkdir(parents=True, exist_ok=True)
    write_atlas(output / "starter_surfaces.png", output / "starter_roughness.png")
    write_oak(output / "starter_oak.png")
    house = Scene("LivingRoom", room_floor=True)
    build_floor_section(house)
    build_floor(house)
    build_walls(house)
    house.write(output / "starter_shell.glb")
    for name, scene in ground_modules():
        scene.write(output / f"{name}.glb")
    build_attic().write(output / "room_attic.glb")
    build_stairs().write(output / "interior_stairs.glb")
    for name, scene in furniture_models():  # 独立家具的文件名与游戏物品 ID 一致。
        scene.write(output / f"{name}.glb")
    build_lamp().write(output / "floor_lamp.glb")
    chair = Scene("ChairArt")
    build_chair(chair)
    chair.write(output / "desk_chair.glb")
    for label, opened in (("open", True), ("sealed", False)):
        carton = Scene("CartonArt")
        build_carton(carton, opened)
        carton.write(output / f"carton_{label}.glb")


if __name__ == "__main__":
    build()
