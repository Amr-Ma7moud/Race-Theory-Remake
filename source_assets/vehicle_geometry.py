"""Connected surface analysis on normalized, metre-scale vehicle models."""

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from glb_source import ROOT


def islands(x, t, *, weld=True):
    # Preserve distinct indices where closed panels touch the frame.
    f = t
    if weld:
        _, inv = np.unique(np.round(x, 5), axis=0, return_inverse=True)
        f = inv.ravel()[t]
    _, labels = connected_components(
        coo_matrix(
            (np.ones(f.size, dtype="B"), (f.ravel(), np.roll(f, 1, 1).ravel())),
            shape=(int(f.max()) + 1,) * 2,
        ),
        directed=False,
    )
    lab = labels[f[:, 0]]
    idx = lab.argsort()
    for g in np.split(idx, np.flatnonzero(np.diff(lab[idx])) + 1):
        z = x[t[g].ravel()]
        yield g, z.min(0), z.max(0)


def model(number):
    return next((ROOT.parent / "assets/vehicles").glob(f"v{number:03}_*/model.glb"))


def candidates(source, clearance=0.04):
    found = {}
    for i, p, m, x in source.walk():
        triangles = source.acc(p["indices"]).reshape(-1, 3)
        for g, lo, hi in islands(x, triangles):
            c = (hi + lo) / 2
            w, h, d = hi - lo
            if (
                abs(c[0]) < 0.43
                or abs(c[2]) < 0.68
                or lo[1] > clearance
                or not (0.43 < h < 0.95 and abs(h - d) < 0.06 and 0.09 < w < 0.57)
            ):
                continue
            corner = ("F" if c[2] < 0 else "R") + ("L" if c[0] < 0 else "R")
            if corner not in found or found[corner][1] < h / 2:
                found[corner] = (c, h / 2, w, p["material"])
    return found
