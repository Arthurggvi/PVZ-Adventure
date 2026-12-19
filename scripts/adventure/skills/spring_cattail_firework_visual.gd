## 小璐新增烟花世界演出。火箭、牡丹火轮、垂柳与余烬共用一层有限的实例批次。
extends Node2D

## 装饰面片上限，触地核心层优先写入。
const LIMIT: int = 1680
## 低画质只减少外层余火粒数。
const LOW_PARTS: float = 0.58
## 稳定的金角让粒子在相邻爆点保持疏密分布。
const GOLDEN_ANGLE: float = 2.399963
## 火箭触地后红金花和灰烬持续的战斗秒。
const CRACKER_TAIL: float = 1.42
## 火树银花最后一次真正落地后的战斗秒。
const SHELL_TAIL: float = 1.16
## 面片种类和材质的阈值顺序一致。
enum Mark { BEAM, GLOW, RING, FOIL, SMOKE, BLOOM }

## 共享 GPU 尾焰及花芯材质。
const SPARK: Shader = preload("res://shaders/adventure/spring_cattail_spark.gdshader")
## 内焰和金箔间的暖白过渡。
const WHITE := Color("fff4bd")
## 常规焰冠和铜纸金边。
const GOLD := Color("ffb43c")
## 外层朱红火光。
const RED := Color("f43d31")
## 银花落点比主牡丹更冷、更适合做分段余光。
const SILVER := Color("fff1de")
## 暗红纸影与烟雾用于提亮暖色前景。
const PLUM := Color("8d243c")

## 单个稳定实例池用于所有炮位。
var _mesh: MultiMesh
## 本帧已使用面片数量。
var _used: int = 0
## 当前渲染档位的装饰密度比例。
var _density: float = 1.0
## 同帧实际火箭的纸壳变换。
var _casings: Array[Transform2D] = []

## 初始化固定实例池。空帧不绘制任何粒子。
func _ready() -> void:
	_density = LOW_PARTS if Global.config_service.optional_rendering_disabled else 1.0
	var quad := QuadMesh.new() # 一个单位面片在实例上分别变换方向和宽高。
	quad.size = Vector2.ONE
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_mesh.use_colors = true
	_mesh.use_custom_data = true
	_mesh.mesh = quad
	_mesh.instance_count = LIMIT
	_mesh.visible_instance_count = 0
	_mesh.custom_aabb = AABB(Vector3(-3500, -3500, -1), Vector3(7000, 7000, 2))
	var batch := MultiMeshInstance2D.new() # 和纸壳共用当前战场坐标。
	var material := ShaderMaterial.new() # 所有粒子类型复用同一着色器。
	material.shader = SPARK
	batch.multimesh = _mesh
	batch.material = material
	batch.show_behind_parent = true
	add_child(batch)

## 新一帧只更新实际可见的实例。
func begin_frame() -> void:
	_used = 0
	_casings.clear()

## 提交粒子和纸壳，让放空的炮位及时隐藏。
func end_frame() -> void:
	_mesh.visible_instance_count = _used
	queue_redraw()

## [param center]、[param direction] 和 [param size] 是世界变换；[param tint]、[param alpha]、[param mark] 决定材质。
func stamp(center: Vector2, direction: Vector2, size: Vector2, tint: Color, alpha: float, mark: Mark = Mark.BEAM) -> void:
	if _used >= LIMIT or alpha <= 0.006 or size.x <= 0.0 or size.y <= 0.0:
		return
	_mesh.set_instance_transform_2d(_used, Transform2D(direction.angle(), size, 0.0, center))
	_mesh.set_instance_color(_used, Color(tint, clampf(alpha, 0.0, 1.0)))
	_mesh.set_instance_custom_data(_used, Color(float(mark) / 8.0, 0.0, 0.0, 0.0))
	_used += 1

## [param point] 是真实出膛点，[param progress] 归一化制导、点火与出鞘三段。
func ignite(point: Vector2, progress: float) -> void:
	if progress <= 0.0 or progress >= 1.0:
		return
	var charge: float = sin(progress * PI * 0.5) # 走火的第一层红罩晚于接触的暖白。
	var ground: Vector2 = point + Vector2(-3.0, 16.0) # 点火环平卧在炮脚，不覆盖身后的卡槽。
	stamp(ground, Vector2.RIGHT, Vector2(64, 29) * (0.56 + charge * 0.44), RED, charge * 0.9, Mark.RING)
	stamp(point - Vector2(16, 0), Vector2.RIGHT, Vector2(97, 45), PLUM, charge * 0.76, Mark.GLOW)
	stamp(point - Vector2(12, 0), Vector2.RIGHT, Vector2(57, 30), GOLD, charge)
	stamp(point - Vector2(6, 0), Vector2.UP, Vector2(28, 19), WHITE, charge * charge, Mark.FOIL)
	_casings.append(Transform2D(-0.19 * (1.0 - charge), point))

