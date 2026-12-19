## A11 起爆后的单次横向演出，保留真实弹体姿态并随战斗场景卸载。
extends Node2D

## 程序化火与暗烟共用同一材质和一张 128 × 128 无缝噪声。
const PLUME_MATERIAL: ShaderMaterial = preload("res://scripts/bullet/a11/a11_explosion_v2_plume_material.tres")
## 小型现有光斑提供面片几何，不复制原飞行纹理。
const PLUME_QUAD: Texture2D = preload("res://assets/adventure/zombies/cannon_turret/fx_flare.png")
## 可复用装甲纹理的碎片与火星批次。
const Debris = preload("res://scripts/bullet/a11/a11_explosion_v2_debris.gd")
## 局部外环与棋盘前扫共用瞬时压力几何。
const Pressure = preload("res://scripts/bullet/a11/a11_explosion_v2_pressure.gd")
## 受击格与接触首闪共用导弹提示绘制器。
const Feedback := preload("res://scripts/bullet/a11/a11_lane_feedback.gd")
## 保存原生三格结算的实际格子快照。
const PlantBlast := preload("res://scripts/bullet/a11/a11_plant_blast.gd")
## 视觉爆心相对于实际飞行 pivot 的素材像素偏移。
const CENTER := Vector2(20.0, 0.0)
## 与 A11 弹体在普通战斗画布上的深度一致。
const MOTION_Z := 260
## 粒子和烟尘都在此之前变为透明。单位为战斗秒。
const LIFETIME := 1.60
## 末格稍晚于首格展开，格线清完才停止提交几何。
const TILE_FEEDBACK_LIFE := 0.56
## 每个 Bullets 容器独立统计的活跃装甲及火星上限。
const DETAIL_LIMIT := 160
## 计数随本次战斗容器销毁，不在不同关卡间共享。
const DETAIL_KEY := &"a11_explosion_v2_details"

## 从起爆事件开始推进的有效战斗秒。
var _age := 0.0
## 爆点处的环境风在素材轴系中的速度，单位为素材像素每秒。
var _wind_local := Vector2.ZERO
## 世界重力经过相同的逆线性变换，单位为素材像素每秒平方。
var _gravity_local := Vector2.ZERO
## 实例外观随机种子，与战斗随机序列独立。
var _seed_value: int
## 当前画质档位，仅影响可见碎片与火星预算。
var _reduced := false
## 噪声和断弧共享的稳定初相，范围为 0 到 1。
var _phase := 0.0
## 唯一一个火烟面片，不使用屏幕纹理或额外缓冲。
var _plume: Sprite2D
## 只在金属与火星有槽时存在。
var _debris: Debris
## 当前节点占用本战斗的细节槽数量。
var _reserved := 0
## 真实命中接触位置，未提供前扫时为无穷。
var _impact_from := Vector2.INF
## 最远受伤边缘的当帧世界坐标，与命中点同高。
var _impact_to := Vector2.INF
## 逆变换只在世界坐标前扫绘制时使用，隔离美术摆动。
var _world_to_art := Transform2D.IDENTITY
## 从真实接触点转换的素材坐标，分离弹体碎片仍使用原飞行姿态。
var _burst_center := CENTER
## 命中当帧的实际受击格，用于在爆炸前沿下方标记范围。
var _tiles: Array[Rect2] = []


## 在 [param world] 下保留 [param pose] 的世界位置、X 轴及缩放并播放一次。
## [param wind] 为爆点处世界像素每秒，[param seed_value] 只控制表现。
## [param reduced] 使用更少碎片和火星，主爆、压力前沿及烟尘仍然绘制。
## [param contact] 是世界接触点，[param footprint] 是结算返回的格子快照。
static func play(world: Node2D, pose: Transform2D, wind: Vector2, seed_value: int, reduced: bool = false,
		contact: Vector2 = Vector2.INF, footprint: PlantBlast.Footprint = null) -> void:
	if not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion():
		return
	var burst := new() # 放在真实战斗世界下，弹体清除不影响已生成的爆炸。
	var from_world: Transform2D = pose.affine_inverse() # 向量只换轴与比例，不应用爆心平移。
	burst.name = &"A11ExplosionV2"
	burst.process_mode = Node.PROCESS_MODE_PAUSABLE
	burst.z_index = MOTION_Z
	burst.transform = world.global_transform.affine_inverse() * pose
	burst._wind_local = from_world.basis_xform(wind.limit_length(220.0))
	burst._gravity_local = from_world.basis_xform(Vector2(0.0, 94.0))
	burst._seed_value = seed_value
	burst._reduced = reduced
	if contact.is_finite() and footprint != null:
		burst._impact_from = contact
		burst._impact_to = Vector2(footprint.forward_x, contact.y)
		burst._burst_center = from_world * contact
		burst._tiles = footprint.tiles
		burst._world_to_art = from_world
	world.add_child(burst)
	if burst.get_parent() != world:
		burst.free()


