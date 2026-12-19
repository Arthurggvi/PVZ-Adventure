## 火树银花的世界演出：同一发升空礼花舒展为垂柳，再沿各段真实结算时刻落下银金火束。
extends Node2D

## 丝带和粒子共用 UV 材质，一帧只提交一批透明几何。
const WILLOW: Shader = preload("res://shaders/adventure/spring_cattail_willow.gdshader")
## 最后一次真实触地后保留的余烬，单位为战斗秒。
const SHELL_TAIL: float = 1.16
## 每条连续轨迹的横截面数；相邻截面共享顶点和透明度。
const SECTIONS: int = 12
## 满级同时落火时的顶点硬上限，不使用独立的粒子节点。
const VERTEX_LIMIT: int = 3600
## 主火芯由首发出膛到开冠使用的原飞行比例。
const ASCENT_SHARE: float = 0.46
## 中线的暖金、暗铜和启燃的晚霞红。
const GOLD := Color("ffc263")
## 尾部的熟铜过渡色。
const BRASS := Color("d87935")
## 点火短暂出现的红光。
const VERMILION := Color("fb4c35")
## 亮金弧与中央白芯之间的浅香槟金。
const CHAMPAGNE := Color("ffe5ac")
## 银柳冷白亮点的投影色。
const SILVER := Color("dcecff")
## 中央弹芯的乳白色。
const PEARL_WHITE := Color("fff5d7")
## 燃尽之后偏红的暗金余烬。
const EMBER := Color("ee8845")
## 炮口外圈烟的偏蓝岩灰。
const COOL_SMOKE := Color("4e4052")
## 火冠下方很薄的暖灰空气。
const ASH_SMOKE := Color("685463")

## UV 按材质种类分带；编号与着色器中的阈值一致。
enum Shape { RIBBON, PEARL, GLOW, SMOKE }

## 一根起初射向外侧、随后受阻力和重力下垂的柳枝。
class Branch:
	## 初速度，单位为逻辑像素每战斗秒。
	var velocity: Vector2
	## 各枝比开冠闪光晚到的战斗秒。
	var delay: float
	## 向下的加速度，单位为逻辑像素每战斗秒平方。
	var gravity: float
	## 没有气流时的燃尽时刻，单位为战斗秒。
	var lifetime: float
	## 相互错开的颤光相位。
	var phase: float
	## 银头与金头交错，保留整片树冠的暖金剪影。
	var is_silver: bool

## 出膛到开冠的战斗秒，由施放时间轴的原飞行时长派生。
var _opening_time: float
## 稳定的画内左下角炮口。
var _base: Vector2
## 支持不同棋盘尺寸的演出比例。
var _scale: float
## 火树中央的开花点，只在施放开始时取一次镜头构图。
var _crown: Vector2
## 主弹连续三次曲线的两个控制点。
var _lift_control_a: Vector2
## 靠近开冠点的控制点保持主弹斜向上升。
var _lift_control_b: Vector2
## 正常档多保留柳枝间装饰微粒，低画质保留主轮廓和所有实际落点。
var _low_detail: bool = false
## 从左往右的主枝，装饰随机数只在创建时采样一次。
var _branches: Array[Branch] = []
## 单条曲线的轨迹采样缓冲，顺序从最暗的旧轨到新亮点。
var _sections := PackedVector2Array()
## 本帧累加的世界坐标。
var _points := PackedVector2Array()
## 与世界坐标对应的渐变色和光强。
var _colors := PackedColorArray()
## 与世界坐标对应的横截面或面片采样坐标。
var _uvs := PackedVector2Array()
## 按构图次序提交透明三角形的索引。
var _indices := PackedInt32Array()
## 受击格的最近闪光时刻；重叠的火雨在同一个实际格只留一份微光。
var _lit_cells: Dictionary[Rect2, float] = {}

