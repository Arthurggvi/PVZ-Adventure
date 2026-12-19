## 杨桃战斗特效画布。少量短寿命数据代替每次转头、命中和落地生成独立节点。
extends Node2D

## 保留画布原有的 64 段抗锯齿内外缘，无需重复拆分多边形。
const Disc := preload("res://scripts/fx/canvas_disc.gd")
## 合并同一显示帧内多个物理步的落星重绘，仍由本画布更新短效寿命。
const Redraw := preload("res://scripts/adventure/research/transient_visual_redraw.gd")
## 把相邻的着弹、射程余光、贯穿闪光和瞄准拐点按收据次序提交。
const Impacts := preload("res://scripts/adventure/research/starfruit_impact_batch.gd")
## 只限制同一时间的视觉收据，碰撞与伤害无此上限。
const EFFECT_BUDGET: int = Impacts.CAPACITY
## 巨星的有色主面，按六类相邻色形成明显的彩色轮廓。
const PRISM := [Color(1.0, 0.35, 0.26), Color(1, 0.71, 0.19), Color(1, 0.96, 0.41),
	Color(0.32, 0.94, 0.91), Color(0.32, 0.72, 1), Color(0.79, 0.41, 1)]
## 光晕在多种棋盘中保留紫褐暗镶边。
const DARK: Color = Color(0.16, 0.10, 0.30, 0.98)
## 视觉收据的绘制样式。
enum Effect { HIT, TURN, REFRACTION, LAND, EXIT_HIT, EXIT_TERRAIN, EXIT_RANGE }

## 同一帧的一颗正在落下的明星。
class InFlight:
	## 来自可视范围上方的进场锚点。
	var start: Vector2
	## 真实地面落点。
	var foot: Vector2
	## 已经过的归一化飞行进度。
	var t: float

## 一段亮片或冲击圈的短寿命数据。
class Spark:
	## 绘制入口。
	var kind: Effect
	## 画布局部起点。
	var point: Vector2
	## 转向或退场的飞行方向，落星用它存格距。
	var a: Vector2
	## 转向后的朝向，或撞地时的法线。
	var b: Vector2
	## 星弹结束时的星面角度。
	var spin: float
	## 退场头一帧延续的拖尾长度，单位世界像素。
	var trail: float
	## 着弹、贯穿闪光与转向的配色和尾长编号。负数由原画布逐件绘制。
	var paint: int = -1
	## 由弹种决定的颜色。
	var tint: Color
	## 已经过的游戏秒数。
	var age: float = 0.0
	## 效果结束时刻，单位为秒。
	var duration: float

## 随战场释放的重绘提交器；暂停前已经收到的最后一次落星位置也要显示。
var _submit: Redraw
## 转职弹开始飞行时准备，随当前战场的画布回收。
var _impacts: Impacts
## 只在转职齐射首次飞行时预绘一次。没有新增命中与寿命计数。
var _rehearsing := false
## 同一帧的飞行快照，收尾时由运行时清空。
var _falling: Array[InFlight] = []
## 短效只保留必要的画布数据。
var _sparks: Array[Spark] = []
## 只在闪光或坠落仍可见时刷新画布。
var _had_meteors: bool = false
## 五角星的局部轮廓供所有巨星和地面光纹复用。
var _star := PackedVector2Array()
## 地面椭圆与冲击波共用 32 段单位圆，最后一点沿用原来的完整转角。
static var _ring_rays := PackedVector2Array()
## 五道尾光共用的八个历史中心，仅在绘制一颗明星的过程中读写。
var _centers := PackedVector2Array()
## 棱镜的十个顶点在同一个角度旋转一次，深色底面和十个彩面共用。
var _rotated := PackedVector2Array()
## 退场星芒先画羽化光圈再画中心星，三角形拓扑与半径、旋转无关。
var _exit_indices := PackedInt32Array()
## 明星尾光有四种固定粒径以及两圈固定光晕。网格归本局画布持有，普通杨桃不创建。
var _meteor_lights: Array[ArrayMesh] = []
## 仅此战场复用同色星弹的描边、发光和切面，弹体持有自己的旋转角度。
var star_faces: Dictionary[Color, ArrayMesh] = {}
## 仅五种固定配色。每颗流光星与彗星仍按各自的长度和方向发光。
var trails: Dictionary[Color, ArrayMesh] = {}
## 每个巨星复用同一份预分配顶点缓存。
var _transformed := PackedVector2Array()
## 同一星面的三角形绘制缓存。
var _triangle := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
## 十个棱面的色调固定，三点图元直接复用单色数组。
var _facet_colors: Array[PackedColorArray] = []
## 同一物理步复用屏幕变换，离镜头较远的星不申请退场收据。
var _view_frame: int = -1
## 世界点到当前画面的变换。
var _world_to_screen: Transform2D
## 带余光安全边距的视口范围。
var _visible_area: Rect2

