## 乱流单场唯一战斗效果宿主；负责原生发射接入、试炼亡语和安全派生队列。
extends Node
class_name RiftCombatEffects

## 当前战场、构筑及冻结试炼。
var _game: MainGameManager
var _build: RiftBuildState
var _trials: RiftTrialProjection
## 唯一待执行派生队列；物理回调只提交事件。
var _pending: Array[Dictionary]=[]
## 原弹药门面与附魔程序。
var _ammo_runtime: RiftAmmoRuntime
var program: RiftAffixProgram
## 单场敌方固定词条执行域。
var enemy: RiftEnemyAffixRuntime
var _event_perks = null

## [param game] 宿主，[param build] 构筑，[param trials] 试炼。
func setup(game: MainGameManager,build: RiftBuildState,trials: RiftTrialProjection=null,auto_lily: bool=false) -> void:
	_game=game
	_build=build
	_trials=trials
	_ammo_runtime=RiftAmmoRuntime.new(game,self,_queue)
	program=RiftAffixProgram.new()
	program.setup(game,build,_queue,_ammo_runtime,on_hit)
	program.auto_lily=auto_lily
	program.trials=trials
	add_child(program)
	enemy=RiftEnemyAffixRuntime.new(game,program)
	_event_perks=preload("res://scripts/rift/battle/rift_event_battle_perks.gd").new(game,build.event_battle) if not build.event_battle.is_empty() else null

## 胜负判定前只等待立即应兑现的派生，不等待无敌人时的未来攻击。
func has_pending() -> bool:
	return not _pending.is_empty()

## [param receipt] 真实承伤回执，[param point] 碰撞点，[param contact_id] 原接触者，[param shot] 冻结弹体。
func on_hit(receipt: Dictionary,point: Vector2,contact_id: int,shot: Dictionary) -> void:
	if not _active() or bool(receipt.get("duplicate_hit",false)):
		return
	var target: Character000Base=receipt.get("recipient") as Character000Base
	if not is_instance_valid(target) or target.is_hypno:
		return
	program.impact(receipt,point,contact_id,shot)
	if str(shot.get("impact_kind","direct"))!="direct":
		return
	if float(shot.freeze)>0.0:
		AdventurePlantNegativeEffects.apply(target,AdventurePlantNegativeEffects.Kind.FREEZE_CHARGE,0,float(shot.freeze))
	if int(shot.split_count)>0:
		for child: Dictionary in RiftShotEmitter.split(shot,_game.bullets.to_local(point),contact_id,target.get_instance_id()):
			_queue({"shot":child})

## [param zombie] 树外敌人；[param plan] 固定出场规则。
func bind_enemy(zombie: Zombie000Base,plan: Dictionary) -> void:
	enemy.bind(zombie,plan)

## [param zombie] 已执行原生等阶初始化的敌人；统一投影试炼与固定词条。
func prepare_enemy_spawn(zombie: Zombie000Base) -> bool:
	var damage: int=0 # 本场试炼爆破，按原固定伤害相加。
	if _trials!=null:
		if not RiftTrialSpawnAdapter.apply_health(_trials,zombie):
			return false
		RiftTrialSpawnAdapter.apply_bite(_trials,zombie)
		damage=_trials.death_damage(_build.catalog.enemy_threat.reference_score(int(zombie.zombie_type),"base",RiftEnemySpawnPlan.actual_form(zombie)))
	if not enemy.prepare(zombie,damage):
		return false
	program.life.observe_enemy(zombie)
	return true

## [param delta] 原物理战斗秒；附魔时间线及附着共用本物理步。
func flush(delta: float) -> void:
	if not _active():
		return
	if _event_perks!=null:
		_event_perks.advance(delta)
	program.advance(delta)
	_ammo_runtime.advance(delta)
	enemy.advance(delta)
	var batch: Array[Dictionary]=_pending
	_pending=[]
	for event: Dictionary in batch: # 新事件留至下一步，避免同步递归。
		if event.has("enemy_event"):
			enemy.resolve(event)
		elif event.has("affix_event"):
			program.resolve(event)
		elif event.has("ammo_event"):
			_ammo_runtime.resolve(event,on_hit)
		elif event.has("shot"):
			RiftShotEmitter.spawn(_game,event.shot,on_hit,program)
		else:
			CombatExplosion.detonate(_game,event.origin,int(event.lane),int(event.source),bool(event.charmed),int(event.damage),event.profile)

## [param event] 冻结事件，不在碰撞回调直接增删物理节点。
func _queue(event: Dictionary) -> void:
	_pending.append(event)

## 单一战场身份门禁。
func _active() -> bool:
	return RiftShotEmitter.is_battle_active(_game)

## 先解除附魔监听，再清理原弹药状态和队列。
func _exit_tree() -> void:
	if _event_perks!=null:
		_event_perks.close()
		_event_perks=null
	if enemy!=null:
		enemy.clear()
		enemy=null
	if is_instance_valid(program):
		program.clear()
	if _ammo_runtime!=null:
		_ammo_runtime.clear()
		_ammo_runtime=null
	_pending.clear()
