## Boss 种子的战场投影与已提交回执。此处只绘制，不登记拾取、结算或存档。
extends RefCounted

## 与战斗和家园共用的中文字体。在视觉脚本首次加载时取得。
const FONT := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 家园成熟植物离线烘焙的无底原画，结算只读取实际掉出的物种。
const PORTRAIT_PATH := "res://assets/home/crops/%d.png"
## 世界投影组，结算预览接替地面种荚时回收。
const DROP_GROUP := &"boss_seed_drop_visual"
## 入库预览的独立控件，只在实际发放时实例化。
const Receipt := preload("res://scripts/adventure/ui/boss_seed_receipt.gd")


## 从 [param world_origin] 在 [param parent] 的真实掉落画布抛出 [param plant] / [param quality] 种荚。
## 投影完整落地后静置，无输入或拾取行为；非法身份和已退出的战斗不显示。
static func show_drop(parent: Node2D, world_origin: Vector2, plant: int, quality: int) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or not world_origin.is_finite() \
			or not PlantCardInstance.is_plant_type(plant) or not HomePlantingRules.valid_quality(quality):
		return
	var viewport := parent.get_viewport_rect() # 在可见视口中留出荚壳、品质签和回弹的实际边距。
	var edge := Vector2(minf(53., viewport.size.x * .24), minf(57., viewport.size.y * .23)) # 窄视口也需保证有效落点范围。
	var bounds := Rect2(viewport.position + Vector2(edge.x, minf(129., viewport.size.y * .35)),
			viewport.size - Vector2(edge.x * 2., edge.y + minf(129., viewport.size.y * .35))) # 跳过顶部卡槽和底部 HUD。
	var to_screen := parent.get_global_transform_with_canvas() # 掉落层随相机和关卡变换。
	var to_local := to_screen.affine_inverse() # 输入已是世界位置，只转换一次。
	var start := (parent.get_canvas_transform() * world_origin).clamp(bounds.position, bounds.end) # 屏外 Boss 的击败演出从最近屏边开始。
	var landing := _choose_landing(parent, bounds, start, to_screen) # 尝试将同批投影适当错开。
	var lift_px := minf(64., maxf(25., minf(start.y, landing.y) - viewport.position.y - 72.)) # 弧顶加上完整荚壳仍在视野内。
	var drop := SeedDrop.new() # 播放飞行、落地与淡出的无输入节点。
	drop.name = &"BossSeedDrop"
	drop.process_mode = Node.PROCESS_MODE_ALWAYS
	drop.position = to_local * landing
	drop.z_index = 2
	drop.add_to_group(DROP_GROUP)
	parent.add_child(drop)
	drop.launch(_packet(plant, quality), FONT, HomeDisplayText.quality_name(quality),
			to_local * start - drop.position, to_local.basis_xform(Vector2(0., -lift_px)))

## [param owner] 已结算种子，入库提示出现时淡出同一战场的地面投影。
static func retire_drops(owner: Node) -> void:
	for drop: Node in owner.get_tree().get_nodes_in_group(DROP_GROUP): # 只处理归属当前战场的表现节点。
		if drop is SeedDrop and owner.is_ancestor_of(drop):
			drop.retire()


## 在 [param layer] 预览已入账的 [param seed_rows]，为 [param trophy] 保留点击区域。
## 返回归调用方管理的无输入控件。没有有效种子时不创建界面。
static func show_victory(layer: CanvasLayer, seed_rows: Array[Dictionary], trophy: BaseButton = null) -> Control:
	if not is_instance_valid(layer) or not layer.is_inside_tree():
		return null
	var rows: Array[Dictionary] = [] # 只接纳已保存的合法身份和正数数量，保持仓库合并后的顺序。
	for entry: Dictionary in seed_rows: # 预览不修改账本。
		if PlantCardInstance.is_plant_type(entry.get("plant")) and HomePlantingRules.valid_quality(entry.get("quality")) \
				and PlantCardInstance.is_positive_integer(entry.get("count")):
			rows.append(entry)
	if rows.is_empty():
		return null
	var receipt := Receipt.new() # 续战和领奖复用同一种紧凑提示。
	receipt.name = &"BossSeedReceipt"
	layer.add_child(receipt, true)
	receipt.present(rows, _packet, trophy)
	return receipt


