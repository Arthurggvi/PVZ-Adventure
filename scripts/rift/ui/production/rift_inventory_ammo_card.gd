## 弹药卡的原生拖拽输入；数据只包含本页身份与真实UID，不引用玩法对象。
extends RiftUiCard
class_name RiftInventoryAmmoCard

var _uid: String
var _scope: int
var _caption: String
var _portrait: String

## [param uid] 实例，[param scope] 本次背包节点身份，[param caption] 拖动反馈。
func bind_drag(uid: String,scope: int,caption: String,portrait: String="") -> void:
	_uid=uid
	_scope=scope
	_caption=caption
	_portrait=portrait

func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or _uid.is_empty():
		return null
	var preview:=PanelContainer.new()
	preview.add_theme_stylebox_override("panel",RiftUiStyle.style(Color("493729"),RiftUiStyle.GOLD))
	var row:=HBoxContainer.new()
	preview.add_child(row)
	RiftUiArt.picture(row,_portrait,Vector2(50,50))
	RiftUiStyle.label(row,_caption,24)
	RiftUiFeedback.cue(self,"card")
	set_drag_preview(preview)
	return {"rift_ammo":_uid,"scope":_scope}
