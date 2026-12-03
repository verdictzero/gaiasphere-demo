extends Node3D

# A stand-in for the island in tests that need only its ground: flat at y = 0
# everywhere (SCRIPT_power.gd asks it for heights, `height_at`).


func height_at(_at: Vector3, _fallback := 0.0) -> float:
	return 0.0
