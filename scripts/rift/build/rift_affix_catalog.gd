## 数据驱动的词条目录：品质持有评分与机制数据，独立于卡实例与战斗计数。
extends Resource
class_name RiftAffixCatalog

## 已实现的机制字段与合法数值范围。增加机制才扩展此协议，同机制新词条只增加资源数据。
const Magazine = preload("res://scripts/rift/build/rift_magazine_rules.gd")
const Identity = preload("res://scripts/rift/build/rift_affix_identity.gd")
const LIMITS: Dictionary = {
	"mag_spray": Vector2(0.5,0.5),
	"mag_full": Vector2(2,2),
	"mag_heavy": Vector2(0.01, 1.0),
	"mag_speed": Vector2(0.01, 1.0),
	"mag_full_damage": Vector2(0.01, 1.0),
	"mag_same": Vector2(0.01, 1.0),
	"mag_mix": Vector2(0.01, 1.0),
	"mag_side": Vector2(2,2),
	"mag_discount": Vector2(2,2),
	"mag_death": Vector2(3,3),
	"damage_multiplier": Vector2(0.0, 10.0),
	"slot_rewrite": Vector2(1.0,1.0),
	"slot_position": Vector2(0.0,1.0),
	"slot_trigger": Vector2(0.0,1.0),
	"cycle_echo": Vector2(0.25,0.25),
	"gift_replay": Vector2(0.5,0.5),
	"blank_fill": Vector2(0.5,0.5),
	"supper_volley": Vector2(0.0,1.0),
	"haunt_hit": Vector2(4.0,4.0),
	"capsule_replay": Vector2(4.0,4.0),
	"front_heal": Vector2(0.0,1.0),
	"summon_floor": Vector2(0.0,1.0),
	"capacity_override": Vector2(0.0, 100.0),
	"first_damage": Vector2(1.0, 100.0),
	"freeze_charge": Vector2(0.0, 10.0),
	"death_spray": Vector2(1.0, 32.0),
	"bounce_legs": Vector2(1.0, 6.0),
	"ping_pong": Vector2(1.0, 1.0),
	"repeat_payload": Vector2(1.0, 1.0),
	"echo_delay": Vector2(1.0, 1.0),
	"fork_every": Vector2(1.0, 5.0),
	"backwater": Vector2(0.01, 1.0),
	"blank": Vector2(1.0, 1.0),
	"death_sun": Vector2(1.0, 25.0),
	"revive": Vector2(0.01, 1.0),
	"scavenger": Vector2(0.01, 1.0),
	"death_freeze": Vector2(1.0, 3.0),
	"symbiosis": Vector2(1.0, 1.0),
	"return_once": Vector2(1.0, 1.0),
	"swarm_count": Vector2(1.0, 5.0),
	"blink": Vector2(1.0, 1.0),
	"detour": Vector2(1.0, 1.0),
	"shatter": Vector2(1.0, 1.0),
	"heat": Vector2(1.0, 1.0),
	"conductor": Vector2(1.0, 1.0),
	"fuse": Vector2(1.0, 1.0),
	"infection_count": Vector2(1.0, 4.0),
	"armor_shards": Vector2(1.0, 1.0),
	"specimen": Vector2(1.0, 1.0),
	"follow_push": Vector2(1.0, 1.0),
	"backlash": Vector2(1.0, 1.0),
	"antiheal": Vector2(1.0, 3.0),
	"pull": Vector2(1.0, 3.0),
	"root_trap": Vector2(1.0, 3.0),
	"glass": Vector2(1.0, 1.0),
	"haunt": Vector2(1.0, 3.0),
	"delay_burst": Vector2(1.0, 5.0),
	"extra_split": Vector2(1.0, 1.0),
	"capsule": Vector2(1.0, 15.0),
	"memory": Vector2(1.0, 1.0),
	"seam": Vector2(1.0, 1.0),
	"mixed": Vector2(1.0, 1.0),
	"vengeance": Vector2(1.0, 1.0),
	"mirror": Vector2(1.0, 3.0),
}
## 词条 ID -> name、description、targets、quality_policy、qualities；品质项内含 effects 与玩家书 score。
@export var definitions: Dictionary = {}

## 自然卡池只枚举静态目录；复合魔典从实例身份纯计算，不污染静态目录。
func definition_for(id: String,revision: int=3) -> Dictionary:
	return definitions[id] if definitions.has(id) else RiftEventComposite.definition(self,id,revision)

