## 向日葵娘的世界空间分镜。所有图形都是同一图集上的短时局部印记。
extends RefCounted

## 图集素材按从左至右、从上至下排列，图块边缘保留透明留白。
enum Stamp { BLOOM, COMET, PRISM, BURST, SEAL, WAVE, BEAM, GLINT }

## 正方形图块的像素边长。
const TILE: int = 384
## 太阳从琥珀暗部过渡到白金亮部。
const EMBER := Color(1.0, 0.36, 0.085)
## 花蕊与光柱的金箔中间色。
const GOLD := Color(1.0, 0.70, 0.23)
## 最亮的细线、接触核与光柱前沿。
const IVORY := Color(1.0, 0.96, 0.77)
## 蓄能时分出草地之外的蓝绿色。
const JADE := Color(0.26, 0.85, 1.0)
## 棱镜刻面与爆炸高光的浅青白。
const OPAL := Color(0.80, 1.0, 0.93)

## 在 [param canvas] 用 [param atlas] 绘制 [param origin] 上方的花火。
## [param age] 为实际秒；[param index] 决定错峰和转向，[param fit] 为棋盘比例。
static func draw_bloom(canvas: Node2D, atlas: Texture2D, origin: Vector2,
		fit: float, age: float, index: int) -> void:
	var t: float = age - fposmod(float(index) * 0.147, 0.43) # 非均匀开花，避免整列同时闪白。
	if t <= 0.0 or t >= 1.41:
		return
	var opening: float = smoothstep(0.05, 0.55, t) # 根部先遇光，花瓣紧接着从中心向外展开。
	var drift: float = smoothstep(0.16, 1.38, t) # 花冠爬升、释放后悬在植株上方片刻。
	var alpha: float = _envelope(t, 0.0, 0.17, 0.43, 1.28) # 光留在植物周围，拾取物不被长时间盖住。
	var base: Vector2 = origin + Vector2(0.0, 9.0) * fit # 植物锚点之下的贴地舒展。
	var crown: Vector2 = origin + Vector2(sin(float(index) * 2.1) * 19.0 * drift, -33.0 - 62.0 * drift) * fit # 抬上原生阳光，结果仍围绕实际植株绽放。
	var spin: float = float(index) * 1.47 + t * (1.10 if index % 2 == 0 else -0.94) # 相邻花轮错转。
	var leaf_span: float = lerpf(47.0, 174.0, opening) * fit # 从茎尖一点长到超过普通植株轮廓。
	_stamp(canvas, atlas, Stamp.SEAL, base, Vector2(145.0, 52.0) * fit * (0.73 + 0.27 * opening),
		0.0, Color(GOLD, alpha * 0.58))
	_stamp(canvas, atlas, Stamp.BLOOM, crown, Vector2.ONE * leaf_span * 1.17,
		spin + 0.35, Color(EMBER, alpha * 0.74))
	_stamp(canvas, atlas, Stamp.BLOOM, crown, Vector2.ONE * leaf_span,
		spin, Color(GOLD, alpha * 0.93))
	_stamp(canvas, atlas, Stamp.GLINT, crown + Vector2(0.0, 4.0) * fit,
		Vector2(51.0, 69.0) * fit, -0.24, Color(IVORY, _envelope(t, 0.15, 0.31, 0.37, 0.77) * 0.84))
	for petal: int in 3: # 三片有节奏地甩出花冠，其余纹理由图集承载。
		var flight: float = t - 0.22 - float(petal) * 0.060 # 后发花瓣拥有各自的短暂飞行。
		var life: float = _envelope(flight, 0.0, 0.12, 0.30, 0.85) # 单片透明度随漂移衰减。
		if life <= 0.0:
			continue
		var angle: float = (float(petal) - 1.0) * 1.32 - 1.56 + sin(float(index)) * 0.43 # 三线扇形向上散开。
		var path: Vector2 = Vector2.from_angle(angle + flight * 0.8) # 花瓣越过花冠后向一侧卷曲。
		var distance: float = (21.0 + 98.0 * ease(clampf(flight, 0.0, 1.0), 0.60)) * fit # 抛离后逐渐减速。
		_stamp(canvas, atlas, Stamp.COMET, crown + path * distance,
			Vector2(50.0, 29.0) * fit, path.angle() + 0.26, Color(IVORY.lerp(GOLD, float(petal) * 0.26), life * 0.84))