## 命中波纹共用四圈顶点方向和三条带的索引，不引用场景或图形资源。
static var _rim_rays := PackedVector2Array()
## 每个环只上传一次几何，索引次序保留实心与两条半透明边缘。
static var _rim_indices := PackedInt32Array()

## [param bullets] 始终只挂载一份杨桃画布。
static func for_bullets(bullets: Node2D) -> Node2D:
	var visual := bullets.get_node_or_null(^"StarFruitVisual") as Node2D # 原生和转职共享同一生命周期。
	if visual == null:
		visual = (load("res://scripts/adventure/research/starfruit_visual.gd") as Script).new()
		visual.name = "StarFruitVisual"
		visual.z_as_relative = false
		visual.z_index = 154
		bullets.add_child(visual)
	return visual

## 初始化静态几何，其他时间只写少量坐标。
func _ready() -> void:
	if not is_instance_valid(_submit):
		_submit = Redraw.new()
		add_child(_submit)
	_facet_colors.clear()
	_star.resize(10)
	_rotated.resize(10)
	_centers.resize(8)
	_transformed.resize(10)
	for vertex: int in range(10): # 外尖与内凹交替。
		_star[vertex] = Vector2.UP.rotated(TAU * vertex / 10.0) * (1.0 if vertex % 2 == 0 else 0.46)
		var tint: Color = PRISM[(vertex / 2 + 1) % PRISM.size()] # 每个尖角两侧一明一暗。
		_facet_colors.append(PackedColorArray([tint.lerp(Color.WHITE, 0.29 if vertex % 2 == 0 else 0.04)]))
	_exit_indices = Disc.copy_disc_indices()
	for corner: int in Geometry2D.triangulate_polygon(_star): # 两圈各含起终点，中心额外占一位。
		_exit_indices.append(Disc.DISC_SEGMENTS * 2 + 3 + corner)
	set_process(false)

## 清除上一物理步的落星记录。
func begin_meteors() -> void:
	_falling.clear()

## [param start] 至 [param foot] 的飞行，当前已经历 [param progress]。
func add_meteor(start: Vector2, foot: Vector2, progress: float) -> void:
	var pose := InFlight.new() # 巨星稀少，命中收据不走此路径。
	pose.start = to_local(start)
	pose.foot = to_local(foot)
	pose.t = progress
	_falling.append(pose)

## 当前步有巨星，或者需要抹去上一帧的巨星时才更新画布。
func end_meteors() -> void:
	if _had_meteors or not _falling.is_empty():
		if is_instance_valid(_submit):
			_submit.request_redraw()
		else:
			queue_redraw()
	_had_meteors = not _falling.is_empty()

## 在 [param origin] 放出 [param tint] 亮片。[param bloom] 为亡语时使用较显眼的扇形碎片。
func add_flash(origin: Vector2, tint: Color, bloom: bool) -> void:
	var spark := _spark(Effect.REFRACTION if bloom else Effect.HIT, origin, tint, 0.36 if bloom else 0.16) # 保留折射光环的独立曲线。
	if spark != null and not bloom and _batch_ready():
		spark.paint = _impacts.paint(tint, 0.0)

## [param origin] 离画面太远时跳过退场，仍在原射程及时回收。
func can_show_exit(origin: Vector2) -> bool:
	if not is_inside_tree() or is_queued_for_deletion():
		return false
	var frame: int = Engine.get_physics_frames() # 批量退场只取一次画面变换。
	if frame != _view_frame:
		var viewport: Viewport = get_viewport() # 适用于原有相机缩放和横移。
		_view_frame = frame
		_world_to_screen = viewport.canvas_transform
		_visible_area = viewport.get_visible_rect().grow(70.0)
	return _visible_area.has_point(_world_to_screen * origin)