## [param records] 保存稳定 ID 及品质索引；[param target] 为 base/projectile/enemy；
## [param slots] 基座槽数；[param strategy] 实例发射策略（空值仅用于理论资格校验）。非法组合返回 null。
func resolve(records: Array, target: String, slots: int = 0, strategy: String = "",revision: int=3) -> Variant:
	var result: Array[Dictionary] = [] # 顺序与实例书目一致，不写回共享定义。
	var seen: Dictionary[String, bool] = {} # 首版每个词条 ID 在单卡最多一份。
	var magazine_effects: Dictionary = {}
	var needs_order: bool=false
	# 验证每个未解析词条实例。
	for raw: Variant in records:
		if not raw is Dictionary or not raw.get("id") is String:
			return null
		var id: String = raw.id # 稳定词条身份。
		var quality: Variant = raw.get("quality", 0) # 品质从 0 开始；固定品质仅接受 0。
		if seen.has(id) or not PlantCardInstance.is_nonnegative_integer(quality):
			return null
		var definition: Dictionary = definition_for(id,revision) # 目录定义不允许实例修改。
		if definition.is_empty():
			return null
		var qualities: Variant = definition.get("qualities", []) # 每档可同时提供多个机制。
		if not target in definition.get("targets", []) or int(quality) >= quality_count(id,revision):
			return null
		if target == "base" and int(definition.get("min_slots",0))>slots:
			return null
		needs_order=needs_order or bool(definition.get("ordered_only",false))
		var grade: Variant = qualities[int(quality)] # 当前品质的权威记录。
		if not grade is Dictionary or (target != "enemy" and not RiftRarity.valid_score(grade.get("score"))):
			return null
		var effects: Variant = grade.get("effects") # 只投影战斗机制，评分不进入伤害或事件协议。
		if not effects is Dictionary or effects.is_empty():
			return null
		# 每个机制都必须有合法协议与数值。
		for key: String in effects:
			if not (_valid_value(effects[key], LIMITS[key]) if LIMITS.has(key) else RiftClassicAffixRules.valid(key,effects[key])):
				return null
		magazine_effects.merge(effects,true)
		if not Magazine.compatible(magazine_effects,revision):
			return null
		# 永久记录、临时继承与刻印共享整本书的成员身份契约。
		if not Identity.claim(seen,id):
			return null
		result.append({"id": id, "quality": int(quality), "name": str(definition.get("name", id)), "effects": effects.duplicate(true)})
	if target=="base" and needs_order and not Magazine.ordered(magazine_effects,strategy):
		return null
	return result

## [param own]、[param incoming] 为已校验记录；同一有效配方服务于容量和战斗。
static func merge_effective(own: Array,incoming: Array) -> Array:
	return own.duplicate(true) if incoming.is_empty() else Identity.merge(own,incoming)

## [param value] 必须为有限数值，且在机制 [param bounds] 内。
static func _valid_value(value: Variant, bounds: Vector2) -> bool:
	return (value is int or value is float) and is_finite(value) and float(value) >= bounds.x and float(value) <= bounds.y

## [param records] 已冻结词条；[param original] 原始容量。多个覆盖值取最低成本。
static func capacity_for(records: Array, original: int) -> int:
	var cost: int = original # 容量与装配槽数是独立限制。
	# 遍历当前卡的冻结词条。
	for record: Dictionary in records:
		if record.effects.has("capacity_override"):
			cost = mini(cost, int(record.effects.capacity_override))
	return cost + int(sum_effect(records,"capacity_add")) # 额外容量代价独立于归零覆盖。

## [param records] 已冻结词条；[param key] 加算型机制，例如冻结值。
static func sum_effect(records: Array, key: String) -> float:
	var amount: float = 0.0 # 无对应机制时返回中性零。
	# 遍历当前卡的冻结词条。
	for record: Dictionary in records:
		amount += float(record.effects.get(key, 0.0))
	return amount

## [param records] 已冻结词条；[param key] 乘算型机制，例如伤害倍率。
static func multiply_effect(records: Array, key: String) -> float:
	var factor: float = 1.0 # 无对应机制时返回中性一。
	# 遍历当前卡的冻结词条。
	for record: Dictionary in records:
		factor *= float(record.effects.get(key, 1.0))
	return factor

