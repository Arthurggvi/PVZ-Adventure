## 纯几何驻留接纳计算；不持有纹理、场景或另一个资源请求。
extends RefCounted

## [param goal] 最终中心，[param current] 当前真实中心，[param extent] 完整视野尺寸。
## [param indices] 返回视野的必需图块编号，[param capacity] 为普通驻留预算。
static func select(goal: Vector2,current: Vector2,extent: Vector2,indices: Callable,capacity: int) -> Dictionary:
	var source: Array[int] = indices.call(Rect2(current-extent*.5,extent))
	var next := goal
	var area := Rect2(next-extent*.5,extent)
	var required: Array[int] = indices.call(area)
	var limit: int = maxi(capacity,maxi(source.size(),required.size())) # 极端宽屏可见图块本身优先。
	if _union_count(source,required)>limit:
		# 在起点与目标间寻找能同时持有的最远候选；当前视野始终保留。
		var low := 0.0
		var high := 1.0
		for step: int in 12:
			var middle: float = (low+high)*.5
			var trial: Vector2 = current.lerp(goal,middle)
			if _union_count(source,indices.call(Rect2(trial-extent*.5,extent)))<=limit:
				low=middle
			else:
				high=middle
		next=current.lerp(goal,low)
		# 正好卡在两块的交接边缘时允许实际必需交集，避免极端窗口几何死锁。
		if next.distance_to(current)<.05:
			next=current.move_toward(goal,.25)
		area=Rect2(next-extent*.5,extent)
		required=indices.call(area)
	return {"center":next,"area":area,"required":required}

## 返回 [param source] 与 [param target] 必需原图的并集数。
static func _union_count(source: Array[int], target: Array[int]) -> int:
	var count: int = source.size()
	for index: int in target:
		if not source.has(index):
			count+=1
	return count