## [param origin] 是真实终点。[param heading]、[param normal]、[param spin]、[param tint] 与 [param trail] 只参与余光绘制。
## [param cause] 区分打碎、碰撞回溅和射程耗尽。
func add_projectile_exit(origin: Vector2, heading: Vector2, normal: Vector2, spin: float,
		tint: Color, trail: float, cause: Bullet000NormBase.ExitCause) -> void:
	var style: Effect = Effect.EXIT_HIT # 打碎强调瞬时同色亮心。
	var duration: float = 0.24 # 命中特效短于射程余光。
	match cause:
		Bullet000NormBase.ExitCause.TERRAIN:
			style = Effect.EXIT_TERRAIN
			duration = 0.31
		Bullet000NormBase.ExitCause.RANGE:
			style = Effect.EXIT_RANGE
			duration = 0.25
	var spark: Spark = _spark(style, origin, tint, duration) # 数据加入画布，不延长弹体寿命。
	if spark != null:
		spark.a = heading
		spark.b = normal.normalized() if not normal.is_zero_approx() else -heading
		spark.spin = spin
		spark.trail = trail
		if (style == Effect.EXIT_HIT or style == Effect.EXIT_RANGE) and _batch_ready() and heading.is_normalized() \
				and trail > 0.0 and trail <= Impacts.MAX_TRAIL:
			spark.paint = _impacts.paint(tint, trail)


## 第一轮已出手，等当前帧原生弹体完成绘制后再装配命中特效。
func prepare_impacts() -> void:
	if _impacts == null and not RenderingServer.frame_post_draw.is_connected(_prepare_impacts):
		RenderingServer.frame_post_draw.connect(_prepare_impacts, CONNECT_ONE_SHOT)


## 只接管没有外部材质的当前战场画布。提前撞到敌人的星弹仍能直接绘制。
func _prepare_impacts() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or use_parent_material or material != null:
		return
	if _rim_indices.is_empty():
		_prepare_ripple()
	_impacts = Impacts.new(_star, _exit_indices, _rim_rays, _rim_indices)
	if _impacts.surface.shader == null:
		_impacts = null
		return
	material = _impacts.surface
	_rehearsing = true
	queue_redraw()


## [param origin] 上留下从 [param previous] 到 [param direction] 的短弧提示，颜色为 [param tint]。
func add_turn(origin: Vector2, previous: Vector2, direction: Vector2, tint: Color) -> void:
	if previous.dot(direction) > 0.94 or direction.is_zero_approx():
		return
	var spark: Spark = _spark(Effect.TURN, origin, tint, 0.28) # 短弧保留原方向后自然消失。
	if spark != null:
		spark.a = previous
		spark.b = direction
		if _batch_ready() and previous.is_normalized() and direction.is_normalized():
			spark.paint = _impacts.paint(tint, 0.0)

## 用 [param foot] 和实际格距 [param pitch] 绘制光晕与地面星轮。
func add_meteor_burst(foot: Vector2, pitch: Vector2) -> void:
	var spark: Spark = _spark(Effect.LAND, foot, Color(1.0, 0.32, 0.21), 0.58) # 巨星落地点固定在真实棋格。
	if spark != null:
		spark.a = pitch

## 申请 [param kind] 视觉收据；[param point]、[param tint] 和 [param duration] 不参与伤害计算。
func _spark(kind: Effect, point: Vector2, tint: Color, duration: float) -> Spark:
	if _sparks.size() >= EFFECT_BUDGET:
		if kind != Effect.LAND and kind != Effect.REFRACTION:
			return null
		_sparks.pop_front()
	var spark := Spark.new() # 实际表现只存在于本战场画布，不生成额外节点。
	spark.kind = kind
	spark.point = to_local(point)
	spark.tint = tint
	spark.duration = duration
	_sparks.append(spark)
	set_process(true)
	return spark

## 使用游戏步长 [param delta] 清理到期亮片。
func _process(delta: float) -> void:
	for index: int in range(_sparks.size() - 1, -1, -1): # 倒序删除不会跳过下一条。
		_sparks[index].age += delta
		if _sparks[index].age >= _sparks[index].duration:
			_sparks.remove_at(index)
	queue_redraw()
	set_process(not _sparks.is_empty())

