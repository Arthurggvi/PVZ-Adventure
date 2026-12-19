## 强化抽样与请求摘要的纯值协议。算法版本随档案保存，预览不调用抽样。
extends RefCounted

## 首版抽样域；即使调整成功率表也保持不变。
const ROLL_DOMAIN := "PVZA-ENHANCE-v1"
## 冻结报价及耗材计费语义的版本。
const RULES_VERSION := 1
## 52 位有效整数的除数，可精确表示为双精度浮点数。
const SAMPLE_COUNT := 4503599627370496.0

## 对 [param fields] 依次使用十进制 UTF-8 字节长度、冒号和原文，再计算 SHA-256。
static func digest(fields: Array) -> String:
	var message := "" # 长度前缀使不同字段边界无法编码成同一文本。
	for field: String in fields: # 调用方提供规范化后的文本字段。
		message += str(field.to_utf8_buffer().size()) + ":" + field
	return message.sha256_text()

## 按 [param root]、[param profile_uid]、[param card_uid] 和本次 [param seq] 抽样。
## [param probability] 只参与阈值比较。首 13 个十六进制字符按大端解释；计数从零开始。
static func succeeds(root: String, profile_uid: String, card_uid: String, seq: int, probability: float) -> bool:
	if probability <= 0.0:
		return false
	if probability >= 1.0:
		return true
	var hash_text := digest([ROLL_DOMAIN, root, profile_uid, card_uid, str(seq)]) # 每卡当前次唯一抽样。
	var sample: int = hash_text.left(13).hex_to_int() # 不涉及符号扩展或 64 位整数溢出。
	return float(sample) / SAMPLE_COUNT < probability

## 将 [param value] 的二进制浮点值编码成 8 字节十六进制，摘要不依赖十进制显示精度。
static func probability_key(value: float) -> String:
	var encoded := PackedByteArray() # Godot 的双精度缓冲编码采用小端序。
	encoded.resize(8)
	encoded.encode_double(0, value)
	return encoded.hex_encode()
