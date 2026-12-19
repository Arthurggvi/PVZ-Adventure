## 商店与铁匠铺共用的局部动作编排；挂在常驻房间下，所有坐标均为房间局部坐标。
extends "res://scripts/rift/ui/production/rift_commerce_shop_motion.gd"
class_name RiftCommerceMotion

## 主体周围的机械受力、材料变化及结果落点。
const ForgeFx := preload("res://scripts/rift/ui/production/rift_commerce_forge_fx.gd")
## 保持可见并可以单独切换的工具图像。
var _tool: Control
## 本次加工所选副材料或产出物缩图；每次使用后清空。
var _material: Texture2D
## 星标行在工台上的目标位置。
var _star_row := Vector2(744, 278)
## 提取物飞入的抽屉位置。
var _drawer := Vector2(1230, 440)

## [param tool] 为工台上独立的工具图像，留空时仍绘制局部机构。
func set_tool(tool: Control) -> void:
	_tool = tool

## [param art] 为真实副材料或产出图，[param star_row] 与 [param drawer] 是工台坐标。
func set_material(art: Texture2D, star_row: Vector2, drawer: Vector2) -> void:
	_material = art
	_star_row = star_row
	_drawer = drawer

## 独立于动作主体消亡的粒子群脚本。
const Particles := preload("res://scripts/rift/ui/production/rift_commerce_particles.gd")
## 将接触事件送入现有场景音效服务。
const Sound := preload("res://scripts/rift/ui/production/rift_commerce_sound.gd")
## 工具初始位置只在连续动作中缓存。
const REST := &"rift_commerce_rest"
## 活动补间附着于工具，使另一件工具及其余粒子可继续运动。
const TRACK := &"rift_commerce_track"

