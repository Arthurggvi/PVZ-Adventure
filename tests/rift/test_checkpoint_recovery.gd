## 使用真实 SaveService 和独立玩家档案验证异常旅程的生命周期。禁止在正式 user:// 执行。
extends Node

const DiskFault = preload("res://tests/support/save_disk_fault.gd")
const Source = preload("res://scripts/time/game_time_source.gd")
const K = RiftCheckpointRead.Kind

var passed: int = 0
var failed: int = 0
var wallet: GlobalGameState
var rules: RiftRunRules
var repo: RiftRunRepository

class FakeSource extends Source:
	func sample() -> Dictionary:
		return {"wall_ms":1796140790000,"device_ms":3600000,"boot_count":7,"session_ms":0,"desktop_compat":false}

func _ready() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> bool:
	if value:
		passed += 1
		print("RIFT RECOVERY PASS ", label)
	else:
		failed += 1
		printerr("RIFT RECOVERY FAIL ", label)
	return value

func _run() -> void:
	if not OS.get_user_data_dir().contains("pvz-rift-recovery-test"):
		printerr("RIFT RECOVERY refuses non-isolated profile")
		get_tree().quit(2)
		return
	GameTimeService._source = FakeSource.new()
	if not check(Global.start_profile_services(), "isolated services ready"):
		_finish()
		return
	Global.save_service.stop_autosave()
	var user: String = "rift-recovery-%d" % Time.get_ticks_usec()
	if not check(Global.user_manager.add_user(user).is_empty() and Global.user_manager.set_current_user(user) and Global.reload_session_for_current_user(), "real isolated profile"):
		_finish()
		return
	wallet = Global.global_game_state
	wallet.adventure_state.quests.facts["rift_layer"] = true
	# 夹具直接注入解锁事实，先走真实任务同步；不可让延迟的正常日常激活污染弃档资产断言。
	Global.refresh_quests()
	if not check(wallet.adventure_state.quests.records.has("daily_rift_settlement"), "rift unlock fixture synchronizes eligible daily quest"):
		_finish()
		return
	rules = load(RiftModeAccess.RULES)
	if not check(rules != null and rules.is_valid() and Global.save_service.save_now(), "formal rules and profile"):
		_finish()
		return
	_check_encounter_catalog(rules.build_catalog.enemy_threat)
	repo = RiftRunRepository.new(rules)
	if not check(repo.inspect().kind == K.EMPTY, "empty starts"):
		_finish()
		return
	var initial: RiftRunState = repo.create()
	if not check(initial != null and repo.inspect().kind == K.ACTIVE, "real creation"):
		_finish()
		return
	var finished: RiftRunState = repo.transact(str(initial.data.run_id), int(initial.data.revision), RiftRunFlow.retire)
	if not check(finished != null and repo.inspect().kind == K.FINISHED, "normal settlement remains functional"):
		_finish()
		return
	var state: RiftRunState = repo.restart(str(finished.data.run_id), int(finished.data.revision))
	if not check(state != null, "restart retains daily ledger"):
		_finish()
		return
	for step: int in 2:
		state = repo.transact(str(state.data.run_id), int(state.data.revision), RiftRunFlow.choose_starter.bind(RiftStartProfile.offer_id(state.data.starter_offers[0])))
		if not check(state != null, "starter choice %d" % step):
			_finish()
			return
	_migrate(state)
	_discard()
	await _malformed_and_ui()
	preload("res://tests/rift/checkpoint_recovery_edges.gd").run(self)
	_finish()

## [param source] 来自正式规则。冒险新增物种不得使已有乱流旅程失效，模式内引用仍须闭合。
func _check_encounter_catalog(source: RiftEnemyThreatCatalog) -> void:
	var catalog := source.duplicate() as RiftEnemyThreatCatalog # 仅保留一个完整的本体与召唤关系。
	catalog.species = {"14": source.species["14"], "1001": source.species["1001"]}
	check(catalog.is_valid(), "rift roster independent of adventure registry size")
	catalog.species.erase("1001")
	check(not catalog.is_valid(), "missing summoned species rejected")
	catalog.species = {}
	check(not catalog.is_valid(), "empty roster rejected")
	catalog.species = {"43": source.species["1"]}
	check(not catalog.is_valid(), "excluded adventure species rejected")
	catalog.species = {"999999": source.species["1"]}
	check(not catalog.is_valid(), "unknown native species rejected")
	var build := rules.build_catalog.duplicate() as RiftBuildCatalog # 开局明确引用普通僵尸，不能缺少其威胁值。
	catalog.species = source.species.duplicate()
	catalog.species.erase("1")
	build.enemy_threat = catalog
	check(not rules.encounter_curve.is_valid(build), "missing opening species rejected")