## 在 [param parent] 的 [param bounds] 中给 [param start] 选落点，使用 [param to_screen] 查找已排好的同批种荚。
static func _choose_landing(parent: Node2D, bounds: Rect2, start: Vector2, to_screen: Transform2D) -> Vector2:
	var side := 1. if start.x <= bounds.get_center().x else -1. # 向视野较空的一侧抛。
	var y_shift := 74. if start.y + 74. <= bounds.end.y else -54. # 底边附近的种荚向画面内部弹，避开 HUD。
	var center := (start + Vector2(83. * side, y_shift)).clamp(bounds.position, bounds.end) # 战场的首选落点。
	var best := center # 所有候选挤满时选择相邻间距最大的一个。
	var best_gap := -1. # 平方距离，不需要开方。
	for step: float in [0., 1., -1., 2., -2., 3., -3.]: # 先保留最自然的一次抛距，再试几次短距落点。
		var site := (center + Vector2(side * step * 74., 0.)).clamp(bounds.position, bounds.end) # 横向区分几袋同批奖励。
		var gap := INF # 场地没有其他种荚时可直接使用该落点。
		for sibling: Node in parent.get_children(): # 只读取同层投影，其他战场掉落沿用原有管理器。
			if sibling is SeedDrop and not sibling.is_queued_for_deletion():
				gap = minf(gap, (to_screen * sibling.position).distance_squared_to(site))
		if gap >= 70. * 70.:
			return site
		if gap > best_gap:
			best = site
			best_gap = gap
	return best


## 以 [param plant] 与 [param quality] 配置通用种荚。现有家园裁切优先，缺少裁切时读取静态卡面。
static func _packet(plant: int, quality: int) -> SeedPacket:
	var result := SeedPacket.new() # 战场和回执使用同一个种荚插画。
	result.tint = HomePlantingRules.QUALITY_COLORS[quality - 1]
	var path := PORTRAIT_PATH % plant # 图片仅包含植物像，不包含原卡牌的底板。
	if ResourceLoader.exists(path, "Texture2D"):
		result.portrait = load(path) as Texture2D
	if result.portrait == null:
		var reference := ResourceCardReference.create(ResourceCardReference.CardType.Plant, plant) # 仍使用正式卡面身份。
		if not AllCards.get_template_path(reference).is_empty():
			result.attach_static_portrait(AllCards.create_static_preview(reference))
	return result



## 地面掉落和入库预览共用的手绘种袋，原点为袋底的落点。头像随库存物种替换。
class SeedPacket extends Node2D:
	## 原画的缝制布贴中心在整张贴图的 (47%, 67%)。
	const POUCH := preload("res://assets/home/ui/rewards/seed_pouch.png")
	## 袋底靠地，右侧叶子略长，按布贴中心而非外轮廓居中。
	const POUCH_RECT := Rect2(-34., -72., 72., 72.)
	## 供家园头像或备用卡面使用的布贴中心。
	const PORTRAIT_CENTER := Vector2(0., -24.)
	## 画芯最长边不压过布贴的缝线，单位为战场像素。
	const PORTRAIT_SIZE := 32.
	## 品质体现在地面光晕和品质文字上，保留原画本身的颜色。
	var tint := Color.WHITE
	## 优先使用家园烘焙肖像，不存在时由静态卡面子节点绘制。
	var portrait: Texture2D

	## 落地回弹和小尺寸预览都按缩放级别采样。
	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	## 把 [param preview] 的可见边界等比装进布贴，静态图的一帧图标独立于作战角色。
	func attach_static_portrait(preview: Node2D) -> void:
		if preview == null:
			return
		preview.transform = Transform2D.IDENTITY
		var bounds := Rect2() # 无法取得有效头像时保留原画布贴。
		for child: Node in preview.find_children("*", "Sprite2D", true, false): # 静态卡面按精灵的原始层次拼接。
			var sprite := child as Sprite2D # 藏起来的表情切片不参与取景。
			if not sprite.visible or sprite.texture == null:
				continue
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var shape := sprite.get_rect() # 自带精灵居中与贴图裁切。
			var place := sprite.global_transform # 场景未装配时以其静态预览根为坐标原点。
			var corners := [shape.position, Vector2(shape.end.x, shape.position.y), shape.end,
				Vector2(shape.position.x, shape.end.y)] # 包括横向反转和旋转后的边界。
			var region := Rect2(place * corners[0], Vector2.ZERO) # 从第一角开始累积。
			for point: Vector2 in corners: # 旋转后任意角可能出现在边界。
				region = region.expand(place * point)
			bounds = bounds.merge(region) if bounds.has_area() else region
		if not bounds.has_area():
			preview.free()
			return
		var factor := PORTRAIT_SIZE / maxf(bounds.size.x, bounds.size.y) # 两种肖像来源都按布贴的同一尺寸取景。
		preview.position = PORTRAIT_CENTER - bounds.get_center() * factor
		preview.scale = Vector2.ONE * factor
		add_child(preview)

	## 只合成位图。布贴上保留真实植物的原始宽高比。
	func _draw() -> void:
		draw_texture_rect(POUCH, POUCH_RECT, false)
		if portrait != null:
			var source := portrait.get_size() # 家园裁切图的原始画幅。
			var extent := source * (PORTRAIT_SIZE / maxf(source.x, source.y)) # 统一画芯尺寸。
			draw_texture_rect(portrait, Rect2(PORTRAIT_CENTER - extent * .5, extent), false)


