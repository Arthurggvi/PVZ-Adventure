## 原生星弹按发射快照取得转职能力，保留地形和防具碰撞入口。
extends BulletLinear000Base
class_name Bullet008Star

## 独立的弹色与命中效果。派生弹不调用植物的攻击回调。
enum Kind { GOLD, VIOLET, BLUE, RED }
## 同一攻击快照的卡牌词条。贯穿与流光只作用于普通星弹。
enum Trait { AIM = 1, PIERCE = 2, REFRACT = 4, STREAM = 8 }
## 保留画布原有的 64 段抗锯齿内外缘，无需重复拆分多边形。
const Disc := preload("res://scripts/fx/canvas_disc.gd")
## 原生和转职星弹把退场传给同一个战场画布。
const StarVisual = preload("res://scripts/adventure/research/starfruit_visual.gd")
## 从出射开始累计的游戏秒数。
const AIM_DELAY: float = 0.9
## 四个弹种按枚举使用共享的主色。
const TINTS := [Color(1.0, 0.76, 0.22), Color(0.77, 0.39, 1.0),
	Color(0.27, 0.82, 1.0), Color(1.0, 0.29, 0.39)]
## 网格使用八位顶点色。两百级覆盖原始百分比色与透明度，绘制时用浮点调制补回存储比例。
const PALETTE_UNIT := 200.0 / 255.0
## 还原紧凑色表。颜色先乘单位色再进入网格，画布与火炬的动态调制仍留在原节点。
const PALETTE_SCALE := Color.WHITE / PALETTE_UNIT
## 弹身深色星形轮廓，在草地、水和高亮效果上仍可辨认。
static var _edge: PackedVector2Array = _star_points(12.5, 6.0)
## 弹身主体形状，各星只改变颜色和画布旋转。
static var _face: PackedVector2Array = _star_points(10.6, 5.0)
## 不规则高光面在旋转时形成星形切面。
static var _facet := PackedVector2Array([Vector2(0,-9), Vector2(3,-2), Vector2(7,-2),
	Vector2(0,3), Vector2(-5,1), Vector2(-1,-2)])
## 原生星弹在自身局部坐标中的合并顶点，仅包含固定几何。
static var _face_vertices := PackedVector2Array()
## 按原透明混合顺序复用的星弹三角形索引。
static var _face_indices := PackedInt32Array()
## 四个基础星色和流光共用只读顶点色，不持有战场实例、材质或显存句柄。
static var _face_palettes: Dictionary[Color, PackedColorArray] = {}

## 战场容器拥有实际索敌和视觉收据。
var _runtime: Node2D
## 原战场、卡牌伤害和攻击来源的冻结快照。
var _shot: RepeaterShotContext
## 同一出手派生星弹时仍读取冻结的卡牌词条。
var _traits: int = 0
## 当前星弹类型。
var kind: Kind = Kind.GOLD
## 只有普通贯穿星使用接触时钟。
var _flow: bool = false
## 从弹口开始的瞄准倒数，负数表示已经执行或无需锁定。
var _aim_left: float = -1.0
## 只在状态或折射需要确认真正承伤者时写入回执。
var _receipt: Dictionary = {}
## 旧的重叠受击区可能同属一个角色，用当前接触集合去重。
var _contacts: Dictionary[int, bool] = {}
## 红星的引爆回调在同一颗巨星的全部溅射弹之间共享。
var _detonation: Dictionary
## 本弹主色，以及流光状态使用的同色拽尾。
var _tint: Color
## 原生杨桃显式启用退场，其他物种衍生的星弹继续使用自己的演出。
var _native_exit: bool = false
## 只保留已创建的共用画布，物理碰撞时无需挂载节点。
var _exit_visual: StarVisual
## 撞地通知内保存坡面的法线，用于使余光回溅至碰撞面外。
var _surface_normal: Vector2 = Vector2.ZERO
## 原生弹身在本弹就绪时缓存，物理更新不再查找节点路径。
@onready var _face_sprite: Sprite2D = $Body/BulletBody

