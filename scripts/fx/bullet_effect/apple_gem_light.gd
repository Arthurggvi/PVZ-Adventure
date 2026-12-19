## 一颗宝石在角色平面与地面的两次投影。只有原生点光参与画布光照，自身没有可见图元。
extends Node2D

## 原生点光与断面内部透光共用同一衰减纹理，直径按点光缩放还原。
const SIZE := 256
## 最后一束折射光熄灭的战斗秒数。
const DURATION := 0.44
## 地面投影只使用自己的遮挡通道，不改变场上其他演出灯。
const GROUND_MASK := 1 << 19
## 只有未自带材质的普通棋盘才需要补充表面受光响应。
const GROUND_SHADER := preload("res://shaders/adventure/apple_gem_ground.gdshader")
## 暗场关卡已经有可见性光场时，沿用其遮挡投影协议。
const LightField = preload("res://scripts/battle/environment/battle_visibility_light_field.gd")
## 第一次发射宝石弹时才创建衰减纹理。
static var _falloff: GradientTexture2D
## 单位脚印随真实影子拉伸，用于原生点光的软阴影。
static var _footprint: OccluderPolygon2D

## 只照亮主画布上的植物、敌人和碎晶。
var _actors := PointLight2D.new()
## 地面在独立背景画布上，光心沿用弹影的垂足。
var _floor := PointLight2D.new()
## 仅同一战场、同一物理步内的爆心共享脚点枚举，随最后一盏灯回收。
var _shadows: ShadowPass
## 名义格距，用于统一不同棋盘的衰减长度。
var _span: float
## 命中时光源相对棋盘地面的高度，单位世界像素。
var _height := 0.0
## 仅在当前战场提供暗场投影时登记，永不参与玩法光照结算。
var _field: LightField
## 暴雨环境中供雨线和水滴感光的同源参数。
var _weather: WeatherLightSource

## 同一张原画只接入一次逐灯材质。最后一颗宝石离场后撤回，尊重关卡中途切换的新材质。
class GroundSurface extends ShaderMaterial:
	## 共享该地表的宝石光源数。
	var users := 0

	## 释放 [param terrain] 上的一次使用。关卡先退出或改装原画时不回写。
	func release(terrain: Sprite2D) -> void:
		users -= 1
		if users == 0 and is_instance_valid(terrain) and terrain.material == self:
			terrain.material = null

## 一次齐射的脚点候选。所有灯仍各自投影，只将彼此重叠的脚印登记一次。
class ShadowPass extends RefCounted:
	## 最后一盏同批投影灯离场时释放该批脚印。
	signal finished
	## 同一物理步内只读一次棋盘；战场退出后不跨局保存。
	var frame := Engine.get_physics_frames()
	## 邻近任一爆心后即可移出，不必再尝试剩余光源。
	var pending: Array[Character000Base] = []
	## 仍在产生真实软阴影的灯数。
	var lights := 0

	## [param game] 是当前战场，多格植物只记录主格。
	func _init(game: MainGameManager) -> void:
		for cell: PlantCell in game.board.cells(): # 叠种按原有活株协议枚举。
			for plant: Plant000Base in cell.living_plants(): # 无法投影的角色在实际使用时跳过。
				if plant.plant_cell == cell:
					pending.append(plant)
		pending.append_array(game.zombie_manager.all_zombies_1d)

	## 每个被释放的投影灯仅通知一次，剩余灯继续使用同一批遮挡。
	func release() -> void:
		lights -= 1
		if lights == 0:
			finished.emit()

## 同一角色一次只挂一份脚印，重叠的地面灯全部熄灭后回收。
class Contact extends LightOccluder2D:
	## 仍需该脚印的撞击次数。
	var users := 0

	## 由一次撞击光源的退场信号调用，角色先退场时连接由引擎解除。
	func release() -> void:
		users -= 1
		if users == 0:
			queue_free()

## [param tint] 为矿物透射色，[param pitch] 是世界坐标下的格距。两个接收平面之间的画布不参与受光。
func _init(tint: Color, pitch: Vector2) -> void:
	_span = maxf(1.0, (pitch.x + pitch.y) * 0.5)
	if _falloff == null:
		var curve := Gradient.new() # 近场光源有有限面积，远场按距离平方平滑衰减至零。
		curve.offsets = PackedFloat32Array([0.0, 0.13, 0.27, 0.44, 0.65, 0.84, 1.0])
		curve.colors = PackedColorArray([Color.WHITE, Color("ededed"), Color("b4b4b4"),
			Color("696969"), Color("303030"), Color("0b0b0b"), Color.BLACK])
		curve.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		_falloff = GradientTexture2D.new()
		_falloff.width = SIZE
		_falloff.height = SIZE
		_falloff.fill = GradientTexture2D.FILL_RADIAL
		_falloff.fill_from = Vector2(0.5, 0.5)
		_falloff.fill_to = Vector2(1.0, 0.5)
		_falloff.gradient = curve
	for lamp: PointLight2D in [_actors, _floor]: # 身体受光与地表投光共享同一条衰减曲线。
		lamp.texture = _falloff
		lamp.color = tint
		lamp.energy = 0.0
		lamp.range_layer_min = 0
		lamp.range_layer_max = 0
		add_child(lamp)
	_actors.range_z_max = 4000 # 保留上层掉落阳光和演出原色。

