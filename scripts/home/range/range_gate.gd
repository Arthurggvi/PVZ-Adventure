## 家园顶栏的靶场入口。只有首次购买时拦截操作，已解锁直接进场。
extends ColorRect

## 上层在切换前结束世界手势和活动，失败时保留本场景。
signal enter_requested
## 靶场按钮与确认框共用的视觉组件。
const UI = preload("res://scripts/home/range/range_ui.gd")
## 同一份家园仓库负责重读余额和解锁事务。
var _repository: HomeRepository
## 首次购买才创建的操作区。
var _confirm: Button
## 仅展示余额、缺口或提交失败，避免重复罗列规则。
var _wallet: Label
## 顶栏入口在编辑时收起。
var entry: Button

## [param root] 是家园主界面，[param repository] 为空时不允许预览档消费。
func setup(root: Control, repository: HomeRepository) -> void:
	_repository = repository
	entry = Button.new()
	entry.name = &"PracticeRange"
	entry.text = "     靶场"
	entry.disabled = _repository == null
	UI.put(root, entry, Rect2(258, 19, 98, 43))
	UI.Mark.place(entry, Vector2(24, 27 if Global.mobile.enabled else 21), 14)
	entry.pressed.connect(_open)
	color = Color(0.018, .075, .067, .68)
	z_index = 110 # 购买确认要盖住初次入户的提示气泡。
	hide()
	root.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

## 已买过时跳过确认框。首次显示余额时取当前玩家快照。
func _open() -> void:
	if _repository == null or not _repository.is_current():
		return
	if _repository.view().get("range_unlocked", false):
		enter_requested.emit()
		return
	if _confirm == null:
		var box := UI.panel(self, Rect2(0, 0, 420, 272), UI.PINE, UI.PanelTheme.AMBER) # 一张卡片完成解锁，无二次弹窗。
		UI.center(box)
		if Global.mobile.enabled:
			box.pivot_offset = box.size * 0.5
			box.scale = Vector2.ONE * clampf(1.18 * Global.mobile.ui_scale, 1.10, 1.34)
		UI.Mark.place(box, Vector2(97, 67), 38)
		UI.caption(box, Rect2(157, 24, 225, 41), "解锁靶场", 27)
		UI.caption(box, Rect2(157, 65, 235, 37), "永久开放 · 自由试种", 19, UI.PanelTheme.MINT)
		_wallet = UI.caption(box, Rect2(18, 126, 384, 42), "", 20, UI.PanelTheme.AMBER, true)
		UI.button(box, Rect2(23, 198, 116, 50), "取消", hide, false, 19)
		_confirm = UI.button(box, Rect2(151, 198, 246, 50), "%s 金币解锁" % GlobalUtils.format_number_with_commas(HomeRepository.RANGE_COST), _buy, true, 19)
	_refresh()
	show()

## 余额不足时显示差额，操作前仍由仓库重新校验。
func _refresh() -> void:
	var balance := _repository.coin_balance() # 负数表示档案失效。
	_confirm.disabled = balance < HomeRepository.RANGE_COST
	_wallet.text = "余额  %s 金币" % GlobalUtils.format_number_with_commas(balance)
	if _confirm.disabled:
		_wallet.text = "还差 %s 金币" % GlobalUtils.format_number_with_commas(HomeRepository.RANGE_COST - balance) if balance >= 0 else "存档不可用"

## 禁止双击重复提交。购买成功后即使场景加载失败，也保留已付费的权限。
func _buy() -> void:
	_confirm.disabled = true
	var result := _repository.unlock_range() # 事务已完整落盘才进场。
	if result == &"ok":
		Global.mobile.confirm()
		hide()
		enter_requested.emit()
		return
	_refresh()
	if result != &"coins":
		_wallet.text = "解锁失败，未扣款"
