## 仲裁者-X型的三行碾压与触地爆炸，伤害由原生命组件结算。
## 碾压独立于巡航，完全冻结的植物免受碾压。
extends AttackComponentBase
class_name AttackComponentZombieArbiterX

## 相邻碾压结算的最小动作秒数。
const Targets = preload("res://scripts/battle/combat_target_query.gd")
const TICK: float = 0.20
## 每秒300点对应单次结算60点，普通打击不跳过原植物护甲。
const DAMAGE: int = 60
## 机头前方的接触长度，随棋盘实际格宽缩放。
const FRONT_RATIO: float = 0.75
## 首次触地在周围三行三列造成的爆炸基础伤害。
const CRASH_DAMAGE: int = 800

## 所属战斗机，不自行记录生命或战斗行。
var _plane: Zombie000Base
## 距离下次结算的动作秒数。
var _elapsed: float = 0.0

## 预览场景不扫描植物，正式进入战场后启用。
func _ready() -> void:
	super()
	set_physics_process(false)

## [param plane] 是同一机体，双向信号由 Zombie000Base 统一完成。
func activate(plane: Zombie000Base) -> void:
	_plane = plane
	set_physics_process(true)

## 按实际本机所在行和上下相邻行进行攻击，不用固定屏幕坐标推测行号。
func _physics_process(delta: float) -> void:
	if not is_enabling or not is_instance_valid(_plane) or _plane.is_death \
			or _plane.is_queued_for_deletion() or _plane.is_action_suspended():
		return
	_elapsed += delta * _plane.action_rate()
	if _elapsed < TICK:
		return
	_elapsed = fmod(_elapsed, TICK)
	var game: MainGameManager = Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(_plane) or game.board == null:
		return
	var width: float = game.board.cell_width_at(_plane.global_position, _plane.lane)
	if width <= 0.0:
		return
	var nose: float = _plane.global_position.x - width * 0.42 * _plane.direction_x_root
	var seen: Dictionary[int, bool] = {}
	for row: int in range(maxi(0, _plane.lane - 1), mini(game.board.extent.x, _plane.lane + 2)):
		for target: Character000Base in Targets.in_row(game, row, _plane.combat_faction(), _plane.get_instance_id(), true, 15, 3, true):
			if not is_instance_valid(target) or _plane.is_death or not Character000Base.Relations.can_target(_plane, target):
				continue
			var id: int = target.get_instance_id()
			if seen.has(id) or absf(target.global_position.x - nose) > width * FRONT_RATIO:
				continue
			seen[id] = true
			if target is Plant000Base:
				_hit_plant(target)
			elif target is Zombie000Base:
				target.be_zombie_eat(DAMAGE, _plane)

## 仅在真实死亡时触发原本体的压扁动画，不向植物额外发出二次死亡信号。
func _hit_plant(plant: Plant000Base) -> void:
	if plant.is_cold_frozen() or _plane.is_death:
		return
	var health: HpComponent = plant.hp_component
	var flattened: Callable = _on_crushed.bind(plant)
	health.before_death.connect(flattened, CONNECT_ONE_SHOT)
	plant.be_zombie_eat(DAMAGE, _plane)
	if is_instance_valid(plant) and not plant.is_death:
		plant.show_crush_contact()
	if is_instance_valid(health) and health.before_death.is_connected(flattened):
		health.before_death.disconnect(flattened)

## 原有生命组件确认死亡后的单次压扁表现。
func _on_crushed(_cause: CombatHitScope.DeathCause, plant: Plant000Base) -> void:
	if is_instance_valid(plant) and plant.is_inside_tree() and is_instance_valid(plant.body):
		plant.body.be_flattened_body()

## 按 [param point] 的实际落格引爆，[param flight_lane] 用于兼容格底脚点；盘外及缺格不结算。
## [param game]、[param round_id] 与 [param phase] 确认原战局，[param source_id] 是原机体的实例编号。
static func apply_crash_damage(point: Vector2, game: MainGameManager, round_id: int,
		phase: StagePhaseDefinition, flight_lane: int, source_id: int, charmed: bool = false) -> void:
	if not AdventureZombieTierAbility.battle_context_active(game, round_id, phase) \
			or game.board == null or not is_instance_valid(game.zombie_manager):
		return
	var board: BoardRuntime = game.board # 触地时读取在局棋盘和甲板当前位姿。
	var center: PlantCell = board.pick_cell(point) # 随动甲板优先按真实世界命中确定中心。
	if center == null:
		center = board.cell_at_ground_point(point, flight_lane)
	if center == null or not game.zombie_manager.is_lane_open(center.combat_lane):
		return
	var footprint: Array[PlantCell] = [] # Snapshot the actual footprint before resolving any damage.
	for cell: PlantCell in board.cells(): # 用当前攻击行和逻辑列圈定落点及八个邻位。
		if not is_instance_valid(cell) or cell.is_queued_for_deletion() or not cell.is_visible_in_tree() \
				or absi(cell.combat_lane - center.combat_lane) > 1 or absi(cell.row_col.y - center.row_col.y) > 1 \
				or not game.zombie_manager.is_lane_open(cell.combat_lane):
			continue
		footprint.append(cell)
	var side: int = Character000Base.Relations.Side.FRIENDLY if charmed else Character000Base.Relations.Side.HOSTILE
	var areas: Array[Area2D] = Targets.areas_in_cells(game, footprint, side, source_id)
	CombatExplosion.resolve_targets(areas, source_id, center.combat_lane, -1, charmed, CRASH_DAMAGE)

## 被击毁、风吹离场与波次清场时停止接触检查。
func finish_life() -> void:
	set_physics_process(false)

## 载具接触植物时不会停止推进或进入咬食状态。
func attack_start() -> void:
	pass

## 离开目标不触发移动锁或额外攻击。
func attack_end() -> void:
	pass

## [param _speed_product] 移速由移动组件负责，本组件只读取合成行动速度。
func owner_update_speed(_speed_product: float) -> void:
	pass

func apply_owner_faction() -> void:
	_elapsed = 0.0
	super()
