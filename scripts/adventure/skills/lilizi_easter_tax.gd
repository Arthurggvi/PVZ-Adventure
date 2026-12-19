## 税务局：借用原生产接收器拦截产阳，定期扣真实战斗余额；真正死亡才吐回已收税。
extends RefCounted
var _context: CharacterSkillContext
var _records: Dictionary[int, Dictionary] = {}
var _owner: WeakRef
var _active: bool = true

func _init(context: CharacterSkillContext, owner: Node) -> void:
	_context = context
	_owner = weakref(owner)

func install() -> int:
	for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(_context):
		if _records.size() >= 3: break
		var producer: CreateSunComponent = CreateSunComponent.for_plant(plant)
		if producer == null or producer.production_sink.is_valid(): continue
		var id: int = plant.get_instance_id()
		var sink: Callable = _intercept.bind(id)
		var death: Callable = _death.bind(id)
		_records[id] = {"plant": weakref(plant), "producer": weakref(producer), "sink": sink, "death": death, "cash": 0}
		producer.production_sink = sink
		plant.signal_character_death.connect(death)
	return _records.size()

## 拦截这一份真实生产，不发阳光，也不伪造生产奖励。
func _intercept(value: int, _id: int) -> int:
	if not _active or not _context.is_active(): return 0
	# 没生产出来的阳光不计税款，只从真实余额征收。
	return 0

func collect() -> int:
	if not _active or not _context.is_active(): return 0
	var slot: CardSlotBattle = _context.sun_slots()
	if slot == null: return 0
	var total: int = 0
	for id: int in _records.keys():
		var record: Dictionary = _records[id]
		var plant: Plant000Base = record.plant.get_ref() as Plant000Base
		if not CharacterSkillTargetQuery.is_valid_unit(_context, plant, false): continue
		var tax: int = mini(mini(slot.sun_value, 25), 300 - int(record.cash))
		if tax <= 0: continue
		slot.sun_value -= tax
		record.cash += tax
		var owner: Node=_owner.get_ref() as Node
		if is_instance_valid(owner):
			var hud: Vector2=slot.marker_2d_sun_target.get_global_transform_with_canvas().origin if is_instance_valid(slot.marker_2d_sun_target) else Vector2(100,65)
			owner.record(&"tax",{"p":plant.global_position,"amount":tax,"hud":hud})
		total += tax
	return total

func _death(id: int) -> void:
	var record: Dictionary = _records.get(id, {})
	if record.is_empty(): return
	var plant: Plant000Base = record.plant.get_ref() as Plant000Base
	if is_instance_valid(plant) and plant.can_trigger_death_reward(Plant000Base.DeathRewardPolicy.COMBAT) and plant.hp_component.is_death and _context.is_active() and int(record.cash) > 0:
		_refund.call_deferred(plant.global_position, int(record.cash))
	_detach(id)

func _refund(at: Vector2, value: int) -> void:
	if _active and _context.is_active():
		BattleSunDrop.spawn(_context.game, at, value)

func _detach(id: int) -> void:
	var record: Dictionary = _records.get(id, {})
	if record.is_empty(): return
	var producer: CreateSunComponent = record.producer.get_ref() as CreateSunComponent
	if is_instance_valid(producer) and producer.production_sink == record.sink: producer.production_sink = Callable()
	var plant: Plant000Base = record.plant.get_ref() as Plant000Base
	if is_instance_valid(plant) and plant.signal_character_death.is_connected(record.death):
		plant.signal_character_death.disconnect(record.death)
	_records.erase(id)

func shutdown() -> void:
	_active = false
	for id: int in _records.keys(): _detach(id)
