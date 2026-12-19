## 晨星派生在命中瞬间冻结，物理节点只是其可选执行后端。
extends RefCounted

const Param = Bullet000NormBase.E_InitParasAttr
var shot: RepeaterShotContext
var parameters: Dictionary[Bullet000NormBase.E_InitParasAttr,Variant]
var generation: int
var color_index: int
var damage: int
var birth_target_id: int
var infusion: RefCounted
## 母弹普通点火标记；派生伤害已经包含此增幅。
var base_boosted: bool = false

func kind() -> StringName:
	return &"star_dark" if generation==1 else &"star_light"

## 兼容执行沿用同一工厂和原生初始化，不再抽取随机数。
func instantiate_native() -> Bullet000NormBase:
	var star: Bullet000NormBase = RepeaterProjectileFactory.create(kind(),shot,damage,generation,color_index)
	if star==null:
		return null
	star.set("birth_target_id",birth_target_id)
	star.init_bullet(parameters)
	star.torchwood_infusion=infusion
	star.torchwood_base_boosted=base_boosted
	return star

## 原生与数据弹共用同一连续速度积分。
static func distance_units(age: float) -> float:
	const RISE: float=0.18
	var unit: float=clampf(age/RISE,0.0,1.0)
	return 0.7*minf(age,RISE)+0.3*RISE*(unit*unit*unit-0.5*unit*unit*unit*unit)+maxf(0.0,age-RISE)

## 只有可证明与原生晨星相同的参数组合进入集中后端。
func can_compact() -> bool:
	if shot==null or not source_active() or generation<1 or generation>2 or infusion!=null or base_boosted:
		return false
	var guard: Callable=parameters.get(Param.AttackValidity,Callable())
	if parameters.get(Param.AttackSource) != null and parameters[Param.AttackSource] != shot:
		return false # 第二份不同的发射权威交给原生路径分别核验。
	if guard.is_valid() and guard!=shot.is_active and guard!=RepeaterProjectileFactory._source_is_active.bind(shot):
		return false
	var impact: Callable=parameters.get(Param.ImpactEffect,Callable())
	return not impact.is_valid() and parameters.get(Param.PlantHitScope)==null and parameters.get(Param.AttackContext)==shot.attack_context \
		and not bool(parameters.get(Param.FinisherHighlight,false)) and not parameters.has(Param.NativeMaxDistance) \
		and is_equal_approx(float(parameters.get(Param.DamageMultiplier,1.0)),1.0)

func source_active() -> bool:
	return shot != null and shot.is_active() and (shot.attack_context == null or shot.attack_context.is_active())
