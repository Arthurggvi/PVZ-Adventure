## The current and archived original use the same real structure records.
## Reference script remains in the external review directory, never exported.
extends Node2D
const ROOT="res://scripts/character/zombie_boss/john/phase_two/collapse/"
const Catalog=preload(ROOT+"structural_catalog.gd")
const DebrisPoolScript=preload(ROOT+"debris_pool.gd")
const Depth=preload(ROOT+"depth_projection.gd")
const Upper=preload(ROOT+"upper_masses.gd")
const Current=preload(ROOT+"debris_canvas.gd")
const Mask=preload(ROOT+"near_mask.gdshader")
const BG=preload("res://assets/adventure/wonderland/battle/john_furnace/background.webp")
const DECK=preload("res://assets/adventure/wonderland/battle/john_furnace/platform.webp")
var target:SubViewport
var folder:String
var reference_path:String

func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):folder=arg.trim_prefix("--output=")
		if arg.begins_with("--reference="):reference_path=arg.trim_prefix("--reference=")
	assert(folder.contains("furnace-review") and reference_path.contains("furnace-review"))
	DirAccess.make_dir_recursive_absolute(folder)
	_run.call_deferred()

func _capture(name_text:String)->void:
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var im:Image=target.get_texture().get_image()
	assert(im.save_png(folder+"/"+name_text+".png")==OK)

func _run()->void:
	var archived:=GDScript.new()
	archived.source_code=FileAccess.get_file_as_string(reference_path)
	assert(archived.reload()==OK)
	target=SubViewport.new();target.size=Vector2i(960,540);target.disable_3d=true
	target.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(target)
	var bg:=ColorRect.new();bg.size=Vector2(960,540);bg.color=Color(.04,.025,.02);target.add_child(bg)
	var cat:Catalog=Catalog.new();cat.setup(BG)
	var pool:RefCounted=DebrisPoolScript.new();pool.setup(false)
	for row:Dictionary in cat.records.slice(0,4):pool.release(row,0.,true)
	var upper:Upper=Upper.new();upper.setup();upper.enable_surge(40.93,false)
	for sample:float in [.8,1.7,3.1]:
		var records:Array[Dictionary]=[]
		for j:int in 4:
			var row:Dictionary=cat.records[j]
			var r:Dictionary=Depth.major(row,sample+float(j)*.29);r.kind=3;r.row=row;r.weights=Depth.weights(r,bool(row.near));records.append(r)
		pool.collect(sample,records)
		upper.collect(40.93+sample,records)
		records.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.depth)>float(b.depth))
		for channel:int in 3:
			for style:String in ["before","after"]:
				var item:Node2D=archived.new() if style=="before" else Current.new()
				target.add_child(item);item.scale=Vector2(960./1536.,540./768.)
				item.setup(BG,channel,DECK)
				if channel==2:
					var mat:=ShaderMaterial.new();mat.shader=Mask;mat.set_shader_parameter("platform_tex",DECK);item.material=mat
				item.present(records,sample)
				await _capture("%s_%d_%s"%[style,channel,str(sample)])
				target.remove_child(item);item.queue_free()
	print("COLLAPSE_BATCH_COMPARE_PASS")
	get_tree().quit(0)
