## 一次实际攻击组的冻结取弹结果与原生动画刻点。每次刻点只消费指定的真实发射位。
extends RefCounted
class_name RiftVolleySession

## 原生动画请求代号、冻结基座和完整取弹序列。
var serial: int
var base: Dictionary
var selected: Array[String]
## 每个逻辑位的实际槽遍历序号；发射时由唯一投影读取弹药和刻印。
var cycles: Array[int]
var physical: Array[int]
## 逻辑弹与原生弹口分离：全弹可超过基座原生发射位数。
var sites: Array[int]=[]
var _full_pending: bool=false
var full_mode: bool=false
const Routes = preload("res://scripts/rift/battle/rift_volley_route_plan.gd")
var projection: Dictionary
var completed_cycles: int=0
## 原生离手通道 -> 尚未消费的索引批次。
var _channels: Dictionary={}
## 已实际生成主弹；只在整个组结束时交给经典词条。
var volley: Array[Dictionary]=[]
## 取弹是否跨过遍历边界。
var traversed: bool=false
## 尚未实际消费的逻辑位数（包括空槽）。
var remaining: int

## [param request] 调度请求，[param definition] 冻结基座，[param selector] 实际取弹器，[param loadouts] 装配权威。
func _init(request: int,definition: Dictionary,selector: RiftAmmoSelector,loadouts: RiftBattleLoadouts) -> void:
	serial=request
	base=definition
	var before: int=selector.cycle_index() # 整组只取一次完整槽序。
	projection=preload("res://scripts/rift/battle/rift_slot_program.gd").project(loadouts,str(base.uid))
	var plan: Dictionary=RiftAffixCatalog.Magazine.selection(projection.magazine,projection.raw,base.emission_sites.size())
	physical=[]
	if not plan.is_empty():
		selected.assign(plan.selected)
		physical.assign(plan.physical)
		sites.assign(plan.sites)
		cycles.resize(selected.size())
		full_mode=bool(plan.full)
		cycles.fill(serial if full_mode else -1)
		completed_cycles=int(full_mode and not selected.is_empty())
		_full_pending=full_mode
	else:
		selected=selector.select(projection.sequence,base.emission_sites.size())
		for index: int in selector.last_slots:
			physical.append(int(projection.physical[index]))
		cycles=selector.last_cycles.duplicate()
		completed_cycles=selector.cycle_index()-before
		for index: int in selected.size():
			sites.append(index)
	traversed=completed_cycles>0
	remaining=selected.size()
	_channels=RiftBaseSchema.release_plan(base) if remaining>0 else {}

## 全弹只在真实离手点选取当前有敌人的方向；不提前冻结已经移位的目标。
func release_sites(attack: AttackComponentBulletBase) -> Array[int]:
	return Routes.assign(attack,base,selected.size(),serial) if full_mode else sites

## [param channel] 原生离手通道；多余动画回调不生成额外攻击。
func take(channel: int) -> Array:
	if _full_pending:
		_full_pending=false
		var full: Array=[]
		for index: int in selected.size():
			full.append(index)
		remaining=0
		_channels.clear()
		return full
	var batches: Array=_channels.get(str(channel),[]) # 当前动画通道独立推进。
	if batches.is_empty():
		return []
	var batch: Array=batches.pop_front()
	remaining-=batch.size()
	return batch

## [param program] 同场事件门面；[param attack] 真实弹口；[param entry] 本刻点；[param receiver] 回执入口。
func publish(program: RiftAffixProgram,attack: AttackComponentBulletBase,entry: Dictionary,receiver: Callable) -> void:
	var plant: Plant000Base=attack.owner as Plant000Base
	var slot: int=physical[int(entry.index)]
	var identity: String=str(selected[int(entry.index)])
	var ordinal: int=int(program.fire.counts.get(str(base.uid),0))+1
	var definition: Dictionary=preload("res://scripts/rift/battle/rift_event_payload.gd").project(program.loadouts,str(base.uid),identity,slot,ordinal)
	var claims: Array[String]=[]
	var factor: float=program.fire.first_factor(str(base.uid),base.affixes,claims)*program.fire.first_factor(str(definition.uid),definition.affixes,claims)
	var pitch: float=program.game.board.local_pitch(plant.plant_cell).x
	var shot: Dictionary=RiftShotEmitter.capture(entry.parameters,definition,pitch,base,factor,RiftShotEmitter.Source.ROOT,plant)
	RiftShotGeometry.project(shot,entry)
	program.fire.prepare_root(shot,str(base.uid),definition,base,cycles[int(entry.index)])
	program.fire.reworked.prepare(shot,physical[int(entry.index)],projection)
	program.classic.firing.prepare_shot(shot,plant)
	program.fire.reworked.project_shot(shot,base)
	if not RiftShotEmitter.spawn(program.game,shot,receiver,program):
		return
	program.fire.consume_first(claims)
	program.fire.commit_root(shot,plant)
	program.classic.firing.committed(shot,plant)
	preload("res://scripts/rift/battle/rift_magazine_burst.gd").on_release(program,shot,base,projection,volley.is_empty())
	volley.append(shot)
