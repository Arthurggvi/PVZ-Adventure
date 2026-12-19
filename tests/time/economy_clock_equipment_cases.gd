## 真实限时装备及效果快照：期限、存档失败、旧档迁移与过期边界。
extends RefCounted

const DAY: int = 86400000

## [param suite] 已加载真实档案，复用生产装备服务。
static func run(suite: Node) -> void:
	var state: PlayerEquipmentState = suite.state.equipment
	var equipment := PlayerEquipmentService.new(state)
	var start: int = GameTimeService.now_unix_seconds()
	var boost: String = equipment.grant(&"double_experience")
	var sun: String = equipment.grant(&"sun_collector")
	var permanent: String = equipment.grant(&"adventurer_badge")
	if not suite.check(not boost.is_empty() and not sun.is_empty() and not permanent.is_empty(), "timed and permanent grants"):
		return
	var deadline: int = state.expires_at[boost]
	suite.check(deadline == start + 7 * 86400 and state.expires_at[sun] == deadline and not state.expires_at.has(permanent), "seven days fixed and permanent no deadline")
	suite.check(equipment.equip(boost) and equipment.equip(sun) and equipment.equip(permanent), "equip valid instances")
	var effects: PlayerEffects = PlayerEffects.resolve(state)
	suite.check(effects.experience_multiplier == 2.0 and effects.can_collect(true), "timed effects enabled")
	suite.advance(1000, 500 * DAY)
	suite.check(effects.copy().experience_multiplier == 2.0 and effects.can_collect(true) and not state.is_expired(boost, GameTimeService.now_unix_seconds()), "wall forward cannot expire")
	suite.advance(1000, -1000 * DAY)
	suite.check(effects.copy().experience_multiplier == 2.0, "wall rollback cannot extend deadline")
	# 时钟存档失败：授予不占 UID，过期丢弃不删除实例，旧无期限双倍卡不生效。
	var before: Dictionary = state.to_dict()
	suite.check(suite.fault(true), "inject equipment anchor failure")
	suite.check(equipment.grant(&"double_loot").is_empty() and state.to_dict() == before, "timed grant failure leaves equipment unchanged")
	suite.check(not equipment.discard_expired(boost) and state.owned.has(boost), "unconfirmed expiry cannot delete")
	suite.check(not state.is_usable(boost, -1) and not state.is_expired(boost, -1) and state.is_usable(permanent, -1), "unknown clock not expired and permanent unaffected")
	suite.check(effects.copy().experience_multiplier == 2.0 and effects.can_collect(true), "write failure preserves known active effects")
	# 手工构造旧双倍卡缺期限的持有实例；未迁移前不能无限使用。
	var legacy: String = "EQ%06d" % state.next_id
	state.next_id += 1
	state.owned[legacy] = "double_loot"
	suite.check(equipment.has_pending_legacy_lifetimes() and not state.is_usable(legacy, start), "legacy boost not unlimited")
	suite.check(not equipment.start_legacy_boost_lifetimes() and not state.expires_at.has(legacy), "legacy migration defers when clock unavailable")
	suite.check(suite.fault(false), "restore equipment anchor path")
	suite.check(equipment.start_legacy_boost_lifetimes() and state.expires_at.has(legacy), "legacy migration restores lifetime")
	var legacy_deadline: int = state.expires_at.get(legacy, 0)
	suite.check(not equipment.start_legacy_boost_lifetimes() and state.expires_at.get(legacy, 0) == legacy_deadline, "legacy migration is idempotent")
	suite.check(effects.copy().experience_multiplier == 2.0 and effects.can_collect(true), "clock recovery preserves valid effects")
	# 独立档案中模拟冷启动时真正不可读的锚，不能将可读写盘故障混为一谈。
	var anchor: Dictionary = SaveFileStore.read(GameTimeService.ANCHOR_PATH).data
	suite.check(SaveFileStore.write(GameTimeService.ANCHOR_PATH, {"version": 999}), "inject unreadable anchor schema")
	GameTimeService._state.clear()
	GameTimeService._committed.clear()
	suite.check(GameTimeService.now_unix_seconds() == -1, "invalid anchor read fails")
	suite.check(effects.copy().experience_multiplier == 1.0 and not effects.can_collect(true), "unavailable clock suppresses timed effects")
	suite.check(not equipment.discard_expired(boost) and state.owned.has(boost), "unavailable clock cannot discard")
	suite.check(SaveFileStore.write(GameTimeService.ANCHOR_PATH, anchor), "restore test anchor")
	suite.check(GameTimeService.now_unix_seconds() > 0 and effects.copy().experience_multiplier == 2.0, "valid anchor restores effect")
	# 精确到期前一秒仍生效，到期瞬间失效；不修改既有期限。
	var now: int = GameTimeService.now_unix_seconds()
	suite.advance((deadline - now - 1) * 1000, 0)
	suite.check(effects.copy().experience_multiplier == 2.0 and effects.can_collect(true), "last valid second")
	suite.advance(1000, 0)
	suite.check(effects.copy().experience_multiplier == 1.0 and not effects.can_collect(true), "exact expiry disables frozen effects")
	suite.check(int(SaveFileStore.read(GameTimeService.ANCHOR_PATH).data.logical_ms) >= deadline * 1000, "expiry boundary durable before display")
	# 清空进程锚并模拟设备重启/墙钟回拨；持久化期限不能复活。
	GameTimeService._state.clear()
	GameTimeService._committed.clear()
	suite.source.value.device_ms = 1000
	suite.source.value.boot_count += 1
	suite.source.value.session_ms = 0
	suite.source.value.wall_ms -= DAY
	suite.check(GameTimeService.now_unix_seconds() >= deadline and effects.copy().experience_multiplier == 1.0, "reboot cannot revive confirmed expiry")
	suite.advance(1000, -DAY)
	suite.check(not equipment.equip(boost) and state.is_expired(boost, GameTimeService.now_unix_seconds()), "expired boost cannot revive")
	suite.check(equipment.discard_expired(boost) and not state.owned.has(boost) and state.owned.has(permanent), "confirmed expiry discards only target")
	suite.check(suite.persist(), "save actual equipment profile")
