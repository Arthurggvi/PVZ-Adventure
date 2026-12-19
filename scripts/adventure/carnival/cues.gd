## 本场的短段落调度。动作、画源、录音、字幕都在入拍时一起切换。回调可按真实结果续写下一拍。
extends RefCounted

## 内部台本。顺序条目只维持到当前演出结束，不为现场解说保存过时事件。
const Lines := preload("res://scripts/adventure/carnival/libretto.gd")
## 身体画格、表情号、动作和机位的轻量切点。空项保持上一拍。
class Beat:
	## 对应录音编号，空名为默剧。
	var code: StringName
	## 同一行的第几段，从零起算。
	var part := 0
	## 舞台原画。
	var pose: StringName
	## 大屏表情号，负数表示沿用。
	var face := -1
	## 入拍时的连续动作名。
	var motion: StringName
	## 转播片源；空名不切台。
	var feed: StringName
	## 摄影机镜头，仅用于不接受战斗输入的演出。
	var shot: StringName
	## 持续的秒数，零表示由对白或回调决定。
	var seconds := 0.0
	## 只在开幕和续幕使用的绝对出镜拍号。无穷大时走普通节目时长。
	var cut_at := INF
	## 入拍时发令；没有时刻意保留空调用。
	var trigger: Callable

## 正在执行的拍，空表示调度器可以读取下一项。
var current: Beat
## 余下的短句和转折点，在演出结束时清空。
var _queue: Array[Beat] = []
## 当前拍已过的演出秒数。
var time := 0.0

## 接入 [param code] 的所有台词段。[param cuts] 每段依次给出姿势、表情、动作、机位，未写的留在前一原画。
## [param feed] 与 [param trigger] 只在此台词第一拍执行，指定片源、入拍动作。
func say(code: StringName, cuts: Array, feed: StringName = &"", trigger: Callable = Callable()) -> void:
	for i: int in Lines.LINES[code].size(): # 桌面表格的分句顺序即录音切点。
		var item := Beat.new() # 同段下的多个表演画格可各自调速。
		item.code = code
		item.part = i
		if i==0:
			item.feed = feed
			item.trigger = trigger
		if i<cuts.size():
			var cut: Array = cuts[i] # 每段只需给有变化的指令。
			if cut.size()>0:
				item.pose = cut[0]
			if cut.size()>1:
				item.face = cut[1]
			if cut.size()>2:
				item.motion = cut[2]
			if cut.size()>3:
				item.shot = cut[3]
		_queue.append(item)

## 插入 [param seconds] 秒无对白的停帧或动作。[param pose]、[param face]、[param motion] 控制实景表演。
## [param feed]、[param shot] 改变画源与摄影机，[param trigger] 在入拍时响起。
func hold(seconds: float, pose: StringName = &"", face: int = -1, motion: StringName = &"",
		feed: StringName = &"", shot: StringName = &"", trigger: Callable = Callable()) -> void:
	var item := Beat.new() # 冷场的长度不受音节预估影响。
	item.seconds = seconds
	item.pose = pose
	item.face = face
	item.motion = motion
	item.feed = feed
	item.shot = shot
	item.trigger = trigger
	_queue.append(item)

## 结算或改景时插入零时长 [param callback]，下一拍上屏前执行。
func then(callback: Callable) -> void:
	hold(0.0,&"",-1,&"",&"",&"",callback)

## [param stops] 按顺序提供每段的最后一拍，不含瞬时机关。只对已经写好的节目排练。
## 相邻段使用同一条音乐的绝对时标，机器掉帧不会把本帧余数积累到下一个切口。
func arrange(stops: Array[float]) -> void:
	var i := 0 # 无声的落幕和持麦也占一段。
	for item: Beat in _queue: # 零长回调不占拍。
		if item.seconds<=0 and item.code.is_empty():
			continue
		if i>=stops.size():
			break
		item.cut_at = stops[i]
		i += 1

## 单次只交付一拍；入拍回调可以接着写入后续片段。
func take() -> Beat:
	time = 0.0
	current = _queue.pop_front() if not _queue.is_empty() else null
	return current

## 低优先级演出被结算抢占时销毁待执行的全部落点和声音回调。
func clear() -> void:
	_queue.clear()
	current = null
	time = 0.0
