## 乱流牌桌与旅行手册共用的手机排版。只调整桌面、排版容器与操作，卡牌几何仍由原投影管理。
extends RefCounted

## 把 [param design] 原稿居中放进可操作区域，返回 [param stage] 周围可用于绘制背景的完整局部矩形。
static func fit(stage: Control, design: Vector2) -> Rect2:
	Global.mobile.fit(stage, design, 0)
	return stage.get_global_transform_with_canvas().affine_inverse() * stage.get_viewport_rect()

## 用 [param bounds] 铺满桌面 [param table]，保留相机缩放的中心和切场材质使用的原始纹理。
static func cover(table: TextureRect, bounds: Rect2) -> void:
	table.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	table.position = bounds.position
	table.size = bounds.size
	table.pivot_offset = bounds.size * .5

## 提高流式说明 [param host] 的阅读字号。由原生容器换行、滚动，保留物品名等更大的字级。
## [param base] 与 [param cap] 均为当前画布的设计像素，独立于物理卡面和战场文本。
static func readout(host: Control, base: int = 24, cap: int = 32) -> void:
	if not Global.mobile.enabled:
		return
	for node: Node in host.get_children(): # 不处理图标贴图、三维物体和隐藏的内部控件。
		if node is Label:
			if not node.has_meta(&"rift_ink_px"):
				node.set_meta(&"rift_ink_px", node.get_theme_font_size("font_size"))
			var points: int = int(node.get_meta(&"rift_ink_px")) # 保持数字比说明略大的原有层级。
			var target := base + 3 if points >= 22 else base # 数值仍比说明醒目。
			node.add_theme_font_size_override("font_size", maxi(points, Global.mobile.font_size(points, target, cap)))
		elif node is RichTextLabel:
			for style: StringName in [&"normal_font_size", &"bold_font_size"]: # 保持富文本中正文和强调同高。
				var authored: int = node.get_theme_font_size(style) # 原始字号较大时保留标题层次。
				node.add_theme_font_size_override(style, maxi(authored, Global.mobile.font_size(authored, base, cap)))
		elif node is Control:
			readout(node, base, cap)

## 柜台 [param table] 保留立体灯和抽屉对应的桌面中心。[param shop] 还要避开右侧立体验货盘。
static func extend_table(table: TextureRect, shop: bool) -> void:
	table.set_anchors_preset(Control.PRESET_TOP_LEFT)
	preload("res://scripts/ui/mobile/scenic_background.gd").attach(table, Rect2(.07, .10, .86, .80) if shop else Rect2(.13, .13, .74, .74))

## 由 [param stage] 的安全区对称扩展 [param table]，转场和房间均以 [param design] 为原稿。
static func fit_table(stage: Control, design: Vector2, table: TextureRect) -> void:
	var frame := fit(stage,design) # 不对称挖孔时，靠近挖孔的一侧需要多铺一些。
	var pad := (-frame.position).max(frame.end-design).max(Vector2.ZERO) # 设计单位下两边较大的留白。
	table.position = -pad
	table.size = design + 2.0*pad
	table.pivot_offset = table.size*.5

## [param host] 为当前房间；[param stage] 承载固定原稿与触点，[param table] 独立延展至窗口边缘。
static func fit_photo(host: Control, stage: Control, table: TextureRect) -> void:
	var design := stage.size # 路线、三选一、事件和结算都按各自原稿居中。
	if Global.mobile.enabled:
		stage.clip_contents = false
		cover(table, fit(stage,design))
	else:
		var factor := minf(host.size.x/design.x, host.size.y/design.y) # 桌面保留原先的完整原稿。
		stage.position = (host.size-design*factor)*.5
		stage.scale = Vector2.ONE*factor
