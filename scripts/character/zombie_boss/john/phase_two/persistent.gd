## V9 constant overload transplanted onto the actual production presentation.
## Native actions continue to own animation clocks, combat cues, fields and audio.
extends Node
const Fx=preload("res://scripts/character/zombie_boss/john/phase_two/world_fx.gd")
const Echoes=preload("res://scripts/character/zombie_boss/john/phase_two/temporal_echoes.gd")
const OverloadBody=preload("res://scripts/character/zombie_boss/john/phase_two/overload_body.gdshader")
var boss:ZB000Base
var p:Node2D
var game:MainGameManager
var furnace:Node
var layer:CanvasLayer
var fx:Fx
var echoes:Echoes=Echoes.new()
var clock:float=56.5
var _next_echo:float=56.5
var _frame:int=-2
var _clip:String=""
var _surface:ArrayMesh
var _base:=PackedVector2Array()
var _visible:bool=false
var _installed:bool=false
var _original_shader:Shader
const PoseCache=preload("res://scripts/character/zombie_boss/john/phase_two/pose_cache.gd")
var _pose_cache:PoseCache=PoseCache.new()

func bind(host:ZB000Base,initial_time:float=56.5)->void:
	boss=host;p=boss.get("presentation");game=Global.main_game;furnace=game.get_node_or_null("FurnaceDirector")
	clock=initial_time;_next_echo=clock
	layer=CanvasLayer.new();layer.name=&"JohnOverloadWorld";layer.layer=8;layer.follow_viewport_enabled=true;game.add_child(layer)
	fx=Fx.new();layer.add_child(fx)
	# Late process: sample after the native action has updated pose and hit geometry.
	process_priority=100
	var material:ShaderMaterial=p._body
	_original_shader=material.shader
	var params:Dictionary={}
	for u:Dictionary in material.shader.get_shader_uniform_list():
		var n:String=u.name;var v:Variant=material.get_shader_parameter(n)
		if v!=null:params[n]=v
	material.shader=OverloadBody
	for n:String in params:material.set_shader_parameter(n,params[n])
	material.set_shader_parameter("overload",1.);material.set_shader_parameter("cut_arm",0.)
	_installed=true
func _process(delta:float)->void:
	if not is_instance_valid(boss) or boss.is_death or not is_instance_valid(game) or not game.zombie_manager.is_game_running():
		stop();set_process(false);return
	clock+=delta
	_visible=_sample_pose()
	fx.over=1. if _visible else 0.;fx.advance(clock)
	if _visible:
		var sources:Array[Vector4]=[Vector4(fx.core.x,fx.core.y,260.,1.5)]
		if is_instance_valid(furnace):furnace.call("set_skill_lights",get_instance_id(),sources,.75,Color(.78,.16,1.))
	else:
		if is_instance_valid(furnace):furnace.call("clear_skill_lights",get_instance_id())
	if clock>=_next_echo:
		_next_echo+=3.
		if _visible:echoes.capture(game,p,clock)
	echoes.advance(clock)

