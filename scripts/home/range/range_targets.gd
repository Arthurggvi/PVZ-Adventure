## 一组按原生战场地址放置的练习靶。只订阅真实战斗扣血，脱靶、免疫和过量部分不计入。
extends Node

## 木架图形只替换靶身，判定始终来自战斗实体。
const Mark = preload("res://scripts/home/range/range_mark.gd")
## 与靶位按钮一一对应的原生物种，前两个分别为固定靶与移动靶。
const SPECIES := [CharacterRegistry.ZombieType.Z001Norm, CharacterRegistry.ZombieType.Z001Norm,
	CharacterRegistry.ZombieType.Z005Bucket, CharacterRegistry.ZombieType.Z017Balloon]
## 靶位距离采用棋盘列号，从零起算。
const COLUMNS := [3, 5, 8]
## 靶场计分以最近五个战斗秒为窗口，每格十分之一秒。
const WINDOW := 50
## 当前战场，生命周期不超过该战场。
var _game: MainGameManager
## 靶位参数，行号从一开始，零为全部行。
var lane := 0
## 靶身，零为木靶。
var kind := 0
## 靶位数量，每行可放一靶或三靶。
var cluster := false
## 近、中、远对应 [constant COLUMNS] 的索引。
var distance := 2
## 移动靶阶级，从第一阶开始。
var tier := 1
## 实际生成的靶位地址及相应的实体。失效后以同一地址补位。
var _positions: Array[Vector2i] = []
## 同地址只登记一名存活目标。
var _actors: Dictionary = {}
## 靶心在真实棋盘上的横向坐标，用于抵消击退。只在放置时读取地块变换。
var _anchors: Dictionary[Vector2i, float] = {}
## 移动靶到达最左一列之外即退场，避免触及进家逻辑。
var _edge := 0.0
## 空位距离下次补靶的战斗秒数。
var _delays: Dictionary = {}
## 每次重排递增，旧靶延迟回调不混入新布局。
var _generation := 0
## 计分板总伤害。
var total := 0
## 上次结算的单击数值。
var last := 0
## 当前计分窗口的各段实际伤害。
var _samples := PackedInt64Array()
## 当前段编号。
var _bucket := 0
## 尚未满一段的秒数。
var _fraction := 0.0
## 首次命中起的累计段数，最多为窗口长度。
var _elapsed := 0
## 计分窗口内的实际总伤害。
var _recent := 0

## 绑定 [param game] 的原生水陆地块。
func setup(game: MainGameManager) -> void:
	_game = game
	_edge = game.board.cell_at(Vector2i.ZERO).global_position.x - 15.0
	_samples.resize(WINDOW)
	reset()

## 只重置统计，不干扰射击、技能和状态效果。
func reset() -> void:
	total = 0
	last = 0
	_samples.fill(0)
	_bucket = 0
	_fraction = 0.0
	_elapsed = 0
	_recent = 0

## 以游戏秒为准，首个完整秒结束前用一秒作分母，避免一帧峰值。
func dps() -> int:
	return roundi(_recent / clampf(_elapsed * .1 + _fraction, 1.0, 5.0))

## 只在改变靶位或清场时重新生成整组，不清除任何非靶位的召唤物。
func arrange() -> void:
	_generation += 1
	for key: Vector2i in _actors: # 已经正常死亡或被吞食的引用可能失效。
		var actor: Variant = _actors[key] # 先检验实例再调用原生非击杀退场。
		if is_instance_valid(actor) and not actor.is_death and not actor.is_queued_for_deletion():
			actor.retire_from_battle()
	_positions.clear()
	_actors.clear()
	_anchors.clear()
	_delays.clear()
	for row: int in range(_game.board.extent.x): # 只在该物种可登场的行创建，遵循水陆和空中地形。
		if lane != 0 and row != lane - 1:
			continue
		for offset: int in range(3 if cluster else 1): # 近端增加两个相邻靶，便于观察穿透、溅射。
			var address := Vector2i(row, COLUMNS[distance] - offset) # 原生行列地址。
			var cell := _game.board.cell_at(address) # 水路与草地使用同一中心坐标入口。
			if cell != null:
				_positions.append(address)
				_anchors[address] = cell.get_global_rect().get_center().x
				_spawn(address)
	reset()

## 在 [param address] 按格子实际中心加入原生目标。无法生成时延后一次，避免逐帧重试。
func _spawn(address: Vector2i) -> void:
	var x := _anchors[address] # 生成器负责纵向行高和水面适配。
	var grade := AdventureZombieTierCatalog.tier_ids()[tier - 1] if kind != 0 else &"" # 木靶不携带原生阶级技能。
	var actor := _game.zombie_manager.create_skill_zombie(SPECIES[kind], address.x, x, grade) # 不参与自然波次。
	if actor == null:
		_delays[address] = 1.0
		return
	_actors[address] = actor
	_delays.erase(address)
	var health := actor.hp_component # 战斗组件在减伤、护甲和死亡判定后通知。
	if kind == 0:
		actor.move_component.disable_component(ComponentNormBase.E_IsEnableFactor.GameMode)
		actor.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.GameMode)
		actor.body.hide()
		health.max_hp = 10000
		health.curr_hp = health.max_hp
		health.is_can_look_hp = false
		var stand := Mark.place(actor, Vector2(0, -38), 29, true) # 画面和碰撞随同一对象移动。
		health.combat_health_lost.connect(_wood_hit.bind(actor, stand))
	health.combat_health_lost.connect(_score.bind(actor, _generation))

## [param amount] 为实际伤害，[param actor] 与 [param generation] 将过期或已魅惑的靶子排除。
func _score(amount: int, actor: Zombie000Base, generation: int) -> void:
	if generation != _generation or actor.is_hypno or amount <= 0 or actor.retiring_from_battle:
		return
	last = amount
	total += amount
	_recent += amount
	_samples[_bucket] += amount

## [param _amount] 已结算后才把 [param actor] 的木靶回满。[param stand] 原地短暂回弹，不改变受击框。
func _wood_hit(_amount: int, actor: Zombie000Base, stand: Node2D) -> void:
	if not actor.is_death and not actor.hp_component.is_death:
		actor.hp_component.curr_hp = actor.hp_component.max_hp
		stand.impact()

## 按 [param delta] 推进统计和补靶，只遍历本场最多十八个靶位，不扫描其他实体。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_game) or not _game.zombie_manager.is_game_running():
		return
	if total > 0:
		_fraction += delta
		while _fraction >= .1:
			_fraction -= .1
			_elapsed = mini(WINDOW, _elapsed + 1)
			_bucket = (_bucket + 1) % WINDOW
			_recent -= _samples[_bucket]
			_samples[_bucket] = 0
	for address: Vector2i in _positions: # 死亡、离场及被魅惑后均自动补位。
		var actor: Variant = _actors.get(address) # 可能已被原生吞噬流程回收。
		if is_instance_valid(actor) and not actor.is_death and not actor.is_queued_for_deletion() and not actor.is_hypno:
			if kind == 0 and not is_equal_approx(actor.global_position.x, _anchors[address]):
				actor.global_position.x = _anchors[address] # 固定靶仍接收控制与伤害，不能被连续击退出场。
			if actor.global_position.x >= _edge:
				continue
			actor.retire_from_battle()
		_actors.erase(address)
		_delays[address] = float(_delays.get(address, .85)) - delta
		if _delays[address] <= 0.0:
			_spawn(address)
