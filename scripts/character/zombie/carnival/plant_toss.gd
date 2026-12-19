## 空中飞人的抛投。先用棋盘正式搬运接口提交占位，随后用原株的姿势偏移做抛物线。退场不取消已离手的表现。
extends RefCounted

## 与灯笼滑移共用中断标识，避免两条补间抢写同一身体。
const Slide := preload("res://scripts/character/zombie_boss/ming_lantern/ming_lantern_plant_slide.gd")
## 甩手前的抱紧和摆臂，以游戏秒为单位。
const WIND := 0.34
## 在 [param time] 秒处返回对原位置的世界偏移。
## [param side] 为摆臂方向，正值朝右。无空位时保持在手中直到离场。
static func grip(time: float, side: float) -> Vector2:
	var u := clampf(time / WIND,0.0,1.0) # 上提，蓄力，猛甩。
	var back := Vector2(-42.0*side,-59.0) # 对应身体反拧的那张画。
	var forward := Vector2(44.0*side,-76.0) # 刚离手时在白手套下方。
	if u < .40:
		return Vector2(0,-25)*smoothstep(0.0,.40,u)
	if u < .84:
		return Vector2(0,-25).lerp(back,smoothstep(.40,.84,u))
	return back.lerp(forward,smoothstep(.84,1.0,u))

## 从 [param source] 给 [param plant] 均匀抽取可完整承载它的空格。按真实地形和占格规则复查所有覆盖格。
static func vacancy(source: PlantCell, plant: Plant000Base) -> PlantCell:
	var choice: PlantCell # 等概率蓄水池抽样，不需要打乱棋盘。
	var offered := 0 # 只计算完整合法的落点。
	if not source.can_lift_plant(plant):
		return null
	for cell: PlantCell in source.board.cells(): # 当前图内的真实格子。
		if cell==source or not cell.plant_entities().is_empty():
			continue
		var footprint := source.relocation_footprint(plant,cell) # 包括玉米炮等额外格。
		if footprint.is_empty():
			continue
		var free_space := true # 同层和附属位都需空置。
		for part: PlantCell in footprint: # 禁止借用非锚点上的现有植物。
			if not part.plant_entities().is_empty():
				free_space = false
				break
		if free_space:
			offered += 1
			if randi_range(1,offered)==1:
				choice = cell
	return choice

## 尝试把 [param plant] 从 [param source] 甩到 [param destination]。返回成功与否；不复制或重生原株。
static func fling(source: PlantCell, plant: Plant000Base, destination: PlantCell) -> bool:
	var positions := Slide.capture([source]) # 同时捕获会随主株移动的防具与挂件。
	if not source.relocate_plant(plant,destination):
		return false
	for raw: Variant in positions: # 若接力机关再搬走，交给下一次实际搬运。
		if not is_instance_valid(raw):
			continue
		var moved := raw as Plant000Base # 只移动随本次事务迁入新址的角色。
		if moved.is_death or moved.plant_cell != destination or not is_instance_valid(moved.body):
			continue
		var delta: Vector2 = positions[raw] - moved.global_position # 位移仍按原战斗画布计算。
		if delta.is_zero_approx():
			continue
		var body := moved.body # 中断上一次滑移，但从当前可见位置平稳接续。
		var prior: Tween = body.get_meta(Slide.TWEEN_KEY) as Tween if body.has_meta(Slide.TWEEN_KEY) else null # 同株唯一的移动授权。
		if prior != null and prior.is_valid():
			prior.kill()
		var start := body.relocation_pose_offset + moved.global_transform.affine_inverse().basis_xform(delta) # 换至身体父变换。
		var duration := WIND + clampf(.38 + delta.length() / 1040.0,.51,.88) # 远抛留足跟视时间。
		var flight := moved.create_tween() # 与实体同生共灭，后续击杀不留游离图层。
		body.set_meta(Slide.TWEEN_KEY,flight)
		_place(0.0,moved,start,duration)
		flight.tween_method(_place.bind(moved,start,duration),0.0,duration,duration)
		flight.finished.connect(_released.bind(body,flight.get_instance_id()),CONNECT_ONE_SHOT)
	return true

## 只清理 [param body] 上仍属于 [param identity] 的那段补间，不能让回调反向持有补间本身。
static func _released(body: BodyCharacter, identity: int) -> void:
	if not is_instance_valid(body) or not body.has_meta(Slide.TWEEN_KEY):
		return
	var current := body.get_meta(Slide.TWEEN_KEY) as Tween # 交接前复核同株的最新移动。
	if is_instance_valid(current) and current.get_instance_id()==identity:
		body.remove_meta(Slide.TWEEN_KEY)

## 按 [param seconds] 的动作进度把 [param plant] 从局部 [param origin] 抛回新格。
## [param duration] 含蓄力，脚影留在落点，临睡标记随本体移动。
static func _place(seconds: float, plant: Plant000Base, origin: Vector2, duration: float) -> void:
	if not is_instance_valid(plant) or not is_instance_valid(plant.body):
		return
	var side := -1.0 if origin.x>0.0 else 1.0 # 从背离目标一侧摆臂。
	var value := origin+grip(seconds,side) # 离手前跟随摆臂。
	if seconds>WIND:
		var u := clampf((seconds-WIND)/(duration-WIND),0.0,1.0) # 水平进度。
		value = value*(1-u) - Vector2(0,4*u*(1-u)*minf(153.0,78.0+origin.length()*.14))
	var delta := value-plant.body.relocation_pose_offset # 睡眠气泡只加本帧差量。
	plant.body.set_relocation_pose_offset(value)
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.position += delta
