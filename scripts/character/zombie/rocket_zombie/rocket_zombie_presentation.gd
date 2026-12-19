## 把战斗状态映射到共享图集，并在闭颌帧驱动啃咬结算。
extends ImportedZombieAnimator
class_name RocketZombiePresentation

## 蓝图第 8 帧，AnimatedSprite2D 使用零基索引。
const BITE_CONTACT_FRAME: int = 7
## 火箭僵尸的攻击组件只在闭颌时结算伤害。
const ContactAttack = preload("res://scripts/character/zombie/rocket_zombie/rocket_zombie_attack.gd")
## 独立死亡精灵只持有视觉状态，场景离树时随战斗行释放。
const DeathSprite = preload("res://scripts/character/zombie/rocket_zombie/rocket_zombie_death.gd")
## 死亡帧库首次在交接时加载，同时坠落的实例共用同一资源。
const DEATH_FRAMES_PATH: String = "res://assets/adventure/zombies/rocket_zombie/death_frames.tres"

## 同属实体的攻击组件，直接取节点以兼容父节点的就绪顺序。
@onready var _contact_attack: ContactAttack = _zombie.get_node("AttackComponent")
## 一倍速下完整啃咬周期的秒数，用于将基础 DPS 换算成每口伤害。
var _bite_cycle_seconds: float
## 当前周期的闭颌帧已处理时为真，防止回调重入或重设帧号重复结算。
var _bite_triggered: bool = false


## 展示实例只启动待机；实战实例跟踪动作中断、循环和闭颌帧。
func _ready() -> void:
	super()
	if _zombie.character_init_type != Character000Base.E_CharacterInitType.IsNorm:
		set_process(false)
		return

	_bite_cycle_seconds = clip_duration(&"bite")
	_contact_attack.signal_change_is_attack.connect(_on_attack_changed)
	_sprite.animation_changed.connect(_reset_bite_cycle)
	_sprite.animation_looped.connect(_reset_bite_cycle)
	_sprite.frame_changed.connect(_on_sprite_frame_changed)


## 将原生动作名 [param clip] 映射到火箭僵尸的飞行和啃咬动画。
func _select(clip: StringName) -> void:
	match clip:
		&"walk":
			super(&"flight")
		&"eat":
			super(&"bite")
		_:
			super(clip)


## [param active] 为假时立即结束当前咬合，下次索敌从首帧进入。
func _on_attack_changed(active: bool) -> void:
	if not active and not _stopped and _sprite.animation == &"bite":
		_select(&"idle")


## 动作退出或循环后允许下一周期的闭颌帧结算。
func _reset_bite_cycle() -> void:
	_bite_triggered = false


## 停止存活动画时撤销本轮咬合。
func stop_anim() -> void:
	_reset_bite_cycle()
	super()


## 进入闭颌帧时先锁定当前周期，再确认有效目标并结算一口。
func _on_sprite_frame_changed() -> void:
	if _stopped or _bite_triggered or _sprite.animation != &"bite" or _sprite.frame != BITE_CONTACT_FRAME:
		return
	_bite_triggered = true
	_contact_attack.bite_on_contact(_bite_cycle_seconds)


## 在所属战斗行交接死亡视觉，保留当前锚点、方向、缩放和染色。
func handoff_death() -> void:
	var row := _zombie.get_parent() as CanvasItem # 兼容普通行和使用 Panel 的旧棋盘行。
	if row == null or row.is_queued_for_deletion() or not _sprite.is_visible_in_tree():
		return

	var falling := DeathSprite.new() # 独立下坠，随战斗行暂停及销毁。
	falling.sprite_frames = ResourceLoader.load(DEATH_FRAMES_PATH) as SpriteFrames
	falling.animation = &"death"
	falling.centered = _sprite.centered
	falling.offset = _sprite.offset
	falling.texture_filter = _sprite.texture_filter
	falling.texture_repeat = _sprite.texture_repeat
	falling.transform = row.get_global_transform().affine_inverse() * _sprite.global_transform
	falling.z_index = _zombie.z_index + _zombie.body.z_index + _sprite.z_index
	falling.modulate = _zombie.modulate * _zombie.body.modulate * _sprite.modulate
	falling.self_modulate = _sprite.self_modulate
	var helmet: Sprite2D = _zombie.get_node("Body/HeadAnchor/HeadArmor") # 被穿透击落时头盔可能仍戴在头上。
	falling.capture_entry_pose(_sprite, helmet)
	row.add_child(falling)
	_sprite.hide()
