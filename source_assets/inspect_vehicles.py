"""Inventory named component candidates without claiming that names prove articulation."""

import json
import re
from pathlib import Path
from glb_source import ROOT, Source
from vehicle_geometry import model

PATTERNS = {
    "wheel": r"wheel|rim|tyre|tire|pneu|jante",
    "disc": r"brake.?dis[ck]|dis[ck].?brake|rotor",
    "caliper": r"call?iper|brembo",
    "door": r"door|porta|porte",
    "hood": r"hood|bonnet|capot",
    "trunk": r"trunk|boot.?lid|tailgate",
    "steering": r"steer|volant",
    "front lamp": r"head.?l|front.?light|lamp.av|pop.?up",
    "rear lamp": r"tail.?l|brake.?la|brake.?li|rear.?light|reverse.?l",
    "exhaust": r"exhaust|muffler|tail.?pipe|echappement",
    "spoiler": r"spoiler|rear.?wing|aileron",
    "wiper": r"wiper|essuie",
    "paint": r"paint|carros",
    "glass": r"glass|window|verre|windshield",
}


def inventory(number):
    if number in (66, 75):
        return json.loads((ROOT / f"blender/{number:03}.json").read_text())
    source = Source(ROOT / f"vehicles/v{number:03}.glb").model
    return {
        label: [row.get("name", str(i)) for i, row in enumerate(source.get(key, []))]
        for label, key in [
            ("nodes", "nodes"),
            ("materials", "materials"),
            ("rigs", "skins"),
            ("animations", "animations"),
        ]
    }


def main():
    results = {}
    report = [
        "# Vehicle component inventory",
        "",
        "All 72 cars use the shared wheel preview. **W** toggles rolling and steering. The four pivot names are FL, FR, RL and RR. Carrier counts refer to separate non-spinning assemblies. A zero means brake parts still need review. Each car has a coarse box and a separate closed-body convex hull. See the [showcase inventory](ANIMATION_PROGRESS.md) for the current rigs.",
        "",
        "The last column lists source name matches for manual inspection. A match can be a material, mesh, control or texture label. It does not prove a working hinge or a separate part. An absent match may mean the feature is merged or unnamed. Only #072 (pop-up headlights) and #134 (doors and rear wing) use source panel clips. Authored animations include Muscle Car Concept doors, hood, support rod and trunk (#012), Supra mirrors and lights (#069), BMW doors (#189) and the Daewoo Lanos hood and front doors (#190). Press P to toggle them. See the [full inventory](../../source_assets/component_inventory.json) for matching names, source animation names and rig information. #066 and #075 were inspected in Blender. Other counts refer to GLB skins and animation clips. Blender actions can include shader actions.",
        "",
        "| ID | Source rigs | Clips or actions | Wheel pivots | Carriers | Source name matches |",
        "|---|---:|---:|---:|---:|---|",
    ]
    for path in sorted((ROOT.parent / "resources/vehicles").glob("v*.tres")):
        number = int(path.stem[1:4])
        original = inventory(number)
        matches = {}
        for part, pattern in PATTERNS.items():
            labels = [
                s
                for s in original["nodes"] + original["materials"]
                if re.search(pattern, s, re.I)
            ]
            if labels:
                matches[part] = sorted(set(labels))
        prepared = Source(model(number)).model
        pivots = {
            n["name"]: n["translation"]
            for n in prepared["nodes"]
            if n["name"].startswith("Spin")
        }
        carriers = [
            n["name"] for n in prepared["nodes"] if n["name"].startswith("Carrier")
        ]
        key = f"{number:03}"
        results[key] = dict(
            rigs=original["rigs"],
            animations=original["animations"],
            name_matches=matches,
            panels=[
                n["name"] for n in prepared["nodes"] if n["name"].startswith("Panel")
            ],
            wheel_origins_model_space=pivots,
            carriers=carriers,
            source_node_count=len(original["nodes"]),
        )
        report.append(
            f"| {key} | {len(original['rigs'])} | {len(original['animations'])} | {len(pivots)} | {len(carriers)} | {', '.join(matches) or 'Manual inspection'} |"
        )
    assert len(results) == 72
    (ROOT / "component_inventory.json").write_text(
        json.dumps(results, indent=2, ensure_ascii=False) + "\n"
    )
    (ROOT.parent / "documentation/vehicles/COMPONENTS.md").write_text(
        "\n".join(report) + "\n"
    )


if __name__ == "__main__":
    main()
