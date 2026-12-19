## Two visual gravity echoes borrow the real mesh and native effect state.
## Only the shared native combat resolver can deal damage.
extends RefCounted
const Context=preload("res://scripts/character/zombie_boss/john/john_combat_context.gd")
const NativeFx=preload("res://scripts/character/zombie_boss/john/energy_fx.gd")
const NativeField=preload("res://shaders/character/john/stomp.gdshader")
const NativePose=preload("res://scripts/character/zombie_boss/john/stellar_pose_driver.gd")
const Interaction=preload("res://scripts/character/zombie_boss/john/scene_interaction.gd")
const EchoShader=preload("res://scripts/character/zombie_boss/john/phase_two/echo.gdshader")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/echo_depth.gd")
var _effects_layer:CanvasLayer
var _slots:Array[Dictionary]=[]
func _setup(context:Context,presentation:Node2D,cells:Array[PlantCell])->void:
	# Only energy FX keep the foreground canvas. Character copies share the real world canvas.
	_effects_layer=CanvasLayer.new();_effects_layer.name=&"JohnGravityEchoes";_effects_layer.layer=7;_effects_layer.follow_viewport_enabled=true
	context.game.add_child(_effects_layer)
	var director:Node=context.game.get_node_or_null("FurnaceDirector")
	for cell:PlantCell in cells:
		if not is_instance_valid(cell):continue
		var root:=Node2D.new();_effects_layer.add_child(root);root.global_position=cell.get_spawn_global_position();root.scale=presentation.global_scale
		var silhouette:=Node2D.new();context.game.add_child(silhouette);silhouette.global_transform=root.global_transform
		Depth.place(silhouette,presentation)
		var field:=ColorRect.new();field.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var fm:=ShaderMaterial.new();fm.shader=NativeField;fm.set_shader_parameter("noise_tex",presentation._stomp.get_shader_parameter("noise_tex"))
		field.material=fm;root.add_child(field)
		var mesh:=MeshInstance2D.new();mesh.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var em:=ShaderMaterial.new();em.shader=EchoShader;em.set_shader_parameter("strength",.93);em.set_shader_parameter("age",0.)
		mesh.material=em;silhouette.add_child(mesh)
		var effect:=NativeFx.new();effect.mode=&"stomp";effect.z_index=2;root.add_child(effect)
		var lights:=Interaction.new();lights.bind(root,director)
		_slots.append({"root":root,"silhouette":silhouette,"field":field,"mesh":mesh,"fx":effect,"lights":lights,"director":director})
	print("JOHN_PHASE2_ECHO_VISUALS count=",_slots.size()," native_shader=",NativeField.resource_path)
func advance(context:Context,p:Node2D,cells:Array[PlantCell])->void:
	if cells.is_empty() or not context.is_active() or not is_instance_valid(p._fx) or p._stomp==null:return
	if not is_instance_valid(_effects_layer):_setup(context,p,cells)
	var nt:float=p._fx.clock
	for rec:Dictionary in _slots:
		var root:Node2D=rec.root;var mesh:MeshInstance2D=rec.mesh
		var field:ColorRect=rec.field;var fx:NativeFx=rec.fx
		var active:bool=nt>=4.2 and nt<8.75
		root.visible=active;rec.silhouette.visible=active
		Depth.place(rec.silhouette,p)
		if not active:
			if is_instance_valid(rec.director):rec.director.call("clear_skill_lights",root.get_instance_id())
			continue
		mesh.visible=p._mesh.visible
		mesh.mesh=p._mesh.surface;mesh.texture=p._mesh.texture;mesh.position=p._mesh.position
		mesh.material.set_shader_parameter("clock",p.elapsed)
		mesh.material.set_shader_parameter("age",smoothstep(8.15,8.75,nt)*.92)
		fx.clock=nt;fx.live_clock=p._fx.live_clock;fx.power=p._fx.power
		fx.altitude=p._fx.altitude;fx.points=p._fx.points;fx.queue_redraw()
		for key:String in ["clock","motion_clock","charge","height","core"]:
			field.material.set_shader_parameter(key,p._stomp.get_shader_parameter(key))
		NativePose.fit_field(root,field)
		var pos:Vector2=root.global_position
		var feet:=Vector4(pos.x-59,pos.y-2,pos.x+62,pos.y-2)
		var core:Vector2=root.to_global(fx.points[4] if fx.points.size()>4 else Vector2(0,-275))
		var light:=Vector4(core.x,core.y,75.,fx.power*fx.power*.8)
		rec.lights.apply(&"stomp",p.elapsed,feet,light,fx)
func stop()->void:
	for rec:Dictionary in _slots:
		rec.lights.release()
		if is_instance_valid(rec.silhouette):rec.silhouette.hide();rec.silhouette.queue_free()
	if is_instance_valid(_effects_layer):_effects_layer.hide();_effects_layer.queue_free()
	_effects_layer=null;_slots.clear()

