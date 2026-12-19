## 乱流电弧、旋转种荚的不可变原生绘制命令。每弹只拥有一个轻量画布 RID，不创建额外节点。
extends RefCounted

## [param parent] 原弹身画布，[param skin] 已批准的旋转造型；返回随弹身释放的 RID。
## 轮廓、颜色、抗锯齿和命令顺序沿用原画法，不采样成低分辨率贴图。
static func create(parent: RID, skin: String) -> RID:
	var item := RenderingServer.canvas_item_create() # 仅该实例拥有，跟随原弹体的变换与调制。
	RenderingServer.canvas_item_set_parent(item, parent)
	RenderingServer.canvas_item_set_use_parent_material(item, true) # 同一原生程序弹身的受热材质自动继承。
	if skin == "electric":
		for index: int in 4: # 原电核之外的四条折线，以零相位构建一次。
			var p := Vector2.RIGHT.rotated(index * TAU / 4.0) # 单位弧方向。
			RenderingServer.canvas_item_add_polyline(item, PackedVector2Array([p * 5.0, p.rotated(.28) * 10.0, p * 15.0]), PackedColorArray([Color("#d1f5ff")]), 1.3, true)
	elif skin == "seed":
		RenderingServer.canvas_item_add_circle(item, Vector2.ZERO, 8.0, Color("#5a3323"), true)
		RenderingServer.canvas_item_add_circle(item, Vector2.ZERO, 6.2, Color("#dc9b36"), true)
		RenderingServer.canvas_item_add_line(item, Vector2(-4, -3), Vector2(4, 3), Color("#ffda69"), 1.8, true)
	return item

## [param item] 既有画布，[param skin] 造型，[param age] 原30Hz绘制采样时相。
static func sample(item: RID, skin: String, age: float) -> void:
	var pose := Transform2D(age * 12.0, Vector2.ZERO) if skin == "electric" else Transform2D(age * 5.0, Vector2(1.25, .8), 0.0, Vector2.ZERO) # 不改变弹体根节点及碰撞。
	RenderingServer.canvas_item_set_transform(item, pose)
