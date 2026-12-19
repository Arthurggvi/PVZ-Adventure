## 只在候选期间显示的图形化差异。完整变更在同一按需浮层。
extends VBoxContainer
class_name RiftAssemblyPreviewView

var _title: Label
var _value: Label
var _damage: Label
var _combat: Label
var _detail: Label
var _note: Label
var _damage_row: HBoxContainer
var _combat_row: HBoxContainer
var _info: Button

func setup() -> void:
	add_theme_constant_override("separation",14)
	var header:=HBoxContainer.new()
	add_child(header)
	_title=RiftAssemblyTheme.heading(header,"装配",25)
	_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_info=RiftUiStyle.button(header,"ⓘ",func(): pass)
	_info.custom_minimum_size=Vector2(42,40)
	_info.add_theme_stylebox_override("normal",RiftAssemblyTheme.flat(Color(0,0,0,0)))
	RiftAssemblyHover.bind(_info,{},true)
	_detail=RiftUiStyle.label(self,"",21,RiftAssemblyTheme.MUTED)
	var row:=HBoxContainer.new()
	add_child(row)
	RiftAssemblyGlyph.icon(row,"capacity",30)
	_value=RiftAssemblyTheme.number(row,"",31,RiftAssemblyTheme.GOLD)
	_damage_row=HBoxContainer.new()
	add_child(_damage_row)
	RiftAssemblyGlyph.icon(_damage_row,"damage",28)
	_damage=RiftAssemblyTheme.number(_damage_row,"",29,RiftAssemblyTheme.color("damage"))
	_combat_row=HBoxContainer.new()
	add_child(_combat_row)
	RiftAssemblyGlyph.icon(_combat_row,"defense",28)
	_combat=RiftAssemblyTheme.number(_combat_row,"",26,RiftAssemblyTheme.GOLD)
	_note=RiftUiStyle.label(self,"",19,RiftAssemblyTheme.MUTED)
	hide()

func update(q: Dictionary) -> void:
	visible=not q.is_empty() and not bool(q.get("same",false))
	if not visible:
		RiftAssemblyHover.change(_info,{})
		for field: Label in [_detail,_value,_damage,_combat,_note]: field.text=""
		return
	_title.text=Global.localization.revision_text("ui.rift.ui.production.rift_assembly_preview_view.update", "替换") if q.replace else Global.localization.revision_text("ui.rift.ui.production.rift_assembly_preview_view.update", "装配")
	_title.add_theme_color_override("font_color",RiftAssemblyTheme.TEXT if q.allowed else RiftAssemblyTheme.color("negative"))
	_detail.text=str(q.old_name)+" → "+str(q.name) if q.replace else str(q.name)
	_value.text="%d → %d"%[q.before.total,q.after.total]
	_value.add_theme_color_override("font_color",RiftAssemblyTheme.GOLD if q.allowed else RiftAssemblyTheme.color("negative"))
	_damage_row.visible=q.replace
	_damage.text="%d → %d"%[q.old_damage,q.new_damage]
	_combat_row.visible=q.combat
	_combat.text="%d → %d / %d"%[q.used_before,q.used_after,q.limit]
	_combat.add_theme_color_override("font_color",RiftAssemblyTheme.GOLD if q.allowed else RiftAssemblyTheme.color("negative"))
	_note.text=Global.localization.revision_text("ui.rift.ui.production.rift_assembly_preview_view.update", "容量不足") if not q.allowed else (Global.localization.revision_text("ui.rift.ui.production.rift_assembly_preview_view.update", "从 ")+str(q.from)+Global.localization.revision_text("ui.rift.ui.production.rift_assembly_preview_view.update", " 移出") if not str(q.from).is_empty() else "")
	_note.visible=not _note.text.is_empty()
	_note.add_theme_color_override("font_color",RiftAssemblyTheme.MUTED if q.allowed else RiftAssemblyTheme.color("negative"))
	var data: Dictionary=q.duplicate()
	data.kind="quote"
	RiftAssemblyHover.change(_info,data)