## 按 [param board] 的实际棋盘和 [param view] 的世界取景冻结本次构图；[param ascent] 保持原结算时长。
func configure(board: Rect2, view: Rect2, ascent: float) -> void:
	_scale = clampf(board.size.x / 735.0, 0.70, 1.24)
	_opening_time = ascent * ASCENT_SHARE
	_base = Vector2(maxf(board.position.x - 22.0, view.position.x + 31.0),
			clampf(board.end.y - 5.0, view.position.y + 70.0, view.end.y - 27.0))
	_crown = Vector2(clampf(board.position.x + board.size.x * 0.57, view.position.x + view.size.x * 0.46,
			view.position.x + view.size.x * 0.71),
			clampf(board.position.y + 35.0, view.position.y + view.size.y * 0.19, view.position.y + view.size.y * 0.28))
	var lift: Vector2 = _crown - _base # 由下往上收窄的主干始终扎在画内炮口。
	_lift_control_a = _base + lift * Vector2(0.105, 0.53)
	_lift_control_b = _crown - lift * Vector2(0.41, 0.125)
	_low_detail = Global.config_service.optional_rendering_disabled
	var branch_count: int = 17 if _low_detail else 23 # 正常与低画质共用开冠剪影和落火路径。
	var random := RandomNumberGenerator.new() # 装饰的变化与实际战斗随机数无关。
	random.seed = 1888533
	_branches.clear()
	for index: int in range(branch_count): # 各枝横向连续分布，长度与弯垂时间不对称。
		var branch := Branch.new() # 单根丝束的稳定弹道和燃料类型。
		var spread: float = (float(index) + random.randf_range(0.08, 0.92)) * 2.0 / branch_count - 1.0 # 左负右正。
		branch.velocity = Vector2(signf(spread) * pow(absf(spread), 0.87) * random.randf_range(530.0, 696.0),
				-random.randf_range(65.0, 113.0) - 28.0 * (1.0 - absf(spread))) * _scale
		branch.delay = random.randf_range(0.0, 0.095)
		branch.gravity = random.randf_range(335.0, 492.0) * _scale
		branch.lifetime = random.randf_range(0.86, 1.15)
		branch.phase = random.randf_range(0.0, TAU)
		branch.is_silver = index % 5 == 1 or index % 5 == 4
		_branches.append(branch)

## 只在本次施放分配采样缓冲和材质。
func _ready() -> void:
	_sections.resize(SECTIONS)
	var medium := ShaderMaterial.new() # 只给这个节点染色，不修改共享爆竹材质。
	medium.shader = WILLOW
	material = medium

## 清除上一帧并在 [param since_launch] 战斗秒更新炮口、升空主丝和共享垂柳。
func begin_frame(since_launch: float) -> void:
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_indices.clear()
	_lit_cells.clear()
	_draw_ignition(since_launch)
	_draw_lift(since_launch)
	_draw_crown(since_launch - _opening_time)

## [param age] 为首发前后的战斗秒；朱红热光从铜色炮口先亮，烟团错开浮起。
func _draw_ignition(age: float) -> void:
	if age < -0.10 or age >= 0.69:
		return
	var puff_count: int = 6 if _low_detail else 9 # 低画质减少外圈烟片。
	for index: int in range(puff_count): # 随炮口烟流先冒出深灰、再露火光。
		var air: float = age + 0.030 - 0.018 * index # 烟羽从点火附近逐片生成。
		if air <= 0.0:
			continue
		var phase: float = _sample(591, index) # 决定左右卷开的位置和宽度。
		var smoke: Vector2 = _base + Vector2((phase - 0.53) * (32.0 + air * 87.0) - air * 22.0,
				4.0 - air * (57.0 + _sample(593, index) * 54.0)) * _scale # 旧烟抬高并散开。
		var size: Vector2 = Vector2(23.0 + air * 115.0, 18.0 + air * 71.0) * _scale # 真实像素轮廓随空气膨胀。
		var opacity: float = 0.45 * smoothstep(0.0, 0.11, air) * (1.0 - smoothstep(0.17, 0.61, air)) # 烟羽孔隙仍露出场景。
		_sprite(smoke, Vector2(1.0, (phase - 0.5) * 0.88), size, COOL_SMOKE.lerp(ASH_SMOKE, phase), opacity, Shape.SMOKE)
	var flare: float = smoothstep(-0.098, -0.005, age) * (1.0 - smoothstep(0.043, 0.215, age)) # 炮口火焰先于第一支主尾升温。
	var axis := Vector2(0.22, -1.0) # 舞台左下朝内侧出膛。
	_sprite(_base + Vector2(0, 6) * _scale, Vector2.RIGHT, Vector2(91, 27) * _scale, VERMILION, flare * 0.83, Shape.GLOW)
	_sprite(_base + Vector2(4, -16) * _scale, axis, Vector2(76, 46) * _scale, BRASS, flare * 0.96, Shape.GLOW)
	_sprite(_base + Vector2(3, -9) * _scale, axis, Vector2(38, 17) * _scale, CHAMPAGNE, flare, Shape.PEARL)

