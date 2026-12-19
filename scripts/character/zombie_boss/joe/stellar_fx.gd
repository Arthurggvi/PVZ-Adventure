## 乔的中子星光场，绘制星体、场上阳光拖尾和战斗余额扣除反馈。
extends Node2D

## 批量绘制柔光、光片与曲线，复用既有无纹理几何。
const Batch := preload("res://scripts/character/zombie_boss/john/barrage_geometry.gd")
## 吸收轨迹与爆轰外层的有限几何。
const Streams := preload("res://scripts/character/zombie_boss/joe/stellar_streams.gd")
## 银蓝体积火焰、十字星和爆轰的解析材质。
const FIELD := preload("res://shaders/character/joe/stellar_field.gdshader")
## 阳光槽边缘的程序化蓝焰，按真实扣款增强火势。
const BALANCE_FIRE := preload("res://shaders/character/joe/stellar_balance_fire.gdshader")
## 原V3在爆发后0.3秒已扫过大半场；球壳与四桥反射共用同一世界传播速度。
const BURST_SPEED: float = 1450.0
## 单次扣款反馈的持续秒数，短于一秒的结算间隔。
const BALANCE_DRAIN_DURATION: float = 0.74
## 与表现控制器共用的世界锚点；保留同一字典引用。
var _context: Dictionary = {}
## 当前实际动作秒数；不控制全局时间。
var _time: float = 0.0
## 本招唯一的解析绘制矩形，没有离屏目标。
var _field: ColorRect
## 当前动作独占材质，结束时断开引用。
var _field_material: ShaderMaterial
## 覆盖阳光槽周边的透明矩形，尺寸以 HUD 像素为准。
var _balance_fire: ColorRect
## 本次动作独占的蓝焰材质，参数跟随技能时钟。
var _balance_fire_material: ShaderMaterial
## 当前扣款的浮字，仅在正式战斗的中子星动作中存在。
var _balance_loss_label: Label
## 当前计数器底部中心在星体画布的位置，随镜头和 HUD 布局更新。
var _balance_origin: Vector2
## 从本次正额扣款起经过的动作秒数。
var _balance_age: float = 0.0
## 真实阳光尾光与预览轨迹绘制器，不拥有Sun节点。
var _streams: Streams = Streams.new()
## 每帧复用的加法几何提交器。
var _batch: Batch = Batch.new()
## 以290像素身体高度为基准的世界尺度。
var _unit: float = 1.0
## 是否已经接纳本次配置。
var _active: bool = false

## [param ctx] 为持续更新手部和星体位置的共享世界坐标字典。
func configure(ctx: Dictionary) -> void:
	stop()
	_context = ctx
	_unit = maxf(0.25, float(ctx.get("fx_height", 290.0)) / 290.0)
	var blend: CanvasItemMaterial = CanvasItemMaterial.new() # 全部局部几何使用加法柔光。
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend
	_field = ColorRect.new()
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field_material = ShaderMaterial.new()
	_field_material.shader = FIELD
	_field_material.set_shader_parameter("burst_speed", BURST_SPEED)
	var bridges: Vector4 = Vector4(-10000.0, -10000.0, -10000.0, -10000.0) # 爆闪反射只落在四条真实桥面。
	var rows: PackedFloat32Array = ctx.get("rows", PackedFloat32Array()) # 空场演出不生成假钢板亮带。
	for index: int in range(mini(4, rows.size())): # 固定四个世界高度槽。
		bridges[index] = rows[index]
	_field_material.set_shader_parameter("bridge_y", bridges)
	_field.material = _field_material
	_field.z_index = -1
	add_child(_field)
	if bool(ctx.get("combat_enabled", false)):
		_balance_fire_material = ShaderMaterial.new()
		_balance_fire_material.shader = BALANCE_FIRE
		_balance_fire = ColorRect.new()
		_balance_fire.size = Vector2(112.0, 112.0)
		_balance_fire.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_balance_fire.material = _balance_fire_material
		_balance_fire.hide()
		add_child(_balance_fire)
		_balance_loss_label = Label.new()
		_balance_loss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_balance_loss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_balance_loss_label.size = Vector2(64.0, 22.0)
		_balance_loss_label.add_theme_font_size_override("font_size", 18)
		_balance_loss_label.add_theme_color_override("font_color", Color("d6f6ff"))
		_balance_loss_label.add_theme_color_override("font_outline_color", Color("162247"))
		_balance_loss_label.add_theme_constant_override("outline_size", 4)
		_balance_loss_label.hide()
		add_child(_balance_loss_label)
	_streams.configure(ctx, _unit)
	_active = true
	sample(0.0)

