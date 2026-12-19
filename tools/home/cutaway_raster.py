"""从真实GLB读取网格并生成带深度遮挡的二维立面。"""
import json
import struct

import numpy as np
from PIL import Image


class Model:
    """读取生成器实际发布的网格，不复写户型或门窗尺寸。"""
    def __init__(self, path):
        raw = path.read_bytes()
        size = struct.unpack_from("<I", raw, 12)[0]
        self.doc = json.loads(raw[20:20+size])
        self.data = raw[28+size:]
        self.nodes = self.doc["nodes"]

    def accessor(self, index):
        access = self.doc["accessors"][index]
        view = self.doc["bufferViews"][access["bufferView"]]
        dtype = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[access["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[access["type"]]
        offset = view.get("byteOffset", 0) + access.get("byteOffset", 0)
        return np.frombuffer(self.data, dtype=dtype, count=access["count"]*width,
                             offset=offset).reshape(-1, width)

    def parts(self, wall):
        result = []
        def collect(index, group=""):
            node = self.nodes[index]
            name = node["name"]
            if not group and name.startswith(("Infill", "Reveal", "RoomDoor")):
                group = name
            # 当前墙的子网格统一使用墙局部坐标。未来不允许静默忽略变换。
            assert not any(k in node for k in ("translation", "rotation", "scale", "matrix")), name
            if "mesh" in node:
                for primitive in self.doc["meshes"][node["mesh"]]["primitives"]:
                    a = primitive["attributes"]
                    result.append((name, group, primitive["material"],
                        self.accessor(a["POSITION"]), self.accessor(a["TEXCOORD_0"]),
                        self.accessor(a["COLOR_0"]), self.accessor(primitive["indices"]).reshape(-1, 3)))
            for child in node.get("children", []):
                collect(child, group)
        for child in wall.get("children", []):
            collect(child)
        return result


def visible(group, state):
    """0 封墙，1 连通门洞，2 独立观察的闭合门扇。"""
    return not group or (group.startswith("Infill") and state == 0) or (
        group.startswith("Reveal") and state != 0) or (
        group.startswith("RoomDoor") and state == 2)


def raster(parts, rect, size, side, state, paint, source):
    """正投影 Z-buffer：每个像素只保留最外一层，玻璃保留真实覆盖率。"""
    width, height = size
    left, bottom, right, top = rect
    depth = np.full((height, width), -np.inf, np.float32)
    rgba = np.zeros((height, width, 4), np.uint8)
    mask = np.zeros_like(rgba)
    for name, group, material, xyz, uv, color, indices in parts:
        if not visible(group, state):
            continue
        projected = (xyz[:, :2] - (left, top)) * (width/(right-left), -height/(top-bottom))
        group_id = paint.get(name, 0)
        for tri in indices:
            p = projected[tri]
            cross = (p[1,0]-p[0,0])*(p[2,1]-p[0,1])-(p[1,1]-p[0,1])*(p[2,0]-p[0,0])
            # 屏幕 Y 朝下，投影中可见面的绕序与墙体法线相反。
            if abs(cross) < 1.e-6 or (material != 2 and cross*side >= 0):
                continue
            lo = np.maximum(0, np.floor(p.min(axis=0)).astype(int))
            hi = np.minimum((width,height), np.ceil(p.max(axis=0)).astype(int))
            if np.any(hi <= lo):
                continue
            yy, xx = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
            x, y = xx+.5-p[0,0], yy+.5-p[0,1]
            b = (x*(p[2,1]-p[0,1])-y*(p[2,0]-p[0,0]))/cross
            c = ((p[1,0]-p[0,0])*y-(p[1,1]-p[0,1])*x)/cross
            a = 1-b-c
            z = (a*xyz[tri[0],2]+b*xyz[tri[1],2]+c*xyz[tri[2],2])*side
            target = depth[lo[1]:hi[1],lo[0]:hi[0]]
            hit = (a>=-1.e-5)&(b>=-1.e-5)&(c>=-1.e-5)&(z>target)
            if not hit.any():
                continue
            target[hit] = z[hit]
            weights = np.stack((a[hit],b[hit],c[hit]), axis=1)
            tex = weights @ uv[tri]
            tint = np.clip(weights @ color[tri], 0, 1)
            sx = np.clip((tex[:,0]*source.shape[1]).astype(int),0,source.shape[1]-1)
            sy = np.clip((tex[:,1]*source.shape[0]).astype(int),0,source.shape[0]-1)
            # glTF 顶点色为线性值；投影保留原来的明暗细节。
            rgb = source[sy,sx,:3] * np.power(tint, 1/2.2)
            region = rgba[lo[1]:hi[1],lo[0]:hi[0]]
            region[hit,:3] = np.clip(rgb,0,255).astype(np.uint8)
            region[hit,3] = 145 if material == 2 else 255
            data = mask[lo[1]:hi[1],lo[0]:hi[0]]
            t = np.clip((tex[:,0]-.48)/.04,0,1)
            weight = np.rint((1-t*t*(3-2*t))*15).astype(np.uint8) if group_id else 0
            # 高4位为装修面编号，低4位为原贴图的灰泥权重。精确存为 R8。
            data[hit,0] = (group_id << 4) | weight
            data[hit,3] = 255
    # 仅向透明区域扩散 RGB 两个像素；不改变覆盖率。
    known=rgba[:,:,3]>0
    for _ in range(2):
        for dy,dx in ((0,1),(0,-1),(1,0),(-1,0)):
            shifted=np.roll(known,(dy,dx),axis=(0,1))
            if dy==1: shifted[0,:]=False
            if dy==-1: shifted[-1,:]=False
            if dx==1: shifted[:,0]=False
            if dx==-1: shifted[:,-1]=False
            fill=~known & shifted
            rgba[fill,:3]=np.roll(rgba[:,:,:3],(dy,dx),axis=(0,1))[fill]
            known|=fill
    return Image.fromarray(rgba), Image.fromarray(mask)
