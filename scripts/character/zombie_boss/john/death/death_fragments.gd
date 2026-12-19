## Actual metal armour shells survive; the body itself is source-mask ash.
## Retains the approved V9 gravity/depth/lens math, with mass-dependent initial motion.
extends Node2D
const Piece=preload("res://scripts/character/zombie_boss/john/death/death_volume_piece.gd")
const Catalog=preload("res://scripts/character/zombie_boss/john/death/armor_catalog.gd")
const CaptureMotion=preload("res://scripts/character/zombie_boss/john/death/capture_motion.gd")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/depth_projection.gd")
const Ash=preload("res://scripts/character/zombie_boss/john/death/death_ash.gd")
const Stream=preload("res://scripts/character/zombie_boss/john/death/capture_stream.gd")
var ash:Ash
var stream:Stream
var _lights:Array[Vector4]=[]
var board:Sprite2D
var parts:Array[Dictionary]=[]
var phase_two:bool=false
var _captured:bool=false
var _finished:bool=false
var core_point:Vector2
var _impact:=PackedVector2Array()
var _pose_transform:Transform2D
var _board_transform:Transform2D
var _art:Texture2D
var _prepare_stage:int=-1
var _ready_to_explode:bool=false

## Prepare invisible geometry and immutable seed data during the existing charge.
## Never sample/alter the live actor or publish a fragment before the real hit.
func prepare_next(pose:Node2D,b:Sprite2D,disk:Texture2D,p2:bool)->bool:
	if _ready_to_explode:return true
	if _prepare_stage<0:
		hide()
		board=b;phase_two=p2;global_transform=board.global_transform
		_pose_transform=pose.global_transform;_board_transform=board.global_transform
		_art=pose.mesh.texture
		_impact=pose.impact_vertices()
		core_point=board.to_local(pose.to_global(pose.mesh.anchor_from(_impact,Vector2(.48,.59),Vector2.ZERO)))
		_prepare_stage=0
	elif _prepare_stage==0:
		ash=Ash.new();add_child(ash);ash.z_index=20;ash.setup(pose,board,disk,p2,_impact)
		_prepare_stage+=1
	elif _prepare_stage<=Catalog.ROWS.size():
		_prepare_piece(_prepare_stage-1,pose,disk,p2)
		_prepare_stage+=1
	else:
		_prepare_stream(disk,p2)
		_ready_to_explode=true
	return _ready_to_explode

func _prepare_piece(i:int,pose:Node2D,disk:Texture2D,p2:bool)->void:
	var row:Dictionary=Catalog.ROWS[i]
	var n:Piece=Piece.new();add_child(n);n.setup(row,pose,board,disk,_impact)
	var dir:=Vector2(float(row.direction[0]),float(row.direction[1])) # 六个锁座在板面上的抛出方向。
	if i==3:dir.x=absf(dir.x)*(1. if core_point.x<board.texture.get_width()*.5 else -1.) # 近肩重甲飞向镜头，越过开阔一侧的战场。
	var speed:float=592./sqrt(float(row.mass))*(1.10 if p2 else 1.) # 相同爆压给薄甲更高初速，单位为栈桥原图像素每秒。
	if i==5:speed*=.79 # 靴尖刚从承重的桥板弹开，飞行高度较低。
	var impulse:Vector2=dir.normalized()*speed # 各方向的速度只由质量和爆压决定。
	var spin:float=float(row.spin)*(-1. if i%2==0 else 1.)
	var motion:CaptureMotion=CaptureMotion.new()
	motion.setup(n.center,impulse,float(row.mass),float(row.delay),i)
	parts.append({"id":i,"node":n,"spin":spin,"delay":float(row.delay),"mass":float(row.mass),"motion":motion})
func _prepare_stream(disk:Texture2D,p2:bool)->void:
	stream=Stream.new();add_child(stream);stream.z_index=30;stream.setup(board,disk,parts,p2)

