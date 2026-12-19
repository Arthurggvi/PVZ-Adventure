## 喷火按真实列距分段推进；每次攻击中同一敌人及其代伤者只结算一次。
extends Node2D
class_name SnapdragonFlame

## 卷焰沿真实点火列的主行地形推进，与伤害共用战斗时钟。
const Art = preload("res://scripts/character/plant/snapdragon_breath_art.gd")
const Rules = preload("res://scripts/adventure/research/snapdragon_promotion_rules.gd") ## 冻结范围与颜色。
const HitEffects = preload("res://scripts/adventure/research/snapdragon_hit_effects.gd") ## 命中及击杀归因。
## 相邻攻击带的推进间隔，单位为战斗秒。
const COLUMN_DELAY: float = 0.2
## 原生普通、跳跃、空中状态。
const TARGET_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm \
	| Zombie000Base.E_BeAttackStatusZombie.IsJump | Zombie000Base.E_BeAttackStatusZombie.IsSky

## 本次出手的真实战局与释放格。
var _shot: RepeaterShotContext
var _origin: PlantCell ## 随移动平台跟随同一释放格。
var _facing: float ## 水平朝向。
var _damage: int ## 出手时冻结伤害。
var _columns: int = 2 ## 所有转职合计的实际攻击距离。
var _column: int = 1 ## 下一待结算攻击带。
var _first_pending: bool = false ## 黑白生产的首段只显示，不结算。
var _next_column: float = COLUMN_DELAY ## 距离下一攻击带的战斗时间。
var _touched: Dictionary[int, bool] = {} ## 重叠真实受击框去重。
var _hit_scope: CombatHitScope = CombatHitScope.for_area() ## 同次实际承伤者去重。
var _effects = HitEffects.new() ## 本轮击杀传播及状态归因。
var _art: Node2D ## 单个绘制节点，接收主行点火位置和进度。

## 从 [param cell] 朝 [param facing] 检查 [param columns] 格真实范围中的敌人。
static func has_target(game: MainGameManager, cell: PlantCell, facing: float, columns: int = 2) -> bool:
	return not _targets(game, cell, game.board.local_pitch(cell).x, facing, 0, columns).is_empty()

## 发出 [param shot] 的独立火焰，按 [param rules] 冻结距离、颜色、伤害及死亡效果。
static func launch(shot: RepeaterShotContext, cell: PlantCell, facing: float, damage: int,
		rules: Dictionary[String, bool] = {}, mouth: Vector2 = Vector2.INF) -> void:
	var burst := SnapdragonFlame.new() # 母株死亡后仍可完成已发出的喷火。
	burst._shot = shot
	burst._origin = cell
	burst._facing = facing
	burst._damage = damage
	burst._columns = Rules.columns(rules)
	burst._effects.shot = shot
	burst._effects.rules = rules
	burst._hit_scope.attacker_id = shot.source_id
	burst.z_index = (cell.combat_lane + 1) * 50 + 45
	ProjectileRuntime.attach(shot.game.bullets, burst)
	burst.global_position = cell.get_global_rect().get_center()
	var source: Plant000Base = shot.source_plant() # 测试或旧调用缺省时仍从原株真实嘴部读取。
	var marker: Node2D = source.get_node_or_null(^"Body/BodyCorrect/Mouth") as Node2D if source != null else null
	var emission: Vector2 = mouth if mouth.is_finite() else (marker.global_position if marker != null else burst.global_position)
	burst._art = Art.new()
	burst.add_child(burst._art)
	burst._art.setup(emission - burst.global_position, facing, Rules.palette(rules), shot.cell_pitch.x, burst._columns, COLUMN_DELAY)
	if BattlePhasePolicy.execution_open(shot.game):
		burst._strike(0)
	else:
		burst._first_pending = true
		burst._ignite_band(0) # 原生首段火焰驻留，伤害和推进保留到胶片。

## [param delta] 推进火焰并在全部攻击带和动画结束后释放。
func _physics_process(delta: float) -> void:
	if not _active():
		queue_free()
		return
	if not BattlePhasePolicy.execution_open(_shot.game):
		return
	global_position = _origin.get_global_rect().get_center()
	if _first_pending:
		_first_pending = false
		_strike(0, false)
	_art.advance(delta)
	if _column >= _columns:
		if _art.finished():
			queue_free()
		return
	_next_column -= delta
	while _next_column <= 0.0 and _column < _columns and _active():
		_strike(_column)
		_column += 1
		_next_column += COLUMN_DELAY

