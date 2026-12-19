## 钟楼选卡页的仪器边框。原生页面完成分页后才装饰现有控件。
extends RefCounted

## 沿用现有卡槽大小的投影底釉。
const FACE := preload("res://shaders/adventure/clock_tower/locker.gdshader")
## 字体与机台铭牌一致。
const LETTERS := preload("res://assets/fonts/方正少儿_GBK.ttf")
## 按钮前景颜色。
const IVORY := Color("fff0c3")

## [param panel] 为本局独有的候选板。普通、模仿、紫卡继续沿用自己的 [param frames] 底色。
static func dress(panel: CardSlotCandidate, frames: Array[AtlasTexture]) -> void:
	if not is_instance_valid(panel):
		return
	_finish(panel,0)
	var reserve := panel.get_node("ImitaterBG") as Control # 冒险库存里没有模仿卡时也隐藏它的空底座。
	if panel.card_imitater.visible:
		_finish(reserve,3)
	else:
		reserve.self_modulate.a = 0.
	for node: Node in panel.get_children(): # 操作入口不重新创建，保留其鼠标与快捷键行为。
		if node is TextureButton:
			_button(node)
	for page: GridContainer in panel.all_show_page: # 本关只在冒险库存页装配一次。
		for child: Node in page.get_children(): # 仅让空位透出星图，不动占位的最小尺寸。
			if child is TextureRect:
				child.self_modulate.a = .091
	for slot: CardCandidateContainer in panel.get_all_candidates(): # 真实牌和移走后留在原处的底框一致。
		var card := slot.card # 选中时卡片可重挂到顶栏。
		if is_instance_valid(card) and card.is_node_ready():
			var face := frames[card.curr_card_gb] # 按类型查同一图集，不按物种配置。
			slot.card_bg.texture = face
			slot.cost.add_theme_color_override("font_color",IVORY)
			card.card_bg.texture = face
			card.cost.add_theme_color_override("font_color",IVORY)

## [param control] 只在自身的绘图命令上应用材质。[param style] 区分底板、翻页、出发和工具槽。
static func _finish(control: Control, style: int) -> ShaderMaterial:
	var material := ShaderMaterial.new() # 避免多个按钮共享悬停状态。
	material.shader = FACE
	material.set_shader_parameter("kind",style)
	material.set_shader_parameter("extent",control.size)
	control.material = material
	return material

## [param button] 为原生选卡按钮。只替换原贴图内嵌的开局文案，其余按钮保留原文字。
static func _button(button: TextureButton) -> void:
	var embark := button.name==&"TextureButton" # 开始按钮文案原本在位图里。
	var style := _finish(button,2 if embark else 1) # 交战按键使用更亮的青釉。
	button.mouse_entered.connect(style.set_shader_parameter.bind(&"emphasis",1.))
	button.mouse_exited.connect(style.set_shader_parameter.bind(&"emphasis",0.))
	var label := button.get_node_or_null("Label") as Label # 翻页、撤回和重选保留现有标签。
	if embark:
		label = Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = "升入钟楼" if Global.localization.get_locale()=="zh_CN" else "Ascend"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",20)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if label:
		label.add_theme_font_override("font",LETTERS)
		label.add_theme_color_override("font_color",IVORY)
