"""Reads one tree of a Poly Haven gltf straight from its .bin (memory mapped, a second or two instead of a minute in Blender)."""
import numpy as np, json, os
SRC = os.environ.get("TREE_SRC", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../../drive_cinematic/models/ph"))
def tree(name, node):
    g = json.load(open(f"{SRC}/{name}/{name}.gltf")); b = np.memmap(f"{SRC}/{name}/{g['buffers'][0]['uri']}", np.uint8, "r")
    CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    def acc(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; t = np.dtype(CT[a["componentType"]]); n = NC[a["type"]]; o = v.get("byteOffset", 0) + a.get("byteOffset", 0); assert v.get("byteStride", 0) in (0, n * t.itemsize)
        return np.frombuffer(b[o:o + a["count"] * n * t.itemsize].tobytes(), t).reshape(-1, n)
    out = {}
    for nd in g["nodes"]:
        if nd.get("name", "").endswith(node) and "mesh" in nd:
            for p in g["meshes"][nd["mesh"]]["primitives"]:
                m = g["materials"][p["material"]]["name"].replace(name + "_", ""); q = p["attributes"]
                out[m] = dict(v=acc(q["POSITION"]), n=acc(q["NORMAL"]), uv=acc(q["TEXCOORD_0"]), i=acc(p["indices"]).astype(np.int64).reshape(-1, 3))
    return out
def parts(i, nv):
    """connected pieces: label per vertex (min-label propagation with pointer jumping)"""
    l = np.arange(nv)
    while True:
        m = l[i].min(1); q = l.copy()
        for k in range(3): np.minimum.at(q, l[i[:, k]], m)
        q = q[q]; q = q[q]
        if (q == l).all(): return l
        l = q
