## 咖啡厅切入的右侧人物。茶壶决定握点，两条手臂在三维空间屈伸，再投影到公共斜幕上。
extends CanvasGroup

## 与战场共用的杯碟、茶珠和釉光。
const Art := preload("res://scripts/adventure/skills/bubble_cafe/service.gd")
## 各部件只取一次图集区域，动作期间不替换贴图。
const COSTUME := preload("res://assets/adventure/environment_fx/bubble_cafe/waiter.webp")
## 手指和壶柄保持接触，袖子从肩到肘、从肘到腕分别驱动。
const KETTLE := preload("res://assets/adventure/environment_fx/bubble_cafe/pour.webp")
## 头发、眼睛与围裙的局部光影。
const LIGHT := preload("res://shaders/adventure/bubble_cafe/waiter.gdshader")
## 领口是头和肩膀共同的转轴，以下锚点均以各自图集的源像素表示。
const COLLAR := Vector2(1232, 94)
## 茶壶重心，握点与壶嘴相对它作刚体运动。
const CENTER := Vector2(844, 408)
## 出水点在壶嘴开口下沿。
const SPOUT := Vector2(1239, 310) - CENTER
## 开始出水的时刻，单位为公共切入开始后的秒数。
const START := 0.339
## 收腕后的断流时刻，单位为秒。
const STOP := 0.747
## 从壶嘴到杯面的飞行秒数。
const FLIGHT := 0.145
## 取自全身立绘水母上方的单个气泡，保留虹彩边缘。
const BUBBLE := Rect2(985, 135, 60, 64)

## 直接复用该时装随技能加载的纹理，只读取透明背景上的气泡。
var _glass: Texture2D
## 与战场效果保持一致的施放标识。
var _skill_id: StringName
## 当次施放的技能金边颜色。
var _accent: Color
## 自开幕起的实际秒数，所有运动都可由它直接还原。
var _age := 0.0
## 头和领口共用同一盏追光。
var _light := ShaderMaterial.new()
## 远侧扶盖的上臂。
var _far_upper: Sprite2D
## 远侧扶盖的前臂。
var _far_lower: Sprite2D
## 近侧握柄的上臂。
var _near_upper: Sprite2D
## 近侧握柄的前臂。
var _near_lower: Sprite2D
## 胸腰与领口，承担鞠躬时的重心转移。
var _vest: Sprite2D
## 视线稍迟于手腕压下。
var _head: Sprite2D
## 双手与茶壶共享一个刚体变换。
var _pot: Sprite2D
## 独立背光层，避免合成组本身持有绘图命令。
var _back := Node2D.new()
## 腰前的茶浪、杯碟与水流。
var _front := Node2D.new()
## 当前茶杯液面中心，单位为人物局部像素。
var _cup: Vector2

## 从 [param skill] 取得釉色与气泡。按远手、躯干、近手和茶具的遮挡顺序建立关节。
func _init(skill: CharacterSkillDefinition) -> void:
	_skill_id = skill.id
	_accent = skill.cut_in_accent
	_glass = skill.cut_in_portrait
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_light.shader = LIGHT
	add_child(_back)
	_back.draw.connect(_draw_backlight)
	_far_upper = _upper_arm()
	_far_lower = _forearm()
	_far_upper.self_modulate = Color("cfb5ab")
	_far_lower.self_modulate = Color("e6cec1")
	_vest = _part(COSTUME, Rect2(968, 40, 568, 984), COLLAR)
	_vest.material = _light
	_near_upper = _upper_arm()
	_head = _part(COSTUME, Rect2(10, 4, 950, 897), Vector2(484, 801))
	_head.material = _light
	_near_lower = _forearm()
	_pot = _part(KETTLE, Rect2(198, 0, 1093, 630), CENTER)
	add_child(_front)
	_front.draw.connect(_draw_service)

