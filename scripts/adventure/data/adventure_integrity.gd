## 档案抽样根、近期强化回执、辅助来源与本地挑战材料；只管理可持久化值。
extends RefCounted

## 档案显式声明抽样协议，规则或平衡版本不重置根和序号。
const Roll = preload("res://scripts/adventure/research/enhancement_protocol.gd")
## 强化回执的字段验证及幂等索引上限。
const Receipt = preload("res://scripts/adventure/research/enhancement_receipt.gd")
## 校验可选材料的纯值封装，不依赖场景与全局服务。
const Summary = preload("res://scripts/adventure/challenges/challenge_summary_codec.gd")
## 挑战证据受条数与每条字节数双重限制。
const CHALLENGE_LIMIT := 32
## 辅助来源按代码去重，达到上限仍保留已有辅助事实。
const REASON_LIMIT := 32
## 固定抽样根，整个档案血缘复用；仅新档生成随机字节。
var rng_root: String
## 区分全新档案和无法追溯此前尝试次数的旧档。
var lineage_origin: String
## 近期成功提交的强化收据，按照事务顺序更新。
var enhancement_receipts: Array[Dictionary] = []
## 当前档案已实际触发的辅助原因；不从缺失记录推断清白。
var assistance_reasons: Array[String] = []
## 仅保留近期、短小的标量挑战材料；不含战斗回放。
var challenge_evidence: Array[Dictionary] = []

## 注入 [param root] 及其 [param origin]，初始化过程中不读取时钟或存档。
func _init(root: String, origin: String) -> void:
	rng_root = root
	lineage_origin = origin

## 根据旧档稳定身份 [param profile_uid] 派生迁移根，与文件名称、导入时间无关。
static func legacy_root(profile_uid: String) -> String:
	return ("PVZA-LEGACY-ROOT-v1:" + profile_uid).sha256_text()

## [param reason] 为调用点的稳定来源代码；重复调用不会增加存档体积。
func mark_assisted(reason: String) -> void:
	if _valid_reason(reason) and reason not in assistance_reasons and assistance_reasons.size() < REASON_LIMIT:
		assistance_reasons.append(reason)

## 保存独立的 [param entry]；超出容量时淘汰最旧材料，非法输入不会挤走既有证据。
func record_challenge(entry: Dictionary) -> void:
	var record: Dictionary = Summary.verified(entry) # 验证结构、自摘要和数字表示后独立存储。
	if record.is_empty():
		return
	challenge_evidence.append(record)
	if challenge_evidence.size() > CHALLENGE_LIMIT:
		challenge_evidence.pop_front()

## 将 [param receipt] 纳入最近事务窗口；调用者在同步保存失败时恢复整个旧窗口。
func record_enhancement(receipt: Dictionary) -> void:
	enhancement_receipts.append(receipt.duplicate(true))
	if enhancement_receipts.size() > Receipt.LIMIT:
		enhancement_receipts.pop_front()

## 依据 [param profile_uid] 及 [param operation_id] 返回当前档已保存的收据；未命中返回空字典。
func find_receipt(profile_uid: String, operation_id: String) -> Dictionary:
	for receipt: Dictionary in enhancement_receipts: # 窗口固定，不扫描完整强化历史。
		if receipt.profile_uid == profile_uid and receipt.operation_id == operation_id:
			return receipt.duplicate(true)
	return {}

## 复制后台校验与写盘使用的纯值，其中嵌套的耗材明细也独立于运行态。
func snapshot() -> Dictionary:
	return {"version": 1, "roll_protocol": Roll.ROLL_DOMAIN, "rng_root": rng_root, "lineage_origin": lineage_origin,
		"enhancement_receipts": enhancement_receipts.duplicate(true),
		"assistance_reasons": assistance_reasons.duplicate(), "challenge_evidence": challenge_evidence.duplicate(true)}

## 读取已被 [method valid] 核验的 [param data]，保留原始根、顺序与来源。
func restore(data: Dictionary) -> void:
	enhancement_receipts.assign(data.enhancement_receipts.duplicate(true))
	assistance_reasons.assign(data.assistance_reasons)
	challenge_evidence.clear()
	var evidence: Variant = data.get("challenge_evidence") # 缺失、错误类型或个别记录损坏均不影响资产和抽样根。
	if evidence is Array:
		for index: int in range(maxi(0, evidence.size() - CHALLENGE_LIMIT), evidence.size()): # 仅检查窗口的最后若干条。
			if evidence[index] is Dictionary:
				record_challenge(evidence[index])

## 核对 [param data] 的版本、根、所有收据与集合边界；重复操作编号视为损坏。
static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 6 + int(data.has("challenge_evidence")) or data.get("version") != 1 or data.get("roll_protocol") != Roll.ROLL_DOMAIN \
			or not SaveProfileIdentity.is_valid(data.get("rng_root")) or data.get("lineage_origin") not in ["new", "legacy"]:
		return false
	var receipts: Variant = data.get("enhancement_receipts") # 固定上限的幂等窗口。
	var reasons: Variant = data.get("assistance_reasons") # 辅助代码具有集合语义。
	if not receipts is Array or receipts.size() > Receipt.LIMIT or not reasons is Array or reasons.size() > REASON_LIMIT:
		return false
	var seen := {} # 档案内操作编号和辅助代码分别去重。
	for receipt: Variant in receipts: # 先检查结构再读取键。
		if not Receipt.valid(receipt) or seen.has(receipt.operation_id):
			return false
		seen[receipt.operation_id] = true
	seen.clear()
	for reason: Variant in reasons: # 未知的规范代码也保留，兼容新增辅助来源。
		if not _valid_reason(reason) or seen.has(reason):
			return false
		seen[reason] = true
	return true

## [param value] 只接受短小 ASCII 代码，允许命名空间分隔符。
static func _valid_reason(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 64:
		return false
	for letter: String in value: # 限制自由文本和任意控制符。
		if letter not in "abcdefghijklmnopqrstuvwxyz0123456789_.:-":
			return false
	return true
