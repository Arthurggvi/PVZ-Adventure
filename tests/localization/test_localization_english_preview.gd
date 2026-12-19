## Verify the generated PO and actual game language resolver, not a mocked translation.
extends Node

const MEMORY := "res://tools/localization/english/reviewed_catalog.json"
const PO := "res://tests/localization/english_preview.po"
const BossText = preload("res://scripts/localization/boss_text.gd")
const BuffText = preload("res://scripts/localization/buff_text.gd")
const RiftText = preload("res://scripts/localization/rift_text.gd")
const EventText = preload("res://scripts/localization/rift_event_text.gd")

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("localization-phase6-test-user"))
	var en: bool = Global.localization.get_locale() == "en"
	var memory: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEMORY))
	assert(memory is Array and memory.size() > 5500)
	var resource: Translation = load(PO) as Translation
	assert(resource != null and resource.locale == "en")
	assert(resource.get_message_count() == memory.size())
	for row: Dictionary in memory:
		var key: String = row["key"]
		var source: String = row["zh_CN"]
		var target: String = row["en"]
		assert(String(resource.get_message(StringName(key))) == target, "PO mismatch: " + key)
		assert(Global.localization.text(key, source) == (target if en else source), "Resolver mismatch: " + key)
	assert(HomeDisplayText.asset_name(&"starter_desk_chair") == ("Desk Chair" if en else "电脑椅"))
	assert(Global.localization.text("character.plant.1.name", "豌豆射手") == ("Peashooter" if en else "豌豆射手"))
	assert(Global.localization.text("battle.hud.round", "当前为第%d轮") % 7 == ("Round 7" if en else "当前为第7轮"))
	assert(Global.localization.format_text("inventory.fertilizer_effect", "强化时使用，本次成功率变为原来的 {multiplier} 倍，最高为 100%。", {"multiplier": "1.5"}) == ("Use during enhancement to multiply the success chance by 1.5, up to 100%." if en else "强化时使用，本次成功率变为原来的 1.5 倍，最高为 100%。"))
	assert(Global.localization.text("phase6.missing", "未翻译") == "未翻译")
	assert(Global.localization.revision_text("promotion.promotion_cactus_shock.summary", "新版效果：123") == "新版效果：123")
	var dialogue := load("res://resources/adventure/story/edgar_finale_revelation.tres") as CrazyDaveDialogResource
	assert(dialogue != null and dialogue.dialog_detail_list.size() == 17)
	assert(DialogueDisplayText.line(dialogue, dialogue.dialog_detail_list[0]) == ("He can't hold out much longer!" if en else "他撑不了多久了！"))
	_check_extended(en)
	print("PASS: actual PO and resolver, keys=", memory.size(), ", locale=", Global.localization.get_locale())
	get_tree().quit()

## Actual display adapters, including translated puzzle observations and the
## old raw save/receipt identities. No synthetic Translation is installed.
func _check_extended(en: bool) -> void:
	assert(BossText.directory_name(7, "苍穹公爵") == ("Sky Duke" if en else "苍穹公爵"))
	var skill := {"id":"charge","title":"冲锋"}
	assert(BossText.skill_field(2,1,skill,"title") == ("Charge" if en else "冲锋"))
	var buff := {"buff_id":"burn"}
	assert(BuffText.field(buff,"title","灼烧") == ("Burn" if en else "灼烧"))
	assert(RiftText.card_name("base","pea","豌豆射手") == ("Peashooter" if en else "豌豆射手"))
	assert(RiftText.affix_name("classic_berserker","狂战士") == ("Berserker" if en else "狂战士"))
	assert(RiftText.catalog_description("classic_berserker","每缺失5%最大生命，伤害+1/2/3/4%。") == ("Damage +1/2/3/4% for every 5% of maximum HP missing." if en else "每缺失5%最大生命，伤害+1/2/3/4%。"))
	var clock := "A门：秒针向前走动\nB门：秒针纹丝不动\nC门：秒针向后走动"
	assert(EventText.clue(clock) == ("Door A: The second hand moves forward.\nDoor B: The second hand is motionless.\nDoor C: The second hand moves backward." if en else clock))
	var box := "A箱：宝物不在A箱。"
	assert(EventText.clue(box) == ("Chest A: The treasure is not in chest A." if en else box))
	var raw := {"name":"停止的时间","stage":"choice","clue":clock,"choices":[{"id":"door0","label":"走进A门。","target":""}]}
	var original: Dictionary = raw.duplicate(true)
	var display: Dictionary = EventText.project("clockdoor",raw)
	assert(raw == original and display.choices[0].id == "door0" and display.stage == "choice")
	assert(display.name == ("Time Stands Still" if en else "停止的时间"))
	assert(display.choices[0].label == ("Enter door A." if en else "走进A门。"))
	assert(EventText.resource_name("life") == ("Lives" if en else "生命"))
