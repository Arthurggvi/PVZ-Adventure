## 玉米投手实际投掷计划。正常离手与胶片执行共享粒弹、黄油、空袭及赌徒状态。
extends RefCounted
const CornBattle=preload("res://scripts/adventure/research/corn_battle.gd")
const Plan=preload("res://scripts/battle/plant_attack_plan.gd")
const Lob=preload("res://scripts/battle/plant_lob_target_query.gd")
enum Power { HAT=1,SLIPPERY=2,AIR=4,BUTTER_DAY=8,POISON=16,GAMBLER=32,GREEN=64,GENETIC=128 }
const KERNEL_SPACING: float=0.052
## 同一出战卡的赌徒状态；已承诺任务持有数值所有者，不持有母株。
var stacks: int=0

## 空袭粒弹和本行黄油分别检验真实攻击资格。
static func air_payloads(game: MainGameManager,target: Character000Base,row: int,x: float,states: int,p_butter: float) -> int:
	if not is_instance_valid(target):
		return 0
	var result: int=0
	if p_butter>0.0 and Plan.lane_accepts(game,target,row,Vector2(x,0),1.0,states):
		result|=AttackComponentBulletCorn.AIR_BUTTER
	if CornBattle.for_battle(game).can_raid_target(target):
		result|=AttackComponentBulletCorn.AIR_KERNEL
	return result

## [param butter] 为原生装填的类型；空袭仅在实际路线失效时切换到另一合法载荷。
func release(shot: RepeaterShotContext,powers: int,states: int,source_x: float,p_butter: float,
		target: Character000Base,origin: Vector2,aim: Vector2,row: int,lead: float,butter: bool,
		allow_butter: bool,observer: Callable=Callable()) -> bool:
	if not shot.is_active():
		return false
	var battle: Node=CornBattle.for_battle(shot.game)
	var green: bool=(powers & Power.GREEN)!=0
	var air: bool=(powers & Power.AIR)!=0
	butter=butter and not green
	if air:
		var local: bool=(air_payloads(shot.game,target,shot.lane,source_x,states,p_butter) & AttackComponentBulletCorn.AIR_BUTTER)!=0
		if butter and not local:
			butter=false
		allow_butter=allow_butter and local
	var count: int=0 if butter else 1+(4 if (powers & Power.HAT)!=0 else 0)+(2 if green else 0)
	var locks: Array[CornBattle.RaidLock]=[]
	if air and count>0:
		locks=battle.raid_locks(count)
		if locks.is_empty() or locks[0]==null:
			# 原锁消失而仅剩本行黄油时，保留真实有效的备用载荷。
			if p_butter<=0.0 or green:
				return false
			var local_targets: Array[Character000Base]=Lob.candidates(shot.game,shot.lane,source_x,states,DetectComponent.ActiveQuery.Scope.LANE_FORWARD)
			target=Lob.choose(shot.game,local_targets,shot.lane,source_x,states)
			if target==null:
				return false
			aim=target.hurt_box_component.global_position
			row=Lob.target_row(target,shot.lane)
			butter=true
			allow_butter=true
			count=0
	var target_id: int=target.get_instance_id() if is_instance_valid(target) else 0
	if observer.is_valid():
		observer.call()
	for i: int in count:
		var growth: float=1.0+(0.15 if (powers & Power.HAT)!=0 else 0.0)+(0.2 if green else 0.0)
		var weight: float=1.0 if i==0 else (0.15 if (powers & Power.HAT)!=0 and i<=4 else 0.25)
		var damage: int=shot.scaled_damage(roundi(20.0*growth*weight*(1.0+minf(0.5,0.08*stacks))*(0.2 if air else 1.0)))
		battle.launch(shot,CornBattle.Kind.RAID if air else CornBattle.Kind.KERNEL,target_id,origin,aim,row,
			lead+i*KERNEL_SPACING,damage,(powers & Power.POISON)!=0,false,0.0,locks[i] if air else null)
		if (powers & Power.GAMBLER)!=0:
			stacks=mini(7,stacks+1)
	if butter:
		_throw_butter(battle,shot,powers,target_id,origin,aim,row,lead)
	if not green and allow_butter and (powers & Power.SLIPPERY)!=0 and randf()<0.15:
		_throw_butter(battle,shot,powers,target_id,origin,aim,row,lead+maxf(0.10,count*KERNEL_SPACING))
	return true

func _throw_butter(battle: Node,shot: RepeaterShotContext,powers: int,target_id: int,origin: Vector2,aim: Vector2,row: int,delay: float) -> void:
	var cannon: bool=(powers & Power.GENETIC)!=0 and randf()<0.30
	var damage: int=800 if cannon else shot.scaled_damage(40)
	battle.launch(shot,CornBattle.Kind.COB if cannon else CornBattle.Kind.BUTTER,target_id,origin,aim,row,delay,damage,false,(powers & Power.BUTTER_DAY)!=0,4.0)
	stacks=0

## 执行时选真实目标，装填选择与伤害规则仍由原生计划负责。
static func execute_deferred(state,shot: RepeaterShotContext,powers: int,states: int,source_x: float,p_butter: float,
		origin: Vector2,lead: float,butter: bool,sfx: StringName) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var scope: int=DetectComponent.ActiveQuery.Scope.LANE_FORWARD
	if (powers & Power.BUTTER_DAY)!=0:
		scope=DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD
	elif (powers & Power.AIR)!=0:
		scope=DetectComponent.ActiveQuery.Scope.FIELD
	var targets: Array[Character000Base]=Lob.candidates(shot.game,shot.lane,source_x,states,scope)
	if scope==DetectComponent.ActiveQuery.Scope.FIELD:
		targets=targets.filter(func(target: Character000Base)->bool:return air_payloads(shot.game,target,shot.lane,source_x,states,p_butter)!=0)
	var target: Character000Base=Lob.choose(shot.game,targets,shot.lane,source_x,states)
	var row: int=Lob.target_row(target,shot.lane)
	var aim: Vector2=target.hurt_box_component.global_position if target!=null else Lob.fallback(shot.game,row,origin)
	var success: bool=state.release(shot,powers,states,source_x,p_butter,target,origin,aim,row,lead,butter,true)
	if success and sfx!=&"":
		SoundManager.play_character_SFX(sfx,shot.game,origin)
	var source: Plant000Base=shot.source_plant() # 仅用于显示已兑现的赌徒层数。
	if source!=null and (powers & Power.GAMBLER)!=0:
		source.body.queue_redraw()