## 依次绘制局部弹道反馈和冲击中心，再覆盖高层明星。
func _draw() -> void:
	var index := 0 # 收据的先后决定透明叠色顺序。
	var group := 0 # 其他效果出现时必须断开绘制段。
	var instanced := _batch_ready() # 外部材质优先。
	while index < _sparks.size():
		var spark := _sparks[index] # 下一条待绘收据。
		if instanced and _can_batch(spark):
			index = _draw_impacts(group, index)
			group += 1
			continue
		index += 1
		match spark.kind:
			Effect.HIT: _draw_hit(spark, false)
			Effect.REFRACTION: _draw_hit(spark, true)
			Effect.TURN: _draw_turn(spark)
			Effect.LAND: _draw_impact(spark)
			Effect.EXIT_HIT, Effect.EXIT_TERRAIN, Effect.EXIT_RANGE: _draw_projectile_exit(spark)
	if _rehearsing:
		_rehearsing = false
		if instanced and group == 0:
			_impacts.prime(self)
			RenderingServer.frame_post_draw.connect(queue_redraw, CONNECT_ONE_SHOT)
	if group > 0:
		_impacts.flush()
	for meteor: InFlight in _falling: # 多株同帧出手时各自保留落点。
		_draw_falling(meteor)


## 仅当本画布仍使用这局准备的材质时才允许提交实例。
func _batch_ready() -> bool:
	return _impacts != null and not use_parent_material and material == _impacts.surface


## 从第 [param first] 条起连续提交第 [param group] 段，返回下一条尚未绘制的下标。
func _draw_impacts(group: int, first: int) -> int:
	var spark := _sparks[first] # 同一轮廓只合并相邻收据，不跨越其他效果。
	var brief := _brief(spark) # 只给两种退场收据使用带有旋转星身的网格。
	var index := first + 1 # 此段的结束位置，不包含该下标。
	while index < _sparks.size() and _brief(_sparks[index]) == brief \
			and _can_batch(_sparks[index]):
		index += 1
	var hits := _impacts.block(group, index - first, first, brief) # 数据编号与实际收据对齐。
	var bounds := Rect2(spark.point, Vector2.ZERO) # 由可见落点计算整段裁剪范围。
	for step: int in range(first, index): # 每颗仍从原有的视觉时钟取样。
		var hit := _sparks[step] # 真实碰撞点和弹道。
		var fade := 1.0 - hit.age / hit.duration # 沿用原动画的消隐进度与旋角曲线。
		bounds = bounds.expand(hit.point)
		if hit.kind == Effect.HIT:
			var spread := lerpf(7.0, 22.0, 1.0 - pow(fade, 2.0)) # 向四周放射四片亮光。
			_impacts.poses[step] = Color(fade, spread, Impacts.CONTACT, hit.paint)
			_impacts.frames[step] = Color(hit.point.x, hit.point.y, 0.0, 0.0)
			continue
		if hit.kind == Effect.TURN:
			_impacts.poses[step] = Color(fade, hit.a.angle(), Impacts.TURN, hit.paint)
			_impacts.frames[step] = Color(hit.point.x, hit.point.y, hit.b.x, hit.b.y)
			continue
		var expires := hit.kind == Effect.EXIT_RANGE # 射程耗尽时星身继续短距离前行。
		var ease := 1.0 - fade * fade # 退场只取原收据中的方向，不再追踪弹体。
		var center := hit.point + hit.a * (13.0 * ease) if expires else hit.point # 与原生画布对齐旋转中心。
		var energy := fade if expires else fade * (fade * fade) # 碰撞的亮心比自然失速时更早熄灭。
		var axis := Vector2.from_angle(hit.spin + ease * (1.25 if expires else 0.47)) # 原星角的精确旋转。
		var paint := -1 - hit.paint if expires else hit.paint # 负编号表示只展开三枚亮片，不画冲击波。
		_impacts.poses[step] = Color(fade, hit.a.angle(), 10.6 * energy if energy > 0.04 else 0.0, paint)
		_impacts.frames[step] = Color(center.x, center.y, axis.x, axis.y)
	_impacts.present(self, hits, bounds)
	return index


## 返回 [param spark] 是否只需要短线和光圈。
static func _brief(spark: Spark) -> bool:
	return spark.kind == Effect.HIT or spark.kind == Effect.TURN


