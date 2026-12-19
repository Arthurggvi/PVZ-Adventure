"""由正式家具模型源生成装修空间配置。仅离线使用；不重导 GLB。"""
from pathlib import Path
import argparse
import math
import re

from placement_mesh_analysis import (builders, geometry, horizontal_triangles,
                                     verify_surface, component_boxes, contact_rect)
from placement_profile_source import SURFACES, DETAILED

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "scripts/home/editing"


def number(value):
    """米制精度固定为 0.1mm，避免不确定的浮点文本。"""
    return f"{value:.4f}".rstrip("0").rstrip(".") or "0"


def coords(values):
    return ", ".join(number(v) for v in values)


def rect(low_x, low_z, high_x, high_z):
    return f"Rect2({coords((low_x,low_z,high_x-low_x,high_z-low_z))})"


def box(bounds):
    low, high = bounds
    return f"AABB(Vector3({coords(low)}), Vector3({coords(b-a for a,b in zip(low,high))}))"


def write_data(path, description, tables, check):
    """纯常量数据，使用模型 ID 及持久层板号作为键。"""
    lines = [f"## {description}。由 tools/home/build_placement_profiles.py 生成；不要手改。", "extends RefCounted", ""]
    for name, items in tables.items():
        lines += [f"## {name}：局部米制几何。", f"const {name} := {{"]
        for identity, value in sorted(items.items()):
            lines.append(f'\t&"{identity}": {value},')
        lines += ["}", ""]
    text = "\n".join(lines)
    if check:
        if not path.is_file() or path.read_text(encoding="utf-8") != text:
            raise ValueError(f"stale geometry data: {path}")
    else:
        path.write_text(text, encoding="utf-8")


def catalog_dimensions():
    """正式目录尺寸用于核验源和已发布模型的粗包络契约。"""
    result = {}
    for name in ("home_decor_catalog.gd","home_collection_catalog.gd"):
        text = (OUT/name).read_text(encoding="utf-8")
        for identity, x,z,y in re.findall(r'&"([^"]+)": \{[^\n]*?"size": Vector2\(([\d.]+),\s*([\d.]+)\),\s*"height": ([\d.]+)',text):
            result[identity] = (float(x),float(y),float(z))
    return result


def build(check=False):
    """逐资产扫描真实建模源，仅已审定区域可成为承托面。"""
    dimensions = catalog_dimensions()
    sources = builders()
    contacts, surfaces, solids, glass = {}, {}, {}, {}
    discrepancies = []
    missing = sorted(set(dimensions)-set(sources))
    for identity, build_model in sources.items():
        if identity not in dimensions:
            raise ValueError(f"model not registered: {identity}")
        origin, parts, points, bounds = geometry(build_model)
        if max(abs(a-b) for a,b in zip(bounds,dimensions[identity])) > .025:
            discrepancies.append(identity)
        # 接触数据只对真实尺寸一致的模型发布；偏差资产继续走显式目录包络。
        if identity not in discrepancies:
            contact = contact_rect(points,origin,bounds)
            if contact is not None:
                contacts[identity] = rect(*contact)
        if identity in SURFACES:
            planes = horizontal_triangles(parts)
            rows = []
            for index,height,area,clearance in SURFACES[identity]:
                try:
                    verify_surface(planes,area,height)
                except ValueError as error:
                    raise ValueError(f"{identity} surface {index}: {error}") from error
                x0,z0,x1,z1 = area
                area_text = rect(x0-origin[0],z0-origin[2],x1-origin[0],z1-origin[2])
                rows.append(f"{index}: [{area_text}, {number(height-origin[1])}, {number(clearance)}]")
            surfaces[identity] = "{"+", ".join(rows)+"}"
        if identity in DETAILED:
            if identity in discrepancies:
                raise ValueError(f"unsafe detailed model/catalog size mismatch: {identity}")
            opaque, transparent = component_boxes(parts,origin), component_boxes(parts,origin,True)
            if not opaque or len(opaque)+len(transparent)>48:
                raise ValueError(f"unsafe profile complexity: {identity} {len(opaque)}+{len(transparent)}")
            solids[identity] = "["+", ".join(box(b) for b in opaque)+"]"
            if transparent:
                glass[identity] = "["+", ".join(box(b) for b in transparent)+"]"
    if set(SURFACES)-set(sources) or DETAILED-set(sources):
        raise ValueError("unknown authored model profile")
    write_data(OUT/"home_decor_model_contacts.gd","模型底部接触范围",{"CONTACTS":contacts},check)
    write_data(OUT/"home_decor_model_surfaces.gd","经源三角形核验的真实承托区",{"SURFACES":surfaces},check)
    write_data(OUT/"home_decor_model_solids.gd","模型连通部件包络",{"SOLIDS":solids,"TRANSPARENT":glass},check)
    print("CATALOG",len(dimensions),"SOURCE",len(sources),"CONTACT",len(contacts),"HOSTS",len(surfaces),
          "SURFACES",sum(len(v) for v in SURFACES.values()),"DETAILED",len(solids))
    print("SPECIAL_DEFINITIONS",missing,"SIZE_DISCREPANCIES",discrepancies)
    print("SURFACE_SOURCE_VERIFICATION_OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check",action="store_true")
    build(parser.parse_args().check)
