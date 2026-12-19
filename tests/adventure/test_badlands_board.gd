extends Node

# Validate independent board geometry without launching or mutating a save.
func _ready() -> void:
	var board := load("res://resources/adventure/stages/boards/wonderland_badlands.tres") as BoardDefinition
	if board == null:
		push_error("BADLANDS: missing board")
		get_tree().quit(1)
		return
	var errors := board.validate()
	var cells := board.cell_definitions()
	var lanes := board.lane_definitions()
	if cells.size() != 55 or lanes.size() != 5:
		errors.append("incorrect 5x11 topology")
	var polygons: Array[PackedVector2Array] = []
	for cell: BoardCellDefinition in cells:
		if cell.address.y >= 11 or cell.address.x >= lanes.size():
			errors.append("out-of-range cell")
			continue
		var lane: BoardLaneDefinition = lanes[cell.address.x]
		if absf(cell.position.y + cell.ground_anchor_y - lane.spawn_position.y) > 0.002:
			errors.append("foot/lane mismatch: " + str(cell.cell_id))
		var polygon := PackedVector2Array()
		for p: Vector2 in cell.hit_polygon:
			polygon.append(p + cell.position)
		polygons.append(polygon)
		var center := cell.position + cell.size * 0.5
		if not Geometry2D.is_point_in_polygon(center, polygon):
			errors.append("center outside polygon: " + str(cell.cell_id))
		if cell.position.x + cell.size.x >= lane.spawn_position.x:
			errors.append("spawn inside board")
		if cell.address.y == 0 and lane.mower_position.x >= cell.position.x:
			errors.append("mower inside first column")
	for i: int in range(polygons.size()):
		var center := cells[i].position + cells[i].size * 0.5
		for j: int in range(polygons.size()):
			if i != j and Geometry2D.is_point_in_polygon(center, polygons[j]):
				errors.append("ambiguous center")
	print("BADLANDS: cells=%d lanes=%d errors=%s" % [cells.size(), lanes.size(), str(errors)])
	get_tree().quit(0 if errors.is_empty() else 1)
