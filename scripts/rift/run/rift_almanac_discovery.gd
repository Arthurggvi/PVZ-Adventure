## 乱流图鉴的永久发现记录。只接受已取得的卡、附魔和已签试炼。
extends RefCounted

## 主档乱流子域的图鉴版本，独立于当局检查点和结算历史。
const SAVE_KEY: String = "almanac_v1"

## [param kind] 是条目类别，[param id] 是玩法定义身份，返回稳定的档案键。
static func entry_key(kind: String, id: String) -> String:
	return "%s:%s" % [kind, id]

## [param state] 已验证的旅程快照，返回本局可证实的发现。开发局不写正式图鉴。
static func from_run(state: RiftRunState) -> Dictionary:
	var known: Dictionary = {} # 仅保存去重后的条目身份。
	if state == null or state.rules.development_only:
		return known
	for kind: String in ["base", "projectile"]: # 两类卡共享实例账本。
		for uid: String in state.build.inventory.ids(kind): # 只枚举玩家持有的实例。
			var card: Dictionary = state.build.inventory.card(uid) # 读取定义及实际附魔。
			known[entry_key(kind, str(card.definition))] = true
			for affix: Dictionary in card.affixes: # 已装到卡上的词条也算发现。
				known[entry_key("affix", str(affix.id))] = true
	for book: Dictionary in state.data.books: # 获得附魔书即可查看对应效果。
		known[entry_key("affix", str(book.id))] = true
	for trial: Dictionary in state.data.get("trials", []): # 候选与预览不在签署记录中。
		known[entry_key("trial", str(trial.id))] = true
	return known

## [param checkpoint] 主档乱流子域，[param state] 当前快照。兼容缺少记录的旧档，查看时不写盘。
static func read(checkpoint: Dictionary, state: RiftRunState) -> Dictionary:
	var saved: Variant = checkpoint.get(SAVE_KEY, {}) # 忽略不可读的图鉴字段，其他玩法仍可用。
	var known: Dictionary = saved.duplicate() if saved is Dictionary else {} # 禁止泄露可写的档案容器。
	known.merge(from_run(state), true)
	return known

## [param checkpoint] 待提交的主档副本，[param state] 新快照，[param previous] 操作前已拥有的内容。
## 和发卡、销毁、结算共用同一次保存；失败由仓库丢弃候选。
static func record(checkpoint: Dictionary, state: RiftRunState, previous: Dictionary) -> void:
	if state.rules.development_only or not checkpoint.get(SAVE_KEY, {}) is Dictionary:
		return
	var known: Dictionary = read(checkpoint, state) # 新获得内容以本次有效快照为准。
	known.merge(previous, true) # 保留旧档第一次操作就消耗掉的卡或书。
	if not known.is_empty():
		checkpoint[SAVE_KEY] = known
