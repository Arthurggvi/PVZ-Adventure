## 霓虹激荡。地面波纹按甲板透视铺开，空中的弧形水幕和光滴共用一次实例绘制。
## 只在落锤时读取地块，音乐、粒子和延迟都不会驱动战斗判定。
extends Node2D

## 湿甲板上的冲击波、折光和落水余纹。
const GROUND := preload("res://shaders/adventure/urban_neon_wave.gdshader")
## 弧形喷流和脱离水幕的亮滴。
const FOUNTAIN := preload("res://shaders/adventure/urban_neon_fountain.gdshader")
## 与白爵士舞台共用《辉煌》原曲的低、中、高频和瞬态数据。
const SCORE := preload("res://assets/adventure/midnight_city/cinema/marquee_score.tres")
## 最迟一束光滴落地并淡出所需的战斗秒数。
const DURATION := 1.04
## 中心五对喷流每道最多带六滴，外圈每格三道各带四滴。
const CAPACITY := 10 * 7 + 8 * 3 * 5
## 地面的局部四角，顺序为左上、右上、右下、左下。
const CORNERS := [Vector2(-0.5,-0.5), Vector2(0.5,-0.5), Vector2(0.5,0.5), Vector2(-0.5,0.5)]
## 逐格记录实际四角。播放期间无需继续持有地块节点。
var _quads: Array[PackedVector2Array] = []
## 以命中格为原点的连续格坐标，跨格波纹在边界处连续。
var _coords: Array[PackedVector2Array] = []
## 喷泉独立的随机流，不消耗出怪、掉落或技能的随机数。
var _rng := RandomNumberGenerator.new()
## 仅在开始时写入各条抛物线的参数。
var _streams := MultiMesh.new()
## 实际使用的喷流及水滴数量。
var _used := 0
## 本次下砸的地面材质，时间及音乐参数独立。
var _pool := ShaderMaterial.new()
## 本次下砸的空中材质。
var _spray := ShaderMaterial.new()
## 已过战斗秒数，随暂停和倍速推进。
var _age := 0.0
## 平滑后的低频起伏与高频闪光。
var _levels := Vector2.ZERO

