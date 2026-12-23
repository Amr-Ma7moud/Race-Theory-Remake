class_name VehicleDefinition
extends Resource

const Stats = preload("res://scripts/vehicles/vehicle_stats.gd")

@export var catalog_id: int
@export var display_name: String
# Keep catalog scans lightweight. A PackedScene property would load every car.
@export_file("*.glb") var model_path: String
@export var visual_transform := Transform3D.IDENTITY
@export var stats: Stats