## 配置 [param runtime]、[param shot]、[param traits] 和 [param color_kind]，红星共用 [param detonation]。
## [param visual] 已挂载于原战场，退场时无需再创建节点。
func configure_promotion(runtime: Node2D, shot: RepeaterShotContext, traits: int, color_kind: Kind,
		detonation: Dictionary, visual: StarVisual) -> void:
	_runtime = runtime
	_exit_visual = visual
	_shot = shot
	_traits = traits
	kind = color_kind
	_detonation = detonation
	_tint = TINTS[kind]
	if kind == Kind.RED and detonation.has("landing_targets"):
		_promotion_hit_ids = detonation["landing_targets"] # 两圈共享已结算坠落的名单，出射不会在碰撞体内立刻被吃光。
	if _traits & Trait.AIM:
		_aim_left = AIM_DELAY
	if kind == Kind.GOLD and (_traits & Trait.PIERCE) != 0:
		bullet_mode = BulletRegistry.AttackMode.Penetration
		max_attack_num = -1
		unique_target_hits = true
		_flow = (_traits & Trait.STREAM) != 0
	if _flow:
		_tint = Color(0.46, 0.99, 0.72)

## 蓝星是显式寒冰变种，其他颜色不受怒涛影响。
func is_cold_projectile() -> bool:
	return kind == Kind.BLUE or super()

## 原生杨桃在弹体入树前绑定 [param visual]，保留原弹身与旋转。
func enable_native_exit(visual: StarVisual) -> void:
	_native_exit = true
	_exit_visual = visual
	_tint = TINTS[Kind.GOLD]

## 从学校的待发快照恢复原生外观；不依赖母株或动画监听器。
func init_bullet(bullet_paras: Dictionary) -> void:
	super(bullet_paras)
	if bool(bullet_paras.get(E_InitParasAttr.NativeStarExit, false)) and is_instance_valid(Global.main_game):
		var bullets: Node2D = Global.main_game.bullets
		if is_instance_valid(bullets):
			enable_native_exit(StarVisual.for_bullets(bullets))

## 转职弹使用同样的受击区与影子，绘制命中时省去独立粒子节点和旋转 Tween。
func _ready() -> void:
	if (_native_exit or _runtime != null) and is_instance_valid(bullet_effect):
		bullet_effect.is_bullet_effect = false
	if _runtime == null:
		super()
		return
	is_rotate = false
	trigger_be_attack_sfx = false
	type_bullet_SFX = SoundManagerClass.TypeBulletSFX.Null
	super()
	_face_sprite.texture = null
	_face_sprite.draw.connect(_draw_face)
	body.draw.connect(_draw_trail)
	_face_sprite.queue_redraw()
	body.queue_redraw()

## [param delta] 为游戏步长。离手0.9秒后只执行一次最近邻重定向，之后保持直线弹道。
func _physics_process(delta: float) -> void:
	super(delta)
	if _runtime == null or is_queued_for_deletion():
		return
	if umbrella_homing:
		_aim_left = -1.0
	if _aim_left >= 0.0:
		_aim_left -= delta
		if _aim_left <= 0.000001:
			_aim_left = -1.0 # 无论是否找到目标，机会均已消费，不会重试。
			_runtime.redirect_star(self, _promotion_hit_ids)
	_face_sprite.rotation += delta * (9.0 if kind == Kind.BLUE else 6.2)

## [param world_point] 是唯一一次索敌时的真实受击点位置快照。
## 仅改变飞行方向，不持有目标引用，不跟随走位、死亡或换目标。
func redirect_toward(world_point: Vector2) -> bool:
	var desired: Vector2 = get_parent().to_local(world_point) - position # 与线性移动同空间。
	if not desired.is_finite() or desired.is_zero_approx():
		return false
	direction = desired.normalized()
	body.rotation = direction.angle()
	return true

## [param area] 为真实受击区。流光只将当前有接触的弹加入定频时钟。
func _on_area_2d_attack_area_entered(area: Area2D) -> void:
	if is_queued_for_deletion():
		return
	if _flow and _can_attack_character(area.owner as Character000Base):
		_runtime.track_flow(self)
	else:
		if area.owner is Slope:
			_surface_normal = area.owner.normal_vector_slope
		super(area)
		_surface_normal = Vector2.ZERO

## 向共用画布记录 [param cause] 所指的真实终点。物理碰撞和流光结算随本帧回收一起结束。
func _finish_projectile(cause: ExitCause) -> void:
	if _emitting_exit:
		return
	if is_instance_valid(_exit_visual) and not is_queued_for_deletion() and _exit_visual.can_show_exit(global_position):
		var host := get_parent() as Node2D # 弹体方向由真实容器坐标转换，不使用相机旋转。
		var heading: Vector2 = host.global_transform.basis_xform(direction).normalized() # 拖尾沿实际世界弹道。
		_exit_visual.add_projectile_exit(global_position, heading, _surface_normal, _face_sprite.global_rotation,
			_tint, _trail_length(), cause)
	super(cause)

