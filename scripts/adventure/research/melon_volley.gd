## 西瓜原生多发落点规划，普通与相位执行共享同一命中、次弹预算及列阵系数。
extends RefCounted
const Ground=preload("res://scripts/adventure/research/cabbage_landing.gd")
const Lob=preload("res://scripts/battle/plant_lob_target_query.gd")
const Deferred=preload("res://scripts/battle/phase_deferred_call.gd")
## 卡册与实战共用的伤害参数。
const Balance=preload("res://scripts/adventure/research/research_melon_promotion_books.gd")
enum Power { SCATTER=1,HEAVY=2,SHATTER=4,KNOCKBACK=8,BURST=16,STUN=32,KRATOS=64,FORMATION=128 }
const MELON_SPACING: float=0.04
const SALVO_SPACING: float=0.28

## 实际目标与最后落点；动态格身份在出手时复核。
class Toss:
	var target: Character000Base
	var cell: PlantCell
	var aim: Vector2
	var row: int

static func _add(pattern: Array[Toss],target: Character000Base,point: Vector2,row: int,cell: PlantCell=null) -> void:
	var toss:=Toss.new()
	toss.target=target
	toss.aim=point
	toss.row=row
	toss.cell=cell
	pattern.append(toss)

## [param shot] 冻结原株行与战场；[param source_x] 为原株真实横坐标。
static func build(shot: RepeaterShotContext,powers: int,states: int,source_x: float,primary: Character000Base,aim: Vector2,row: int) -> Array[Toss]:
	var pattern: Array[Toss]=[]
	var manager: ZombieManager=shot.game.zombie_manager
	if (powers & Power.SCATTER)!=0:
		var used: Dictionary[int,bool]={}
		for lane: int in [shot.lane,shot.lane-1,shot.lane+1]:
			if not manager.is_lane_open(lane):
				continue
			var candidates: Array[Character000Base]=shot.game.plant_target_query.lane_targets(shot.game,lane,source_x,1.0,states)
			var best: Character000Base
			var rank: int=99
			var nearest: float=INF
			for candidate: Character000Base in candidates:
				if used.has(candidate.get_instance_id()):
					continue
				var priority: int=1 if candidate.is_in_group(&"lobber_secondary_targets") else 0
				var x: float=candidate.hurt_box_component.global_position.x
				if priority<rank or (priority==rank and x<nearest):
					best=candidate
					rank=priority
					nearest=x
			if best!=null:
				used[best.get_instance_id()]=true
			var point: Vector2=best.hurt_box_component.global_position if best!=null else Ground.foot_at(shot,null,aim.x,lane)-Vector2(0,30)
			_add(pattern,best,point,lane)
	elif (powers & Power.HEAVY)!=0 and randf()<0.5:
		var foot: Vector2=Ground.foot_at(shot,primary,aim.x,row)
		var center: PlantCell=shot.board.cell_at_ground_point(foot,row)
		if center==null:
			center=shot.board.nearest_cell(foot,row)
		var cells: Array[PlantCell]=[] # 无有效中心时仍使用类型明确的空地块集合。
		if center!=null:
			cells=shot.board.neighbors(center)
		cells.erase(center)
		cells=cells.filter(func(cell: PlantCell)->bool:return manager.is_lane_open(cell.combat_lane))
		cells.shuffle()
		if center!=null:
			cells.push_front(center)
		_add(pattern,primary,aim,row,center)
		for i: int in range(1,6):
			var cell: PlantCell=cells[i%cells.size()] if not cells.is_empty() else null
			_add(pattern,null,aim,cell.combat_lane if cell!=null else row,cell)
	else:
		_add(pattern,primary,aim,row)
	return pattern

## [param repeat] 为子轮编号；[param repeats] 为含基础齐射的总轮数。
## 各附加子轮等分有上限的共享预算，人数再多也不会出现伤害乘方增长。
static func formation_round_scale(repeat: int,repeats: int) -> float:
	if repeat==0:
		return 1.0
	var allies: int=maxi(0,repeats-2) # 总轮数扣除基础轮及自身附加轮。
	var budget: float=minf(Balance.FORMATION_CAP,Balance.FORMATION_BASE+Balance.FORMATION_ALLY*allies)
	return budget/maxf(1.0,repeats-1)

