## 普通敌方威胁评分的权威资源。只持有数值和注册身份，不实例化任何角色或Boss。
extends Resource
class_name RiftEnemyThreatCatalog

## 五个原生等阶，稳定顺序来自原目录。
const TIERS: Array[String]=["base","veteran","elite","tier4","tier5"]
## 蘑菇僵尸及菌体仅属原生关卡；稳定编号也适用于尚未登记这两种角色的构建。
const OUTSIDE_RIFT: Array[int] = [43, 44]
## 物种编号字符串 -> 五阶参考分、难度敏感度参考血池与内生召唤估算配方；不作为真实生命配置。
@export var species: Dictionary={}
## 机制身份 -> 独立威胁公式；实际参数由机制目录解析后传入。
@export var affix_prices: Dictionary={}
## 无向组合的额外计价比例。
@export var pair_premiums: Array[Dictionary]=[]

## [param id] 真实原生物种编号。返回只读使用的定义；未知返回空。
func definition(id: int) -> Dictionary:
	var raw: Variant=species.get(str(id)) # 拒绝不合法的目录记录。
	return raw if raw is Dictionary else {}

## [param id] 物种，[param tier] 等阶，[param form] 出生形态。
## 空形态使用保守默认值；未知形态返回-1，不猜测评分。
func reference_score(id: int,tier: String,form: String="") -> int:
	var entry: Dictionary=definition(id) # 不加载物种场景。
	var index: int=TIERS.find(tier) # 原生等阶索引。
	if entry.is_empty() or index<0:
		return -1
	var variant: Dictionary=variant_for(entry,form)
	return int(variant.scores[index]) if _valid_scores(variant.get("scores")) else -1

## [param entry] 物种定义，[param form] 真实出生形态。
## 只覆写该形态的分数/防具参考值，不创建第二份完整物种定义。
func variant_for(entry: Dictionary,form: String) -> Dictionary:
	if form.is_empty() or form==str(entry.get("default_form","")):
		return entry
	var variants: Variant=entry.get("forms",{}) # 先检查形态声明，再取其内容。
	if not variants is Dictionary or not variants.get(form) is Dictionary:
		return {}
	var result: Dictionary=entry.duplicate() # 不改共享资源。
	result.merge(variants[form],true)
	return result

## 按乱流目录校验原生身份、分数和召唤闭环。遭遇曲线及主题各自检查引用的物种。
## 其他模式新增角色不影响已有旅程，也不会自动加入本模式的候选池。
func is_valid() -> bool:
	if species.is_empty() or not _valid_affix_prices():
		return false
	var native: Array[StringName]=AdventureZombieTierCatalog.tier_ids() # 矩阵顺序必须与原等阶目录一致。
	if native.size()!=TIERS.size():
		return false
	for index: int in TIERS.size():
		if native[index]!=StringName(TIERS[index]):
			return false
	for id: Variant in species: # 参与本模式的每个注册物种必须恰有一项。
		if not id is String or not id.is_valid_int() or str(int(id))!=id:
			return false
		if int(id) in OUTSIDE_RIFT or not CharacterRegistry.ZombieInfo.has(int(id)) or not _valid_entry(species[id]):
			return false
	for id: String in species: # 检查实际预付子体闭环，不容许负本体分或递归环。
		for tier: String in TIERS:
			if RiftEnemyThreatValue.project(self,int(id),tier,"",null).is_empty():
				return false
			for form: String in species[id].get("forms",{}):
				if RiftEnemyThreatValue.project(self,int(id),tier,form,null).is_empty():
					return false
	return true

## [param entry] 单物种元数据；拒绝未知结构、非整数评分及无效引用。
func _valid_entry(entry: Variant) -> bool:
	if not entry is Dictionary or not _valid_scores(entry.get("scores")) or not PlantCardInstance.is_positive_integer(entry.get("body_basis")) or not PlantCardInstance.is_nonnegative_integer(entry.get("armor_basis")):
		return false
	for key: String in entry: # 仅接受实际消费的字段。
		if not key in ["scores","body_basis","armor_basis","forms","default_form","children","repeat","fixed_host","uncertain_position","lane_radius","replaces_self"]:
			return false
	for key: String in ["fixed_host","uncertain_position","replaces_self"]:
		if entry.has(key) and not entry[key] is bool:
			return false
	if entry.has("lane_radius") and not PlantCardInstance.is_nonnegative_integer(entry.lane_radius):
		return false
	var forms: Variant=entry.get("forms",{}) # 仅物种存在的出生/子体形态。
	if not forms is Dictionary or not entry.get("default_form","") is String or forms.has(entry.get("default_form","")):
		return false
	for name: Variant in forms:
		var variant: Variant=forms[name]
		if not name is String or name.is_empty() or not variant is Dictionary or variant.size()!=2 or not _valid_scores(variant.get("scores")) or not PlantCardInstance.is_nonnegative_integer(variant.get("armor_basis")):
			return false
	var children: Variant=entry.get("children",[]) # 预付配方只能指向真实物种。
	if not children is Array:
		return false
	for child: Variant in children:
		if not _valid_recipe(child,false):
			return false
		if not child.get("counts") is Array or child.counts.size()!=TIERS.size():
			return false
		for count: Variant in child.counts:
			if not PlantCardInstance.is_nonnegative_integer(count) or int(count)>10000:
				return false
		if child.has("loss_step") and not PlantCardInstance.is_positive_integer(child.loss_step):
			return false # 参考损血阈值仅用于预计子体价格。
		if child.has("after_exit") and (not child.after_exit is bool or not child.after_exit):
			return false # 换体/死亡后的预计子体不计自身生前增益。
	return not entry.has("repeat") or _valid_recipe(entry.repeat,true)

