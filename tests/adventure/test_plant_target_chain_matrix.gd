## 生产出生事务的范围契约矩阵；枚举目录允许的全部0-4转链，而不是手写四转样本。
## 用静止真实目标复核开火候选。实际伤害由独立的自然战斗专项测试负责。
extends "res://tests/adventure/test_plant_target_extensions.gd"

const SPECIES: Array[int] = [9,11,14,27,33,35,40]
const Mask = ComponentNormBase.E_IsEnableFactor.Character
var _cases: int = 0
var _assertions: int = 0
var _same: Zombie000Base
var _adjacent: Zombie000Base
var _remote: Zombie000Base

func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(150.0,true,false,true).timeout.connect(func():
		printerr("TARGET_CHAIN_TIMEOUT")
		get_tree().quit(2))
	_run.call_deferred()

func _run() -> void:
	seed(20261206)
	if not await _open():
		get_tree().quit(2)
		return
	var cell: PlantCell = _game.board.cell_at(Vector2i(0,0))
	var surface := cell.get_parent() as BoardSurface
	surface.move_to(surface.definition.origin,0.0)
	var x: float = cell.get_spawn_global_position().x
	_same = _spawn(1,0,x+620.0)
	_adjacent = _spawn(1,1,x+310.0)
	var remote_cell: PlantCell = _game.board.cell_at(Vector2i(4,2))
	var lower := remote_cell.get_parent() as BoardSurface
	lower.move_to(lower.definition.origin,0.0)
	_remote = _spawn(1,remote_cell.combat_lane,remote_cell.get_spawn_global_position().x)
	# 远行近横距靶必须处于合法地块且在60度扇区外；原远端桥靶可被扇形实际覆盖。
	_remote.global_position=remote_cell.get_spawn_global_position()
	await _steps(12)
	get_tree().paused = true # 不推进自然攻击，不让不同测试卡的旧弹污染下一例。
	for species: int in SPECIES:
		var before: int = _failures
		var records: Array[PlantCardInstance] = _chains(species)
		for card: PlantCardInstance in records:
			await _audit_card(card)
		print("TARGET_CHAIN species=",species," chains=",records.size()," failures=",_failures-before)
	get_tree().paused = false
	print("TARGET_CHAIN_RESULT ", "PASS" if _failures==0 else "FAIL", " cases=",_cases," assertions=",_assertions," failures=",_failures)
	get_tree().quit(0 if _failures==0 else 1)

## 广度枚举每一层合法下一本书；沿用生产目录的互斥和前置约束。
func _chains(species: int) -> Array[PlantCardInstance]:
	var base := PlantCardInstance.new()
	base.uid = "PC%06d"%species
	base.plant_type = species
	base.stars = 10
	var result: Array[PlantCardInstance] = [base]
	var cursor: int = 0
	while cursor < result.size():
		var card: PlantCardInstance = result[cursor]
		cursor += 1
		var tier: int = AdventurePromotionCatalog.next_tier(card)
		for book: Dictionary in AdventurePromotionCatalog.options(card):
			var next: PlantCardInstance = PlantCardInstance.from_dict(card.to_dict())
			next.set_promotion(tier,str(book.id))
			if AdventurePromotionCatalog.is_valid_chain(next):
				result.append(next)
	return result

func _only(target: Zombie000Base) -> void:
	for unit: Zombie000Base in [_same,_adjacent,_remote]:
		unit.hurt_box_component.change_is_enabling(unit==target,Mask)

func _expect(ok: bool, card: PlantCardInstance, label: String) -> void:
	_assertions += 1
	if not ok:
		_failures += 1
		printerr("TARGET_CHAIN_FAIL ",card.plant_type," ",card.promotion_1," ",card.promotion_2," ",card.promotion_3," ",card.promotion_4," ",label)

func _has(card: PlantCardInstance, kind: String) -> bool:
	for event: Dictionary in AdventurePromotionCatalog.effects(card).events:
		if event.kind==kind:
			return true
	return false

func _audit_card(card: PlantCardInstance) -> void:
	_cases += 1
	var profile: PlantSpawnProfile = PlantSpawnProfile.create(card.to_dict(),AdventureResearchBattleEffects.new())
	var plant: Plant000Base = _plant(card.plant_type,Vector2i(0,0),profile)
	_expect(is_instance_valid(plant),card,"birth")
	if not is_instance_valid(plant):
		return
	var weapon := plant.get_node("AttackComponent") as AttackComponentBulletBase
	if is_instance_valid(plant.sleep_component):
		plant.sleep_component.set_awake_source(get_instance_id(),true) # 只隔离日眠，不改变生产转职。
	var detect: DetectComponent = weapon.detect_component
	_only(null)
	_expect(detect.first_active_target()==null,card,"empty denies")
	_only(_same)
	var full: bool = _has(card,"puff_full_row") or _has(card,"fume_full_row")
	var short: bool = card.plant_type in [9,11]
	_expect(detect.active_candidates(true).is_empty()==(short and not full),card,"native remote row scope")
	_only(_adjacent)
	var adjacent: bool = _has(card,"cabbage_split") or _has(card,"melon_scatter") \
		or _has(card,"corn_butter_day") or _has(card,"corn_airraid")
	_expect(detect.active_candidates(true).is_empty()==not adjacent,card,"main payload adjacent scope")
	if card.plant_type==27:
		var cactus := weapon as AttackComponentBulletCactus
		_expect(detect.first_active_target()==null,card,"first three shots no fan")
		cactus._volley_count=3 # 此矩阵只验证第四轮能力；真实充能由自然战斗用例验证。
		_expect((detect.first_active_target()==_adjacent)==_has(card,"cactus_scatter"),card,"fourth shot fan")
	elif card.plant_type==14:
		_expect((detect.first_active_target()==_adjacent)==_has(card,"scaredy_close_damage"),card,"scatter scope")
	else:
		_expect((detect.first_active_target()!=null)==adjacent,card,"adjacent gate")
	_only(_remote)
	_expect((detect.first_active_target()!=null)==_has(card,"corn_airraid"),card,"far row gate")
	plant.be_shovel_kill()
	for child: Node in _game.bullets.get_children():
		if child is Bullet000Base:
			child.queue_free()
	await get_tree().process_frame
