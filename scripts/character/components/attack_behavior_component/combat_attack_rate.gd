## 攻击专属速度来源；加成按原语义相加，独立减速对最终攻击时标乘算。
extends RefCounted
class_name CombatAttackRate

## 攻速加成与独立倍率分别保存；不会反写角色移动、生产或待机速度。
var _bonuses: Dictionary[int,float] = {}
var _scales: Dictionary[int,float] = {}

## [param source] 来源身份，[param bonus] 非负攻速加成；非正值撤销。返回是否变化。
func set_bonus(source: int,bonus: float) -> bool:
	if source==0 or not is_finite(bonus): # RefCounted 的真实实例 ID 可为有符号负数，只有0表示无效来源。
		return false
	var value: float=maxf(0.0,bonus) # 延续原加成接口。
	if _bonuses.get(source,0.0)==value:
		return false
	if value==0.0:
		_bonuses.erase(source)
	else:
		_bonuses[source]=value
	return true

## [param source] 来源身份，[param rate] 0至1的独立攻速倍率；1撤销。返回是否变化。
func set_scale(source: int,rate: float) -> bool:
	if source==0 or not is_finite(rate) or rate<0.0 or rate>1.0 or _scales.get(source,1.0)==rate:
		return false
	if rate==1.0:
		_scales.erase(source)
	else:
		_scales[source]=rate
	return true

## 所有独立攻速倍率的乘积；供物种额外攻击动画正确使用同一减速。
func scale_product() -> float:
	return GlobalUtils.get_dic_product(_scales)

## 合成攻击专属最终倍率。
func multiplier() -> float:
	var result: float=1.0 # 原具名攻速加成相加。
	for bonus: float in _bonuses.values():
		result+=bonus
	return result*scale_product()