## [param t] 为完整动作秒数；2秒开始吞噬，22秒爆轰，27秒动作收势结束。
func sample(t: float) -> void:
	if not _active:
		return
	_time = maxf(0.0, t)
	var center: Vector2 = _context.get("star", Vector2.ZERO) # 每帧读取真实星体锚点。
	var bounds: Rect2 = _context.get("bounds", Rect2(-200.0, -100.0, 1500.0, 950.0)) # 真实视域只限制无贡献的片元。
	var age: float = _time - 22.0 # 负数为完整20秒吞噬阶段。
	var collapse: float = 1.0 - 0.93 * smoothstep(20.8, 21.94, _time) # 与shader同步收成针核，仍给内收压力环保留绘制边界。
	var reach: Vector2 = Vector2(325.0, 280.0) * maxf(0.24, collapse) * _unit # 压缩时缩小无贡献片元，不裁掉未压缩时的完整冷雾和纵芒。
	if age >= 0.0:
		reach = Vector2.ONE * maxf(320.0 + minf(age, 1.8) * (BURST_SPEED + 150.0), 1800.0 * exp(-age * 5.0)) * _unit # 短散射和原V3快速厚球壳仍裁到当前真实视域。
	var area: Rect2 = Rect2(center - reach, reach * 2.0).intersection(bounds.grow(100.0)) # 只绘制实际能看到的局部区域。
	_field.position = area.position
	_field.size = area.size
	_field.visible = _time >= 0.85 and _time < 25.1 and area.has_area()
	_field_material.set_shader_parameter("rect_origin", area.position)
	_field_material.set_shader_parameter("rect_size", area.size)
	_field_material.set_shader_parameter("star", center)
	_field_material.set_shader_parameter("clock", _time)
	_field_material.set_shader_parameter("world_unit", _unit)
	_sample_balance_drain()
	queue_redraw()

## 蓝焰覆盖吞噬阶段，每笔真实扣款再推高火苗并驱动浮字和出光点。
func _sample_balance_drain() -> void:
	if not is_instance_valid(_balance_loss_label):
		return
	var slot_ref: WeakRef = _context.get("balance_slot") # 吸收开始时登记的实际阳光槽。
	var slot: CardSlotBattle = slot_ref.get_ref() as CardSlotBattle if slot_ref != null else null # 战场离开后指针自动失效。
	var counter: Label = slot.curr_sun_value if is_instance_valid(slot) else null # 使用仍在场的真实余额文本。
	if not is_instance_valid(counter) or not counter.is_visible_in_tree():
		_balance_fire.hide()
		_balance_loss_label.hide()
		return
	var drain: Dictionary = _context.get("balance_drain", {}) # 当前动作最近一次有实际金额的结算。
	_balance_age = _time - float(drain.get("born", -INF))
	var viewport_to_fx: Transform2D = get_global_transform_with_canvas().affine_inverse() # 固定 HUD 和世界特效共用的视口变换。
	var pulse: float = 1.0 - smoothstep(0.04, 0.32, _balance_age) # 扣款瞬间旺起，两个扣款之间回到持续火势。
	_sample_balance_fire(slot.marker_2d_sun_target, viewport_to_fx, pulse)
	_balance_loss_label.visible = _balance_age >= 0.0 and _balance_age < BALANCE_DRAIN_DURATION
	if not _balance_loss_label.visible:
		return
	var hud_to_fx: Transform2D = viewport_to_fx * counter.get_global_transform_with_canvas() # 浮字和飞行光粒从真实数字下沿出发。
	var counter_bottom: Vector2 = counter.size * Vector2(0.5, 0.82) # 从数字下沿吸出光粒，浮字留在计数器下方。
	var drift: float = 11.0 * _balance_age / BALANCE_DRAIN_DURATION # 浮字缓慢离开计数器，单位为 HUD 像素。
	_balance_origin = hud_to_fx * counter_bottom
	_balance_loss_label.text = "-%d" % int(drain.get("amount", 0))
	_balance_loss_label.position = hud_to_fx * (counter_bottom + Vector2(-_balance_loss_label.size.x * 0.5, 2.0 + drift))
	_balance_loss_label.scale = hud_to_fx.get_scale()
	_balance_loss_label.modulate.a = 1.0 - smoothstep(0.32, BALANCE_DRAIN_DURATION, _balance_age)