## 在 [param center] 点火，只在 [param cells] 的有效地块上布置喷口。
## 节能模式保留波峰与扇形水幕，减少伴随光滴。
func play(center: PlantCell, cells: Array[PlantCell]) -> void:
	z_index = 250
	global_position = center.get_global_rect().get_center()
	var reduced: bool = Global.config_service.optional_rendering_disabled # 只减少外层装饰。
	var phase := _rng.randf_range(0.0, TAU) # 一次落锤共享一个旋转相位，保留成对喷流的节律。
	_pool.shader = GROUND
	_pool.set_shader_parameter(&"phase", phase)
	material = _pool
	_spray.shader = FOUNTAIN
	var strip := QuadMesh.new() # 轴向细分的单条光带，在顶点着色器中沿抛物线展开。
	strip.subdivide_depth = 23
	_streams.transform_format = MultiMesh.TRANSFORM_2D
	_streams.use_custom_data = true
	_streams.use_colors = true
	_streams.mesh = strip
	_streams.instance_count = CAPACITY
	var bounds := Rect2() # 包含最高喷流及两侧甩出的光滴，防止屏幕边缘误裁。
	var covered: Array[Vector2i] = [] # 只向本次真正命中的相邻列展开长弧。
	for slot: PlantCell in cells: # 棋盘边缘和空洞处改用短弧。
		covered.append(slot.row_col)
	for cell: PlantCell in cells: # 地面几何直接取本次命中的投影四边形。
		var quad: PackedVector2Array = cell.board_definition.hit_polygon # 只有透视甲板提供四角。
		if quad.size() != 4:
			quad = PackedVector2Array([Vector2.ZERO, Vector2(cell.size.x, 0), cell.size, Vector2(0, cell.size.y)])
		quad = (global_transform.affine_inverse() * cell.get_global_transform()) * quad
		var offset := Vector2(cell.row_col.y - center.row_col.y, cell.row_col.x - center.row_col.x) # 列、行转成横、纵。
		var uv := PackedVector2Array() # 每个地块共用落点的格坐标系。
		for corner: Vector2 in CORNERS: # 四角与地块顶点一一对应。
			uv.append(offset + corner)
		_quads.append(quad)
		_coords.append(uv)
		var base := (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25 # 投影后的喷口。
		var pitch := (quad[1].x - quad[0].x + quad[2].x - quad[3].x) * 0.5 # 以本格平均宽度为长度单位。
		bounds = bounds.merge(Rect2(base - Vector2(1.8, 2.4) * pitch, Vector2(3.6, 3.2) * pitch))
		var span := Vector2(1.0 if covered.has(cell.row_col + Vector2i.UP) else 0.32,
				1.0 if covered.has(cell.row_col + Vector2i.DOWN) else 0.32) # 行列坐标的第二分量代表左右。
		_fan(base, offset, pitch, phase, reduced, span)
	_streams.custom_aabb = AABB(Vector3(bounds.position.x, bounds.position.y, -1), Vector3(bounds.size.x, bounds.size.y, 2))
	_streams.visible_instance_count = _used
	var batch := MultiMeshInstance2D.new() # 所有水柱和碎光共用一次提交。
	batch.material = _spray
	batch.multimesh = _streams
	add_child(batch)
	_sync_light(0.0)
	queue_redraw()

## [param base] 为局部喷口，[param offset] 为格偏移，[param pitch] 为格宽。
## [param phase] 让波峰沿外圈轮转，[param reduced] 控制光滴密度，[param span] 限制左右长弧。
func _fan(base: Vector2, offset: Vector2, pitch: float, phase: float, reduced: bool, span: Vector2) -> void:
	if offset == Vector2.ZERO:
		for pair: int in range(5): # 中间最高，左右依次压低、张开，形成同一顶扇冠。
			var reach := 0.31 + pair * 0.258 # 两翼从直立水束展开到相邻格。
			var height := (1.62 - 0.235 * pair) * _rng.randf_range(0.94, 1.06) # 同一对共享弧顶高度。
			var tone := 0.98 if pair == 0 else (0.07 if pair % 2 == 1 else 0.69) # 招牌金、冰蓝和玫红。
			for side: float in [-1.0, 1.0]: # 两翼起势近乎对称，水雾各自散开。
				var flight := Vector2(reach * side * (span.x if side < 0.0 else span.y), _rng.randf_range(-0.17, 0.17)) # 相对喷口的落水位置。
				_jet(base, flight * pitch, height * pitch, 0.012 * pair, tone, 2 if reduced else 6)
		return
	var crest := sin(phase + offset.angle() * 2.0) # 两道对向的波峰随每次落锤改变方位。
	var delay := 0.116 * offset.length() + 0.019 * crest # 波先扫过十字，再托起四角。
	for nozzle: int in range(-1, 2): # 每处水扇的三束光错峰喷出。
		var lean := (0.94 if offset.x == 0.0 else 0.51) * nozzle - offset.x * (0.26 + 0.15 * crest) # 中排向两侧架桥，两翼反卷。
		lean = clampf(lean, -span.x, span.y)
		var flight := Vector2(lean, -0.17 * offset.y + _rng.randf_range(-0.12, 0.12)) # 光滴向相邻水幕收拢。
		var height := (0.91 + 0.22 * crest - 0.24 * absf(nozzle)) * _rng.randf_range(0.85, 1.08) # 外圈起伏。
		var tone := 0.08 if (nozzle == 0) == (crest > 0.0) else 0.68 # 峰谷交替换色。
		_jet(base + Vector2(nozzle * pitch * 0.043, 0), flight * pitch, pitch * height, delay + 0.035 * absf(nozzle), tone, 1 if reduced else 4)

## 自 [param base] 喷向 [param flight] 像素处，[param height] 为弧高，[param delay] 为起喷秒数。
## [param tone] 在霓虹色带上取色，[param drops] 颗光滴相对主流独立偏转。
func _jet(base: Vector2, flight: Vector2, height: float, delay: float, tone: float, drops: int) -> void:
	for i: int in range(drops + 1): # 第一片为连续水幕，其余为脱离的光滴。
		var tip := flight # 主束落点。
		var lift := height # 实际最高点。
		var start := delay # 小数为出发时刻，整数区分水幕、亮滴和折射星芒。
		var hue := tone # 水雾沿主束颜色小幅漂移。
		if i > 0:
			tip += Vector2(_rng.randf_range(-0.31, 0.31), _rng.randf_range(-0.19, 0.19)) * height
			lift *= _rng.randf_range(1.06, 1.26) if i == 2 else _rng.randf_range(0.56, 1.18)
			start += (2.0 if i == 1 else 1.0) + (0.0 if i == 2 else _rng.randf_range(0.0, 0.17))
			hue = 0.99 if i == 2 else clampf(hue + _rng.randf_range(-0.08, 0.08), 0.0, 1.0)
		_streams.set_instance_transform_2d(_used, Transform2D(0.0, base))
		_streams.set_instance_custom_data(_used, Color(tip.x, tip.y, lift, start))
		_streams.set_instance_color(_used, Color(hue, _rng.randf(), _rng.randf_range(0.25, 1.0)))
		_used += 1

## 读取 [param bus] 的立体声峰值，静音或缺少该总线时返回零，不添加混音器效果。
func _peak(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus) # 动态混音总线可能换位。
	if index < 0 or AudioServer.is_bus_mute(index):
		return 0.0
	var db := maxf(AudioServer.get_bus_peak_volume_left_db(index, 0), AudioServer.get_bus_peak_volume_right_db(index, 0)) # 当前峰值。
	return smoothstep(-34.0, -3.0, db)

## [param delta] 为本帧战斗秒数。只改变高度和光泽，不调节音乐或触发新的攻击。
func _sync_light(delta: float) -> void:
	var player := SoundManager.bgm_play # 使用舞台正在播放的原曲，保持与灯阵同步。
	var levels := Vector2.ZERO # 横轴为低音，纵轴为瞬态高光。
	if is_instance_valid(player) and player.playing and player.stream != null and player.stream.resource_path.ends_with("/midnight_city_boss.ogg"):
		var at := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() # 扣除设备延迟。
		var bands: Vector4 = SCORE.sample(maxf(0.0, at)) # 原曲四轨插值。
		levels = Vector2(bands.x * 0.65 + bands.w * 0.35, bands.z * 0.56 + bands.w * 0.44)
	else:
		levels.x = _peak(&"BGM")
	levels.y = maxf(levels.y, _peak(&"SFX"))
	_levels = levels if delta == 0.0 else _levels.lerp(levels, 1.0 - exp(-delta * 18.0))
	var cue := Vector3(_age, _levels.x, _levels.y) # 同一个时钟同步地面波纹与空中流光。
	_pool.set_shader_parameter(&"cue", cue)
	_spray.set_shader_parameter(&"cue", cue)

## [param delta] 为战斗秒数。末束落水后随整个实例批次一起释放。
func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	_sync_light(delta)

## 地面只提交一次投影几何，后续所有波面运动都由材质完成。
func _draw() -> void:
	for index: int in _quads.size(): # 空洞和边缘外没有面片。
		draw_colored_polygon(_quads[index], Color.WHITE, _coords[index])
