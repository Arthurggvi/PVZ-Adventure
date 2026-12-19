## 莫伊的世界分层绘制。实体刀锋、哑光裂隙、余烬与弧形刀尾共用单张图集。
extends RefCounted

## 图集按从左至右、从上至下排列。
enum Stamp { CUT, CRACK, SCYTHE, TRAIL, SEAL, WAVE, SMOKE, EMBER }

## 图集单格边长，含用于限制线性采样的透明护边。
const TILE: int = 384
## 共用的透明世界特效图集，只在装备后播放时使用。
const ATLAS_PATH: String = "res://assets/adventure/skills/unemployed_reaper/cast_fx_atlas.webp"
## 单次采样混合完整暗体积与发光印记。
const WORLD_SHADER: Shader = preload("res://shaders/adventure/unemployed_reaper_field.gdshader")
## 刀身映出的冷银，不铺大面积纯白。
const SILVER := Color(0.91, 0.90, 1.0)
## 紫铜刀风与残影的次亮边。
const VIOLET := Color(0.68, 0.49, 0.91)
## 烟与裂缝用低亮度的钢紫调保持透明轮廓的体积。
const INK := Color(0.41, 0.34, 0.56)
## 刀口冷辉及摆渡的灵息色。
const MOON := Color(0.67, 0.85, 0.97)
## 石缝热芯和接触飞火。
const EMBER := Color(1.0, 0.69, 0.45)

## 在 [param canvas] 装配共享混合方式并返回本次施放的图集。
static func prepare(canvas: CanvasItem) -> Texture2D:
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	canvas.material = make_material()
	return load(ATLAS_PATH) as Texture2D

## 返回可在一次演出的前景和地面层之间共用的材质。
static func make_material() -> ShaderMaterial:
	var blend := ShaderMaterial.new() # 各动画的相位在顶点颜色中，不克隆每个印记的材质。
	blend.shader = WORLD_SHADER
	return blend

## 返回 [param tile] 对应的原始图集区域，含透明护边。
static func region(tile: Stamp) -> Rect2:
	@warning_ignore("integer_division")
	var index := Vector2(int(tile) % 4, int(tile) / 4) # 只变换 UV，保持同一纹理。
	return Rect2(index * TILE, Vector2.ONE * TILE)

