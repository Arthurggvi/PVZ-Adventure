## 家园扩建的价格、工期和存档状态，只定义纯数据。
extends RefCounted
class_name HomeExpansion

## 每个扩建区域一次支付的金币数量。
const COST := 200_000
## 需要的逻辑时间，单位为秒，离线时间也由统一时钟累计。
const DURATION := 86_400
## 五个独立扩建区域。客厅天然开放。
const AREAS: Array[StringName] = [&"living_wing", &"kitchen_dining", &"bedroom", &"bathroom", &"attic"]

## [param area] 是否在已验证的 [param snapshot] 中开放。客厅是固定起始房间。
static func is_open(snapshot: Dictionary, area: StringName) -> bool:
	return area == HomeStarterLayout.LIVING_ID or String(area) in snapshot.get("unlocked", [])

## 空的 [param construction] 没有截止时间，其余返回逻辑 UTC 秒。
static func deadline(construction: Dictionary) -> int:
	return int(construction.started_at) + DURATION if not construction.is_empty() else 0
