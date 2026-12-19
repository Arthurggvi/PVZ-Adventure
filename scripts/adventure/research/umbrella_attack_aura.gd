## 护花使者按逻辑3×3同步；每株受益者的保护伞光环共享唯一攻速来源，不叠加。
extends Node
var _guard: Plant038UmbrellaLeaf
var _targets: Dictionary[int, WeakRef] = {}
var _remaining: float = 0.0
## 仅受益者持有的同族注册表，全部光环离开时销毁。
const MEMBERS_KEY: StringName = &"umbrella_attack_aura_members"
const Visual = preload("res://scripts/adventure/research/umbrella_promotion_visual.gd")

func configure(guard: Plant038UmbrellaLeaf) -> void:
	_guard = guard

func _ready() -> void:
	_guard.signal_character_death.connect(_clear, CONNECT_ONE_SHOT)
	if is_instance_valid(_guard.plant_cell) and is_instance_valid(_guard.plant_cell.board):
		_guard.plant_cell.board.plant_activity_changed.connect(_on_activity_changed)
		_guard.plant_cell.board.plant_relocated.connect(_refresh)

## [param plant] 为活动封锁实际变化的植物；锁定的来源即使停止处理也能同步撤销。
func _on_activity_changed(plant: Plant000Base) -> void:
	if plant == _guard:
		_refresh()

func _physics_process(delta: float) -> void:
	_remaining -= delta
	if _remaining > 0.0:
		return
	_remaining = 0.12
	_refresh()

## 当前范围与真实活动资格统一决定成员；来源锁定立即清理。
func _refresh() -> void:
	if not Plant038UmbrellaLeaf.active_guard(_guard):
		_clear()
		return
	var next: Dictionary[int, WeakRef] = {}
	var rule: Dictionary = _guard.promotion_rules["umbrella_flower_guard"]
	for cell: PlantCell in _guard.plant_cell.board.neighbors(_guard.plant_cell, int(rule.radius)):
		for plant: Plant000Base in cell.living_plants():
			if plant.is_death or plant.is_being_relocated or plant.is_queued_for_deletion():
				continue
			var identity: int = plant.get_instance_id()
			if next.has(identity):
				continue
			next[identity] = weakref(plant)
			if not _targets.has(identity):
				_grant(plant, float(rule.bonus))
				if plant != _guard:
					Visual.emit_at(_guard,plant.global_position+Vector2(0,-35),&"aura")
	for identity: int in _targets:
		if not next.has(identity):
			_revoke(_targets[identity])
	_targets = next

## [param plant] 为新进入本株范围的实际植物；[param bonus] 是同族固定攻速加成。
func _grant(plant: Plant000Base, bonus: float) -> void:
	var members: Dictionary = plant.get_meta(MEMBERS_KEY, {}) # 只保存实际已注册的保护伞。
	members[get_instance_id()] = true
	plant.set_meta(MEMBERS_KEY, members)
	plant.apply_character_skill_attack_bonus(plant.get_instance_id(), bonus) # 植株自身ID为同类光环的唯一聚合来源。

## [param reference] 为曾登记的受益者；仅最后一个实际来源撤销共享攻速。
func _revoke(reference: WeakRef) -> void:
	var plant: Variant = reference.get_ref() # 离场的植株不再需要撤销。
	if not is_instance_valid(plant) or plant.is_death or plant.is_queued_for_deletion():
		return
	var members: Dictionary = plant.get_meta(MEMBERS_KEY, {}) # 与授予使用同一实际注册表。
	members.erase(get_instance_id())
	if members.is_empty():
		plant.remove_meta(MEMBERS_KEY)
		plant.apply_character_skill_attack_bonus(plant.get_instance_id(), 0.0)

func _clear() -> void:
	for reference: WeakRef in _targets.values():
		_revoke(reference)
	_targets.clear()

func _exit_tree() -> void:
	_clear()