func _migrate(state: RiftRunState) -> void:
	var raw: Dictionary = state.to_dict()
	raw.books.append({"id":"legacy","quality":3})
	var uid: String = state.build.base_ids()[0]
	if int(raw.build.inventory.cards[uid].affix_limit) > 0:
		raw.build.inventory.cards[uid].affixes.append({"id":"legacy","quality":1})
	var checkpoint: Dictionary = wallet.rift_checkpoint.duplicate(true)
	RiftRunStorage.put(checkpoint, rules, {"schema_version":1,"active_run":raw})
	wallet.rift_checkpoint = checkpoint
	check(Global.save_service.save_now(), "legacy fixture saved")
	var snapshot: Dictionary = checkpoint.duplicate(true)
	var protected: Dictionary = _protected()
	var read: RiftCheckpointRead = repo.inspect()
	if not check(repo.current() == null and repo.create() == null and read.kind == K.REPAIRABLE, "known retired records require repair"):
		return
	var model: Dictionary = RiftLaunchPresentation.build(null, read.kind, repo.history_page(0), "")
	check(model.command == "recover" and model.can_abandon and not model.gesture, "repair and discard UI reachable without launch gesture")
	var path: String = Global.save_service._get_save_game_path() + SaveFileStore.BACKUP_SUFFIX
	if check(DiskFault.install(path), "inject real main save failure"):
		check(not repo.resolve_checkpoint(read, false) and wallet.rift_checkpoint == snapshot and _protected() == protected, "failed migration preserves all data")
		check(DiskFault.remove(path), "restore main save path")
	if not check(repo.resolve_checkpoint(read, false), "explicit migration committed"):
		return
	var migrated: RiftRunState = repo.current()
	if not check(migrated != null, "migrated strict decode"):
		return
	check(migrated.data.run_id == state.data.run_id and int(migrated.data.revision) == int(state.data.revision)+1 and migrated.data.route == state.data.route and migrated.data.books.is_empty(), "migration preserves run, route and increments revision")
	check(migrated.build.inventory.card(uid).affixes == state.build.inventory.card(uid).affixes and _protected() == protected, "migration preserves original valid cards and protected domains")
	var backup: String = wallet.rift_checkpoint[RiftRunStorage.RECOVERY][rules.content_id].last_repair.snapshot_json
	check(backup == read.token and backup == RiftRunStorage.snapshot_json({"production":{"envelope":{"schema_version":1,"active_run":raw}}}), "migration retains exact old snapshot")
	check(not repo.resolve_checkpoint(read, true), "old recovery intent cannot discard repaired run")

func _discard() -> void:
	var current: RiftRunState = repo.current()
	if not check(current != null, "valid state before fault injection"):
		return
	var raw: Dictionary = current.to_dict()
	var checkpoint: Dictionary = wallet.rift_checkpoint.duplicate(true)
	RiftRunStorage.put(checkpoint, rules, {"schema_version":999,"active_run":raw})
	checkpoint.production.runs_by_content["other"] = {"unrelated":17}
	checkpoint["development"] = {"runs_by_content":{rules.content_id:{"schema_version":1,"active_run":raw},"other":{"unrelated":18}},"foreign":true}
	wallet.rift_checkpoint = checkpoint
	check(Global.save_service.save_now(), "unknown schema and promoted shadow saved")
	var read: RiftCheckpointRead = repo.inspect()
	var model: Dictionary = RiftLaunchPresentation.build(null, read.kind, repo.history_page(0), "")
	check(read.kind == K.UNREADABLE and model.command == "retry_checkpoint" and model.abandon_command == "discard_checkpoint" and model.can_abandon, "unreadable model has explicit exit")
	check(not repo.resolve_checkpoint(read, false), "unknown schema cannot be repaired speculatively")
	wallet.rift_checkpoint.production.runs_by_content[rules.content_id].active_run.revision += 1
	check(not repo.resolve_checkpoint(read, true), "stale confirmation rejected")
	check(Global.save_service.save_now(), "changed checkpoint saved")
	read = repo.inspect()
	var snapshot: Dictionary = wallet.rift_checkpoint.duplicate(true)
	var protected: Dictionary = _protected()
	var path: String = Global.save_service._get_save_game_path() + SaveFileStore.BACKUP_SUFFIX
	if check(DiskFault.install(path), "inject discard save failure"):
		check(not repo.resolve_checkpoint(read,true) and wallet.rift_checkpoint == snapshot and _protected() == protected, "failed discard rolls back")
		check(DiskFault.remove(path), "restore discard path")
	if not check(repo.resolve_checkpoint(read,true), "explicit discard committed"):
		return
	check(repo.inspect().kind == K.EMPTY and not repo.has_checkpoint(), "no ghost checkpoint after discard")
	check(_protected() == protected and wallet.rift_checkpoint.production.runs_by_content.other.unrelated == 17 and wallet.rift_checkpoint.development.runs_by_content.other.unrelated == 18 and wallet.rift_checkpoint.development.foreign, "history assets evidence and sibling domains unchanged")
	var archived: String = wallet.rift_checkpoint[RiftRunStorage.RECOVERY][rules.content_id].last_discard.snapshot_json
	check(archived == read.token and archived == RiftRunStorage.snapshot_json({"production":{"envelope":snapshot.production.runs_by_content[rules.content_id]},"development":{"envelope":snapshot.development.runs_by_content[rules.content_id]}}), "exact rejected primary and shadow archived")
	var next: RiftRunState = repo.create()
	check(next != null and next.data.run_id != raw.run_id, "new journey gets new identity")

