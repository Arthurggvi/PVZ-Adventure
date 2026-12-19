## Three-second temporal echoes from the actual native pose, sharing source textures.
## Inverse UV and transition crops freeze only their tiny pose maps/materials.
extends RefCounted
const ECHO=preload("res://scripts/character/zombie_boss/john/phase_two/echo.gdshader")
const LIFE:float=3.65
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/echo_depth.gd")
var _source:WeakRef
var _records:Array[Dictionary]=[]
var count:int=0
func _copy_material(source:ShaderMaterial)->ShaderMaterial:
	var m:ShaderMaterial=source.duplicate() as ShaderMaterial
	m.set_shader_parameter("phase_echo",true);m.set_shader_parameter("phase_echo_age",0.)
	return m
func capture(game:Node,p:Node2D,time:float)->void:
	var root:=Node2D.new();root.name=&"JohnTemporalEcho"
	game.add_child(root);_source=weakref(p);Depth.place(root,p)
	var materials:Array[ShaderMaterial]=[]
	var inverse:ColorRect=p._extended.get("_pose") as ColorRect if is_instance_valid(p._extended) else null
	if is_instance_valid(inverse) and inverse.is_visible_in_tree():
		var rect:=ColorRect.new();rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;rect.size=inverse.size
		var m:ShaderMaterial=_copy_material(inverse.material)
		var maps:Image=inverse.get("_map_image") as Image
		var mix_image:Image=inverse.get("_mix_image") as Image
		if maps!=null and mix_image!=null:
			m.set_shader_parameter("coordinates",ImageTexture.create_from_image(maps))
			m.set_shader_parameter("handover",ImageTexture.create_from_image(mix_image))
		rect.material=m;root.add_child(rect)
		# ColorRect is a Control, not Node2D. Freeze the CanvasItem transform
		# via its public getter and apply the component properties.
		var transform:Transform2D=inverse.get_global_transform()
		rect.position=root.to_local(transform.origin+Vector2(-58,-10))
		rect.rotation=transform.get_rotation();rect.scale=transform.get_scale()
		materials.append(m)
	elif p._transition.visible:
		for source:Polygon2D in p._transition.layers:
			if not source.is_visible_in_tree():continue
			var part:=Polygon2D.new();part.polygon=source.polygon;part.uv=source.uv
			part.vertex_colors=source.vertex_colors;part.texture=source.texture
			var m:ShaderMaterial=_copy_material(source.material);part.material=m
			root.add_child(part);part.global_transform=source.global_transform
			part.global_position+=Vector2(-58,-10);materials.append(m)
	elif p._mesh.visible and not p._mesh.vertices.is_empty() and p._mesh.texture!=null:
		var arrays:Array=p._mesh.snapshot_arrays()
		var copy:=ArrayMesh.new();copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var mesh:=MeshInstance2D.new();mesh.mesh=copy;mesh.texture=p._mesh.texture;mesh.texture_filter=p._mesh.texture_filter
		var m:=ShaderMaterial.new();m.shader=ECHO;m.set_shader_parameter("strength",.82)
		mesh.material=m;root.add_child(mesh);mesh.global_transform=p._mesh.global_transform
		mesh.global_position+=Vector2(-58,-10);materials.append(m)
	if materials.is_empty():root.queue_free();return
	while _records.size()>=2:
		var oldest:Dictionary=_records.pop_front();oldest.root.queue_free()
	_records.append({"root":root,"materials":materials,"birth":time})
	count+=1
	print("JOHN_PHASE2_TEMPORAL_ECHO count=",count," action=",p.action," time=",time)
func advance(time:float)->void:
	for i:int in range(_records.size()-1,-1,-1):
		var r:Dictionary=_records[i];var age:float=(time-float(r.birth))/LIFE
		if age>=1. or not is_instance_valid(r.root):
			if is_instance_valid(r.root):r.root.queue_free()
			_records.remove_at(i);continue
		var source:CanvasItem=_source.get_ref() as CanvasItem if _source!=null else null
		if is_instance_valid(source):Depth.place(r.root,source)
		for m:ShaderMaterial in r.materials:
			if m.shader==ECHO:
				m.set_shader_parameter("age",age);m.set_shader_parameter("clock",time)
			else:
				m.set_shader_parameter("phase_echo_age",age);m.set_shader_parameter("phase_overload_clock",time)
func clear()->void:
	for r:Dictionary in _records:
		if is_instance_valid(r.root):r.root.queue_free()
	_records.clear();_source=null

