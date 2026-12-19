## Deterministic render-only regression: compare the same original seeds and poses.
extends Node2D
const Energy=preload("res://scripts/character/zombie_boss/john/energy_fx.gd")
const World=preload("res://scripts/character/zombie_boss/john/phase_two/world_fx.gd")
var target:SubViewport
var folder:String
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):folder=arg.trim_prefix("--output=")
	assert(folder.contains("furnace-review"))
	DirAccess.make_dir_recursive_absolute(folder)
	_run.call_deferred()

func _capture(name_text:String)->void:
	target.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image:Image=target.get_texture().get_image()
	assert(image.save_png(folder+"/"+name_text+".png")==OK)
	print("JOHN_GEOMETRY_CAPTURE ",name_text," size=",image.get_size())

func _run()->void:
	target=SubViewport.new();target.size=Vector2i(960,540);target.disable_3d=true
	target.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(target)
	var bg:=ColorRect.new();bg.color=Color(.025,.019,.032);bg.size=Vector2(960,540);target.add_child(bg)
	var energy:Node2D=Energy.new();target.add_child(energy)
	energy.position=Vector2(640,360);energy.scale=Vector2.ONE*.56
	energy.mode=&"stellar";energy.power=.94;energy.radius=420.;energy.orb=Vector2(-350,-190)
	energy.points=PackedVector2Array([Vector2(-70,-300),Vector2(0,-260),Vector2(-120,-450),Vector2(130,-450),Vector2(-95,-300),Vector2(95,-300),Vector2(-130,-240),Vector2(-160,-100),Vector2(-260,-185),Vector2(-255,-155)])
	for t:float in [6.2,10.1,13.8,15.2]:
		energy.clock=6.4 if t<14.4 else 7.7;energy.live_clock=t;energy.queue_redraw()
		await _capture("stellar_"+str(t))
	energy.mode=&"stomp";energy.points=PackedVector2Array([Vector2(-105,-465),Vector2(115,-465),Vector2(-140,-260),Vector2(140,-260),Vector2(0,-275)])
	for t:float in [3.1,4.9,5.22,5.8]:
		energy.clock=t;energy.live_clock=t;energy.power=.85 if t<4.7 else 0.;energy.altitude=210. if t==4.9 else 0.;energy.queue_redraw()
		await _capture("gravity_"+str(t))
	energy.hide()
	var fx:Node2D=World.new();target.add_child(fx)
	fx.core=Vector2(570,265);fx.face=Vector2(560,212);fx.wrist=Vector2(630,300);fx.shoulders=PackedVector2Array([Vector2(510,190),Vector2(620,200)])
	fx.over=1.;fx.grip_pressure=.8;fx.gravity_charge=.9;fx.gravity_target=Vector2(270,390)
	fx.burst(Vector2(370,320),1.,1.2);fx.rip(Vector2(570,265),Vector2(230,300),1.,1.)
	for t:float in [1.08,1.38,1.9,2.6]:
		fx.advance(t);fx.queue_redraw()
		await _capture("world_"+str(t))
	print("JOHN_GEOMETRY_CAPTURE_PASS")
	get_tree().quit(0)
