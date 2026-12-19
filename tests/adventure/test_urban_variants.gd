extends Node

const SPECIES := ["jackson", "dancer", "pole", "paper", "balloon", "gargantuar"]
const ORIGINALS := ["009_jackson", "010_dancer", "004_pole_vaulter", "006_paper", "017_balloon", "024_gargantuar"]
var failed := false

func _ready() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _run() -> void:
	for i: int in range(SPECIES.size()):
		var original_scene := load("res://scenes/character/zombie/zombie_%s.tscn" % ORIGINALS[i]) as PackedScene
		var variant_scene := load("res://scenes/character/zombie/urban/urban_%s.tscn" % SPECIES[i]) as PackedScene
		if original_scene == null or variant_scene == null:
			check(false, "scene failed: " + SPECIES[i])
			continue
		var original := original_scene.instantiate() as Zombie000Base
		var variant := variant_scene.instantiate() as Zombie000Base
		original.character_init_type = Character000Base.E_CharacterInitType.IsShow
		variant.character_init_type = Character000Base.E_CharacterInitType.IsShow
		add_child(original)
		add_child(variant)
		await get_tree().process_frame
		check(variant.zombie_type == 46 + i, "registry id: " + SPECIES[i])
		check(variant.hp_component.max_hp == roundi(original.hp_component.max_hp * 1.5), "HP factor: " + SPECIES[i])
		check(variant.variant_appearance_prepared, "variant art: " + SPECIES[i])
		print("VARIANT ", SPECIES[i], " HP ", variant.hp_component.max_hp, " vs ", original.hp_component.max_hp)
		variant.queue_free()
		original.queue_free()
		await get_tree().process_frame
	print("URBAN VARIANTS ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)