## 将蓝焰围绕真实阳光图标 [param marker] 摆放；[param viewport_to_fx] 补偿镜头变换。
## [param pulse] 由真实扣款驱动，0 为持续火势，1 为本次扣款瞬间。
func _sample_balance_fire(marker: Marker2D, viewport_to_fx: Transform2D, pulse: float) -> void:
	var intensity: float = smoothstep(2.0, 2.28, _time) * (1.0 - smoothstep(22.0, 22.42, _time)) # 吞噬开始点燃，最后一笔结算后熄灭。
	_balance_fire.visible = intensity > 0.001 and is_instance_valid(marker)
	if not _balance_fire.visible:
		return
	var hud_to_fx: Transform2D = viewport_to_fx * marker.get_global_transform_with_canvas() # 保持火焰包住槽边，随布局和缩放贴合。
	_balance_fire.position = hud_to_fx * Vector2(-56.0, -38.0)
	_balance_fire.scale = hud_to_fx.get_scale()
	_balance_fire_material.set_shader_parameter("clock", _time)
	_balance_fire_material.set_shader_parameter("intensity", intensity)
	_balance_fire_material.set_shader_parameter("pulse", pulse)

## 返回至多四个银蓝受光源；坐标和半径为真实世界单位。
func lights() -> Array[Vector4]:
	var result: Array[Vector4] = [] # 本帧有界受光槽，不保存场景节点。
	if not _active or _time < 0.85 or _time >= 25.1:
		return result
	var center: Vector2 = _context.get("star", Vector2.ZERO) # 与星体实际像素完全同源。
	var birth: float = smoothstep(0.85, 2.3, _time) # 连续起手，避免光源突然跳开。
	var charge: float = clampf((_time - 2.0) / 20.0, 0.0, 1.0) # 吞噬进度不缩短。
	var power: float = birth * (0.66 + 0.95 * charge) # 持续时身体仍须可辨。
	var radius: float = (100.0 + charge * 55.0) * _unit # 能量积累同时扩展照亮范围。
	if _time >= 22.0:
		power = 3.8 * exp(-(_time - 22.0) * 2.8)
		radius = (220.0 + (_time - 22.0) * 240.0) * _unit
	if _time < 22.28:
		result.append(Vector4(center.x, center.y, radius, power)) # 首段爆芯之后让四个桥面波前占满固定光槽。
	if _time < 22.0:
		var hand: Vector2 = _context.get("left_hand", center) # 吞噬掌的局部反射。
		result.append(Vector4(hand.x, hand.y, 98.0 * _unit, power * 0.72))
	else:
		var age: float = _time - 22.0 # 桥面反光追随同一爆轰前缘，不用整屏均匀闪白。
		var front: float = (24.0 + age * BURST_SPEED) * _unit # 与解析厚球壳严格同速，0.3秒已到约459世界单位。
		var rows: PackedFloat32Array = _context.get("rows", PackedFloat32Array()) # 四条实际桥面高度。
		for row: float in rows: # 主星闪光结束后四桥各一个源，始终不超过四槽。
			var y: float = row - 18.0 * _unit # 反光落在桥面上沿并照到近处演员。
			var vertical: float = y - center.y # 当前桥面到球心的垂直距离。
			if absf(vertical) >= front or result.size() >= 4:
				continue
			var x: float = center.x - sqrt(maxf(0.0, front * front - vertical * vertical)) # 扩张波面与这条桥的真实交点。
			result.append(Vector4(x, y, 176.0 * _unit, 2.2 * exp(-age * 1.15)))
	return result

## 同一秒制时钟绘制尾光、扣款吸流、火舌和爆轰碎光。
func _draw() -> void:
	if not _active:
		return
	_batch.clear()
	_streams.draw(_batch, _time, _context)
	if is_instance_valid(_balance_loss_label) and _balance_loss_label.visible:
		var star: Vector2 = _context.get("star", _balance_origin) # 扣款光束与原生阳光汇聚到同一星心。
		_streams.draw_balance_drain(_batch, _balance_origin, star, _balance_age)
	_batch.flush(self)

## 完成、打断或离场共用释放；没有真实阳光或跨战斗资源被修改。
func stop() -> void:
	_active = false
	if is_instance_valid(_field):
		_field.hide()
		_field.material = null
		_field.queue_free()
	_field = null
	_field_material = null
	if is_instance_valid(_balance_fire):
		_balance_fire.hide()
		_balance_fire.material = null
		_balance_fire.queue_free()
	_balance_fire = null
	_balance_fire_material = null
	if is_instance_valid(_balance_loss_label):
		_balance_loss_label.hide()
		_balance_loss_label.queue_free()
	_balance_loss_label = null
	_streams.stop()
	_batch.clear()
	_context = {}
	material = null
	queue_redraw()

## 被直接删除也归还本招材质及纯视觉轨迹。
func _exit_tree() -> void:
	stop()