## [param spark] 有对应配色时可共用轮廓。退场时亚像素亮心的宽度补偿仍走原生绘制。
static func _can_batch(spark: Spark) -> bool:
	if spark.paint < 0:
		return false
	if _brief(spark):
		return true
	var fade := 1.0 - spark.age / spark.duration # 与动态画布的光晕半径使用相同阈值。
	var energy := fade if spark.kind == Effect.EXIT_RANGE else fade * (fade * fade) # 低于四个百分点时只保留碎片与冲击圈。
	return energy <= 0.04 or 10.6 * energy * 1.81 >= Disc.DISC_FEATHER * 0.25 + 0.5


## [param spark] 的弹身先继承飞行姿态，尾巴在真实终点收拢，碰撞碎片才在短程内分散。
func _draw_projectile_exit(spark: Spark) -> void:
	var t: float = spark.age / spark.duration # 归一化寿命。
	var fade: float = 1.0 - t # 亮片渐熄，尾端更早透明。
	var ease: float = 1.0 - fade * fade # 碎片先快后慢。
	var point: Vector2 = spark.point # 命中点不附着在随后还会行走的目标身上。
	var ray: Vector2 = spark.a # 世界弹道。
	var wall: bool = spark.kind == Effect.EXIT_TERRAIN # 只有撞地的光沿表面向外回弹。
	var expires: bool = spark.kind == Effect.EXIT_RANGE # 自然失速时星身更完整。
	var drift: Vector2 = spark.b * (3.5 + 21.0 * ease) if wall else ray * (13.0 * ease if expires else 0.0) # 余光的位移远短于弹道。
	var center: Vector2 = point + drift # 碎开前的星身中心。
	var tail_back: Vector2 = point - ray * (spark.trail * fade * fade) # 沿原弹道收紧。
	draw_line(tail_back, center, Color(spark.tint, 0.31 * fade), 4.5 * fade, true)
	draw_line(tail_back.lerp(center, 0.43), center, Color(spark.tint.lerp(Color.WHITE, 0.42), 0.78 * fade), 2.0 * fade, true)
	var core: float = fade * (1.0 if expires else fade * fade) # 着弹时星身迅速压碎。
	_draw_exit_core(center, spark.spin + ease * (1.25 if expires else 0.47), core, spark.tint)
	var shatter: Vector2 = spark.b if wall else ray # 墙面法线保证扇形碎片不会穿进表面。
	var spread: float = 1.27 if wall or not expires else 0.91 # 自然消散只有细小余光。
	var count: int = 3 if expires else 7 # 碰撞有清晰的多层碎片。
	var span: float = 16.0 if expires else (46.0 if wall else 36.0) # 各退场的视觉尺度。
	for index: int in range(count): # 固定少量几何，无独立粒子对象。
		var slot: float = float(index) / float(count - 1) # 均匀展开扇形。
		var fragment: Vector2 = shatter.rotated(lerpf(-spread, spread, slot)) # 朝外施放。
		var travel: float = span * ease * (0.62 + float(index % 3) * 0.19) # 冷暖亮片错落。
		var tip: Vector2 = center + fragment * (5.0 + travel) # 亮端沿碎片自己的方向伸展开。
		draw_line(tip - fragment * minf(travel + 2.0, (10.0 + 4.0 * slot) * fade), tip,
			Color(spark.tint.lerp(Color.WHITE, 0.22 + 0.16 * float(index % 3)), fade * 0.9), (2.4 + 1.4 * slot) * fade, true)
	if not expires:
		_draw_ripple(point, 6.0 + 15.0 * ease, Color(spark.tint, 0.42 * fade), 1.8 * fade)

## 在 [param center] 绘制延续 [param rotation] 朝向、随 [param energy] 收缩的 [param tint] 星身。
func _draw_exit_core(center: Vector2, rotation: float, energy: float, tint: Color) -> void:
	if energy <= 0.04:
		return
	var radius: float = 10.6 * energy # 与飞行时的星形主体同尺度。
	var halo := radius * 1.81 # 光圈半径保留原画布像素尺度。
	var glow := Color(tint, 0.27 * energy) # 光圈先于实心星面混合。
	var face := Color(tint.lerp(Color.WHITE, 0.59), 0.9 * energy) # 收缩末端同步消隐。
	for index: int in _star.size(): # 复用落星画布的十顶点缓存。
		_transformed[index] = center + _star[index].rotated(rotation) * radius
	if halo < Disc.DISC_FEATHER * 0.25 + 0.5:
		# 亚像素圆仍使用引擎的小半径补偿。
		Disc.draw_disc(self, center, halo, glow)
		draw_colored_polygon(_transformed, face)
		return
	var vertices := Disc.disc_vertices(center, halo) # 一次提交相邻的光圈与星面。
	vertices.append_array(_transformed)
	var colors := Disc.disc_colors(glow) # 外缘渐隐只作用于光圈。
	for vertex: int in _star.size(): # 实心星面十点同色。
		colors.append(face)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _exit_indices, vertices, colors)

