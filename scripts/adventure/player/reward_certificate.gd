## 官方授予协议 v1：规范载荷、离线验签与可独立保存的证书包。
extends RefCounted

## 编码域和固定字段顺序属于公开协议，更新须使用新版本。
const DOMAIN: String = "PVZA-REWARD-v1"
## 两个整数使用大端 u32；字符串使用大端 u32 字节长度和 UTF-8。
const FIELDS: Array[String] = ["certificate_schema", "certificate_id", "key_id", "profile_uid",
	"reward_definition_id", "edition_uid", "grant_basis", "ruleset_id", "ruleset_digest",
	"challenge_id", "evidence_digest", "issued_at_utc", "claim_scope"]
## 申请类别与可签发的声明一一对应。
const SCOPES: Dictionary = {"manual": "developer_award", "historical": "historical_grant",
	"challenge_review": "reviewed_challenge_result"}
## RSA-3072 签名的原始长度（字节）。
const SIGNATURE_BYTES: int = 384
## 规范证书包及审核声明输入上限（字节）。
const MAX_BYTES: int = 4096
## 公钥目录不接受奖励包或存档注入。
const Trust := preload("res://scripts/adventure/player/reward_trust.gd")

## 返回 [param raw] 的独立规范载荷；字段、类型或声明组合不符合协议时返回空。
static func payload(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != FIELDS.size():
		return {}
	var fields: Dictionary = {} # 先按协议转换 JSON 精确整数，拒绝其余隐式转换。
	for name: String in FIELDS: # 只接受固定字段，拒绝缺项与替代字段。
		var value: Variant = raw.get(name) # null 不是任何有效字段的表示。
		if name in ["certificate_schema", "edition_uid"]:
			if not PlantCardInstance.is_positive_integer(value) or value > 2147483647:
				return {}
			fields[name] = int(value)
		else:
			if not value is String or value.length() > 128:
				return {}
			fields[name] = value
	if (fields.certificate_schema != 1 or not _hex(fields.certificate_id, 32)
			or not SaveProfileIdentity.is_valid(fields.profile_uid) or not _token(fields.key_id)
			or not _token(fields.reward_definition_id) or not _hex(fields.evidence_digest, 64)
			or not SCOPES.has(fields.grant_basis) or fields.claim_scope != SCOPES[fields.grant_basis]):
		return {}
	if fields.grant_basis == "challenge_review":
		if not _token(fields.challenge_id) or not _token(fields.ruleset_id) or not _hex(fields.ruleset_digest, 64):
			return {}
	elif fields.challenge_id != "" or fields.ruleset_id != "" or fields.ruleset_digest != "":
		return {}
	var stamp: String = fields.issued_at_utc # 签发方提供 UTC 秒，不访问玩家设备时钟。
	if stamp.length() != 20 or not stamp.ends_with("Z") or stamp.substr(10, 1) != "T":
		return {}
	var seconds: int = Time.get_unix_time_from_datetime_string(stamp.left(19)) # 往返拒绝非法日期或别名。
	if seconds < 0 or Time.get_datetime_string_from_unix_time(seconds) + "Z" != stamp:
		return {}
	return fields

## 对 [param raw] 的固定类型字节计算 SHA-256；无效输入返回空。
static func digest(raw: Dictionary) -> PackedByteArray:
	var fields: Dictionary = payload(raw) # 此入口也供离线签发使用。
	if fields.is_empty():
		return PackedByteArray()
	var stream := StreamPeerBuffer.new() # 只写固定字节序，不使用 Variant 引擎编码。
	stream.big_endian = true
	stream.put_data(DOMAIN.to_ascii_buffer())
	stream.put_u8(0)
	for name: String in FIELDS: # 字段类型由固定位置决定。
		if name in ["certificate_schema", "edition_uid"]:
			stream.put_u32(fields[name])
		else:
			var bytes: PackedByteArray = String(fields[name]).to_utf8_buffer() # 长度以字节计。
			stream.put_u32(bytes.size())
			stream.put_data(bytes)
	var hash := HashingContext.new() # Crypto.sign/verify 接收已经计算的摘要。
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(stream.data_array) != OK:
		return PackedByteArray()
	return hash.finish()

## 把 [param raw] 的签名包规范化；限制签名字节和 base64 拼写，尚未证明可信。
static func envelope(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("signature") is String:
		return {}
	var fields: Dictionary = payload(raw.get("payload")) # 固定内层字段。
	var signature: String = raw.signature # 384 字节的标准 base64 恰好 512 个字符。
	if fields.is_empty() or signature.length() != 512:
		return {}
	var bytes: PackedByteArray = Marshalls.base64_to_raw(signature) # 拒绝别名、截断和非标准编码。
	if bytes.size() != SIGNATURE_BYTES or Marshalls.raw_to_base64(bytes) != signature:
		return {}
	return {"payload": fields, "signature": signature}

## 从 [param wire] 恢复唯一格式的紧凑 JSON 包；逐字节回比同时拒绝重复键、浮点整数及尾随内容。
static func decode(wire: String) -> Dictionary:
	if wire.is_empty() or wire.length() > MAX_BYTES:
		return {}
	var package: Dictionary = envelope(JSON.parse_string(wire)) # 只接受协议限定的 ASCII 字符。
	return package if not package.is_empty() and JSON.stringify(package) == wire else {}

## 验证 [param raw] 及其签发目录；成功返回签发声明，档案与实例归属由调用者另行匹配。
static func verified(raw: Dictionary) -> Dictionary:
	var package: Dictionary = envelope(raw) # 缺失、撤回和未知版本都没有授予能力。
	if package.is_empty() or package.payload.certificate_id in Trust.REVOKED_IDS:
		return {}
	var key: CryptoKey = Trust.public_key(package.payload.key_id) # 仅使用客户端当前发行目录。
	if key == null:
		return {}
	var item: EquipmentDefinition = EquipmentCatalog.definition(package.payload.reward_definition_id) # 验证发行编号已列入内容。
	if item == null or not item.edition_inscriptions.has(int(package.payload.edition_uid)):
		return {}
	var hash: PackedByteArray = digest(package.payload) # 签发与验签共享同一二进制编码。
	if hash.size() != 32 or not Crypto.new().verify(HashingContext.HASH_SHA256, hash,
			Marshalls.base64_to_raw(package.signature), key):
		return {}
	return package.payload

## 检查 [param value] 是 [param size] 个规范小写十六进制字符。
static func _hex(value: String, size: int) -> bool:
	if value.length() != size:
		return false
	for character: String in value: # 大小写或分隔符都不能产生另一个合法拼写。
		if character not in "0123456789abcdef":
			return false
	return true

## 检查 [param value] 是 1–64 字符 ASCII 标识符，排除空白、路径与控制字符。
static func _token(value: String) -> bool:
	if value.is_empty() or value.length() > 64:
		return false
	for character: String in value: # 限定公开标识的字符集。
		if character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.":
			return false
	return true
