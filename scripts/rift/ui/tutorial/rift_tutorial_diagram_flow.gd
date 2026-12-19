## 成长、交易、路线、深入、结算的视觉教学分发。
extends RefCounted
const Economy=preload("res://scripts/rift/ui/tutorial/rift_tutorial_diagram_economy.gd")
const Journey=preload("res://scripts/rift/ui/tutorial/rift_tutorial_diagram_journey.gd")

static func draw_flow(d,mode: String) -> void:
	match mode:
		"income","growth","rank","buy","trade","score","forge_star","forge_affix","forge_reroll","forge_quality": Economy.draw_page(d,mode)
		_: Journey.draw_page(d,mode)
