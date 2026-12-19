## Render the actual production shaders/plate geometry against archived round-5
## sources. Every comparison uses the same score, resolution, lens and UVs.
extends Node
const ROOT="res://scripts/character/zombie_boss/joe/death/"
const Score=preload(ROOT+"score.gd")
const Spatial=preload(ROOT+"spatial/renderer.gd")
const Composite=preload(ROOT+"field/compositor.gd")
const Plate=preload(ROOT+"body/solid_part.gd")
const ART="res://assets/adventure/zombies/joe/"
const DECK=preload("res://assets/adventure/wonderland/battle/john_furnace/platform.webp")
const BG=preload("res://assets/adventure/wonderland/battle/john_furnace/background.webp")
const DENSITY=preload(ROOT+"field/density_atlas.png")
var folder:String
var reference:String
var _old_spatial:GDScript
var _old_composite:GDScript
var _old_plate:GDScript
var _old_volume_shader:Shader
var _old_optics_shader:Shader
class FixtureBoard extends Sprite2D:
	var platform_texture:Texture2D

func _ready()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):folder=arg.trim_prefix("--output=")
		if arg.begins_with("--reference="):reference=arg.trim_prefix("--reference=")
	assert(folder.contains("furnace-review") and reference.contains("furnace-review"))
	DirAccess.make_dir_recursive_absolute(folder)
	_run.call_deferred()

func _archived(path:String,relative:Array[String]=[])->GDScript:
	var script:=GDScript.new()
	var source:String=FileAccess.get_file_as_string(reference+"/"+ROOT.trim_prefix("res://")+path)
	var directory:String=ROOT+path.get_base_dir()+"/"
	for name:String in relative:source=source.replace('preload("'+name+'")','preload("'+directory+name+'")')
	script.source_code=source
	assert(script.reload()==OK,path)
	return script

func _shader(path:String)->Shader:
	var shader:=Shader.new()
	shader.code=FileAccess.get_file_as_string(reference+"/"+ROOT.trim_prefix("res://")+path)
	return shader

func _viewport(size:Vector2i)->SubViewport:
	var view:=SubViewport.new()
	view.size=size;view.disable_3d=true;view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(view)
	return view

func _save(im:Image,label:String)->void:
	assert(im!=null and not im.is_empty(),label)
	assert(im.save_png(folder+"/"+label+".png")==OK)

func _volume(style:String,p2:bool,low:bool)->void:
	var view:SubViewport=_viewport(Vector2i(1066,600))
	view.canvas_transform=Transform2D(Vector2(.70,0.),Vector2(0.,.70),Vector2(22.,18.))
	var bg:=Sprite2D.new();bg.centered=false;bg.texture=BG;view.add_child(bg)
	var board:=FixtureBoard.new();board.centered=false;board.platform_texture=DECK
	board.texture=DECK;view.add_child(board)
	var spatial:Node=_old_spatial.new() if style=="before" else Spatial.new()
	view.add_child(spatial)
	var foot:=Vector2(930.,516.)
	spatial.bind(board,null,foot,DENSITY,false,null,low)
	if style=="before":
		for i:int in 2:
			var mat:ShaderMaterial=spatial.mats[i]
			mat.shader=_old_volume_shader
			mat.set_shader_parameter("rear",i==0);mat.set_shader_parameter("density_atlas",DENSITY)
			mat.set_shader_parameter("sample_count",spatial.ray_samples)
	var composite:CanvasLayer=_old_composite.new() if style=="before" else Composite.new()
	view.add_child(composite);composite.bind(spatial)
	if style=="before":
		composite.mat.shader=_old_optics_shader
		var tex:Array[Texture2D]=spatial.textures()
		composite.mat.set_shader_parameter("rear_field",tex[0]);composite.mat.set_shader_parameter("front_field",tex[1])
		composite.mat.set_shader_parameter("platform_tex",DECK)
	var times:Array=[3.6,5.8,7.08,8.9,10.48,11.32,13.6,14.25] if not p2 else [5.1,9.8,12.71,15.3,19.28,20.04,22.5,23.0]
	var core:=Vector2(878.,383.)
	for i:int in times.size():
		var t:float=times[i]
		var state:Dictionary=Score.state(t,p2)
		var lens:=Vector4(.21,-.15,.96,0.) if p2 and t<20.1 else Vector4(0.,0.,1.,0.)
		spatial.sample(state,core,core,lens);composite.sample(state)
		if style=="after" and float(state.age)>=3.65:
			composite.retire_fields();spatial.retire_volume(t)
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var label:String="%s_%s_%s_%02d"%[style,"final" if p2 else "local","low" if low else "full",i]
		_save(view.get_texture().get_image(),label+"_composite")
		if spatial.active:
			if style=="before":
				var tex:Array[Texture2D]=spatial.textures()
				_save(tex[0].get_image(),label+"_rear");_save(tex[1].get_image(),label+"_front")
			else:
				var im:Image=spatial.texture().get_image()
				var w:int=im.get_width()/2;var h:int=im.get_height()
				_save(im.get_region(Rect2i(0,0,w,h)),label+"_rear")
				_save(im.get_region(Rect2i(w,0,w,h)),label+"_front")
		print("JOE_VOLUME_COMPARE_FRAME ",label," active=",spatial.active," samples=",spatial.ray_samples)
	if style=="after":composite.retire_fields()
	spatial.cleanup();view.queue_free()
	await get_tree().process_frame