## 在 [param canvas] 用 [param atlas] 的 [param tile] 放置一张印记。
## [param center] 和 [param size] 是世界像素，[param angle] 为弧度，[param color] 控制混合。
static func stamp(canvas: Node2D, atlas: Texture2D, tile: Stamp, center: Vector2,
		size: Vector2, angle: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	canvas.draw_set_transform(center, angle)
	canvas.draw_texture_rect_region(atlas, Rect2(-size * 0.5, size), region(tile), color)

## [param t] 从 [param begin] 淡入至 [param rise]，再由 [param fall] 淡出至 [param finish]。
static func envelope(t: float, begin: float, rise: float, fall: float, finish: float) -> float:
	return smoothstep(begin, rise, t) * (1.0 - smoothstep(fall, finish, t))

## 沿 [param blade_frame] 在 [param canvas] 用 [param atlas] 绘制裂地。
## [param t] 以刀锋接触为零，[param rows] 为横斩实际覆盖的攻击路。
static func draw_slash_ground(canvas: Node2D, atlas: Texture2D, blade_frame: Transform2D, t: float,
		rows: Dictionary[int, Rect2]) -> void:
	var axis: Vector2 = blade_frame.y.normalized() # 裂口与当前方向的实体刀锋共线。
	var depth: float = blade_frame.y.length() # 使用刀线在世界中的真实投影长度。
	var line_angle: float = axis.angle() # 裂口纹理本身沿横轴。
	var center: Vector2 = blade_frame.origin # 与命中时的原始斩击中心共用投影。
	var charge: float = envelope(t, -0.34, -0.10, 0.04, 0.25) # 极窄的裂口先变暗，再让出亮刀。
	stamp(canvas, atlas, Stamp.SMOKE, center, Vector2(depth * 1.10, 151.0),
		line_angle, Color(INK, charge * 0.82))
	if t < 0.0:
		var foot: Vector2 = center + axis * depth * 0.295 # 石面裂纹由下段向远处开。
		stamp(canvas, atlas, Stamp.SEAL, foot, Vector2(185.0, 84.0),
			0.09, Color(VIOLET, charge * 0.70))
		return
	var lit: float = envelope(t, -0.025, 0.12, 0.55, 2.20) # 高光先过，裂痕在草面保留较深的停留。
	var opened: float = smoothstep(0.0, 0.24, t) # 裂纹从接触处贯到刀线远端。
	var crack_center: Vector2 = center + axis * depth * (1.0 - opened) * 0.19 # 裂纹随亮锋蔓延。
	var crack_span: float = 0.63 + 0.52 * opened # 裂隙从接触段扩到全长。
	var crack_tint: Color = SILVER.lerp(EMBER, 0.34 + 0.24 * opened) # 霜色退去后露出热芯。
	stamp(canvas, atlas, Stamp.SMOKE, crack_center, Vector2(depth * (0.61 + 0.56 * opened), 141.0),
		line_angle, Color(INK, lit * 0.81))
	stamp(canvas, atlas, Stamp.CRACK, crack_center, Vector2(depth * crack_span, 132.0),
		line_angle, Color(crack_tint, lit * 0.96))
	if lit > 0.0:
		for lane: int in rows: # 外侧受击路只续同一张裂纹，不重复刀光、烟尘或碎石。
			var row: Rect2 = rows[lane] # 采用实格边界，在角色脚下留出斩痕。
			if center.y >= row.position.y and center.y < row.end.y:
				continue
			var side_crack := Vector2(row.get_center().x + row.size.x * (1.0 - opened) * 0.19,
				row.position.y + row.size.y * 0.72) # 横向展开与主裂纹同拍。
			stamp(canvas, atlas, Stamp.CRACK, side_crack, Vector2(row.size.x * crack_span, row.size.y * 0.68),
				line_angle, Color(crack_tint, lit * 0.78))
	var shock: float = envelope(t, -0.026, 0.09, 0.26, 0.81) # 中央接触的气浪向两侧压过草地。
	if shock > 0.0:
		var scale_px: float = 133.0 + 265.0 * smoothstep(0.0, 0.59, t) # 地面近远尺寸差形成透视。
		stamp(canvas, atlas, Stamp.WAVE, center + Vector2(0.0, 24.0),
			Vector2(scale_px, scale_px * 0.48), -0.05, Color(SILVER, shock * 0.83))

## [param blade_frame] 与实体刀锋共享世界轴线，[param t] 以真实接触为零。
## [param canvas] 与 [param atlas] 绘制刀线上的前沿霜雾和有限飞石。
static func draw_slash_edge(canvas: Node2D, atlas: Texture2D, blade_frame: Transform2D, t: float) -> void:
	var depth: float = blade_frame.y.length() # 整条落刀的世界长度。
	var axis: Vector2 = blade_frame.y.normalized() # 沿实际斩击轴线。
	var side: Vector2 = axis.orthogonal() # 余烬被刀锋推向斩线两侧。
	var center: Vector2 = blade_frame.origin # 所有局部反馈以此投影为中心。
	var wake: float = envelope(t, -0.24, -0.06, 0.06, 0.49) # 斩中前后吹开一对不对称暗翅。
	var lift: float = smoothstep(-0.12, 0.43, t) # 刀尖从下往上提起灰霜。
	stamp(canvas, atlas, Stamp.SMOKE, center + side * (17.0 + 30.0 * lift),
		Vector2(depth * 1.05, 198.0), axis.angle(), Color(INK, wake * 0.87))
	stamp(canvas, atlas, Stamp.TRAIL, center - side * (9.0 + 41.0 * lift),
		Vector2(depth * 1.10, 107.0), axis.angle(), Color(VIOLET, wake * 0.75))
	if t >= 0.0:
		_draw_shards(canvas, atlas, center, axis, depth * 0.76, t, 12)

## 在 [param canvas] 为周期斩击的真实三格 [param bounds] 绘制 [param t] 秒短刀。
## [param atlas] 与主动共用，命中帧先见亮刃，随后纵向残迹落回三格。
static func draw_cleave(canvas: Node2D, atlas: Texture2D, bounds: Rect2, t: float) -> void:
	var punch: float = 1.0 - smoothstep(0.027, 0.20, t) # 瞬发伤害帧已可见白刃。
	var fading: float = envelope(t, -0.033, 0.061, 0.24, 0.72) # 裂缝和细烟比刀本身多停几帧。
	var center: Vector2 = bounds.get_center() # 切口沿实际选中的唯一列。
	var fall: float = smoothstep(0.0, 0.23, t) # 短刃下劈后挪给可见扣血的剪影。
	stamp(canvas, atlas, Stamp.SMOKE, center,
		Vector2(bounds.size.y * 1.17, bounds.size.x * 1.43), -PI * 0.50, Color(INK, fading * 0.94))
	stamp(canvas, atlas, Stamp.CRACK, center + Vector2(0.0, 0.058 * bounds.size.y),
		Vector2(bounds.size.y * 1.06, bounds.size.x * 1.22), -PI * 0.50, Color(EMBER.lerp(SILVER, 0.48), fading * 0.96))
	stamp(canvas, atlas, Stamp.CUT, center + Vector2(0.0, (-0.14 + fall * 0.30) * bounds.size.y),
		Vector2(bounds.size.y * 1.24, bounds.size.x * 1.57), -PI * 0.51, Color(MOON, punch))
	stamp(canvas, atlas, Stamp.TRAIL, center + Vector2(0.025 * bounds.size.x, 0.01 * bounds.size.y),
		Vector2(bounds.size.y * 1.14, bounds.size.x * 0.73), -PI * 0.51, Color(SILVER, punch))
	stamp(canvas, atlas, Stamp.WAVE, center + Vector2(0.0, bounds.size.y * 0.18),
		Vector2(bounds.size.x * (0.61 + fall * 0.80), bounds.size.x * (0.29 + fall * 0.40)),
		-0.06, Color(SILVER, fading * punch * 0.79))
	_draw_shards(canvas, atlas, center, Vector2.DOWN, bounds.size.y * 0.62, t, 5)

## 沿 [param axis] 在 [param center] 两侧放少量碎石，共用 [param span] 轴向长度。
## [param canvas]、[param atlas] 为批绘制对象，[param time] 是接触后秒数，[param count] 是硬上限。
static func _draw_shards(canvas: Node2D, atlas: Texture2D, center: Vector2, axis: Vector2,
		span: float, time: float, count: int) -> void:
	if time > 1.37:
		return
	for index: int in count: # 按黄金角拆开，避免同宽度和同速度的重复形状。
		var seed: float = float(index) # 本次布局确定，战斗随机数不参与。
		var t: float = time - fposmod(seed * 0.081, 0.28) # 落地伴随小块岩屑错时起跳。
		var alpha: float = envelope(t, -0.020, 0.073, 0.32, 0.97 + fposmod(seed, 3.0) * 0.054) # 余屑比主刃更暗。
		if alpha <= 0.0:
			continue
		var along: float = (fposmod(seed * 0.618034, 1.0) - 0.5) * span # 分布于刀线内部。
		var out: float = sin(seed * 2.39996 + 0.86) * (18.0 + 139.0 * t) # 向刀线两侧飞出。
		var offset: Vector2 = axis * along + axis.orthogonal() * out + Vector2(-27.0 * t, -108.0 * t + 61.0 * t * t) # 抛物线逐步落回地面。
		var size_px: float = 22.0 + fposmod(17.0 * seed, 39.0) # 让碎片形状有重量差。
		stamp(canvas, atlas, Stamp.EMBER, center + offset, Vector2(size_px, size_px * 0.73),
			seed * 1.2 - t * 2.1, Color(EMBER.lerp(SILVER, fposmod(seed * 0.31, 0.83)), alpha * 0.79))

## 将 [param atlas] 的刀尾纹理沿 [param points] 的真实弧线铺在 [param canvas]。
## [param width] 是刀尾峰值宽度，[param ink] 为乘色。点由同一个碰撞轨迹采样。
static func draw_trail(canvas: Node2D, atlas: Texture2D, points: PackedVector2Array,
		width: float, ink: Color) -> void:
	var count: int = points.size() # 双边点对同一段短弧依次展开。
	var vertices := PackedVector2Array() # 上下边分别存放，每对顶点跨相同的轨迹截面。
	var colors := PackedColorArray() # 连续羽化各截面，不增加独立粒子。
	var uvs := PackedVector2Array() # 将走过的距离映射到同一格灰绢纹理。
	var indices := PackedInt32Array() # 按截面铺三角带，窄棋盘上的急转也无需整条轮廓重新剖分。
	var source: Rect2 = region(Stamp.TRAIL) # 使用原纹理的柔边。
	var atlas_size: Vector2 = atlas.get_size() # 手工顶点的 UV 是整张纹理的比例。
	vertices.resize(count * 2)
	colors.resize(count * 2)
	uvs.resize(count * 2)
	for index: int in count: # 法线由相邻点的切线求得。
		var tangent: Vector2 = points[mini(index + 1, count - 1)] - points[maxi(index - 1, 0)] # 起止点用单侧差分。
		var fraction: float = float(index) / float(count - 1) # 从离刀口远的一端向近刃端。
		var across: Vector2 = tangent.normalized().orthogonal() * (width * (0.24 + 0.76 * fraction) * 0.5) # 近刃更厚。
		var other: int = count + index # 同一截面的另一侧。
		var tone := Color(ink, ink.a * (0.19 + 0.81 * fraction)) # 远端软退。
		var x: float = source.position.x + source.size.x * fraction # 护边使首尾天然透明。
		vertices[index] = points[index] - across
		vertices[other] = points[index] + across
		colors[index] = tone
		colors[other] = tone
		uvs[index] = Vector2(x, source.position.y + 0.06 * source.size.y) / atlas_size
		uvs[other] = Vector2(x, source.position.y + 0.94 * source.size.y) / atlas_size
		if index < count - 1:
			indices.append(index)
			indices.append(index + 1)
			indices.append(other)
			indices.append(index + 1)
			indices.append(other + 1)
			indices.append(other)
	canvas.draw_set_transform(Vector2.ZERO)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, vertices, colors, uvs,
		PackedInt32Array(), PackedFloat32Array(), atlas.get_rid())
