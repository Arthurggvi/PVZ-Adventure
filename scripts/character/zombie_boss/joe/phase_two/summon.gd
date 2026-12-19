## V4 summon timing/effects, using the original formal spawn driver.
extends RefCounted
const Native=preload("res://scripts/character/zombie_boss/joe/joe_summon_combat.gd")
const NativeFx=preload("res://scripts/character/zombie_boss/joe/summon_fx.gd")
const Timing=preload("res://scripts/character/zombie_boss/joe/joe_action_timing.gd")
const START:float=33.25
var driver:Native
var _fx:NativeFx
var _ctx:Dictionary
var _sound:AudioStreamPlayer
var _begun:bool=false
var _finished:bool=false
var landed:int=0
func prepare(game:MainGameManager,root:Node2D,ctx:Dictionary,scene:PackedScene,sound:AudioStream)->bool:
	_ctx=ctx
	driver=Native.new();root.add_child(driver)
	if not driver.configure(game,ctx,scene,Native.tier_for(game),true):return false
	_fx=NativeFx.new();root.add_child(_fx);_fx.configure(ctx);_fx.hide()
	_sound=AudioStreamPlayer.new();_sound.bus=&"SFX";_sound.stream=sound;_sound.volume_db=-3.
	root.add_child(_sound)
	return true
## [param budget_usec] 为本帧已接纳的原生巨人装配额度。
func prepare_next(budget_usec:int=4000)->int:return driver.prepare_next(budget_usec)
func sample(t:float,bounds:Rect2)->void:
	var a:float=t-START
	if a<0. or _finished:return
	if not _begun:_begun=true;_sound.play();_fx.show()
	_ctx.bounds=bounds
	_fx.sample(a);driver.sample(a)
	var points:PackedVector2Array=_ctx.summon_points
	for i:int in range(points.size()):
		if a>=Timing.summon_land_time(i):driver.land(i)
	landed=int(driver.metrics.landed)
	if a>=5.6:_finished=true;_fx.stop();_fx.hide()
func lights()->Array[Vector4]:
	return _fx.lights() if is_instance_valid(_fx) and not _finished else []
func cleanup()->void:
	if is_instance_valid(driver):driver.stop()
	if is_instance_valid(_fx):_fx.stop()
	if is_instance_valid(_sound):_sound.stop()