## 原战局及来源格开放时才允许已经离手的攻击继续。
func _active() -> bool:
	return _shot.is_active() and is_instance_valid(_origin) and not _origin.is_queued_for_deletion() \
			and _origin.board == _shot.board and _shot.game.zombie_manager.is_lane_open(_origin.combat_lane)

## 对 [param column] 的实际受击形状重新查询，跨列移动与大型敌人仍只结算一次。
func _ignite_band(column: int) -> void:
	var bands: Dictionary[int,Rect2] = band_rects(_shot.game,_origin,_shot.cell_pitch.x,_facing,column,1)
	_ignite_geometry(bands, column)

## 将 [param bands] 中主行的位置交给 [param column] 的喷流表现；伤害使用完整开放行表。
func _ignite_geometry(bands: Dictionary[int, Rect2], column: int) -> void:
	var row: int = _origin.combat_lane # 只有来源行决定喷流经过的地形高度。
	if bands.has(row):
		var main: Rect2 = bands[row] # 与伤害使用同一份世界位置。
		_art.ignite(Rect2(main.position - global_position, main.size), column)

func _strike(column: int, ignite: bool = true) -> void:
	var bands: Dictionary[int,Rect2] = band_rects(_shot.game,_origin,_shot.cell_pitch.x,_facing,column,1)
	if ignite:
		_ignite_geometry(bands, column)
	for enemy: Character000Base in targets_in_bands(_shot.game,bands):
		if not _active():
			return
		if not CombatExplosion.can_hit_plant_blast(enemy, _origin.combat_lane, 1, TARGET_STATES):
			continue
		var id: int = enemy.get_instance_id() # 同一次喷火的几何接触资格。
		if _touched.has(id):
			continue
		_touched[id] = true
		_effects.hit(enemy, _damage, _hit_scope)

## 真实受击几何的唯一入口；每个开放行返回该攻击带实际世界矩形。
## [param game]、[param cell]、[param pitch] 与 [param facing] 为棋盘和水平推进参数。
## [param start] 与 [param width] 为格距带起始及宽度，索敌、命中及表现均使用此结果。
static func band_rects(game: MainGameManager, cell: PlantCell, pitch: float, facing: float,
		start: int, width: int) -> Dictionary[int,Rect2]:
	var result: Dictionary[int,Rect2] = {} # 真实行号到本段世界矩形。
	var center: Vector2 = cell.get_global_rect().get_center() # 本格中心为原版攻击起点。
	var scan_x: float = center.x + facing*pitch*(start+width*0.5) # 横向实际查询中心。
	for row: int in range(cell.combat_lane-1,cell.combat_lane+2):
		if not game.zombie_manager.is_lane_open(row):
			continue
		var sample: PlantCell = game.board.nearest_cell(Vector2(scan_x,center.y),row)
		if sample==null:
			continue
		var cell_bounds: Rect2 = sample.get_global_rect() # 屋顶与活动平台读取当前世界几何。
		var size := Vector2(pitch*width,cell_bounds.size.y)
		result[row] = Rect2(Vector2(scan_x,cell_bounds.get_center().y)-size/2.0,size)
	return result

## [param bands] 由真实格距入口计算；按实际碰撞框查询并去重。
static func targets_in_bands(game: MainGameManager, bands: Dictionary[int,Rect2]) -> Array[Character000Base]:
	var result: Array[Character000Base] = [] # 当前物理查询返回的唯一敌人。
	var shape := RectangleShape2D.new() # 逐行复用矩形。
	var space: PhysicsDirectSpaceState2D = game.get_world_2d().direct_space_state
	for row: int in bands:
		var bounds: Rect2 = bands[row] # 本行实际受击范围。
		shape.size=bounds.size
		var pose := Transform2D(0.0,bounds.get_center())
		var areas: Array[Area2D] = CombatExplosion.query_shape(space,shape,pose,CombatExplosion.ZOMBIE_HURTBOX_MASK)
		for area: Area2D in areas:
			var enemy := area.owner as Character000Base
			if CombatExplosion.can_hit_plant_blast(enemy,row,0,TARGET_STATES) \
					and area==enemy.hurt_box_component.hurt_box_real and not result.has(enemy):
				result.append(enemy)
	return result

## 兼容原有索敌入口，禁止另外推算可见与可伤范围。
static func _targets(game: MainGameManager,cell: PlantCell,pitch: float,facing: float,
		start: int,width: int) -> Array[Character000Base]:
	return targets_in_bands(game,band_rects(game,cell,pitch,facing,start,width))
