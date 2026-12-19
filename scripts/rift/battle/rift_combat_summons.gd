## 本场临时实体生成事务。永久卡与独立战斗身份分离，原生放置和真实容量共同提交。
extends RefCounted
class_name RiftCombatSummons

## 本场门面。
var _p: RiftAffixProgram
## 每个永久来源仅有一次繁殖/替补资格；不会由复制体递归增殖。
var _cloned: Dictionary[String,bool]={}
var _replaced: Dictionary[String,bool]={}
## 实际已选中的替补原卡；不允许同卡重复进入战场。
var _reserves: Dictionary[String,bool]={}
## 繁殖产生的新增容量预留，死亡不退还。
var _clone_costs: Dictionary[String,int]={}
## 原死者预留的容量最低值；卸弹不能使实际替补预算凭空消失。
var _reserve_floors: Dictionary[String,int]={}
## 同场创建序号；稳定候选随机流。
var _sequence: int=0

## [param program] 本场唯一门面。
func _init(program: RiftAffixProgram) -> void:
	_p=program
	_p.build.combat_capacity_adjustment=capacity_adjustment

## [param formation] 原永久部署候选；[param equipment] 真实永久弹槽候选。
## 临时配方只贡献额外容量或已有预留的差额，不重复计价。
func capacity_adjustment(formation: Dictionary,equipment: Dictionary) -> int:
	var extra: int=0
	for cost: int in _clone_costs.values():
		extra+=cost
	for uid: String in _reserve_floors:
		if not formation.has(uid):
			extra+=_reserve_floors[uid]
			continue
		var cost: int=int(_p.build.inventory.loadout_capacity(uid,equipment.get(uid,[])).total)
		extra+=maxi(0,_reserve_floors[uid]-cost)
	return extra

## [param actor] 首次真实击杀的仍存活来源。消费一次机会后才冻结临时配方，杜绝递归复制权限。
func request_clone(actor: RiftClassicActor) -> void:
	if not actor.rules.has("breed") or _p.loadouts.is_temporary(actor.uid) or _cloned.has(actor.uid) or actor.living()==null:
		return
	_cloned[actor.uid]=true
	var uid: String=_p.loadouts.create_temporary(actor.uid,"clone",float(actor.rules.breed))
	if uid.is_empty():
		return
	var cost: int=ceili(_p.loadouts.cost(actor.uid)*float(actor.rules.breed))
	if _p.build.used_capacity()+cost>_p.build.effective_capacity():
		_p.loadouts.discard_candidate(uid)
		return
	_clone_costs[uid]=cost # 在事件入队前预留，任何实时换装也必须遵守。
	var cells: Array[PlantCell]=_p.game.board.neighbors(actor.living().plant_cell)
	var candidates: Array[StringName]=[]
	for cell: PlantCell in cells:
		if cell!=actor.living().plant_cell and cell.row_col.y<5:
			candidates.append(cell.cell_id)
	candidates.sort()
	_p.submit({"affix_event":"classic_spawn","uid":uid,"cells":candidates,"kind":"clone"})

## [param actor] 真实死亡的常驻卡；[param plant] 原死者实体。替补消耗原死者的冻结预算。
func request_reserve(actor: RiftClassicActor,plant: Plant000Base) -> void:
	if not actor.rules.has("reserve") or _p.loadouts.is_temporary(actor.uid) or _replaced.has(actor.uid):
		return
	_replaced[actor.uid]=true
	var budget: int=_p.loadouts.cost(actor.uid)
	var candidates: Array[String]=[]
	for uid: String in _p.build.base_ids():
		if not _p.build.cell_for(uid).is_empty() or _p.plants.has(uid) or _reserves.has(uid):
			continue
		if not bool(_p.build.base_definition(uid).get("ash",false)) and _p.loadouts.cost(uid)<=budget:
			candidates.append(uid)
	if candidates.is_empty():
		return
	candidates.sort()
	var rng:=RandomNumberGenerator.new()
	_sequence+=1
	rng.seed=hash([_p.build.combat_seed,_sequence,"reserve"])
	# 在安全物理步按已冻结随机顺序尝试合法原生配方；不重抽品阶或属性。
	for index: int in range(candidates.size()-1,0,-1):
		var chosen: int=rng.randi_range(0,index)
		var previous: String=candidates[index]
		candidates[index]=candidates[chosen]
		candidates[chosen]=previous
	_reserve_floors[actor.uid]=budget
	_p.submit({"affix_event":"classic_reserve","source":actor.uid,"cell":plant.plant_cell.cell_id,"candidates":candidates,"budget":budget})

## [param event] 已冻结的生成事务。只从原安全队列执行原生占格。
func resolve(event: Dictionary) -> void:
	if event.affix_event=="classic_spawn":
		for identity: StringName in event.cells:
			if _commit(str(event.uid),_p.game.board.cell_by_id(identity)):
				return
		_clone_costs.erase(event.uid)
		_p.loadouts.discard_candidate(event.uid)
		return
	var cell: PlantCell=_p.game.board.cell_by_id(StringName(event.cell))
	for source: String in event.candidates:
		if _reserves.has(source) or _p.loadouts.cost(source)>int(event.budget):
			continue
		var uid: String=_p.loadouts.create_temporary(source,"reserve",1.0)
		if uid.is_empty():
			continue
		if _commit(uid,cell):
			_reserves[source]=true
			return
		_p.loadouts.discard_candidate(uid)
	_reserve_floors.erase(event.source)

## [param uid] 临时配方，[param cell] 实际目标格。只允许原生预检并成功占格的真实单格植物。
func _commit(uid: String,cell: PlantCell) -> bool:
	if not RiftShotEmitter.is_battle_active(_p.game):
		return false
	var plan: RiftCombatPlacement=RiftCombatPlacement.prepare(_p,uid,cell)
	return plan!=null and is_instance_valid(plan.commit())

## 离场解除本场容量投影，不留下临时余额和引用。
func clear() -> void:
	_p.build.combat_capacity_adjustment=Callable()
	_clone_costs.clear()
	_reserve_floors.clear()
	_p=null