## [param tip] 取真实弹头，[param direction] 沿实际飞行路线，[param time] 使皮纸和双尾流进出错峰。
func rocket(tip: Vector2, direction: Vector2, time: float) -> void:
	var tangent: Vector2 = direction.normalized() # 双尾流在弹道左右小幅卷起。
	var across: Vector2 = tangent.orthogonal() # 纸壳后方的扭转轴。
	var thrust: float = smoothstep(0.0, 0.07, time) # 出膛前几帧快速展开尾焰。
	stamp(tip - tangent * 52.0, tangent, Vector2(164, 48), PLUM, 0.73 * thrust, Mark.GLOW)
	stamp(tip - tangent * 44.0, tangent, Vector2(188, 39), RED, thrust * 0.94)
	stamp(tip - tangent * 31.0, tangent, Vector2(112, 26), GOLD, thrust)
	stamp(tip - tangent * 22.0, tangent, Vector2(70, 15), WHITE, thrust)
	for side: float in [-1.0, 1.0]: # 双缎带从同一火箭后端分开，保持火箭轮廓清楚。
		for index: int in range(8): # 固定数量的流线片按反向时间采样。
			var lag: float = float(index) / 8.0 # 靠尾部的流线逐渐变暗。
			var rise: float = side * sin(lag * 4.0 + time * 19.0) * 13.0 * lag # 尾部摆幅随距离变宽。
			var p: Vector2 = tip - tangent * (27.0 + lag * 144.0) + across * (side * 8.0 + rise) # 两侧的位置都从同一实际弹头向后计算。
			stamp(p, tangent + across * rise * 0.035, Vector2(32 + 18 * lag, 10.0), GOLD if side > 0 else RED,
					thrust * (1.0 - lag) * 0.86)
			if index % 2 == 1:
				stamp(p - across * side * 5.0, tangent, Vector2(19, 8), WHITE, (1.0 - lag) * thrust * 0.85, Mark.FOIL)
	_casings.append(Transform2D(tangent.angle(), tip))

## [param center] 是碰撞帧的真实位置。[param age] 决定瓣、波光与下落火星；[param seed_value] 固定爆点相位。
func cracker(center: Vector2, age: float, seed_value: int) -> void:
	if age < 0.0 or age >= CRACKER_TAIL:
		return
	var ground: Vector2 = center + Vector2(0, 18.0) # 地面波纹与空中火轮分层。
	var bloom: Vector2 = center + Vector2(0, -32.0) * smoothstep(0.0, 0.24, age) # 热空气抬起开花的位置。
	var energy: float = 1.0 - smoothstep(0.10, 0.76, age) # 第一圈礼花亮面比余烬更快熄灭。
	var flash: float = exp(-age * 11.0) # 短促白芯只存在于实际接触附近。
	var wave: float = 1.0 - exp(-age * 4.8) # 冲击从真实爆点向外递减。
	var width: float = 55.0 + 248.0 * wave # 透视使地表环为椭圆。
	stamp(ground, Vector2.RIGHT, Vector2(width, width * 0.32), RED, energy * 0.82, Mark.RING)
	stamp(ground, Vector2.RIGHT, Vector2(width * 0.75, width * 0.24), GOLD, energy * energy, Mark.RING)
	stamp(ground, Vector2.RIGHT, Vector2(234, 73), PLUM, energy * 0.59, Mark.SMOKE)
	stamp(center, Vector2.RIGHT, Vector2(178, 87), RED, flash * 0.93, Mark.GLOW)
	stamp(center, Vector2.RIGHT, Vector2(147, 31), WHITE, flash, Mark.FOIL)
	stamp(center, Vector2.UP, Vector2(133, 35), GOLD, flash, Mark.GLOW)
	stamp(bloom, Vector2.UP, Vector2(87, 72), WHITE, flash, Mark.GLOW)
	var opening: float = 1.0 - exp(-maxf(0.0, age - 0.035) * 4.9) # 花膜从白芯外层错峰张开。
	var shape: Vector2 = Vector2(90, 69).lerp(Vector2(303, 228), opening) # 花冠在舞台中用横向稍宽的投影。
	var petals: float = smoothstep(0.012, 0.105, age) * (1.0 - smoothstep(0.31, 0.92, age)) # 白芯开始出现后再揭开整圈红瓣。
	stamp(bloom + Vector2(0, -15.0), Vector2.from_angle(0.28 - opening * 0.42), shape, PLUM, petals * 0.89, Mark.BLOOM)
	stamp(bloom + Vector2(0, -18.0), Vector2.from_angle(opening * 0.49), shape * 0.93, RED, petals * 0.97, Mark.BLOOM)
	stamp(bloom + Vector2(0, -18.0), Vector2.from_angle(0.33 - opening * 0.53), shape * 0.71, GOLD, petals, Mark.BLOOM)
	_flower(bloom, age, seed_value, 1.0, false)
	_flower(bloom, age - 0.105, seed_value + 17, 0.64, true)