## 仅用于表现的种荚。飞行与落地由一次补间推进，静置后复用最终绘制结果。
class SeedDrop extends Node2D:
	## 原战场常用的抛出节奏，单位秒。
	const FLIGHT_SECONDS := .55
	## 种荚着地、回弹和光点退场的秒数。
	const LAND_SECONDS := .47
	## 战场上各颗种荚共用的柔边光斑，仅为阴影与品质色着色。
	static var _soft_disc: GradientTexture2D
	## 从根节点的落点平移、翻转的种荚。
	var _packet: SeedPacket
	## 种荚下方的品质短签，落地后始终可见。
	var _rank: Label
	## 对相机画布换算过的相对起点。
	var _origin := Vector2.ZERO
	## 抛物线相对起止连线的局部抬升。
	var _rise := Vector2.ZERO
	## 飞行帧的归一化时间，用于采样荚壳身后的尾光。
	var _flight := 0.
	## 落地光环与回弹的归一化时间。
	var _impact := 0.

	## 从 [param origin] 到根节点抛出 [param packet]。[param rise] 约定为抛物线顶点，[param font] 与 [param rank] 用于品质签。
	func launch(packet: SeedPacket, font: Font, rank: String, origin: Vector2, rise: Vector2) -> void:
		_packet = packet
		_origin = origin
		_rise = rise
		add_child(_packet)
		_rank = Label.new() # 世界坐标短签保持触摸穿透，并按当前语言决定宽度。
		_rank.text = rank
		_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rank.add_theme_font_override(&"font", font)
		_rank.add_theme_font_size_override(&"font_size", 15)
		_rank.add_theme_color_override(&"font_color", _packet.tint.lightened(.12))
		_rank.add_theme_color_override(&"font_outline_color", Color("#24190ff0"))
		_rank.add_theme_constant_override(&"outline_size", 4)
		add_child(_rank)
		_rank.size = _rank.get_combined_minimum_size().max(Vector2(43., 17.))
		_rank.position = Vector2(-_rank.size.x * .5, 1.)
		_rank.modulate.a = 0.
		_fly(0.)
		var flight := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) # 阶段结算停住战斗时，种荚仍完成回弹。
		flight.tween_method(_fly, 0., 1., FLIGHT_SECONDS)
		flight.tween_callback(SoundManager.play_other_SFX.bind(&"home_seed_land"))
		flight.tween_method(_land, 0., 1., LAND_SECONDS)

	## 随关卡结果退场，已暂停的续战检查点仍可完成淡出。
	func retire() -> void:
		remove_from_group(DROP_GROUP) # 续战弹窗快速切至奖杯时，同一个种荚只淡出一次。
		var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) # 不追加位移，保留落点。
		fade.tween_property(self, "modulate:a", 0.0, .20)
		fade.tween_callback(queue_free)

	## 按 [param phase] 的飞行进度抛出种荚。方向来自起止点，荚壳在着地前回正。
	func _fly(phase: float) -> void:
		_flight = phase
		_packet.position = _flight_position(phase)
		_packet.rotation = signf(-_origin.x) * (.56 * sin(phase * PI) - .30 * (1. - phase))
		_packet.scale = Vector2.ONE * lerpf(.37, 1., smoothstep(0., .42, phase))
		_packet.modulate.a = smoothstep(0., .16, phase)
		queue_redraw()

	## 求 [param phase] 对应的抛物线位置。尾光与种荚共享同一条轨迹。
	func _flight_position(phase: float) -> Vector2:
		return _origin * (1. - phase) + _rise * (4. * phase * (1. - phase))

	## 按 [param phase] 推进压缩与短回弹。品质签随种荚落稳淡入。
	func _land(phase: float) -> void:
		var compress := sin(PI * clampf(phase / .31, 0., 1.)) # 荚壳接触地面时轻压半拍。
		var rebound := sin(PI * clampf((phase - .12) / .64, 0., 1.)) # 一次短回弹给荚壳重量感。
		_packet.position.y = -8. * rebound
		_packet.rotation = -.12 * rebound
		_packet.scale = Vector2(1. + .12 * compress - .02 * rebound, 1. - .16 * compress + .04 * rebound)
		var reveal := smoothstep(.17, .64, phase) # 短签在回弹后出现，避免飞行中有两处视觉焦点。
		_rank.modulate.a = reveal
		_rank.position.y = lerpf(6., 1., reveal)
		_impact = phase
		queue_redraw()

	## 合成柔边接地影、品质光和单次飞落特效，静置后仅保留前两层。
	func _draw() -> void:
		if _packet == null:
			return
		var soft := _soft_texture() # 阴影和光晕复用同一张柔边遮罩。
		var contact := smoothstep(.46, 1., _flight) # 接地影随种荚接近地面而成形。
		draw_texture_rect(soft, Rect2(-43., -11., 86., 21.), false, Color(0.06, 0.10, 0.12, .72 * contact))
		var aura := lerpf(.25, .67, contact * (1. - _impact)) * _packet.modulate.a # 着地瞬间亮起，停稳后留下轻微品质光。
		draw_texture_rect(soft, Rect2(_packet.position + Vector2(-55., -82.), Vector2(110., 106.)),
			false, Color(_packet.tint, aura))
		if _flight < 1.:
			_draw_trail()
		elif _impact > 0. and _impact < 1.:
			_draw_impact()

	## 在种荚身后取前三个飞行位置，画短暂的细小尾光。
	func _draw_trail() -> void:
		var energy := 1. - smoothstep(.62, .98, _flight) # 尾光在落地之前收束。
		for index: int in 3: # 越早的采样越暗、越小，给主体留出清楚的剪影。
			var age := float(index + 1) # 以当前帧为起点向前采样的步数。
			var sample := maxf(0., _flight - .078 * age) # 短尾光和抛物线同向。
			var alpha := energy * smoothstep(.03, .20, sample) * (1. - age * .20) # 抛出点不凭空留下静止粒子。
			var point := _flight_position(sample) + Vector2(signf(_origin.x) * 17., -31. - 4. * age) # 掠过荚壳背光一侧。
			_draw_glint(point, 4.8 - age * .85, Color(_packet.tint.lightened(.38), alpha))

	## 一圈贴地光随接触向外展开，品质色的光屑形成两道短弧。
	func _draw_impact() -> void:
		var energy := (1. - _impact) * (1. - _impact) # 第一拍最亮，随后迅速让位给静态荚壳。
		var radius := lerpf(19., 51., sqrt(_impact)) # 扩散外缘在可视边距内。
		draw_set_transform(Vector2(0., -1.), 0., Vector2(1., .25))
		draw_arc(Vector2.ZERO, radius, .14, TAU - .14, 42, Color(_packet.tint.lightened(.31), .86 * energy), 1.9, true)
		draw_set_transform(Vector2.ZERO)
		for index: int in 6: # 两侧各三颗光屑，正面肖像保持清楚。
			var lane := float(index % 3) # 各弧道有不同飞行高度。
			var side := -1. if index < 3 else 1. # 光屑沿地面向两边飞散。
			var x := side * (19. + (20. + lane * 5.) * sqrt(_impact)) # 外缘与地面光环保持接近。
			var y := -5. - (12. + lane * 9.) * sin(pow(_impact, .66) * PI) # 飞起后回落到种荚脚边。
			var sparkle := Color(_packet.tint.lerp(Color("#fff1c8"), .58), .93 * energy) # 保持暖色高光和品质色的关联。
			_draw_glint(Vector2(x, y), (3.2 + lane * .6) * (1. - .66 * _impact), sparkle)

	## 在 [param center] 绘制半高为 [param size] 的四角星光。[param ink] 控制颜色与衰减。
	func _draw_glint(center: Vector2, size: float, ink: Color) -> void:
		var tip := size * .72 # 横稍短、纵稍长，缩小后仍能和圆形硬币区分。
		var bevel := size * .22 # 凹进的四角形成尖锐的星光轮廓。
		draw_colored_polygon(PackedVector2Array([center + Vector2(0., -size), center + Vector2(bevel, -bevel),
			center + Vector2(tip, 0.), center + Vector2(bevel, bevel), center + Vector2(0., size),
			center + Vector2(-bevel, bevel), center + Vector2(-tip, 0.), center + Vector2(-bevel, -bevel)]), ink)

	## 返回共享的径向遮罩，最外圈完全透明。
	static func _soft_texture() -> GradientTexture2D:
		if _soft_disc == null:
			var gradient := Gradient.new() # 中间色标控制半影宽度，避免色光出现硬边。
			gradient.set_color(1, Color(1., 1., 1., 0.))
			gradient.set_color(0, Color.WHITE)
			gradient.add_point(.47, Color(1., 1., 1., .36))
			_soft_disc = GradientTexture2D.new()
			_soft_disc.width = 64
			_soft_disc.height = 64
			_soft_disc.gradient = gradient
			_soft_disc.fill = GradientTexture2D.FILL_RADIAL
			_soft_disc.fill_from = Vector2(.5, .5)
			_soft_disc.fill_to = Vector2(1., .5)
		return _soft_disc
