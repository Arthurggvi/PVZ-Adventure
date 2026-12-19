## Frozen calibrated content, grouped by 45-floor cycle. No audit or player data.
extends RefCounted
class_name LadderCalibratedCatalog

const ROOT := "res://resources/ladder/calibrated/"
## Lightweight metadata for the floor rail; never loads full battle resources.
const WAVES: Array[int] = [
	5,5,5,5,0,5,5,5,5,0,5,5,5,10,0,5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,10,5,0,5,5,5,5,0,5,5,10,10,0,
	5,5,5,5,0,5,5,5,10,0,10,5,10,10,0,5,5,10,10,0,5,5,5,5,0,10,5,10,10,0,5,5,5,10,0,5,5,5,10,0,5,10,10,10,0,
	5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,10,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,5,5,0,5,5,5,5,0,10,10,5,10,0,
	5,5,10,5,0,5,5,5,10,0,10,5,10,10,0,10,5,5,10,0,5,5,5,10,0,10,5,10,10,0,5,5,5,10,0,5,5,5,10,0,10,5,5,10,0,
	5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,5,10,0,5,5,5,10,0,5,5,5,5,0,5,5,5,5,0,5,5,5,10,0,5,5,10,10,0,
	5,5,5,10,0,5,5,5,10,0,10,5,10,10,0,5,5,10,10,0,5,5,5,10,0,10,5,10,10,0,5,5,5,10,0,5,5,5,10,0,5,10,10,10,0,
	5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,10,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,5,10,0,5,5,5,10,0,10,10,5,10,0,
	5,5,5,5,0,5,5,5,10,0,10,5,10,10,0,10,5,5,10,0,5,5,5,10,0,10,5,10,10,0,5,5,5,10,0,5,5,5,10,0,10,5,5,10,0,
	5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,5,10,0,5,5,5,10,0,5,10,5,10,0,5,5,5,10,0,5,5,5,10,0,5,5,10,10,0,
	5,5,5,10,0,5,5,5,10,0,10,5,10,10,0,5,5,10,10,0,5,5,5,10,0,10,5,10,10,0,5,5,5,10,0,5,5,5,10,0,5,10,10,10,0,
]

static func wave_count(number: int) -> int:
	return WAVES[number - 1] if number >= 1 and number <= WAVES.size() else -1

## Resolve only the requested cycle. No scene or mutable battle-state cache.
static func row_at(number: int) -> Dictionary:
	if number < 1 or number > WAVES.size():
		return {}
	var cycle: int = (number - 1) / 45
	var path: String = ROOT + "cycle_%02d.json" % cycle
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Missing calibrated ladder content: " + path)
		return {}
	var rows: Variant = JSON.parse_string(file.get_as_text())
	if not rows is Array or rows.size() != 45:
		push_error("Invalid calibrated ladder cycle: " + path)
		return {}
	var row: Variant = rows[(number - 1) % 45]
	return row if row is Dictionary else {}

static func integers(value: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in value:
		out[int(key)] = int(value[key])
	return out

static func tiers(value: Dictionary) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for key in value:
		out[StringName(key)] = int(value[key])
	return out