## 绘制 [param spark] 的一次着弹，亡语 [param bloom] 通过更多金色棱片区分。
func _draw_hit(spark: Spark, bloom: bool) -> void:
	var t: float = spark.age / spark.duration # 渐隐进度。
	var spread: float = lerpf(7.0, 59.0 if bloom else 22.0, 1.0 - pow(1.0 - t, 2.0)) # 金色亡语范围更明显。
	var radius: float = 1.0 - t # 亮片渐灭。
	var count: int = 10 if bloom else 4 # 一般命中保持每次产生的几何很少。
	for shard: int in range(count): # 每片位于径向拉长的轨迹。
		var ray: Vector2 = Vector2.UP.rotated(TAU * shard / count + 0.22) # 避免四个正轴上出现机械对齐。
		draw_line(spark.point + ray * (spread * 0.53), spark.point + ray * spread, Color(spark.tint, radius), 2.1, true)
	Disc.draw_disc(self, spark.point, 5.0 + spread * 0.47, Color(spark.tint, radius * 0.22))
	if bloom:
		_ellipse(spark.point, Vector2(spread * 1.18, spread * 0.76), Color(spark.tint, radius * 0.65), 1.8)

## 绘制 [param spark] 处一小段与真实换向一致的弧尾。
func _draw_turn(spark: Spark) -> void:
	var fade: float = 1.0 - spark.age / spark.duration # 最初清晰，随后留给移动中的星弹。
	var before: Vector2 = spark.point - spark.a * 33.0 # 背向入射，铺开轮廓。
	var after: Vector2 = spark.point + spark.b * 29.0 # 出射短线与锁定方向一致。
	var previous: Vector2 = before # 二次曲线逐段连线以避免分配数组。
	for index: int in range(1, 7): # 六小段足够平滑。
		var t: float = float(index) / 6.0 # 曲线采样。
		var next: Vector2 = before.lerp(spark.point, t).lerp(spark.point.lerp(after, t), t) # 通过真实转向点附近。
		draw_line(previous, next, Color(spark.tint, fade * 0.58), 2.3, true)
		previous = next
	Disc.draw_disc(self, spark.point, 4.0, Color(spark.tint.lerp(Color.WHITE, 0.68), fade * 0.84))