## 取 [param atlas] 的 [param region]，令 [param pivot] 落在局部原点。返回的部件随本次切入一并释放。
func _part(atlas: Texture2D, region: Rect2, pivot: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new() # 裁切滤镜避免缩小时邻近部件串色。
	sprite.texture = atlas
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.region_filter_clip_enabled = true
	sprite.offset = region.position - pivot
	add_child(sprite)
	return sprite

## 上臂以袖山内侧的肩关节为原点。
func _upper_arm() -> Sprite2D:
	return _part(KETTLE, Rect2(32, 632, 725, 386), Vector2(209, 790))

## 前臂以肘关节为原点，袖口延伸至手腕下方。
func _forearm() -> Sprite2D:
	return _part(KETTLE, Rect2(775, 653, 748, 367), Vector2(934, 829))

## 根据 [param elapsed] 秒还原壶的平移、俯仰与前伸。水滴离壶后仍采用各自出发时的姿态。
static func _pour_pose(elapsed: float) -> Transform2D:
	var lift := smoothstep(0.025, 0.255, elapsed) # 先把壶稳稳端起。
	var tip := smoothstep(0.185, 0.477, elapsed) # 左手扶盖，右手提柄压壶嘴。
	var settle := smoothstep(0.465, 0.685, elapsed) # 壶中液体减少，略补一点倾角。
	var recover := smoothstep(0.683, 0.932, elapsed) # 收回至胸前。
	var place := smoothstep(0.772, 1.036, elapsed) # 手腕先回正，重量稍后落下。
	var angle := -0.044 - 0.109 * lift + 0.712 * tip + 0.057 * settle - 0.735 * recover + 0.092 * place # 弧度。
	var at := Vector2(204, 346) + Vector2(-5, -62) * lift + Vector2(46, 44) * tip # 壶底先抬、再向客人递出。
	at += Vector2(2, 9) * settle + Vector2(-48, -47) * recover + Vector2(-4, 46) * place
	return Transform2D(angle, Vector2.ONE * (0.212 + 0.017 * (tip - recover)), 0.0, at)

## 公共斜幕给出 [param elapsed] 秒和 [param area] 画幅，负责整组动画的进退和透明度。
func render_frame(elapsed: float, area: Vector2) -> void:
	_age = elapsed
	scale = Vector2.ONE * (area.y / 530.0)
	var reach := smoothstep(0.123, 0.512, elapsed) - smoothstep(0.716, 1.01, elapsed) # 上身先到位。
	var nod := smoothstep(0.22, 0.567, elapsed) - smoothstep(0.748, 0.994, elapsed) # 眼神再追至杯面。
	var bow := -0.068 + 0.196 * reach # 胸腰绕腰线轻转。
	var neck := Vector2(143, 428) + Vector2(0, -240).rotated(bow) # 重心落在腰线上。
	neck.y += 2.5 * nod - 6.0 * sin(elapsed * 7.4)
	_vest.transform = Transform2D(bow, Vector2.ONE * 0.419, 0.0, neck)
	_head.transform = Transform2D(0.057 + 0.224 * nod - 0.075 * sin(elapsed * 8.0), Vector2.ONE * 0.247, 0.0, neck)
	_light.set_shader_parameter(&"age", elapsed)
	_pot.transform = _pour_pose(elapsed)
	_arm(_near_upper, _near_lower, Vector2(1082, 229), Vector2(244, 354), -1.0)
	_arm(_far_upper, _far_lower, Vector2(1419, 208), Vector2(1227, 196), 1.0)
	_cup = Vector2(394.0 - 12.0 * smoothstep(0.10, 0.38, elapsed), 429.0 - 41.0 * smoothstep(0.892, 1.102, elapsed))
	if _skill_id == &"bubble_dive_supplies":
		var weight := clampf((elapsed - START - FLIGHT) / 0.245, 0.0, 1.0) # 巨锚入水时托碟向下缓冲。
		_cup.y += 12.0 * sin(PI * weight)
	_back.queue_redraw()
	_front.queue_redraw()

## 由 [param shoulder] 和 [param wrist] 两个图集锚点定位 [param upper]、[param lower]。
## [param side] 近臂取 -1，远臂取 1。肘部偏向外下方，手抬到肩前也不会翻转。
func _arm(upper: Sprite2D, lower: Sprite2D, shoulder: Vector2, wrist: Vector2, side: float) -> void:
	var root := _vest.transform * (shoulder - COLLAR) # 肩点随领口前倾。
	var grip := _pot.transform * (wrist - CENTER) # 腕点随壶转动。
	var delta := Vector3(grip.x - root.x, grip.y - root.y, 109.0 + 16.0 * side) # 手始终在肩的前方。
	var axis := delta.normalized() # 肩腕连线。
	var pole := Vector3(side, 1.08, 0.0) # 两肘向外自然下垂。
	var bend := (pole - axis * pole.dot(axis)).normalized() # 肘在垂直于肩腕轴的圆上。
	var along := (delta.length_squared() + 110.0 * 110.0 - 117.0 * 117.0) / (2.0 * delta.length()) # 肩至圆心距离。
	var joint := axis * along + bend * sqrt(maxf(0.0, 110.0 * 110.0 - along * along)) # 固定骨长，纵深由弯肘吸收。
	var elbow := root + Vector2(joint.x, joint.y) # 正交投影只取屏幕平面。
	_sleeve(upper, root, elbow, Vector2(375, 37), 0.236)
	_sleeve(lower, elbow, grip, Vector2(511, 14), 0.220)

## 将 [param part] 的原画骨轴 [param bone] 对齐投影起止点 [param start]、[param end]，保留袖筒厚度 [param width]。
func _sleeve(part: Sprite2D, start: Vector2, end: Vector2, bone: Vector2, width: float) -> void:
	var length_x := sqrt(maxf(1.0, start.distance_squared_to(end) - pow(bone.y * width, 2.0))) # 斜向袖缝的水平投影。
	var angle := (end - start).angle() - atan2(bone.y * width, length_x) # 袖缝倾角也随透视缩短。
	part.transform = Transform2D(angle, Vector2(length_x / bone.x, width), 0.0, start)

## 人物身后的一圈茶室透光。沿用切入幕布的金、薄荷或珊瑚色。
func _draw_backlight() -> void:
	MingLanternArt.glow(_back, _head.position, Vector2(398, 412), Color(_accent, 0.51))
	MingLanternArt.glow(_back, _cup, Vector2(213, 175), Color(_accent, 0.36))
	Art.steam(_back, _cup, _age, 135.0, smoothstep(0.35, 0.63, _age))
	_bubbles(Vector2(24, 420), -1.0, _age - 0.054)
	_bubbles(_cup, 1.0, _age - START - FLIGHT)

## 从 [param origin] 升起一串玻璃海气泡。[param side] 决定绕开人物的方向，[param time] 为距起泡时刻的秒数。
func _bubbles(origin: Vector2, side: float, time: float) -> void:
	for i: int in 5: # 入幕随鱼起泡，落杯再向另一侧升起。
		var t := (time - 0.074 * i) / 0.67 # 单个气泡的上升进度。
		if t <= 0.0 or t >= 1.0:
			continue
		var drift := sin(7.8 * t + i * 2.7) # 错开相邻气泡的左右漂移。
		var pos := origin + Vector2(side * (36.0 + 19.0 * drift) * sin(PI * t), -307.0 * t) # 两侧往上收拢。
		var size := BUBBLE.size * (0.18 + 0.25 * fposmod(i * 0.63, 1.0)) * (0.64 + t) # 纵深变化。
		var alpha := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.72, 0.97, t)) # 破裂前淡出。
		_back.draw_texture_rect_region(_glass, Rect2(pos - size * 0.5, size), BUBBLE, Color(Color.WHITE, alpha))
		Art.glint(_back, pos, 9.0, Art.GLASS, smoothstep(0.61, 0.87, t) * (1.0 - smoothstep(0.87, 1.0, t)))

