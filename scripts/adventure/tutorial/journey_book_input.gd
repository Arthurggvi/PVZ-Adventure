## 手册临时借用键盘与焦点；不关闭下层窗口，不影响其业务状态。
extends RefCounted

## 绑定打开手册时的档案，切档不把旧焦点塞给新玩家。
var _state: AdventureState
## 原输入状态按节点弱引用保存，重绘或关闭后的节点不会被恢复。
var _records: Array[Dictionary] = []
## 原焦点弱引用，只有仍存在且仍可见时才归还。
var _previous_focus: WeakRef
## 下层窗口的递归焦点和鼠标设置，阻止重绘子控件抢走手册焦点。
var _covered: Dictionary = {}

## [param toolbar] 只暂停自身快捷输入；[param window] 的现有子树借出输入，[param state] 保留原归属。
func acquire(toolbar: Node, window: Control, state: AdventureState) -> void:
	_state = state
	var focus: Control = toolbar.get_viewport().gui_get_focus_owner() # 打开前最后使用的真实控件。
	if is_instance_valid(focus):
		_previous_focus = weakref(focus)
	_capture(toolbar, true)
	if not is_instance_valid(window):
		return
	_covered = {"node": weakref(window), "mouse": window.mouse_behavior_recursive, "focus": window.focus_behavior_recursive}
	window.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	window.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_capture_branch(window)

## [param root] 的窗口级输入和子面板快捷键一起暂停，GUI焦点另由根窗口递归控制。
func _capture_branch(root: Node) -> void:
	_capture(root)
	for child: Node in root.get_children(): # 仅捕获当前窗口，不遍历整个游戏树。
		_capture_branch(child)

## [param node] 保留原输入状态；[param shared] 标记跨档常驻工具栏，其原开关始终需要归还。
func _capture(node: Node, shared: bool = false) -> void:
	_records.append({"node": weakref(node), "shared": shared, "input": node.is_processing_input(),
		"key": node.is_processing_unhandled_key_input(), "unhandled": node.is_processing_unhandled_input(),
		"shortcut": node.is_processing_shortcut_input()})
	node.set_process_input(false)
	node.set_process_unhandled_key_input(false)
	node.set_process_unhandled_input(false)
	node.set_process_shortcut_input(false)

## 手册关闭或被切场释放都走这里；只恢复仍在原档且存活的下层节点。
func release() -> void:
	var same_profile: bool = Global.global_game_state.adventure_state == _state # 同名档案重载也不恢复旧输入。
	for record: Dictionary in _records: # 节点可能已被正常窗口重绘释放。
		var node: Node = record.node.get_ref() # 弱引用不会延长关闭窗口的生命期。
		if (same_profile or record.shared) and is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion():
			node.set_process_input(record.input)
			node.set_process_unhandled_key_input(record.key)
			node.set_process_unhandled_input(record.unhandled)
			node.set_process_shortcut_input(record.shortcut)
	if same_profile:
		if not _covered.is_empty():
			var window: Control = _covered.node.get_ref() # 仅恢复原窗口，不触碰替换后的新模态。
			if is_instance_valid(window) and window.is_inside_tree():
				window.mouse_behavior_recursive = _covered.mouse
				window.focus_behavior_recursive = _covered.focus
		var focus: Control = _previous_focus.get_ref() if _previous_focus != null else null # 已离树焦点不再抓取。
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()
	_records.clear()
	_covered = {}
	_previous_focus = null
