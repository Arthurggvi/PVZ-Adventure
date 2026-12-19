## Actual authored death energy geometry; compare the round-4 script to the
## current renderer with identical world anchors, camera scales and timeline.
extends Node2D
const Current=preload("res://scripts/character/zombie_boss/john/death/death_fx.gd")
const MeshPose=preload("res://scripts/character/zombie_boss/john/mesh_pose.gd")
const Deform=preload("res://scripts/character/zombie_boss/john/death/death_deformation.gd")
var target:SubViewport
var folder:String
var reference:String

func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):folder=arg.trim_prefix("--output=")
		if arg.begins_with("--reference="):reference=arg.trim_prefix("--reference=")
	assert(folder.contains("furnace-review") and reference.contains("furnace-review"))
	DirAccess.make_dir_recursive_absolute(folder)
	_run.call_deferred()

func _capture(label:String)->void:
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var im:Image=target.get_texture().get_image()
	assert(im.save_png(folder+"/"+label+".png")==OK)
	print("JOHN_DEATH_FX_FRAME ",label," draw_calls=",target.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))

func _load_reference(path:String)->GDScript:
	var script:=GDScript.new()
	script.source_code=FileAccess.get_file_as_string(reference+"/"+path)
	assert(script.reload()==OK)
	return script

func _math()->void:
	var old:Node2D=_load_reference("scripts/character/zombie_boss/john/death/death_pose.gd").new()
	var old_mesh:MeshInstance2D=_load_reference("scripts/character/zombie_boss/john/mesh_pose.gd").new()
	var mesh:MeshPose=MeshPose.new()
	var max_error:float=0.
	for dim:Vector2i in [Vector2i(41,37),Vector2i(48,40),Vector2i(11,7)]:
		old_mesh._build_mesh(dim.x,dim.y);mesh._build_mesh(dim.x,dim.y,1.)
		var before:Array=old_mesh.snapshot_arrays();var after:Array=mesh.snapshot_arrays()
		assert(before[Mesh.ARRAY_INDEX]==after[Mesh.ARRAY_INDEX] and before[Mesh.ARRAY_TEX_UV]==after[Mesh.ARRAY_TEX_UV] and before[Mesh.ARRAY_VERTEX]==after[Mesh.ARRAY_VERTEX])
		var uvs:PackedVector2Array=after[Mesh.ARRAY_TEX_UV]
		var base:PackedVector2Array=after[Mesh.ARRAY_VERTEX]
		var deform:Deform=Deform.new();deform.configure(uvs)
		for t:float in [0.,.7,2.28,2.5,3.21,4.4,6.44,6.65]:
			var compression:float=sin(t*12.)*.7;var rise:float=sin(t*.9)*.8;var pressure:float=smoothstep(3.8,6.1,t)
			var actual:PackedVector2Array=deform.sample(base,t,compression,rise,pressure)
			for i:int in base.size():
				var expected:Vector2=base[i]+old._flex(uvs[i],t,compression,rise,pressure)
				max_error=maxf(max_error,actual[i].distance_to(expected))
		old_mesh._build_mesh(dim.x,dim.y);mesh._build_mesh(dim.x,dim.y,1.39)
		for i:int in old_mesh.vertices.size():
			var expected:Vector2=old_mesh.vertices[i];expected.x*=1.39
			assert(expected==mesh.vertices[i])
	print("JOHN_DEATH_GEOMETRY_MAX_ERROR ",max_error)
	assert(max_error<=.0001)
	old.free();old_mesh.free();mesh.free()

func _run()->void:
	_math()
	var archived:GDScript=_load_reference("scripts/character/zombie_boss/john/death/death_fx.gd")
	target=SubViewport.new();target.size=Vector2i(960,540);target.disable_3d=true
	target.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(target)
	var bg:=ColorRect.new();bg.color=Color(.025,.019,.032);bg.size=Vector2(960,540);target.add_child(bg)
	for scale_value:float in [.62,1.0]:
		for data:Array in [[.48,true],[.86,true],[1.17,true],[1.25,false],[2.5,false],[3.93,false],[4.85,false],[5.82,false],[6.43,false],[6.72,false],[7.16,false],[8.4,false]]:
			for style:String in ["before","after"]:
				var item:Node2D=archived.new() if style=="before" else Current.new()
				target.add_child(item);item.position=Vector2(200,70);item.scale=Vector2.ONE*scale_value
				item.present(data[0],Vector2(390,235),PackedVector2Array([Vector2(320,280),Vector2(435,315)]),Vector2(390,380),true,data[1])
				await _capture("%s_%s_%s"%[style,scale_value,data[0]])
				target.remove_child(item);item.queue_free()
	print("JOHN_DEATH_FX_COMPARE_PASS")
	get_tree().quit(0)