func explode(pose:Node2D,b:Sprite2D,disk:Texture2D,p2:bool)->void:
	var exact:bool=_ready_to_explode and board==b and phase_two==p2 and _art==pose.mesh.texture and _pose_transform==pose.global_transform and _board_transform==b.global_transform and _impact==pose.mesh.vertices and pose.mesh.position==Vector2.ZERO
	if not exact:
		# A skipped preparation or changed geometry must preserve the original hit.
		for n:Node in get_children():
			remove_child(n);n.queue_free()
		parts.clear();_impact.clear()
		board=b;phase_two=p2;global_transform=board.global_transform
		core_point=board.to_local(pose.core)
		ash=Ash.new();add_child(ash);ash.z_index=20;ash.setup(pose,board,disk,p2)
		for i:int in range(Catalog.ROWS.size()):_prepare_piece(i,pose,disk,p2)
		_prepare_stream(disk,p2)
	_impact.clear();_art=null
	show()
	print("JOHN_DEATH_FRACTURE parts=",parts.size()," closed_volumes=true original_texture=true staged_detachment=true armor_only=true body_ash=true prepared_exact=",exact)
func advance(age:float)->void:
	_lights.clear()
	if _finished:return
	global_transform=board.global_transform
	var inv:Transform2D=board.global_transform.affine_inverse()
	var alive:int=0
	if is_instance_valid(ash):ash.advance(age)
	if is_instance_valid(stream):stream.advance(age)
	for r:Dictionary in parts:
		var n:Piece=r.node;var i:int=r.id
		var t:float=maxf(0.,age-float(r.delay))
		var mass:float=r.mass
		var motion:CaptureMotion=r.motion
		var state:Dictionary=motion.sample(t)
		var p:Vector2=state.pos;var depth:float=state.depth
		var scale:float=state.scale;var tide:float=state.tide;var alpha:float=state.alpha
		var view_z:float=state.view_z
		# Same departure envelope as the source-body armour mask.
		alpha*=smoothstep(0.,.095,age-float(r.delay))
		if age>4.85:n.hide();continue
		alive+=1
		n.z_index=40-roundi(depth*6.)+(2 if i==3 else 0)
		var roll:float=float(r.spin)*(t*.50+t*t*.19) # 重甲翻滚留出面向镜头的停留，不掩盖原肩章。
		var accel:float=smoothstep(0.,.40,t)
		var recoil:float=sin(clampf(t/.47,0.,1.)*PI)*exp(-t*2.5)/sqrt(mass) # 锁座撬开时先朝观者偏转，随后质量决定回正速度。
		var pitch:float=(.36+Depth.rand(i*19.)*.28)*accel+float(r.spin)*t*.34+recoil*.39
		var yaw:float=(-1. if i%2==0 else 1.)*(.46*accel+t*.38/sqrt(mass))
		# The increasing inward tidal torque straightens the armour along
		# its path. It stops aimlessly fluttering as it is captured.
		var pull:float=float(state.pull)
		var toward:Vector2=motion.velocity(t).normalized()
		var alignment:float=lerpf(0.,.82,pull)
		if toward.length_squared()>.01:
			roll=lerp_angle(roll,toward.angle()+PI*.5,alignment)
		pitch*=1.-pull*.65;yaw*=1.-pull*.52
		var rotation:=Basis.from_euler(Vector3(pitch,yaw,roll))
		var heat:float=(.23+.57*tide+.38*recoil)*(1.-smoothstep(motion.gate_time,motion.life,t)) # 锁口短促灼边，真盘入口之后余热耗尽。
		n.present(p,rotation,scale,tide,state.axis,depth,heat,alpha,t,view_z,inv,age,PackedVector2Array())
		# Temporary real environment light follows the two furnace shells.
		if i<2 and t>=motion.join and t<motion.life:
			var w:Vector2=board.to_global(p)
			var strength:float=smoothstep(motion.join,motion.gate_time,t)*alpha
			_lights.append(Vector4(w.x,w.y,95.+strength*55.,strength*.95))
		if depth>.8 and not _captured:
			_captured=true;print("JOHN_DEATH_CAPTURE_DEPTH depth=",depth," real_platform_mask=true closed_volume=true")
	if age>4.88:
		_finished=true;print("JOHN_DEATH_FRAGMENTS_CONSUMED count=",parts.size())


func capture_lights()->Array[Vector4]:
	return _lights
