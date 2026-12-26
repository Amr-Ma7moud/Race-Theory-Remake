"""Bake lightweight, detached closed-body proxies in model space."""

import itertools
import numpy as np
from glb_source import ROOT, Source


def points(source):
    doc = source.model
    for clip in doc.get("animations", []):
        if clip["name"] != "Showcase":
            continue
        for channel in clip["channels"]:
            target = channel["target"]
            sampler = clip["samplers"][channel["sampler"]]
            doc["nodes"][target["node"]][target["path"]] = source.acc(
                sampler["output"]
            )[0]
    vertices = np.vstack(
        [
            xyz
            for i, _, _, xyz in source.walk()
            if doc["nodes"][i]["name"].startswith(("Body", "Panel"))
        ]
    )
    # Preserve the axis extrema and sample the roof, shoulders and overhangs.
    axes = np.array(
        [v for v in itertools.product(range(-2, 3), repeat=3) if 1 in map(abs, v)],
        dtype=float,
    )
    indices = [np.argmax(vertices @ axis) for axis in axes]
    return np.unique(vertices[indices].round(5), axis=0)


if __name__ == "__main__":
    folder = ROOT.parent / "resources/vehicles/hulls"
    folder.mkdir(exist_ok=True)
    for path in sorted((ROOT.parent / "assets/vehicles").glob("v*/model.glb")):
        hull = points(Source(path))
        if len(hull) < 4 or not np.isfinite(hull).all():
            raise ValueError(path)
        values = ", ".join(str(v) for v in hull.ravel())
        (folder / (path.parent.name[:4] + ".tres")).write_text(
            '[gd_resource type="ConvexPolygonShape3D" format=3]\n\n'
            "[resource]\nmargin = 0.01\npoints = PackedVector3Array(" + values + ")\n"
        )
