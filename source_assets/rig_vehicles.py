"""Build static bodies and independently poseable wheel assemblies in existing GLBs."""

import argparse, json, struct
import numpy as np
from glb_source import ROOT, Source
from vehicle_geometry import islands, model, candidates
from scipy.spatial.transform import Rotation

CORNERS = ("FL", "FR", "RL", "RR")


def split(source, anchors, number):
    parts = {"Body": []}
    for i, p, m, x in source.walk():
        t = source.acc(p["indices"]).reshape(-1, 3)
        attr = {k: source.acc(a) for k, a in p["attributes"].items()}
        mat = p["material"]
        node_name = source.model["nodes"][i]["name"]
        if node_name.startswith("Panel"):
            pivot = source.model["extras"]["panel_motion"][node_name]["pivot"]
            attr["POSITION"] = x - pivot
            parts.setdefault(node_name, []).append((mat, t.ravel(), attr))
            continue
        if node_name == "SteerWheel":
            pivot = source.model["extras"]["steer_wheel"]["pivot"]
            attr["POSITION"] = x - pivot
            parts.setdefault(node_name, []).append((mat, t.ravel(), attr))
            continue
        name = source.model["materials"][mat]["name"].lower()
        bins = {}
        for g, lo, hi in islands(x, t):
            c = (hi + lo) / 2
            key = ("F" if c[2] < 0 else "R") + ("L" if c[0] < 0 else "R")
            hub, r, w, _ = anchors[key]
            part = "Body"
            if (
                abs(c[0] - hub[0]) < w / 2 + 0.035
                and abs(c[2] - hub[2]) < r
                and hi[1] < hub[1] + r + 0.025
            ):
                pts = x[t[g].ravel()] - hub
                radial = np.linalg.norm(pts[:, 1:], axis=1)
                if radial.max() < r * 1.045 and abs(pts[:, 0]).max() < w / 2 + 0.05:
                    # Calipers move with steering but never rotate with the wheel.
                    fixed = (
                        mat == 22
                        if number == 101
                        else "caliper" in name
                        or "calliper" in name
                        # ZAZ front calipers share the black tire material.
                        or (number == 190 and mat == 6 and key.startswith("F")
                            and len(g) == 28 and abs(c[0]) < 0.76)
                        or (number, mat) in [(58, 22), (123, 9)]
                        or (
                            "brake" in name
                            and np.linalg.norm(c[1:] - hub[1:]) > r * 0.19
                        )
                    )
                    part = ("Carrier" if fixed else "Spin") + key
            bins.setdefault(part, []).append(g)
        for part, groups in bins.items():
            indices, tri = np.unique(t[np.concatenate(groups)], return_inverse=True)
            values = {k: v[indices] for k, v in attr.items()}
            if part != "Body":
                values["POSITION"] = values["POSITION"] - anchors[part[-2:]][0]
            parts.setdefault(part, []).append((mat, tri.ravel(), values))
    return parts


def from_blender(source, number):
    # These creator exports face +Z. Keep their existing vehicle definition transforms.
    parts = {"Body": []}
    anchors = {}
    for i, p, m, x in source.walk():
        part = "Body"
        if i:
            root = (i - 1) // 5 * 5 + 1 if number == 75 else (i + 1) // 2 * 2
            node = source.model["nodes"][root]
            origin = np.array(node["translation"])
            key = ("F" if origin[2] > 0 else "R") + ("L" if origin[0] > 0 else "R")
            anchors[key] = (origin, None, None, None)
            part = (
                "Carrier" if (i - root >= 3 if number == 75 else i != root) else "Spin"
            ) + key

            undo = Rotation.from_quat(node.get("rotation", [0, 0, 0, 1])).as_matrix().T
            x = (x - origin) @ undo.T
            m[:3, :3] = undo @ m[:3, :3]
        d = {"POSITION": x}
        for k, v in p["attributes"].items():
            if k == "NORMAL":
                d[k] = source.acc(v) @ np.linalg.inv(m[:3, :3])
            elif k.startswith(("TEXCOORD", "COLOR")):
                d[k] = source.acc(v)
        parts.setdefault(part, []).append(
            (p["material"], source.acc(p["indices"]).ravel(), d)
        )
    return anchors, parts


