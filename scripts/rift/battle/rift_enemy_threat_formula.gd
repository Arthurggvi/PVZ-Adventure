## 固定敌方词条的威胁公式；只计算预算，不调用任何战斗行为。
extends RefCounted
class_name RiftEnemyThreatFormula

## 数值模式：本体线性、阵亡机会、周边本体、有效生命、实际子体。
const MODES: Array[String]=["linear","deaths","nearby","mitigation","children"]

## [param rule] 数据化威胁系数。完整校验，未知模式或负数拒绝。
static func valid(rule: Variant) -> bool:
	if not rule is Dictionary or not rule.get("mode") in MODES:
		return false
	var mode: String=rule.mode # 选用已实现的公式。
	var keys: Array[String]=["mode"]
	match mode:
		"linear","deaths": keys.append_array(["fixed","host","basis"])
		"nearby": keys.append_array(["ally","basis"])
		"mitigation": keys.append("cap")
		"children": keys.append("per_child")
	var scale: String=str(rule.get("scale","ratio")) # 只在支持线性缩放的机制中启用。
	if rule.has("scale"):
		if not mode in ["linear","deaths","nearby"] or not rule.scale is String or not scale in ["ratio","excess","deficit","inverse","inverse_excess"]:
			return false
		keys.append("scale")
	if rule.size()!=keys.size():
		return false
	for key: String in keys: # 所需系数必须显式配置。
		if key in ["mode","scale"]:
			continue
		var value: Variant=rule.get(key)
		if not (value is int or value is float) or not is_finite(value) or float(value)<0.0:
			return false
	if mode in ["linear","deaths","nearby"]:
		var basis: float=float(rule.basis)
		return basis>0.0 and (scale!="excess" or basis>1.0) and (not scale in ["deficit","inverse_excess"] or basis<1.0)
	if mode=="mitigation":
		return float(rule.cap)>0.0 and float(rule.cap)<1.0
	return true

## [param rule] 已验证公式，[param value] 当前实际机制参数，[param context] 本体、邻居、死亡机会及子体分数。
## 保留浮点计算至单词条最终取整，公式系数从资源读取。
static func score(rule: Dictionary,value: float,context: Dictionary) -> int:
	var host: float=float(context.get("host",0)) # 排除预付召唤成本。
	var raw: float=0.0 # 当前词条增量。
	match str(rule.mode):
		"linear","deaths":
			raw=(float(rule.fixed)+float(rule.host)*host)*_scale(rule,value)
			if rule.mode=="deaths":
				raw*=float(context.get("deaths",0))/4.0
		"nearby":
			raw=float(rule.ally)*float(context.get("nearby_score",0))*_scale(rule,value)
		"mitigation":
			var reduction: float=minf(minf(float(rule.cap),6.0*value),value*float(context.get("nearby_count",0)))
			raw=host*reduction/(1.0-reduction)
		"children":
			raw=value*(float(context.get("split_child_score",0))+float(rule.per_child))
	return roundi(raw) if is_finite(raw) and raw>=0.0 and raw<=float(PlantCardInstance.MAX_JSON_INTEGER) else -1

## [param rule] 已验证线性参数，[param value] 当前机制值。缩放方向与实际能力一致。
static func _scale(rule: Dictionary,value: float) -> float:
	var basis: float=float(rule.basis) # 批准评分对应的参考机制值。
	match str(rule.get("scale","ratio")):
		"excess": return maxf(0.0,value-1.0)/(basis-1.0)
		"deficit": return maxf(0.0,1.0-value)/(1.0-basis)
		"inverse": return basis/maxf(0.00001,value)
		"inverse_excess": return maxf(0.0,1.0/maxf(0.00001,value)-1.0)/(1.0/basis-1.0)
	return value/basis
