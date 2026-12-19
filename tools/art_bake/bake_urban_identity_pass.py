"""都市变种服饰的离线切图入口。由 bake_urban_variants.py 最后调用，也可单独运行。

在 urban_wardrobe/wardrobe.png 上按两倍尺寸绘制服装和灯光，regions.json 以游戏像素
记录每个分件的 x、y、宽、高。保留每张原图的透明边距，以免改变动画旋转中心。
"""

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]  # Godot 工程根目录。
ART = Path(__file__).with_name("urban_wardrobe")  # 离线源稿，不进入运行时资源。
SRC = ROOT / "assets/reanim"  # 原始动画分件，用于核对挂点画布。
DEST = ROOT / "assets/adventure/zombies/urban"  # 战斗与图鉴共用的替换纹理。
IDS = {"jackson": 46, "dancer": 47, "pole": 48, "paper": 49, "balloon": 50, "gargantuar": 51}  # 变种编号。
SCALE = 2  # 每个游戏像素对应的源稿采样倍率。
ROTORS = ("Zombie_balloon_propeller.png", "Zombie_balloon_propeller2.png")  # 旧帽子两种旋转状态。


def cut_parts():
    """按完整画布切片。仅广告气球使用场景中已有的加宽挂点。先校对整套尺寸再落盘。"""
    regions = json.loads((ART / "regions.json").read_text(encoding="utf-8"))  # 各分件在图集中的原位矩形。
    parts = {}  # (目录, 贴图文件名) 到运行时尺寸的透明图。
    with Image.open(ART / "wardrobe.png") as sheet:  # 带透明边缘的二倍源稿。
        for folder, entries in regions.items():  # 角色子目录或独立发光层。
            for stem, (x, y, w, h) in entries.items():  # 单位均为游戏像素。
                name = stem + ".png"  # 沿用原始分件名，含受损和红眼变体。
                bounds = (x * SCALE, y * SCALE, (x + w) * SCALE, (y + h) * SCALE)  # 源稿裁剪范围。
                if min(x, y) < 0 or bounds[2] > sheet.width or bounds[3] > sheet.height:
                    raise ValueError(f"{name} 的切图范围超出源稿")
                if folder != "fx" and name != "Zombie_balloon_top.png":
                    with Image.open(SRC / name) as original:  # 只读取原尺寸，不覆盖原素材。
                        if original.size != (w, h):
                            raise ValueError(f"{name} 与原动画画布尺寸不符")
                parts[folder, name] = sheet.crop(bounds).resize((w, h), Image.Resampling.LANCZOS)
    for folder, base, glow in (  # 纹理和加色层必须同时随原生关键帧移动、消失。
        ("balloon", "Zombie_balloon_top.png", "balloon_emission.png"),
        ("gargantuar", "Zombie_gargantuar_telephonepole.png", "billboard_emission.png"),
    ):
        if parts[folder, base].size != parts["fx", glow].size:
            raise ValueError(f"{base} 与发光层尺寸不一致")
    # 假发沿用帽子轨道，桨叶的两个等大关键帧共用一张透明占位，破球时不会闪回螺旋桨。
    with Image.open(SRC / ROTORS[0]) as first, Image.open(SRC / ROTORS[1]) as second:
        if first.size != second.size:
            raise ValueError("螺旋桨画布已改变，需分别设置占位")
        parts["balloon", ROTORS[0]] = Image.new("LA", first.size)
    return parts


def run():
    """输出游戏分件和替换表。未换装的手脚、皮肤直接复用动画原图。"""
    parts = cut_parts()  # 全部服饰分件及广告灯光。
    mapping = {str(ident): {} for ident in IDS.values()}  # 按变种编号索引原图到替换图。
    for (folder, name), image in sorted(parts.items()):  # 稳定顺序便于版本比较。
        target = DEST / folder / name  # 正式 PNG 路径。
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target, optimize=True)
        if folder != "fx":
            resource = "res://" + target.relative_to(ROOT).as_posix()  # 对应一张可复用的替换图。
            for original in ROTORS if name == ROTORS[0] else (name,):  # 原生动画引用的文件名。
                mapping[str(IDS[folder])]["res://assets/reanim/" + original] = resource
    manifest = DEST / "urban_art_map.json"  # 战斗、受损贴图和图鉴共用的映射。
    manifest.write_text(json.dumps(mapping, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"都市服饰已切出 {len(parts)} 个分件，含撑杆及广告灯光。")


if __name__ == "__main__":
    run()