## 生成一张有共享材质的背层面片和有上限的碎片几何。
func _ready() -> void:
	var random := RandomNumberGenerator.new() # 不改变召唤、命中及场景的战斗随机状态。
	random.seed = _seed_value
	_phase = random.randf()
	_plume = Sprite2D.new()
	_plume.name = &"Plume"
	_plume.texture = PLUME_QUAD
	_plume.material = PLUME_MATERIAL
	_plume.show_behind_parent = true
	add_child(_plume)
	_sync_plume()
	_reserve_details(random)


## 由 [param random] 确定可保留的细节，优先分配辨识度高的主要装甲。
func _reserve_details(random: RandomNumberGenerator) -> void:
	var layer: Node = get_parent() # 每个战斗容器独立执行并发预算。
	var previous: int = int(layer.get_meta(DETAIL_KEY, 0)) # 已开始且还没吹散的装甲与火星。
	var spare: int = maxi(0, DETAIL_LIMIT - previous) # 并发超限时每个真实爆点仍显示火流和压力波。
	var full: bool = not _reduced and spare >= 86 # 给后续爆点优先留出装甲槽。
	var fragments: int = mini(9 if full else 6, spare) # 前缀裁片包含红尖、喷口、徽章和斜纹。
	var sparks: int = mini(18 if full else 7, maxi(0, spare - fragments - 28)) # 先压火星，保留下一批装甲。
	_reserved = fragments + sparks
	if _reserved == 0:
		return
	layer.set_meta(DETAIL_KEY, previous + _reserved)
	_debris = Debris.new()
	_debris.configure(fragments, sparks, random, _wind_local, _gravity_local)


## 余烬和碎片隐去或关卡清理时，立即归还当前节点占用的槽。
func _release_details() -> void:
	if _reserved == 0:
		return
	var layer: Node = get_parent() # 退出树通知先于父节点解绑。
	if is_instance_valid(layer):
		var remaining: int = int(layer.get_meta(DETAIL_KEY, 0)) - _reserved # 扣除当前爆点的预分配数量。
		if remaining > 0:
			layer.set_meta(DETAIL_KEY, remaining)
		else:
			layer.remove_meta(DETAIL_KEY)
	_reserved = 0
	_debris = null


## [param delta] 随战斗暂停与倍速推进，超过寿命后自动回收。
func _process(delta: float) -> void:
	var previous: float = _age # 前沿或碎片退出时再提交一次空几何。
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	_sync_plume()
	var draw_until: float = Debris.LIFETIME if _debris != null else TILE_FEEDBACK_LIFE # 兼容档也把范围描线完整淡出。
	if previous < draw_until:
		queue_redraw()
	if _age >= Debris.LIFETIME:
		_release_details()


## 根据时间扩张可见面片，晚期烟尘会被实际关卡风吹离爆心。
func _sync_plume() -> void:
	var size := Vector2(lerpf(545.0, 1830.0, 1.0 - exp(-13.8 * _age)),
		lerpf(114.0, 695.0, 1.0 - exp(-9.2 * _age))) # 横向先喷展，火团和烟边随后卷厚。
	var capture: float = _age * smoothstep(0.042, 0.49, _age) # 烟尘逐步转为环境风输运。
	var surge := Vector2(112.0 * smoothstep(0.020, 0.24, _age), 0.0) # 卷流通过弹头轴线向前撕开，初始爆心保持原位。
	_plume.position = _burst_center + surge + (_wind_local * 0.41 - _gravity_local * 0.071) * capture
	_plume.scale = size / PLUME_QUAD.get_size()
	var shear: Vector2 = (_wind_local / 630.0).limit_length(1.0) # 材质内的无量纲风剪输入。
	_plume.set_instance_shader_parameter(&"flow", Vector4(_age, _phase, shear.x, shear.y))


## 先绘装甲再叠爆压；棋盘前扫在世界坐标中取样真实伤害段。
func _draw() -> void:
	if _debris != null and _age < Debris.LIFETIME:
		_debris.draw(self, _age)
	if _age < Pressure.LIFETIME:
		Pressure.draw_local(self, _burst_center, _age, _phase)
	if _impact_from.is_finite() and _age < TILE_FEEDBACK_LIFE:
		draw_set_transform_matrix(_world_to_art)
		Feedback.draw_impact_tiles(self, _tiles, _age)
		if _age < 0.155:
			Feedback.draw_contact(self, _impact_from, _age)
		if _age < Pressure.SWEEP_LIFETIME:
			Pressure.draw_sweep(self, _age, _impact_from, _impact_to)
		draw_set_transform_matrix(Transform2D.IDENTITY)


## 主动退场时，与正常消散共享同一条清理路径。
func _exit_tree() -> void:
	_release_details()