## 在实际各发的 [param age] 错峰时刻放出少量炮口星屑；[param seed_value] 只决定视觉散射。
func launch_embers(age: float, seed_value: int) -> void:
	if age < 0.0 or age >= 0.26:
		return
	var opacity: float = (1.0 - smoothstep(0.075, 0.26, age)) * smoothstep(-0.012, 0.019, age) # 短促出膛亮屑。
	for index: int in range(3): # 后续装药各有几粒火屑，共用同一个炮口。
		var variation: float = _sample(seed_value, index) # 散射速度在每发内部错开。
		var velocity: Vector2 = Vector2(lerpf(-104.0, 172.0, variation), lerpf(-228.0, -115.0, _sample(seed_value + 99, index))) # 每粒有不同的出膛方向。
		var point: Vector2 = _base + velocity * age * _scale + Vector2(0, 176.0 * age * age) * _scale # 年龄较大的粒子开始回落。
		_sprite(point, velocity, Vector2(11, 5) * _scale, GOLD if index != 1 else VERMILION, opacity * 0.83, Shape.PEARL)

## [param age] 计自第一发出膛；主弹用解析曲线保留一条不断开的热丝。
func _draw_lift(age: float) -> void:
	if age < 0.0 or age >= _opening_time + 0.245:
		return
	var head: float = clampf(age / _opening_time, 0.0, 1.0) # 正好在开冠帧到达共享火树的树心。
	var after: float = maxf(0.0, age - _opening_time) # 开冠只在原曲线上留下少量往后消散的热迹。
	var tail: float = maxf(0.0, head - 0.37 + 1.37 * after) # 尾部先在地面脱离，开冠后向上收束。
	var opacity: float = smoothstep(-0.016, 0.045, age) * (1.0 - smoothstep(0.020, 0.245, after)) # 连续热迹退尽。
	for index: int in range(SECTIONS): # 轨迹根据时间重采样，低帧率也不会形成短线空隙。
		var step: float = lerpf(tail, head, float(index) / (SECTIONS - 1)) # 历史尾端至当帧星芯的解析样本。
		_sections[index] = _base.bezier_interpolate(_lift_control_a, _lift_control_b, _crown, step)
	_ribbon(4.0 * _scale, 35.0 * _scale, VERMILION, GOLD, opacity * 0.34) # 低色暗红外焰与亮芯同行。
	_ribbon(3.0 * _scale, 21.0 * _scale, BRASS.lerp(VERMILION, 0.46), CHAMPAGNE, opacity)
	var direction: Vector2 = _sections[SECTIONS - 1] - _sections[SECTIONS - 2] # 星芯以两截面间切线为长轴。
	var tip: Vector2 = _sections[SECTIONS - 1] # 金白双层和带状轨迹严格共用同一端点。
	_sprite(tip, direction, Vector2(65, 36) * _scale, GOLD, opacity * 0.78, Shape.GLOW)
	_sprite(tip, direction, Vector2(26, 14) * _scale, PEARL_WHITE, opacity, Shape.PEARL)

