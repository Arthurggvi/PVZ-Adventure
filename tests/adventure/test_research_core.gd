## Focused in-memory research acceptance, no user save writes or scene traversal.
extends SceneTree
const Recipes = preload("res://scripts/adventure/research/research_recipe_catalog.gd")
const Promotions = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const Enhancement = preload("res://scripts/adventure/research/research_enhancement_rules.gd")
var save_ok := true

func _initialize() -> void:
	create_timer(10.0, true, false, true).timeout.connect(func(): quit(1))
	_run.call_deferred()

func _persist() -> bool:
	return save_ok

func _chance(star: int, amount: int, fodder_star: int, type_id: int = 1,
		fertilizer_id: String = "") -> float:
	var main := PlantCardInstance.new()
	main.stars = star
	main.plant_type = 1
	var material_cards: Array[PlantCardInstance] = []
	for i in range(amount):
		var card := PlantCardInstance.new()
		card.stars = fodder_star
		card.plant_type = type_id
		material_cards.append(card)
	var value: Variant = Enhancement.success_probability(main, material_cards, fertilizer_id)
	assert(value != null)
	return float(value)

func _run() -> void:
	assert(OS.get_user_data_dir().contains("research-core-test"))
	assert(Recipes.all_ids().size() == 64)
	var three_material_plants: Array[int] = [3, 5, 6, 8, 13, 15, 16, 19, 20, 21, 23, 24, 28, 40]
	for plant_type: int in range(1, 41): # 仅确认前 40 种普通卡，紫卡配方保持原样。
		var rid: String = Recipes.recipe_id(plant_type)
		assert(Recipes.definition(rid).materials.size() == (3 if three_material_plants.has(plant_type) else 2))
	assert(Recipes.definition("recipe_potato_mine").materials.has("plant_fiber"))
	for id: String in Recipes.all_ids():
		var recipe: Dictionary = Recipes.definition(id)
		assert(ItemRegistry.has_item(id))
		assert(recipe.materials.size() >= 2 and recipe.materials.size() <= 3)
		var unique: Dictionary = {}
		for material: String in recipe.materials:
			assert(ItemRegistry.get_item_definition(material).category == "material")
			assert(not unique.has(material))
			unique[material] = true
	var state := AdventureState.new()
	# 研究室业务用例从已领取首个任务奖励的档案开始，奖励库存仍由下方独立布置。
	# --script 入口先于 Autoload 编译，等场景树初始化后再解析依赖正式经济时钟的服务。
	var quests: Script = load("res://scripts/adventure/quests/quest_service.gd") # 设置研究室解锁资格。
	var research: Script = load("res://scripts/adventure/research/research_service.gd") # 实际执行合成和强化事务。
	quests.record_event(state, "stage_cleared", "zombie_island.lawn/normal", "2026-11-07")
	state.quests.records["first_expedition"].status = "claimed"
	var inventory := AdventureInventoryService.new(state)
	var wallet := GlobalGameState.new()
	wallet.adventure_state = state
	wallet.coin_value = 30000
	state.equipment.profile_uid = "1".repeat(64) # 独立内存测试提供稳定的档案身份与一次强化的提交上下文。
	var context := {"profile_uid": state.equipment.profile_uid, "session_epoch": 1,
		"commit_id": "2".repeat(64), "next_commit_id": "3".repeat(64)} # 不调用真实存档或时钟策略。
	var service: RefCounted = research.new(state, inventory, wallet, Callable(self, "_persist"),
		func() -> Dictionary: return context,
		func(request: Dictionary) -> bool: return request.commit_id == context.commit_id)
	assert(inventory.add_item("recipe_wall_nut", 1))
	assert(inventory.add_item("nut_fragments", 1))
	assert(inventory.add_item("unsaturated_fat", 1))
	var craft := {"recipe_id": "recipe_wall_nut"}
	assert(service.quote("craft", craft).ready)
	var crafted: Dictionary = service.execute("craft", craft)
	assert(crafted.ok)
	assert(inventory.get_card(crafted.uid).stars == 0)
	assert(inventory.get_item_count("recipe_wall_nut") == 0)
	assert(inventory.get_item_count("nut_fragments") == 0)
	assert(wallet.coin_value == 28000)
	assert(not service.execute("craft", craft).ok)
	var sunflower: String = inventory.add_card(2, 5)
	assert(inventory.add_item("promotion_sunflower_light_conversion", 1))
	var chosen := {"uid": sunflower, "book_id": "promotion_sunflower_light_conversion"}
	assert(service.quote("promotion", chosen).ready)
	var promoted: Dictionary = service.execute("promotion", chosen)
	assert(promoted.ok and wallet.coin_value == 23000)
	assert(state.cards[sunflower].stars == 5)
	assert(state.cards[sunflower].promotion_1 == chosen.book_id)
	assert(inventory.get_item_count(chosen.book_id) == 0)
	assert(not service.execute("promotion", chosen).ok)
	var effects: Dictionary = Promotions.effects(state.cards[sunflower]).stats
	assert(Promotions.resolve_stat(50.0, effects.sun_cost) == 25.0)
	assert(Promotions.resolve_stat(300.0, effects.max_health) == 450.0)
	state.cards[sunflower].stars = 7
	assert(inventory.add_item("promotion_sunflower_radiance", 1))
	var tier2 := {"uid": sunflower, "book_id": "promotion_sunflower_radiance"}
	assert(service.quote("promotion", tier2).ready)
	assert(service.execute("promotion", tier2).ok)
	assert(state.cards[sunflower].stars == 7 and state.cards[sunflower].promotion_2 == tier2.book_id)
	var failed_card: String = inventory.add_card(2, 5)
	assert(inventory.add_item("promotion_sunflower_photosynthesis", 1))
	var failed_choice := {"uid": failed_card, "book_id": "promotion_sunflower_photosynthesis"}
	var before: String = JSON.stringify(state.to_dict())
	var coins: int = wallet.coin_value
	save_ok = false
	assert(not service.execute("promotion", failed_choice).ok)
	assert(JSON.stringify(state.to_dict()) == before and wallet.coin_value == coins)
	save_ok = true
	assert(Enhancement.protection_count(4) == 1)
	assert(Enhancement.protection_count(5) == 2)
	assert(Enhancement.protection_count(6) == 4)
	assert(Enhancement.protection_count(7) == 8)
	assert(Enhancement.protection_count(10) == 64)
	assert(Enhancement.result_star(4, false, false) == 3)
	assert(Enhancement.result_star(4, false, true) == 4)
	var filler: String = inventory.add_card(1, 0)
	var invalid := {"uid": sunflower, "materials": [filler]}
	assert(not service.quote("upgrade", invalid).ready)
	var compatible: String = inventory.add_card(1, 5)
	var quote: Dictionary = service.quote("upgrade", {"uid": sunflower, "materials": [compatible]})
	assert(quote.ready and quote.chance > 0.0)
	# Golden probability anchors: three equal-star 100-sun fodders, no fertilizer.
	assert(absf(_chance(4, 3, 4) - 0.86171) < 0.0001)
	assert(absf(_chance(6, 3, 6) - 0.41480) < 0.0001)
	assert(absf(_chance(7, 3, 7) - 0.22625) < 0.0001)
	assert(absf(_chance(9, 3, 9) - 0.05091) < 0.0001)
	assert(_chance(7, 1, 7) < _chance(7, 2, 7))
	assert(_chance(7, 2, 7) < _chance(7, 3, 7))
	assert(_chance(4, 3, 4, 2) < _chance(4, 3, 4, 1)) # 50 < 100
	assert(is_equal_approx(_chance(4, 3, 4, 1), _chance(4, 3, 4, 8))) # 100 = 200
	assert(_chance(4, 3, 4, 8) < _chance(4, 3, 4, 41)) # 250 > 200
	assert(_chance(7, 3, 5) < _chance(7, 3, 7))
	assert(is_equal_approx(_chance(7, 3, 7, 1, "fertilizer_lv5"),
		minf(1.0, _chance(7, 3, 7) * 1.5)))
	assert(state.to_dict() != {})
	var old: Dictionary = state.cards[sunflower].to_dict()
	old.erase("promotion_3")
	old.erase("promotion_4")
	assert(PlantCardInstance.from_dict(old).promotion_4.is_empty())
	# A known book in the wrong tier or a different plant must not be persisted or applied.
	state.cards[sunflower].promotion_3 = "promotion_sunflower_synergy"
	assert(state.to_dict().is_empty())
	assert(Promotions.effects(state.cards[sunflower]).stats.is_empty())
	state.cards[sunflower].promotion_3 = ""
	var retained: String = JSON.stringify(state.to_dict())
	wallet.adventure_state = AdventureState.new()
	assert(not service.execute("promotion", failed_choice).ok)
	assert(JSON.stringify(state.to_dict()) == retained)
	wallet.adventure_state = state
	# At 0 stars, three equal-star cards + level-one fertilizer guarantee success.
	# Verify the real inventory/write transaction, not only the formula.
	var main_uid: String = inventory.add_card(1, 0)
	var fodder_uids: Array[String] = []
	for i in range(3):
		fodder_uids.append(inventory.add_card(1, 0))
	assert(inventory.add_item("fertilizer_lv1", 1))
	assert(inventory.set_deck([main_uid, fodder_uids[0]]))
	var choice_upgrade := {"uid": main_uid, "materials": fodder_uids,
		"fertilizer": "fertilizer_lv1"}
	var quote_upgrade: Dictionary = service.quote("upgrade", choice_upgrade)
	assert(quote_upgrade.ready and is_equal_approx(float(quote_upgrade.chance), 1.0))
	var coins_before_upgrade: int = wallet.coin_value
	var upgraded: Dictionary = service.execute("upgrade", choice_upgrade)
	assert(upgraded.ok and upgraded.success and upgraded.stars == 1)
	assert(state.cards[main_uid].stars == 1 and state.selected_card_uids == [main_uid])
	for uid: String in fodder_uids:
		assert(inventory.get_card(uid).is_empty())
	assert(inventory.get_item_count("fertilizer_lv1") == 0)
	assert(wallet.coin_value == coins_before_upgrade - Enhancement.COST)
	# Lightning Reed uses the regular recipe transaction: one scroll, two materials, 2000 coins.
	assert(Recipes.recipe_id(CharacterRegistry.PlantType.P050LightningReed) == "recipe_p050")
	assert(Recipes.definition("recipe_p050").materials == ["aquatic_fiber", "charge_crystal"])
	assert(inventory.add_item("recipe_p050", 1))
	assert(inventory.add_item("aquatic_fiber", 1))
	assert(inventory.add_item("charge_crystal", 1))
	var reed_choice := {"recipe_id": "recipe_p050"}
	var reed_quote: Dictionary = service.quote("craft", reed_choice)
	assert(reed_quote.ready and reed_quote.fee == 2000)
	var before_reed_coin: int = wallet.coin_value
	var reed_result: Dictionary = service.execute("craft", reed_choice)
	assert(reed_result.ok and inventory.get_card(reed_result.uid).plant_type == 50)
	assert(inventory.get_card(reed_result.uid).stars == 0)
	for id: String in ["recipe_p050", "aquatic_fiber", "charge_crystal"]:
		assert(inventory.get_item_count(id) == 0)
	assert(wallet.coin_value == before_reed_coin - 2000)
	assert(not service.execute("craft", reed_choice).ok)
	print("RESEARCH_CORE_PASS ", Recipes.all_ids().size(), " recipes, promotions, rollback, enhancement curve and settlement")
	wallet.free()
	quit(0)
