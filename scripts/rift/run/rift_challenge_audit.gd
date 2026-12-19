## 乱流旅程的起点与终点材料；沿既有 Run 事务保存，不改变结算算法或另建日志文件。
extends RefCounted

## 把 [param run] 与 [param previous] 的变化追加到 [param adventure]；调用者在主档失败时恢复数组。
static func record_transition(adventure: AdventureState, previous: Dictionary, run: RiftRunState) -> void:
	var envelope: Variant = RiftRunStorage.envelope(previous, run.rules) # 保留内容版本的原存储边界。
	var old: Dictionary = envelope.get("active_run", {}) if envelope is Dictionary else {} # 没有旧局即新起点。
	var id: String = str(run.data.run_id) # 使用既有 Run 身份，不额外制造一次性承诺。
	if old.get("run_id", "") != id:
		adventure.integrity.record_challenge(ChallengeReceipt.start(adventure, "rift", id,
			str(run.rules.content_id), ChallengeReceipt.configuration(run.rules), run.to_dict(),
			ChallengeReceipt.origin(adventure)))
	if run.data.phase == RiftRunState.FINISHED and old.get("phase", "") != RiftRunState.FINISHED:
		var opening: Dictionary = ChallengeReceipt.opening(adventure, "rift", id) # 被窗口淘汰的材料保持未知。
		var elapsed: int = int(run.data.get("statistics", {}).get("elapsed_ms", 0)) # 原模式已经确认的前台时长。
		if not opening.is_empty():
			var ending: Dictionary = ChallengeReceipt.finish(opening, adventure, str(run.data.result), elapsed)
			ending["final_config_digest"] = ChallengeReceipt.digest(run.to_dict()) # 完整终局纯值只保存摘要。
			ending.erase("evidence_digest")
			ending["evidence_digest"] = ChallengeReceipt.digest(ending)
			adventure.integrity.record_challenge(ending)