## [param age] 计自开冠帧。枝条由短促的金白核心射出，银珠随阻力和重力留在下弯的丝上。
func _draw_crown(age: float) -> void:
	if age < 0.0 or age > 1.25:
		return
	var pop: float = 1.0 - smoothstep(0.041, 0.27, age) # 第一拍的白芯，随后逐步将亮度交给细柳。
	var halo: float = smoothstep(0.0, 0.095, age) * (1.0 - smoothstep(0.32, 0.71, age)) # 暖光从冠心向薄烟内扩展。
	var smoke: float = smoothstep(0.044, 0.18, age) * (1.0 - smoothstep(0.38, 0.88, age)) # 日间背景用一层低透明的空气透亮。
	_sprite(_crown + Vector2(-12, -13) * _scale, Vector2(1, -0.23), Vector2(112, 53) * _scale, ASH_SMOKE, smoke * 0.41, Shape.SMOKE)
	_sprite(_crown + Vector2(23, -16) * _scale, Vector2(1, 0.26), Vector2(99, 45) * _scale, COOL_SMOKE, smoke * 0.35, Shape.SMOKE)
	_sprite(_crown + Vector2(0.0, 18.0) * _scale, Vector2(1.0, 0.21), Vector2(288, 129) * _scale, COOL_SMOKE, smoke * 0.51, Shape.SMOKE)
	_sprite(_crown + Vector2(0.0, 9.0) * _scale, Vector2.RIGHT, Vector2(196, 104) * _scale, GOLD, halo * 0.63, Shape.GLOW)
	_sprite(_crown, Vector2.RIGHT, Vector2(144, 89) * _scale, CHAMPAGNE, pop * 0.93, Shape.GLOW)
	_sprite(_crown, Vector2(0.38, -1.0), Vector2(59, 25) * _scale, PEARL_WHITE, pop, Shape.PEARL)
	_sprite(_crown, Vector2(1.0, 0.09), Vector2(77, 14) * _scale, PEARL_WHITE, pop * 0.79, Shape.PEARL)
	for branch: Branch in _branches: # 不移动开冠中心，只有每根烟花燃料自己的相位在变化。
		var active: float = age - branch.delay # 自该枝起射后经过的战斗秒。
		if active <= 0.0 or active >= branch.lifetime:
			continue
		var opacity: float = smoothstep(-0.014, 0.05, active) * (1.0 - smoothstep(branch.lifetime * 0.61, branch.lifetime, active)) # 先结成亮弧，最后从旧端消散。
		var tint: Color = CHAMPAGNE.lerp(SILVER, 0.74) if branch.is_silver else GOLD.lerp(CHAMPAGNE, 0.39) # 日间分别呈白银和亮香槟金。
		var tail: float = maxf(0.0, active - (0.58 if branch.is_silver else 0.67)) # 只保留尚在燃烧的轨段。
		for index: int in range(SECTIONS): # 共用横截面缓冲，不给每枝创建独立节点。
			var along: float = lerpf(tail, active, float(index) / (SECTIONS - 1)) # 根部已经变暗的区间不再提交。
			_sections[index] = _branch_point(branch, along)
		var tip: Vector2 = _sections[SECTIONS - 1] # 珠芯落在同一条下弯弧线上。
		var direction: Vector2 = tip - _sections[SECTIONS - 2] # 细长的燃烧珠按下落切线转向。
		var flicker: float = _glint(active, branch.phase) # 只调节珠芯，不切断连续柳丝。
		var width: float = (9.5 + 3.4 * flicker) * _scale # 淡色中线外有窄金肩，亮草地上也能看出完整垂柳。
		_ribbon(2.4 * _scale, width, GOLD.lerp(BRASS, 0.66), tint, opacity)
		_sprite(tip, direction, Vector2(19, 10) * _scale * (0.83 + flicker * 0.22), tint, opacity * (0.76 + 0.24 * flicker), Shape.PEARL)
		if branch.is_silver:
			_sprite(tip, direction, Vector2(28, 16) * _scale, SILVER, opacity * (0.28 + flicker * 0.43), Shape.GLOW)
		var bead_count: int = 2 if _low_detail else 5 # 只削减沿柳丝燃落的微粒。
		for index: int in range(bead_count): # 让每根枝上的燃料簇有不等长间隔。
			var lag: float = (0.043 + 0.055 * index) * (1.0 + 0.24 * sin(branch.phase + index * 9.0)) # 滞后于分枝尖端的战斗秒。
			if active <= lag:
				continue
			var tremble: float = _glint(active - lag, branch.phase + index * 7.74) # 小珠独立闪灭。
			var coal: Vector2 = _branch_point(branch, active - lag) + Vector2(sin(branch.phase + index * 4.55) * lag * 49.0,
					lag * (17.0 + 57.0 * tremble)) * _scale # 脱离后少许下坠，让燃料看起来成簇。
			_sprite(coal, direction, Vector2(5.4 + 5.1 * tremble, 3.2 + 2.35 * tremble) * _scale,
					SILVER if (branch.is_silver or index % 3 == 1) else GOLD, opacity * (0.35 + 0.65 * tremble), Shape.PEARL)

