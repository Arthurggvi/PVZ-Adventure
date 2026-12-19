## 房间内单次行动的卡片选择页。逐项选目标、最终报价、提交；不拥有货币或随机结果。
extends VBoxContainer
class_name RiftActionSheet

## 取消与确认均交给房间宿主，宿主负责恢复本房间或事务。
signal canceled
## [param args] 所有真实目标身份。
signal accepted(args: Dictionary)
## 选择步骤、只读报价回调、完成按钮文案。
var _steps: Array
var _quote: Callable
var _confirm: String
## 当前暂存选择和分页，未提交前不写档。
var _args: Dictionary={}
var _index: int=0
var _page: int=0
var _content: VBoxContainer

## [param steps] 目标步骤，[param quote] 仅提供可用性及可公开价格，[param confirm] 行动文案。
func setup(steps: Array,quote: Callable,confirm: String) -> void:
	_steps=steps
	_quote=quote
	_confirm=confirm
	RiftAssemblyHover.attach(self)
	var bar:=HBoxContainer.new() # 取消不产生任何业务效果。
	add_child(bar)
	RiftUiStyle.button(bar,Global.localization.revision_text("ui.rift.rift_action_sheet.setup", "返回"),func(): canceled.emit())
	_content=VBoxContainer.new()
	_content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(_content)
	_render()

## 当前步骤只实例化当前页六张目标卡。
func _render() -> void:
	RiftUiStyle.clear(_content)
	RiftUiFeedback.reveal(_content,0.12)
	if _index>=_steps.size():
		var plan: Dictionary=_quote.call(_args)
		RiftUiStyle.label(_content,_confirm,36,RiftUiStyle.GOLD)
		RiftUiStyle.label(_content,str(plan.get("text",Global.localization.revision_text("ui.rift.rift_action_sheet._render", "当前选择不可用。"))),27)
		RiftUiStyle.button(_content,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "确认"),func(): accepted.emit(_args.duplicate()),bool(plan.get("enabled",false)))
		if not _steps.is_empty():
			RiftUiStyle.button(_content,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "重新选择"),_reset)
		return
	var step: Dictionary=_steps[_index]
	RiftUiStyle.label(_content,str(step.heading),32,RiftUiStyle.GOLD)
	var options: Array=step.options.call(_args) # 依真实前置身份过滤。
	var pages: int=maxi(1,ceili(options.size()/6.0))
	_page=clampi(_page,0,pages-1)
	if options.is_empty():
		RiftUiStyle.label(_content,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "没有符合条件的目标。"))
	var grid:=GridContainer.new()
	grid.columns=3
	grid.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_content.add_child(grid)
	for index: int in range(_page*6,mini(options.size(),(_page+1)*6)):
		var option: Dictionary=options[index]
		var card: RiftUiCard=RiftUiCard.create(grid,str(option.title),str(option.detail),option.accent,Vector2(0,160),_select.bind(str(step.key),option.value),true,"",str(option.get("portrait",""))) # 选择仍写入原字段。
		if option.has("readout"):
			card.set_item_details(option.readout)
	var row:=HBoxContainer.new()
	_content.add_child(row)
	RiftUiStyle.button(row,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "上一页"),_move.bind(-1),_page>0)
	RiftUiStyle.label(row,"%d / %d"%[_page+1,pages],22)
	RiftUiStyle.button(row,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "下一页"),_move.bind(1),_page+1<pages)
	if _index>0:
		RiftUiStyle.button(row,Global.localization.revision_text("ui.rift.rift_action_sheet._render", "上一步"),_back)

## [param key] 当前字段，[param identity] 真实选择。
func _select(key: String,identity: Variant) -> void:
	_args[key]=identity
	_index+=1
	_page=0
	_render()

## [param delta] 页偏移。
func _move(delta: int) -> void:
	_page+=delta
	_render()

## 返回上一步，删除后续未提交目标。
func _back() -> void:
	_index=maxi(0,_index-1)
	_args.erase(_steps[_index].key)
	_page=0
	_render()

## 重新开始当前行动。
func _reset() -> void:
	_args.clear()
	_index=0
	_page=0
	_render()
