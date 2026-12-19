## 原版和新协议使用同一份数据矩阵；对照接受结果、恢复后的序列化与原输入。
extends Node

const Books = preload("res://scripts/adventure/research/research_promotion_catalog.gd")
const MAX_INTEGER := PlantCardInstance.MAX_JSON_INTEGER
var _rows: Array[Dictionary] = []
var _ids: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3d-protocol"))
	Global.save_service.stop_autosave()
	var data: Dictionary = AdventureState.new("a".repeat(64)).save_snapshot()
	data.cards = {"PC000001": _card("PC000001", 1), "PC1000001": _card("PC1000001", 2)}
	data.next_card_id = 1000002
	data.card_order_uids = ["PC1000001", "PC000001"]
	data.selected_card_uids = ["PC000001"]
	data.items = {"growth_agent": 2, "growth_agent_lv1": 3}
	data.item_order_ids = ["gone_item", "promotion_sunshroom_buy_one", "promotion_sunshroom_metabolism"]
	data.quests = {"day":"2024-02-29","records":{"historical":{"period":"2024-02-29","status":"claimed","progress":1,"awarded_experience":2}}}
	data.regions = {"unknown_future":{"flag":true,"counts":[1,2.5,null]}}
	data.claimed_rewards = {"old":true}
	data.enhancement_history = [{"time":"2026-12-01 01:02:03","plant_type":9999,"before_stars":4,"after_stars":5,"outcome":0}]
	data.character_skills = {"retired_skill":1}
	data.almanac_discoveries = {"zombie:12345":true}
	data.tutorial_steps = {"old":true}
	_case("rich", data, true)
	_calendar_edges()
	var old: Dictionary = data.duplicate(true)
	old.schema_version = 1
	old.erase("integrity")
	for uid: String in old.cards: # 构造真实旧卡格式，序号只在迁移后出现。
		old.cards[uid].erase("enhance_attempt_seq")
	for field: String in ["card_order_uids","item_order_ids","equipment","shop","library","quests","character_skills","almanac_discoveries","tutorial_steps","enhancement_history"]:
		old.erase(field)
	_case("legacy", old, true)
	assert(AdventureState.from_dict(old).card_order_uids == ["PC000001","PC1000001"])
	assert(AdventureState.from_dict(data).items["growth_agent_lv1"] == 5)
	assert(AdventureState.from_dict(data).item_order_ids == ["gone_item","promotion_sunshroom_metabolism"])
	for field: String in ["schema_version","cards","items","selected_card_uids","next_card_id","regions","claimed_rewards"]:
		var bad: Dictionary = data.duplicate(true)
		bad.erase(field)
		_case("missing:"+field,bad,false)
	for row: Array in [
		["schema_version",3],["next_card_id",true],["next_card_id",1000001],["next_card_id",MAX_INTEGER+1],
		["card_order_uids",["PC000001","PC000001"]],["card_order_uids",["PC000001"]],
		["card_order_uids",["PC000001","PC000002"]],["card_order_uids",false],
		["selected_card_uids",["PC000001","PC000001"]],["selected_card_uids",["PC000002"]],
		["items",{"growth_agent":MAX_INTEGER,"growth_agent_lv1":1}],["items",{"gone_item":1}],
		["items",{"growth_agent_lv1":0}],["items",{"growth_agent_lv1":true}],["items",{"growth_agent_lv1":0.5}],
		["item_order_ids",["a","a"]],["item_order_ids",[""]],["item_order_ids",42],
		["regions",{"":{}}],["regions",{"a":Vector2.ONE}],["claimed_rewards",{"old":1}],
		["tutorial_steps",{"x":1}],["almanac_discoveries",{"plant:01":true}],["almanac_discoveries",{"x:1":true}],
		["experience",-1],["player_level",0],["don_victory_progress",6],["facilities_unlocked_by_cheat",1],
		["enhancement_history",[{}]],["character_skills",{"bad id":1}],
		["quests",{"day":"2023-02-29","records":{}}],["quests",{"day":"","records":{"a":{"period":"","status":"new","progress":1}}}],
		["shop",{"day":"2023-02-29","daily_purchases":{},"card_slots":6,"revision":1}],
		["library",{"day":"","offers":[],"refresh_used":true,"revision":0}]
	]:
		var bad: Dictionary = data.duplicate(true)
		bad[row[0]] = row[1]
		_case("invalid:%s:%d" % [row[0],_rows.size()],bad,false)
	for row: Array in [["uid","PC000002"],["uid","PC0000001"],["plant_type",999],["plant_type",0],["stars",11],["stars",-1],["stars",true],["promotion_1",null],["promotion_2","unknown"],["promotion_4","unknown"]]:
		var bad: Dictionary = data.duplicate(true)
		bad.cards.PC000001[row[0]] = row[1]
		_case("bad_card:%s:%d" % [row[0],_rows.size()],bad,false)
	# 保留原保存范围：装备内容由交易与读档校验；损坏装备不能成为可加载档。
	var bad_equip: Dictionary = data.duplicate(true)
	bad_equip.equipment = {"owned":false}
	_case("equipment_save_scope",bad_equip,true,false)
	# 真正目录中的每条转职历史（包括所有合法前缀）；拒绝错物种、跳阶和不兼容前置。
	var chains: int = 0
	var species: Dictionary = {}
	for book: Dictionary in Books.BOOKS.values():
		species[int(book.plant_type)] = true
	for id: int in species:
		var card := PlantCardInstance.new()
		card.uid = "PC000001"; card.plant_type = id
		chains += _walk(card, data, 1)
	assert(chains > 200)
	# 旧阳光菇别名与整数 JSON 浮点读回路径。
	for entry: Dictionary in _rows:
		assert(entry.has("accepted"))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	assert(args.size() == 1)
	var file: FileAccess = FileAccess.open(args[0],FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(_rows)); file.close()
	print("R3D_PROTOCOL_PASS cases=",_rows.size()," promotion_cases=",chains)
	get_tree().quit(0)