## 返回 [param branch] 从火树核心发出 [param age] 秒后的位置；空气阻力收窄横向速度，重力最终主导纵向。
func _branch_point(branch: Branch, age: float) -> Vector2:
	var drag: float = (1.0 - exp(-2.36 * age)) / 2.36 # 横向到后段趋缓，以生成向下垂落的线段。
	var draft: float = sin(branch.phase) * 19.0 * age * age * _scale # 外圈受到很轻的横向热气扰动。
	return _crown + branch.velocity * drag + Vector2(draft, 0.5 * branch.gravity * age * age)

## [param point] 是原目标的即时落点，[param until] 距结算尚余多少战斗秒。
## [param seed_value] 和 [param pulse] 区分主冠下射与后续间歇的银金花，所有热芯都在零秒收进该点。
func fall(point: Vector2, until: float, seed_value: int, pulse: int) -> void:
	var first: bool = pulse == 0 # 首发的金银帘由共享树冠直接甩落。
	var duration: float = 0.425 if first else 0.219 # 后续束之间留出干净的空隙，节拍仍由原结算时钟决定。
	if until <= 0.0 or until > duration:
		return
	var seed: int = seed_value + 73 * pulse # 落点重合时仍有可辨认的细珠相位。
	var variation: float = _sample(seed, 4) # 横向初始偏移。
	var top: Vector2 # 从树冠一侧散开，后续落火直接从该点上方出现。
	if first:
		top = _crown + Vector2(clampf((point.x - _crown.x) * 0.68, -182.0 * _scale, 196.0 * _scale)
				+ lerpf(-23.0, 23.0, variation) * _scale, lerpf(26.0, 62.0, _sample(seed, 8)) * _scale)
	else:
		top = Vector2(point.x + lerpf(-39.0, 39.0, variation) * _scale,
				maxf(_crown.y - 13.0 * _scale, point.y - lerpf(103.0, 159.0, _sample(seed, 8)) * _scale))
	top.y = minf(top.y, point.y - (46.0 if first else 33.0) * _scale)
	var progress: float = 1.0 - until / duration # 从低速离开冠层到加速触地。
	var count: int = 2 if _low_detail else 3 # 主束和一到两根更细的分束随同一次命中收拢。
	var fog: float = smoothstep(0.005, 0.29 if first else 0.42, progress) # 渐现时只从高处出现细微银点。
	for strand: int in range(count): # 主银、外金和更轻的第三组珠簇。
		var offset: float = 0.0 if strand == 0 else lerpf(12.0, 30.0, _sample(seed + 97, strand)) * (-1.0 if strand == 1 else 1.0) * _scale # 分束在半程散开，终点相同。
		var source: Vector2 = top + Vector2(offset * 0.44, -absf(offset) * 0.19) # 火束源点只在窄幅冠叶内散开。
		var phase: float = lerpf(-24.0, 24.0, _sample(seed, 2)) * _scale + offset # 相邻小束的摆幅刻意错开。
		var head: float = progress - strand * 0.052 * sin(progress * PI) # 分束略晚打开，触地帧重新收拢。
		var tail: float = maxf(0.0, head - (0.49 if strand == 0 else 0.34)) # 第三丝来自更短的白炽轨迹。
		for index: int in range(SECTIONS): # 同一条抛落曲线的相邻样本组成连续光束。
			var along: float = lerpf(tail, head, float(index) / (SECTIONS - 1)) # 旧轨沿原路接到下一个亮点。
			_sections[index] = _drop_point(source, point, phase, along)
		var tip: Vector2 = _sections[SECTIONS - 1] # 银珠和尾丝在同一位置相接。
		var direction: Vector2 = tip - _sections[SECTIONS - 2] # 以该处下落方向为长轴。
		var width: float = (17.0 if strand == 0 else 7.2) * _scale # 主银束比边上的涓流更亮更长。
		var tint: Color = SILVER if strand != 1 else CHAMPAGNE # 金丝只在同一落束的一侧。
		var energy: float = fog * (1.0 if strand == 0 else 0.69) # 多点聚合时边缘火丝仍保持透明。
		_ribbon(1.65 * _scale, width, GOLD if strand != 1 else BRASS, tint, energy)
		if strand == 0:
			_sprite(tip, direction, Vector2(width * 2.3, width * 1.35), GOLD if first else SILVER, energy * 0.69, Shape.GLOW)
		_sprite(tip, direction, Vector2(width * 2.20, width * 0.74), tint, energy, Shape.PEARL)
		for index: int in range(2 if strand == 0 else 1): # 少量飞散的珠点不复制成均匀直线。
			var lag: float = 0.090 + 0.11 * index + 0.033 * strand # 银珠跟随分束旧轨而下。
			if head <= lag:
				continue
			var pearl: Vector2 = _drop_point(source, point, phase, head - lag) + Vector2(offset * (1.0 - head) * (0.4 + index * 0.22), 1.7) # 与实束保持很小的侧向间隔。
			var blink: float = _glint(head * duration, float(seed + index * 19 + strand * 71)) # 每颗珠子各自呼吸。
			_sprite(pearl, direction, Vector2(8.0, 4.6) * _scale, tint, energy * (0.44 + blink * 0.51), Shape.PEARL)