## [param meteor] 的星身加速落下，彩色彗尾沿同一条轨迹逐渐变窄。
func _draw_falling(meteor: InFlight) -> void:
	if _meteor_lights.is_empty():
		for index: int in range(2, 9, 2): # 每隔一个尾迹采样点有一颗定半径星屑。
			_meteor_lights.append(Disc.light_mesh(2.1 + float(index) / 9.0 * 1.5))
		_meteor_lights.append(Disc.light_mesh(83.0))
		_meteor_lights.append(Disc.light_mesh(64.0))
	var t: float = meteor.t # 预警从离开天空以前开始。
	var foot: Vector2 = meteor.foot # 脚点保留原板格位置。
	var slope: Vector2 = _fall_point(meteor, t) # 当前星身中心。
	var aura: float = 0.48 + t * 0.44 # 越接近越亮。
	var timing: float = 0.82 + 0.13 * sin(t * 31.0) # 地面预警在坑心压缩。
	_ellipse(foot, Vector2(70, 35) * timing, Color(1.0, 0.83, 0.46, aura), 2.9)
	_ellipse(foot, Vector2(50, 23), Color(1.0, 0.46, 0.46, aura * 0.67), 1.7)
	draw_line(foot + Vector2(-15, 0), foot + Vector2(15, 0), Color(1, 0.94, 0.63, aura), 1.4, true)
	draw_line(foot + Vector2(0, -8), foot + Vector2(0, 8), Color(1, 0.94, 0.63, aura), 1.4, true)
	var axis: Vector2 = (slope - _fall_point(meteor, maxf(0.0, t - 0.045))).normalized() # 姿态指向加速下落的方向。
	var side: Vector2 = axis.orthogonal() # 三束主要尾流并排穿过画面。
	for sample: int in range(8): # 各条尾光只在横向偏移和颜色上不同。
		var offset := float(sample + 1) / 9.0 # 对应原本第 1 到第 8 个采样位置。
		_centers[sample] = _fall_point(meteor, maxf(0.0, t - offset * 0.52))
	for lane: int in range(-2, 3): # 同一条运动曲线使用各自的彩色宽度轮廓。
		var previous: Vector2 = slope + side * lane * 13.0 # 拖尾根部宽于顶端。
		var hue: Color = PRISM[lane + 2] # 色谱错开。
		for step: int in range(1, 9): # 时间长度自适应加速，显示真实曾经过的轨迹。
			var fade: float = float(step) / 9.0 # 越远越窄。
			var point: Vector2 = _centers[step - 1] + side * (lane * (13.0 + fade * 13.0)) # 扩散的彩带。
			draw_line(previous, point, Color(hue, 0.55 * (1.0 - fade)), (1.0 - fade) * 18.0 + 1.0, true)
			if step % 2 == 0:
				var center := point + side * sin(step * 7.8 + lane) * 12.0 # 只移动星屑，保留五道尾迹的原始重叠次序。
				draw_mesh(_meteor_lights[step / 2 - 1], null, Transform2D(0.0, center), Color(hue, 0.86 - fade * 0.54))
			previous = point
	var placement := Transform2D(0.0, slope) # 两圈光晕随同一颗星移动，羽化宽度不随半径缩放。
	draw_mesh(_meteor_lights[4], null, placement, Color(0.93, 0.53, 1.0, 0.11))
	draw_mesh(_meteor_lights[5], null, placement, Color(1, 0.70, 0.38, 0.25))
	_draw_prism(slope, 48.0 + t * 17.0, -0.6 + t * 2.6)

## [param meteor] 的 [param t] 归一化时刻，最后几十像素明显加速。
static func _fall_point(meteor: InFlight, t: float) -> Vector2:
	var end: Vector2 = meteor.foot + Vector2(0, -34) # 星尖先接地，红星从星身附近爆开。
	return Vector2(lerpf(meteor.start.x, end.x, t * (2.0 - t)), lerpf(meteor.start.y, end.y, t * t * (1.26 - 0.26 * t)))

## 为 [param center] 处、大小为 [param radius] 的星星绘制 [param angle] 朝向的六色切面。
func _draw_prism(center: Vector2, radius: float, angle: float) -> void:
	for index: int in range(10): # 外侧暗镶边作为巨星整体剪影。
		_rotated[index] = _star[index].rotated(angle)
		_transformed[index] = center + _rotated[index] * (radius + 5.5)
	draw_colored_polygon(_transformed, DARK)
	for index: int in range(10): # 同一星的三角面轮换颜色与亮度。
		_triangle[0] = center - Vector2(1, 4)
		_triangle[1] = center + _rotated[index] * radius
		_triangle[2] = center + _rotated[(index + 1) % 10] * radius
		draw_primitive(_triangle, _facet_colors[index], PackedVector2Array())
		draw_line(_triangle[1], _triangle[2], Color(1, 0.96, 0.75, 0.92), 2.0, true)
	Disc.draw_disc(self, center - Vector2(1, 4), radius * 0.11, Color(1, 0.98, 0.86, 0.95))

