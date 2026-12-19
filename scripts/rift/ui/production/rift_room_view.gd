## 正式房间公共生命周期：一个活动内容或一个目标选择页；所有动作由Run控制器提交。
extends VBoxContainer
class_name RiftRoomView

## [param action] 稳定动作，[param args] 用户目标。
signal requested(action: String,args: Dictionary)
## 已提交房间只读快照。
var state: RiftRunState
## 当前内容区。
var body: VBoxContainer
## 仅首次从选关进入商业房间时，照原布局分帧装配真实实物。
var stagger_entry: bool=false

## [param source] 当前已提交状态。
func setup(source: RiftRunState) -> void:
	state=source
	body=VBoxContainer.new() # 房间内容按需替换。
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(body)
	await render_room()

## 子类实现本房展示。
func render_room() -> void:
	pass

## [param action] 操作，[param args] 唯一目标。
func submit(action: String,args: Dictionary={}) -> void:
	requested.emit(action,args)

## [param action] 行动身份，[param steps] 目标步骤，[param quote] 可公开报价，[param caption] 玩家确认文案。
func choose(action: String,steps: Array,quote: Callable,caption: String) -> void:
	RiftUiStyle.clear(body)
	var sheet:=RiftActionSheet.new() # 无独立持久化数据。
	body.add_child(sheet)
	sheet.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sheet.canceled.connect(func():
		RiftUiStyle.clear(body)
		render_room()
		RiftUiFeedback.reveal(body,0.12))
	sheet.accepted.connect(func(args: Dictionary): submit(action,args))
	sheet.setup(steps,quote,caption)
	RiftUiFeedback.cue(self,"page")