## 从 [param from] 沿垂柳抛向 [param to]；[param drift] 为侧向弧度，[param t] 是飞行比例。
static func _drop_point(from: Vector2, to: Vector2, drift: float, t: float) -> Vector2:
	return Vector2(lerpf(from.x, to.x, smoothstep(0.0, 1.0, t)) + drift * sin(t * PI),
			lerpf(from.y, to.y, t * t * (0.88 + 0.12 * t)))

## 在已结算的 [param point] 绽出触地白芯，[param age] 为该段伤害后的战斗秒。
## [param seed_value] 和 [param pulse] 使飞溅大小错落；所有次发仍有与真实结算对齐的短闪。
func impact(point: Vector2, age: float, seed_value: int, pulse: int) -> void:
	if age < 0.0 or age >= SHELL_TAIL:
		return
	var first: bool = pulse == 0 # 后续几段略缩小发光范围但保持同样清楚的接触。
	var strength: float = 1.0 if first else 0.82 # 首发留下更深的暖色余烬。
	var flash: float = exp(-age * (14.0 if first else 17.0)) * (1.0 - smoothstep(0.09, 0.22, age)) # 只在真正受伤帧开始变亮。
	_sprite(point + Vector2(0, 4) * _scale, Vector2.RIGHT, Vector2(106, 40) * strength * _scale, BRASS, flash * 0.90, Shape.GLOW)
	_sprite(point - Vector2(0, 7) * _scale, Vector2.UP, Vector2(83, 58) * strength * _scale, CHAMPAGNE, flash * 0.87, Shape.GLOW)
	_sprite(point - Vector2(0, 2) * _scale, Vector2.UP, Vector2(34, 24) * strength * _scale, PEARL_WHITE, flash, Shape.PEARL)
	_sprite(point + Vector2(0, 5) * _scale, Vector2.RIGHT, Vector2(54, 12) * strength * _scale, PEARL_WHITE, flash * 0.67, Shape.PEARL)
	var count: int = (7 if first else 5) if _low_detail else (11 if first else 7) # 画质只改微小的飞溅余烬数。
	var seed: int = seed_value + 271 * pulse # 同一落点反复命中时不会重复散开相同花纹。
	for index: int in range(count): # 有些火星触地即灭，余下的暖粒飞跳后慢慢退暗。
		var variation: float = _sample(seed, index + 88) # 每个燃料颗粒的寿命、大小和冷热比例。
		var lifetime: float = lerpf(0.37, SHELL_TAIL * (1.0 if first else 0.84), variation) # 稀疏的几粒保留到最后。
		if age >= lifetime:
			continue
		var bearing: float = _sample(seed + 391, index) * 2.0 - 1.0 # 飞溅按实际落点展开，角度和高度独立。
		var glide: float = 1.0 - exp(-age * (6.6 + 4.6 * variation)) # 横向速度靠近地面后迅速衰减。
		var arc: float = sin(PI * minf(age / (0.43 + variation * 0.39), 1.0)) # 每株火粒先跳起，再回到同一小片地面。
		var ember: Vector2 = point + Vector2(bearing * (24.0 + variation * 44.0) * glide,
				14.0 * glide - (17.0 + variation * 45.0) * arc) * _scale * strength # 最大扩散不超过附近一格。
		var flicker: float = 0.5 + 0.5 * _glint(age, float(seed + index * 37)) # 退暗期间仍有零星微闪。
		var fade: float = (1.0 - smoothstep(0.08, lifetime, age)) * flicker * strength # 火芯与冷却后的煤渣渐变。
		var color: Color = (SILVER if index % 4 == 1 else GOLD).lerp(EMBER, smoothstep(0.08, 0.44, age)) # 温度下降时把白和金都导向暗橙红。
		_sprite(ember, Vector2(bearing * 0.75, -0.9 + age * 2.1), Vector2(6.0 + 7.0 * variation, 4.4 + 3.4 * variation) * _scale,
				color, fade, Shape.PEARL)