## 原生护框限制和 [param check_lane] 保持有效，转职星不再攻击已转投植物的 [param enemy]。
func _can_attack_character(enemy: Character000Base, check_lane: bool = true) -> bool:
	return super(enemy, check_lane) and (_runtime == null or (not enemy.is_hypno \
		and (kind != Kind.RED or not _promotion_hit_ids.has(enemy.get_instance_id()))))

## 结算一次接触样本。返回是否仍有能结算的重叠目标。
## 流光每颗弹对每名目标最多两跳：100%及10%，避免按帧重复完整伤害。
var _flow_hit_counts: Dictionary[int, int] = {}

func tick_flow_contacts() -> bool:
	if not is_attack_active() or is_queued_for_deletion():
		return false
	_contacts.clear()
	for area: Area2D in area_2d_attack.get_overlapping_areas(): # 只走原生监控的真实接触列表。
		var target := area.owner as Character000Base # 多个碰撞形状归并到同一受击实体。
		if not _can_attack_character(target):
			continue
		var id: int = target.get_instance_id() # 同步伤害回调可能移除角色，先登记。
		if _contacts.has(id):
			continue
		_contacts[id] = true
		var hits: int = _flow_hit_counts.get(id, 0) # 本星对实际接触对象的已消费跳数。
		if hits >= 2:
			continue
		_flow_hit_counts[id] = hits + 1
		var original: int = attack_value # 命中后还原冻结弹值。
		attack_value = original if hits == 0 else roundi(original * 0.1)
		if attack_context != null:
			attack_value = attack_context.modify_damage(attack_value, target)
		last_impact_casualty = null
		var receipt: Variant = _impact_receipt() if torchwood_infusion != null else null
		if receipt is Dictionary:
			receipt.clear()
		_attack_enemy(target)
		attack_value = original
		note_torchwood_receipt(receipt)
		flush_torchwood_receipts()
		_shot.on_kill(last_impact_casualty)
	return not _contacts.is_empty()

## 流光的高频命中绕过每次受击闪白，仍沿用实际防具与代伤路径。
func _attack_zombie(zombie: Zombie000Base) -> void:
	if not _flow:
		super(zombie)
		return
	var armor: float = attack_context.armor_multiplier if attack_context != null else 1.0 # 与普通星同一防具倍率。
	last_impact_casualty = _apply_zombie_impact(zombie, bullet_mode, armor, Vector2i(0, -1))

## [param enemy] 保留僵王受击窗口，并在普通状态允许时叠加劣化或引爆值。
func _attack_enemy(enemy: Character000Base) -> void:
	super(enemy)
	if _runtime != null and is_instance_valid(enemy) and enemy is ZB000Base:
		_apply_status(enemy)

## [param zombie]、[param mode]、[param armor]、[param bonus] 交给防具路由；状态授予真正承伤者。
func _apply_zombie_impact(zombie: Zombie000Base, mode: BulletRegistry.AttackMode, armor: float,
		bonus: Vector2i) -> Zombie000Base:
	if _runtime == null:
		return super(zombie, mode, armor, bonus)
	if kind == Kind.GOLD and (_traits & (Trait.PIERCE | Trait.REFRACT)) == 0:
		return super(zombie, mode, armor, bonus)
	_receipt.clear()
	var casualty: Zombie000Base = HitTransaction.apply_zombie_damage(zombie, attack_value, mode,
		false, armor, bonus, _receipt) # 与原生一次命中的血池顺序一致。
	note_torchwood_receipt(_receipt)
	var struck: Variant = _receipt.get("recipient") # 盾卫代伤时取得实际收据。
	if is_instance_valid(struck):
		_apply_status(struck)
	return casualty

