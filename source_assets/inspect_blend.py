"""Run in Blender with --disable-autoexec --python inspect_blend.py -- ID FILE."""

import json
from pathlib import Path
import sys

import bpy

number, source = sys.argv[-2:]
bpy.ops.wm.open_mainfile(
    filepath=str(Path(source).resolve()), load_ui=False, use_scripts=False
)
objects = list(bpy.context.scene.objects)
result = {
    "nodes": [obj.name for obj in objects if obj.type == "MESH"],
    "materials": [mat.name for mat in bpy.data.materials if mat.users],
    "rigs": [obj.name for obj in objects if obj.type == "ARMATURE"],
    "animations": [action.name for action in bpy.data.actions],
}
Path(__file__).with_name("blender").joinpath(number + ".json").write_text(
    json.dumps(result, indent=2) + "\n"
)
