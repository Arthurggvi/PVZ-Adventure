## 详细检视内容，仅在 Hover / 主动检视时实例化。使用同一只读模型。
extends RefCounted
class_name RiftAssemblyPopover

## 本地化仅用于展示，不改写原始身份及规则。
const RiftText = preload("res://scripts/localization/rift_text.gd")

## 与起手和图鉴共用图示；装配时读实例的容量和槽位。
const Readout = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout.gd")
const ReadoutData = preload("res://scripts/rift/ui/production/card_readout/rift_card_readout_data.gd")

static func fill(host: VBoxContainer,m: Dictionary) -> void:
	match str(m.get("kind","fact")):
		"base","projectile","book","readout": _item(host,m)
		"affix": _affix(host,m)
		"slot":
			if m.item.is_empty():
				RiftAssemblyTheme.heading(host,"空弹槽 %d"%(int(m.slot)+1),22)
				RiftUiStyle.label(host,Global.localization.revision_text("ui.rift.ui.production.rift_assembly_popover.fill", "拖入弹药，或选择弹药后点按此处。"),18,RiftAssemblyTheme.MUTED)
			else:
				_item(host,m.item)
		"quote":
			_quote(host,m)
		_:
			var title: String = str(m.get("title","详情")) # 操作浮签仍保留业务标题。
			var body: String = str(m.get("body","")) # 重复的副标题没有额外内容。
			RiftAssemblyTheme.heading(host,title,23)
			if body.is_empty() or body==title:
				return
			if m.has("key"):
				Readout.effect_line(host,str(m.key),body)
			else:
				RiftAssemblyTheme.rich(host,body,18)

## [param host] 当前浮层，[param m] 卡片或词条书的只读投影。
static func _item(host: VBoxContainer,m: Dictionary) -> void:
	var title: String = RiftText.affix_field(m, "name") if m.kind == "book" else str(m.get("name",m.get("title",""))) # 基座的编号与弹药归属使用同一称呼。
	if m.kind=="base":
		title += " #%02d"%int(m.ordinal)
	RiftAssemblyTheme.heading(host,title,25,m.color)
	item_details(host,m)

## [param host] 正文列，[param m] 物件浮层资料。战斗标题常驻，正文仍用这里的卡片显示。
static func item_details(host: VBoxContainer,m: Dictionary) -> void:
	if m.kind=="book":
		var traits: String = "%s · %s"%[str(m.rarity),RiftText.affix_field(m, "targets")] # 保留适用卡种，只在有多档品质时显示当前档。
		if int(m.grades)>1:
			traits += " · "+RiftText.affix_field(m, "grade")
		RiftUiStyle.label(host,traits,17,m.color)
		Readout.effect_line(host,str(m.key),ReadoutData.effect(m))
		if int(m.min_slots)>0 and str(m.targets).contains("基座"):
			RiftUiStyle.label(host,Global.localization.revision_text("ui.rift.ui.production.rift_assembly_popover.item_details", "基座至少 %d 个弹槽")%int(m.min_slots),18,RiftAssemblyTheme.MUTED)
		if m.ordered: RiftUiStyle.label(host,"仅适用于非随机发射策略",18,RiftAssemblyTheme.MUTED)
		return
	Readout.fill(host,m.readout if m.kind=="readout" else ReadoutData.assembly(m))

## [param host] 小卡的数值列，[param m] 真实卡片摘要。附魔书的效果按需查看。
static func item_metrics(host: VBoxContainer,m: Dictionary) -> void:
	if str(m.kind) in ["base","projectile","readout"]:
		Readout.metrics(host,m.readout if m.kind=="readout" else ReadoutData.assembly(m))

static func _affix(host: VBoxContainer,m: Dictionary) -> void:
	var row:=HBoxContainer.new()
	host.add_child(row)
	RiftAssemblyGlyph.icon(row,str(m.key),24)
	var title:=RiftAssemblyTheme.heading(row,RiftText.affix_field(m, "name"),21,m.color)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if int(m.get("grades",1))>1: RiftUiStyle.label(row,roman(int(m.quality)),18,m.color)
	Readout.effect_line(host,str(m.key),ReadoutData.effect(m))
	if str(m.get("owner","")).begins_with("适用"):
		RiftUiStyle.label(host,RiftText.affix_field(m, "owner"),17,RiftAssemblyTheme.MUTED)

static func roman(index: int) -> String:
	return ["I","II","III","IV"][clampi(index,0,3)]

static func strategy(value: String) -> String:
	return RiftFireStrategy.description(value)

static func _quote(host: VBoxContainer,q: Dictionary) -> void:
	RiftAssemblyTheme.heading(host,"装配预览 · %02d 号槽"%(int(q.slot)+1),23)
	RiftUiStyle.label(host,str(q.old_name)+" → "+str(q.name),20)
	Readout.effect_line(host,"capacity","组合容量 %d → %d"%[q.before.total,q.after.total])
	Readout.effect_line(host,"control","弹槽 %d/%d → %d/%d"%[q.before.used,q.before.slots,q.after.used,q.after.slots])
	if q.replace: Readout.effect_line(host,"damage","基础伤害 %d → %d"%[q.old_damage,q.new_damage])
	if q.combat: Readout.effect_line(host,"capacity","已部署容量 %d → %d / %d"%[q.used_before,q.used_after,q.limit])
	if not str(q.from).is_empty(): RiftUiStyle.label(host,"从 "+str(q.from)+" 移出",18,RiftAssemblyTheme.MUTED)
	if not q.allowed: RiftUiStyle.label(host,"超出战场容量上限",19,RiftAssemblyTheme.color("negative"))
