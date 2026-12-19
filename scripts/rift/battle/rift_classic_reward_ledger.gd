## 只记录真实战斗事实，永久卡、阳光、书籍均交给原 Run 候选事务。
extends RefCounted
class_name RiftClassicRewardLedger

## 本场事件门面。
var _p: RiftAffixProgram
## 已记录的真实击杀身份；不持有敌人节点。
var _kills: Dictionary[int,bool]={}
## 赏金及其合格击杀次数。
var _bounty: int=0
## 开战时实际参与部署的利息持有者。
var _interest_count: int=0

## [param program] 同场宿主。
func _init(program: RiftAffixProgram) -> void:
	_p=program

## 部署成功后冻结真实利息贡献；死亡不重算。
func start() -> void:
	for actor: RiftClassicActor in _p.classic.actors.values():
		if actor.living()!=null and actor.rules.has("interest"):
			_interest_count+=1

## [param receipt] 原生伤害回执，[param values] 冻结的实际来源机制。
func hit(receipt: Dictionary,values: Dictionary) -> void:
	var casualty: Character000Base=receipt.get("casualty") as Character000Base
	if not is_instance_valid(casualty) or casualty.is_hypno or not values.has("bounty"):
		return
	var id: int=casualty.get_instance_id()
	if not _kills.has(id):
		_kills[id]=true
		_bounty+=int(values.bounty)

## 胜利时真实幸存参与者的去重身份；继承词条不产生跨房间成长。
func snapshot() -> Dictionary:
	var survivors: Array[String]=[]
	for uid: String in _p.classic.actors:
		if _p.loadouts.is_temporary(uid) or _p.classic.actors[uid].living()==null:
			continue
		var records: Array=_p.build.affixes(uid)
		if RiftAffixCatalog.sum_effect(records,"veteran")>0.0 or RiftAffixCatalog.sum_effect(records,"treasure")>0.0:
			survivors.append(uid)
	survivors.sort()
	return {"bounty":_bounty,"kills":_kills.size(),"interest_count":_interest_count,"survivors":survivors}