## 真实承伤的 [param target] 决定折射和状态。流光仅在每弹首次接触该目标时刷新演出与词条。
func _apply_status(target: Character000Base) -> void:
	if target.is_hypno or (target is Zombie000Base and target.retiring_from_battle):
		return
	if _flow:
		var id: int = target.get_instance_id() # 与索敌共用命中 ID，不保留角色引用。
		if _promotion_hit_ids.has(id):
			return
		_promotion_hit_ids[id] = true
	if max_attack_num == -1:
		_runtime.flash_hit(global_position, _tint)
	if (_traits & Trait.REFRACT) != 0 and target is Zombie000Base:
		_runtime.mark_refraction(target, _shot, _traits)
	if target.is_death or target.is_queued_for_deletion():
		return
	match kind:
		Kind.GOLD:
			if _traits & Trait.PIERCE:
				AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.DEGRADATION, _shot.source_id, 0.3)
		Kind.VIOLET:
			if target is Zombie000Base:
				AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.STUN, _shot.source_id, 0.2)
		Kind.BLUE:
			AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.FREEZE_CHARGE, _shot.source_id, 2.0)
		Kind.RED:
			AdventurePlantNegativeEffects.apply(target, AdventurePlantNegativeEffects.Kind.DETONATION_CHARGE, _shot.source_id, 1.0, 0.0, _detonation)

