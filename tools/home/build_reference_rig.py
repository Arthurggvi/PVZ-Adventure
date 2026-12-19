"""Generate a tiny deterministic skinned GLB; no external libraries or AI assets."""
import json
import math
import struct
from pathlib import Path

# All numeric geometry is measured in meters, Y up; two joints prove the import contract.
data = bytearray()
views = []
accessors = []


def accessor(values, fmt, kind, component, count, target=None, bounds=None):
    """Append one aligned buffer view and its typed accessor."""
    while len(data) % 4:
        data.append(0)
    start = len(data)
    data.extend(struct.pack("<" + fmt * len(values), *values))
    view = {"buffer": 0, "byteOffset": start, "byteLength": len(data) - start}
    if target:
        view["target"] = target
    views.append(view)
    entry = {"bufferView": len(views) - 1, "componentType": component,
             "count": count, "type": kind}
    if bounds:
        entry.update(min=bounds[0], max=bounds[1])
    accessors.append(entry)
    return len(accessors) - 1


def cube(center, size, joint, material):
    """Create a hard-edged cuboid with one rigid skin weight per vertex."""
    positions, normals, joints, weights, indices = [], [], [], [], []
    # Quad order is counterclockwise from the outward face.
    faces = [((1, 0, 0), [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)]),
             ((-1, 0, 0), [(-1, -1, 1), (-1, 1, 1), (-1, 1, -1), (-1, -1, -1)]),
             ((0, 1, 0), [(-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)]),
             ((0, -1, 0), [(-1, -1, 1), (-1, -1, -1), (1, -1, -1), (1, -1, 1)]),
             ((0, 0, 1), [(1, -1, 1), (1, 1, 1), (-1, 1, 1), (-1, -1, 1)]),
             ((0, 0, -1), [(-1, -1, -1), (-1, 1, -1), (1, 1, -1), (1, -1, -1)])]
    for normal, corners in faces:
        base = len(positions) // 3
        for corner in corners:
            positions.extend(center[i] + corner[i] * size[i] / 2 for i in range(3))
            normals.extend(normal)
            joints.extend((joint, 0, 0, 0))
            weights.extend((1.0, 0.0, 0.0, 0.0))
        indices.extend((base, base + 1, base + 2, base, base + 2, base + 3))
    bounds = ([center[i] - size[i] / 2 for i in range(3)],
              [center[i] + size[i] / 2 for i in range(3)])
    return {"attributes": {"POSITION": accessor(positions, "f", "VEC3", 5126, 24, 34962, bounds),
                           "NORMAL": accessor(normals, "f", "VEC3", 5126, 24, 34962),
                           "JOINTS_0": accessor(joints, "H", "VEC4", 5123, 24, 34962),
                           "WEIGHTS_0": accessor(weights, "f", "VEC4", 5126, 24, 34962)},
            "indices": accessor(indices, "H", "SCALAR", 5123, 36, 34963),
            "material": material}


# Geometry in bind-pose world coordinates. The rig is deliberately not a real character.
primitives = [cube((0, .68, 0), (.48, .64, .34), 0, 0),
              cube((-.14, .22, 0), (.2, .43, .24), 0, 2),
              cube((.14, .22, 0), (.2, .43, .24), 0, 2),
              cube((-.36, .71, 0), (.19, .5, .22), 0, 0),
              cube((.36, .71, 0), (.19, .5, .22), 0, 0),
              cube((0, 1.28, 0), (.62, .54, .55), 1, 1),
              cube((0, 1.57, 0), (.65, .12, .58), 1, 2)]
# Inverse bind matrices: hip at origin, head joint at Y=1.05.
identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
head_inverse = identity.copy()
head_inverse[13] = -1.05
bind = accessor(identity + head_inverse, "f", "MAT4", 5126, 2)
times = accessor([0, 1.5, 3], "f", "SCALAR", 5126, 3, bounds=([0], [3]))
rotations = []
for angle in (-.17, .17, -.17):
    rotations.extend((0, math.sin(angle / 2), 0, math.cos(angle / 2)))
turn = accessor(rotations, "f", "VEC4", 5126, 3)

gltf = {"asset": {"version": "2.0", "generator": "PVZ Home reference rig"},
        "scene": 0, "scenes": [{"nodes": [0, 2]}],
        "nodes": [{"name": "hips", "children": [1]},
                  {"name": "head", "translation": [0, 1.05, 0]},
                  {"name": "ReferenceMesh", "mesh": 0, "skin": 0}],
        "meshes": [{"primitives": primitives}],
        "skins": [{"name": "ReferenceRig", "joints": [0, 1], "skeleton": 0,
                   "inverseBindMatrices": bind}],
        "animations": [{"name": "idle", "samplers": [{"input": times, "output": turn,
                          "interpolation": "LINEAR"}], "channels": [{"sampler": 0,
                          "target": {"node": 1, "path": "rotation"}}]}],
        "materials": [{"name": name, "pbrMetallicRoughness": {"baseColorFactor": color,
                       "metallicFactor": 0, "roughnessFactor": .9}}
                      for name, color in [("Shirt", [.62, .78, .8, 1]),
                                          ("Head", [.94, .78, .64, 1]),
                                          ("Trim", [.24, .32, .37, 1])]],
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(data)}]}
header = json.dumps(gltf, separators=(",", ":")).encode()
header += b" " * (-len(header) % 4)
data.extend(b"\x00" * (-len(data) % 4))
result = (struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(header) + 8 + len(data))
          + struct.pack("<I4s", len(header), b"JSON") + header
          + struct.pack("<I4s", len(data), b"BIN\x00") + data)
path = Path(__file__).resolve().parents[2] / "assets/home/models/reference_rig.glb"
path.parent.mkdir(parents=True, exist_ok=True)
path.write_bytes(result)
print(f"{path}: {len(result)} bytes")
