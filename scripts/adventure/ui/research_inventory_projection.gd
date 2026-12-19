## 研究窗口拥有的只读库存投影。权威数据仍由 AdventureInventoryService 提供。
extends RefCounted

var _state: AdventureState
var _revision := -1
var _cards: Array[Dictionary] = []

## 合成配方上限固定，直接读取实时道具；强化和转职共用同一份卡片快照。
func primary(service: AdventureResearchService, mode: String) -> Array[Dictionary]:
	if mode == "craft":
		return service.options(mode)
	if _state != service.state or _revision != service.state.card_revision:
		_state = service.state
		_revision = _state.card_revision
		_cards = service.inventory.list_cards()
	return _cards

func invalidate() -> void:
	_state = null
	_revision = -1
	_cards = []