def pack(source, parts, anchors, path):
    doc = source.model
    buf = bytearray()
    views = []
    access = []
    meshes = []
    nodes = []

    def block(raw):
        buf.extend(bytes(-len(buf) % 4))
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=len(raw)))
        buf.extend(raw)
        return len(views) - 1

    def accessor(x, timeline=False):
        scalar = x.ndim == 1
        x = x.astype(
            ("H" if x.max() < 65535 else "I") if scalar and not timeline else "f"
        )
        row = dict(
            bufferView=block(x.tobytes()),
            componentType={"H": 5123, "I": 5125, "f": 5126}[x.dtype.char],
            count=len(x),
            type="SCALAR" if scalar else "VEC" + str(x.shape[1]),
        )
        if timeline:
            row.update(min=[float(x.min())], max=[float(x.max())])
        elif not scalar:
            row.update(min=x.min(0).tolist(), max=x.max(0).tolist())
        access.append(row)
        return len(access) - 1

    motion = doc.get("extras", {}).pop("panel_motion", {})
    steer = doc.get("extras", {}).pop("steer_wheel", None)
    clip = dict(name="Showcase", channels=[], samplers=[])
    for part, items in parts.items():
        prims = []
        for mat, tri, d in items:
            prims.append(
                dict(
                    material=mat,
                    indices=accessor(tri),
                    attributes={k: accessor(x) for k, x in d.items()},
                )
            )
        for offset in range(0, len(prims), 64):
            node = dict(
                name=part if part != "Body" else "Body" + str(offset // 64),
                mesh=len(meshes),
            )
            if part in motion:
                node["translation"] = motion[part]["pivot"]
                for channel in motion[part]["channels"]:
                    clip["channels"].append(
                        dict(
                            sampler=len(clip["samplers"]),
                            target=dict(node=len(nodes), path=channel["path"]),
                        )
                    )
                    clip["samplers"].append(
                        dict(
                            input=accessor(np.array(channel["times"]), True),
                            output=accessor(np.array(channel["values"])),
                        )
                    )
            elif part == "SteerWheel" and steer:
                node["translation"] = steer["pivot"]
            elif part != "Body":
                assert offset == 0
                node["translation"] = anchors[part[-2:]][0].tolist()
            nodes.append(node)
            meshes.append(dict(primitives=prims[offset : offset + 64]))
    if motion:
        doc["animations"] = [clip]
    for im in doc.get("images", []):
        im["bufferView"] = block(source.view(im["bufferView"]))
    buf.extend(bytes(-len(buf) % 4))
    doc.update(
        scene=0,
        scenes=[dict(nodes=list(range(len(nodes))))],
        nodes=nodes,
        meshes=meshes,
        buffers=[dict(byteLength=len(buf))],
        accessors=access,
        bufferViews=views,
    )
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    tmp = path.with_suffix(".writing")
    with tmp.open("wb") as f:
        f.write(
            struct.pack(
                "<4sIII4s", b"glTF", 2, 28 + len(js) + len(buf), len(js), b"JSON"
            )
        )
        f.write(js)
        f.write(struct.pack("<I4s", len(buf), b"BIN\0"))
        f.write(buf)
    tmp.replace(path)


def build(number, normalized=None):
    path = model(number)
    if number in (66, 75):
        normalized = ROOT / f"blender/v{number:03d}.glb"
    src = Source(normalized or path)
    if any(n.get("name") == "SpinFL" for n in src.model["nodes"]):
        return
    count = sum(
        src.model["accessors"][p["indices"]]["count"] for _, p, _, _ in src.walk()
    )
    if number in [66, 75]:
        anchors, parts = from_blender(src, number)
    else:
        anchors = candidates(src)
        if len(anchors) != 4:
            raise ValueError(f"{number}: inspect tire geometry")
        parts = split(src, anchors, number)
    assert sum(len(t) for group in parts.values() for _, t, _ in group) == count
    for key in CORNERS:
        xyz = np.vstack([d["POSITION"] for _, _, d in parts["Spin" + key]])
        assert np.ptp(xyz, axis=0)[1] > 0.4
    print(
        number,
        [(k, sum(len(t) // 3 for _, t, _ in g)) for k, g in parts.items()],
        flush=True,
    )
    pack(src, parts, anchors, path)
    side = path.with_suffix(".glb.import")
    if src.model.get("animations"):
        side.write_text(
            side.read_text().replace("animation/import=false", "animation/import=true")
        )
    side.write_text(
        side.read_text().replace("generate_lods=false", "generate_lods=true")
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", nargs="+", type=int)
    for n in parser.parse_args().ids:
        build(n)
