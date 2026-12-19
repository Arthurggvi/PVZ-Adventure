## 隔离档案：验证指定历史编号的登录补发、持久化和资格边界。
extends Node

const Admission := preload("res://scripts/persistence/profile_admission.gd")
const Snapshot := preload("res://scripts/persistence/profile_snapshot.gd")
const Writer := preload("res://scripts/persistence/profile_writer.gd")
const TARGET := "8d2e93c09808449b19bafbedef74f45ddadede8d832ef89321883e5b08aaacac"
const OTHER := "312237aa10b3a45d554f5c703490a0ebd2f3ba636ec42a365770e2d8ef7a5849"
const BADGE := &"valhalla_temple_light"

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	assert(OS.get_user_data_dir().contains("historical-reward-test"))
	Global.save_service.stop_autosave()
	var path := "user://historical_delivery.json"
	var source := AdventureState.new_for_legacy(TARGET)
	var equipment: PlayerEquipmentState = source.equipment
	equipment.profile_uid = TARGET
	var service := PlayerEquipmentService.new(equipment)
	var ordinary: String = service.grant(&"adventurer_badge")
	assert(not ordinary.is_empty() and service.equip(ordinary))
	assert(service.grant(BADGE).is_empty())
	var data: Dictionary = {"profile_uid": TARGET, "version": Snapshot.VERSION, "coin_value": 12345,
		"curr_all_level_state_data": {}, "adventure": source.save_snapshot()}
	var meta: Dictionary = Snapshot.Meta.next({"digest": "", "meta": {}}, SaveProfileIdentity.create_uid(), "new")
	assert(not meta.is_empty())
	data[Snapshot.Meta.FIELD] = meta
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null and file.store_string(JSON.stringify(data)))
	file.close()
	var loaded: Dictionary = Admission.load_profile(path, Writer.new())
	assert(loaded.status == "OK", "first login must commit the missing award")
	var state: PlayerEquipmentState = loaded.decoded.adventure.equipment
	var uid: String = state.edition_uids.find_key(2)
	assert(not uid.is_empty() and state.owned[uid] == str(BADGE))
	assert(state.authorization.status(state, uid) == "legacy_grant")
	assert(state.is_usable(uid, 0) and state.equipped.get("badge") == ordinary)
	var persisted: Dictionary = Snapshot.read(path)
	assert(persisted.ok and persisted.adventure.equipment.to_dict() == state.to_dict())
	assert(persisted.data.coin_value == 12345)
	var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var second: Dictionary = Admission.load_profile(path, loaded.writer)
	assert(second.status == "OK")
	assert(second.decoded.adventure.equipment.to_dict() == state.to_dict())
	assert(FileAccess.get_file_as_bytes(path) == before, "repeat login must not allocate or commit another award")

	# Other profiles and historical numbers are not automatically granted.
	var other := PlayerEquipmentState.new()
	other.profile_uid = OTHER
	assert(not PlayerEquipmentService.new(other).reconcile_bound_items())
	assert(other.owned.is_empty())
	other.profile_uid = ""
	assert(not PlayerEquipmentService.new(other).reconcile_bound_items())

	# Existing exact-number unsigned records may recover eligibility without allocating again.
	var existing := PlayerEquipmentState.new()
	existing.profile_uid = TARGET
	existing.owned["EQ000001"] = str(BADGE)
	existing.edition_uids["EQ000001"] = 2
	existing.next_id = 2
	assert(PlayerEquipmentService.new(existing).reconcile_bound_items())
	assert(existing.owned.size() == 1 and existing.next_id == 2 and existing.can_use_reward("EQ000001"))
	# A broken, revoked, or unverified signed claim cannot fall back to legacy.
	existing.authorization.legacy.clear()
	existing.authorization.certificates["EQ000001"] = ""
	assert(not PlayerEquipmentService.new(existing).reconcile_bound_items())
	assert(not existing.can_use_reward("EQ000001") and existing.authorization.legacy.is_empty())

	# Copied equipment under a different identity is not authorized.
	state.profile_uid = OTHER
	state.refresh_reward_authorization()
	assert(not state.can_use_reward(uid))
	print("HISTORICAL_REWARD_DELIVERY_PASS")
	get_tree().quit(0)
