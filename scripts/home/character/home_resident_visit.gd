## 一次家具动作从转身、就位到离开的连续过程。布置中的实物提供承重点，骨架负责关节动作。
extends RefCounted

## 已摆家具的部位、媒体所有权及接触反馈。
const Furniture = preload("res://scripts/home/world/home_resident_furniture.gd")
## 只在当前家具使用期间持有的媒体控制器。
const Media = preload("res://scripts/home/world/home_furniture_media.gd")
## 先转身再用家具；被要求起身时可以从任意入姿进度折返。
enum Stage { TURN, ENTER, HOLD, LEAVE }
## 进入、离开一次动作各需的秒数。上床需要留出坐到床边再抬腿的时间。
const TIMING := {&"sit": Vector2(1.05, .95), &"lie": Vector2(1.85, 1.65),
		&"water": Vector2(.54, .52), &"pat": Vector2(.48, .46), &"watch": Vector2(.50, .44)}
## 两次掌面落向机壳的动作标记，秒数从抬手准备好之后算起。
const KNOCKS := [.48, 1.12]

## 实际选中的摆件及动作。
var piece: HomeInteractable
## 角色骨骼和家具端共用的动作身份。
var kind: StringName
## 进入家具占位前最后一个合法的世界脚点。
var entrance := Vector3.ZERO
## 开始转身后为真。寻路中取消的预约不需要搬动脚点或释放播放器。
var started := false
## 对应座盘、床面或物件本体，局部承重点随真实家具运动。
var _carrier: Node3D
## 已转到承载节点局部坐标的座面、盆土或屏幕位置。
var _anchor := Vector3.ZERO
## 手掌、壶嘴或视线要对准的实际部位。
var _target := Vector3.ZERO
## 在承载节点内保存的角色正面方向。
var _facing := Vector3.BACK
## 在走近期间记录的正式布置，物件被挪走后本次动作作废。
var _placement := Transform3D.IDENTITY
## 进入前须面向何处，以便在椅前先回身再屈膝。
var _initial_yaw := 0.0
## 当前阶段和已流逝的秒数。
var _stage := Stage.TURN
## 转身、持有姿态的本阶段时钟。
var _clock := 0.0
## 角色姿势的连续进度，退出时从实际权重开始。
var _amount := 0.0
## 目前已播放到的手部动作秒数，起身时维持最后一帧的手势。
var _hold_time := 0.0
## 下一次尚未抵达机壳的掌击，只有掌面确实接触才让设备回弹。
var _next_knock := 0
## 完成就位后保持多久，单位秒。
var _duration := 0.0
## 只有真正开始过的物件响应才需归还所有权。
var _engaged := false

## [param object]、[param action] 和 [param slot] 来自同一件摆设；[param duration] 是就位后的停留秒数。
func _init(object: HomeInteractable, action: StringName, slot: Dictionary, duration: float) -> void:
	piece = object
	kind = action
	_duration = duration
	_placement = piece.global_transform
	use_slot(slot)

## [param slot] 是同一接近侧的新读数。走近期间长出的作物、玩家转过的座盘均按到场时的实体校准。
func use_slot(slot: Dictionary) -> void:
	entrance = slot.approach
	_carrier = slot.get("carrier", piece)
	_anchor = _carrier.to_local(slot.anchor)
	_target = _carrier.to_local(slot.target)
	_facing = _carrier.global_basis.inverse() * Vector3(slot.facing)

## 当摆件被装修、收起或物理抓取时，旧座位和手掌目标立即失效。
func still_placed() -> bool:
	return is_instance_valid(piece) and is_instance_valid(_carrier) and piece.visible and piece.is_inside_tree() \
			and not piece.get_parent() is HomeTossBody and piece.global_transform.is_equal_approx(_placement)

## [param feet] 是实际抵达的地坪坐标，[param yaw] 是走完最后一步时的朝向。
func arrive(feet: Vector3, yaw: float) -> void:
	started = true
	entrance = feet
	_initial_yaw = yaw

## 通知骨架从当前支撑姿态平滑回到门前的站姿。
func leave() -> void:
	_stage = Stage.LEAVE

## 以 [param delta] 秒驱动 [param actor] 的实际位移和 [param visual] 的分骨动画。
## [param media]、[param planting] 在实际开始观看或手部接触时才接管家具。返回真表示可以恢复走路。
func advance(delta: float, actor: Node3D, visual: HomeCharacterVisual, media: Media, planting: HomePlantingFlow) -> bool:
	var direction := _carrier.global_basis * _facing # 旋转电脑椅上的人和座盘共享朝向。
	var yaw := atan2(direction.x, direction.z) # 角色模型的正面为 +Z。
	var durations: Vector2 = TIMING[kind] # 各动作进入和退出的不同物理节奏。
	match _stage:
		Stage.TURN:
			_clock += delta
			var turn_time := .16 + .28 * absf(angle_difference(_initial_yaw, yaw)) / PI # 小回头比原地转身快。
			actor.global_rotation.y = lerp_angle(_initial_yaw, yaw, smoothstep(0.0, turn_time, _clock))
			if _clock >= turn_time:
				_clock = 0.0
				_stage = Stage.ENTER
				_engaged = true
				Furniture.begin(piece, kind, media)
			return false
		Stage.ENTER:
			_amount = minf(1.0, _amount + delta / durations.x)
			if _amount >= 1.0:
				_stage = Stage.HOLD
				if kind in [&"sit", &"lie"]:
					Furniture.contact(piece, kind, planting, media)
		Stage.HOLD:
			var before := _hold_time # 即使某一帧跨过接触点也只交付一次。
			_hold_time = minf(_duration, _hold_time + delta)
			if kind == &"pat" and _next_knock < KNOCKS.size() and _hold_time >= KNOCKS[_next_knock]:
				var palm := visual.furniture_world_point(&"palm") # 读实际腕指解算结果，无法碰到时机壳不会自行晃动。
				if palm.is_finite() and palm.distance_squared_to(_carrier.to_global(_target)) <= .035 * .035:
					Furniture.contact(piece, kind, planting, media)
					_next_knock += 1
				elif _hold_time > float(KNOCKS[_next_knock]) + .13:
					_next_knock += 1
			elif kind == &"water" and before < .65 and _hold_time >= .65:
				Furniture.contact(piece, kind, planting, media)
			if _hold_time >= _duration or (kind == &"watch" and not Furniture.watching(piece, media)):
				leave()
		Stage.LEAVE:
			_amount = maxf(0.0, _amount - delta / durations.y)
			if _amount <= 0.0:
				return true
	var weight := smoothstep(0.0, 1.0, _amount) # 松手、离床和坐起都连续经过相同的支撑姿势。
	var anchor := _carrier.to_global(_anchor) # 在座盘局部保存，可跟随升降及旋转。
	var base := Vector3(anchor.x, entrance.y, anchor.z) # 高度留给膝、骨盆和脊柱按座面或床面解算。
	actor.global_position = entrance.lerp(base, weight)
	actor.global_rotation.y = yaw
	var goal := anchor if kind in [&"sit", &"lie"] else _carrier.to_global(_target) # 手部落点与脚下站位各自独立。
	visual.set_furniture_pose(kind, weight, _hold_time, visual.to_local(goal))
	return false

## 释放本次动作占用的 [param visual]、[param media]。未抵达的预约没有产生任何物件反馈。
func release(visual: HomeCharacterVisual, media: Media) -> void:
	if started:
		visual.clear_furniture_pose()
	if _engaged and is_instance_valid(piece):
		Furniture.finish(piece, kind, media)
	_engaged = false
