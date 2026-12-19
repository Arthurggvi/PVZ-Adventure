## 多弹槽附魔的纯规则：真实装填计数、模式互斥、取弹覆盖和容量折扣。
extends RefCounted

const MODES: Array[String] = ["mag_spray","mag_full","mag_heavy"]
const BOOKS: Array[String] = ["magazine_spray","magazine_full","magazine_heavy","magazine_speed","magazine_max","magazine_same","magazine_mix","magazine_side","magazine_discount","magazine_death"]

## 固定2秒模式明确不使用加速、缩冷却、额外攻击组和折返游标。
const FULL_BLOCKED: Array[String]=["reload_reset","ping_pong","multi_fire","low_groups","kill_reset","mag_speed","haste","spinup","adrenaline","pea_signal"]
const HEAVY_BLOCKED: Array[String]=["cycle_echo","mixed","reload_reset","ping_pong"]

## 射击模式与有效遍历、冷却机制兼容契约；历史版本仅用于存档迁移。
static func compatible(effects: Dictionary,revision: int=3) -> bool:
	var count: int = 0
	for key: String in MODES:
		count += int(effects.has(key))
	if count>1:
		return false
	# 重炮不会完成槽位遍历；拒绝永远不可能生效的遍历类书。
	if effects.has("mag_heavy"):
		for key: String in HEAVY_BLOCKED:
			if effects.has(key):
				return false
	if effects.has("mag_full"):
		var blocked: Array=FULL_BLOCKED if revision>=3 else ["reload_reset","ping_pong"]
		for key: String in blocked:
			if effects.has(key):
				return false
	return true

## 有效攻击周期与原本周期分离，固定覆盖不销毁原事件改造。
static func fixed_interval(effects: Dictionary) -> float:
	return float(effects.get("mag_full",0.0))

static func overrides_slots(effects: Dictionary) -> bool:
	return effects.has("mag_full") or effects.has("mag_heavy")

## 同一有效基座投影供永久卡、继承快照、卡面及事件展示使用。
static func project_base(data: Dictionary,effects: Dictionary) -> void:
	var fixed: float=fixed_interval(effects)
	if fixed>0.0:
		data["effective_attack_interval"]=fixed
	else:
		data.erase("effective_attack_interval")
	data["slot_override"]=overrides_slots(effects)

## 固定齐射本身是有序实装遍历；重炮则不存在遍历。
static func ordered(effects: Dictionary,strategy: String) -> bool:
	return not effects.has("mag_heavy") and (effects.has("mag_full") or strategy!=RiftFireStrategy.RANDOM)

## 射击覆盖模式的玩家可读身份；不改实例原有策略字段。
static func mode_label(effects: Dictionary) -> String:
	if effects.has("mag_full"):
		return "全弹"
	if effects.has("mag_heavy"):
		return "重炮"
	return ""

## 按物理弹槽记录非空索引，不读取复制、空白指令或事件重复序列。
static func filled(slots: Array) -> Array[int]:
	var result: Array[int] = []
	for index: int in slots.size():
		if not str(slots[index]).is_empty():
			result.append(index)
	return result

static func extra(slots: Array) -> int:
	return maxi(0,slots.size()-slots.count("")-1)

## 全弹每个实际槽一次；重炮沿用原生弹口数，但只取首个非空物理槽。
## 无覆盖返回空字典；即使全部空槽，覆盖计划也必须存在以消费原动作。
static func selection(effects: Dictionary, slots: Array, emissions: int) -> Dictionary:
	if not effects.has("mag_full") and not effects.has("mag_heavy"):
		return {}
	var indices: Array[int] = filled(slots)
	var physical: Array[int] = []
	var selected: Array[String] = []
	var sites: Array[int] = []
	var full: bool = effects.has("mag_full")
	var count: int = indices.size() if full else emissions
	if indices.is_empty():
		count = 0
	for index: int in count:
		var slot: int = indices[index] if full else indices[0]
		physical.append(slot)
		selected.append(str(slots[slot]))
		sites.append(index % maxi(1,emissions))
	return {"physical":physical,"selected":selected,"sites":sites,"full":full}

## 实际槽的弹种来自装备卡身份而非复制或空槽。每本书的伤害加成加算。
static func damage(effects: Dictionary, types: Array, slot: int) -> float:
	var payload: String=str(types[slot]) if slot>=0 and slot<types.size() else ""
	var count: int = types.size()-types.count("")
	var distinct: Dictionary = {}
	var matching: int = 0
	for index: int in types.size():
		var kind: String = str(types[index])
		if kind.is_empty():
			continue
		distinct[kind]=true
		if index!=slot and kind==payload:
			matching+=1
	var bonus: float = float(effects.get("mag_heavy",0.0))*maxi(0,count-1)
	bonus += float(effects.get("mag_same",0.0))*matching
	bonus += float(effects.get("mag_mix",0.0))*maxi(0,distinct.size()-1)
	if count==4:
		bonus += float(effects.get("mag_full_damage",0.0))
	return 1.0+bonus

## 容量减免只能抵扣自身实际组合成本，不能生成负容量。
static func discount(effects: Dictionary, slots: Array, gross: int) -> int:
	return clampi(roundi(float(effects.get("mag_discount",0.0))*extra(slots)),0,maxi(0,gross))
