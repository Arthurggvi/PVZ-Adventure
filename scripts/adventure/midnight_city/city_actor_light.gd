## Stage-owned surface adapter. Native material ownership, animation,
## status tints, alpha and hit flashes remain with BodyCharacter.
extends RefCounted

const SURFACE := preload("res://shaders/adventure/midnight_city/world3d_actor_light.gdshader")
const CONTACT := preload("res://shaders/adventure/midnight_city/world3d_actor_contact.gdshader")
var _surface: ShaderMaterial
var _contact: ShaderMaterial
var _world: Node
var _cast_layer: CanvasLayer
var _entries: Dictionary = {}
var _clock: float = 0.0
var _refresh_cursor: int = 0
var _refresh_elapsed: float = 0.0
var _reduced: bool = false
var _applied_parts: int = 0
var _native_parts: int = 0
## 由都市之心灯架维护的脚点、光轴斜率和能量。普通关卡与退场后为空。
var _spot_field:Array[Vector4]=[]

func configure(world: Node) -> void:
	_world=world
	_cast_layer=preload("res://scripts/adventure/midnight_city/city_cast_shadows.gd").new()
	_cast_layer.name="MidnightDirectionalShadows"
	world.add_child(_cast_layer)
	_surface=ShaderMaterial.new()
	_surface.shader=SURFACE
	_contact=ShaderMaterial.new()
	_contact.shader=CONTACT
	for m: ShaderMaterial in [_surface,_contact]:
		m.set_shader_parameter("road_irradiance",world.road_field_texture())
		m.set_shader_parameter("scene_light_data",world.light_data_texture())

func register(actor: Character000Base) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(actor.body):
		return false
	var id := actor.get_instance_id()
	if _entries.has(id):
		return false
	_entries[id]={"actor":weakref(actor),"body":weakref(actor.body),"parts":{},"tone":Color.WHITE,"target":Color.WHITE}
	var callback := _refresh.bind(id)
	if not actor.body.render_surface_changed.is_connected(callback):
		actor.body.render_surface_changed.connect(callback)
	_refresh(id)
	var sample: Dictionary=_world.actor_light_sample(actor.global_position)
	_entries[id]["target"]=sample["tone"]
	_entries[id]["tone"]=sample["tone"]
	_entries[id]["cast"]=sample["cast"]
	_entries[id]["cast_now"]=sample["cast"]
	_entries[id]["opacity"]=sample["opacity"]
	_entries[id]["opacity_now"]=sample["opacity"]
	return true

func _effective(part: CanvasItem) -> Material:
	var p: CanvasItem=part
	while is_instance_valid(p) and p.use_parent_material:
		p=p.get_parent() as CanvasItem
	return p.material if is_instance_valid(p) else null

func _release_binding(binding: Dictionary) -> void:
	var part := (binding["part"] as WeakRef).get_ref() as CanvasItem
	if not is_instance_valid(part):
		return
	# A native owner can replace a material at any time. Release only ours.
	if part.material==_surface or part.material==_contact:
		part.material=binding["original"]
		if not part.use_parent_material:
			part.use_parent_material=bool(binding["inherited"])

func _restore(entry: Dictionary) -> void:
	for binding: Dictionary in entry["parts"].values():
		_release_binding(binding)
	entry["parts"].clear()

func _install(part: CanvasItem,entry: Dictionary,m: ShaderMaterial,seen: Dictionary) -> void:
	var id := part.get_instance_id()
	seen[id]=true
	var bindings: Dictionary=entry["parts"]
	if bindings.has(id):
		var old: Dictionary=bindings[id]
		if part.material==m and not part.use_parent_material:
			# Check original inherited owner when native body-level material
			# changes. Do not reassign unchanged materials every refresh.
			if not bool(old["inherited"]):
				return
			var parent := part.get_parent() as CanvasItem
			if parent==null or _effective(parent)==null:
				return
		_release_binding(old)
		bindings.erase(id)
	if _effective(part)!=null:
		_native_parts+=1
		return
	bindings[id]={"part":weakref(part),"original":part.material,"inherited":part.use_parent_material}
	part.use_parent_material=false
	part.material=m
	_applied_parts+=1

func _collect(node: Node,entry: Dictionary,seen: Dictionary) -> void:
	if node is Sprite2D or node is AnimatedSprite2D:
		_install(node as CanvasItem,entry,_surface,seen)
	for child: Node in node.get_children():
		_collect(child,entry,seen)

func _refresh(id: int) -> void:
	if not _entries.has(id):
		return
	var entry: Dictionary=_entries[id]
	var actor := (entry["actor"] as WeakRef).get_ref() as Character000Base
	if not is_instance_valid(actor) or not is_instance_valid(actor.body) or _reduced:
		_restore(entry)
		return
	var seen: Dictionary={}
	_collect(actor.body,entry,seen)
	var shadow := actor.get("shadow") as CanvasItem
	if is_instance_valid(shadow):
		_install(shadow,entry,_contact,seen)
	var bindings: Dictionary=entry["parts"]
	for identity: int in bindings.keys():
		if not seen.has(identity):
			_release_binding(bindings[identity])
			bindings.erase(identity)

