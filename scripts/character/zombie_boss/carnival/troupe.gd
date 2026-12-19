## 马戏班的花名册。只追踪压轴技能亲自叫到场的演员，真实登场才有起算时间。
extends RefCounted

## 人间大炮在入树前就要订好两次连演。
const CART := CharacterRegistry.ZombieType.Z057CarnivalCannon
## 某名演员的一张入场券。场记从不延长战斗单位的寿命。
class PassStub:
	## 真实演员，可被退役、死亡或取代。
	var actor: WeakRef
	## 场记的本场交战时刻。战斗秒。
	var arrived := 0.0
	## 加速截止时刻。无加速的演员与入场时刻相同。
	var until := 0.0
	## 本次指令给出的速率，正常为一倍。
	var rate := 1.0
	## 已被终场击杀信号记入倒彩，同一演员不可重复记。
	var used := false

## 按实例号保存近场演员。
var cast: Dictionary[int,PassStub] = {}
## 以本次场记在树内的唯一编号作为加速来源。
var caller: Node2D
## 前五个半战斗秒属于刚亮相就谢幕。
const EARLY := 5.5

## [param lead] 为本场丑小狸，指令只经敌方正式召唤通道发出。
## [param species] 在 [param row] 行的 [param x] 地面位置按 [param tier] 入场。
## [param rate] 和 [param duration] 为同时作用于走路、攻击的倍率及战斗秒数。拒绝入场返回空。
func invite(lead: ZB000Base, species: int, row: int, x: float, tier: StringName, rate := 1.0, duration := 0.0) -> Zombie000Base:
	var manager: ZombieManager = lead.arena.zombie_manager # 与首领使用同一块棋盘。
	if lead.is_death or lead.arena._round_end_claimed or not lead.admits_skill_summon(manager,species,tier):
		return null
	var setup := _double if species==CART else Callable() # 完成入树初始化前订好节目。
	var actor := manager.create_skill_zombie(species,row,x,tier,null,setup,lead.summon_spawn_parameters()) # 不参与刷新与掉落。
	if not is_instance_valid(actor) or actor.is_death or actor.is_hypno:
		return null
	var stub := PassStub.new() # 加速与速杀计时同源。
	stub.actor = weakref(actor)
	stub.arrived = caller.elapsed
	stub.until = stub.arrived+duration
	stub.rate = rate
	cast[actor.get_instance_id()] = stub
	actor.hp_component.combat_health_lost.connect(_cut.bind(actor))
	if rate>1.0:
		actor.set_action_speedup(caller.get_instance_id(),rate)
	return actor

## [param actor] 是已分好行、未入树的礼炮手。
func _double(actor: Zombie000Base) -> void:
	actor.encore()

## 实战攻击 [param loss] 在血池结算完后返回，只认 [param actor] 的致命一次。强制退役、卸甲、自爆和剧院机关不计。
func _cut(loss: int, actor: Zombie000Base) -> void:
	if loss<=0 or not is_instance_valid(actor) or not actor.hp_component.is_death:
		return
	if actor.is_hypno or actor.retiring_from_battle or caller.stage.desk.field.stage_hit:
		return
	if actor is Zombie016Jackbox and actor.is_pop and actor.bomb_component_jackbox.is_bomb:
		return
	var stub := cast.get(actor.get_instance_id()) as PassStub # 逾期离场的信号也可安全丢弃。
	if stub==null or stub.used or caller.elapsed-stub.arrived>EARLY:
		return
	stub.used = true
	caller.heckle()

## [param ending] 在离开本场时强制归还加速。正常逐帧检查魅惑、退役、加速与嘲笑各自的截止时刻。
func check(ending := false) -> void:
	for id: int in cast.keys(): # 回收期间可能删掉本张入场券。
		var stub := cast[id] # 这张券从未发给召唤物的后代。
		var actor := stub.actor.get_ref() as Zombie000Base # 已经回收的演员不用再改速度。
		if not is_instance_valid(actor):
			cast.erase(id)
			continue
		var gone := ending or stub.used or actor.is_death or actor.retiring_from_battle or actor.is_hypno # 真正退出。
		if stub.rate>1.0 and (gone or caller.elapsed>=stub.until):
			if not actor.is_death:
				actor.set_action_speedup(caller.get_instance_id(),1.0)
			stub.rate = 1.0
		if gone or stub.rate<=1.0 and caller.elapsed-stub.arrived>EARLY:
			if actor.hp_component.combat_health_lost.is_connected(_cut.bind(actor)):
				actor.hp_component.combat_health_lost.disconnect(_cut.bind(actor))
			cast.erase(id)
