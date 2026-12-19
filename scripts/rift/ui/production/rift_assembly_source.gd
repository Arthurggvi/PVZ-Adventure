## 装配视图的唯一数据入口：旅程读取完整 Run，战场只读取独立构筑。
## 不缓存、复制或更改库存；基座、弹药与书籍始终从同一个已接纳来源派生。
extends RefCounted

var _snapshot: RefCounted

func _init(snapshot: RefCounted) -> void:
	assert(snapshot is RiftRunState or snapshot is RiftBuildState)
	_snapshot = snapshot

func run_state() -> RiftRunState:
	return _snapshot as RiftRunState

func build_state() -> RiftBuildState:
	var run: RiftRunState = run_state()
	return run.build if run != null else _snapshot as RiftBuildState

## [param kind] 权威类别；列表仅为展示身份，战场不暴露不存在的书籍库存。
func ids(kind: String) -> Array:
	if kind == "book":
		var run: RiftRunState = run_state()
		return range(run.data.books.size()) if run != null else []
	return build_state().inventory.ids(kind)


## 保持仍存在的基座选中身份；失效或初次打开时选择最近取得的基座。
func resolve_base(preferred: String) -> String:
	var build: RiftBuildState = build_state()
	if build.inventory.has_card(preferred, "base"):
		return preferred
	var bases: Array[String] = build.base_ids()
	return bases.back() if not bases.is_empty() else ""