## 在 [param canvas] 上绘制随真实阳光 [param position]、[param direction] 移动的尾焰。
## [param atlas] 为共享图集，[param fit] 为棋盘比例，[param progress] 为原生缓动的时间比例。
static func draw_sun_trail(canvas: Node2D, atlas: Texture2D, position: Vector2,
		direction: Vector2, fit: float, progress: float) -> void:
	var strength: float = _envelope(progress, 0.10, 0.25, 0.71, 0.98) # 缓动开始与结束速度最低，没有突现的长尾。
	if strength <= 0.0:
		return
	var extent: float = (82.0 + 59.0 * strength) * fit # 加速时可见的金色笔触更长。
	var angle: float = direction.angle() # 令图集的亮头沿掉落方向朝向原生阳光。
	var center: Vector2 = position - direction * extent * 0.35 # 光尾停在可拾取物背面，不替换它的图标。
	_stamp(canvas, atlas, Stamp.COMET, center, Vector2(extent * 1.24, 83.0 * fit),
		angle + 0.12, Color(EMBER, strength * 0.84))
	_stamp(canvas, atlas, Stamp.COMET, center, Vector2(extent, 51.0 * fit),
		angle - 0.035, Color(GOLD, strength * 0.93))
	_stamp(canvas, atlas, Stamp.GLINT, position - direction * 41.0 * fit,
		Vector2(32.0, 41.0) * fit, angle, Color(IVORY, strength * 0.59))

## 在 [param canvas] 用 [param atlas] 为真实落点 [param position] 留下 [param age] 秒的触地纹。
## [param fit] 为棋盘比例；单枚余光在短时范围内独立回落。
static func draw_sun_landing(canvas: Node2D, atlas: Texture2D, position: Vector2,
		fit: float, age: float) -> void:
	var alpha: float = _envelope(age, -0.02, 0.055, 0.14, 0.48) # 阳光到达后才向地面传递余光。
	if alpha <= 0.0:
		return
	var spread: float = lerpf(46.0, 119.0, smoothstep(0.0, 0.35, age)) * fit # 小范围软底压力环。
	_stamp(canvas, atlas, Stamp.WAVE, position + Vector2(0.0, 7.0) * fit,
		Vector2(spread, spread * 0.38), 0.0, Color(GOLD, alpha * 0.76))
	_stamp(canvas, atlas, Stamp.BURST, position + Vector2(0.0, 4.0) * fit,
		Vector2(63.0, 41.0) * fit, 0.18, Color(IVORY, alpha * (1.0 - smoothstep(0.10, 0.27, age)) * 0.79))

## [param canvas] 和 [param atlas] 绘制在 [param grid] 析出的棱镜。
## [param t] 相对实际接触秒数，[param landed] 控制是否兑现爆裂。
static func draw_conversion(canvas: Node2D, atlas: Texture2D, grid: Rect2, t: float, landed: bool) -> void:
	var unit: float = minf(grid.size.x, grid.size.y) # 使用当前棋盘的较短格距衡量高空形状。
	var floor_pos: Vector2 = grid.get_center() + Vector2(0.0, unit * 0.21) # 震圈平贴当前行。
	var heart: Vector2 = floor_pos - Vector2(0.0, unit * 0.95) # 抬高碎裂处，照亮目标剪影。
	if t < 0.0 or not landed:
		_draw_prism_build(canvas, atlas, floor_pos, heart, unit, t)
		return
	_draw_prism_rupture(canvas, atlas, floor_pos, heart, grid.size, unit, t)

