## 本场经典阵容联动：原生邻接、真实实体与一次性开战献祭。
extends RefCounted
class_name RiftClassicRoster

## 唯一附魔事件门面。
var _p: RiftAffixProgram
## 本次候选的临时继承配方与实际待献祭对象。
var _plan: Dictionary = {}

## [param program] 同场附魔宿主。
func _init(program: RiftAffixProgram) -> void:
	_p = program

## 整批部署前确定全部开战配方，避免先生成再重写物种组件。
func prepare() -> void:
	_plan = RiftClassicFormation.sacrifice_plan(_p.game.board, _p.build)
	_p.loadouts.install_opening(_plan.get("overlay",{}))

## 部署失败时释放未兑现的候选。
func cancel() -> void:
	_plan.clear()
	_p.loadouts.cancel_opening()

## 全部实际占格提交后、首个物理步前执行真实献祭。
func start() -> void:
	_p.classic.rewards.start()
	# 安魂曲只读取永久持有者及开战阵容；继承不倒流触发开战事件。
	var formation: Dictionary = _p.build.formation()
	for uid: String in formation:
		if _p.living(uid)==null or RiftAffixCatalog.sum_effect(_p.build.affixes(uid),"requiem")<=0.0:
			continue
		var donor: String = RiftClassicFormation.front(_p.game.board,formation,uid)
		var source: Plant000Base = _p.living(donor)
		if source!=null:
			_p.life.emit_death_payload(source,donor)
	for uid: String in _plan.get("victims",[]): # 先前冻结的合法单向献祭顺序。
		var plant: Plant000Base = _p.living(uid)
		if plant != null:
			plant.hp_component.Hp_loss_death(false) # 真正原生死亡，亡语和档案照常。
	for actor: RiftClassicActor in _p.classic.actors.values(): # 开战资源增益一次冻结，换装不重复结算。
		if actor.living()!=null:
			actor.growth+=float(actor.rules.get("spare_damage",0.0))*maxi(0,_p.build.effective_capacity()-_p.build.used_capacity())+RiftClassicAffixRules.wealth_bonus(_p.build.entry_sun,float(actor.rules.get("wealth_damage",0.0)))
	refresh()

## 真实邻接只在部署、死亡、复生时重算；不逐帧扫描整张棋盘。
func refresh() -> void:
	for uid: String in _p.classic.actors:
		var actor: RiftClassicActor = _p.classic.actors[uid]
		var plant: Plant000Base = actor.living()
		if plant == null:
			continue
		var rules: Dictionary = actor.rules
		var species: int = int(_p.base_snapshot(uid).species)
		var neighbors: Array[String] = _p.neighbors(plant)
		var distinct: Dictionary = {} # 不同物种只计一次。
		var nuts: int = 0
		var flags: int = 0
		var bonus: float = 0.0
		actor.formation_pierce = false
		for other: String in neighbors:
			var ally: Plant000Base = _p.living(other)
			if ally == null or ally.hp_component.is_death:
				continue
			var ally_species: int = int(_p.base_snapshot(other).species)
			if ally_species != species:
				distinct[ally_species] = true
			if ally_species in RiftClassicFormation.NUTS:
				nuts += 1
			var ally_rules: Dictionary = _p.classic.actors[other].rules
			actor.formation_pierce = actor.formation_pierce or ally_rules.has("lob_support")
			if _p.game.board.right_of(ally.plant_cell) == plant.plant_cell:
				flags += int(ally_rules.get("war_flag",0))
			bonus += float(ally_rules.get("same_aura",0.0)) if ally_species == species else 0.0
		actor.flag_groups = flags
		actor.formation_damage = bonus + distinct.size() * float(rules.get("diversity",0.0))
		if neighbors.is_empty():
			actor.formation_damage += float(rules.get("lone",0.0))
		plant.hp_component.damage_reduction.set_source(_p.get_instance_id(), 1.0 - pow(1.0-float(rules.get("nut_guard",0.0)),nuts))
		actor.refresh(_p.timeline.elapsed)

## 已提交的全部献祭主体/受体必须仍为活体；否则整批回滚，不凭空继承。
func ready_to_start() -> bool:
	for uid: String in _plan.get("overlay",{}):
		if _p.living(uid)==null:
			return false
	for uid: String in _plan.get("victims",[]):
		if _p.living(uid)==null:
			return false
	return true
