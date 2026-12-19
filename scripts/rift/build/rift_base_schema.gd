## 基座固有配置契约。发射、能力及放置字段与实例弹槽/词条独立。
extends RefCounted
class_name RiftBaseSchema

## [param definition] 已由基础目录校验的基座。额外字段须属于已经消费的机制。
static func valid(definition: Dictionary) -> bool:
	var raw_sites: Variant=definition.get("emission_sites",[]) # 先拒绝非法定义，避免静态校验抛出类型错误。
	if not raw_sites is Array:
		return false
	var sites: Array=raw_sites
	var shooting: bool=not sites.is_empty() # 发射基座与非射击能力隔离。
	for key: String in ["damage_factor","range_cells"]: # 固有倍率和最大格距。
		if definition.has(key) and (not shooting or not _positive(definition[key])):
			return false
	if definition.has("range_bonus_cells") and (not shooting or definition.get("trajectory")!="linear" or not _positive(definition.range_bonus_cells)):
		return false
	if definition.has("topology") and (not shooting or not definition.topology in ["lanes","tracking","returning"]):
		return false
	if definition.has("armor_mode") and (not shooting or not int(definition.armor_mode) in [int(BulletRegistry.AttackMode.Penetration),int(BulletRegistry.AttackMode.Real)]):
		return false
	if definition.has("release_groups") and not shooting:
		return false
	if shooting:
		var plan: Dictionary=release_plan(definition) # 每个逻辑位恰有一次合法离手。
		var seen: Dictionary={}
		for channel: Variant in plan:
			if not channel is String or not channel.is_valid_int() or int(channel)<0 or not plan[channel] is Array:
				return false
			for batch: Variant in plan[channel]:
				if not batch is Array or batch.is_empty():
					return false
				for index: Variant in batch:
					if not PlantCardInstance.is_nonnegative_integer(index) or int(index)>=sites.size() or seen.has(int(index)):
						return false
					seen[int(index)]=true
		if seen.size()!=sites.size():
			return false
	if definition.has("utility"):
		if shooting or bool(definition.get("ash",false)) or not _valid_utility(definition.utility):
			return false
	for key: String in ["native_damage","native_interval","blast_radius","freeze_seconds"]: # 已实现原生能力参数。
		if definition.has(key) and not _positive(definition[key]):
			return false
	return not definition.has("permanent_crater") or definition.permanent_crater is bool

## [param raw] 单个已实现功能契约；拒绝多余和不合法字段。
static func _valid_utility(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("kind") is String:
		return false
	match str(raw.kind):
		"heal","area_guard","torch":
			return raw.size()==2 and _positive(raw.get("fraction")) and float(raw.fraction)<=1.0
		"sun":
			if not _positive(raw.get("interval")) or not PlantCardInstance.is_positive_integer(raw.get("value")) or not PlantCardInstance.is_positive_integer(raw.get("cap")):
				return false
			if raw.has("maturity"):
				return raw.size()==6 and _positive(raw.maturity) and PlantCardInstance.is_positive_integer(raw.get("mature_value"))
			return raw.size()==4
	return false

## [param value] 有限正数。
static func _positive(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and float(value)>0.0

## [param definition] 固定发射拓扑。默认单次原生离手包含全部逻辑发射位。
static func release_plan(definition: Dictionary) -> Dictionary:
	if definition.has("release_groups"):
		return definition.release_groups.duplicate(true) if definition.release_groups is Dictionary else {}
	var batch: Array=[] # 一般齐射同刻点提交所有真实发射位。
	for index: int in definition.get("emission_sites",[]).size():
		batch.append(index)
	return {"0":[batch]}
