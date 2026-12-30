"""Writes .glb files directly: game axes are glTF axes, so nothing needs turning in Godot."""
import json, os, struct
import numpy as np
from .geo import Geo

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")
MAT_DIR = "res://assets/models/materials/"
MATS = {"hull": "hull_halyard", "room": "room", "rock": "rock", "ice": "ice"}


class Node:
    def __init__(s, name, geo=None, pos=(0, 0, 0), mat="hull", scale=1.0, rot=None, kids=None):
        s.name, s.geo, s.pos, s.mat, s.scale, s.rot, s.kids = name, geo, pos, mat, scale, rot, list(kids or [])

    def add(s, *n):
        s.kids += n
        return s


def quat(R):
    R = np.asarray(R, float)
    w = np.sqrt(max(0, 1 + R[0, 0] + R[1, 1] + R[2, 2])) / 2
    x = np.sqrt(max(0, 1 + R[0, 0] - R[1, 1] - R[2, 2])) / 2
    y = np.sqrt(max(0, 1 - R[0, 0] + R[1, 1] - R[2, 2])) / 2
    z = np.sqrt(max(0, 1 - R[0, 0] - R[1, 1] + R[2, 2])) / 2
    return [float(np.copysign(x, R[2, 1] - R[1, 2])), float(np.copysign(y, R[0, 2] - R[2, 0])), float(np.copysign(z, R[1, 0] - R[0, 1])), float(w)]


def save(path, *nodes, quiet=False):
    """path is relative to game/assets/models, without extension. Several top nodes are allowed."""
    bin_ = bytearray(); views = []; acc = []; meshes = []; js = []; mats = []; tris = 0

    def push(a, target, ctype, typ, minmax=False, norm=False):
        while len(bin_) % 4: bin_.append(0)
        b = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(bin_), "byteLength": len(b), "target": target})
        bin_.extend(b)
        d = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(a), "type": typ}
        if norm: d["normalized"] = True
        if minmax: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        acc.append(d)
        return len(acc) - 1

    def visit(n):
        nonlocal tris
        d = {"name": n.name}
        i = len(js); js.append(d)
        if any(n.pos): d["translation"] = [float(x) for x in n.pos]
        if n.scale != 1.0: d["scale"] = [float(n.scale)] * 3
        if n.rot is not None: d["rotation"] = quat(n.rot)
        if n.geo is not None and n.geo.f:
            P, N, U, C, I = n.geo.arrays()
            rec = np.zeros(len(P), dtype=[("p", "<f4", 3), ("n", "<i2", 3), ("u", "<f4", 2), ("c", "u1", 4)])
            rec["p"] = np.round(P, 4); rec["n"] = np.round(N * 32000); rec["u"] = np.round(U, 3)
            rec["c"] = np.clip(np.round(C * 255), 0, 255)
            _, first, inv = np.unique(rec, return_index=True, return_inverse=True)
            # keep first-use order for the vertex cache
            order = np.argsort(first); rank = np.empty_like(order); rank[order] = np.arange(len(order))
            rec = rec[first[order]]; I = rank[inv.reshape(-1)][I]
            nn = rec["n"].astype("<f4"); nn /= np.linalg.norm(nn, axis=1, keepdims=True)
            at = {"POSITION": push(rec["p"].copy(), 34962, 5126, "VEC3", True), "NORMAL": push(nn, 34962, 5126, "VEC3"),
                  "TEXCOORD_0": push(rec["u"].copy(), 34962, 5126, "VEC2"), "COLOR_0": push(rec["c"].copy(), 34962, 5121, "VEC4", norm=True)}
            I = I.astype("<u2" if len(rec) < 65535 else "<u4")
            ix = push(I, 34963, 5123 if I.dtype == np.dtype("<u2") else 5125, "SCALAR")
            if n.mat not in mats: mats.append(n.mat)
            meshes.append({"name": n.name, "primitives": [{"attributes": at, "indices": ix, "material": mats.index(n.mat)}]})
            d["mesh"] = len(meshes) - 1
            tris += len(I) // 3
        if n.kids:
            d["children"] = [visit(k) for k in n.kids]
        return i

    tops = [visit(n) for n in nodes]
    g = {"asset": {"version": "2.0", "generator": "Second Draft art scripts"}, "scene": 0, "scenes": [{"nodes": tops}], "nodes": js}
    if meshes:
        g.update(meshes=meshes, accessors=acc, bufferViews=views, buffers=[{"byteLength": len(bin_)}],
                 materials=[{"name": m, "doubleSided": True, "pbrMetallicRoughness": {"roughnessFactor": .6, "metallicFactor": .2}} for m in mats])
    j = json.dumps(g, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
    while len(bin_) % 4: bin_.append(0)
    f = os.path.join(OUT, path + ".glb")
    os.makedirs(os.path.dirname(f), exist_ok=True)
    with open(f, "wb") as o:
        o.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(bin_)))
        o.write(struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(bin_), 0x004E4942) + bytes(bin_))
    write_import(f, mats)
    if not quiet:
        print(f"{path}: {tris} triangles, {os.path.getsize(f) // 1024} KB", flush=True)
    return tris


def write_import(f, mats):
    """Tells Godot to use the shared materials and to skip tangents (the shaders make their own)."""
    imp = f + ".import"
    sub = {"materials": {m: {"use_external/enabled": True, "use_external/path": MAT_DIR + MATS[m] + ".tres"} for m in mats}}
    if os.path.exists(imp) and all(MATS[m] + ".tres" in open(imp).read() for m in mats):
        return
    res = "res://assets/models/" + os.path.relpath(f, OUT)
    with open(imp, "w") as o:
        o.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n\n'
                'meshes/ensure_tangents=false\nmeshes/generate_lods=true\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=0\n'
                'animation/import=false\nmeshes/force_disable_compression=false\n_subresources=%s\n' % (res, json.dumps(sub)))
