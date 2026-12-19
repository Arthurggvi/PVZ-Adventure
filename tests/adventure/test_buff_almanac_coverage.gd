## 图鉴覆盖回归：从真实负面状态枚举反查目录，校验独立状态、索引和演示。
extends Node

const Data = preload("res://scripts/adventure/ui/buff_almanac_data.gd")
const Model = preload("res://scripts/adventure/ui/buff_preview_model.gd")
const Preview = preload("res://scripts/adventure/ui/buff_almanac_preview.gd")
const Actor = preload("res://scripts/adventure/ui/buff_preview_actor.gd")
const ExtendedCatalog = preload("res://scripts/adventure/ui/buff_almanac_extended.gd")
const PermissionCatalog = preload("res://scripts/adventure/ui/buff_almanac_permissions.gd")
## 独立状态不经过公共负面接口，故保留明确的离线覆盖契约。
const INDEPENDENT: Array[StringName] = [&"cactus_flood", &"statue_mark", &"stacked_vulnerability",
	&"negative_suppression", &"life_floor", &"ice_shell", &"reduction_erosion",
	&"card_recovery_boost", &"fungal_mutation", &"corn_poison", &"starfruit_refraction",
	&"concealment", &"school_mist", &"control_immunity", &"time_contract", &"damage_reflection"]
