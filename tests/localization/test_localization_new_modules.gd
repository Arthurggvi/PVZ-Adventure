## 新模块中英文展示边界：检查真实目录、原始身份、格式参数与剧情资源不变。
extends Node

const Guide = preload("res://scripts/adventure/tutorial/journey_guide_catalog.gd")
const LadderGuide = preload("res://scripts/ladder/ui/ladder_intro_guide.gd")
const Poster = preload("res://scripts/daily_trial/ui/daily_trial_poster.gd")
const Tactics = preload("res://scripts/daily_trial/ui/daily_trial_tactics.gd")
const Views := [
	"res://scripts/adventure/tutorial/battle_journey_events.gd",
	"res://scripts/adventure/tutorial/battle_preparation_guide.gd",
	"res://scripts/adventure/tutorial/journey_dave_dialogue.gd",
	"res://scripts/adventure/tutorial/journey_guide_book.gd",
	"res://scripts/adventure/tutorial/journey_guide_catalog.gd",
	"res://scripts/adventure/tutorial/journey_player_guide.gd",
	"res://scripts/adventure/tutorial/journey_research_guide.gd",
	"res://scripts/adventure/tutorial/journey_tip.gd",
	"res://scripts/adventure/tutorial/teleporter_prop.gd",
	"res://scripts/crazy_dave/crazy_dave.gd",
	"res://scripts/daily_trial/battle/daily_trial_battle_runtime.gd",
	"res://scripts/daily_trial/battle/daily_trial_battle_settlement.gd",
	"res://scripts/daily_trial/ui/daily_trial_board.gd",
	"res://scripts/daily_trial/ui/daily_trial_lobby.gd",
	"res://scripts/daily_trial/ui/daily_trial_poster.gd",
	"res://scripts/daily_trial/ui/daily_trial_result_dialog.gd",
	"res://scripts/daily_trial/ui/daily_trial_tactics.gd",
	"res://scripts/daily_trial/ui/daily_trial_ui.gd",
	"res://scripts/daily_trial/ui/daily_trial_warning.gd",
	"res://scripts/home/editing/home_decor_editor.gd",
	"res://scripts/home/editing/home_editor_drawer.gd",
	"res://scripts/home/home_root.gd",
	"res://scripts/home/ui/home_close_button.gd",
	"res://scripts/home/ui/home_expansion_panel.gd",
	"res://scripts/home/ui/home_finish_trial.gd",
	"res://scripts/home/ui/home_market_card.gd",
	"res://scripts/home/ui/home_market_window.gd",
	"res://scripts/home/ui/home_opening_guide.gd",
	"res://scripts/home/ui/home_planting_panel.gd",
	"res://scripts/home/ui/home_reset_room_button.gd",
	"res://scripts/home/ui/home_room_icon.gd",
	"res://scripts/ladder/ui/ladder_battle_hud.gd",
	"res://scripts/ladder/ui/ladder_floor_detail.gd",
	"res://scripts/ladder/ui/ladder_floor_rail.gd",
	"res://scripts/ladder/ui/ladder_intro_guide.gd",
	"res://scripts/ladder/ui/ladder_page.gd",
	"res://scripts/ladder/ui/ladder_points_plate.gd",
	"res://scripts/ladder/ui/ladder_result_dialog.gd",
	"res://scripts/ladder/ui/ladder_shop_page.gd",
	"res://scripts/localization/home_display_text.gd",
	"res://scripts/localization/ladder_display_text.gd",
	"res://scripts/localization/daily_trial_display_text.gd",
	"res://scripts/localization/dialogue_display_text.gd",
	"res://tools/localization/collect_new_modules.gd",
]

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase4-test-user"))
	for path: String in Views:
		var script := load(path) as GDScript
		assert(script != null and script.can_instantiate(), path)
	var raw_home: Dictionary = HomeDecorCatalog.ASSETS.duplicate(true)
	var raw_rooms: Dictionary = HomeStarterLayout.ROOM_NAMES.duplicate(true)
	var raw_offers: Array[Dictionary] = LadderShopCatalog.products(LadderShopCatalog.Section.SUPPLIES)
	var raw_poster: Dictionary = Poster.POSTERS["black_general"].duplicate(true)
	var raw_tips: Array = Tactics.GUIDES["black_general"].duplicate(true)
	var dialogue := load("res://resources/adventure/dave_intro.tres") as CrazyDaveDialogResource
	var detail: CrazyDaveDialogDetailResource = dialogue.dialog_detail_list[0]
	var raw_line: String = detail.text
	var asset: StringName = &"starter_desk_chair"
	var room: StringName = &"living_room"
	if Global.localization.get_locale() == "en":
		var translation := Translation.new()
		translation.locale = "en"
		_add(translation, "home.asset.%s.name" % asset, str(raw_home[asset].name), "Desk Chair")
		_add(translation, "home.room.%s.name" % room, str(raw_rooms[room]), "Living Room")
		_add(translation, "home.asset.group", "基础家具", "Basic Furniture")
		_add(translation, "daily_trial.black_general.poster.title", str(raw_poster.title), "Recruitment Order")
		_add(translation, "daily_trial.black_general.tactic.0.title", str(raw_tips[0][0]), "Break the Flag")
		_add(translation, "ladder.caption.intro.0", LadderGuide.TEXTS[0], "%d attempts per day")
		_add(translation, "guide.page.start.title", Guide.TITLES["start"], "Getting Started")
		_add(translation, "dialogue.dave.resources.adventure.dave_intro.line.0", raw_line, "Hey...")
		TranslationServer.add_translation(translation)
		assert(HomeDisplayText.asset_name(asset) == "Desk Chair")
		assert(HomeDisplayText.room_name(room) == "Living Room")
		assert(HomeDisplayText.group_name("基础家具") == "Basic Furniture")
		assert(Poster.profile_for("black_general").title == "Recruitment Order")
		assert(Tactics.for_trial("black_general", "")[0][0] == "Break the Flag")
		assert(LadderGuide.step_caption(0) == "%d attempts per day" % LadderCheckpoint.DAILY_LIMIT)
		assert(Guide.title("start") == "Getting Started")
		assert(DialogueDisplayText.line(dialogue, detail) == "Hey...")
		assert(HomeDisplayText.asset_name(&"unknown", "原文") == "原文")
		TranslationServer.remove_translation(translation)
		print("PASS: English display projection and template formatting")
	else:
		for id: StringName in raw_home:
			assert(HomeDisplayText.asset_name(id) == raw_home[id].name)
		for id: StringName in raw_rooms:
			assert(HomeDisplayText.room_name(id) == raw_rooms[id])
		assert(Poster.profile_for("black_general") == raw_poster)
		assert(Tactics.for_trial("black_general", "") == raw_tips)
		assert(Guide.title("start") == Guide.TITLES["start"])
		assert(LadderGuide.step_caption(0) == LadderGuide.TEXTS[0] % LadderCheckpoint.DAILY_LIMIT)
		assert(DialogueDisplayText.line(dialogue, detail) == raw_line)
		for offer: Dictionary in raw_offers:
			assert(LadderDisplayText.product_title(offer) == offer.title)
			assert(LadderDisplayText.product_title(offer, true) == offer.short_title)
		print("PASS: Chinese source parity, furniture count=", raw_home.size())
	assert(HomeDecorCatalog.ASSETS == raw_home and HomeStarterLayout.ROOM_NAMES == raw_rooms)
	assert(LadderShopCatalog.products(LadderShopCatalog.Section.SUPPLIES) == raw_offers)
	assert(Poster.POSTERS["black_general"] == raw_poster)
	assert(Tactics.GUIDES["black_general"] == raw_tips)
	assert(detail.text == raw_line)
	assert(Tactics.for_trial("black_general", "")[0][2] == raw_tips[0][2])
	print("PASS: raw catalog and dialogue identity unchanged; scripts loaded=", Views.size())
	get_tree().quit()

## 测试译文通过正式语义键注入，不加入发行资源。
func _add(translation: Translation, key: String, source: String, target: String) -> void:
	translation.add_message(StringName(Global.localization.revision_key(key, source)), StringName(target))
