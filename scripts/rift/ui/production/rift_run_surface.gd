## 既有正式游玩壳的构建器；只在进入路线、历史或战斗返回时加载。
extends RefCounted
class_name RiftRunSurface

static func mount(host: Control,design: Vector2) -> Dictionary:
	host.theme=RiftUiStyle.make_theme()
	var canvas:=Control.new()
	canvas.size=design
	host.add_child(canvas)
	var paper:=TextureRect.new()
	paper.texture=RiftUiArt.texture("background")
	if paper.texture==null:
		paper.texture=load(RiftModeAccess.PAPER)
		paper.modulate=Color("817057")
	paper.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	paper.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	paper.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout:=VBoxContainer.new()
	canvas.add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left=30
	layout.offset_right=-30
	layout.offset_top=22
	layout.offset_bottom=-22
	var bar:=PanelContainer.new()
	layout.add_child(bar)
	var header:=HBoxContainer.new()
	bar.add_child(header)
	var center:=PanelContainer.new()
	center.size_flags_vertical=Control.SIZE_EXPAND_FILL
	center.add_theme_stylebox_override("panel",RiftUiStyle.style(Color(.13,.10,.08,.78),Color("65513a"),10))
	layout.add_child(center)
	var body:=VBoxContainer.new()
	center.add_child(body)
	var status:=RiftUiStyle.label(layout,"",23)
	status.custom_minimum_size.y=30
	var footer:=HBoxContainer.new()
	layout.add_child(footer)
	var shell:=RiftAssemblyShell.new(paper,bar,center,footer,status)
	return {"canvas":canvas,"header":header,"body":body,"status":status,"footer":footer,"shell":shell}