## 公历边界应为无副作用的纯值判定；拒绝非法输入不能产生引擎转换错误。
func _calendar_edges() -> void:
	var date_protocol: Script = preload("res://scripts/time/calendar_date.gd")
	var shop: Script = preload("res://scripts/adventure/shop/shop_state.gd")
	var library: Script = preload("res://scripts/adventure/library/library_stock.gd")
	var book_id: String = Books.BOOKS.keys()[0]
	for row: Array in [["1900-02-29",false],["2000-02-29",true],["2024-02-29",true],
		["2023-02-29",false],["2026-04-31",false],["2026-00-01",false],["2026-13-01",false],
		["2026-12-00",false],["2026-1-01",false],["0000-01-01",false],["9999-12-31",true]]:
		var day: String = row[0]
		var expected: bool = row[1]
		assert(date_protocol.valid_day(day) == expected,day)
		assert(AdventureQuestState.validate_snapshot({"day":day,"records":{}}) == expected,day)
		assert(shop.valid_day(day) == expected,day)
		var offers: Array = []
		for index: int in 5:
			offers.append({"id":book_id,"sold":false})
		assert(library.validate_snapshot({"day":day,"offers":offers,"revision":1}) == expected,day)
	assert(date_protocol.valid_day("") and not date_protocol.valid_day(null))
	print("R3D_CALENDAR_EDGES_PASS")

func _card(uid: String, id: int) -> Dictionary:
	return {"uid":uid,"plant_type":id,"stars":0,"enhance_attempt_seq":0,"promotion_1":"","promotion_2":"","promotion_3":"","promotion_4":""}

## 比较结果时不使用恢复对象的地址，只使用可持久化内容；确认输入没有被修改。
func _case(label: String, data: Dictionary, expected: bool, expect_load: bool = true) -> void:
	assert(not _ids.has(label),label)
	_ids.append(label)
	var before: Dictionary = data.duplicate(true)
	var accepted: bool = AdventureState.validate_save_snapshot(data)
	assert(accepted == expected,label)
	var restored: AdventureState = AdventureState.from_dict(data)
	assert((restored != null) == (expected and expect_load),label+" load")
	assert(data == before,label+" mutated")
	var encoded: Dictionary = restored.save_snapshot() if restored != null else {}
	_rows.append({"id":label,"accepted":accepted,"load":restored!=null,"normalized":JSON.stringify(encoded).sha256_text()})

## 所有真实可达链由原目录递归展开；同时交叉验证当前可用和不可用候选。
func _walk(card: PlantCardInstance, template: Dictionary, tier: int) -> int:
	var data: Dictionary = template.duplicate(true)
	data.cards.PC000001 = card.save_snapshot()
	var label: String = "chain:%d:%s" % [card.plant_type, JSON.stringify(card.save_snapshot())]
	_case(label,data,true)
	var count := 1
	if tier > 4:
		return count
	for option: Dictionary in Books.options(card):
		var child: PlantCardInstance = PlantCardInstance.from_dict(card.save_snapshot())
		assert(child.set_promotion(tier,option.id))
		count += _walk(child,template,tier+1)
	# 从权威同阶目录中选出真实不兼容候选，不能因验证改造而放开。
	var options: Dictionary = {}
	for option: Dictionary in Books.options(card):
		options[option.id] = true
	for id: String in Books.BOOKS:
		var book: Dictionary = Books.BOOKS[id]
		if int(book.plant_type) == card.plant_type and int(book.tier) == tier and not options.has(id):
			var invalid: Dictionary = data.duplicate(true)
			invalid.cards.PC000001[PlantCardInstance.PROMOTION_FIELDS[tier-1]] = id
			_case(label+":rejected:"+id, invalid,false)
			count += 1
	return count
