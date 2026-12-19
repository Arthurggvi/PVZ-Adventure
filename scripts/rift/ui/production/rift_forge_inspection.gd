## 预览时工件悬在卡床前上方，加工结束后先松夹抬升，再恢复检视。
extends RefCounted
class_name RiftForgeInspection

## 从床托回到检视位的秒数。
const LIFT_SECONDS: float = .26
## 单个退床轨；离场时取消并释放回调。
var _move: Tween

## 按 [param obj] 的轮廓返回 [param rig] 的悬空点。书封张开后需要更深的翻转空间。
static func _point(rig: RiftForgeRig, obj: RiftPhysicalObject) -> Vector3:
	var clearance := Vector3(0, .69, 2.75) if obj.is_book else Vector3(0, .30, 1.55) # 在平放床板前上方留足工件旋转范围。
	return rig.axle + Vector3.UP * rig.half + clearance

## 让新上台的 [param obj] 直接进入 [param rig] 的悬空检视位，并让床板退开。
func place(rig: RiftForgeRig, obj: RiftPhysicalObject) -> void:
	rig.bed(rig.FLAT, 0.0)
	obj.global_position = _point(rig, obj)
	obj.rotation = Vector3(rig.REST, 0, 0)
	obj.set_opening_silent(0.0)

## 返回 [param obj] 悬空后在 [param rig] 总览中的抓取范围，实体网格仍决定是否抓中。
func hit_region(rig: RiftForgeRig, obj: RiftPhysicalObject) -> Rect2:
	var center: Vector2 = rig.stage.screen(_point(rig, obj)) # 总览相机固定，近景直接拾取已投影的物件。
	var reach := Vector2(340 if obj.is_book else 182, 184) # 书封打开、卡片倾斜时仍能抓到边缘。
	return Rect2(center - reach, reach * 2.0)

## 选物或换工具后将 [param rig] 的镜头对准悬空点，保留已经调整好的角度。
func focus(rig: RiftForgeRig) -> void:
	var obj: RiftPhysicalObject = rig.stage.get_object("forge_main") # 空工位保持当前机位。
	if obj != null:
		rig.stage.director.focus(_point(rig, obj), "inspect")

## 在 [param rig] 完成加工后抬回工件，抵达安全位置后调用 [param done] 恢复输入。
func release_workpiece(rig: RiftForgeRig, done: Callable) -> void:
	stop()
	var obj: RiftPhysicalObject = rig.stage.get_object("forge_main") # 洗炼印纸独立做功，主卡可能一直悬空。
	if obj == null or obj.global_position.is_equal_approx(_point(rig, obj)):
		done.call()
		return
	var goal: Vector3 = _point(rig, obj) # 与首次展示使用同一位置。
	var from: Transform3D = obj.global_transform # 从最后一帧的加工姿态连续抬升。
	var tilt: float = rig.hinge.rotation.x # 脱离夹具后再把床板放平。
	_move = rig.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.tween_method(_lift.bind(rig, obj, from, goal, tilt), 0.0, 1.0, LIFT_SECONDS)
	_move.tween_callback(done)
	rig.stage.director.focus(goal, "inspect")
	rig.stage.wake(LIFT_SECONDS + .05)

## [param t] 为退床进度，[param rig] 为机座，[param obj] 为工件，[param from] 和 [param tilt] 为原工位，[param goal] 为安全检视点。
func _lift(t: float, rig: RiftForgeRig, obj: RiftPhysicalObject, from: Transform3D, goal: Vector3, tilt: float) -> void:
	if not is_instance_valid(obj) or obj.is_queued_for_deletion():
		return
	obj.global_position = from.origin.lerp(goal, t)
	rig.bed(lerpf(tilt, rig.FLAT, smoothstep(.32, .84, t)), 0.0)
	var turn: float = smoothstep(.58, 1.0, t) # 离床后才转回便于读画的角度，避免卡角扫入床板。
	obj.quaternion = from.basis.orthonormalized().get_rotation_quaternion().slerp(Quaternion(Vector3.RIGHT, rig.REST), turn)

## 付款和离场时停下退床轨，避免继续驱动失效工件。
func stop() -> void:
	if _move: _move.kill()
	_move = null