## 晶体内部光程采样使用场上点光的原始透镜，边缘外不透光。
static func lens() -> GradientTexture2D:
	return _falloff

## 返回实际角色平面点光的世界坐标、高度和直径，供翻滚中的断面计算光程。
func emitter() -> Vector4:
	var center := _actors.global_position # 与角色收到的点光共用光心，兼容换行与移盘。
	return Vector4(center.x, center.y, _actors.height, SIZE * _actors.texture_scale)

## 返回当前光色乘实际能量，熄灭后不留下常量补光。
func flux() -> Vector4:
	var power := _actors.color * _actors.energy # 与逐灯光照相同的 RGB 入射能量。
	return Vector4(power.r, power.g, power.b, 0.0)

## 只绑定当前战场的地面，预览或无地面的场景不向其他画布漏光。
func _ready() -> void:
	var game: MainGameManager = Global.main_game # 光源与实际接收面必须在同一视口。
	var background := game.get_node_or_null(^"CanvasLayerBG") as CanvasLayer if is_instance_valid(game) else null # 主战场地表层。
	_floor.enabled = background != null and background.get_viewport() == get_viewport()
	if _floor.enabled:
		_floor.range_layer_min = background.layer
		_floor.range_layer_max = background.layer
		var terrain := background.get_node_or_null(^"Background") as Sprite2D # 普通地图的原画，关卡专属材质保留其原有光照。
		if terrain != null and terrain.texture != null and not terrain.use_parent_material:
			var surface := terrain.material as GroundSurface # 同一批飞行与碎裂共享接收面。
			if terrain.material == null:
				surface = GroundSurface.new()
				surface.shader = GROUND_SHADER
				terrain.material = surface
			if surface != null:
				surface.users += 1
				tree_exiting.connect(surface.release.bind(terrain), CONNECT_ONE_SHOT)

## 只把飞行果体和爆心交给已有环境，不为单块碎屑额外点亮整片雨幕或暗场。
## [param height_px] 是首次登记时的光源高度，单位世界像素。
func bind_environment(height_px: float) -> void:
	if not _floor.enabled:
		return
	var game: MainGameManager = Global.main_game # 只使用本局已创建的环境组件。
	var lens := game.get_node_or_null(^"WeatherLens") as WeatherLensController # 没有雨幕时不创建额外光场。
	if lens != null and lens.get_light_field_texture() != null:
		_weather = WeatherLightSource.new()
		_weather.color = _actors.color
		lens.register_light_emitter(_actors, _weather)
		_actors.tree_exiting.connect(lens.unregister_light_emitter.bind(_actors), CONNECT_ONE_SHOT)
	_field = game.get_node_or_null(^"ChurchLighting/LightField") as LightField
	if _field != null:
		_field.register_light(_actors, LightField.Tone.WHITE, _span * 1.7, Vector2.ZERO,
			_floor, maxf(height_px, 8.0), _span * 0.19, 0.0, false, false)
		_actors.tree_exiting.connect(_field.unregister_light.bind(_actors.get_instance_id()), CONNECT_ONE_SHOT)

## 天气与暗场读取与画布点光同一时刻的能量。静止、暂停和退场不会独立计时。
func _sync_environment() -> void:
	if _weather != null:
		_weather.intensity = _actors.energy
		_weather.radius_px = _actors.texture_scale * SIZE * 0.5
	if is_instance_valid(_field):
		_field.set_light_intensity(_actors.get_instance_id(), LightField.Tone.WHITE, _actors.energy)

## [param height_px] 是弹体到地面垂足的距离。[param intensity] 是光源相对强度，碎晶翻面时改变。
## 地面光心跟踪弹影，角色按半格身高接光，避免高抛的苹果扫亮相隔数行的单位。
func flight(height_px: float, intensity: float = 1.0) -> void:
	var altitude := maxf(height_px, 0.0) / _span # 格距归一化的离地高度。
	var clearance := maxf(0.0, altitude - 0.54) # 从植物和僵尸躯干到果体的相对高度。
	_actors.position.y = clearance * _span
	_actors.height = _span * (0.31 + clearance)
	_actors.texture_scale = _span * (1.62 + minf(1.5, clearance)) / SIZE
	_actors.energy = intensity * 0.42 / (1.0 + 0.68 * clearance * clearance)
	_floor.position.y = altitude * _span
	_floor.height = maxf(8.0, _floor.position.y)
	_floor.scale = Vector2(1.0, 0.71)
	_floor.texture_scale = _span * (1.84 + minf(1.6, altitude * 0.79)) / SIZE
	_floor.energy = intensity * 1.93 / (1.0 + 0.52 * altitude * altitude)
	_sync_environment()

