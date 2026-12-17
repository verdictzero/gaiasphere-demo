extends Node

# A stand-in for the Enviro and the Flora in tests of the mind: the weather and
# the wood are what it is told they are.

var rain := 0.0
var storm := 0.0
var wood := 1.0
var hour := 12.0
var sun_dir := Vector3(0, 1, 0)


func rain_now() -> float:
	return rain


func storm_now() -> float:
	return storm


func wooded_at(_at: Vector3, _within := 14.0, _full := 5) -> float:
	return wood
