## 由当前旅程的真实阶段定位已有手册页，不推进旅程或切换引导开关。
extends RefCounted

## [param state] 为当前检查点，[param lobby] 表示尚未开始或继续旅程。
static func lesson(state: RiftRunState, lobby: bool) -> String:
	if lobby or state == null:
		return "route"
	match str(state.data.phase):
		RiftRunState.START_BASE, RiftRunState.START_PROJECTILE: return "equip"
		RiftRunState.LEVEL: return "growth"
		RiftRunState.FLOOR: return "trial"
		RiftRunState.BOSS: return "boss"
		RiftRunState.THEME: return "theme"
		RiftRunState.FINISHED: return "score"
		RiftRunState.ROOM:
			var kind: String = str(state.room_definition().get("kind", "")) # 冻结房型决定当前可阅读的章节。
			match kind:
				"shop": return "buy"
				"blacksmith": return "forge_star"
				"event": return "event_choice"
				"elite": return "elite"
			return "board" if RiftRunRules.is_combat(kind) else "route"
	return "route"
