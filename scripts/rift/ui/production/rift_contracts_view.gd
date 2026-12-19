## 已签试炼及奇遇合同的独立只读子页，按真实剩余期限展示。
extends VBoxContainer
class_name RiftContractsView

## [param state] 当前已提交的Run。
func setup(state: RiftRunState) -> void:
	RiftUiStyle.label(self,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "契约与试炼"),42,RiftUiStyle.GOLD)
	var content:=RiftUiStyle.scroll(self)
	var trials: Array=state.data.get("trials",[])
	RiftUiStyle.label(content,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "已签试炼 · %d 项")%trials.size(),29)
	if trials.is_empty():
		RiftUiStyle.label(content,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "尚未签署试炼。"),24)
	for index: int in trials.size():
		var row: Dictionary=trials[index]
		var definition: Dictionary=state.rules.cycle.trial_definition(str(row.id),int(row.floor))
		var panel:=PanelContainer.new()
		content.add_child(panel)
		var column:=VBoxContainer.new()
		panel.add_child(column)
		RiftUiStyle.label(column,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "第%d层 · %s")%[int(row.floor),str(definition.label)],25,RiftUiStyle.GOLD)
		RiftUiStyle.label(column,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "暂时封存") if RiftEventContracts.suspended(state,index) else Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "持续生效"),22)
	RiftUiStyle.label(content,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "奇遇合同"),29)
	var status: String=RiftEventContracts.status(state).strip_edges()
	RiftUiStyle.label(content,Global.localization.revision_text("ui.rift.ui.production.rift_contracts_view.setup", "暂无未兑现合同。") if status.is_empty() else status.replace("；","\n"),25)
