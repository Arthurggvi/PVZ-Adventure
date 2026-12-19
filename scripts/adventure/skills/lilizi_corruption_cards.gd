## 本阶段随机临时卡，不读取真实永久库存。
extends RefCounted
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const Delivery = preload("res://scripts/adventure/skills/rainy_postman_delivery.gd")

static func deliver(context: CharacterSkillContext, rng: RandomNumberGenerator) -> void:
	if context.sun_slots() == null: return
	var cards: Array[Card] = []
	for _i: int in range(rng.randi_range(2, 4)):
		var species: int = Entities.PLANTS[rng.randi_range(0, Entities.PLANTS.size() - 1)]
		var profile: PlantSpawnProfile = Entities.profile_for(species, null, rng)
		var reference: ResourceCardReference = ResourceCardReference.create(ResourceCardReference.CardType.Plant, species)
		var card: Card = AllCards.create_card(reference) if profile != null else null
		if card == null:
			for prepared: Card in cards: prepared.free()
			return
		card.is_free_temporary = true
		card.plant_spawn_profile = profile
		cards.append(card)
	var delivery := Delivery.new()
	delivery.configure(context.state_source(), cards, rng)
	context.game.canvas_layer_ui.add_child(delivery)
	context.game.canvas_layer_ui.move_child(delivery, 0)
