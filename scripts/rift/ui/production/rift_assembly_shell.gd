## 仅背包启用精简画布。离开时恢复原有共享房间壳。
extends RefCounted
class_name RiftAssemblyShell

var _paper: TextureRect
var _bar: PanelContainer
var _center: PanelContainer
var _footer: HBoxContainer
var _status: Label
var _tint: Color

func _init(paper: TextureRect,bar: PanelContainer,center: PanelContainer,footer: HBoxContainer,status: Label) -> void:
	_paper=paper
	_bar=bar
	_center=center
	_footer=footer
	_status=status
	_tint=paper.modulate

func apply(active: bool) -> void:
	_bar.visible=not active
	_footer.visible=not active
	_status.visible=not active
	_paper.modulate=Color(0.38,0.33,0.29) if active else _tint
	var panel:=RiftUiStyle.style(Color(0.12,0.10,0.085,0.96),Color("65513a"),6) if active else RiftUiStyle.style(Color(0.13,0.10,0.08,0.78),Color("65513a"),10)
	if active: panel.set_border_width_all(0)
	_center.add_theme_stylebox_override("panel",panel)