## 每个独立周期伤害子类必须映射到真实图鉴身份；新增子类会使测试失败。
const PERIODIC_SOURCES: Dictionary = {
	"adventure_burn_effect.gd": &"burn", "adventure_poison_effect.gd": &"poison",
	"adventure_resentment_effect.gd": &"resentment", "adventure_garlic_poison_effect.gd": &"garlic_poison",
	"corn_poison.gd": &"corn_poison",
}
var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _require(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error("BUFF_ALMANAC_FAIL " + message)

func _run() -> void:
	var ids: PackedStringArray = Data.ids()
	var rows: Array[Dictionary] = Data.rows()
	_require(rows.size() == ids.size(), "row/id count")
	var unique: Dictionary = {}
	# 新枚举成员无需改测试即可触发缺失条目。
	for name: String in AdventurePlantNegativeEffects.Kind.keys():
		_require(not Data.entry(StringName(name.to_lower())).is_empty(), "unregistered negative kind " + name)
	for id: StringName in INDEPENDENT:
		_require(not Data.entry(id).is_empty(), "independent state missing " + str(id))
	for index: int in ids.size():
		var id: String = ids[index]
		var entry: Dictionary = Data.profile(index + 1)
		_require(not unique.has(id), "duplicate id " + id)
		unique[id] = true
		_require(str(entry.get("buff_id")) == id and entry == Data.entry(StringName(id)), "stable identity " + id)
		_require(not str(entry.get("summary", "")).is_empty() and not str(entry.get("sources", "")).is_empty(), "missing rules " + id)
		_require(not entry.get("stats", {}).is_empty() and not entry.get("effects", []).is_empty(), "missing mechanics " + id)
		_require(Data.rows(id).any(func(row: Dictionary) -> bool: return str(row.get("buff_id")) == id), "search " + id)
		var differs: bool = false
		for tick: int in range(1, 20):
			var left: Dictionary = Model.frame(entry, tick * 0.45, false)
			var right: Dictionary = Model.frame(entry, tick * 0.45, true)
			differs = differs or left != right
			_require(is_finite(float(right.rate)) and float(right.rate) >= 0.0, "invalid rate " + id)
			_require(float(right.health) >= 0.0 and float(right.health) <= float(right.max_health), "invalid health " + id)
		_require(differs, "no comparative demonstration " + id)
		for path: String in Preview.required_resource_paths(entry):
			_require(ResourceLoader.exists(path), "missing preview resource " + path)
	_require(Data.entry(&"cactus_shock").sources.contains("火炬树桩"), "shock torchwood source")
	_require(Data.entry(&"cactus_shock").sources.contains("仙人掌"), "shock cactus source")
	_require(Data.entry(&"cactus_shock").sources.contains("地刺"), "shock spike source")
	_require(Data.entry(&"detonation_charge").sources.contains("火炬树桩"), "detonation source")
	_check_examples()
	var periodic: int = _check_periodic("res://scripts")
	_require(periodic == PERIODIC_SOURCES.size(), "periodic source count")
	await _check_stages()
	print("BUFF_ALMANAC_COVERAGE entries=", ids.size(), " negative_kinds=", AdventurePlantNegativeEffects.Kind.size(), " independent=", INDEPENDENT.size(), " periodic=", periodic, " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)

## 验证有实际规则区别的关键演示，而非仅比较一段标签。
func _check_examples() -> void:
	var shock: Dictionary = Data.entry(&"cactus_shock")
	_require(Model.frame(shock, 2.35, true).special == "shock" and Model.frame(shock, 2.35, true).aux > 0.0, "shock after actual hit")
	_require(Model.frame(shock, 2.35, true).health == Model.frame(shock, 2.35, false).health, "shock source not struck by chain")
	var thunder: Dictionary = Data.entry(&"cactus_thunder")
	_require(Model.frame(thunder, 7.1, true).counter == 0.0 and Model.frame(thunder, 7.1, true).special == "thunder", "five-layer reset")
	_require(Model.frame(Data.entry(&"sorrow_cold"), 8.0, true).rate == 0.0, "sorrow ten layers")
	var shell: Dictionary = Data.entry(&"ice_shell")
	_require(Model.frame(shell, 3.0, true).health == 1000.0 and Model.frame(shell, 3.0, true).armor == 600.0, "ice shell separate pool")
	_require(Model.frame(shell, 7.0, true).rate == 1.0 and Model.frame(shell, 7.0, true).armor == 0.0, "ice shell breaks")
	_require(Model.frame(Data.entry(&"life_floor"), 8.0, true).health == 200.0, "life floor")
	var corn: Dictionary = Data.entry(&"corn_poison")
	_require(Model.frame(corn, 7.0, true).health == 9900.0, "corn poison cumulative five-layer cap")
	var reflect: Dictionary = Data.entry(&"damage_reflection")
	_require(Model.frame(reflect, 4.2, true).aux == 800.0 and Model.frame(reflect, 4.2, false).aux == 1000.0, "reflected damage returns to attacker")
	var mist: Dictionary = Data.entry(&"school_mist")
	_require(Model.frame(mist, 3.0, true).move == -0.8 and Model.frame(mist, 7.0, true).aux == 2.0, "school dual phase")
	var suppression: Dictionary = Data.entry(&"negative_suppression")
	_require(Model.frame(suppression, 4.0, true).rate == 1.0 and Model.frame(suppression, 7.0, true).rate == 0.0, "suppression resume then restore")


## 遍历源码而非正式战斗实例；新增周期伤害子类没有明确映射即失败。
func _check_periodic(path: String) -> int:
	var count: int = 0
	for file: String in DirAccess.get_files_at(path):
		if not file.ends_with(".gd"):
			continue
		var source: String = FileAccess.get_file_as_string(path.path_join(file)).replace("\r\n", "\n")
		if not source.contains("\nextends AdventurePeriodicDamageEffect\n") and not source.begins_with("extends AdventurePeriodicDamageEffect\n"):
			continue
		count += 1
		_require(PERIODIC_SOURCES.has(file), "unmapped periodic source " + path.path_join(file))
		if PERIODIC_SOURCES.has(file):
			_require(not Data.entry(PERIODIC_SOURCES[file]).is_empty(), "periodic missing " + file)
	for child: String in DirAccess.get_directories_at(path):
		count += _check_periodic(path.path_join(child))
	return count

## 实际创建详情演示视口，推进标记、触发、结束及重置，再验证所有演员均为纯视觉树。
func _check_stages() -> void:
	var preview: Control = Preview.new()
	add_child(preview)
	var checked: int = 0
	var entries: Array[Dictionary] = []
	entries.append_array(ExtendedCatalog.ENTRIES)
	entries.append_array(PermissionCatalog.ENTRIES)
	for item: Dictionary in entries:
		var entry: Dictionary = Data.entry(item.buff_id)
		preview.show_buff(entry)
		preview.set_process(false)
		var stage: Node2D = preview.get("_stage")
		_require(is_instance_valid(stage), "stage created " + str(entry.buff_id))
		if not is_instance_valid(stage):
			continue
		for child: Node in stage.get_children():
			if child.get_script() != Actor:
				continue
			var visual: Node2D = child.get("_visual")
			_require(is_instance_valid(visual) and visual.get_child_count() > 0, "native actor visual " + str(entry.buff_id))
			if is_instance_valid(visual):
				_require(Actor._extent(visual, Transform2D.IDENTITY).has_area(), "actor bounds " + str(entry.buff_id))
			_require(child.find_child("HpComponent", true, false) == null, "no battle component " + str(entry.buff_id))
		for step: int in range(6):
			stage.advance(1.75)
			await get_tree().process_frame
		preview.stop()
		_require(not preview.is_processing(), "stop " + str(entry.buff_id))
		checked += 1
	preview.show_buff(Data.entry(&"fungal_mutation"))
	preview.set_process(false)
	var fungus_stage: Node2D = preview.get("_stage")
	fungus_stage.advance(6.0)
	var fungus: Node2D = fungus_stage.get("_fungal")
	_require(is_instance_valid(fungus) and fungus.visible and fungus.get("_visual") != null, "fungus death conversion sample")
	preview.stop()
	remove_child(preview)
	preview.queue_free()
	await get_tree().process_frame
	print("BUFF_ALMANAC_STAGES checked=", checked + 1)