func set_reduced(value: bool) -> void:
	if _reduced==value:
		return
	_reduced=value
	if is_instance_valid(_cast_layer):
		_cast_layer.set_reduced(value)
	for id: int in _entries.keys():
		_refresh(id)

func _detach(id: int,entry: Dictionary) -> void:
	var body := (entry["body"] as WeakRef).get_ref() as BodyCharacter
	if is_instance_valid(body):
		var callback := _refresh.bind(id)
		if body.render_surface_changed.is_connected(callback):
			body.render_surface_changed.disconnect(callback)
		body.set_environment_color(Color.WHITE)
	_restore(entry)

## [param spots] 与灯阵共用同一份采光数据。空数组解除场地关联，返回演员的接光材质。
func link_spots(spots:Array[Vector4]) -> ShaderMaterial:
	_spot_field=spots
	return _surface


## 由 [param foot] 到各个光斑的距离确定影长与方向。只改变 [param entry] 下一帧的投影目标，保留角色自身的冻结、受击表现。
func _concert_shadow(foot:Vector2,entry:Dictionary) -> void:
	var energy:=0. # 加权总亮度。
	var axis:=Vector2.ZERO # 不同角度的光源相消后，阴影相应收短。
	for lamp:Vector4 in _spot_field: # 同一行内的直接光，横扫时连续过渡。
		var d:=foot-Vector2(lamp.x,lamp.y) # 两方向的物理格距不同。
		var attenuation:=1.-d.x*d.x/6210.-d.y*d.y/2410. # 只考虑照到脚下的光。
		if attenuation<=0.:
			continue
		var e:=lamp.w*attenuation*attenuation # 半影向边沿平滑衰减。
		energy+=e
		axis+=Vector2(53.*lamp.z+d.x*.45,26.+d.y*.43)*e
	if energy>.014:
		var weight:=smoothstep(.0,.88,energy) # 灯暗时仍然保留路灯的投影。
		var base:Vector2=entry["cast"] # 车体继承的路面灯光。
		entry["cast"]=base.lerp((axis/energy).limit_length(96.),weight)
		entry["opacity"]=lerpf(entry["opacity"],.57,weight)


func advance(dt: float) -> void:
	_clock+=dt
	_refresh_elapsed+=dt
	var sample := _clock>=1.0/30.0
	if sample:
		_clock=fposmod(_clock,1.0/30.0)
	var k := 1.0-exp(-dt*30.0)
	for id: int in _entries.keys():
		var entry: Dictionary=_entries[id]
		var actor := (entry["actor"] as WeakRef).get_ref() as Character000Base
		if not is_instance_valid(actor) or not actor.is_inside_tree():
			_detach(id,entry)
			_entries.erase(id)
			continue
		if not is_instance_valid(actor.body):
			continue
		if sample:
			var light: Dictionary=_world.actor_light_sample(actor.global_position)
			entry["target"]=light["tone"]
			entry["cast"]=light["cast"]
			entry["opacity"]=light["opacity"]
			if not _reduced and not _spot_field.is_empty():
				_concert_shadow(actor.global_position,entry)
		var current_cast: Vector2=entry["cast_now"]
		entry["cast_now"]=current_cast.lerp(entry["cast"],k)
		entry["opacity_now"]=lerpf(entry["opacity_now"],entry["opacity"],k)
		var tone: Color=entry["tone"]
		tone=tone.lerp(entry["target"],k)
		entry["tone"]=tone
		actor.body.set_environment_color(tone)
	if is_instance_valid(_cast_layer) and not _reduced:
		_cast_layer.update_entries(_entries)
	# Reconcile dynamically added/removed plain sprite parts in a bounded
	# round-robin; native material changes also arrive through their signal.
	if _refresh_elapsed>=.15 and not _reduced and not _entries.is_empty():
		_refresh_elapsed=fposmod(_refresh_elapsed,.15)
		var ids: Array=_entries.keys()
		for i: int in range(mini(4,ids.size())):
			_refresh_cursor=posmod(_refresh_cursor+1,ids.size())
			_refresh(int(ids[_refresh_cursor]))

func release() -> void:
	for id: int in _entries.keys():
		_detach(id,_entries[id])
	_entries.clear()
	_spot_field=[]
	_world=null
	_cast_layer=null
	_surface=null
	_contact=null

func diagnostics() -> Dictionary:
	var owned: int=0
	for entry: Dictionary in _entries.values():
		owned+=entry["parts"].size()
	return {"actors":_entries.size(),"owned_parts":owned,"bindings":_applied_parts,"native_preserved":_native_parts}