## [param center] 的双层牡丹由稳定分支生长；[param age]、[param scale_value]、[param seed_value] 和 [param inner] 确定火冠的外形。
func _flower(center: Vector2, age: float, seed_value: int, scale_value: float, inner: bool) -> void:
	if age < 0.0 or age > CRACKER_TAIL:
		return
	var branches: int = 11 if inner else 18 # 里外两层的放射瓣数和密度有区别。
	var fade: float = (1.0 - smoothstep(0.20, 1.30, age)) * smoothstep(-0.03, 0.07, age) # 发亮和淡出的时间由同一爆点计算。
	var seed_angle: float = float(seed_value % 37) * 0.131 # 不同位置的花瓣错开。
	for i: int in range(branches): # 每瓣只用三个轨迹采样与最多两枚金箔。
		var a: float = float(i) * TAU / float(branches) + seed_angle # 内外花瓣在各自等分角度上错开。
		var ray: Vector2 = Vector2.from_angle(a) # 每枝先直射、再向外弯。
		var power: float = scale_value * (282.0 + 94.0 * absf(sin(float(i) * 4.721 + seed_angle))) # 不同瓣的初速度使花冠外轮廓自然。
		var head: Vector2 = _branch_point(center, ray, age, power) # 亮瓣头部的位置。
		var old: Vector2 = _branch_point(center, ray, maxf(0.0, age - 0.14), power) # 后方采样点始终沿同一轨迹。
		var stroke: Vector2 = head - old # 该段角度和长度同时用于亮尾。
		var tone: Color = GOLD if inner or i % 4 == 1 else RED # 外层朱红混金，内层更接近白色。
		stamp(head.lerp(old, 0.36), stroke, Vector2(stroke.length() + 18.0, 14.0 * scale_value), tone, fade)
		stamp(head, stroke, Vector2(25, 13) * scale_value, WHITE, fade * (0.88 if inner else 0.67), Mark.FOIL)
		if i % 2 == 0:
			stamp(old, ray, Vector2(16, 13), GOLD, fade * 0.72, Mark.FOIL)
	var count: int = roundi((26 if inner else 50) * _density) # 装饰预算只压缩零星下落的碎箔。
	for j: int in range(count): # 金角分布避免两重主花相互铺成整齐圆圈。
		var angle: float = float(j) * GOLDEN_ANGLE + seed_angle + 0.33 # 余烬的固定起射角。
		var ray: Vector2 = Vector2.from_angle(angle) # 采样适用于由近及远散开的余烬。
		var force: float = (173.0 + 231.0 * absf(sin(float(j) * 3.05 + seed_angle))) * scale_value # 散星的初速与主瓣分离。
		var point: Vector2 = _branch_point(center, ray, age, force) # 位置由当次爆炸的时间推导。
		var blink: float = (0.56 + 0.44 * sin(age * 46.0 + j * 7.3)) * fade # 金箔在落地前各自呼吸。
		stamp(point, ray, Vector2(10.0 + 7.0 * blink, 6.5), GOLD if j % 4 != 0 else WHITE, blink, Mark.FOIL)

## 从 [param center] 沿 [param ray] 以 [param force] 起射，在 [param age] 秒后叠加空气阻力与下落。
static func _branch_point(center: Vector2, ray: Vector2, age: float, force: float) -> Vector2:
	var drag: float = force * (1.0 - exp(-age * 2.65)) / 2.65 # 放射速度随时间下降。
	return center + ray.rotated(age * 0.36 * signf(ray.x)) * drag * Vector2(1.26, 0.84) + Vector2(0, 111.0 * age * age)