## 杯面先到位，水线到达杯口后再溅起茶珠，壶身和发饰各自接一次光。
func _draw_service() -> void:
	_draw_swell()
	var show_cup := smoothstep(0.093, 0.268, _age) # 杯碟从下方升起。
	var impact := _age - START - FLIGHT # 从第一滴落杯起计时。
	if _skill_id == &"bubble_dive_supplies" and impact > 0.0:
		# 巨锚的重量先压低杯碟，再震出与场内瓷壶相同的茶冠。
		_front.draw_set_transform(_cup + Vector2(0, 57))
		Art.crown(_front, impact * 1.4, 165.0, 85.0)
		_front.draw_set_transform(Vector2.ZERO)
		Art.glint(_front, _pot.transform * Vector2(-5, -69), 22.0, _accent, 1.0 - smoothstep(0.0, 0.127, absf(impact - 0.12)))
	Art.item(_front, Art.CUP, _cup + Vector2(6, 28 + 54 * (1.0 - show_cup)), 125.0, show_cup)
	_draw_stream()
	if impact > 0.0:
		Art.drops(_front, _cup, Vector2(52, 50), impact, 13)
		Art.glint(_front, _cup, 17.0, _accent, sin(PI * clampf(impact / 0.52, 0.0, 1.0)))
	Art.glint(_front, _pot.transform * Vector2(0, -66), 16.0, Art.HONEY, 1.0 - smoothstep(0.0, 0.142, absf(_age - 0.39)))
	Art.glint(_front, _head.transform * Vector2(-220, -256), 13.0, Art.CREAM, 1.0 - smoothstep(0.0, 0.10, absf(_age - 0.806)))

