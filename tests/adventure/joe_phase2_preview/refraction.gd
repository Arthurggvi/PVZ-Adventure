## Three separate invocations of the original voltage visual system.
## Real scene targets are selected by native Context, then deliberately
## reordered for three distinct routes. No production hit callbacks connected.
extends RefCounted
const Native=preload("res://scripts/character/zombie_boss/joe/voltage_fx.gd")
const START:float=21.
const SPAN:float=1.85
var _slots:Array[Dictionary]=[]
var _root:Node2D
var _started:int=0
var _sound:AudioStream
var _players:Array[AudioStreamPlayer]=[]
var _lights:Array[Vector4]=[]
var flash:float=0.
func bind(root:Node2D,context:Dictionary,sound:AudioStream)->void:
	_root=root;_sound=sound
	var original:PackedVector2Array=context.targets
	for i:int in range(3):
		var c:Dictionary=context.duplicate(true)
		var targets:=PackedVector2Array()
		for k:int in range(original.size()):
			var j:int=(k+i*2)%original.size()
			if i==1:j=original.size()-1-j
			targets.append(original[j])
		c.targets=targets
		var fx:Native=Native.new();root.add_child(fx);fx.configure(c);fx.hide()
		var player:=AudioStreamPlayer.new();player.stream=sound;player.bus=&"SFX"
		player.pitch_scale=2.35/SPAN;player.volume_db=-4.;root.add_child(player);_players.append(player)
		_slots.append({"fx":fx,"ctx":c,"start":START+SPAN*i,"begun":false})
func sample(t:float,anchors:Dictionary,bounds:Rect2)->void:
	_lights.clear();flash=0.
	for i:int in range(_slots.size()):
		var r:Dictionary=_slots[i];var a:float=t-float(r.start)
		var fx:Native=r.fx
		if a<0. or a>4.6:
			fx.hide()
			if a>4.6 and bool(r.begun) and not bool(r.get("stopped",false)):
				fx.stop();r.stopped=true
			continue
		if not bool(r.begun):
			r.begun=true;_started+=1
			_players[i].play()
			print("JOE_NATIVE_REFRACTION index=",i+1," start=",t," targets=",r.ctx.targets)
		var nt:float=a*2.35/SPAN
		if nt<.96:r.ctx.right_hand=anchors.right_hand;r.ctx.chest=anchors.chest
		r.ctx.bounds=bounds;fx.show();fx.sample(nt)
		for light:Vector4 in fx.lights():_lights.append(light);flash=maxf(flash,light.w*.24)
	_lights.sort_custom(func(a:Vector4,b:Vector4)->bool:return a.w>b.w)
	if _lights.size()>4:_lights.resize(4)
func lights()->Array[Vector4]:return _lights
func report()->void:
	print("JOE_NATIVE_REFRACTION_COMPLETE count=",_started);assert(_started==3)

