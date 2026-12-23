"""Transfer selected local animation channels to normalized body coordinates."""

import numpy as np
from scipy.spatial.transform import Rotation


def local(node):
    if "matrix" in node:
        return np.array(node["matrix"]).reshape(4, 4).T
    matrix = np.eye(4)
    matrix[:3, :3] = Rotation.from_quat(
        node.get("rotation", [0, 0, 0, 1])
    ).as_matrix() * node.get("scale", [1] * 3)
    matrix[:3, 3] = node.get("translation", [0] * 3)
    return matrix


def extract(source, profile):
    nodes = source.model["nodes"]
    parts = {}
    tracks = {}

    def tag(i, name):
        parts[i] = name
        for child in nodes[i].get("children", []):
            tag(child, name)

    for name, index in profile.get("panels", {}).items():
        tag(index, name)
        node = nodes[index]
        matrix = np.eye(4)
        parent = {
            child: k for k, n in enumerate(nodes) for child in n.get("children", [])
        }
        while index in parent:
            index = parent[index]
            matrix = local(nodes[index]) @ matrix
        tracks[name] = (node, matrix)
    return parts, tracks


def normalize(source, profile, tracks, rotation, origin, scale):
    if not tracks:
        return {}
    clip = source.model["animations"][0]
    result = {}
    for name, (node, parent) in tracks.items():
        pivot = (rotation @ (parent @ local(node))[:3, 3] - origin) * scale
        axes = rotation @ parent[:3, :3]
        rest = Rotation.from_quat(node.get("rotation", [0, 0, 0, 1])).as_matrix()
        channels = []
        for ch in clip["channels"]:
            if ch["target"]["node"] != profile["panels"][name]:
                continue
            sampler = clip["samplers"][ch["sampler"]]
            times = source.acc(sampler["input"]).ravel()
            values = source.acc(sampler["output"])
            kind = ch["target"]["path"]
            if kind == "translation":
                values = pivot + (values - node["translation"]) @ axes.T * scale
            elif kind == "rotation":
                delta = (
                    axes
                    @ Rotation.from_quat(values).as_matrix()
                    @ rest.T
                    @ np.linalg.inv(axes)
                )
                values = Rotation.from_matrix(delta).as_quat()
            else:
                raise ValueError(kind)
            channels.append(
                dict(path=kind, times=times.tolist(), values=values.tolist())
            )
        result[name] = dict(pivot=pivot.tolist(), channels=channels)
    return result
