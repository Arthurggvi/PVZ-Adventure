## Query/validate/execute for the three lab modes; never stores a parallel inventory.
extends RefCounted
class_name AdventureResearchService

const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
const Transaction = preload("res://scripts/adventure/research/research_transaction.gd")
const Operation = preload("res://scripts/adventure/research/research_operation.gd")
## 冻结参数和计算请求摘要，不参与预览随机数。
const Request = preload("res://scripts/adventure/research/enhancement_request.gd")
## 当前物种和转职阶段没有可用路线时的提示。
const NO_PROMOTION_ROUTE := "当前没有已定义的转职路线。"
var state: AdventureState
var inventory: AdventureInventoryService
var wallet: GlobalGameState
var persist: Callable

## 等待己方后台写入后返回可提交的身份与提交头。
var prepare_context: Callable
## 仅在新强化进入实际事务前校验冻结的提交头。
var validate_context: Callable

## 绑定 [param current]、[param stock]、[param currency]、同步 [param save_callback]；
## 强化另需 [param prepare_callback] 和 [param validate_callback]，只读预览及原合成、转职无需绑定。
func _init(current: AdventureState, stock: AdventureInventoryService,
		currency: GlobalGameState, save_callback: Callable, prepare_callback: Callable = Callable(),
		validate_callback: Callable = Callable()) -> void:
	state = current
	inventory = stock
	wallet = currency
	persist = save_callback
	prepare_context = prepare_callback
	validate_context = validate_callback

