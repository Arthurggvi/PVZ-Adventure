## Test-only window with synthetic transaction and profile boundary, never persists the live profile.
extends "res://scripts/adventure/ui/research_window.gd"

var fixture: AdventureResearchService
var test_state: AdventureState
var render_calls := 0
var remember_calls := 0
var context_valid := true

func _ready() -> void:
	assert(OS.get_user_data_dir().contains("research-window-audit"))
	super()
	_service = fixture
	_render()

func _is_current_profile() -> bool:
	return context_valid and test_state != null and Global.global_game_state.adventure_state == test_state

func _remember_selection() -> void:
	remember_calls += 1

func _render() -> void:
	render_calls += 1
	super()

## 在内存中执行 [param operation_mode] 的 [param chosen]，本宿主只审计强化输入和反馈。
func _submit_action(operation_mode: String, chosen: Dictionary) -> void:
	assert(operation_mode == "upgrade")
	var prepared: Dictionary = _service.prepare_enhancement(chosen, _pending_enhancement) # 冻结首次或重试的强化请求。
	var result: Dictionary = prepared # 准备失败时保留拒绝原因。
	if prepared.ok:
		result = _service.execute("upgrade", chosen, prepared.request)
		result["request"] = prepared.request
	_complete_action(result, operation_mode, chosen)