func _sample_pose()->bool:
	var mesh:Node2D=p._mesh
	var inverse:ColorRect=p._extended.get("_pose") as ColorRect if is_instance_valid(p._extended) else null
	if is_instance_valid(inverse) and inverse.is_visible_in_tree():
		var a:Dictionary=inverse.get("anchors")
		if a.is_empty():return false
		var head:Vector2=a.get("eye",a.core+Vector2(0,-100))
		fx.core=p.to_global(a.core);fx.face=p.to_global(head);fx.wrist=p.to_global(a.get("rhand",a.core))
		fx.shoulders=PackedVector2Array([p.to_global(a.get("ltank",a.core+Vector2(-120,-75))),p.to_global(a.get("rtank",a.core+Vector2(120,-75)))])
		_set_pose_material(inverse.material,head,a.core)
		fx.feet=boss.global_position
		return true
	if p._transition.visible:
		# Original transition geometry is retained. Its fixed joints stay registered
		# to the actual owner, with the same V9 core/face FX continued through the handoff.
		for m:ShaderMaterial in p._transition.materials:_set_pose_material(m,Vector2(-35,-410),Vector2(-20,-300))
		fx.core=p.to_global(Vector2(-20,-300));fx.face=p.to_global(Vector2(-35,-410))
		fx.wrist=p.to_global(Vector2(-220,-235))
		fx.shoulders=PackedVector2Array([p.to_global(Vector2(-135,-460)),p.to_global(Vector2(135,-460))])
		fx.feet=boss.global_position
		return true
	if not mesh.visible or mesh.vertices.is_empty() or mesh.clip_name.is_empty():return false
	var head:=Vector2(.39,.26);var core:=Vector2(.44,.45);var hand:=Vector2(.84,.65)
	match mesh.clip_name:
		"stellar":head=Vector2(.407,.326);core=Vector2(.48,.51);hand=Vector2(.072,.415)
		"stomp_land":head=Vector2(.43,.40);core=Vector2(.45,.52);hand=Vector2(.73,.83)
		"stomp_air":head=Vector2(.43,.28);core=Vector2(.47,.43);hand=Vector2(.85,.26)
	# Same approved V9 local head and torso pulses on the actual native ArrayMesh.
	_deform(mesh,head)
	var mat:ShaderMaterial=p._body
	mat.set_shader_parameter("overload",1.);mat.set_shader_parameter("overload_clock",clock)
	mat.set_shader_parameter("face_uv",head);mat.set_shader_parameter("core_uv",core)
	fx.core=p.to_global(mesh.anchor(core));fx.face=p.to_global(mesh.anchor(head));fx.wrist=p.to_global(mesh.anchor(hand))
	fx.shoulders=PackedVector2Array([p.to_global(mesh.anchor(Vector2(.23,.16))),p.to_global(mesh.anchor(Vector2(.74,.14)))])
	fx.feet=boss.global_position
	return true

func _set_pose_material(mat:ShaderMaterial,head:Vector2,core:Vector2)->void:
	mat.set_shader_parameter("phase_overload",1.)
	mat.set_shader_parameter("phase_overload_clock",clock)
	mat.set_shader_parameter("phase_head_local",head)
	mat.set_shader_parameter("phase_core_local",core)
func _deform(mesh:Node2D,head_uv:Vector2)->void:
	if mesh.frame_index!=_frame or mesh.clip_name!=_clip or mesh.surface!=_surface or _base.size()!=mesh.vertices.size():
		_frame=mesh.frame_index;_clip=mesh.clip_name;_surface=mesh.surface;_base=mesh.vertices.duplicate()
	var columns:int=mesh.get("_columns");var rows:int=mesh.get("_rows")
	if columns<2 or rows<2:return
	var pulse:float=sin(clock*31.+sin(clock*8.7))
	var pulse2:float=sin(clock*51.+sin(clock*13.9))
	var vertices:PackedVector2Array=_base.duplicate()
	var weights:PackedVector3Array=_pose_cache.weights(columns,rows,head_uv)
	var head_delta:=Vector2(pulse*8.+pulse2*4.,pulse2*6.)
	var torso_y:float=sin(clock*9.1)*5.
	for i:int in vertices.size():
		vertices[i]+=head_delta*weights[i].x+Vector2(0.,weights[i].y*torso_y)
	mesh.vertices=vertices;mesh.surface.surface_update_vertex_region(0,0,vertices.to_byte_array())
func stop()->void:
	if not _installed:return
	_installed=false;echoes.clear()
	if is_instance_valid(layer):layer.hide();layer.queue_free()
	if is_instance_valid(furnace):furnace.call("clear_skill_lights",get_instance_id())
	if is_instance_valid(p) and is_instance_valid(p._body):
		var mat:ShaderMaterial=p._body;mat.set_shader_parameter("overload",0.)
		if _original_shader!=null:mat.shader=_original_shader
	_base.clear();_surface=null
func _exit_tree()->void:stop()

