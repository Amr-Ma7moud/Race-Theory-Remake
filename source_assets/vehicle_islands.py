"""Reviewed components in otherwise merged, normalized vehicle meshes."""

import json
from pathlib import Path
import numpy as np
from panel_motion import hinge_motion

RULES_PATH = Path(__file__).resolve().parent / "vehicle_island_rules.json"

# Centre, selection bounds and triangle count, in the normalized metre frame.
# Only whole connected islands are selected so no triangles are torn at a seam.
STEERING = {
    101: ([-0.344, 0.846, -0.202], [-0.52, 0.68, -0.27], [-0.17, 1.02, -0.16], 2544),
    3: ([-0.388, 0.818, -0.324], [-0.57, 0.65, -0.41], [-0.20, 0.99, -0.24], 332),
    62: ([-0.288, 0.694, -0.391], [-0.45, 0.54, -0.45], [-0.13, 0.85, -0.34], 5783),
    100: ([-0.368, 0.769, -0.348], [-0.56, 0.58, -0.39], [-0.18, 0.96, -0.30], 278),
}
LAMPS = {
    101: "Vc30lights11Mtl",
    112: "euansenna_headlight",
    99: "lights.001",
    103: "lights.001",
    100: "Vehicle_Exterior_mm_lights",
    105: "Light",
    114: "Lights",
    115: "Porsche_718SpyderRSRewardRecycled_2024LightA_Material",
    128: "Bugatti_Tourbillon_2026LightEmissiveA_Material",
    133: "CSR2_Light",
}


def rules_for(number):
    if not RULES_PATH.exists():
        return {}
    return json.loads(RULES_PATH.read_text()).get(str(number), {})


def has_unweld_rules(number):
    rule = rules_for(number)
    if rule.get("steering_wheel", {}).get("unweld"):
        return True
    if any(spec.get("unweld") for spec in rule.get("panels", {}).values()):
        return True
    return any(
        entry.get("unweld")
        for items in rule.get("lamps", {}).values()
        for entry in items
    )


def _matches(spec, material, count, lo, hi, unweld_only):
    if bool(spec.get("unweld", False)) != unweld_only:
        return False
    mats = spec.get("materials")
    if mats is not None and material not in mats:
        return False
    ex = spec.get("exclude_materials")
    if ex is not None and material in ex:
        return False
    if count < spec.get("min_tris", 0):
        return False
    if "max_tris" in spec and count > spec["max_tris"]:
        return False
    for b_lo, b_hi in spec.get("exclude_boxes", []):
        if (lo >= np.asarray(b_lo)).all() and (hi <= np.asarray(b_hi)).all():
            return False
    for b_lo, b_hi in spec.get("boxes", []):
        if (lo >= np.asarray(b_lo)).all() and (hi <= np.asarray(b_hi)).all():
            return True
    c = (lo + hi) * 0.5
    max_size = spec.get("max_size")
    size_ok = max_size is None or np.all((hi - lo) <= np.asarray(max_size))
    if size_ok:
        for b_lo, b_hi in spec.get("center_boxes", []):
            if (c >= np.asarray(b_lo)).all() and (c <= np.asarray(b_hi)).all():
                return True
    return False


def pivots(doc, number):
    result = {}
    if number in STEERING:
        pivot = STEERING[number][0]
        doc.setdefault("extras", {})["steer_wheel"] = {"pivot": pivot}
        result["SteerWheel"] = pivot
    if number == 123:
        # Tilt about the line joining the two upper hinge pins.
        pivot = [0, 0.968, 1.955]
        profile = {"hinges": {"PanelWing": {"pivot": pivot, "degrees": [-16, 0, 0]}}}
        doc.setdefault("extras", {}).setdefault("panel_motion", {}).update(
            hinge_motion(profile)
        )
        result["PanelWing"] = pivot
    rule = rules_for(number)
    sw = rule.get("steering_wheel")
    if sw:
        doc.setdefault("extras", {})["steer_wheel"] = {"pivot": sw["pivot"]}
        result["SteerWheel"] = sw["pivot"]
    panels = rule.get("panels")
    if panels:
        doc.setdefault("extras", {}).setdefault("panel_motion", {}).update(
            hinge_motion({"hinges": panels})
        )
        for name, spec in panels.items():
            result[name] = spec["pivot"]
    return result


def moving_part(number, material, count, lo, hi, unweld_only=False):
    if not unweld_only:
        if number == 101 and material != "Vc30swhigh1Mtl":
            pass
        elif number in STEERING:
            _, lower, upper, _ = STEERING[number]
            if (lo >= lower).all() and (hi <= upper).all():
                return "SteerWheel"
        if number == 123 and material == "Material.008" and count == 3352 and lo[1] > 0.94:
            return "PanelWing"
    rule = rules_for(number)
    sw = rule.get("steering_wheel")
    if sw and _matches(sw, material, count, lo, hi, unweld_only):
        return "SteerWheel"
    for name, spec in rule.get("panels", {}).items():
        if _matches(spec, material, count, lo, hi, unweld_only):
            return name
    return "Body"


def expected_tris(number, part):
    if part == "SteerWheel" and number in STEERING:
        return STEERING[number][3]
    if part == "PanelWing" and number == 123:
        return 3352
    rule = rules_for(number)
    if part == "SteerWheel" and rule.get("steering_wheel"):
        return rule["steering_wheel"].get("expected_tris")
    if part in rule.get("panels", {}):
        return rule["panels"][part].get("expected_tris")
    return None


def lamp_materials(doc, number, mat):
    original = doc["materials"][mat]
    mname = original.get("name", "")
    result = {}
    if mname == LAMPS.get(number):
        for key in ("Head", "Tail"):
            result[key] = len(doc["materials"])
            doc["materials"].append(dict(original, name="Lens" + key))
    lamp_rules = rules_for(number).get("lamps", {}).get(mname, [])
    for spec in lamp_rules:
        sname = spec["surface"]
        if sname not in result:
            result[sname] = len(doc["materials"])
            doc["materials"].append(dict(original, name=sname))
    return result


def match_lamp(number, mname, count, lo, hi, lenses, unweld_only=False):
    if not lenses:
        return None
    lamp_rules = rules_for(number).get("lamps", {}).get(mname, [])
    has_unweld = any(spec.get("unweld") for spec in lamp_rules)
    for spec in lamp_rules:
        if _matches(spec, mname, count, lo, hi, unweld_only):
            return lenses[spec["surface"]]
    if unweld_only == has_unweld:
        if "Head" in lenses and hi[2] < -1.25:
            return lenses["Head"]
        if "Tail" in lenses and lo[2] > 1.5 and hi[1] > 0.48:
            return lenses["Tail"]
    return None
