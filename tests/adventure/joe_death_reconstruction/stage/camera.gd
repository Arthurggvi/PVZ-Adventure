## V7电影机位：留在战斗中的版本只使用有限局部冲击；终场有独立的压迫推进和破裂后撤。
extends RefCounted
const NativeCamera=preload("res://scripts/character/zombie_boss/joe/phase_two/camera.gd")
const Score=preload("../score.gd")
var _camera:MainGameCamera
var _rig:NativeCamera
var _original:Dictionary={}
var _continuing:bool=true
var _finished:bool=false
var _origin:Vector2
func bind(game:MainGameManager,origin:Vector2,continuing:bool)->void:
	_camera=game.get_node("Camera2D") as MainGameCamera
	_camera.stop_shake();_origin=origin;_continuing=continuing;_finished=false
	_original={"position":_camera.global_position,"zoom":_camera.zoom,"rotation":_camera.rotation,"offset":_camera.offset}
	if not continuing:
		_rig=NativeCamera.new();_rig.bind(game);_rig.bounds.enforce(0.)
func kick(age:float,amp:Vector2,decay:float)->Vector2:
	if age<0. or age>1.:return Vector2.ZERO
	return Vector2(-cos(age*39.),sin(age*47.+.6))*amp*exp(-age*decay)
func sample(t:float,main_at:float,continuing:bool)->void:
	if _finished or not is_instance_valid(_camera):return
	if t>=Score.duration(not continuing):restore();return
	var a:float=t-main_at
	_camera.stop_shake()
	var scale:float=.54 if continuing else 1.
	var k:Vector2=kick(t-3.05,Vector2(9.,5.)*scale,13.)
	k+=kick(t-4.65,Vector2(6.,9.)*scale,10.)
	k+=kick(a,Vector2(28.,18.)*scale,7.8)
	k+=kick(a-1.40,Vector2(6.,9.)*scale,12.)
	if continuing:
		_camera.global_position=_original.position;_camera.zoom=_original.zoom
		_camera.rotation=_original.rotation;_camera.offset=Vector2(_original.offset)+k
		_camera.force_update_scroll();return
	var lead:float=smoothstep(.1,1.65,t)
	var pressure:float=smoothstep(3.08,6.38,t)
	var release:float=smoothstep(main_at+.25,main_at+1.35,t)
	var retreat:float=smoothstep(9.9,11.45,t)
	var close:float=(.45*lead+.58*pressure)*(1.-release)
	var centre:Vector2=_rig.centre
	var look:Vector2=_origin+Vector2(-46.,-138.)
	var target:Vector2=centre.lerp(look,lead*.88).lerp(look+Vector2(22.,-15.),pressure*.65)
	target=target.lerp(centre,release)
	var slam:float=exp(-a*8.) if a>=0. else 0.
	_camera.global_position=target+k+Vector2(-25.,10.)*slam
	_camera.zoom=_rig.zoom*(1.+close+.05*slam)
	_camera.rotation=(-.018*lead-.034*pressure)*(1.-release)+.014*slam
	_camera.force_update_scroll();_rig.bounds.enforce(maxf(t,0.))
func restore()->void:
	if _finished:return
	_finished=true
	if not is_instance_valid(_camera):return
	_camera.stop_shake()
	if _rig!=null:_rig.cleanup();_rig=null
	else:
		_camera.global_position=_original.position;_camera.zoom=_original.zoom
		_camera.rotation=_original.rotation;_camera.offset=_original.offset
		_camera.force_update_scroll()
