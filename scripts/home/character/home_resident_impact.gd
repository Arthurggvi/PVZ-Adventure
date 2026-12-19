## 读取玩家正在牵引或刚甩出的家具与正式骨骼之间的求解接触，一次手势只触发一次失衡。
extends Node

## 园丁场景脚本用于手势会话类型约束。
const Resident = preload("res://scripts/home/character/home_resident.gd")
## 需要有足够的水平来速，慢慢抬高、静放和骨骼自身的摆动不会触发哭泣，单位米每秒。
const MIN_SPEED := .32
## 松手后保留一次跨房间内空地的飞行时间，单位秒。
const THROW_WINDOW := 1.1

## 当前家园，提供实际房间和取景状态。
var _world: HomeStarterWorld
## 此会话唯一可被玩家家具撞到的常驻园丁。
var _resident: Resident
## 最近一次确实受到玩家牵引的刚体。
var _body: HomeTossBody
## 小于零表示仍在手中，松手后的正值是剩余可撞击秒数。
var _throw_left := -1.0


## [param world] 提供家园物理空间，[param resident] 提供各节碰撞骨和实际受击反应。
func _init(world: HomeStarterWorld, resident: Resident) -> void:
	_world = world
	_resident = resident


## 只有正式家具进入手势后才读取引擎接触。
func _ready() -> void:
	set_physics_process(false)


## [param body] 为已通过长按与起拖复核的家具，沿用其碰撞盒和连续碰撞检测。
func begin(body: HomeTossBody) -> void:
	clear()
	_body = body
	_body.max_contacts_reported = 24
	_throw_left = -1.0
	_resident.prepare_impact(body.piece.room_id, body.collision_layer)
	set_physics_process(true)


## [param thrown] 为真才让已经脱手的家具保留短暂撞击资格。
func release(thrown: bool) -> void:
	if thrown:
		_throw_left = THROW_WINDOW
	else:
		clear()


## 停止采样接触；家具继续参加房间的正常刚体求解。
func clear() -> void:
	if is_instance_valid(_body):
		_body.max_contacts_reported = 0
	_body = null
	if is_instance_valid(_resident):
		_resident.end_impact_watch()
	set_physics_process(false)


## [param id] 是即将拆除临时碰撞壳的房间，先让园丁结束对该壳的物理依赖。
func release_room(id: StringName) -> void:
	_resident.release_room_physics(id)


## 在 [param delta] 秒的物理步中读取当前实际碰撞点、家具先于反弹的接触速度与冲量。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_body) or not is_instance_valid(_resident) or _world.travelling \
			or not _world.room_in_view(_body.piece.room_id):
		clear()
		return
	if _throw_left >= 0.0:
		_throw_left -= delta
		if _throw_left <= 0.0:
			clear()
			return
	if not _resident.prepare_impact(_body.piece.room_id, _body.collision_layer):
		return
	var state := PhysicsServer3D.body_get_direct_state(_body.get_rid()) # 在物理同步点访问刚体接触流形。
	if state == null:
		return
	var best := -1 # 一个柜角会同时碰到多段身体，取向内速度最大的一点。
	var strongest := MIN_SPEED * .45 # 掠过和离开身体的接触不重复触发。
	for i: int in state.get_contact_count(): # 同一帧只处理本次追踪家具的有限接触。
		if not state.get_contact_collider_object(i) is PhysicalBone3D:
			continue
		var motion := state.get_contact_local_velocity_at_position(i) # 已包含家具绕其质心旋转的切向速度。
		var flat := motion.slide(Vector3.UP) # 单纯竖直抓起时不视作甩家具。
		if flat.length_squared() < MIN_SPEED * MIN_SPEED:
			continue
		var approach := -motion.dot(state.get_contact_local_normal(i)) # 家具拍向骨骼表面的法向速度。
		if approach > strongest:
			best = i
			strongest = approach
	if best >= 0:
		var part := state.get_contact_collider_object(best) as PhysicalBone3D # 引擎报告的具体肢体。
		var point := state.get_contact_collider_position(best) # 落在园丁表面的世界位置。
		var velocity := state.get_contact_local_velocity_at_position(best) # 相机方位不会改变撞击来向。
		if _resident.react_to_hit(part, point, velocity, state.get_contact_impulse(best).length()):
			clear()
