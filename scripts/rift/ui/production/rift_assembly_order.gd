## 当前分类的只读顺序投影；翻页不重新枚举库存或计算排序键。
extends RefCounted
const Source = preload("res://scripts/rift/ui/production/rift_assembly_source.gd")

var ids: Array = []
var positions: Dictionary = {}
var page_size: int = 1
var _rank: Dictionary = {}
var _name: Dictionary = {}

## 仅在快照/分类变化时生成排序所需的轻量字段。
func rebuild(source: Source, kind: String, acquisition: Array, compact: bool) -> void:
	positions.clear()
	_rank.clear()
	_name.clear()
	page_size = 4 if compact else 5
	var build: RiftBuildState = source.build_state()
	var catalog: RiftAffixCatalog = build.catalog.affix_catalog
	var run: RiftRunState = source.run_state()
	for index: int in acquisition.size():
		var id: Variant = acquisition[index]
		positions[id] = index
		if kind == "book":
			var book: Dictionary = run.data.books[int(id)]
			_rank[id] = RiftRarity.tier(catalog.book_score(book.id, book.quality))
			_name[id] = str(catalog.definition_for(book.id).name)
		else:
			var record: Dictionary = build.inventory.card(str(id))
			_rank[id] = RiftRarity.tier(int(record.score))
			_name[id] = RiftCardText.display_name_for(build, record)
			if record.affixes.size() >= 4:
				page_size = 3 if compact else 4

## 同名、同稀有度时以原取得位置作为稳定次序。
func sort(mode: int) -> void:
	ids = positions.keys()
	match mode:
		0:
			ids.reverse()
		1:
			ids.sort_custom(func(a, b): return _rank[a] > _rank[b] if _rank[a] != _rank[b] else positions[a] < positions[b])
		2:
			ids.sort_custom(func(a, b): return _name[a] < _name[b] if _name[a] != _name[b] else positions[a] < positions[b])
