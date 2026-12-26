"""Prepare articulated GLBs for existing catalog entries from verified source downloads.

Run from the project root. Supply one or more roster numbers to rebuild.
"""

import argparse
import panel_motion
import collections
import hashlib
import io
import json
from pathlib import Path
import struct

import numpy as np
from PIL import Image
from scipy.spatial.transform import Rotation
from glb_source import ROOT, Source
from rig_vehicles import build
from vehicle_geometry import islands
from tempfile import TemporaryDirectory


def convert(source, profile, out):
    j = source.model
    data = bytearray()
    views = []
    access = []
    prims = collections.defaultdict(list)
    tags, tracks = panel_motion.extract(source, profile)
    # Hash-verified sources may combine several moving panels in a single mesh.
    sections = collections.defaultdict(dict)
    for panel, hinge in profile.get("hinges", {}).items():
        for node, ids in hinge.get("islands", {}).items():
            for index in ids:
                sections[int(node)][index] = panel

    def add(block):
        data.extend(bytes(-len(data) % 4))
        views.append(dict(buffer=0, byteOffset=len(data), byteLength=len(block)))
        data.extend(block)
        return len(views) - 1

    def attr(x, idx=False):
        x = x.astype(("H" if x.max() < 65536 else "I") if idx else "f")
        d = dict(
            bufferView=add(x.tobytes()),
            componentType={"H": 5123, "I": 5125, "f": 5126}[x.dtype.char],
            count=len(x),
            type="SCALAR" if idx else "VEC" + str(x.shape[1]),
        )
        if not idx:
            d.update(min=x.min(0).tolist(), max=x.max(0).tolist())
        access.append(d)
        return len(access) - 1

    groups = collections.defaultdict(list)
    # Some sources use one plain material across separate body and wheel nodes.
    assignments = {}
    for name, nodes in profile.get("node_finishes", {}).items():
        for node in nodes:
            assignments[node] = len(j["materials"])
        j["materials"].append({"name": name, "doubleSided": True})
    for i, p, m, x in source.walk():
        if i in profile.get("omit_nodes", []):
            continue
        if i in assignments:
            p = dict(p, material=assignments[i])
        assert p.get("mode", 4) == 4
        at = p["attributes"]
        tri = (
            source.acc(p["indices"]).astype("i").reshape(-1, 3)
            if "indices" in p
            else np.arange(len(x)).reshape(-1, 3)
        )
        if np.linalg.det(m[:3, :3]) < 0:
            tri = tri[:, ::-1]
        d = {"POSITION": x}
        if "NORMAL" in at:
            n = source.acc(at["NORMAL"]) @ np.linalg.pinv(m[:3, :3])
            d["NORMAL"] = n / np.maximum(
                1e-10, np.linalg.norm(n, axis=1, keepdims=True)
            )
        for k in ["TEXCOORD_0", "TEXCOORD_1", "COLOR_0"]:
            if k in at:
                d[k] = source.acc(at[k])
        fmt = tuple((k, y.shape[1]) for k, y in d.items())
        # Glass can share a welded body mesh. Select faces in source coordinates.
        boxes = profile.get("glazing", {}).get(str(i))
        if boxes:
            centers = x[tri].mean(axis=1)
            mask = np.zeros(len(tri), dtype=bool)
            for low, high in boxes:
                mask |= ((low <= centers) & (centers <= high)).all(axis=1)
            indices, remap = np.unique(tri[mask], return_inverse=True)
            groups[len(j["materials"]), fmt, "Body"].append(
                (remap.reshape(-1, 3), {k: y[indices] for k, y in d.items()})
            )
            j["materials"].append({"name": "Tinted glass", "doubleSided": True})
            tri = tri[~mask]
        # Both sides share source surfaces. Split complete connected pieces
        # before merging materials, keeping the original normals and UVs.
        if i in sections:
            bins = collections.defaultdict(list)
            for index, (g, _, _) in enumerate(islands(x, tri)):
                bins[sections[i].get(index, "Body")].append(g)
        elif profile.get("split_panels") and i in profile["split_panels"]["nodes"]:
            spec = profile["split_panels"]
            bins = collections.defaultdict(list)
            for g, lo, hi in islands(x, tri, weld=False):
                side = "L" if lo[0] > 0 else "R"  # Both imports face +Z.
                panel = spec["prefix"] + side
                if i in spec.get("filter_nodes", []):
                    # Bounds are in source space, mirrored about X.
                    low, high = spec["bounds"]
                    if not (min(abs(lo[0]), abs(hi[0])) >= low[0]
                            and lo[0] * hi[0] > 0 and max(abs(lo[0]), abs(hi[0])) <= high[0]
                            and np.all(lo[1:] >= low[1:]) and np.all(hi[1:] <= high[1:])):
                        panel = "Body"
                bins[panel].append(g)
        elif profile.get("split_rules") and any(i in r["nodes"] for r in profile["split_rules"]):
            bins = collections.defaultdict(list)
            node_rules = [r for r in profile["split_rules"] if i in r["nodes"]]
            for g, lo, hi in islands(x, tri, weld=False):
                panel = "Body"
                for spec in node_rules:
                    low, high = spec["bounds"]
                    mirror = spec.get("mirror_x", True)
                    if mirror:
                        ok = (min(abs(lo[0]), abs(hi[0])) >= low[0]
                              and lo[0] * hi[0] > 0 and max(abs(lo[0]), abs(hi[0])) <= high[0]
                              and np.all(lo[1:] >= low[1:]) and np.all(hi[1:] <= high[1:]))
                    else:
                        ok = np.all(lo >= low) and np.all(hi <= high)
                    if ok:
                        if spec.get("sided", True):
                            panel = spec["prefix"] + ("L" if lo[0] > 0 else "R")
                        else:
                            panel = spec["prefix"]
                        break
                bins[panel].append(g)
        else:
            groups[p.get("material"), fmt, tags.get(i, "Body")].append((tri, d))
            continue
        for panel, faces in bins.items():
            idx, remap = np.unique(tri[np.concatenate(faces)], return_inverse=True)
            groups[p["material"], fmt, panel].append(
                (remap.reshape(-1, 3), {k: v[idx] for k, v in d.items()})
            )
    x = np.vstack([d["POSITION"] for g in groups.values() for _, d in g])
    R = np.eye(3)
    if profile["forward"][1] == "Y":
        R = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]])
    if profile["forward"][1] == "X":
        R = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]])
    if profile["forward"][0] == "+":
        R = np.diag([-1, 1, -1]) @ R
    x = x @ R.T
    scale = profile["length_m"] / np.ptp(x[:, 2])
    origin = (x.min(0) + x.max(0)) / 2
    origin[1] = x[:, 1].min()
    print(
        profile["folder"], (np.ptp(x, axis=0) * scale).round(2), len(groups), flush=True
    )
    motion = panel_motion.normalize(source, profile, tracks, R, origin, scale)
    for (mat, fmt, part), g in groups.items():
        # Undo the source pose before export so even the unplayed GLB is closed.
        closing = None
        if profile.get("source_open") and part in motion:
            hinge = profile["hinges"][part]
            closing = Rotation.from_rotvec(-np.radians(hinge["degrees"]))
        offsets = np.cumsum([0] + [len(d["POSITION"]) for _, d in g])
        p = dict(
            attributes={},
            indices=attr(
                np.vstack([tri + o for o, (tri, _) in zip(offsets, g)]).ravel(), True
            ),
        )
        if mat is not None:
            p["material"] = mat
        for k, _ in fmt:
            z = np.vstack([d[k] for _, d in g])
            if k == "POSITION":
                z = (z @ R.T - origin) * scale
            if k == "NORMAL":
                z = z @ R.T
            if closing and k == "POSITION":
                z = closing.apply(z - hinge["pivot"]) + hinge["pivot"]
            if closing and k == "NORMAL":
                z = closing.apply(z)
            p["attributes"][k] = attr(z)
        prims[part].append(p)
    for im in j.get("images", []):
        raw = source.view(im["bufferView"])
        pic = Image.open(io.BytesIO(raw))
        if max(pic.size) > 1024:
            pic.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
            buf = io.BytesIO()
            pic.save(
                buf,
                format="PNG" if im["mimeType"] == "image/png" else "JPEG",
                quality=92,
                compress_level=2,
            )
            raw = buf.getvalue()
        im["bufferView"] = add(raw)
    for mat in j["materials"]:
        override = profile.get("finishes", {}).get(mat.get("name"))
        if override:
            mat.setdefault("pbrMetallicRoughness", {}).update(override)
        if mat.get("name") in profile.get("smooth_finish", []):
            mat.pop("normalTexture", None)
            mat.get("extensions", {}).pop("KHR_materials_clearcoat", None)
        if mat.get("name") in profile.get("opaque", []):
            mat["alphaMode"] = "OPAQUE"
            mat.pop("emissiveTexture", None)
            mat["pbrMetallicRoughness"].pop("baseColorTexture", None)
        if mat.get("occlusionTexture", {}).get("texCoord", 0) > 1:
            del mat["occlusionTexture"]
        if mat.get("emissiveTexture", {}).get("texCoord", 0) > 1:
            del mat["emissiveTexture"]
            mat.pop("emissiveFactor", None)
        # Godot samples normals with the base color UV set. Avoid misplaced detail.
        base = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture", {})
        normal = mat.get("normalTexture")
        if normal and normal.get("texCoord", 0) != base.get("texCoord", 0):
            del mat["normalTexture"]
        pbr = mat.get("pbrMetallicRoughness", {})
        packed = pbr.get("metallicRoughnessTexture")
        if packed and packed.get("texCoord", 0) != base.get("texCoord", 0):
            del pbr["metallicRoughnessTexture"]
            pbr["metallicFactor"] = 0.25
            pbr["roughnessFactor"] = 0.32
        ext = mat.get("extensions", {})
        trans = ext.pop("KHR_materials_transmission", {}).get("transmissionFactor", 0)
        if trans > 0.2:
            pbr = mat.setdefault("pbrMetallicRoughness", {})
            color = pbr.setdefault("baseColorFactor", [1, 1, 1, 1])
            color[3] = max(0.2, 1 - trans)
            mat["alphaMode"] = "BLEND"
            pbr["metallicFactor"] = 0.1
        tint = profile.get("glass_tint", {}).get(mat.get("name"))
        if tint:
            mat["alphaMode"] = "BLEND"
            mat["pbrMetallicRoughness"] = dict(
                baseColorFactor=tint, metallicFactor=0.1, roughnessFactor=0.12
            )
        if not ext:
            mat.pop("extensions", None)
    for k in list(j):
        if k not in [
            "asset",
            "materials",
            "textures",
            "images",
            "samplers",
            "extensionsUsed",
        ]:
            j.pop(k)
    if "extensionsUsed" in j:
        j["extensionsUsed"] = [
            e for e in j["extensionsUsed"] if e != "KHR_materials_transmission"
        ]
    data.extend(bytes(-len(data) % 4))
    meshes, nodes = [], []
    for name, surfaces in prims.items():
        for start in range(0, len(surfaces), 64):
            nodes.append(
                dict(
                    mesh=len(meshes),
                    name=name if (name in motion or name == "SteerWheel") else "Body" + str(start // 64),
                )
            )
            meshes.append(dict(primitives=surfaces[start : start + 64]))
    extras = {}
    if motion:
        extras["panel_motion"] = motion
    if "SteerWheel" in prims and profile.get("steering_wheel"):
        # Compute steering wheel center pivot if not explicitly provided
        sw_cfg = profile["steering_wheel"]
        if "pivot" in sw_cfg:
            sw_pivot = sw_cfg["pivot"]
        else:
            sw_pts = []
            for (mat, fmt, part), g in groups.items():
                if part == "SteerWheel":
                    for _, d in g:
                        sw_pts.append((d["POSITION"] @ R.T - origin) * scale)
            sw_all = np.vstack(sw_pts)
            sw_pivot = ((sw_all.min(0) + sw_all.max(0)) / 2).tolist()
        extras["steer_wheel"] = {"pivot": sw_pivot}
    if extras:
        j["extras"] = extras
    j.update(
        scene=0,
        scenes=[dict(nodes=list(range(len(meshes))))],
        nodes=nodes,
        meshes=meshes,
        buffers=[dict(byteLength=len(data))],
        bufferViews=views,
        accessors=access,
    )
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out.write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(data), len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", type=int, nargs="+")
    profiles = json.loads((ROOT / "vehicle_profiles.json").read_text())
    manifest = {
        int(row["id"]): row
        for row in json.loads((ROOT / "vehicles/manifest.json").read_text())
    }
    for number in parser.parse_args().ids:
        if str(number) not in profiles:
            parser.error(f"No GLB profile for {number}")
        path = ROOT / "vehicles" / f"v{number:03d}.glb"
        with path.open("rb") as stream:
            if (
                hashlib.file_digest(stream, "sha256").hexdigest()
                != manifest[number]["sha256"]
            ):
                raise ValueError(f"Source mismatch for {number}")
        with TemporaryDirectory() as folder:
            flat = Path(folder) / "normalized.glb"
            convert(Source(path), profiles[str(number)], flat)
            build(number, flat)


if __name__ == "__main__":
    main()
