## 交警的星图绘制。指挥棒尖取原版手势末端，接触回执才结出冰星；信号灯直接读取原生刀数和剩余时间。
extends "res://scripts/adventure/skills/eve_slice_art.gd"

## 交通队画材与警灯。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 光痕及柔光。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 在 [param canvas] 上按 [param ribbon] 的输入顺序拖出深蓝护边、琥珀反光带和红色指挥棒。
func _draw_ribbon(canvas: CanvasItem, ribbon: Ribbon) -> void:
	var end := ribbon.points.size() - 1 # 杆尖只出现于本次有效采样的最后一段。
	if end < 1:
		return
	var path := ribbon.points # 使用裁剪过期样本后的原生轨迹。
	var fresh := 1.0 - smoothstep(0.02, TRAIL_LIFE, _age - ribbon.born[end]) # 松手后连同指挥棒渐隐。
	for i: int in range(1, end + 1): # 不插值到另一次按下，避免两刀间误连。
		var start := path[i - 1] # 当前短弦的起点。
		var delta := path[i] - start # 指针经过的相对位移。
		var axis := delta.normalized() # 尾迹方向。
		var normal := axis.orthogonal() # 反光路面截面。
		var a := 1.0 - smoothstep(0.018, TRAIL_LIFE, _age - ribbon.born[i]) # 末端比离开的点明亮。
		var w := (9.0 + 17.0 * smoothstep(2.0, 57.0, delta.length())) * sqrt(a) # 挥动越急拉出的宽度越大。
		if w < 0.65:
			continue
		canvas.draw_line(start, path[i], Color(Patrol.COAT, 0.79 * a), w + 3.4, true)
		canvas.draw_line(start, path[i], Color(Patrol.RED, 0.71 * a), w * 0.86, true)
		canvas.draw_line(start - normal * 0.32 * w, path[i] - normal * 0.32 * w, Color(Patrol.AMBER, a), 0.18 * w, true)
		canvas.draw_line(start + normal * 0.53 * w, path[i] + normal * 0.53 * w, Color(Patrol.BLUE, a), 2.7, true)
		var count := mini(20, floori(delta.length() / 22.0)) # 长划线补画道路白标，极短采样不重复堆积。
		for k: int in count: # 分散反光带，避免成为厚重的一整块。
			var pos := start + delta * (k + 0.5) / count # 标线中心。
			canvas.draw_line(pos - axis * 4, pos + axis * 4, Color(Patrol.SNOW, 0.93 * a), w * 0.15, true)
	Fx.ribbon(canvas, path, 7.0, Color(Patrol.RED, 0.03 * fresh), Color(Patrol.SNOW, fresh))
	var tip := path[end] # 指挥棒发光端与手势处于同一位置。
	var lean := path[end - 1].direction_to(tip) # 随最后一段方向压腕。
	Patrol.baton(canvas, tip, 114 * (0.82 + 0.18 * fresh), 0.23 * lean.y - 0.17 * lean.x, fresh)

## [param canvas] 上的 [param spark] 只对应实际收到的切中位置。晶体沿手势方向前推。
func _draw_spark(canvas: CanvasItem, spark: Spark) -> void:
	var u := (_age - spark.born) / IMPACT_LIFE # 存活比例。
	var a := Fx.gate(u, -0.1, 0.039, 0.32, 1.0) # 前三帧最亮。
	var expand := 1.0 - pow(1.0 - u, 3.0) # 径向冲击。
	var center := spark.origin + spark.direction * 17.0 * expand # 保留切线方向。
	Fx.glow(canvas, center, Vector2.ONE * 137.0, Color(Patrol.BLUE, a * 0.98))
	Fx.stamp(canvas, Patrol.SHEET, 4, center, 38.0 + 54.0 * sin(PI * expand), expand * 1.31, Color(Color.WHITE, a))
	for i: int in 5: # 反光点沿侧向散开。
		var ray := spark.direction.rotated(i * TAU / 5.0 + 0.44) # 不与棒尖重叠。
		var p := center + ray * (22.0 + 49.0 * expand) # 晶体周围的散射。
		Fx.glint(canvas, p, 10.0 * a, Color(Patrol.AMBER if i % 2 else Patrol.SNOW, a), ray.angle())

## [param canvas] 的 [param center] 是技能栏原有指引点。首击前 [param timing] 为假，开始后按 [param fraction] 切灯。
## 倒计时沿用原版 [param cuts] 和 [param capacity] 刻度，最后一段以黄灯提示。
func draw_cue(canvas: CanvasItem, center: Vector2, timing: bool, fraction: float, cuts: int, capacity: int) -> void:
	var lamp := center + Vector2(-36, 0) # 紧靠原有圆环。
	var aspect := (1 if fraction <= 0.24 or cuts <= 2 else 2) if timing else 0 # 只用原生状态判定。
	Patrol.signal_lamp(canvas, lamp, 43, aspect, 1.0)
	if timing:
		super(canvas, center, timing, fraction, cuts, capacity)
		return
	var u := fposmod(_age, 1.52) / 1.52 # 空划时继续提示，不消耗次数。
	var progress := smoothstep(0.10, 0.67, u) # 短挥的起止。
	var from := center + Vector2(-8, 7) # 留开左侧灯。
	var to := center + Vector2(25, -8) # 标记划动方向。
	var tip := from.lerp(to, progress) # 指引棒头。
	canvas.draw_line(from, to, Color(Patrol.COAT, 0.85), 6.0, true)
	canvas.draw_line(from, tip, Patrol.AMBER, 3.3, true)
	Patrol.baton(canvas, tip, 38, -0.14 + 0.42 * progress, Fx.gate(u, 0.0, 0.12, 0.77, 1.0))
