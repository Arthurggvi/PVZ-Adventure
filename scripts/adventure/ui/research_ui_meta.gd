## 研究所页签的显示元数据。
extends RefCounted

## 角色技能页使用独立业务服务，但仍在同一个研究所窗口。
const CHARACTER_MODE: String = "character"
## 页签按现有植物操作后接角色养成排列。
const MODES := ["craft", "upgrade", "promotion", CHARACTER_MODE]
## 页签与操作反馈复用对应的玩家可见名称。
const TITLES := {"craft": "合成", "upgrade": "强化", "promotion": "转职", CHARACTER_MODE: "角色养成"}

## 返回 [param mode] 的显示名称，未登记模式返回空字符串。
static func title(mode: String) -> String:
	return str(TITLES.get(mode, ""))
