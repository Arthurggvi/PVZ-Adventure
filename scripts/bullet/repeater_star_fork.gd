## 有限代星弹扇出：随机和词条只在真实命中时冻结一次，执行后端不再抽签。
extends RefCounted
class_name RepeaterStarFork

const MIN_GAP: float=PI/12.0
const Payload=preload("res://scripts/bullet/repeater_star_payload.gd")
const Param=Bullet000NormBase.E_InitParasAttr

static func split(parent: Bullet000NormBase,target: Character000Base,shot: RepeaterShotContext,generation: int) -> void:
	var params: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant] = parent.get_bullet_paras() # 母弹已经应用的离手倍率独立冻结。
	params[Param.MorphSourceMultiplier] = parent.morph_damage_multiplier()
	split_snapshot(params,parent.attack_value,parent.torchwood_infusion,target,shot,generation,parent.global_position,parent.torchwood_base_boosted)

## 原生根弹、原生子星及集中子星共用同一派生协议。
static func split_snapshot(parent: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant],parent_damage: int,infusion: RefCounted,target: Character000Base,shot: RepeaterShotContext,generation: int,point: Vector2,base_boosted: bool=false) -> void:
	if shot==null or not shot.is_active() or generation<0 or generation>=2:
		return
	var count: int=5 if generation==0 else 3
	var angles: Array[float]=_angles(count)
	var generation_multiplier: float = 0.40 if generation == 0 else 0.45 # 两代星弹共享同一派生倍率，换形倍率与实际伤害一致。
	var damage: int=roundi(float(parent_damage)*generation_multiplier)
	var color_offset: int=randi_range(0,4)
	for index: int in range(count):
		var data:=Payload.new()
		data.shot=shot
		data.damage=damage
		data.generation=generation+1
		data.color_index=color_offset+index
		data.birth_target_id=target.get_instance_id() if is_instance_valid(target) else 0
		data.infusion=infusion
		data.base_boosted=base_boosted
		data.parameters=parent.duplicate()
		data.parameters[Param.Position]=shot.game.bullets.to_local(point)
		data.parameters[Param.Direction]=Vector2.from_angle(angles[index])
		data.parameters[Param.IsActivateLane]=false
		data.parameters[Param.DamageMultiplier]=1.0
		data.parameters[Param.MorphSourceMultiplier]=float(parent.get(Param.MorphSourceMultiplier,parent.get(Param.DamageMultiplier,shot.damage_multiplier)))*generation_multiplier
		data.parameters[Param.AttackContext]=shot.attack_context
		var policy: BattlePhasePolicy=shot.game.battle_phase_policy
		if is_instance_valid(policy) and policy.submit_repeater_star(data):
			continue
		var star: Bullet000NormBase=data.instantiate_native()
		if star!=null:
			star.call_deferred("attach_to_battle")

## 每次扇出相邻角间隔>=15度，不改变原随机抽签次数。
static func _angles(count: int) -> Array[float]:
	var weights: Array[float]=[]
	var sum: float=0.0
	for _index: int in range(count):
		var weight: float=randf_range(0.01,1.0)
		weights.append(weight)
		sum+=weight
	var angle: float=randf()*TAU
	var spare: float=TAU-MIN_GAP*float(count)
	var result: Array[float]=[]
	for weight: float in weights:
		result.append(angle)
		angle+=MIN_GAP+spare*weight/sum
	return result
