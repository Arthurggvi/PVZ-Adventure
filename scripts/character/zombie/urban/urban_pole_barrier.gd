## Native enemy structure: damage and collision stay in the base scene.
## Its appearance is the same baked carbon-fiber pole used by the thrown prop.
extends EnemyStructureBase

const Art = preload("res://scripts/character/zombie/urban/urban_visual_fx.gd")
const CONTACT_SHADOW = preload("res://assets/image/plant/plantshadow.png")

func _ready() -> void:
	super._ready()
	var contact := Sprite2D.new()
	contact.texture = CONTACT_SHADOW
	contact.position = Vector2(-3.0, 1.0)
	contact.scale = Vector2(0.42, 0.35)
	contact.modulate.a = 0.75
	body.add_child(contact)
	var pole := Sprite2D.new()
	pole.name = "CarbonPole"
	pole.texture = Art.POLE
	pole.position = Vector2(4.0, -50.0)
	pole.rotation = -1.38
	pole.scale = Vector2(0.28, 0.58)
	body.add_child(pole)
