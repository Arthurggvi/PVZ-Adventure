## One transparent atlas, two non-overlapping depth regions. The original opaque
## composite samples those regions before the platform; the near pass uses its mask.
extends RefCounted
const Draw=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/debris_canvas.gd")
const Art=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/structural_catalog.gd")
const NearShader=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/near_mask.gdshader")
const Composite=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/furnace_collapse_composite.gdshader")
var renderer:Sprite2D
var material:ShaderMaterial
var original_shader:Shader
var viewport:SubViewport
var far:Draw
var mid:Draw
var near:Draw
var near_layer:CanvasLayer
var platform_art:Texture2D
var buffer_size:Vector2i
var low:bool
var active:bool=false
var _last_update:float=-10.
var _params:Dictionary={}
var _submitted_cuts:=PackedFloat32Array()
var _submitted_pressure:float=NAN
func bind(game:Node,board:Sprite2D,catalog:Art,low_quality:bool)->void:
	renderer=board;low=low_quality
	_submitted_cuts.clear();_submitted_pressure=NAN
	platform_art=renderer.get("platform_texture")
	material=renderer.get("_composite") as ShaderMaterial
	assert(material!=null)
	original_shader=material.shader
	# Retain every authored uniform and the same material instance used by FurnaceDirector.
	for uniform:Dictionary in original_shader.get_shader_uniform_list():
		var n:String=uniform.name
		var val:Variant=material.get_shader_parameter(n)
		if val!=null:_params[n]=val
	material.shader=Composite
	for n:String in _params:material.set_shader_parameter(n,_params[n])
	buffer_size=Vector2i(512,512) if low else Vector2i(768,768)
	viewport=SubViewport.new();viewport.name=&"CollapseDepthAtlas"
	viewport.size=buffer_size;viewport.disable_3d=true;viewport.transparent_bg=true
	viewport.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	renderer.add_child(viewport)
	var half:Vector2=Vector2(buffer_size.x,buffer_size.y*.5)
	far=_make_pass(catalog.art,0,Vector2.ZERO,half)
	mid=_make_pass(catalog.art,1,Vector2(0,half.y),half)
	near_layer=CanvasLayer.new();near_layer.name=&"CollapseNearMargin";near_layer.layer=-8
	near_layer.follow_viewport_enabled=true;game.add_child(near_layer)
	near=Draw.new();near.setup(catalog.art,2,platform_art);near_layer.add_child(near)
	var nmat:=ShaderMaterial.new();nmat.shader=NearShader
	nmat.set_shader_parameter("platform_tex",renderer.get("platform_texture"));near.material=nmat;near.hide()
	material.set_shader_parameter("collapse_atlas",viewport.get_texture())
	material.set_shader_parameter("collapse_repair",catalog.repair)
	material.set_shader_parameter("collapse_enabled",false)
	print("COLLAPSE_COMPOSITOR_READY atlas=",buffer_size," rgba_bytes=",buffer_size.x*buffer_size.y*4," native_uniforms=",_params.size())
func _make_pass(art:Texture2D,index:int,origin:Vector2,dim:Vector2)->Draw:
	var clip:=Control.new();clip.position=origin;clip.size=dim;clip.clip_contents=true
	clip.mouse_filter=Control.MOUSE_FILTER_IGNORE;viewport.add_child(clip)
	var node:=Draw.new();clip.add_child(node);node.scale=dim/Vector2(1536.,768.)
	node.setup(art,index,platform_art);return node
## Director and compositor must agree on the exact same sampling gate.
func needs_geometry(t:float)->bool:
	return t-_last_update+.0001 >= (1./24. if low else 1./30.)

func update(t:float,records:Array[Dictionary],cuts:PackedFloat32Array,far_shift:Vector2,mid_shift:Vector2,pressure:float)->void:
	if not active:
		active=true;near.show();material.set_shader_parameter("collapse_enabled",true)
	# Only changed uniform values need a rendering-server command. Keep the
	# previous packed array independent of the director mutable cut buffer.
	if cuts!=_submitted_cuts:
		material.set_shader_parameter("collapse_cuts",cuts)
		_submitted_cuts=cuts.duplicate()
	material.set_shader_parameter("collapse_far_shift",far_shift/Vector2(1536.,768.))
	material.set_shader_parameter("collapse_mid_shift",mid_shift/Vector2(1536.,768.))
	if pressure!=_submitted_pressure:
		material.set_shader_parameter("collapse_pressure",pressure)
		_submitted_pressure=pressure
	# All three passes use the same original texture coordinates, even as the camera moves.
	align()
	if not needs_geometry(t):return
	_last_update=t
	# 远/中/近层共享同一真实姿态投影，只在任一层确有可见贡献时计算。
	for record: Dictionary in records: # 仅本次提交的短生命周期记录。
		if int(record.kind) not in [3,4]:continue
		var weights: Vector3 = record.weights # 三个原深度权重。
		var visible: bool = float(record.alpha)*maxf(weights.x,maxf(weights.y,weights.z))>=.008 # 保持原alpha门槛。
		if not visible:continue
		record["projected_face"]=Draw.major_vertices(record,0.)
		record["projected_back"]=Draw.major_vertices(record,15.+float(int(record.row.id)%3)*7.)
	far.present(records,t);mid.present(records,t);near.present(records,t)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
## Preserve the original camera-space alignment; do not send identical transforms twice.
func align()->void:
	if is_instance_valid(near) and is_instance_valid(renderer):
		var desired:Transform2D=renderer.global_transform
		if near.global_transform!=desired:near.global_transform=desired
func cleanup()->void:
	if is_instance_valid(material):
		material.set_shader_parameter("collapse_enabled",false)
		# Restore the original shader and *current* native parameters, not stale startup values.
		var live:Dictionary={}
		for n:Dictionary in original_shader.get_shader_uniform_list():
			var k:String=n.name;var v:Variant=material.get_shader_parameter(k)
			if v!=null:live[k]=v
		material.shader=original_shader
		for k:String in live:material.set_shader_parameter(k,live[k])
	if is_instance_valid(viewport):viewport.queue_free()
	if is_instance_valid(near_layer):near_layer.queue_free()
	active=false

