## 熔炉专用冷着色器准备：仅绘制真实 shader，不实例化 Boss、不解压动作。
## 16×16 临时视口一次只提交一种材质，确认真实绘制后推进；离场立即释放。
extends Node
signal finished

const ROOT="res://scripts/character/zombie_boss/"
const JOBS:Array[Array]=[
	["res://shaders/character/joe/body.gdshader","rect"],
	["res://shaders/character/joe/limb.gdshader","sprite"],
	[ROOT+"joe/phase_two/composite.gdshader","sprite"],
	[ROOT+"joe/phase_two/actor.gdshader","sprite"],
	[ROOT+"joe/phase_two/disk.gdshader","rect"],
	[ROOT+"joe/phase_two/joe_body.gdshader","rect"],
	[ROOT+"joe/phase_two/joe_limb.gdshader","sprite"],
	[ROOT+"joe/phase_two/storm_plasma.gdshader","mesh"],
	[ROOT+"joe/phase_two/storm_optics.gdshader","rect"],
	[ROOT+"joe/death/body/native_death_body.gdshader","joe_death_mesh"],
	[ROOT+"joe/death/body/native_death_limb.gdshader","sprite"],
	[ROOT+"joe/death/spatial/relief_art.gdshader","mesh"],
	[ROOT+"joe/death/spatial/radiative_volume.gdshader","spatial"],
	[ROOT+"joe/death/field/optics.gdshader","rect"],
	[ROOT+"john/phase_two/overload_body.gdshader","mesh"],
	[ROOT+"john/phase_two/earth_cinematic.gdshader","rect"],
	[ROOT+"john/phase_two/collapse/furnace_collapse_composite.gdshader","sprite"],
	[ROOT+"john/phase_two/collapse/near_mask.gdshader","mesh"],
	[ROOT+"john/phase_two/cinematic_post.gdshader","rect"],
	[ROOT+"john/death/death_ash_body.gdshader","mesh"],
	[ROOT+"john/death/death_post.gdshader","rect"],
	[ROOT+"john/death/death_fragment.gdshader","mesh"],
	[ROOT+"john/death/death_ash_particles.gdshader","mesh"],
	[ROOT+"john/death/capture_stream.gdshader","mesh"],
	# 技能和终场完整登记；真实节点类型和原生产shader一致。
	[ROOT+"joe/death/field/deck_gale.gdshader","rect"],
	[ROOT+"joe/death/field/discharge.gdshader","mesh"],
	[ROOT+"joe/phase_two/hud_fault.gdshader","rect"],
	[ROOT+"joe/phase_two/route_mask.gdshader","mesh"],
	[ROOT+"john/death/accretion_disk.gdshader","rect"],
	[ROOT+"john/death/ejecta_surge.gdshader","rect"],
	[ROOT+"john/phase_two/echo.gdshader","mesh"],
	["res://shaders/character/joe/boundary_field.gdshader","polygon"],
	["res://shaders/character/joe/stellar_balance_fire.gdshader","rect"],
	["res://shaders/character/joe/stellar_field.gdshader","rect"],
	["res://shaders/character/joe/summon_canopy.gdshader","rect"],
	["res://shaders/character/joe/summon_column.gdshader","polygon"],
	["res://shaders/character/john/barrage_plant_burn.gdshader","sprite"],
	["res://shaders/character/john/barrage_reflection.gdshader","rect"],
	["res://shaders/character/john/body.gdshader","mesh"],
	["res://shaders/character/john/earthbreaker_conduction.gdshader","mesh"],
	["res://shaders/character/john/earthbreaker_field.gdshader","rect"],
	["res://shaders/character/john/earthbreaker_mask.gdshader","rect"],
	["res://shaders/character/john/inverse_pose.gdshader","rect"],
	["res://shaders/character/john/stellar.gdshader","rect"],
	["res://shaders/character/john/stomp.gdshader","rect"],
	["res://shaders/character/john/transition.gdshader","polygon"],
]
var _view:SubViewport
var _sample:Node
var _blank:Texture2D
var _index:int=0
var _awaiting:bool=false
var _start:int=0
var _wall_start:int=0
var _max_slice:float=0.
var _completed:int=0
var _texture_jobs:Array[Texture2D]=[]
var _texture_index:int=0
## Keep the same shader resources alive until the stage ends; no artwork or viewports retained.
var _shaders:Array[Shader]=[]

func begin(textures:Array[Texture2D]=[])->void:
	_texture_jobs.assign(textures)
	process_mode=Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name()=="headless":
		_complete.call_deferred();return
	_wall_start=Time.get_ticks_usec()
	_view=SubViewport.new();_view.name="FurnaceShaderWarmViewport"
	_view.size=Vector2i(16,16);_view.disable_3d=true;_view.transparent_bg=true
	_view.positional_shadow_atlas_size=0
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_view)
	var img:=Image.create(4,4,false,Image.FORMAT_RGBA8);img.fill(Color(.5,.5,.5,1.))
	_blank=ImageTexture.create_from_image(img)
	RenderingServer.frame_post_draw.connect(_on_draw)
	set_process(true)