## 令 [param canvas] 的 [param atlas] 纹片汇入 [param heart]。
## [param floor_pos] 为地面投影，[param unit] 为格距，[param t] 为相对命中秒数。
static func _draw_prism_build(canvas: Node2D, atlas: Texture2D, floor_pos: Vector2, heart: Vector2,
		unit: float, t: float) -> void:
	var alpha: float = _envelope(t, -0.50, -0.30, -0.03, 0.24) # 拒绝或取消时保留一小段落幕。
	if alpha <= 0.0:
		return
	var compression: float = smoothstep(-0.39, -0.018, t) # 散开的光束逐渐勒紧在晶体周围。
	var span: float = lerpf(1.04, 1.75, compression) * unit # 棱镜填满目标的上半个轮廓。
	var sweep: float = t * 3.6 # 收束时有统一的转向。
	_stamp(canvas, atlas, Stamp.SEAL, floor_pos, Vector2(2.95, 0.98) * unit,
		0.0, Color(JADE, alpha * 0.73))
	_stamp(canvas, atlas, Stamp.BURST, heart, Vector2(3.0, 1.9) * unit,
		0.14, Color(JADE, alpha * (0.22 + compression * 0.22)))
	for index: int in 7: # 有离散轮廓的七条碎光连接棱镜，避免均匀平铺。
		var angle: float = float(index) * TAU / 7.0 + sweep # 沿不同切面入射。
		var radial: Vector2 = Vector2.from_angle(angle) # 方向是椭圆收缩轨迹的基向量。
		var offset: Vector2 = radial * Vector2(1.72, 1.16) * unit * lerpf(1.0, 0.37, compression) # 同一核附近的透视。
		_stamp(canvas, atlas, Stamp.COMET, heart + offset, Vector2(1.04, 0.42) * unit,
			(-offset + radial.orthogonal() * unit * 0.19).angle(), Color(JADE.lerp(IVORY, float(index % 3) * 0.30), alpha * 0.82))
	_stamp(canvas, atlas, Stamp.PRISM, heart, Vector2(span, span * 1.11),
		-0.18 + compression * 0.30, Color(Color.WHITE, alpha))
	_stamp(canvas, atlas, Stamp.GLINT, heart + Vector2(unit * 0.24, -unit * 0.34),
		Vector2(0.88, 0.64) * unit, 0.06, Color(IVORY, alpha * compression * 0.91))

## 令 [param canvas] 上的棱镜从 [param heart] 爆裂，在 [param floor_pos] 扩散。
## [param atlas] 为图集，[param grid_size] 对齐受击区，[param unit] 衡量实体，[param t] 从接触起计秒。
static func _draw_prism_rupture(canvas: Node2D, atlas: Texture2D, floor_pos: Vector2, heart: Vector2,
		grid_size: Vector2, unit: float, t: float) -> void:
	var punch: float = 1.0 - smoothstep(0.05, 0.28, t) # 短促主亮峰，与持续飞散的碎片分开。
	var rebound: float = _envelope(t, 0.045, 0.18, 0.29, 0.83) # 二次压力圈幅度更小，留下第一个亮峰。
	var wave: float = smoothstep(0.0, 0.61, t) # 随爆点逐步扩大到约三格。
	var ripple: float = _envelope(t, -0.03, 0.08, 0.31, 0.75) # 震圈边缘亮起再软退。
	if ripple > 0.0:
		_stamp(canvas, atlas, Stamp.WAVE, floor_pos, grid_size * Vector2(3.91, 1.89) * (0.27 + wave * 0.73),
			0.0, Color(JADE, ripple * 0.93))
	if rebound > 0.0:
		_stamp(canvas, atlas, Stamp.SEAL, floor_pos, grid_size * Vector2(3.42, 1.45) * (0.35 + wave * 0.65),
			0.0, Color(OPAL, rebound * 0.59))
	if punch > 0.0:
		var aperture: float = 0.84 + smoothstep(-0.02, 0.20, t) * 0.49 # 瞬间放大的不规则爆面。
		_stamp(canvas, atlas, Stamp.BURST, heart, Vector2(4.27, 3.05) * unit * aperture,
			-0.24, Color(JADE, punch * 0.96))
		_stamp(canvas, atlas, Stamp.BURST, heart, Vector2(2.65, 2.06) * unit * aperture,
			0.30, Color(IVORY, punch))
		_stamp(canvas, atlas, Stamp.GLINT, heart, Vector2(4.62, 0.65) * unit,
			-0.06, Color(IVORY, punch * 0.80))
	for index: int in 11: # 独立刻面采用同一晶体图块，整个爆裂不生成实体节点。
		var seed: float = float(index) # 稳定散射，不从战斗随机流取值。
		var flight: float = t - fposmod(seed * 0.031, 0.082) # 让外壳断裂向左、右错开。
		var glint: float = _envelope(flight, -0.02, 0.08, 0.28 + seed * 0.018, 0.65 + seed * 0.039) # 小碎片较晚下落。
		if glint <= 0.0:
			continue
		var angle: float = seed * 2.39996 # 黄金角让散射自然分布。
		var velocity: Vector2 = Vector2.from_angle(angle) * Vector2(1.9, 1.03) * (0.63 + fposmod(seed * 0.618, 0.8)) # 横向鼓开、纵向回落。
		var travel: float = sqrt(maxf(flight, 0.0)) # 爆裂初速度高，远处迅速减缓。
		var position: Vector2 = heart + (velocity * travel + Vector2(0.0, flight * flight * 0.52)) * unit # 保留碎片下坠弧。
		var chip_size: Vector2 = Vector2(0.40, 0.65) * unit * (0.66 + fposmod(seed * 0.39, 0.64)) # 大小宽窄不同的折光碎片。
		var angle_now: float = angle + flight * (3.8 if index % 2 == 0 else -4.6) # 扭转时产生不同刻面。
		_stamp(canvas, atlas, Stamp.PRISM, position, chip_size, angle_now, Color(OPAL, glint * 0.95))
		_stamp(canvas, atlas, Stamp.GLINT, position - Vector2(0.0, 0.08) * unit,
			chip_size * 1.5, angle_now, Color(JADE.lerp(IVORY, glint), glint * 0.50))

