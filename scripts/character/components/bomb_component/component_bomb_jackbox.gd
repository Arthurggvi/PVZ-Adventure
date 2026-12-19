extends BombComponentBase
class_name BombComponentJackbox
## 小丑爆炸组件
## 小丑爆炸攻击所有范围内敌人

@onready var jack_bomb_timer: SpeedTimer = $JackBombTimer
@onready var bomb_effect: BombEffectBase = $BombEffect
## 只作为引爆时查询的几何数据，平时不参与重叠跟踪。
@onready var blast_shape: CollisionShape2D = $Area2DBomb/CollisionShape2D


## 早爆小丑概率
@export_range(0, 100, 1) var probability_early_bomb :int = 5
## 早爆小丑时间范围
@export var early_time_range:Vector2 = Vector2(4.4, 7.45)
## 晚爆小丑时间范围
@export var late_time_range:Vector2 = Vector2(13.22, 22.68)
## 小丑出生后爆炸时间
var wait_time_bomb :float= 0.0
## Tiered numeric blasts preserve native instant elimination for unmodified boxes.
var use_numeric_blast := false


## 小丑触发爆炸信号
signal signal_trigger_bomb

func _ready() -> void:
	owner = owner as Zombie000Base
	# 随机爆炸时长保持动作时间，已有速度与后续速度信号统一交给计时器。
	owner_update_speed(GlobalUtils.get_dic_product(owner.influence_speed_factors))
	## 如果出战角色
	if owner.character_init_type == Character000Base.E_CharacterInitType.IsNorm:
		var p = randi_range(1,100)
		## 早爆小丑
		if p <= probability_early_bomb:
			wait_time_bomb = randf_range(early_time_range.x, early_time_range.y)
		else:
			wait_time_bomb = randf_range(late_time_range.x, late_time_range.y)
		jack_bomb_timer.start_scaled(wait_time_bomb)

## 角色变速不重新抽取爆炸时间，冻结后从原有进度继续。
func owner_update_speed(speed_product:float):
	jack_bomb_timer.set_speed_scale(speed_product)

## 爆炸时间到,发射触发爆炸信号
func _on_jack_bomb_timer_timeout() -> void:
	signal_trigger_bomb.emit()

## 爆炸特效
func _start_bomb_fx():
	bomb_effect.activate_bomb_effect()

## 引爆时一次读取原范围，按原规则结算小丑、植物及罐子的目标。
func _bomb_all_enemy():
	CombatExplosion.resolve_targets(
		CombatExplosion.query_collider(blast_shape, CombatExplosion.combat_actor_mask(area_2d_bomb.collision_mask)), owner.get_instance_id(),
		owner.lane, bomb_lane, owner.is_hypno, bomb_value if use_numeric_blast else 0,
		not use_numeric_blast, true)


## 禁用组件
func disable_component(is_enable_factor:E_IsEnableFactor):
	is_enable_factors[is_enable_factor] = false
	is_enabling = false
	jack_bomb_timer.stop()