func _process(_delta:float)->void:
	if _awaiting:return
	if _index>=JOBS.size() and _texture_index>=_texture_jobs.size():_complete();return
	_start=Time.get_ticks_usec()
	if is_instance_valid(_sample):
		_view.remove_child(_sample);_sample.queue_free();_sample=null
	if _index>=JOBS.size():
		# 真实原画/数值图各一次独立绘制，确保资源被实际采样而非只创建RID。
		var tex:Texture2D=_texture_jobs[_texture_index]
		var tile:=Sprite2D.new();tile.texture=tex;tile.centered=false
		tile.scale=Vector2(16.,16.)/Vector2(tex.get_size())
		_view.disable_3d=true;_view.add_child(tile);_sample=tile
		_awaiting=true;_view.render_target_update_mode=SubViewport.UPDATE_ONCE
		return
	var job:Array=JOBS[_index]
	var shader:Shader=load(job[0]) as Shader
	if shader==null:
		push_warning("FURNACE_SHADER_WARM_MISSING "+str(job[0]));_index+=1;return
	_shaders.append(shader)
	var mat:=ShaderMaterial.new();mat.shader=shader
	var spatial:bool=shader.get_mode()==Shader.MODE_SPATIAL
	_view.disable_3d=not spatial
	if spatial:
		var group:=Node3D.new();_view.add_child(group);_sample=group
		var camera:=Camera3D.new();group.add_child(camera);camera.position.z=4.;camera.current=true
		var volume:=MeshInstance3D.new();group.add_child(volume)
		var mesh:=BoxMesh.new();mesh.size=Vector3(2,2,2);volume.mesh=mesh;volume.material_override=mat
		volume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if job[0].ends_with("radiative_volume.gdshader"):
			mat.set_shader_parameter("sample_count",1);mat.set_shader_parameter("column",.1)
	elif job[1]=="rect":
		var rect:=ColorRect.new();rect.size=Vector2(16,16);rect.material=mat
		_view.add_child(rect);_sample=rect
	elif job[1]=="joe_death_mesh":
		# 死亡原生MeshInstance2D，使用实际顶点布局；ColorRect不能覆盖该绘制变体。
		var item:=MeshInstance2D.new()
		var low:bool=OS.has_feature("mobile") or Global.config_service.optional_rendering_disabled
		var path:String=ROOT+"joe/death/body/death_mesh_"+("low" if low else "full")+".res"
		item.mesh=load(path) as ArrayMesh
		item.scale=Vector2(16./400.,16./600.);item.material=mat
		item.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for tex:Texture2D in _texture_jobs:
			var name:String=tex.resource_path.get_file()
			match name:
				"open_parent.png":mat.set_shader_parameter("active_art",tex);mat.set_shader_parameter("idle_art",tex)
				"open_flow.png":mat.set_shader_parameter("flow_map",tex)
				"open_distance.png":mat.set_shader_parameter("distances",tex)
				"parent_mask.png":mat.set_shader_parameter("fracture_map",tex)
		mat.set_shader_parameter("pose_mix",.5)
		_view.add_child(item);_sample=item
	elif job[1]=="mesh":
		var item:=MeshInstance2D.new();var quad:=QuadMesh.new();quad.size=Vector2(16,16)
		item.mesh=quad;item.texture=_blank;item.position=Vector2(8,8);item.material=mat
		_view.add_child(item);_sample=item
	elif job[1]=="polygon":
		var polygon:=Polygon2D.new() # 原生Polygon2D路径的真实画布采样。
		polygon.polygon=PackedVector2Array([Vector2.ZERO,Vector2(16,0),Vector2(16,16),Vector2(0,16)])
		polygon.uv=PackedVector2Array([Vector2.ZERO,Vector2(4,0),Vector2(4,4),Vector2(0,4)])
		polygon.texture=_blank;polygon.material=mat;_view.add_child(polygon);_sample=polygon
	else:
		var item:=Sprite2D.new();item.texture=_blank;item.scale=Vector2(4,4)
		item.position=Vector2(8,8);item.material=mat;_view.add_child(item);_sample=item
	_awaiting=true
	_view.render_target_update_mode=SubViewport.UPDATE_ONCE

func _on_draw()->void:
	if not _awaiting:return
	_awaiting=false
	if _index<JOBS.size():_index+=1;_completed+=1
	else:_texture_index+=1
	_max_slice=maxf(_max_slice,float(Time.get_ticks_usec()-_start)/1000.)

func _complete()->void:
	set_process(false)
	if RenderingServer.frame_post_draw.is_connected(_on_draw):RenderingServer.frame_post_draw.disconnect(_on_draw)
	if is_instance_valid(_view):
		_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		_view.queue_free()
	_view=null;_sample=null;_blank=null;_texture_jobs.clear()
	print("FURNACE_SHADER_WARM_DONE draws=",_completed," textures=",_texture_index," max_wall_slice_ms=",_max_slice," total_wall_ms=",float(Time.get_ticks_usec()-_wall_start)/1000. if _wall_start>0 else 0.)
	finished.emit()

func _exit_tree()->void:
	if RenderingServer.frame_post_draw.is_connected(_on_draw):RenderingServer.frame_post_draw.disconnect(_on_draw)