## [param repeat] 为列阵子轮，[param repeats] 为冻结总轮数；同一计划共用次弹预算。
static func fire(shot: RepeaterShotContext,powers: int,states: int,toss: Toss,first: bool,repeat: int,
		pattern_size: int,repeats: int,budget: Dictionary,origin: Vector2,observer: Callable=Callable()) -> bool:
	if not shot.is_active():
		return false
	var target: Character000Base=toss.target if is_instance_valid(toss.target) and Ground.can_hit(toss.target,states) else null
	var row: int=Lob.target_row(target,toss.row)
	var aim: Vector2=target.hurt_box_component.global_position if target!=null else toss.aim
	if target==null and is_instance_valid(toss.cell):
		row=toss.cell.combat_lane
		aim=toss.cell.get_spawn_global_position()-Vector2(0,30)
	if not shot.game.zombie_manager.is_lane_open(row):
		return false
	var bullet:=Global.bullet_registry.get_bullet_scenes(BulletRegistry.BulletType.Bullet012Melon).instantiate() as Bullet012Melon
	bullet.configure_promotion((powers & Power.SHATTER)!=0,(powers & Power.KNOCKBACK)!=0,
		(powers & Power.STUN)!=0,(powers & Power.KRATOS)!=0,target==null and is_instance_valid(toss.cell))
	if observer.is_valid():
		observer.call(bullet)
	# 伤害先冻结本株成长与词条，再按列阵子轮拆分预算。
	var damage: float=shot.damage_multiplier
	if (powers & Power.HEAVY)!=0:
		damage*=Balance.HEAVY_DAMAGE_SCALE
	if (powers & Power.BURST)!=0:
		damage*=Balance.BURST_DAMAGE_SCALE
	if (powers & Power.KRATOS)!=0:
		damage*=Balance.KRATOS_DAMAGE_SCALE
	damage*=formation_round_scale(repeat,repeats)
	if (powers & Power.HEAVY)!=0 and pattern_size==6 and not first:
		bullet.configure_secondary_budget(budget,80.0*damage*Balance.HEAVY_SECONDARY_CAP,repeat)
		damage*=Balance.HEAVY_SECONDARY_SCALE
	bullet.init_bullet({
		Bullet000NormBase.E_InitParasAttr.IsActivateLane:true,
		Bullet000NormBase.E_InitParasAttr.BulletLane:row,
		Bullet000NormBase.E_InitParasAttr.Position:shot.game.bullets.to_local(origin),
		Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,
		Bullet000NormBase.E_InitParasAttr.CanAttackZombieState:states,
		Bullet000NormBase.E_InitParasAttr.Enemy:target,
		Bullet000NormBase.E_InitParasAttr.EnemyGloPos:aim,
		Bullet000NormBase.E_InitParasAttr.DamageMultiplier:damage,
		Bullet000NormBase.E_InitParasAttr.AttackContext:shot.attack_context,
		Bullet000NormBase.E_InitParasAttr.AttackValidity:shot.is_active
	})
	ProjectileRuntime.attach(shot.game.bullets, bullet)
	return true

## 胶片兑现冻结攻击；没有活动母株也可完成已承诺的全部齐射。
static func execute_deferred(shot: RepeaterShotContext,powers: int,states: int,source_x: float,origin: Vector2,repeats: int,sfx: StringName) -> void:
	if not shot.is_active() or not BattlePhasePolicy.execution_open(shot.game):
		return
	var scope: int=DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD if (powers & Power.SCATTER)!=0 else DetectComponent.ActiveQuery.Scope.LANE_FORWARD
	var targets: Array[Character000Base]=Lob.candidates(shot.game,shot.lane,source_x,states,scope)
	var primary: Character000Base=Lob.choose(shot.game,targets,shot.lane,source_x,states)
	var row: int=Lob.target_row(primary,shot.lane)
	var aim: Vector2=primary.hurt_box_component.global_position if primary!=null else Lob.fallback(shot.game,row,origin)
	var pattern: Array[Toss]=build(shot,powers,states,source_x,primary,aim,row)
	var budget: Dictionary={}
	for repeat: int in repeats:
		for i: int in pattern.size():
			var delay: float=repeat*SALVO_SPACING+i*MELON_SPACING
			var action: Callable=_fire_deferred.bind(shot,powers,states,pattern[i],i==0,repeat,pattern.size(),repeats,budget,origin,sfx)
			if delay<=0.0:
				action.call()
			else:
				shot.game.battle_phase_policy.schedule_committed_followup(Deferred.capture(action),delay)

static func _fire_deferred(shot: RepeaterShotContext,powers: int,states: int,toss: Toss,first: bool,repeat: int,
		pattern_size: int,repeats: int,budget: Dictionary,origin: Vector2,sfx: StringName) -> void:
	if shot.is_active() and BattlePhasePolicy.execution_open(shot.game) and fire(shot,powers,states,toss,first,repeat,pattern_size,repeats,budget,origin) and first:
		SoundManager.play_character_SFX(sfx,shot.game,origin)