## 在 [param canvas] 用 [param atlas] 画 [param grid] 的上下日纹与入地圣光。
## [param t] 以真实接触为零，[param landed] 代表本次兑现成功，[param index] 错开各落点余光。
static func draw_holy(canvas: Node2D, atlas: Texture2D, grid: Rect2,
		t: float, landed: bool, index: int) -> void:
	var unit: float = minf(grid.size.x, grid.size.y) # 典型草坪高约三行的落柱。
	var base: Vector2 = grid.get_center() + Vector2(0.0, unit * 0.28) # 实格内的触地位置。
	var crown: Vector2 = base - Vector2(0.0, unit * (2.32 + float(index % 3) * 0.13)) # 高低不同的打开位置。
	var mark: float = _envelope(t, -0.50, -0.20, 0.49 if landed else 0.0, 1.22 if landed else 0.20) # 被取消时只收回日纹。
	if mark > 0.0:
		var opening: float = smoothstep(-0.48, 0.11, t) # 日纹先于光柱完整展开。
		_stamp(canvas, atlas, Stamp.SEAL, base, grid.size * Vector2(3.24, 1.36) * (0.61 + opening * 0.39),
			0.0, Color(GOLD, mark * 0.92))
		_stamp(canvas, atlas, Stamp.SEAL, crown, Vector2(2.23, 0.91) * unit * (0.74 + 0.26 * opening),
			0.0, Color(IVORY, mark * 0.83))
		var orbit: float = t * 3.2 + float(index) * 0.75 # 圣纹两端的窄芒沿椭圆有节奏地游动。
		for ray: int in 2: # 两端呼应，完整圣纹不会铺白以保持可见轮廓。
			var offset: Vector2 = Vector2.from_angle(orbit + float(ray) * PI) * Vector2(0.80, 0.32) * unit # 和上层印记同轴。
			_stamp(canvas, atlas, Stamp.GLINT, crown + offset, Vector2(0.73, 0.40) * unit,
				0.0, Color(GOLD, mark * 0.86))
	if not landed:
		return
	_draw_holy_strike(canvas, atlas, base, crown, grid.size, unit, t, index)

