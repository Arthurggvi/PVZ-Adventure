## 原版大蒜厘秒啃食时钟；只接管原作物种实际啃食大蒜的连续过程。
extends RefCounted

## 原版 reanim 帧数、啃食播放帧率、首个闭颌进度、出水前置厘秒。
## 其他植物仍由普通攻击组件结算，不改变全局啃食速率。
const PROFILES: Dictionary = {
	1:[40,36,0.14,0],2:[40,36,0.14,0],3:[40,36,0.14,0],4:[28,20,0.38,0],
	5:[40,36,0.14,0],6:[24,36,0.42,0],7:[40,36,0.14,0],8:[36,36,0.14,0],
	9:[34,36,0.14,0],10:[33,36,0.14,0],11:[40,36,0.14,0],12:[25,20,0.14,50],
	14:[42,36,0.33,0],15:[42,36,0.14,0],16:[15,20,0.53,0],17:[25,20,0.14,0],
	18:[33,20,0.14,0],19:[40,36,0.14,0],20:[29,20,0.14,0],
	22:[24,36,0.42,0],25:[27,20,0.33,0],1001:[42,36,0.33,0], # 散队后的原版雪橇队员。
}
## 原版拥有专用厌恶头图的物种；伴舞与橄榄球不在此列。
const FACE_TYPES: Array[int] = [1,2,3,4,5,6,7,9,11]
## 原版逻辑步长：一厘秒。
const STEP: float = 0.01
## 普通啃食每4厘秒损失4点；寒冷降低结算频率而不是单次基础损失。
const DAMAGE: int = 4

## 当前连续啃食的目标实例编号。
var _target_id: int = 0
## 尚未消费的游戏秒。
var _remainder: float = 0.0
## 本次连续啃食已完成的厘秒。
var _ticks: int = 0
## 已推进的原版动画厘秒，出水前置不进入动画进度。
var _anim_ticks: float = 0.0
## 下一次损失的累计时钟；寒冷变化时保留已有进度。
var _damage_clock: float = 0.0
## 新增攻击倍率产生的小数损失余量。
var _damage_fraction: float = 0.0

## [param zombie] 必须属于原作可啃食物种；新增物种继续原项目攻击流程。
static func supports(zombie: Zombie000Base) -> bool:
	return is_instance_valid(zombie) and PROFILES.has(int(zombie.zombie_type))

## 查询 [param zombie] 的原版厌恶表情资格。
static func has_face(zombie: Zombie000Base) -> bool:
	return int(zombie.zombie_type) in FACE_TYPES

## 离开目标时清空此次啃食进度；冻结期间不重置。
func reset() -> void:
	_target_id = 0
	_remainder = 0.0
	_ticks = 0
	_anim_ticks = 0.0
	_damage_clock = 0.0
	_damage_fraction = 0.0

## [param attack] 为原生攻击组件，[param target] 为实际受击大蒜，[param delta] 为战斗秒。
## 逐厘秒结算真实啃食，并在原版动画的闭颌事件点进入厌恶状态。
func advance(attack: Node, target: Plant000Base, delta: float) -> void:
	var zombie := attack.owner as Zombie000Base # 当前真实啃食者。
	var identity: int = target.get_instance_id() # 同一实例才延续上次进度。
	if identity != _target_id:
		reset()
		_target_id = identity
	if zombie.has_garlic_reaction() or zombie.is_action_suspended() or zombie.is_cold_frozen():
		return
	var cold: float = zombie.raw_cold_rate() # 原版步速随机值不改变啃食动画。
	if cold <= 0.0:
		return
	var random: float = zombie.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.InitRandomSpeed,1.0) # 去除随机步速。
	var speed: float = zombie.speed_factor_product()/maxf(0.0001,random*cold) # 保留独立冒险行动倍率。
	if speed <= 0.0:
		return
	var profile: Array = PROFILES[int(zombie.zombie_type)] # 原作物种动画规格。
	var lead: int = int(profile[3]) if zombie.is_swimming else 0 # 潜水者上浮过程可啃食。
	var cue: float = float(profile[0])/float(profile[1])*float(profile[2])*100.0 # 首个闭颌的原版动画时间。
	_remainder += delta*speed
	while _remainder+0.000001 >= STEP:
		_remainder -= STEP
		_ticks += 1
		_damage_clock += cold
		if _damage_clock >= 4.0 or _ticks == 1:
			_damage_clock = 0.0
			_damage_fraction += attack.classic_garlic_damage(DAMAGE) # 不绕过现有攻击倍率、减伤及实伤回执。
			var damage: int = floori(_damage_fraction+0.000001) # 小数损失跨原版伤害步累计。
			_damage_fraction -= damage
			if damage > 0:
				attack._apply_bite(target,zombie.hp_component.outgoing_damage(damage))
		if target.is_death or target.is_queued_for_deletion() or zombie.is_death:
			reset()
			return # 最后一口吃死大蒜时不改道。
		if _ticks > lead+1:
			_anim_ticks += cold
		if _anim_ticks+0.000001 >= cue:
			target.be_zombie_eat_once(zombie) # 同一个闭颌事件承载原版厌恶与郁闷大蒜。
			reset()
			return
