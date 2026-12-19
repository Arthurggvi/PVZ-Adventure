extends Node
const Deck:=preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
func _ready() -> void:
	var board:=load("res://resources/adventure/stages/boards/midnight_city_boulevard.tres") as BoardDefinition
	var errors:=board.validate()
	var cells:=board.cell_definitions()
	var lanes:=board.lane_definitions()
	if cells.size()!=40 or lanes.size()!=4:
		errors.append("wrong topology")
	var outlines: Array[PackedVector2Array]=[]
	var max_error:=0.0
	for cell: BoardCellDefinition in cells:
		var polygon:=PackedVector2Array()
		for point: Vector2 in cell.hit_polygon:
			polygon.append(cell.position+point)
		outlines.append(polygon)
		var foot:=cell.position+Vector2(cell.ground_anchor_x,cell.ground_anchor_y)
		max_error=maxf(max_error,foot.distance_to(Deck.foot(cell.address.x,cell.address.y)))
		if absf(foot.y-lanes[cell.address.x].spawn_position.y)>.002:
			errors.append("foot/lane mismatch")
		if not Geometry2D.is_point_in_polygon(foot,polygon):
			errors.append("foot outside polygon")
		if Deck.project(Deck.unproject(foot)).distance_to(foot)>.002:
			errors.append("camera inverse mismatch")
		for i: int in range(polygon.size()):
			if polygon[i].distance_to(Deck.cell_polygon(cell.address.x,cell.address.y)[i])>.002:
				errors.append("grid projection mismatch")
		for other: BoardCellDefinition in cells:
			if other==cell:
				continue
			var other_poly:=Deck.cell_polygon(other.address.x,other.address.y)
			if Geometry2D.is_point_in_polygon(foot,other_poly):
				errors.append("overlapping hit regions")
	var stage:=load("res://resources/adventure/stages/midnight_city_boulevard.tres") as StageDefinition
	if stage.environment.lawn_mowers:
		errors.append("mowers must be disabled")
	var scale_ratio:=Deck.visual_scale(Deck.ROWS-1)/Deck.visual_scale(0)
	if scale_ratio<1.07 or scale_ratio>1.16:
		errors.append("row depth scale implausible")
	print("MIDNIGHT_PROJECTION cells=",cells.size()," lanes=",lanes.size()," anchor_error=",max_error,
		" near_far_ratio=",scale_ratio," errors=",errors)
	get_tree().quit(0 if errors.is_empty() else 1)