## 返回 [param mode] 的主槽候选。合成页只列出背包里持有的配方。
func options(mode: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = [] # 按目录或背包顺序返回候选快照。
	if mode == "craft":
		for id: String in Recipes.all_ids(): # 过滤库存后仍按目录顺序展示配方。
			if inventory.get_item_count(id) > 0:
				var definition: Dictionary = Recipes.definition(id) # 目录返回可供展示补充名称的副本。
				definition["title"] = ItemRegistry.get_item_definition(id).get("name", id)
				entries.append(definition)
	elif mode == "upgrade" or mode == "promotion":
		# 所有真实库存快照均可浏览；主卡资格仅在默认选取或玩家点击时判定。
		entries = inventory.list_cards()
	return entries

## 返回 [param uid] 在 [param mode] 中不能放入主卡槽的原因；可放入时返回空字符串。
func main_card_issue(mode: String, uid: String) -> String:
	var card: PlantCardInstance = state.cards.get(uid) # 点击时从真实库存读取最新星级及转职状态。
	if card == null:
		return "该植物卡已不在背包。"
	if mode == "upgrade" and card.stars >= Enhancement.MAX_STARS:
		return "主卡已达到星级上限。"
	if mode == "promotion":
		var minimum: int = Promotions.REQUIREMENTS[0] # 主卡至少达到一转门槛；后续门槛由报价校验。
		if card.stars < minimum:
			return "%d 星及以上的植物卡才能进行转职。" % minimum
		if Promotions.options(card).is_empty():
			return NO_PROMOTION_ROUTE
	return ""

func quote(mode: String, choice: Dictionary) -> Dictionary:
	if not AdventureQuestService.feature_unlocked(state, "research"):
		return {"ready": false, "message": "领取「初出茅庐」奖励后解锁研究室。"}
	match mode:
		"craft":
			return _craft_quote(str(choice.get("recipe_id", "")))
		"upgrade":
			return _upgrade_quote(choice)
		"promotion":
			return _promotion_quote(choice)
	return {"ready": false, "message": "未知研究功能。"}

## 返回 [param id] 的合成报价，包括卷轴、材料的实时持有量和实际缺项。
func _craft_quote(id: String) -> Dictionary:
	if id.is_empty():
		return {"ready": false, "message": "请选择背包中持有的配方。"}
	var recipe: Dictionary = Recipes.definition(id) # 报价字段只写入目录返回的副本。
	if recipe.is_empty():
		return {"ready": false, "message": "所选配方已失效，请重新选择。"}
	var required_items: Array = [id] + recipe.materials # 先校验一次性配方卷轴，再校验各取一份的材料。
	var slots: Array[Dictionary] = [] # 预览与缺项提示共用同一份库存数量。
	var missing_items := PackedStringArray() # 只记录需要补齐的道具名称和数量。
	for item_id: String in required_items:
		var owned: int = inventory.get_item_count(item_id) # 点击和执行前都读取当前库存。
		slots.append({"id": item_id, "owned": owned, "required": 1})
		if owned < 1:
			var item_name: String = str(ItemRegistry.get_item_definition(item_id).get("name", item_id)) # 使用背包中的道具名。
			missing_items.append("%s ×1" % item_name)
	var message: String = "" # 条件满足时留空，否则累加本次实际缺项。
	if not missing_items.is_empty():
		message = "缺少%s。" % "、".join(missing_items)
	var coin_shortfall: int = Recipes.COST - wallet.coin_value # 余额等于费用时允许合成。
	if coin_shortfall > 0:
		message += "金币还差 %d。" % coin_shortfall
	recipe["scroll"] = slots.pop_front()
	recipe["slots"] = slots
	recipe["fee"] = Recipes.COST
	recipe["ready"] = message.is_empty()
	recipe["message"] = "可合成" if message.is_empty() else message
	return recipe

func _upgrade_quote(choice: Dictionary) -> Dictionary:
	var uid: String = str(choice.get("uid", ""))
	var main: PlantCardInstance = state.cards.get(uid)
	var raw_materials: Variant = choice.get("materials", [])
	if not raw_materials is Array:
		return {"ready": false, "message": "耗材卡列表格式无效。"}
	var consumed: Array = raw_materials
	var pot: bool = bool(choice.get("use_pot", false))
	var fertilizer: String = str(choice.get("fertilizer", ""))
	var growth_agent: String = str(choice.get("growth_agent", "")) # 保底与肥料分别选择，可同场使用。
	var pot_cost: int = Enhancement.protection_count(main.stars + 1) if main != null else 0
	var material_cards: Array[Dictionary] = []
	for card_uid: Variant in consumed:
		material_cards.append(inventory.get_card(str(card_uid)))
	var data := {"ready": false, "uid": uid, "type": main.plant_type if main else 0,
		"fee": Enhancement.COST, "pot_required": pot_cost, "target_star": mini(Enhancement.MAX_STARS, int(main.stars) + 1) if main else 0,
		"pot_owned": inventory.get_item_count("seedling_pot"),
		"materials": consumed.duplicate(), "material_cards": material_cards,
		"use_pot": pot, "fertilizer": fertilizer, "growth_agent": growth_agent,
		"fertilizer_multiplier": Enhancement.fertilizer_multiplier(fertilizer),
		"stars": main.stars if main else 0}
	var issue: String = Enhancement.validate(state, uid, consumed, pot, fertilizer, growth_agent)
	if not issue.is_empty():
		data["message"] = issue
		return data
	var material_instances: Array[PlantCardInstance] = []
	var ordered: Array = consumed.duplicate() # 浮点权重按规范 UID 顺序累加，避免同一集合因为槽位交换出现末位差异。
	ordered.sort()
	for material_uid: Variant in ordered: # 已由规则校验的库存卡。
		material_instances.append(state.cards[str(material_uid)])
	var chance: Variant = Enhancement.success_probability(main, material_instances, fertilizer, growth_agent)
	if chance == null:
		data["message"] = "概率算法未定义：强化执行暂不可用。"
		return data
	if typeof(chance) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(chance) \
			or chance < 0.0 or chance > 1.0:
		data["message"] = "强化成功率返回值无效。"
		return data
	data["chance"] = chance
	# 余额只决定能否执行，材料有效时仍返回强化概率供界面预览。
	if wallet.coin_value < Enhancement.COST:
		data["message"] = "金币不足。"
		return data
	data["ready"] = true
	data["message"] = "可强化"
	return data

func _promotion_quote(choice: Dictionary) -> Dictionary:
	var uid: String = str(choice.get("uid", ""))
	var book_id: String = str(choice.get("book_id", ""))
	var card: PlantCardInstance = state.cards.get(uid)
	if card == null:
		return {"ready": false, "message": "请选择植物卡。"}
	var tier: int = Promotions.next_tier(card)
	var branches: Array[Dictionary] = Promotions.options(card)
	var data := {"ready": false, "uid": uid, "type": card.plant_type,
		"stars": card.stars, "tier": tier, "fee": Promotions.COST,
		"branches": branches, "book_id": book_id}
	for branch: Dictionary in branches:
		branch["owned"] = inventory.get_item_count(str(branch.id))
	if tier == 0 or branches.is_empty():
		data["message"] = NO_PROMOTION_ROUTE
		return data
	if card.stars < Promotions.REQUIREMENTS[tier - 1]:
		data["message"] = "第%d次转职要求至少%d星。" % [tier, Promotions.REQUIREMENTS[tier - 1]]
		return data
	if not branches.any(func(entry: Dictionary) -> bool: return entry.id == book_id):
		data["message"] = "请选择这一阶段的技能书。"
		return data
	if inventory.get_item_count(book_id) < 1 or wallet.coin_value < Promotions.COST:
		data["message"] = "缺少技能书或金币。"
		return data
	data["ready"] = true
	data["message"] = "转职不影响星级，选择后不可撤销。"
	return data

## 冻结 [param choice] 的强化意图；同一选择传入 [param pending] 时直接重用原请求，不访问耗材。
func prepare_enhancement(choice: Dictionary, pending: Dictionary = {}) -> Dictionary:
	var action := Operation.from_choice("upgrade", choice) # 规范化独立耗材 UID，后续预览与提交一致。
	if action == null or not prepare_context.is_valid() or not validate_context.is_valid():
		return {"ok": false, "message": "强化请求或存档会话无效。"}
	if not pending.is_empty() and Request.matches(action, pending, state.equipment.profile_uid):
		return {"ok": true, "request": pending}
	var context: Dictionary = prepare_context.call() # 先等待后台写入，再冻结当前报价。
	if context.is_empty() or state != wallet.adventure_state or not inventory.owns_state(state) \
			or state.equipment.profile_uid != context.get("profile_uid") or not SaveProfileIdentity.is_valid(state.integrity.rng_root):
		return {"ok": false, "message": "当前档案未取得可提交的存档上下文。"}
	var preview := quote("upgrade", action.choice()) # 只校验和计价，不计算样本。
	if not preview.get("ready", false):
		return {"ok": false, "message": str(preview.get("message", "强化条件不满足。"))}
	var seq: int = state.cards[action.card_uid].enhance_attempt_seq # 冻结已经正式提交的次数。
	return {"ok": true, "request": Request.freeze(action, context, seq, preview)}

## 按 [param mode]、[param choice] 同步提交；已有 [param request] 直接尝试幂等回放，不重新报价或分配操作编号。
func execute(mode: String, choice: Dictionary, request: Dictionary = {}) -> Dictionary:
	var action := Operation.from_choice(mode, choice) # 将选择复制成事务独占的指令。
	if action == null:
		return {"ok": false, "message": "无效研究操作。"}
	if action.kind == Operation.Kind.ENHANCE:
		if request.is_empty():
			var prepared := prepare_enhancement(choice) # 两参数直接执行仍走完整持久上下文。
			if not prepared.ok:
				return prepared
			request = prepared.request
		action.request = request.duplicate()
	return Transaction.commit(state, inventory, wallet, persist, action, quote, validate_context)
