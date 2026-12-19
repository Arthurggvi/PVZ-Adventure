## 断点独占槽的实际文件生命周期回归；不读取实际玩家档。
extends Node

const Checkpoint = preload("res://scripts/ui/transitions/resource_load_checkpoint.gd")
const Store = preload("res://scripts/ui/transitions/resource_load_checkpoint_store.gd")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("r3a-loading-test"))
	Global.save_service.stop_autosave()
	_slots()
	await _reports()
	print("R3A_CHECKPOINT_SLOTS_PASS")
	get_tree().quit(0)

## 固定槽满时不驱逐活动证据；失败/重复完成/槽重用保持明确身份。
func _slots() -> void:
	assert(not Checkpoint.has_report())
	var tokens: Array[int] = []
	for slot: int in Store.MAX_ACTIVE:
		var token: int = Checkpoint.begin("res://fixture_%d.tscn" % slot, "nested")
		assert(token > 0)
		tokens.append(token)
	assert(Checkpoint.begin("res://overflow.tscn", "overflow") == 0)
	for slot: int in Store.MAX_ACTIVE:
		assert(FileAccess.file_exists(Store.slot_path(slot)))
	Checkpoint.finish(tokens[2])
	Checkpoint.finish(tokens[2], "failed")
	assert(not Checkpoint.has_report())
	var new_token: int = Checkpoint.begin("res://reused.tscn", "slot reuse")
	assert(new_token > tokens[-1])
	for token: int in tokens:
		Checkpoint.finish(token, "cancelled")
	assert(Checkpoint._active.size() == 1)
	Checkpoint.finish(new_token)
	for slot: int in Store.MAX_ACTIVE:
		assert(not FileAccess.file_exists(Store.slot_path(slot)))
	print("R3A_SLOTS_PASS")


## 慢成功只产生非中断报告，之后失败优先，不能被慢成功覆盖。
func _reports() -> void:
	var token: int = Checkpoint.begin("res://slow.tscn", "slow")
	assert(token > 0)
	await _wait_real_slow()
	Checkpoint.finish(token)
	assert(Checkpoint.has_report() and not Checkpoint.has_interruption())
	assert(Checkpoint.report_text().contains("res://slow.tscn"))
	Checkpoint.note_failure("res://bad.tscn", "failure", "failed")
	assert(Checkpoint.has_interruption())
	token = Checkpoint.begin("res://another_slow.tscn", "slow")
	await _wait_real_slow()
	Checkpoint.finish(token)
	assert(Checkpoint.report_text().contains("res://bad.tscn"))
	assert(Checkpoint.has_interruption())
	Checkpoint.acknowledge()
	assert(not Checkpoint.has_interruption() and Checkpoint.has_report())

## 断点耗时使用真实单调时钟，测试不依赖 headless 的模拟 delta。
func _wait_real_slow() -> void:
	var deadline: int = Time.get_ticks_msec() + Checkpoint.SLOW_MSEC + 100
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
