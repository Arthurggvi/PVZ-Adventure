## 单场共享程序画布：附着状态、命中凝胶、孢子碎散、连锁电弧及引燃表现。
extends Node2D
class_name RiftAmmoFieldArt

## 战场弹体容器内唯一共享画布，沿用原生星星等共享表现的生命周期。
const NODE_NAME: StringName = &"RiftAmmoFieldArt"
## 表现预算仅约束画面，不丢弃实际伤害或状态。
const MAX_TRANSIENTS: int = 96
const BlastArt = preload("res://scripts/rift/battle/rift_ammo_blast_art.gd")
## 共享状态账本，只读使用。
var marks: RiftAmmoMarks
## 有限短暂效果队列，世界坐标保存。
var _fx: Array[Dictionary] = []
## 场内动效时相。
var _age: float = 0.0

## [param container] 当前真实弹体容器；不创建第二套命中画布或全局缓存。
static func for_bullets(container: Node2D) -> RiftAmmoFieldArt:
	var canvas: RiftAmmoFieldArt = container.get_node_or_null(NodePath(NODE_NAME)) as RiftAmmoFieldArt
	if canvas == null:
		canvas = RiftAmmoFieldArt.new()
		canvas.name = NODE_NAME
		canvas.z_index = 3500
		container.add_child(canvas)
	return canvas

## [param target] 原生实际接触对象（为空时是落地），[param point] 真实命中或弧线终点，
## [param skin] 本发皮肤。表现只读原生命中通知，不生成任何附伤或额外碰撞。
func projectile_impact(target: Character000Base, point: Vector2, skin: String) -> void:
	if skin in ["explosive", "cob_cannon"]:
		return # 真正引爆才由范围事件触发完整视效。
	var grounded: bool = not is_instance_valid(target) # 未击中实体的投掷弹自然落地。
	emit_fx(skin + "_impact", point, point, 1.0 if grounded else 0.0)

## [param kind] 特效类型，[param from] 世界起点，[param to] 世界终点或中心；[param radius] 爆炸真实世界半径。
func emit_fx(kind: String, from: Vector2, to: Vector2, radius: float = 0.0) -> void:
	if _fx.size() >= MAX_TRANSIENTS:
		return
	var event: Dictionary = {"kind": kind, "from": from, "to": to, "life": 0.28, "total": 0.28, "radius": radius} # 冻结短暂事件。
	if kind == "chain":
		event["path"] = ElectricPeaArcVisual.make_path(to_local(from), to_local(to), hash([from, to]), 7.0, 14.0, 16) # 原生电弧只生成一次。
	_fx.append(event)
	queue_redraw()

## [param extent] 真实爆炸范围；视觉不参与伤害结算。
func emit_blast(at: Vector2, extent: Vector2, heavy: bool) -> void:
	if _fx.size() >= MAX_TRANSIENTS:
		return
	var duration: float = 0.85 if heavy else 0.55
	_fx.append({"kind":"blast","from":at,"to":at,"extent":extent,"heavy":heavy,"life":duration,"total":duration})
	queue_redraw()

## [param delta] 有效物理战斗秒；只有附着或短暂效果时才重绘。
func advance(delta: float) -> void:
	var had_fx: bool = not _fx.is_empty() # 最后一帧需要清空旧绘制。
	_age += delta
	for index: int in range(_fx.size() - 1, -1, -1): # 有限队列倒序释放。
		_fx[index].life = float(_fx[index].life) - delta
		if float(_fx[index].life) <= 0.0:
			_fx.remove_at(index)
	if had_fx or not marks.entries.is_empty() or _was_marked:
		queue_redraw()
	_was_marked = not marks.entries.is_empty()

## 上一步曾绘制状态，末次清理时刷新。
var _was_marked: bool = false

## 直接读取活目标的真实受击锚点，不创建每僵尸 CanvasItem。
func _draw() -> void:
	var records: Array = marks.entries.values() if marks != null else [] # 只绘制已登记状态。
	for record: Dictionary in records: # 只遍历已附着角色。
		var target: Variant = record.target.get_ref() # 不持有角色引用。
		if not is_instance_valid(target) or not target.is_inside_tree() or target.is_death or not is_instance_valid(target.hurt_box_component):
			continue
		var at: Vector2 = to_local(target.hurt_box_component.global_position) # 真实身体锚点。
		for kind: String in record.marks: # 同目标各独立状态。
			_draw_mark(kind, at)
	for event: Dictionary in _fx: # 共享短暂表现。
		_draw_fx(event)

## [param kind] 状态；[param at] 本画布局部锚点。
func _draw_mark(kind: String, at: Vector2) -> void:
	match kind:
		"slime":
			for i: int in 4: # 附着于身体的非规则黏液滴。
				var p: Vector2 = at + Vector2(-11 + i * 8, 11 + sin(_age * 4.0 + i) * 3.5)
				draw_circle(p, 5.0, Color(0.19, 0.32, 0.10, 0.75), true, -1, true)
				draw_circle(p + Vector2(0, -1.5), 3.8, Color(0.55, 0.79, 0.25, 0.85), true, -1, true)
		"parasite":
			for i: int in 3: # 种荚附着与环绕孢尘。
				var a: float = _age * 2.4 + i * TAU / 3.0
				var p: Vector2 = at + Vector2(cos(a) * 16.0, sin(a) * 9.0 - 17.0)
				draw_circle(p, 4.4, Color("#49324d"), true, -1, true)
				draw_circle(p, 2.8, Color("#e1b188"), true, -1, true)
		"sunder":
			draw_arc(at + Vector2(0, -12), 14, -2.8, -0.3, 12, Color("#d9b78e"), 2.0, true)
			draw_line(at + Vector2(-4, -23), at + Vector2(2, -13), Color("#e7d0ac"), 2.0, true)
		"seed":
			var p: Vector2 = at + Vector2(10, -18) # 易燃标记。
			draw_circle(p, 6.0, Color("#753d26"), true, -1, true)
			draw_circle(p, 4.0 + sin(_age * 9.0), Color("#f5b94d"), true, -1, true)

