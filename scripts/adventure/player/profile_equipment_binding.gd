## 集中维护仅限指定玩家档案持有的装备发行编号，并协调登录时的持有记录。
extends RefCounted
class_name ProfileEquipmentBinding

## 已发行历史编号与归属，只供原存档中已持有的实例迁移。
const _OWNERS: Dictionary = {
	&"valhalla_temple_light": {
		1: "48d6de114f75ab8854007ab782ddd1a6c995a93ab82991ed89fb2ae52a767dbf",
		2: "8d2e93c09808449b19bafbedef74f45ddadede8d832ef89321883e5b08aaacac",
		3: "312237aa10b3a45d554f5c703490a0ebd2f3ba636ec42a365770e2d8ef7a5849",
		4: "d8b2df2113b03b433f879822b32bc1a28a3c6d67f87937dfb6cb629eeaf4bbb4",
	},
	&"beloved_badge": {1: "cc7cc6007bf4626f8d7aa705f397c9897f80c84517d20a5978e337ce58e43ccc"},
}

## 显式标记历史官方限定定义；未来的编号型装备也一律经证书通路授予。
static func requires_certificate(definition_id: StringName) -> bool:
	return _OWNERS.has(definition_id)

## 检查 [param definition_id] 的历史 [param edition_uid] 是否确已发给 [param profile_uid]。
static func legacy_matches(definition_id: StringName, edition_uid: int, profile_uid: String) -> bool:
	var editions: Dictionary = _OWNERS.get(definition_id, {}) # 未登记的历史编号没有兼容资格。
	return editions.has(edition_uid) and editions[edition_uid] == profile_uid

## 已核实但尚待登录补发的历史发行号；与历史归属分开维护，避免扩大自动补发范围。
const _PENDING_DELIVERIES: Dictionary = {
	&"valhalla_temple_light": [2],
}

## 仅返回当前档案明确批准补发的历史发行号；不授予新编号或签名奖励。
static func pending_historical_deliveries(profile_uid: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not SaveProfileIdentity.is_valid(profile_uid):
		return result
	for definition_id: StringName in _PENDING_DELIVERIES:
		for edition_uid: int in _PENDING_DELIVERIES[definition_id]:
			if legacy_matches(definition_id, edition_uid, profile_uid):
				result.append({"definition_id": definition_id, "edition_uid": edition_uid})
	return result