## 对当前仍在空中的茶水采样。水柱前缘先落下，收壶后尾滴脱离壶嘴继续飞向杯中。
func _draw_stream() -> void:
	var head := clampf((_age - START) / FLIGHT, 0.0, 1.0) # 最早一滴的飞行进度。
	var tail := clampf((_age - STOP) / FLIGHT, 0.0, 1.0) # 最后一滴的飞行进度。
	if head <= tail:
		return
	var line := PackedVector2Array() # 水线沿重力下弯。
	var colors := PackedColorArray() # 流光逐段滑过。
	for i: int in 19: # 沿飞行时间而非弧长采样。
		var u := lerpf(tail, head, float(i) / 18.0) # 这一滴已经飞过的时间占比。
		line.append(_water_at(u))
		colors.append(Art.HONEY.lerp(Color.WHITE, pow(maxf(0.0, sin(u * 13.0 - _age * 35.0)), 3.0)))
	var width := 8.0 * smoothstep(0.0, 0.23, head) * (1.0 - smoothstep(0.0, 1.0, tail)) # 茶流首尾收细。
	if width > 0.5:
		_front.draw_polyline(line, Color("bd4c13"), width, true)
		_front.draw_polyline_colors(line, colors, width * 0.66, true)
		_front.draw_polyline(line, Color("fff8d7bc"), width * 0.18, true)
	if tail > 0.0:
		var bead := line[0] # 断流后水线末端先缩成一颗圆珠。
		_front.draw_circle(bead, width * 0.75, Color("ed831d"), true, -1.0, true)
		_front.draw_circle(bead - Vector2.ONE * width * 0.22, width * 0.32, Art.CREAM, true, -1.0, true)
	Art.glint(_front, line[0], 8.0, Art.HONEY, head * (1.0 - tail))
	Art.glint(_front, line[-1], 10.0, Art.CREAM, 1.0 - tail)

## 由飞行进度 [param u] 回溯离壶时的位置。压腕时茶水继承向下的初速度，壶稳后重力主导。
func _water_at(u: float) -> Vector2:
	var released := _age - u * FLIGHT # 这一滴离壶的秒数。
	var lip := _pour_pose(released) * SPOUT # 不能用当前壶嘴牵动已经离开的水滴。
	var descent := 0.17 + 0.56 * (1.0 - smoothstep(0.34, 0.48, released)) # 初速度贡献的落差比例。
	return Vector2(lerpf(lip.x, _cup.x, u), lerpf(lip.y, _cup.y, lerpf(u * u, u, descent)))

## 腰前的茶冠接住围裙下摆。回响之灯抛出成对的茶匙，明灯与巨锚保留玻璃海的金鱼。
func _draw_swell() -> void:
	var rise := smoothstep(0.0, 0.41, _age) # 先抬浪尖再向两边展开。
	var size := Vector2(295.0 + 64.0 * rise, 122.0 + 17.0 * sin(_age * 7.1)) # 茶浪始终低于握柄的手。
	_front.draw_set_transform(Vector2(149, 474), -0.079)
	_front.draw_texture_rect_region(Art.LIQUID, Rect2(-size * Vector2(0.5, 0.77), size), Art.CROWN)
	_front.draw_set_transform(Vector2.ZERO)
	if _skill_id == &"bubble_pressure_pulse":
		for i: int in 2: # 两把茶匙错开起跳，转向与实战中的灯条一致。
			var u := clampf((_age - 0.213 - 0.123 * i) / 0.63, 0.0, 1.0) # 茶匙飞行进度。
			var at := Vector2(-18.0 + 135.0 * u, 447.0 - (117.0 - i * 35.0) * 4.0 * u * (1.0 - u)) # 越过浪头的弧线。
			_front.draw_set_transform(at, lerpf(-2.48, 1.63, u))
			Art.item(_front, Art.SPOON, Vector2.ZERO, 94.0 - i * 12.0, sin(PI * u))
			Art.glint(_front, Vector2(30, 0), 9.0, _accent, sin(PI * u))
	else:
		var t := clampf((_age - 0.14) / 0.82, 0.0, 1.0) # 鱼尾稍晚于提壶出现。
		var point := Vector2(-10.0 + 148.0 * t, 455.0 - 100.0 * 4.0 * t * (1.0 - t)) # 鱼越过近侧袖口下沿。
		_front.draw_set_transform(point, lerpf(-0.87, 0.64, t))
		Art.item(_front, Art.FISH, Vector2.ZERO, 78.0, smoothstep(0.0, 0.19, t) * (1.0 - smoothstep(0.72, 1.0, t)))
	_front.draw_set_transform(Vector2.ZERO)
	Art.drops(_front, Vector2(136, 462), Vector2(186, 87), _age, 20)