## 从 [param board] 和真实落点 [param center] 读取成立的3×3地块；只把世界投影给演出。
static func footprint(board: BoardRuntime, center: PlantCell) -> Array[Rect2]:
	var rects: Array[Rect2] = [] # 不保存会移动或撤销的地块实体。
	for grid_cell: PlantCell in CharacterSkillTargetQuery.grid_footprint(board, center): # 与伤害使用同一实格查询。
		rects.append(grid_cell.get_global_rect())
	return rects

## 在 [param cells] 的真实范围展开地面光，[param point]、[param age]、[param strength] 控制传播和亮度。
func ground_sparks(cells: Array[Rect2], point: Vector2, age: float, strength: float) -> void:
	var fade: float = 1.0 - smoothstep(0.09, 0.80, age) # 格内余辉比火星先退，让出操作位置。
	for rect: Rect2 in cells: # 每个真实命中格用同一个薄层印痕。
		var at: Vector2 = rect.get_center() + Vector2(0, 14.0) # 印痕贴近地表。
		var travel: float = smoothstep(-0.03, 0.16, age - at.distance_to(point) * 0.00069) # 越远的实格晚几帧显示反光。
		stamp(at, Vector2.RIGHT, rect.size * Vector2(1.12, 0.53), RED, fade * travel * strength * 0.74, Mark.RING)
		stamp(at - Vector2(0, 6.0), Vector2.RIGHT, rect.size * Vector2(0.89, 0.42), GOLD, fade * travel * strength * 0.61, Mark.GLOW)

