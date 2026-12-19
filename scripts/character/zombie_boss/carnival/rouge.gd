## 演员粉底保留五官墨线。密集子弹同一帧只点亮一次，停表的剧情段当场撤去受击高光。
extends BodyCharacter

## 原生受击回调。幕间电影暂停战斗时这条补间也停，不能让它把面部洗成空白。
func body_light() -> void:
	var frame := Engine.get_process_frames() # 一帧内的群伤只发一次光。
	if _last_hit_flash_frame==frame:
		return
	_last_hit_flash_frame = frame
	if hit_tween and hit_tween.is_running():
		hit_tween.kill()
	var impact := Color(1.23,0.83,0.91) # 从舞台的桃红色侧光中挑出短促升温的一笔。
	set_other_color(E_ChangeColors.HitColor,impact)
	hit_tween = create_tween()
	hit_tween.tween_method(_cool,impact,Color.WHITE,0.123)

## [param tint] 随命中余光递减；和环境、无敌色等其他通道分离。
func _cool(tint: Color) -> void:
	set_other_color(E_ChangeColors.HitColor,tint)

## 切大特写时马上卸掉血花，保留环境光。
func reset_hit() -> void:
	if hit_tween and hit_tween.is_running():
		hit_tween.kill()
	set_other_color(E_ChangeColors.HitColor,Color.WHITE)
