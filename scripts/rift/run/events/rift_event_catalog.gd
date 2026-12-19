## 事件权威叙事、权重及动作声明。只保存数据，不维护Run或执行界面。
extends Resource
class_name RiftEventCatalog

## 事件ID -> 内容、权重、谜题类型和行动分支。
@export var events: Dictionary={}
## 2 使用适用性过滤及冻结候选池；旧开发事件保持原协议。
@export var revision: int=1
## 事件货币参考基准分段；不覆盖实际卡/书售价。
@export var economy_floors: Array[int]=[]
@export var economy_values: Array[int]=[]
## 允许的目标类型，界面只展示所需选择，不展示效果。
const TARGETS: Array[String]=["","base","card","bare_projectile","fresh_base","strategy","star","book","affix","trial"]

## 内容结构与实际可执行操作必须一致。
func is_valid() -> bool:
	if events.is_empty() or economy_floors.is_empty() or economy_floors.size()!=economy_values.size() or economy_floors[0]!=1:
		return false
	var previous: int=0 # 楼层段严格递增。
	for index: int in economy_floors.size():
		if economy_floors[index]<=previous or economy_values[index]<=0:
			return false
		previous=economy_floors[index]
	var total: int=0 # 30项固定总权重1000。
	for id: Variant in events:
		var event: Variant=events[id] # 每项独立定义。
		if not id is String or id.is_empty() or not event is Dictionary or not event.get("name") is String or not event.get("story") is String or not RiftRandom.valid_weight(event.get("weight")) or int(event.weight)<=0 or not event.get("puzzle") in ["","clock","boxes"] or not event.get("choices") is Array or event.choices.size()<2:
			return false
		var seen: Dictionary={} # 同事件选项身份不能重复。
		for choice: Variant in event.choices:
			if not _valid_choice(choice,event.puzzle) or seen.has(choice.id):
				return false
			seen[choice.id]=true
		total+=int(event.weight)
	return total==1000

## [param choice] 单个行动，[param puzzle] 已定义的谜题类型。
func _valid_choice(choice: Variant,puzzle: String) -> bool:
	if not choice is Dictionary or not choice.get("id") is String or choice.id.is_empty() or not choice.get("label") is String or not (choice.get("target") in TARGETS or RiftEventSelection.supports(str(choice.get("target","")))) or not PlantCardInstance.is_positive_integer(choice.get("min_floor")) or not PlantCardInstance.is_nonnegative_integer(choice.get("max_floor")) or (int(choice.max_floor)>0 and int(choice.max_floor)<int(choice.min_floor)) or not choice.get("branches") is Array or choice.branches.is_empty():
		return false
	var total: int=0 # 互斥分支的权重总和。
	for branch: Variant in choice.branches:
		if not branch is Dictionary or not branch.get("text") is String or not RiftRandom.valid_weight(branch.get("weight")) or int(branch.weight)<=0 or not branch.get("ops") is Array:
			return false
		total+=int(branch.weight)
		var followups: int=0 # 一次行动最多开启一个后续选择。
		for effect: Variant in branch.ops:
			if not RiftEventSchema.valid(effect,str(choice.target),puzzle):
				return false
			followups+=int(effect.op in ["pick_books","exchange_books","pick_stars","socket_marks","compound"])
		if followups>1:
			return false
	return total==1000

## [param floor_index] 取得时楼层，延迟合同用此时金额冻结。
func value_at(floor_index: int) -> int:
	var result: int=economy_values[0] # 首层参考。
	for index: int in economy_floors.size():
		if floor_index<economy_floors[index]:
			break
		result=economy_values[index]
	return result

## [param floor_index] 当前层，[param percent] 基准百分比。最接近5，半数向远离零方向取整。
func cash(floor_index: int,percent: int) -> int:
	return roundi(float(value_at(floor_index))*percent/500.0)*5

## [param state] 已选房间，抽取只依赖独立用途，不读取当前库存/血量。
func eligible_ids(state: RiftRunState) -> Array:
	var ids: Array=[]
	for id: String in events:
		var event: Dictionary=events[id]
		if revision<2:
			ids.append(id)
			continue
		var usable: bool=false
		for choice: Dictionary in event.choices:
			if choice.id=="leave":
				continue
			var floor_index: int=int(state.data.floor)
			if floor_index<int(choice.min_floor) or (int(choice.max_floor)>0 and floor_index>int(choice.max_floor)):
				continue
			var kind: String=str(choice.target)
			if RiftEventSelection.supports(kind):
				usable=RiftEventSelection.has_target(state,kind)
			elif kind.is_empty():
				usable=true
				for branch: Dictionary in choice.branches:
					for effect: Dictionary in branch.ops:
						if effect.op=="stasis" and not state.data.event_perks.stasis.is_empty() or effect.op=="rewinds" and int(state.data.lives)>=RiftRunRules.INITIAL_LIVES:
							usable=false
						if effect.op=="compound" and not RiftEventComposite.can_complete(state.rules.build_catalog.affix_catalog,state.data.books,[],int(effect.count)):
							usable=false
			if usable:
				break
		if usable:
			ids.append(id)
	ids.sort()
	return ids

## 进入房间冻结可用池，读档绝不以奖励后的库存重抽。
func draw(state: RiftRunState,frozen: Array=[]) -> String:
	var ids: Array=frozen if not frozen.is_empty() else eligible_ids(state)
	if ids.is_empty():
		return ""
	ids=ids.duplicate()
	ids.sort()
	var weights: Array[int]=[]
	for id: String in ids:
		weights.append(int(events[id].weight))
	var rng: RandomNumberGenerator=RiftRandom.stream(int(state.data.seed),RiftRunFlow.action_scope(state,"event:identity"))
	return str(ids[RiftRandom.weighted_index(weights,rng)])

## [param id] 事件身份，[param choice_id] 行动身份；不存在返回空。
func choice_for(id: String,choice_id: String) -> Dictionary:
	for choice: Dictionary in events.get(id,{}).get("choices",[]):
		if choice.id==choice_id:
			return choice
	return {}
