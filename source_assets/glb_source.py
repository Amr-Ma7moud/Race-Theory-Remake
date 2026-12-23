"""Read mesh attributes and node transforms from the verified GLBs."""

import json
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parent


class Source:
    def __init__(self, f):
        data = f.read_bytes()
        l = int.from_bytes(data[12:16], "little")
        self.model = json.loads(data[20 : 20 + l])
        self.binary = memoryview(data)[28 + l :]

    def view(self, i):
        v = self.model["bufferViews"][i]
        o = v.get("byteOffset", 0)
        return self.binary[o : o + v["byteLength"]]

    def acc(self, i):
        a = self.model["accessors"][i]
        v = a["bufferView"]
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        d = np.dtype(
            {5126: "f", 5125: "I", 5123: "H", 5121: "B", 5120: "b", 5122: "h"}[
                a["componentType"]
            ]
        )
        x = np.ndarray(
            (a["count"], c),
            d,
            self.view(v),
            a.get("byteOffset", 0),
            (
                self.model["bufferViews"][v].get("byteStride", c * d.itemsize),
                d.itemsize,
            ),
        )
        return x / np.iinfo(d).max if a.get("normalized") else x

    def walk(self, nodes=None, T=np.eye(4)):
        if nodes is None:
            nodes = self.model["scenes"][self.model.get("scene", 0)]["nodes"]
        for i in nodes:
            n = self.model["nodes"][i]
            m = np.eye(4)
            m[:3, :3] = Rotation.from_quat(
                n.get("rotation", [0, 0, 0, 1])
            ).as_matrix() * n.get("scale", [1] * 3)
            m[:3, 3] = n.get("translation", [0] * 3)
            if "matrix" in n:
                m = np.array(n["matrix"]).reshape(4, 4).T
            M = T @ m
            if "mesh" in n:
                for p in self.model["meshes"][n["mesh"]]["primitives"]:
                    x = self.acc(p["attributes"]["POSITION"]) @ M[:3, :3].T + M[:3, 3]
                    yield i, p, M, x
            yield from self.walk(n.get("children", []), M)
