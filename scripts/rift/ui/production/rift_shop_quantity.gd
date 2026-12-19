## 原兑换区的数量选择器；只处理当前商品的购买份数，不持有经济状态。
extends Control

## 每次选择的份数；无可购买数量时仍显示1，但禁止提交。
var value: int=1
## 本次快照允许的最大购买份数。
var limit: int=0
## 事务回执之前冻结步进按钮。
var _locked: bool=false
## 减少购买数量。
var _minus: Button
## 当前份数。
var _number: Label
## 增加购买数量。
var _plus: Button
## 数量变化后由原购买区刷新总价。
signal count_changed

## 在原商品确认按钮左侧一次性安装原生控件。
func setup() -> void:
	position=Vector2(752,631)
	size=Vector2(184,54)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_minus=_step_button("−",0,-1)
	_number=RiftUiStyle.label(self,"1",26)
	_number.position=Vector2(58,0)
	_number.size=Vector2(68,54)
	_number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_plus=_step_button("+",126,1)
	_sync()

## [param text] 按钮符号，[param x] 本地横坐标，[param step] 份数变化。
func _step_button(text: String,x: float,step: int) -> Button:
	var button:=RiftUiStyle.button(self,text,_step.bind(step)) # 原有按钮工厂及反馈。
	button.custom_minimum_size=Vector2(58,54)
	button.position=Vector2(x,0)
	button.size=Vector2(58,54)
	button.add_theme_font_size_override("font_size",26)
	RiftCommercePlate.attach(button)
	return button

## [param maximum] 权威余额上限，[param reset] 新商品重置为1，[param locked] 等待回执时冻结。
func configure(maximum: int,reset: bool,locked: bool=false) -> void:
	limit=maxi(0,maximum)
	value=1 if reset else clampi(value,1,maxi(1,limit))
	set_locked(locked)

## [param active] 只改变交互锁，不改变已选数量。
func set_locked(active: bool) -> void:
	_locked=active
	_sync()

## [param delta] 单次步进，达到边界时不再改变价格。
func _step(delta: int) -> void:
	if _locked: return
	var next: int=clampi(value+delta,1,maxi(1,limit)) # 不允许零份或超额。
	if next==value: return
	value=next
	_sync()
	count_changed.emit()

## 同步原生数量和两个边界按钮，无每帧工作。
func _sync() -> void:
	_number.text=str(value)
	_minus.disabled=_locked or value<=1
	_plus.disabled=_locked or value>=limit