## [param cells] 是本次真正命中的地块矩形，[param age] 从该段结算起计。
## 同一个格子受到重叠火雨时只留最近的一次反光。
func remember_ground(cells: Array[Rect2], age: float) -> void:
	if age < 0.0 or age >= 0.29:
		return
	for rect: Rect2 in cells: # 每条映射只持有该格的世界投影，避免阵营或受击实体变化导致悬挂。
		if age < _lit_cells.get(rect, INF):
			_lit_cells[rect] = age

## 追加实际地块内的碎光，并一次提交本帧世界特效。
func end_frame() -> void:
	for rect: Rect2 in _lit_cells: # 反光收在格内的窄带，不填满整个范围或描绘一圈格边。
		var age: float = _lit_cells[rect] # 本格最近一次闪光的年龄。
		var fade: float = 1.0 - smoothstep(0.055, 0.29, age) # 旧地表光退得比空中火粒快。
		var center: Vector2 = rect.get_center() + Vector2(0.0, rect.size.y * 0.18) # 与僵尸面部隔开，贴近实际格的下半部。
		_sprite(center, Vector2.RIGHT, rect.size * Vector2(0.65, 0.17), EMBER, fade * 0.48, Shape.GLOW)
		_sprite(center + rect.size * Vector2(-0.11 - age * 0.15, 0.01), Vector2.RIGHT, rect.size * Vector2(0.14, 0.039),
				CHAMPAGNE, fade * 0.69, Shape.PEARL)
		_sprite(center + rect.size * Vector2(0.16 + age * 0.22, -0.015), Vector2.RIGHT, rect.size * Vector2(0.079, 0.045),
				GOLD, fade * 0.65, Shape.PEARL)
	queue_redraw()

## 返回 [param seed_value] 和 [param index] 决定的 [0,1) 视觉散列，不消费游戏随机流。
static func _sample(seed_value: int, index: int) -> float:
	return fposmod(sin(float(seed_value) * 2.213 + float(index) * 12.9898) * 43758.5453, 1.0)