## [param height_px] 固定碰撞帧的离地高度。只在强光阶段向附近实体的真实脚点申请遮挡。
func begin_impact(height_px: float) -> void:
	_height = maxf(height_px, 0.0)
	_floor.position.y = _height
	_floor.scale = Vector2(1.0, 0.74)
	bind_environment(_height)
	impact(0.0)
	if not _floor.enabled:
		return
	var game: MainGameManager = Global.main_game # 使用地表光所在的同一张战场。
	_floor.shadow_item_cull_mask = GROUND_MASK
	_floor.shadow_filter = Light2D.SHADOW_FILTER_PCF13
	_floor.shadow_filter_smooth = 3.0
	_floor.shadow_enabled = true
	if _footprint == null:
		var points := PackedVector2Array() # 按本地单位圆构造单面脚印，圆内的光源可向外透出。
		for i: int in 12: # 每个边段为 30 度。
			points.append(Vector2.from_angle(TAU * i / 12.0))
		_footprint = OccluderPolygon2D.new()
		_footprint.polygon = points
		_footprint.cull_mode = OccluderPolygon2D.CULL_CLOCKWISE
	_shadows = game.get_meta(&"apple_shadow_pass", null) as ShadowPass if game.has_meta(&"apple_shadow_pass") else null
	if _shadows == null or _shadows.frame != Engine.get_physics_frames():
		_shadows = ShadowPass.new(game)
		game.set_meta(&"apple_shadow_pass", _shadows)
		_clear_pass.call_deferred(game, _shadows)
	_shadows.lights += 1
	tree_exiting.connect(_shadows.release, CONNECT_ONE_SHOT)
	var center := _floor.global_position # 投影灯位，不受果体自转影响。
	var range_squared := _span * _span * 6.25 # 仅考虑原有两格半范围内的脚点。
	for i: int in range(_shadows.pending.size() - 1, -1, -1): # 已登记的脚印从候选尾部交换移除。
		var actor := _shadows.pending[i] # 角色可能在上一枚苹果结算中退场。
		if not is_instance_valid(actor) or not is_instance_valid(actor.shadow):
			continue
		var foot := actor.shadow # 保留真实的斜坡、换行及落地状态。
		if not foot.is_visible_in_tree() or foot.texture == null or foot.global_position.distance_squared_to(center) > range_squared:
			continue
		_cast(foot)
		_shadows.pending[i] = _shadows.pending.back()
		_shadows.pending.pop_back()

## [param game] 只持有本步的候选 [param batch]，提交后立刻撤销索引，后续物理步重新读取活株。
static func _clear_pass(game: MainGameManager, batch: ShadowPass) -> void:
	batch.pending.clear()
	if is_instance_valid(game) and game.get_meta(&"apple_shadow_pass", null) == batch:
		game.remove_meta(&"apple_shadow_pass")

## [param foot] 是当前角色的原生贴地影子，决定遮挡的宽度和运动。
func _cast(foot: Sprite2D) -> void:
	var caster := foot.get_node_or_null(^"GemContact") as Contact # 多路齐射共用同一份遮挡。
	if caster == null or caster.is_queued_for_deletion():
		caster = Contact.new()
		caster.name = &"GemContact"
		caster.occluder = _footprint
		caster.occluder_light_mask = GROUND_MASK
		caster.sdf_collision = false
		caster.position = foot.get_rect().get_center()
		caster.scale = foot.get_rect().size * Vector2(0.31, 0.26)
		foot.add_child(caster)
	caster.users += 1
	_shadows.finished.connect(caster.release, CONNECT_ONE_SHOT)

## [param age] 是命中后的战斗秒数。晶体解体后光源逐渐落向地面。
func impact(age: float) -> void:
	var fall := smoothstep(0.035, DURATION, age) # 破碎后晶体重心下沉。
	var height := _height * (1.0 - fall) # 角色平面和垂足之间的世界距离。
	var spread := 1.0 - exp(-age * 21.0) # 碎片张开后受光区域扩大。
	var power := 0.53 * exp(-17.0 * age) + 0.47 * (1.0 - fall) # 接触闪光与随碎片退去的余光。
	var radius := _span * (1.22 + spread * 0.62) # 对应棋盘上溅射范围和外侧的衰减带。
	_actors.position.y = _height - height
	_actors.height = _span * (0.39 + 0.23 * spread)
	_actors.texture_scale = 2.0 * radius / SIZE
	_actors.energy = 0.61 * power
	_floor.height = maxf(_span * 0.18, height)
	_floor.texture_scale = 2.0 * (radius + height * 0.35) / SIZE
	_floor.energy = 2.65 * power / (1.0 + 0.92 * height * height / (_span * _span))
	_sync_environment()