func _plates(style:String)->void:
	var view:SubViewport=_viewport(Vector2i(960,540))
	var background:=ColorRect.new();background.color=Color(.04,.035,.055);background.size=Vector2(960,540);view.add_child(background)
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"body/catalog.json"))
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ART+"art.json"))
	var actors:Array[Node2D]=[]
	for i:int in rows.size():
		var row:Dictionary=rows[i]
		var item:Node2D=_old_plate.new() if style=="before" else Plate.new()
		view.add_child(item);actors.append(item)
		var key:String=row.layer
		var file:String="open_parent.png" if key=="parent" else meta.parts["open_"+key].file
		item.art=load(ART+file)
		var centre:=Vector2(row.center[0],row.center[1])
		var dimensions:Vector2=Vector2(item.art.get_size())*.70
		for xy:Array in row.points:
			var uv:=Vector2(xy[0],xy[1])
			item.uv.append(uv);item.hull.append((uv-centre)*dimensions)
		item.order=Geometry2D.triangulate_polygon(item.hull)
		item.thickness=float(row.thickness)*.7
		item.position=Vector2(130.+(i%4)*230.,95.+floori(float(i)/4.)*160.)
		item.floor_y=item.position.y+28.
		item.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for frame:int in 4:
		for i:int in actors.size():
			var item:Node2D=actors[i]
			item.orientation=Vector3(.15+frame*.53,.26+frame*.47,float(i)*.22-frame*.23)
			item.drift=Vector3(0.,0.,frame*70.)
			item.heat=.9-frame*.24
			item.queue_redraw()
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		_save(view.get_texture().get_image(),"%s_plate_%d"%[style,frame])
		print("JOE_PLATE_COMPARE ",style," frame=",frame," draws=",view.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	view.queue_free()
	await get_tree().process_frame

func _run()->void:
	_old_spatial=_archived("spatial/renderer.gd",["radiative_volume.gdshader","relief_projection.gd","relief_stage.gd"])
	_old_composite=_archived("field/compositor.gd",["optics.gdshader"])
	_old_plate=_archived("body/solid_part.gd")
	_old_volume_shader=_shader("spatial/radiative_volume.gdshader")
	_old_optics_shader=_shader("field/optics.gdshader")
	for style:String in ["before","after"]:
		await _volume(style,false,false)
		await _volume(style,true,false)
		await _volume(style,false,true)
		await _plates(style)
	print("JOE_DEATH_RENDER_COMPARE_PASS")
	get_tree().quit(0)
