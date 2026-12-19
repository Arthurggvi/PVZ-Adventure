## 全局界面和事件显示收尾回归：解析所有改动脚本，验证译文与规则数据分离。
extends Node

const EventText = preload("res://scripts/localization/rift_event_text.gd")
const Tiles = preload("res://scripts/rift/ui/production/event/rift_event_tiles.gd")
const Facts = preload("res://scripts/rift/ui/production/event/rift_event_visual_facts.gd")
const Manifest := "res://tests/localization/phase5_script_manifest.txt"

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase5-test-user"))
	var paths: PackedStringArray = FileAccess.get_file_as_string(Manifest).split("\n", false)
	assert(paths.size() > 100)
	for path: String in paths:
		var script := load(path.strip_edges()) as GDScript
		assert(script != null and script.can_instantiate(), path)
	print("PASS: migrated scripts load=", paths.size())
	_puzzle_and_receipt()
	_scenes()
	_catalog_resource()
	print("PASS: phase5 presentation contract, locale=", Global.localization.get_locale())
	get_tree().quit()

## 保证源数据、已揭晓回执、数字和选择身份不被本地化改写。
func _puzzle_and_receipt() -> void:
	var clock := "A门：秒针向前走动\nB门：秒针纹丝不动\nC门：秒针向后走动"
	var box := "A箱：宝物不在A箱。\nB箱：宝物在A箱。\nC箱：宝物不在C箱。"
	var raw: Dictionary = {"name":"时钟","story":"观察三扇门","clue":clock,"stage":"choice","choices":[{"id":"door0","label":"打开A门","target":""}]}
	var before: Dictionary = raw.duplicate(true)
	var receipt: Dictionary = {"name":"时钟","stage":"result","receipt":["发现宝物。","阳光 +100"],"effects":[{"key":"sun","amount":100}]}
	var saved: Dictionary = receipt.duplicate(true)
	var en := Global.localization.get_locale() == "en"
	var translation := Translation.new()
	translation.locale = "en"
	translation.add_message(&"rift.puzzle.clock.door", &"Door %s")
	translation.add_message(&"rift.puzzle.clock.line", &"%s: %s")
	translation.add_message(&"rift.puzzle.box.not_in", &"Chest %s: The treasure is not in chest %s.")
	translation.add_message(&"rift.puzzle.box.in", &"Chest %s: The treasure is in chest %s.")
	_add(translation,"rift.puzzle.clock.observation","秒针向前走动","Clock runs forward")
	_add(translation,"rift.puzzle.clock.observation","秒针纹丝不动","Clock is still")
	_add(translation,"rift.puzzle.clock.observation","秒针向后走动","Clock runs backward")
	_add(translation,"rift.event.test.choice.door0.label","打开A门","Open door A")
	_add(translation,"rift.event.test.receipt.story","发现宝物。","Treasure found.")
	_add(translation,"rift.event.outcome.resource.sun","阳光","Sun")
	translation.add_message(&"battle.hud.round", &"Round %d")
	TranslationServer.add_translation(translation)
	var public: Dictionary = EventText.project("test",raw)
	assert(raw==before and public.choices[0].id=="door0" and public.choices[0].target=="")
	var outcome: Dictionary = EventText.project("test",receipt)
	assert(outcome.receipt==receipt.receipt and outcome.effects==receipt.effects and receipt==saved)
	var row: Dictionary = Tiles.outcome(null,{"key":"sun","amount":100})
	assert(row.title=="+100" and row.symbol=="economy")
	if en:
		assert(public.choices[0].label=="Open door A")
		assert(public.clue=="Door A: Clock runs forward\nDoor B: Clock is still\nDoor C: Clock runs backward")
		assert(EventText.clue(box)=="Chest A: The treasure is not in chest A.\nChest B: The treasure is in chest A.\nChest C: The treasure is not in chest C.")
		assert(EventText.clock_observation(clock.get_slice("\n",1))=="Clock is still")
		assert(EventText.receipt_story("test",receipt.receipt[0])=="Treasure found.")
		assert(row.access=="Sun")
		assert(Global.localization.text("battle.hud.round","当前为第%d轮")%7=="Round 7")
	else:
		assert(public==before and EventText.clue(box)==box and row.access=="阳光")
		assert(EventText.receipt_story("test",receipt.receipt[0])==receipt.receipt[0])
		assert(Global.localization.text("battle.hud.round","当前为第%d轮")%7=="当前为第7轮")
	assert(raw==before and receipt==saved)
	TranslationServer.remove_translation(translation)

## 从真实场景验证固定文案的路径；离树释放，不创建玩家、战斗或档案。
func _scenes() -> void:
	var profile: Node = (load("res://scenes/ui/profile_selector.tscn") as PackedScene).instantiate()
	assert(profile.get_node("Panel/Label").text=="你叫啥？")
	assert(profile.get_node("PanelCreateNewUser/Label2").text=="请输入你的名字：")
	var translation := Translation.new()
	translation.locale = "en"
	_add(translation, "scene.ui.profile_selector.Panel.Label.text", "你叫啥？", "Your name?")
	TranslationServer.add_translation(translation)
	add_child(profile)
	var expected: String = "Your name?" if Global.localization.get_locale() == "en" else "你叫啥？"
	assert(profile.get_node("Panel/Label").text == expected)
	remove_child(profile)
	profile.free()
	TranslationServer.remove_translation(translation)
	var pause: Node = (load("res://scenes/ui/battle_pause_menu.tscn") as PackedScene).instantiate()
	assert(pause.get_node("Actions/RestartButton/Label").text=="重新开始")
	pause.free()
	var confirm: Node = (load("res://scenes/ui/dialog_confirm.tscn") as PackedScene).instantiate()
	assert(confirm.get_node("Panel/confirm/Label").text=="确认")
	confirm.free()

func _add(translation: Translation,key: String,source: String,target: String) -> void:
	translation.add_message(StringName(Global.localization.revision_key(key,source)),StringName(target))

## 使用正式的加载入口验证离线生成的 PO，而非只验证内存注入。
func _catalog_resource() -> void:
	var path := "res://tests/localization/phase5_fixture.po"
	var en: bool = Global.localization.get_locale() == "en"
	assert(Global.localization.install_catalog(path) == en)
	var expected: String = "Test round %d" if en else "测试第%d轮"
	assert(Global.localization.text("test.phase5.catalog", "测试第%d轮") % 5 == expected % 5)
	if en:
		TranslationServer.remove_translation(load(path) as Translation)
	print("PASS: validated PO resource, locale=", Global.localization.get_locale())