## [param event] 冻结世界起点、终点及渐隐时间。
func _draw_fx(event: Dictionary) -> void:
	var fade: float = clampf(float(event.life) / float(event.total), 0.0, 1.0) # 剩余透明度。
	var a: Vector2 = to_local(event.from) # 局部起点。
	var b: Vector2 = to_local(event.to) # 局部终点。
	if event.kind == "blast":
		BlastArt.draw(self,b,Vector2(event.extent)/global_scale.abs(),1.0-fade,bool(event.heavy))
		return
	if event.kind == "chain" or event.kind == "leech":
		var tint: Color = Color("#a6e9ff") if event.kind == "chain" else Color("#d47a92") # 两种路径独立可辨。
		tint.a = fade
		if event.kind == "chain":
			var points: PackedVector2Array = event.path # 原生生成的稳定电弧几何。
			ElectricPeaArcVisual.draw_strand(self, points, {"core": Color("#e6fbff"), "rim": tint, "glow": Color("#428be4")}, fade, 1.3)
		else:
			draw_line(a, b, Color(tint, fade * 0.20), 5.0, true)
			draw_circle(a.lerp(b, 1.0 - fade), 3.5, tint, true, -1, true)
		return
	if str(event.kind).ends_with("_impact"):
		_draw_payload_impact(str(event.kind).trim_suffix("_impact"), b, fade, float(event.radius) > 0.0)
		return
	var tint: Color = Color("#83be42") if event.kind == "slime" else (Color("#dfab88") if event.kind == "parasite" else Color("#f8ac4b"))
	tint.a = fade
	for i: int in 7: # 一次短促的物理命中散点。
		var angle: float = i * TAU / 7.0 # 径向方向。
		var p: Vector2 = b + Vector2.RIGHT.rotated(angle) * (1.0 - fade) * 24.0
		draw_circle(p, 3.5 * fade, tint, true, -1, true)
	if event.kind == "seed":
		draw_arc(b, lerpf(5.0, maxf(5.0, float(event.radius)), 1.0 - fade), 0, TAU, 22, tint, 3.0 * fade, true)

## [param skin] 弹身身份；[param at] 真实落点；[param fade] 剩余生命比例；[param grounded] 是否落向地面。
## 黏液摊开、孢子荚破裂；使用有限局部矢量绘制，不另建粒子节点。
func _draw_payload_impact(skin: String, at: Vector2, fade: float, grounded: bool) -> void:
	var spread: float = 1.0 - fade # 表现从接触点扩散。
	if skin == "slime":
		var puddle := PackedVector2Array() # 凝胶贴地压扁，命中身体时稍圆。
		for i: int in 16: # 有限轮廓采样。
			var a: float = TAU * i / 16.0 # 轮廓极角。
			var r: float = (5.0 + spread * 15.0) * (1.0 + sin(a * 3.0) * 0.13)
			puddle.append(at + Vector2(cos(a) * r, sin(a) * r * (0.28 if grounded else 0.7)))
		draw_colored_polygon(puddle, Color(0.34, 0.60, 0.16, fade * 0.8))
		draw_circle(at + Vector2(-3, -2), 3.2 * fade, Color(0.78, 0.91, 0.48, fade), true, -1, true)
		for i: int in 5: # 黏液滴沿平滑弧线向外溅射。
			var x: float = float(i - 2) * spread * 9.0
			var y: float = -sin(spread * PI) * (7.0 + float(i % 3) * 4.0)
			draw_circle(at + Vector2(x, y), 3.1 * fade, Color(0.63, 0.79, 0.27, fade), true, -1, true)
		return
	var color: Color = Color("#d7a98e") if skin == "parasite" else (Color("#bb8ad7") if skin == "spore" else Color("#f1cb8f"))
	if skin == "electric":
		color = Color("#a5e8ff")
	elif skin == "leech":
		color = Color("#dd809e")
	elif skin == "shock":
		color = Color("#c9a0ed")
	elif skin == "sunder":
		color = Color("#d9c7b2")
	color.a = fade
	for i: int in 7: # 孢子、碎荚或其他机制弹的实际碰撞散点。
		var a: float = TAU * i / 7.0 # 局部散点方向。
		var p: Vector2 = at + Vector2(cos(a) * 23.0 * spread, sin(a) * (11.0 if grounded else 23.0) * spread)
		if skin == "parasite":
			draw_circle(p, 3.3 * fade, Color(0.30, 0.19, 0.34, fade), true, -1, true)
			draw_circle(p, 1.8 * fade, color, true, -1, true)
		else:
			draw_circle(p, 3.0 * fade, color, true, -1, true)