func _malformed_and_ui() -> void:
	var current: RiftRunState = repo.current()
	if current == null:
		return
	var checkpoint: Dictionary = wallet.rift_checkpoint.duplicate(true)
	checkpoint.development.runs_by_content = ["malformed"]
	wallet.rift_checkpoint = checkpoint
	check(Global.save_service.save_now(), "malformed shadow namespace saved")
	var read: RiftCheckpointRead = repo.inspect()
	check(read.kind == K.REPAIRABLE and repo.resolve_checkpoint(read,false) and repo.current() != null, "valid primary repaired without discarding")
	check(wallet.rift_checkpoint.development.foreign == true, "malformed map repair preserves neighboring fields")
	checkpoint = wallet.rift_checkpoint.duplicate(true)
	checkpoint.production.runs_by_content = ["malformed"]
	wallet.rift_checkpoint = checkpoint
	check(Global.save_service.save_now(), "malformed primary saved")
	read = repo.inspect()
	if not check(read.kind == K.UNREADABLE, "malformed map classified"):
		return
	# 实际战斗返回场景：此前只渲染大厅而 _lobby 仍为 false。
	var scene: PackedScene = load(RiftModeAccess.PLAY_SCENE)
	if not check(scene != null, "production play scene loads"):
		return
	var screen: Node = scene.instantiate()
	add_child(screen)
	await get_tree().process_frame
	if not check(screen._lobby and screen._view._lobby_view != null, "invalid battle return routes to real lobby"):
		screen.queue_free()
		return
	var lobby: RiftLobbyView = screen._view._lobby_view
	var protected: Dictionary = _protected()
	var incoming: bool = screen._transition.busy
	check(screen._transition.permits_local_commit(), "entry reveal admits local recovery transaction")
	print("RIFT RECOVERY entry reveal busy=",incoming)
	check(not lobby._chrome._abandon.disabled and not lobby._gesture.enabled, "actual discard button enabled; invalid picture not launchable")
	lobby._chrome._abandon.pressed.emit()
	if not check(is_instance_valid(lobby._abandon_prompt), "actual confirmation opens"):
		screen.queue_free()
		return
	lobby._abandon_prompt._discard.pressed.emit()
	await get_tree().create_timer(0.7).timeout
	check(repo.inspect().kind == K.EMPTY and screen._view._lobby_view._model.command == "create", "UI discard returns to new journey")
	var archive: Dictionary = wallet.rift_checkpoint.get(RiftRunStorage.RECOVERY,{}).get(rules.content_id,{}).get("last_discard",{})
	check(archive.get("snapshot_json","")==read.token and _protected()==protected,"UI discard archives exact rejected data and preserves assets")
	# 场景揭幕结束后发起一个真实原生过渡请求；离场阶段不得允许本地提交，失败揭幕后才恢复。
	if screen._transition.busy:
		await screen._transition.revealed
	check(screen._transition.permits_local_commit(),"revealed scene accepts local commits")
	if check(screen._transition.run(func() -> bool: return false),"native outgoing request admitted"):
		check(screen._transition.busy and not screen._transition.permits_local_commit(),"outgoing transition still blocks local commit")
		await screen._transition.revealed
		check(screen._transition.permits_local_commit() and repo.inspect().kind==K.EMPTY and _protected()==protected,"failed departure restores admission without mutation")
	screen.queue_free()
	await get_tree().process_frame

func _protected() -> Dictionary:
	return {"ledger":wallet.rift_checkpoint.get(RiftDailyRewardLedger.KEY,{}).duplicate(true),"coins":wallet.coin_value,"items":wallet.adventure_state.items.duplicate(true),"quests":wallet.adventure_state.quests.to_dict().duplicate(true),"evidence":wallet.adventure_state.integrity.challenge_evidence.duplicate(true)}

func _finish() -> void:
	print("RIFT_RECOVERY_RESULT passed=",passed," failed=",failed)
	get_tree().quit(0 if failed == 0 else 1)
