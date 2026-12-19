extends Plant000DownBase
class_name Plant017LilyPad

## 战场、图鉴和卡面共用的眼睛配色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_lily_pad_promotion_art.gd")


## 入场时按冻结的转职次数选择虹膜颜色，然后启动原有漂浮。
func _ready() -> void:
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 星级和所选转职分支不影响眼色。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super._ready()
	tween_up_and_down()

func tween_up_and_down():
	await get_tree().physics_frame
	var tween = create_tween()
	tween.set_loops()  # 无限循环
	tween.set_trans(Tween.TRANS_SINE)  # 平滑缓动

	# 向上移动
	tween.tween_property(
		self,
		"position:y",
		position.y - 5,
		2 + randf()
	).set_ease(Tween.EASE_IN_OUT)

	# 向上移动（返回原点）
	tween.tween_property(
		self,
		"position:y",
		position.y ,
		2 + randf()
	).set_ease(Tween.EASE_IN_OUT)