## 用 [param origin]、[param apex]、[param landing] 在 [param t] 采样实际锁定烟花的曲线。
static func arc(origin: Vector2, apex: Vector2, landing: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t # 无累计误差，末端贴合真实落火中心。
	return origin * u * u + apex * 2.0 * u * t + landing * t * t

## [param time] 的火树主枝从 [param origin] 经 [param apex] 到 [param landing]，由 [param seed_value] 分开纸火流线。
func arc_trail(origin: Vector2, apex: Vector2, landing: Vector2, time: float, seed_value: int) -> void:
	if time < 0.0 or time > 1.0:
		return
	for i: int in range(20): # 保留整条发射弧的近端亮轨。
		var t: float = time - float(i) * 0.022 # 尾光回溯到该采样的轨迹时刻。
		if t < 0.0:
			continue
		var p: Vector2 = arc(origin, apex, landing, t) # 尾部总从既有飞行曲线反向取样。
		var tangent: Vector2 = arc(origin, apex, landing, minf(t + 0.012, 1.0)) - arc(origin, apex, landing, maxf(0.0, t - 0.012)) # 用前后两个近邻位置求曲线切向。
		var alpha: float = 1.0 - float(i) / 20.0 # 远端由暖红到暗金。
		var side: float = sin(float(i * 11 + seed_value % 43)) * float(i) * 1.85 # 少量近端偏移形成第二股亮流。
		stamp(p, tangent, Vector2(57, 19) * (0.59 + alpha * 0.41), RED, alpha * 0.64)
		stamp(p + tangent.normalized().orthogonal() * side, tangent, Vector2(39, 12), GOLD, alpha * 0.91)
		if i % 4 == 0:
			stamp(p, tangent, Vector2(30, 13), SILVER, alpha, Mark.FOIL)
	var point: Vector2 = arc(origin, apex, landing, time) # 与第一段命中使用同一个终点。
	var direction: Vector2 = point - arc(origin, apex, landing, maxf(0.0, time - 0.041)) # 热点与主弹使用同一个方向。
	stamp(point, direction, Vector2(46, 23), SILVER, 1.0)

## 从 [param origin] 经过 [param apex] 至 [param landing] 的主枝上按 [param time] 打开垂柳，[param seed_value] 错开柳枝颜色和相位。
func fire_tree(origin: Vector2, apex: Vector2, landing: Vector2, time: float, seed_value: int) -> void:
	if seed_value % 3 == 2:
		var crown: Vector2 = arc(origin, apex, landing, 0.41) # 少数支点在高处打开大瓣，保持多发时的辨识度。
		var grow: float = smoothstep(0.38, 0.64, time) # 只在弧顶停留时舒展。
		var veil: float = grow * (1.0 - smoothstep(0.68, 1.0, time)) # 远处红光在接地之前收起。
		stamp(crown, Vector2.from_angle(time * 0.42), Vector2(146, 111) * grow, GOLD, veil * 0.72, Mark.BLOOM)
	for i: int in range(roundi(12.0 * _density)): # 一次升空展开有不同长度和时序的有限支枝。
		var birth: float = 0.33 + float(i) * 0.024 # 出芽次序从主枝一路铺开。
		var age: float = time - birth # 各柳枝从自己的出芽时点计时。
		if age <= 0.0 or age >= 0.55:
			continue
		var start: Vector2 = arc(origin, apex, landing, birth) # 同一次真实发射的曲线分出火枝。
		var side: float = -1.0 if i % 2 == 0 else 1.0 # 相邻火枝朝不同侧分开。
		var speed: Vector2 = Vector2(side * (185.0 + absf(sin(float(seed_value + i * 13))) * 270.0), -181.0 + 23.0 * i) # 柳枝的初速错落分层。
		var point: Vector2 = start + speed * age + Vector2(0, 376.0 * age * age) # 分枝由上往下折为银柳。
		var fade: float = smoothstep(0.0, 0.04, age) * (1.0 - smoothstep(0.20, 0.52, age)) # 尖端先升亮，随后像落雨一样消散。
		var tail: Vector2 = speed + Vector2(0, 752.0 * age) # 下坠时拖尾随速度旋转。
		stamp(point - tail * 0.028, tail, Vector2(62, 12), GOLD, fade)
		stamp(point, tail, Vector2(19, 8), SILVER, fade, Mark.FOIL)

## [param center] 是一次已结算的落火，[param age]、[param seed_value]、[param scale_value] 控制银花层，[param first] 保留首爆的主灯。
func shell(center: Vector2, age: float, seed_value: int, scale_value: float, first: bool) -> void:
	if age < 0.0 or age >= SHELL_TAIL:
		return
	var lamp: float = exp(-age * (17.0 if first else 23.0)) # 白色射灯精确起于实伤帧。
	var fade: float = 1.0 - smoothstep(0.19, SHELL_TAIL, age) # 尾光比短促触地闪光更长。
	var span: float = lerpf(23.0, 190.0, 1.0 - exp(-age * 5.8)) * scale_value # 尺寸由实地扩散的阶段决定。
	stamp(center + Vector2(0, 8), Vector2.RIGHT, Vector2(span, span * 0.35), GOLD, fade * 0.93, Mark.RING)
	stamp(center - Vector2(0, 9), Vector2.UP, Vector2(122, 40) * scale_value, RED, lamp * 0.83)
	stamp(center, Vector2.RIGHT, Vector2(113, 67) * scale_value, SILVER, lamp, Mark.GLOW)
	for i: int in range(roundi((24 if first else 12) * _density)): # 较轻的多段银花不会压过首发落地。
		var ray: Vector2 = Vector2.from_angle(float(i) * GOLDEN_ANGLE + float(seed_value % 61) * 0.112) # 同一段落火的每颗花星保持固定方位。
		var speed: float = (142.0 + 141.0 * absf(sin(float(i) * 2.82))) * scale_value # 同次亮点在不同高度退场。
		var p: Vector2 = _branch_point(center, ray, age, speed) # 花屑从真实落点的中心出发。
		stamp(p, ray, Vector2(17 + lamp * 17, 8) * scale_value, SILVER if i % 3 == 0 else GOLD, fade * 0.88,
				Mark.FOIL if i % 2 == 0 else Mark.BEAM)

## 前景画实际飞行用的纸壳，保持金边与主尾焰连续。
func _draw() -> void:
	for pose: Transform2D in _casings: # 左为引线，右为金色锥尖。
		draw_set_transform_matrix(pose)
		draw_colored_polygon(PackedVector2Array([Vector2(-29,-9), Vector2(-7,-9), Vector2(12,0), Vector2(-8,9), Vector2(-30,9)]), Color("731637"))
		draw_colored_polygon(PackedVector2Array([Vector2(-27,-7), Vector2(-8,-7), Vector2(10,0), Vector2(-7,6), Vector2(-27,6)]), Color("f34135"))
		draw_colored_polygon(PackedVector2Array([Vector2(-26,-7), Vector2(-9,-7), Vector2(9,-1), Vector2(-11,0), Vector2(-26,-2)]), Color("ff9768"))
		draw_colored_polygon(PackedVector2Array([Vector2(-9,-7), Vector2(11,0), Vector2(-9,6), Vector2(-5,0)]), GOLD)
		draw_line(Vector2(-23, -7), Vector2(-23, 7), WHITE, 2.2, true)
		draw_line(Vector2(-12, -6), Vector2(-12, 6), GOLD, 1.6, true)
		draw_circle(Vector2(-31, 0), 3.0, WHITE, true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
