## 全物种目录回归：新增菇类不能因日眠或武器组件不同而遗漏家族资格。
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures: int = 0
	var almanac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/almanac_data.json"))
	var plants: Dictionary = almanac["Plant"]
	var expected: Array[int] = []
	var checked: int = 0
	for kind: int in CharacterRegistry.PlantInfo:
		if kind <= 0 or kind >= 999:
			continue
		var name: String = str(Global.character_registry.get_plant_info(kind,CharacterRegistry.PlantInfoAttribute.PlantName))
		var title: String = str(plants.get(name,{}).get("名字",""))
		# 文字只用于回归发现遗漏，不作为正式运行时物种判定。
		var belongs: bool = title.ends_with("菇") or name.ends_with("Shroom") or name == "GoldMagnet"
		if belongs:
			expected.append(kind)
		var scene: PackedScene = Global.character_registry.get_plant_info(kind,CharacterRegistry.PlantInfoAttribute.PlantScenes)
		if scene == null:
			failures+=1
			continue
		var actor := scene.instantiate() as Plant000Base
		if actor == null:
			failures+=1
			continue
		checked+=1
		if MushroomPlantQuery.is_mushroom(actor)!=belongs or AdventureCoffeePromotionRules.accepts_target(actor,{})!=belongs:
			printerr("MUSHROOM_FAMILY_MISMATCH ",kind," ",name)
			failures+=1
		actor.free()
	expected.sort()
	var registered: Array[int] = MushroomPlantQuery.SPECIES.duplicate()
	registered.sort()
	if registered!=expected:
		printerr("MUSHROOM_CATALOG_MISMATCH ",registered," expected=",expected)
		failures+=1
	print("MUSHROOM_FAMILY_RESULT ", "PASS" if failures==0 else "FAIL", " species=",checked," mushrooms=",expected.size()," failures=",failures)
	get_tree().quit(0 if failures==0 else 1)
