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
    for name, hinge in profile.get("hinges", {}).items():
        for index in hinge.get("nodes", []):
            tag(index, name)
    if profile.get("steering_wheel"):
        for index in profile["steering_wheel"].get("nodes", []):
            tag(index, "SteerWheel")
    return parts, tracks


def hinge_motion(profile):
    result = {}
    # Authored pivots use the final metre-scale frame. Ease open and back.
    for name, hinge in profile.get("hinges", {}).items():
        times = np.linspace(0, 2, 61)
        delay = hinge.get("delay", 0.0)
        progress = np.maximum(0, 1 - np.abs(times - 1) - delay) / (1 - delay)
        amount = (1 - np.cos(np.pi * progress)) / 2
        channels = []
        if "degrees" in hinge:
            angles = amount[:, None] * np.radians(hinge["degrees"])
            values = Rotation.from_rotvec(angles).as_quat()
            channels.append(dict(path="rotation", times=times.tolist(), values=values.tolist()))
        if "slide" in hinge:
            pivot = np.array(hinge["pivot"], dtype=float)
            offset = np.array(hinge["slide"], dtype=float)
            positions = pivot[None, :] + amount[:, None] * offset[None, :]
            channels.append(dict(path="translation", times=times.tolist(), values=positions.tolist()))
        result[name] = dict(pivot=hinge["pivot"], channels=channels)
    return result


def normalize(source, profile, tracks, rotation, origin, scale):
    result = hinge_motion(profile)
    if not tracks:
        return result
    clip = source.model["animations"][0]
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
