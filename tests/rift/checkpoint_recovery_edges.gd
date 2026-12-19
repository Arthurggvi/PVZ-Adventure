## Pure lifecycle edge cases plus a cold reload of the isolated real save.
extends RefCounted

const K = RiftCheckpointRead.Kind

static func run(suite: Node) -> void:
	var rules: RiftRunRules = suite.rules
	var id: String = rules.content_id
	_retired_slots(suite, rules)
	var raw: Dictionary = RiftRunState.create(rules, SaveProfileIdentity.create_uid(), 77).to_dict()
	var checkpoint: Dictionary = {"production":{"schema_version":1,"active_run":["unreadable"],"foreign":true}}
	var read: RiftCheckpointRead = RiftCheckpointLifecycle.inspect(checkpoint, rules)
	var candidate: Dictionary = RiftCheckpointLifecycle.prepare(checkpoint, rules, read, true)
	suite.check(read.kind == K.UNREADABLE and read.reason == "storage_invalid" and not candidate.is_empty() and candidate.production.foreign and RiftRunStorage.envelope(candidate,rules) == null, "malformed formal legacy slot can be isolated")
	suite.check(RiftRunStorage.has_recovered_formal(candidate), "archived formal journey retains mode access")
	checkpoint = {"development":{"schema_version":1,"active_run":raw,"foreign":true}}
	suite.check(RiftCheckpointLifecycle.inspect(checkpoint,rules).kind == K.ACTIVE, "v1 development singleton remains readable")
	checkpoint.development.active_run["revision"] = -1
	read = RiftCheckpointLifecycle.inspect(checkpoint,rules)
	candidate = RiftCheckpointLifecycle.prepare(checkpoint,rules,read,true)
	suite.check(not candidate.is_empty() and candidate.development.foreign and not candidate.development.has("active_run"), "legacy-only discard keeps unrelated fields")
	var deep: Variant = "leaf"
	for i: int in 58:
		deep = [deep]
	checkpoint = {"production":{"runs_by_content":{id:{"schema_version":99,"active_run":deep}}}}
	read = RiftCheckpointLifecycle.inspect(checkpoint,rules)
	candidate = RiftCheckpointLifecycle.prepare(checkpoint,rules,read,true)
	suite.check(AdventureState.is_json_value(checkpoint) and not candidate.is_empty() and AdventureState.is_json_value(candidate), "deep valid JSON archive does not exceed save nesting limit")
	if not candidate.is_empty():
		var archived: String = candidate[RiftRunStorage.RECOVERY][id].last_discard.snapshot_json
		var restored: Variant = JSON.parse_string(archived)
		var leaf: Variant = restored.production.envelope.active_run
		for i: int in 58:
			leaf = leaf[0] if leaf is Array and leaf.size() == 1 else null
		suite.check(archived == read.token and leaf == "leaf", "deep archive preserves original JSON content")
	checkpoint = {RiftDailyRewardLedger.KEY:{"invalid":true}}
	read = RiftCheckpointLifecycle.inspect(checkpoint,rules)
	suite.check(read.kind == K.BLOCKED and not read.can_discard() and RiftCheckpointLifecycle.prepare(checkpoint,rules,read,true).is_empty(), "malformed payout ledger cannot be reset as a run")
	var previous: RiftRunRepository = suite.repo
	if suite.check(Global.reload_session_for_current_user(), "cold profile reload after UI discard"):
		var reloaded := RiftRunRepository.new(rules)
		suite.check(not previous.is_bound() and reloaded.inspect().kind == K.EMPTY and RiftRunStorage.has_recovered_formal(Global.global_game_state.rift_checkpoint), "discard and backup survive reload, old repository revoked")
		suite.check(reloaded.create() != null, "new run can be created after reload")

## v2 六槽卡尾槽卸下后仍保有原弹药 UID；拒绝新版本超界卡及伪造旧评分。
static func _retired_slots(suite: Node, rules: RiftRunRules) -> void:
	var state: RiftRunState = RiftRunState.create(rules, SaveProfileIdentity.create_uid(), 81)
	for step: int in 2:
		if not suite.check(RiftRunFlow.choose_starter(state, RiftStartProfile.offer_id(state.data.starter_offers[0])), "socket fixture starter %d" % step):
			return
	var build: RiftBuildState = state.build
	var uid: String = build.base_ids()[0]
	var ammo: String = build.grant("projectile", "corn")
	if not suite.check(not ammo.is_empty() and build.inventory.capacity(ammo) == 0, "corn capacity is zero at runtime"):
		return
	var raw: Dictionary = state.to_dict()
	var card: Dictionary = raw.build.inventory.cards[uid]
	card.slot_count = 6
	card.score = RiftRarity.score(int(build.catalog.bases[card.definition].intrinsic_score), 4, int(card.affix_limit)) + 4
	raw.build.sockets[uid] = [raw.build.sockets[uid][0], "", "", "", "", ammo]
	var envelope: Dictionary = {"schema_version":2, "active_run":raw}
	var checkpoint: Dictionary = {}
	RiftRunStorage.put(checkpoint, rules, envelope)
	var read: RiftCheckpointRead = RiftCheckpointLifecycle.inspect(checkpoint, rules)
	if not suite.check(read.kind == K.REPAIRABLE and read.repair != null, "legacy six-slot run is explicitly repairable"):
		return
	suite.check(read.repair.build.sockets(uid).size() == 4 and read.repair.build.inventory.has_card(ammo, "projectile") and not ammo in read.repair.build.sockets(uid), "tail ammo returned to inventory, four slots retained")
	suite.check(read.repair.build.inventory.card(uid).score == card.score - 4 and not read.repair.build.try_equip(uid, 4, ammo), "score recalculated and fifth slot rejected")
	var candidate: Dictionary = RiftCheckpointLifecycle.prepare(checkpoint, rules, read, false)
	suite.check(not candidate.is_empty() and RiftCheckpointLifecycle.inspect(candidate, rules).kind == K.ACTIVE, "migrated checkpoint round-trips")
	suite.check(RiftCheckpointRead.decode(rules, {"schema_version":3, "active_run":raw}) == null, "current schema refuses legacy six-slot record")
	card.score += 1
	suite.check(RiftCheckpointLifecycle.inspect(checkpoint, rules).kind == K.UNREADABLE, "invalid legacy score is not silently repaired")
	# 五槽与六槽都必须移除；原前四槽顺序不变。
	card.slot_count = 5
	card.score -= 3
	raw.build.sockets[uid] = [raw.build.sockets[uid][0], "", "", "", ammo]
	read = RiftCheckpointLifecycle.inspect(checkpoint, rules)
	suite.check(read.kind == K.REPAIRABLE and read.repair.build.sockets(uid).size() == 4, "legacy five-slot run is repairable")