## [param recipe] 真实子体物种/等阶配方，[param repeating] 是否为额外持续生成的预算规则。
func _valid_recipe(recipe: Variant,repeating: bool) -> bool:
	if not recipe is Dictionary or not PlantCardInstance.is_positive_integer(recipe.get("species")) or not species.has(str(int(recipe.species))) or not recipe.get("tier") in TIERS+["same"]:
		return false
	if not recipe.get("form","") is String or reference_score(int(recipe.species),"base",recipe.get("form",""))<0:
		return false
	for key: String in recipe:
		if not key in (["species","tier","form","from_tier"] if repeating else ["species","tier","form","counts","loss_step","after_exit"]):
			return false
	return not repeating or (PlantCardInstance.is_positive_integer(recipe.get("from_tier")) and int(recipe.from_tier)<=TIERS.size())

## [param values] 完整五档正整数；保持递增威胁，不设100分上限。
func _valid_scores(values: Variant) -> bool:
	if not values is Array or values.size()!=TIERS.size():
		return false
	var previous: int=0 # 逐阶单调增加。
	for score: Variant in values:
		if not PlantCardInstance.is_positive_integer(score) or int(score)<=previous:
			return false
		previous=int(score)
	return true


## [param mechanics] 权威机制目录。只在内容组合处核对价格覆盖。
func covers_affixes(mechanics: RiftEnemyAffixCatalog) -> bool:
	if mechanics==null or affix_prices.size()!=mechanics.definitions.size():
		return false
	for spec: Dictionary in mechanics.definitions.values(): # 每种真实机制有独立价格。
		if not affix_prices.has(spec.effect):
			return false
	return true

## [param rules] 已解析机制参数，[param context] 本体、预计邻居、阵亡与子体成本。
## 纯计价，不读取战斗角色或改变机制参数。
func affix_cost(rules: Dictionary,context: Dictionary) -> Dictionary:
	var items: Dictionary={} # 每种机制只计一次。
	var total: int=0 # 基础附加威胁。
	for effect: String in rules:
		if not affix_prices.has(effect):
			return {}
		var cost: int=RiftEnemyThreatFormula.score(affix_prices[effect],float(rules[effect]),context)
		if cost<0 or cost>PlantCardInstance.MAX_JSON_INTEGER-total:
			return {}
		items[effect]=cost
		total+=cost
	var premiums: Array[Dictionary]=[] # 独立组合明细，不递归溢价。
	var synergy: int=0 # 组合附加分。
	for pair: Dictionary in pair_premiums:
		if items.has(pair.a) and items.has(pair.b):
			var value: int=roundi((int(items[pair.a])+int(items[pair.b]))*float(pair.factor))
			if value>PlantCardInstance.MAX_JSON_INTEGER-total-synergy:
				return {}
			premiums.append({"a":pair.a,"b":pair.b,"score":value})
			synergy+=value
	return {"items":items,"premiums":premiums,"affix":total,"synergy":synergy,"total":total+synergy}

## 独立校验全部价格公式与无向组合；不更改执行目录。
func _valid_affix_prices() -> bool:
	if affix_prices.is_empty():
		return false
	for effect: Variant in affix_prices: # 非空稳定机制身份。
		if not effect is String or effect.is_empty() or not RiftEnemyThreatFormula.valid(affix_prices[effect]):
			return false
	var seen: Dictionary={} # 无向组合只定义一次。
	for pair: Dictionary in pair_premiums:
		if pair.size()!=3 or not pair.get("a") is String or not pair.get("b") is String or pair.a==pair.b or not affix_prices.has(pair.a) or not affix_prices.has(pair.b) or not (pair.get("factor") is int or pair.get("factor") is float) or not is_finite(pair.factor) or float(pair.factor)<=0.0 or float(pair.factor)>1.0:
			return false
		var ids: Array[String]=[pair.a,pair.b] # 规范组合身份。
		ids.sort()
		var identity: String=":".join(ids)
		if seen.has(identity):
			return false
		seen[identity]=true
	return true
