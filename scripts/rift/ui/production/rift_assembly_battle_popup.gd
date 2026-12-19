## 备战专属固定安全区弹层。避免 AcceptDialog 的内容驱动窗口扩张。
extends Window
class_name RiftAssemblyBattlePopup

var inventory: RiftInventoryView

func setup(build: RiftBuildState,initial_uid: String,equip: Callable,close: Callable) -> RiftInventoryView:
	title=""
	transient=true
	exclusive=true
	borderless=true
	unresizable=true
	wrap_controls=false
	var surface:=PanelContainer.new()
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var skin:=RiftAssemblyTheme.flat(Color("211b17"),Color("79634a"),5)
	for side: int in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	surface.add_theme_stylebox_override("panel",skin)
	inventory=RiftInventoryView.new()
	inventory.size_flags_vertical=Control.SIZE_EXPAND_FILL
	inventory.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	surface.add_child(inventory)
	inventory.setup_battle(build,initial_uid)
	inventory.equip_requested.connect(equip)
	inventory.close_requested.connect(_close.bind(close))
	close_requested.connect(_close.bind(close))
	var viewport: Vector2=get_parent().get_viewport().get_visible_rect().size
	popup_centered(Vector2i(maxi(1,int(viewport.x)-24),maxi(1,int(viewport.y)-24)))
	return inventory


func _close(close: Callable) -> void:
	if is_instance_valid(inventory): inventory.set_interaction_enabled(false)
	close.call()