## [param age] 与 [param phase] 各自决定短促的银珠微闪；不用着色器实时时钟，暂停时火光也冻结。
static func _glint(age: float, phase: float) -> float:
	var tremble: float = 0.5 + 0.5 * sin(age * 61.0 + phase) # 闪峰持续时间短而过渡连续。
	return tremble * tremble * (0.68 + 0.32 * sin(age * 38.0 - phase * 1.65))

## 使用当前连续截面填入一条光带；[param root_width]、[param tip_width] 为两端全宽。
## [param root_tint]、[param tip_tint] 为两端的燃烧色，[param alpha] 为完整热丝的光强。
func _ribbon(root_width: float, tip_width: float, root_tint: Color, tip_tint: Color, alpha: float) -> void:
	if alpha < 0.012 or _points.size() + SECTIONS * 2 > VERTEX_LIMIT:
		return
	var first: int = _points.size() # 连续截面依次追加，不在劈开的相邻段之间留下缝。
	for index: int in range(SECTIONS): # 同段两个角使用完全相同的厚度和渐变。
		var fraction: float = float(index) / (SECTIONS - 1) # 远端细暗，靠燃烧珠的端点更亮也更宽。
		var normal: Vector2 = (_sections[mini(index + 1, SECTIONS - 1)] - _sections[maxi(index - 1, 0)]).normalized().orthogonal() # 垂直于局部曲线。
		var offset: Vector2 = normal * lerpf(root_width, tip_width, fraction) * 0.5 # 两顶点向中线两侧张开半宽。
		var tone := Color(root_tint.lerp(tip_tint, smoothstep(0.14, 0.95, fraction)),
				alpha * smoothstep(0.0, 0.52, fraction) * (0.51 + 0.49 * fraction)) # 暖铜慢慢烧白，不在旧尾端留下直切边。
		_vertex(_sections[index] - offset, tone, Vector2(0.25, fraction))
		_vertex(_sections[index] + offset, tone, Vector2(0.75, fraction))
		if index > 0:
			var previous: int = first + (index - 1) * 2 # 与上一个截面接在一起。
			_quad(previous, previous + 2, previous + 3, previous + 1)

## 从 [param center] 沿 [param direction] 放一片全宽为 [param size] 的透明片。
## [param tint]、[param alpha] 为染色和光强，[param shape] 选择烟、暖晕或有方向的银珠。
func _sprite(center: Vector2, direction: Vector2, size: Vector2, tint: Color, alpha: float, shape: Shape) -> void:
	if alpha < 0.012 or _points.size() + 4 > VERTEX_LIMIT:
		return
	var first: int = _points.size() # 相邻四个顶点组成一个烟羽或珠芯。
	var axis: Vector2 = direction.normalized() # 横轴沿亮点飞行方向。
	var along: Vector2 = axis * size.x * 0.5 # 由中心沿路径扩开半长。
	var across: Vector2 = axis.orthogonal() * size.y * 0.5 # 由中心垂直路径扩开半宽。
	var u: float = float(shape) * 2.0 + 0.25 # 采样段之间留下间距，防止插值越到下一种材质。
	var tone := Color(tint, alpha) # 透明边由着色器计算，形状朝向由顶点计算。
	_vertex(center - along - across, tone, Vector2(u, 0.0))
	_vertex(center + along - across, tone, Vector2(u + 0.5, 0.0))
	_vertex(center + along + across, tone, Vector2(u + 0.5, 1.0))
	_vertex(center - along + across, tone, Vector2(u, 1.0))
	_quad(first, first + 1, first + 2, first + 3)

## 把 [param point] 的坐标、[param tint] 及 [param uv] 同步追加到一套几何缓冲。
func _vertex(point: Vector2, tint: Color, uv: Vector2) -> void:
	_points.append(point)
	_colors.append(tint)
	_uvs.append(uv)

## 用相邻的 [param a] 至 [param d] 组成两个共享顶点的三角面。
func _quad(a: int, b: int, c: int, d: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
	_indices.append(a)
	_indices.append(c)
	_indices.append(d)

## 各种火光与薄烟在同一个世界 CanvasItem 顺序合成。
func _draw() -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors, _uvs)
