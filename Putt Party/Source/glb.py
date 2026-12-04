"""Just enough glTF binary (.glb) to read the kit's tiles' triangles and to write the
collision meshes made from them."""

import json
import math
import struct


def read(path):
    """The file's JSON and binary chunk."""
    data = open(path, "rb").read()
    _magic, _version, length = struct.unpack_from("<III", data, 0)
    offset, doc, blob = 12, None, b""
    while offset < length:
        size, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + size]
        offset += size
        if kind == 0x4E4F534A:
            doc = json.loads(chunk)
        else:
            blob = chunk
    return doc, blob


def accessor(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    fmt = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]]
    size = struct.calcsize(fmt)
    stride = view.get("byteStride", size * n)
    base = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    out = []
    for k in range(a["count"]):
        v = struct.unpack_from("<" + fmt * n, blob, base + k * stride)
        out.append(v if n > 1 else v[0])
    return out


def triangles(path, skip=("blades",)):
    """The triangles of a model's nodes (in the model's space), leaving out the nodes named
    in `skip` (and what's under them)."""
    doc, blob = read(path)
    tris = []

    def visit(i, parent):
        node = doc["nodes"][i]
        if node.get("name") in skip:
            return
        m = matrix(node)
        world = mul(parent, m)
        if "mesh" in node:
            for prim in doc["meshes"][node["mesh"]]["primitives"]:
                pos = accessor(doc, blob, prim["attributes"]["POSITION"])
                idx = accessor(doc, blob, prim["indices"])
                pos = [apply(world, p) for p in pos]
                for k in range(0, len(idx), 3):
                    tris.append((pos[idx[k]], pos[idx[k + 1]], pos[idx[k + 2]]))
        for c in node.get("children", []):
            visit(c, world)

    scene = doc["scenes"][doc.get("scene", 0)]
    for root in scene["nodes"]:
        visit(root, IDENTITY)
    return tris


IDENTITY = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]


def matrix(node):
    """A node's local matrix (column-major, as glTF has it)."""
    if "matrix" in node:
        return node["matrix"]
    t = node.get("translation", [0, 0, 0])
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    s = node.get("scale", [1, 1, 1])
    r = [
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y),
    ]
    return [
        r[0] * s[0], r[1] * s[0], r[2] * s[0], 0,
        r[3] * s[1], r[4] * s[1], r[5] * s[1], 0,
        r[6] * s[2], r[7] * s[2], r[8] * s[2], 0,
        t[0], t[1], t[2], 1,
    ]


def mul(a, b):
    out = [0.0] * 16
    for c in range(4):
        for r in range(4):
            out[c * 4 + r] = sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4))
    return out


def apply(m, p):
    x, y, z = p
    return (
        m[0] * x + m[4] * y + m[8] * z + m[12],
        m[1] * x + m[5] * y + m[9] * z + m[13],
        m[2] * x + m[6] * y + m[10] * z + m[14],
    )


def turn_y(p, degrees):
    """A point turned about Y as the engine turns an entity (positive: to the left, so +Z
    goes to +X at 90)."""
    a = math.radians(degrees)
    c, s = math.cos(a), math.sin(a)
    x, y, z = p
    return (x * c + z * s, y, -x * s + z * c)


def write(path, tris, name="collision"):
    """A .glb of one mesh: the triangles, their corners welded, with flat normals left to
    the importer."""
    verts, index, order = {}, [], []
    for t in tris:
        for p in t:
            key = (round(p[0], 4), round(p[1], 4), round(p[2], 4))
            if key not in verts:
                verts[key] = len(order)
                order.append(key)
            index.append(verts[key])
    pos = b"".join(struct.pack("<fff", *p) for p in order)
    idx = b"".join(struct.pack("<I", i) for i in index)
    lo = [min(p[k] for p in order) for k in range(3)]
    hi = [max(p[k] for p in order) for k in range(3)]
    doc = {
        "asset": {"version": "2.0", "generator": "Putt Party Source/build.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": name}],
        "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}],
        "buffers": [{"byteLength": len(pos) + len(idx)}],
        "bufferViews": [
            {"buffer": 0, "byteOffset": 0, "byteLength": len(pos), "target": 34962},
            {"buffer": 0, "byteOffset": len(pos), "byteLength": len(idx), "target": 34963},
        ],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(order), "type": "VEC3", "min": lo, "max": hi},
            {"bufferView": 1, "componentType": 5125, "count": len(index), "type": "SCALAR"},
        ],
    }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    body = pos + idx
    body += b"\0" * ((4 - len(body) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(body)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(body), 0x004E4942))
        f.write(body)
