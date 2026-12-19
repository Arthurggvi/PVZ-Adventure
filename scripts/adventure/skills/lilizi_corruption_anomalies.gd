## 大型异常事件池；事件可影响胜负但禁止伪造永久奖励或真正创建未登记 Boss。
extends Node

const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Payload = preload("res://scripts/adventure/skills/lilizi_corruption_payload.gd")
const Report = preload("res://scripts/adventure/skills/lilizi_corruption_fault_report.gd")
const FaultFX = preload("res://scripts/adventure/skills/lilizi_corruption_fault_fx.gd")
const Copy = preload("res://scripts/adventure/skills/lilizi_corruption_copy.gd")
const Special = preload("res://scripts/adventure/skills/lilizi_corruption_special_faults.gd")
enum Fault { COPY, MISSING, OVERFLOW, WRONG_ADDRESS, LEAK, ASSET, STACK, UNDO, CUT, FRIENDLY, BOSS, RESEED, NEGATIVE, DIRECTION, TINY, HUGE, MASS_ZOMBIE, ROW_JUMP, TEST_FIELD }
const NAMES: Array[String] = ["CTRL+C / CTRL+V", "404 NOT FOUND", "INTEGER OVERFLOW", "WRONG ADDRESS", "MEMORY LEAK", "ASSET NOT FOUND", "STACK OVERFLOW", "CTRL+Z", "CTRL+X", "FRIENDLY FIRE", "BOSS.EXE", "RANDOM SEED", "NEGATIVE PRICE", "INVALID ARGUMENT", "FLOAT UNDERFLOW", "SIZE OVERFLOW", "ZOMBIE.ID = CONST", "GROUND POUND", "DEVELOPER TEST FIELD"]
const MAX_COPIES: int = 20
var _context: CharacterSkillContext
var _rng: RandomNumberGenerator
var _runtime: Node
var _timer: float = 0.0
var _next: float = 5.0
var _copies: int = 0
var _leaks: int = 0
var _overflow: Array[WeakRef] = []
var _credit_cards: Array[WeakRef] = []
var _credit: int = 0
var _active: bool = true
var events: int = 0

func _init(context: CharacterSkillContext, rng: RandomNumberGenerator, runtime: Node) -> void:
	_context = context
	_rng = rng
	_runtime = runtime

func compile() -> void:
	var first: int = _rng.randi_range(0, Fault.ROW_JUMP)
	var second: int = _rng.randi_range(0, Fault.ROW_JUMP)
	if second == first: second = (first + 1) % (Fault.ROW_JUMP + 1)
	apply(first)
	apply(second)
	if _rng.randf() < 0.01: apply(Fault.TEST_FIELD)

func _process(delta: float) -> void:
	if not _active or not _context.is_active():
		return
	_timer += delta
	if _timer < _next:
		return
	_timer = 0.0
	_next = _rng.randf_range(4.0, 8.0)
	if _leaks > 0:
		_leaks -= 1
		var report:=Report.new(_context,Fault.LEAK,"MEMORY LEAK",events%2)
		report.capture()
		_copy(false)
		report.diff(&"copy")
		if not report.marks.is_empty(): _present(report)
	apply(_rng.randi_range(0, Fault.ROW_JUMP))

