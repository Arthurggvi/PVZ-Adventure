## 单株路灯花的冻结词条、光照名单和状态撤销；共享运行时仅负责时钟和调度。
extends RefCounted
const Light=preload("res://scripts/battle/environment/battle_light_source.gd")
const Visual=preload("res://scripts/adventure/research/plantern_visual.gd")
const MIN_COVERAGE: float=1.0/255.0
var plant: Plant000Base
var identity: int
var rules: Dictionary
var light: Light
var degraded: Dictionary[int,bool]={}
var purified: Dictionary[int,bool]={}
var until_tick: float=1.0
var retired: bool=false
var floor_shown: bool=false

## 扫描共享战局快照，整秒时才处理周期词条；成员进入退出独立记录来源。
func update_members(plants: Array[Plant000Base], zombies: Array, tick: bool, visual: Visual) -> void:
	var next_purified: Dictionary[int,bool]={}
	var next_degraded: Dictionary[int,bool]={}
	if rules.has("plantern_true_form"):
		var at_floor: bool=plant.hp_component.curr_hp<=int(rules["plantern_true_form"].minimum)
		if at_floor and not floor_shown and visual!=null:
			visual.record(&"floor",plant,plant)
		floor_shown=at_floor
	for target: Plant000Base in plants:
		if retired or plant.is_activity_blocked():
			return
		if not is_instance_valid(target) or target.is_death or not is_instance_valid(target.plant_cell) \
				or light.coverage_at(target.plant_cell.get_global_rect().get_center())<MIN_COVERAGE:
			continue
		var id: int=target.get_instance_id()
		if rules.has("plantern_purify"):
			next_purified[id]=true
			if not purified.has(id):
				purified[id]=true # 先登记，避免同步回调死亡时遗留来源。
				target.set_negative_effect_suppression_source(identity,true)
				if visual!=null and target!=plant:
					visual.record(&"purify",plant,target)
		if retired or plant.is_activity_blocked():
			return
		if tick and rules.has("plantern_blessing") and target.plant_type!=CharacterRegistry.PlantType.P026Plantern:
			var amount: int=target.hp_component.heal(maxi(1,roundi(target.hp_component.max_hp*float(rules["plantern_blessing"].fraction))))
			if amount>0 and visual!=null and not retired:
				visual.record(&"heal",plant,target)
	for candidate: Variant in zombies:
		if retired or plant.is_activity_blocked():
			return
		if not is_instance_valid(candidate):
			continue
		var zombie:=candidate as Zombie000Base
		if zombie==null or zombie.is_death or zombie.is_hypno or zombie.retiring_from_battle \
				or zombie.is_queued_for_deletion() or not zombie.can_receive_negative_effects() \
				or not zombie.hurt_box_component.can_be_hit() \
				or light.coverage_at(zombie.hurt_box_component.global_position)<MIN_COVERAGE:
			continue
		var id: int=zombie.get_instance_id()
		if rules.has("plantern_contemplation"):
			next_degraded[id]=true
			if not degraded.has(id):
				degraded[id]=true
				zombie.hp_component.set_temporary_degradation_source(identity,float(rules["plantern_contemplation"].fraction))
				if visual!=null:
					visual.record(&"contemplation",plant,zombie)
		if tick and rules.has("plantern_dispel"):
			var applied: bool=AdventurePlantNegativeEffects.apply(zombie,AdventurePlantNegativeEffects.Kind.FREEZE_CHARGE,identity,
				float(rules["plantern_dispel"].points),0.0,{"control_only":true})
			if applied and visual!=null:
				visual.record(&"dispel",plant,zombie)
		if tick and rules.has("plantern_exorcise") and not zombie.is_death:
			var rule: Dictionary=rules["plantern_exorcise"]
			AdventurePlantNegativeEffects.apply(zombie,AdventurePlantNegativeEffects.Kind.BURN,identity,float(rule.seconds)+0.1)
			AdventurePlantNegativeEffects.apply(zombie,AdventurePlantNegativeEffects.Kind.POISON,identity,float(rule.seconds)+0.1)
			zombie.hp_component.add_stacked_vulnerability(float(rule.vulnerability))
			if visual!=null:
				visual.record(&"exorcise",plant,zombie)
	if not retired and not plant.is_activity_blocked():
		release_missing(next_purified,next_degraded)

## 仅撤销本灯来源；先交换集合，避免状态回调造成嵌套释放。
func release_missing(next_purified: Dictionary[int,bool],next_degraded: Dictionary[int,bool]) -> void:
	var old_purified: Dictionary[int,bool]=purified
	var old_degraded: Dictionary[int,bool]=degraded
	purified=next_purified
	degraded=next_degraded
	for id: int in old_purified:
		if not purified.has(id) and is_instance_id_valid(id):
			var target:=instance_from_id(id) as Plant000Base
			if is_instance_valid(target):
				target.set_negative_effect_suppression_source(identity,false)
	for id: int in old_degraded:
		if not degraded.has(id) and is_instance_id_valid(id):
			var zombie:=instance_from_id(id) as Zombie000Base
			if is_instance_valid(zombie):
				zombie.hp_component.set_temporary_degradation_source(identity,0.0)

func clear_members() -> void:
	release_missing({}, {})