## 返回 [param outer] 与 [param inner] 半径交替的共享五角星。
static func _star_points(outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array() # 几何仅在脚本初始化时计算一次。
	for vertex: int in range(10): # 外尖与凹角交替。
		points.append(Vector2.UP.rotated(TAU * float(vertex) / 10.0) * (outer if vertex % 2 == 0 else inner))
	return points

## 拼接星弹光晕、描边、星面与高光，保留各层原先的三角形和混合顺序。
static func _prepare_face() -> void:
	_face_vertices = Disc.disc_vertices(Vector2.ZERO, 15.0)
	_face_indices = Disc.copy_disc_indices()
	for part: PackedVector2Array in [_edge, _face, _facet]: # 按原生从底到顶的三层顺序拼接。
		var start: int = _face_vertices.size() # 当前轮廓在共享顶点中的偏移。
		for index: int in Geometry2D.triangulate_polygon(part): # 复用原来的凹多边形剖分。
			_face_indices.append(start + index)
		_face_vertices.append_array(part)

## 同一精灵内一次提交，旋转、投影和火炬材质仍由原节点驱动。
func _draw_face() -> void:
	if _face_vertices.is_empty():
		_prepare_face()
	if not _face_palettes.has(_tint):
		_face_palettes[_tint] = _make_palette(_tint)
	if not is_instance_valid(_exit_visual):
		RenderingServer.canvas_item_add_triangle_array(_face_sprite.get_canvas_item(), _face_indices, _face_vertices, _face_palettes[_tint])
		return
	if not _exit_visual.star_faces.has(_tint):
		_exit_visual.star_faces[_tint] = _make_mesh(_face_vertices, _face_indices, _face_palettes[_tint])
	_face_sprite.draw_mesh(_exit_visual.star_faces[_tint], null, Transform2D.IDENTITY, PALETTE_SCALE)


## 由 [param vertices]、[param indices] 以及 [param colors] 创建本场共享的网格。
## 把颜色编码成整数百分比的两倍，避免八位格式直接截断尾迹亮度，星面切光使用最近刻度。
static func _make_mesh(vertices: PackedVector2Array, indices: PackedInt32Array, colors: PackedColorArray) -> ArrayMesh:
	var packed := PackedColorArray() # 原色表保留给独立绘制流程。
	packed.resize(colors.size())
	for vertex: int in colors.size(): # 把每个通道映射到距离最近的存储值。
		packed[vertex] = Color.hex((colors[vertex] * PALETTE_UNIT).to_rgba32())
	var arrays := [] # 每种颜色和轮廓只在战场内提交一次。
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = packed
	var geometry := ArrayMesh.new() # 由战场画布持有，原有弹体节点独立控制姿态。
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return geometry


## 只在首次遇到 [param tint] 时构造光晕、描边、星面和高光的顺序色表。
static func _make_palette(tint: Color) -> PackedColorArray:
	var colors: PackedColorArray = Disc.disc_colors(Color(tint, 0.16)) # 底层光晕。
	var glint: Color = tint.lerp(Color.WHITE, 0.71) # 原始高光。
	for _vertex: int in _edge.size(): # 描边顶点。
		colors.append(Color(0.13, 0.08, 0.22, 0.97))
	for _vertex: int in _face.size(): # 星面顶点。
		colors.append(tint)
	for _vertex: int in _facet.size(): # 高光顶点。
		colors.append(glint)
	return colors

## 在弹体坐标内保留尾迹。主光束和两道分支仍按原透明叠放顺序绘制。
func _draw_trail() -> void:
	if is_instance_valid(_exit_visual) and not _native_exit and _exit_visual.trails.has(_tint):
		body.draw_mesh(_exit_visual.trails[_tint], null, Transform2D.IDENTITY, PALETTE_SCALE)
		return
	var vertices := PackedVector2Array() # 内部实心线条与外侧抗锯齿共用边缘。
	var colors := PackedColorArray() # 同一色调有两到四种强度。
	var indices := PackedInt32Array() # 每条线按九宫格连接，边缘半透明。
	var length := _trail_length() # 蓝色彗星和流光沿用加长轮廓。
	_stroke(vertices, colors, indices, Vector2(-length, 0), Vector2(-5, 0), Color(_tint, 0.24), 7.0 if _flow else 4.0)
	_stroke(vertices, colors, indices, Vector2(-length * 0.66, 0), Vector2(-4, 0), Color(_tint, 0.86), 2.5)
	if _flow or kind == Kind.BLUE:
		_stroke(vertices, colors, indices, Vector2(-length * 0.78, -4), Vector2(-12, -2), Color(_tint, 0.62), 1.5)
		_stroke(vertices, colors, indices, Vector2(-length * 0.85, 4), Vector2(-16, 2), Color(_tint, 0.38), 1.2)
	if not is_instance_valid(_exit_visual) or _native_exit:
		# 独立弹体没有战场来持有网格，短尾也不能与同色长尾混用。
		RenderingServer.canvas_item_add_triangle_array(body.get_canvas_item(), indices, vertices, colors)
		return
	var trail := _make_mesh(vertices, indices, colors) # 后续同色星弹共享同一份尾迹。
	_exit_visual.trails[_tint] = trail
	body.draw_mesh(trail, null, Transform2D.IDENTITY, PALETTE_SCALE)


## 在 [param vertices]、[param colors]、[param indices] 末尾追加从 [param start] 到 [param finish] 的直线。
## [param ink] 是线芯颜色，[param width] 是原画布局部线宽。仅用于非退化、正宽度的尾迹。
static func _stroke(vertices: PackedVector2Array, colors: PackedColorArray, indices: PackedInt32Array,
		start: Vector2, finish: Vector2, ink: Color, width: float) -> void:
	var base := vertices.size() # 本段在共享顶点中的起点。
	var soft := Disc.DISC_FEATHER # 原生 2D 抗锯齿边缘的局部像素宽。
	var solid := lerpf(width * 0.5, width - soft * 0.5, clampf((width - soft * 2.0) / (soft * 2.0), 0.0, 1.0)) # 原生细线和粗线之间的线性补偿。
	var edge := soft * minf(solid, 1.0) # 极细线收窄外缘。
	var tangent := (finish - start).normalized() # 尾迹方向。
	var side := tangent.orthogonal() # 横向等距扩展。
	var half := side * (solid * 0.5) # 实心内缘。
	for row: int in 4: # 起点外缘、起点、终点、终点外缘。
		var center := start if row < 2 else finish # 对齐原端点。
		var cap := Vector2.ZERO # 两个端帽向外补半透明渐变。
		if row == 0 or row == 3:
			cap = tangent * (-edge if row == 0 else edge)
		vertices.append(center - half - side * edge + cap)
		vertices.append(center - half + cap)
		vertices.append(center + half + cap)
		vertices.append(center + half + side * edge + cap)
		for col: int in 4: # 外框顶点透明，中间四点保留实色。
			colors.append(ink if row > 0 and row < 3 and col > 0 and col < 3 else Color(ink, 0.0))
	Disc.append_strip_indices(indices, base, 2)

## 返回飞行及退场所用的初始尾迹长度，原生星只在消散时带一小段余光。
func _trail_length() -> float:
	return 52.0 if _flow else (36.0 if kind == Kind.BLUE else (15.0 if _native_exit else 24.0))

## 同一弹的同步回调触发新命中时，为弹种的逐击回执保留独立存储。
func _suspend_native_hit() -> Dictionary:
	var outer: Dictionary = super() # 共享基类临时字段，额外保存当前弹种的数据。
	outer["_receipt"] = _receipt
	_receipt = {}
	return outer

## [param outer] 是外层命中的弹种状态，贯穿等整弹账本仍共享。
func _restore_native_hit(outer: Dictionary) -> void:
	super(outer)
	_receipt = outer["_receipt"]