## [param fault] 是显式枚举，便于隔离验收覆盖每个事件。
func apply(fault: int) -> void:
	if not _active or not _context.is_active() or fault < 0 or fault >= NAMES.size():
		return
	events += 1
	var friends: Array[Plant000Base] = CharacterSkillTargetQuery.friendly_plants(_context)
	var enemies: Array[Character000Base] = _context.hostile_targets(false)
	var actor: Plant000Base = friends[_rng.randi_range(0, friends.size() - 1)] if not friends.is_empty() else null
	var hostile: Zombie000Base = enemies[_rng.randi_range(0, enemies.size() - 1)] as Zombie000Base if not enemies.is_empty() else null
	var report:=Report.new(_context,fault,NAMES[fault],events%2)
	if fault in [Fault.COPY,Fault.UNDO,Fault.CUT,Fault.BOSS,Fault.RESEED,Fault.MASS_ZOMBIE,Fault.TEST_FIELD]: report.capture()
	match fault:
		Fault.COPY:
			for _i: int in range(4): _copy(_rng.randf() < 0.5)
		Fault.MISSING:
			if hostile != null and Entities.ZOMBIES.has(int(hostile.zombie_type)):
				report.point(hostile.global_position,&"erase","404")
				_context.game.zombie_manager.retire_converted_zombie(hostile)
			elif actor != null and Entities._plant_eligible(actor):
				report.point(actor.global_position,&"erase","404")
				actor.death_recording_enabled = false
				actor.is_can_death_language = false
				PlantRevivalArchive.clear(actor.plant_cell)
				actor.character_death_disappear()
		Fault.OVERFLOW:
			if actor != null:
				actor.apply_character_skill_attack_bonus(get_instance_id(), 19.0)
				_overflow.append(weakref(actor))
				report.point(actor.global_position,&"overflow","x20")
		Fault.WRONG_ADDRESS, Fault.FRIENDLY:
			for plant: Plant000Base in friends:
				if _runtime._rules.add_attack_fault(plant, fault == Fault.FRIENDLY):
					report.point(plant.global_position,&"friendly" if fault==Fault.FRIENDLY else &"address","FRIEND?" if fault==Fault.FRIENDLY else "0x??")
		Fault.LEAK:
			_leaks = mini(6, _leaks + 4)
		Fault.ASSET: report.resources(_runtime.reroll_visuals(1),&"asset")
		Fault.STACK:
			if actor != null:
				var shots: int=0
				for _i: int in range(8):
					if Payload.bonus_shot(_context,actor,_rng): shots+=1
				if shots>0: report.point(actor.global_position,&"stack","x%d"%shots)
		Fault.UNDO:
			var revived: int = 0
			for cell: PlantCell in _context.board.cells():
				if revived >= 5: break
				if PlantRevivalArchive.can_revive(cell):
					var plant: Plant000Base = PlantRevivalArchive.revive(cell, 0.8, null, true)
					if plant != null:
						_runtime.infect_actor(plant, false)
						revived += 1
		Fault.CUT:
			if actor != null and hostile != null and actor.lane == hostile.lane and Entities.ZOMBIES.has(int(hostile.zombie_type)):
				var cell: PlantCell = CharacterSkillTargetQuery.grid_target_cell(_context.board, hostile)
				var original_x: float = actor.plant_cell.get_spawn_global_position().x
				if cell != null and actor.plant_cell.relocate_plant(actor, cell):
					hostile.global_position.x = original_x
			elif actor != null:
				for cell: PlantCell in _context.board.cells():
					if actor.plant_cell.relocate_plant(actor, cell): break
		Fault.BOSS:
			_copy(true, true)
			report.resources(_runtime.reroll_visuals(3),&"huge")
			for at: Vector2 in Special.burst(_context,_rng,self): report.point(at,&"burst")
		Fault.RESEED:
			_runtime.converted_plants += Entities.rewrite_plants(_context, _rng, 4)
			_runtime.converted_zombies += Entities.rewrite_zombies(_context, _rng, 6)
			if _context.is_active(): _runtime._scan(true, true)
		Fault.NEGATIVE:
			var first_card: int=_credit_cards.size()
			_negative_price()
			for i: int in range(first_card,_credit_cards.size()):
				var card: Card=_credit_cards[i].get_ref() as Card
				if is_instance_valid(card): report.screen_point(card.get_global_transform_with_canvas().origin,&"price","REFUND")
		Fault.DIRECTION:
			report.direction(_runtime.randomize_trajectories())
		Fault.TINY: report.resources(_runtime.reroll_visuals(2),&"tiny")
		Fault.HUGE: report.resources(_runtime.reroll_visuals(3),&"huge")
		Fault.MASS_ZOMBIE:
			var species: int = Entities.ZOMBIES[_rng.randi_range(0, Entities.ZOMBIES.size() - 1)]
			_runtime.converted_zombies += Entities.rewrite_zombies(_context, _rng, Entities.ZOMBIE_LIMIT, species)
			if _context.is_active(): _runtime._scan(true)
		Fault.ROW_JUMP:
			for at: Vector2 in Special.row_jump(_context,_rng,self,_runtime._visual): report.point(at,&"landing")
		Fault.TEST_FIELD:
			report.resources(_runtime.reroll_visuals(1),&"asset")
			for at: Vector2 in Special.burst(_context,_rng,self,3): report.point(at,&"burst")
			for _i: int in range(6): _copy(_rng.randf() < 0.5)
			report.direction(_runtime.randomize_trajectories())
	if fault in [Fault.COPY,Fault.UNDO,Fault.CUT,Fault.BOSS,Fault.RESEED,Fault.MASS_ZOMBIE,Fault.TEST_FIELD]:
		var mode: StringName=&"revive" if fault==Fault.UNDO else (&"replace" if fault in [Fault.RESEED,Fault.MASS_ZOMBIE] else &"copy")
		report.diff(mode,fault in [Fault.RESEED,Fault.MASS_ZOMBIE])
	_present(report)

## 只保留最多3个短反馈；运行时退出时统一清理。
func _present(report: RefCounted) -> void:
	if not _context.is_active(): return
	while get_child_count()>=3:
		var old: Node=get_child(0)
		remove_child(old)
		old.queue_free()
	add_child(FaultFX.new(report))

func _copy(enemy: bool, giant: bool = false) -> void:
	if _copies<MAX_COPIES and Copy.one(_context,_rng,_runtime,enemy,giant):
		_copies+=1

func _negative_price() -> void:
	if not is_instance_valid(_context.game.card_slot_root): return
	for card: Card in _context.game.card_slot_root.curr_cards:
		if not is_instance_valid(card) or card.card_context != Card.CardContext.Battle or card.is_free_temporary: continue
		if _rng.randf() < 0.55 and not card.signal_card_use_end.is_connected(_refund):
			card.set_battle_price_offset_source(get_instance_id(), -card.sun_cost - 300)
			card.signal_card_use_end.connect(_refund)
			_credit_cards.append(weakref(card))

func _refund(_card: Card) -> void:
	if not _active or not _context.is_active() or _credit >= 1200: return
	var slot: CardSlotBattle = _context.sun_slots()
	if slot != null:
		var value: int = mini(1200 - _credit, _rng.randi_range(1, 4) * 25)
		slot.sun_value += value
		_credit += value

func shutdown() -> void:
	_active = false
	for reference: WeakRef in _overflow:
		var plant: Plant000Base = reference.get_ref() as Plant000Base
		if is_instance_valid(plant): plant.apply_character_skill_attack_bonus(get_instance_id(), 0.0)
	for reference: WeakRef in _credit_cards:
		var card: Card = reference.get_ref() as Card
		if is_instance_valid(card):
			card.set_battle_price_offset_source(get_instance_id(), 0)
			if card.signal_card_use_end.is_connected(_refund): card.signal_card_use_end.disconnect(_refund)
	_overflow.clear()
	_credit_cards.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	set_process(false)