## [param id] 词条身份。固定品质仅一档；可升级品质至少两档。无效返回0。
func quality_count(id: String,revision: int=3) -> int:
	var definition: Variant = definition_for(id,revision) # 静态或纯实例组合。
	if not definition is Dictionary:
		return 0
	var grades: Variant = definition.get("qualities", []) # 只接受明确档位。
	if not grades is Array:
		return 0
	match str(definition.get("quality_policy", "")):
		"fixed": return 1 if grades.size() == 1 else 0
		"upgradeable": return grades.size() if grades.size() >= 2 else 0
	return 0

## [param id]、[param quality] 指定现有档位。固定或已满级返回-1，不允许凭空升级。
func next_quality(id: String, quality: Variant) -> int:
	if not PlantCardInstance.is_nonnegative_integer(quality):
		return -1
	var count: int = quality_count(id) # 同一档位权威。
	return int(quality) + 1 if int(quality) + 1 < count else -1

## [param raw] 书目必须具有合法品质及至少一种玩家适用对象，敌人词条不能作为书发放。
func valid_book(raw: Variant,revision: int=3) -> bool:
	if not raw is Dictionary or not raw.get("id") is String:
		return false
	var id: String = raw.id # 稳定身份。
	if book_score(id,raw.get("quality"),revision) < 0:
		return false
	for target: String in ["base", "projectile"]: # 书本只检查理论适用资格，实际卡仍校验槽数。
		if resolve([raw],target,RiftBaseTraits.MAX_SLOTS,"",revision) != null:
			return true
	return false

## [param id] 玩家词条身份，[param quality] 0起始品质索引。非法或敌方专属返回-1。
func book_score(id: String,quality: Variant,revision: int=3) -> int:
	if not PlantCardInstance.is_nonnegative_integer(quality) or int(quality) >= quality_count(id,revision):
		return -1
	var definition: Dictionary = definition_for(id,revision) # 已验证身份及品阶。
	var targets: Variant = definition.get("targets") # 仅玩家可取得的书具有评分。
	if not targets is Array or not ("base" in targets or "projectile" in targets):
		return -1
	var grade: Variant = definition.qualities[int(quality)] # 同一品阶记录中的评分与效果。
	var value: Variant = grade.get("score") if grade is Dictionary else null # 不截断非法评分。
	return int(value) if RiftRarity.valid_score(value) else -1

## [param book] 已校验书目；提供固定/可升级品质、统一稀有度和实际评分。
func book_label(book: Dictionary) -> String:
	var id: String = str(book.id) # 已保存的词条身份。
	var count: int = quality_count(id) # 静态档位，不另存可变稀有度。
	var name: String = str(definition_for(id).get("name", id)) # 玩家可读名称。
	return name + (" · 固定" if count == 1 else " · %d/%d级" % [int(book.quality) + 1, count]) + " · " + RiftRarity.label(book_score(id, book.quality))

## [param records] 已冻结词条集合；同一机制显式取最大值，布尔/计数不重复叠加。
## 伤害、冻结与容量继续走各自既有累乘、加算与覆盖协议。
static func effect_map(records: Array) -> Dictionary:
	var values: Dictionary = {} # 单次发射/死亡的机制投影。
	for record: Dictionary in records: # 仅遍历已装配词条。
		for key: String in record.effects:
			values[key] = maxf(float(values.get(key, 0.0)), float(record.effects[key]))
	return values

## 完整目录校验；所有可取得词条的品质均须通过统一机制校验。
func is_valid() -> bool:
	if definitions.is_empty():
		return false
	for id: String in definitions:
		var definition: Variant=definitions[id] # 明确描述、适用对象和品质规则。
		if not definition is Dictionary or not definition.get("name") is String or not definition.get("description") is String or not definition.get("targets") is Array or definition.targets.is_empty() or quality_count(id)==0:
			return false
		for target: String in definition.targets:
			if not target in ["base","projectile","enemy"]:
				return false
			for quality: int in quality_count(id):
				if resolve([{"id":id,"quality":quality}],target,RiftBaseTraits.MAX_SLOTS)==null:
					return false
	return true

## 玩家书目按身份抽取，不因升级档位多而提升出现权重。
func player_book_ids() -> Array[String]:
	var ids: Array[String]=[]
	for id: String in definitions:
		if valid_book({"id":id,"quality":0}):
			ids.append(id)
	ids.sort()
	return ids
