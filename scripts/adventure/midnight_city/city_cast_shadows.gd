## One bounded batch of directional ground penumbrae, under the native
## combat canvas. Native per-actor contact shadows and their state stay intact.
extends CanvasLayer
const CAPACITY := 192
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
var _batch: MultiMesh
var _instance: MultiMeshInstance2D
func _ready() -> void:
	layer=-1
	follow_viewport_enabled=true
	_batch=MultiMesh.new()
	_batch.transform_format=MultiMesh.TRANSFORM_2D
	_batch.use_custom_data=true
	var quad := QuadMesh.new()
	quad.size=Vector2.ONE
	_batch.mesh=quad
	_batch.instance_count=CAPACITY
	_batch.visible_instance_count=0
	_instance=MultiMeshInstance2D.new()
	_instance.multimesh=_batch
	var material := ShaderMaterial.new()
	material.shader=preload("res://shaders/adventure/midnight_city/world3d_cast_shadow.gdshader")
	var deck := Deck.walkway_polygon() # 影子覆盖控制走道和接桥，种植命中仍只认土格。
	var tl: Vector2=deck[0] # 远左角。
	var tr: Vector2=deck[1] # 远右角。
	var br: Vector2=deck[2] # 近右角。
	var bl: Vector2=deck[3] # 近左角。
	material.set_shader_parameter("deck_edges",Vector4(tl.x,tr.x,bl.x,br.x))
	material.set_shader_parameter("deck_y",Vector2(tl.y,br.y))
	_instance.material=material
	add_child(_instance)
func update_entries(entries: Dictionary) -> void:
	if _batch==null or not visible:
		return
	var count:=0
	for entry: Dictionary in entries.values():
		var actor := (entry["actor"] as WeakRef).get_ref() as Character000Base
		if not is_instance_valid(actor) or not is_instance_valid(actor.shadow) or not actor.shadow.is_visible_in_tree():
			continue
		var cast: Vector2=entry.get("cast_now",Vector2.ZERO)
		var alpha: float=entry.get("opacity_now",0.0)
		var length := cast.length()
		if alpha<.009 or length<4.0:
			continue
		var foot:=actor.shadow.global_position
		if not Deck.supports_actor(foot):
			continue
		var row:=actor.lane if actor.lane>=0 else Deck.nearest_row(foot.y)
		var width:=clampf(actor.shadow.get_rect().size.x*absf(actor.shadow.global_scale.x)*.58*Deck.visual_scale(row),15.0,66.0)
		var dir:=cast/length
		var axis:=dir*(length+width*.25)
		var cross:=dir.orthogonal()*width
		var pose:=Transform2D(axis,cross,foot+dir*(length*.5-width*.10))
		_batch.set_instance_transform_2d(count,pose)
		_batch.set_instance_custom_data(count,Color(alpha*actor.shadow.modulate.a,0,0,0))
		count+=1
		if count>=CAPACITY:
			break
	_batch.visible_instance_count=count
func set_reduced(value: bool) -> void:
	visible=not value
	if _batch!=null and value:
		_batch.visible_instance_count=0
