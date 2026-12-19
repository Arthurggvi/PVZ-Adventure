## 蘑菇僵尸和菌体的逐帧外观。菌体另有转换和死亡散落动作。
extends ImportedZombieAnimator

## 按需取得原图集，缺少外部美术时沿用已有的开发占位。
const Art = preload("res://scripts/character/zombie/mushroom/mushroom_art.gd")
## 为 true 时使用原地待机的菌体帧库。
var _fungus: bool = false

## 装配帧库后启动原生动画接口，仅实战蘑菇僵尸监听啃咬反馈。
func _ready() -> void:
	prepare_frames()
	super()
	if not _fungus and _zombie.character_init_type==Character000Base.E_CharacterInitType.IsNorm:
		_sprite.frame_changed.connect(_bite_feedback)

## 在首次初始化时装配帧库与参考脚点。图鉴可对未入树的临时源使用，且不会启动动画。
func prepare_frames() -> void:
	var sprite: AnimatedSprite2D = %SourceSprite # 入树前也能通过场景内的唯一节点名取到源精灵。
	var zombie := owner as Zombie000Base # 场景所有者提供稳定物种编号，不依赖战斗初始化。
	_fungus = zombie.zombie_type == CharacterRegistry.ZombieType.Z044FungalBody
	sprite.sprite_frames = Art.frames("body" if _fungus else "living")
	sprite.animation = &"idle"
	var texture: Texture2D = sprite.sprite_frames.get_frame_texture(&"idle", 0) # 首帧的逻辑尺寸含原图边距。
	if texture == null:
		return
	var logical_size: Vector2 = texture.get_size() # 优化图集使用 192 像素画幅，场景脚点以 256 像素画幅为参考。
	if logical_size.x > 0.0 and logical_size.y > 0.0:
		var ratio: Vector2 = Vector2(256.0, 256.0) / logical_size # 同时校正缩放和偏移，维持脚点位置。
		sprite.scale *= ratio
		sprite.offset /= ratio

func _process(delta: float) -> void:
	if _fungus:
		return
	super(delta)
	if _sprite.animation==&"walk" and not _stopped and not _dying:
		_sprite.speed_scale = _speed*clampf(_zombie.move_component.ori_speed/MoveComponent.DEFAULT_ORI_SPEED,0.5,3.0)
	elif not _dying and not _stopped:
		_sprite.speed_scale = _speed

func _bite_feedback() -> void:
	if _sprite.animation!=&"eat" or _sprite.frame!=7 or _stopped or _dying:
		return
	if not _zombie.is_death and _zombie.is_attack and not _zombie.is_action_suspended():
		var attack: AttackComponentZombieNorm = _zombie.attack_component
		if attack.is_attack_res:
			attack.attack_once()

func enter_body(weak: bool, conversion: bool) -> void:
	if weak:
		_sprite.scale *= 0.78
		_sprite.modulate = Color(0.88,1.0,0.78)
	if conversion and not weak and _sprite.sprite_frames.has_animation(&"conversion"):
		_sprite.speed_scale = 1.0
		_sprite.play(&"conversion")
	else:
		_sprite.play(&"idle")
		if weak:
			_sprite.modulate.a = 0.12
			var fade: Tween = _sprite.create_tween()
			fade.tween_property(_sprite,"modulate:a",1.0,0.30)

func _finished() -> void:
	if _fungus and _sprite.animation==&"conversion" and not _dying:
		_sprite.play(&"idle")
		return
	super()

func scatter() -> void:
	stop_anim()
	Art.scatter(_zombie,_sprite)
	_sprite.hide()