## 从 [param crown] 向 [param base] 落下一道圣光并溅出光屑。
## [param canvas]、[param atlas] 为绘制对象；[param grid_size] 与 [param unit] 对齐棋盘，
## [param t] 为接触后秒数，[param index] 调整各束的持续节奏。
static func _draw_holy_strike(canvas: Node2D, atlas: Texture2D, base: Vector2, crown: Vector2,
		grid_size: Vector2, unit: float, t: float, index: int) -> void:
	var afterglow: float = float(index % 3) * 0.053 # 同时命中，余光以相邻光柱的不同长度错峰。
	var optical: float = _envelope(t, -0.026, 0.08, 0.29 + afterglow, 0.91 + afterglow) # 最初的锐光束进入厚实的白金柱。
	var impact: float = _envelope(t, -0.037, 0.034, 0.11, 0.37) # 触地火花短于上方的余光。
	if optical > 0.0:
		var spread: float = 0.62 + smoothstep(0.0, 0.15, t) * 0.38 # 接触时由细白丝拉开为纱幕。
		var height: float = (base.y - crown.y) / 0.77 # 素材有效亮柱约为图块的 77%。
		var anchor: Vector2 = base - Vector2(0.0, height * (352.0 / float(TILE) - 0.5)) # 素材足端与实际地面触点对齐。
		_stamp(canvas, atlas, Stamp.BEAM, anchor, Vector2(2.62 * unit * spread, height),
			0.0, Color(EMBER.lerp(GOLD, 0.52), optical * 0.82))
		_stamp(canvas, atlas, Stamp.BEAM, anchor - Vector2(unit * 0.03, 0.0), Vector2(1.43 * unit * spread, height),
			0.0, Color(IVORY, optical * 0.93))
	if impact > 0.0:
		_stamp(canvas, atlas, Stamp.BURST, base, Vector2(2.75, 0.89) * unit,
			-0.05, Color(IVORY, impact * 0.96))
		_stamp(canvas, atlas, Stamp.GLINT, crown, Vector2(1.31, 0.56) * unit,
			0.0, Color(IVORY, impact * 0.84))
	var ripple: float = _envelope(t, 0.02, 0.13, 0.32, 0.87) # 贴地环接过光柱，单次走过技能范围。
	if ripple > 0.0:
		var swell: float = 0.33 + smoothstep(0.05, 0.62, t) * 0.67 # 弧线扩展速度逐步放缓。
		_stamp(canvas, atlas, Stamp.WAVE, base, grid_size * Vector2(3.73, 1.88) * swell,
			0.0, Color(GOLD, ripple * 0.78))
	for index_mote: int in 7: # 用细小句点交给原生的灼烧表现，不增加长期粒子。
		var seed: float = float(index_mote + index * 7) # 不同光柱共用规则但产生不同路径。
		var life: float = t - 0.16 - fposmod(seed * 0.094, 0.34) # 绽开后逐点从柱脚飘起。
		var light: float = _envelope(life, 0.0, 0.13, 0.26, 0.85) # 错峰淡出。
		if light <= 0.0:
			continue
		var across: float = sin(seed * 2.39996) * (0.19 + 1.08 * life) # 左右交错，不排列成列。
		var rise: float = life * (0.74 + fposmod(seed * 0.62, 0.94)) # 不同火屑的上升距离。
		var fragment: Vector2 = base + Vector2(across, -rise) * unit # 粒子只占当前落点附近。
		var mote_size: float = (0.22 + fposmod(seed * 0.075, 0.18)) * unit # 固定有限尺寸，避免遮挡读条。
		_stamp(canvas, atlas, Stamp.GLINT, fragment, Vector2(mote_size, mote_size * 1.38),
			seed + life, Color(GOLD.lerp(IVORY, light), light * 0.83))

## [param t] 在 [param from] 到 [param peak_in] 间亮起，从 [param peak_out] 到 [param until] 间衰减。
static func _envelope(t: float, from: float, peak_in: float, peak_out: float, until: float) -> float:
	return smoothstep(from, peak_in, t) * (1.0 - smoothstep(peak_out, until, t))

## 用 [param atlas] 的 [param stamp] 在 [param canvas] 内放置单个局部四边形。
## [param position]、[param extent] 为世界位置和宽高，[param angle] 为弧度，[param ink] 为乘色。
static func _stamp(canvas: Node2D, atlas: Texture2D, stamp: Stamp, position: Vector2,
		extent: Vector2, angle: float, ink: Color) -> void:
	if ink.a <= 0.0:
		return
	@warning_ignore("integer_division")
	var source := Rect2(Vector2(int(stamp) % 4, int(stamp) / 4) * TILE, Vector2.ONE * TILE) # 图块始终落在同一 GPU 纹理。
	canvas.draw_set_transform(position, angle)
	canvas.draw_texture_rect_region(atlas, Rect2(-extent * 0.5, extent), source, ink)