## 绘制 [param spark] 的短闪、两道扩张冲击波和地面的余辉。
func _draw_impact(spark: Spark) -> void:
	var t: float = spark.age / spark.duration # 只在开头几帧显示最强闪光。
	var power: float = 1.0 - t # 余波渐消。
	var point: Vector2 = spark.point # 真实格内的脚点。
	var reach: float = 0.44 + 1.18 * (1.0 - pow(power, 2.5)) # 最后的余辉越出落点，伤害仍按格结算。
	var pitch: Vector2 = spark.a # 地面冲击纹与真实格宽、行高相关。
	_ellipse(point, Vector2(pitch.x * 0.78, pitch.y * 0.46) * reach, Color(1.0, 0.37, 0.23, power * 0.89), 6.0 * power + 1.0)
	_ellipse(point, Vector2(pitch.x * 0.58, pitch.y * 0.21) * reach, Color(1.0, 0.89, 0.50, power), 2.6)
	Disc.draw_disc(self, point - Vector2(0, 15), 25.0 + 77.0 * t, Color(1.0, 0.6, 0.21, power * 0.24))
	if t < 0.23:
		var flash: float = 1.0 - t / 0.23 # 短促亮心与瞬时冲击。
		Disc.draw_disc(self, point - Vector2(0, 23), 61.0 * flash + 8.0, Color(1.0, 0.92, 0.73, flash * 0.93))
		draw_line(point - Vector2(0, 91 + 218 * flash), point, Color(1.0, 0.78, 0.51, flash * 0.47), 13.0 * flash + 2.0, true)
	for shard: int in range(16): # 比径向红星更短的光屑衬托由内到外的冲击。
		var angle: float = TAU * shard / 16.0 # 各片在地面平面上发散。
		var ray: Vector2 = Vector2(cos(angle), sin(angle) * 0.45) # 椭圆透视。
		var end: Vector2 = point + ray * ((48.0 + (shard % 4) * 11.5) * reach) - Vector2(0, sin(t * PI) * 36.0) # 获得小段上抛弧线。
		draw_line(end - ray * (15.0 + power * 20.0), end, Color(PRISM[shard % PRISM.size()], power), 1.2 + power * 3.3, true)

## 绘制 [param center]、[param radii] 的地面椭圆，使用 [param tint] 和 [param width]。
func _ellipse(center: Vector2, radii: Vector2, tint: Color, width: float) -> void:
	if _ring_rays.is_empty():
		for sample: int in range(33): # 保留末段闭合点的原始浮点计算。
			_ring_rays.append(Vector2.RIGHT.rotated(TAU * sample / 32.0))
	var points: PackedVector2Array = Transform2D(Vector2(radii.x, 0), Vector2(0, radii.y), center) * _ring_rays # 缩放到本次椭圆再平移。
	draw_polyline(points, tint, width, true)

## 击中后的细圆环沿用原画布 64 段闭合折线的三个色带。中心线的斜接系数只由正多边形半角决定。
## [param point] 为弹道终点，[param radius] 为圆心到中心线的距离，[param ink] 含衰减透明度。
## [param width] 只接受退场细线（0 到 1.8 像素），其他宽度保留引擎自己的补偿分段。
func _draw_ripple(point: Vector2, radius: float, ink: Color, width: float) -> void:
	if _rim_indices.is_empty():
		_prepare_ripple()
	var half_core := width * .25 / cos(PI / Disc.DISC_SEGMENTS) # 抗锯齿后实心带的半宽。
	var margin := half_core * (1. + 2. * Disc.DISC_FEATHER) # 细线的两侧羽化宽度与半宽成正比。
	var vertices := _rim(point, radius + half_core) # 两条实心边之后才是透明边。
	vertices.append_array(_rim(point, radius - half_core))
	vertices.append_array(_rim(point, radius + margin))
	vertices.append_array(_rim(point, radius - margin))
	var colors := PackedColorArray() # 所有带共用两列实心顶点，保持命中碎片之上的混合顺序。
	colors.resize(Disc.DISC_SEGMENTS * 2)
	colors.fill(ink)
	var transparent := PackedColorArray() # 羽化只衰减透明度。
	transparent.resize(Disc.DISC_SEGMENTS * 2)
	transparent.fill(Color(ink, 0.))
	colors.append_array(transparent)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _rim_indices, vertices, colors)


## 仅第一次击中建立闭环拓扑。每圈末端与首端共享位置，不生成端帽。
static func _prepare_ripple() -> void:
	_rim_rays = Disc.ring_rays()
	for pair: Vector2i in [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3)]: # 依次为实心、外缘和内缘。
		for i: int in Disc.DISC_SEGMENTS: # 闭合相邻的两圈顶点。
			var next := (i + 1) % Disc.DISC_SEGMENTS # 最后一段接回起点。
			var a := pair.x * Disc.DISC_SEGMENTS # 第一圈的顶点偏移。
			var b := pair.y * Disc.DISC_SEGMENTS # 第二圈的顶点偏移。
			_rim_indices.append_array(PackedInt32Array([a+i, b+i, a+next, a+next, b+i, b+next]))


## 返回 [param center] 周围半径为 [param radius] 的闭环顶点，整列坐标在引擎中变换。
static func _rim(center: Vector2, radius: float) -> PackedVector2Array:
	return Transform2D(Vector2(radius, 0), Vector2(0, radius), center) * _rim_rays
