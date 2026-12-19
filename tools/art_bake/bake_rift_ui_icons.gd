extends SceneTree

## 离线唯一缩略图烘焙；不进入正式存档或创建战斗实体。
var EDGE: int=96
var OUT: String="res://assets/rift/ui/icons/"
var _portraits: bool=false
var _viewport: SubViewport
var _host: Control

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	if not OS.get_user_data_dir().replace("\\","/").to_lower().contains("rift-ui-bake"):
		push_error("isolated data directory required")
		quit(1)
		return
	_portraits="--portraits" in OS.get_cmdline_user_args()
	if _portraits:
		EDGE=320
		OUT="res://assets/rift/ui/portraits/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var rules: Variant=load("res://resources/rift/run_v1.tres")
	var almanac: Script=load("res://scripts/adventure/ui/almanac_preview.gd")
	var held: Script=load("res://scripts/rift/battle/rift_held_ammo_art.gd")
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(EDGE,EDGE)
	_viewport.transparent_bg=true
	_viewport.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(_viewport)
	_host=Control.new()
	_host.size=Vector2(EDGE,EDGE)
	_host.process_mode=Node.PROCESS_MODE_DISABLED
	_viewport.add_child(_host)
	var count: int=0
	for id: String in rules.build_catalog.bases:
		var species: int=int(rules.build_catalog.bases[id].species)
		if not almanac.draw_thumbnail(_host,"plant",species,Rect2(12,12,EDGE-24,EDGE-24) if _portraits else Rect2(7,7,EDGE-14,EDGE-14)):
			push_error("missing native base "+id)
			quit(1)
			return
		if not await _save("base_%d"%species):
			quit(1)
			return
		count+=1
	for id: String in ([] if _portraits else rules.build_catalog.projectiles):
		var definition: Dictionary=rules.build_catalog.projectiles[id]
		var anchor:=Node2D.new()
		_host.add_child(anchor)
		anchor.position=Vector2(EDGE,EDGE)*0.5
		var visual: Node2D=held.create(definition)
		if visual==null:
			push_error("missing native projectile "+id)
			quit(1)
			return
		anchor.add_child(visual)
		visual.position=Vector2.ZERO
		if visual is Sprite2D:
			var bounds: Rect2=visual.get_rect()
			if bounds.size.x<=0 or bounds.size.y<=0:
				quit(1)
				return
			visual.scale=Vector2.ONE*minf(78.0/bounds.size.x,78.0/bounds.size.y)
			visual.position=-bounds.get_center()*visual.scale
		else:
			visual.scale=Vector2.ONE*(1.85 if id=="parasite" else 2.4)
			if id=="parasite":
				visual.position.x=7.0
		if not await _save("ammo_"+id):
			quit(1)
			return
		count+=1
	_viewport.free()
	print("RIFT_ICON_BAKE_PASS ",count)
	quit()

func _save(name: String) -> bool:
	_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var picture: Image=_viewport.get_texture().get_image()
	if picture==null or picture.is_empty() or picture.get_used_rect().size.x<8 or picture.get_used_rect().size.y<8:
		push_error("empty icon "+name)
		return false
	var result: Error=picture.save_webp(OUT+name+".webp",true,0.88)
	for child: Node in _host.get_children():
		_host.remove_child(child)
		child.free()
	print(name," ",picture.get_used_rect()," save=",result)
	return result==OK