## [param visual] 为房间直属可释放商品图像，[param origin] 为货架中心，[param tint] 为爆点颜色。
## [param done] 在物体离开画面后回调；成交已由调用方提交，尾迹不占用输入。
func purchase(visual: Control, origin: Vector2, tint: Color, done: Callable = Callable()) -> void:
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.pivot_offset = visual.size * 0.5
	var start := origin - visual.pivot_offset # 将货架中心对齐商品图像中心。
	visual.position = start
	var room := get_parent() as Control # 使用当前房间实际高度，不假设固定分辨率。
	var arc := visual.create_tween().set_ignore_time_scale(true) # 此件商品独占的轨迹。
	arc.tween_property(visual, "scale", Vector2(1.13, 0.78), 0.09)
	arc.tween_callback(_burst.bind(origin, "buy", tint, visual.size))
	arc.tween_property(visual, "position", start + Vector2(18, -85), 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arc.parallel().tween_property(visual, "rotation", 0.9, 0.19)
	arc.parallel().tween_property(visual, "self_modulate", Color.WHITE, 0.10).from(Color(1.65, 1.42, 1.13))
	arc.parallel().tween_property(visual, "scale", Vector2(0.96, 1.08), 0.10)
	arc.tween_property(visual, "position", Vector2(start.x + 96, room.size.y + visual.size.length()), 0.37).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	arc.parallel().tween_property(visual, "rotation", 3.85, 0.37)
	arc.tween_callback(_notify.bind(done))
	arc.tween_callback(visual.queue_free)

## [param actor] 为房间直属工具图层，[param apply_tool] 在收回后更新工具图像。
## 连续切换沿当前姿态收回，仅最后一次选择展开。
func switch_tool(actor: Control, apply_tool: Callable) -> void:
	var motion := _replace(actor) # 从当前姿态接管尚未结束的收回或展开。
	var rest: Vector2 = actor.get_meta(REST) # 原位用于保持重复切换后的基准不漂移。
	_pose(motion, actor, rest + Vector2(26, -34), -0.30, Vector2(0.66, 0.66), 0.115)
	motion.parallel().tween_property(actor, "modulate:a", 0.0, 0.115)
	if apply_tool.is_valid():
		motion.tween_callback(_notify.bind(apply_tool))
	_pose(motion, actor, rest, 0.0, Vector2.ONE, 0.135)
	motion.parallel().tween_property(actor, "modulate:a", 1.0, 0.135)
	motion.tween_callback(_release.bind(actor))

## [param actor] 为独立反馈图层；拒绝只回弹，不触发成交粒子及成交音。
func reject(actor: Control) -> void:
	var motion := _replace(actor) # 不修改父级热区。
	var rest: Vector2 = actor.get_meta(REST) # 回弹的原点。
	motion.tween_property(actor, "position", rest + Vector2(-4, 0), 0.045)
	motion.tween_property(actor, "position", rest, 0.09)
	motion.tween_callback(_release.bind(actor))

## [param actor] 为材料图像，[param action] 为真实加工命令，[param contact] 为材料中心。
## [param done] 在材料归位时执行，不持有尾迹。切换工具仅接管工具图层。
func forge(actor: Control, action: String, contact: Vector2, done: Callable = Callable()) -> void:
	var motion := _replace(actor) # 材料对具体施力作出反应。
	var rest: Vector2 = actor.get_meta(REST) # 材料归位点。
	var duration := 0.70 # 默认物料的完整受力周期，以秒计。
	var hit := 0.32 # 冲击或锁止时刻占周期的比例。
	var color := Color("#ffd282") # 反光取自受力材质。
	match action:
		"upgrade":
			motion.tween_interval(0.22)
			_pose(motion, actor, rest + Vector2(0, 6), 0.06, Vector2(1.18, 0.76), 0.055)
			_pose(motion, actor, rest + Vector2(-3, -13), -0.04, Vector2(0.94, 1.14), 0.13)
			_pose(motion, actor, rest + Vector2(0, 2), 0.0, Vector2(1.05, 0.95), 0.12)
		"fusion":
			duration = 0.77
			hit = 0.54
			motion.tween_interval(0.28)
			_pose(motion, actor, rest, -0.15, Vector2(0.10, 0.10), 0.14)
			_pose(motion, actor, rest, 0.06, Vector2(1.11, 1.11), 0.17)
		"enchant":
			hit = 0.65
			color = Color("#b4f2dc")
			motion.tween_interval(0.18)
			_pose(motion, actor, rest, 0.0, Vector2(0.97, 1.01), 0.10)
			motion.tween_interval(0.17)
			_pose(motion, actor, rest + Vector2(0, 3), 0.0, Vector2(1.04, 0.96), 0.09)
		"extract":
			duration = 0.75
			hit = 0.59
			color = Color("#c1ece4")
			_pose(motion, actor, rest + Vector2(4, -5), -0.08, Vector2(0.96, 1.05), 0.42)
			_pose(motion, actor, rest + Vector2(-2, 3), 0.045, Vector2(1.05, 0.94), 0.11)
		"upgrade_book", "upgrade_affix":
			duration = 0.74
			hit = 0.61
			_pose(motion, actor, rest + Vector2(0, -5), 0.0, Vector2(1.04, 1.04), 0.34)
			_pose(motion, actor, rest + Vector2(0, -5), -0.04, Vector2(0.95, 0.95), 0.11)
			_pose(motion, actor, rest, 0.0, Vector2(1.09, 1.09), 0.12)
		"reroll":
			duration = 0.84
			hit = 0.75
			color = Color("#d7bd87")
			motion.tween_interval(0.61)
			_pose(motion, actor, rest, -0.045, Vector2(0.98, 1.0), 0.07)
	var rig := ForgeFx.new() # 每次真实加工只建立一个机构绘图节点。
	get_parent().add_child(rig)
	rig.z_index = 24
	rig.position = contact
	rig.play(action, duration, _material, _star_row - contact, _drawer - contact, actor.size, rest + actor.size * 0.5 - contact)
	_material = null
	_tool_motion(action, duration * hit, contact)
	var sound := rig.create_tween().set_ignore_time_scale(true) # 音画在同一击点对齐，绑定机构寿命。
	sound.tween_interval(duration * hit)
	sound.tween_callback(Sound.contact.bind(self, action))
	if action in ["upgrade", "enchant", "upgrade_book", "upgrade_affix"]:
		sound.tween_callback(_sparks.bind(contact, action, color))
	_pose(motion, actor, rest, 0.0, Vector2.ONE, 0.17)
	motion.tween_callback(_release.bind(actor))
	if done.is_valid():
		motion.tween_callback(_notify.bind(done))

## [param action] 选择实体工具的转动，[param impact] 为接触前秒数，[param contact] 为工件中心。
func _tool_motion(action: String, impact: float, contact: Vector2) -> void:
	if not is_instance_valid(_tool):
		return
	var motion := _replace(_tool) # 继承切换中途的姿态。
	var rest: Vector2 = _tool.get_meta(REST) # 工具贴图的自然挂置位置。
	_tool.modulate.a = 1.0
	_tool.pivot_offset = _tool.size * 0.5
	var anchor: Vector2 = {"upgrade":Vector2(0.12,0.42),"extract":Vector2(0.27,0.13),"enchant":Vector2(0.50,0.46),"fusion":Vector2(0.50,0.44),"reroll":Vector2(0.50,0.48)}.get(action, Vector2(0.50,0.37)) # 对应工具立绘中的锤面、钳尖或承料口。
	var angle: float = {"upgrade":0.18,"extract":0.12,"reroll":-0.12}.get(action, 0.035) # 命中姿态决定受力点的旋转投影。
	var tip := (_tool.size * anchor - _tool.pivot_offset).rotated(angle) # 从贴图枢轴到接触面的实际偏移。
	var work := contact - _tool.pivot_offset - tip # 让贴图受力面命中火花中心。
	if action == "upgrade":
		_pose(motion, _tool, work + Vector2(23, -64), -0.66, Vector2.ONE, impact * 0.72)
		_pose(motion, _tool, work, 0.18, Vector2.ONE, impact * 0.28)
	elif action == "extract":
		_pose(motion, _tool, work, 0.12, Vector2.ONE, impact * 0.35)
		_pose(motion, _tool, work + Vector2(18, -30), -0.16, Vector2.ONE, impact * 0.65)
	elif action == "reroll":
		_pose(motion, _tool, work, 0.22, Vector2.ONE, impact * 0.43)
		_pose(motion, _tool, work, -0.12, Vector2.ONE, impact * 0.57)
	else:
		_pose(motion, _tool, work, 0.035, Vector2.ONE, impact)
	_pose(motion, _tool, rest, 0.0, Vector2.ONE, 0.16)
	motion.tween_callback(_release.bind(_tool))

## [param actor] 的原位跨中断保存；返回从当前姿态接管的补间。
func _replace(actor: Control) -> Tween:
	if actor.has_meta(TRACK):
		var old: Tween = actor.get_meta(TRACK) # 中断不会强制写入旧终点。
		old.kill()
	if not actor.has_meta(REST):
		actor.set_meta(REST, actor.position)
	var motion := actor.create_tween().set_ignore_time_scale(true) # 随工具离树释放。
	actor.set_meta(TRACK, motion)
	return motion

## [param actor] 已回到常态，允许下次从更新后的排版重新采样。
func _release(actor: Control) -> void:
	actor.remove_meta(TRACK)
	actor.remove_meta(REST)

## [param motion] 追加同一段内的位置、转角和缩放；[param actor] 为受控图层。
## [param point] 单位像素，[param angle] 单位弧度，[param stretch] 为比例，[param seconds] 为时长。
func _pose(motion: Tween, actor: Control, point: Vector2, angle: float, stretch: Vector2, seconds: float) -> void:
	motion.tween_property(actor, "position", point, seconds).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_property(actor, "rotation", angle, seconds).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_property(actor, "scale", stretch, seconds).set_trans(Tween.TRANS_SINE)

## [param point] 为房间局部接触点，[param action] 确定出射力，[param tint] 为材料反光色，[param extent] 是展品尺寸。
func _burst(point: Vector2, action: String, tint: Color, extent: Vector2) -> void:
	Sound.contact(self, action)
	_sparks(point, action, tint, extent)

## [param point] 为力的源点，[param action] 和 [param tint] 选择小范围材质溅射，不重复发声；[param extent] 用于定位商品轮廓。
func _sparks(point: Vector2, action: String, tint: Color, extent: Vector2 = Vector2.ZERO) -> void:
	var sparks := Particles.new() # 一次接触只创建一个绘图节点。
	get_parent().add_child(sparks)
	sparks.position = point
	sparks.z_index = 30
	sparks.emit(action, tint, extent)
