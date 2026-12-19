## 短暂的时间残像。沿用原生骨架的当帧零件和裁框，始终和原身体进入同一张深度图。
extends Node2D

## 将 [param part] 当前帧印在 [param frame] 给定的局部坐标中。翻转时保留精灵的锚点。
func impress(part: Sprite2D,frame: Transform2D) -> void:
	draw_set_transform_matrix(frame)
	var box := part.get_rect() # 负尺寸保留反向部件的原点。
	if part.flip_h:
		box.size.x = -box.size.x
	if part.flip_v:
		box.size.y = -box.size.y
	var region := part.region_rect if part.region_enabled else Rect2(Vector2.ZERO,part.texture.get_size()) # 单帧零件或原生动画图集。
	region.size /= Vector2(part.hframes,part.vframes)
	region.position += Vector2(part.frame_coords)*region.size
	draw_texture_rect_region(part.texture,box,region,Color(1.,1.,1.,part.modulate.a*part.self_modulate.a))
