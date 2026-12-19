## 本战场唯一运行时图集工作队列与额度账本，不持有已交付纹理的强引用。
## 按真实 ImageTexture 身份计费，而非按出生次数或缓存键重复计费。
extends RefCounted

## 串行构建；同一任务或同一外观键不可重复登记。
var _jobs: Array[Dictionary] = []
## 实际 GPU 纹理 ID -> 弱引用与 RGBA8 字节。外部切片存活时费用不会归还。
var _resident: Dictionary[int, Dictionary] = {}
## 完成上传或取消任务时交付给弱账本的字节总额。
var _resident_bytes: int = 0
## 默认额度由调用方设置，零表示禁止新合图。
var _budget: int = 0

func _init(budget: int) -> void:
	_budget = maxi(0, budget)

## 调整额度不破坏已经交付的图；下一次尚未上传的工作必须重新接受预算。
func set_budget(budget: int) -> void:
	_budget = maxi(0, budget)

## [param key] 为实际角色场景及等阶身份，[param atlas] 为尚未交付的工作。
func enqueue(key: String, atlas: ZombieSpriteAtlas) -> bool:
	if key.is_empty() or atlas == null or atlas.textures.is_empty():
		return false
	for job: Dictionary in _jobs:
		if job.key == key or job.atlas == atlas:
			return false
	_jobs.append({"key": key, "atlas": atlas})
	return true

## 只在准备/统计/回收边界检查弱引用，不在每个僵尸每帧扫描。
func _reap() -> void:
	for identity: int in _resident.keys():
		var receipt: Dictionary = _resident[identity]
		if receipt.ref.get_ref() == null:
			_resident_bytes -= int(receipt.bytes)
			_resident.erase(identity)

## 队头是唯一可能持有工作图或已上传但未完成绑定的任务。
func _inflight_bytes() -> int:
	if _jobs.is_empty():
		return 0
	var atlas: ZombieSpriteAtlas = _jobs[0].atlas
	return atlas.bytes

## 预留额度也计入准入判断；实际装配仍在推进时复核。
func can_pack() -> bool:
	_reap()
	return _resident_bytes + _inflight_bytes() < _budget

## 是否有尚未结束的图集工作。
func has_work() -> bool:
	return not _jobs.is_empty()

## [param deadline] 为既有 ZombieUpdateScheduler 的本帧实际时间上界。
func advance(deadline: int) -> void:
	_reap()
	while not _jobs.is_empty() and Time.get_ticks_usec() < deadline:
		var atlas: ZombieSpriteAtlas = _jobs[0].atlas
		if atlas.advance(maxi(0, _budget - _resident_bytes)):
			_finish(atlas)
			_jobs.pop_front()
			_reap()

## [param atlas] 的真实上传纹理按身份只登记一次。释放工作不影响已交付的切片。
func _finish(atlas: ZombieSpriteAtlas) -> void:
	var texture: ImageTexture = atlas.uploaded_texture()
	if texture != null:
		var identity: int = texture.get_instance_id()
		if not _resident.has(identity):
			_resident[identity] = {"ref": weakref(texture), "bytes": atlas.bytes}
			_resident_bytes += atlas.bytes
	atlas.release_work()

## [param key] 是经 Manager 核准退役的完整外观键。
## 未上传时丢弃像素暂存；已经部分绑定时保留切片原样、将真实纹理费用移交弱账本。
func retire(key: String) -> void:
	for index: int in range(_jobs.size() - 1, -1, -1):
		if _jobs[index].key == key:
			_finish(_jobs[index].atlas)
			_jobs.remove_at(index)
	_reap()

## 仅供边界诊断及测试；区分待上传预留、在途上传与已交付纹理。
func usage() -> Dictionary:
	_reap()
	var in_flight: int = _inflight_bytes()
	var uploading: int = 0
	if not _jobs.is_empty() and _jobs[0].atlas.uploaded_texture() != null:
		uploading = in_flight
	return {"pending": _jobs.size(), "resident_bytes": _resident_bytes + uploading,
		"reserved_bytes": in_flight - uploading, "budget_bytes": _budget,
		"charged_bytes": _resident_bytes + in_flight}

## 退出只归还本场工作；其他对象的切片、源图和纹理由其真实所有权决定寿命。
func dispose() -> void:
	for job: Dictionary in _jobs:
		job.atlas.release_work()
	_jobs.clear()
	_resident.clear()
	_resident_bytes = 0

## 已离线完成的图集仍消耗同一战场实际纹理额度；等待中的队头预留也参与计算。
func can_accept_baked(cost: int) -> bool:
	_reap()
	return cost > 0 and cost <= _budget - _resident_bytes - _inflight_bytes()

## [param texture] 为已加载的同尺寸 RGBA8 离线纹理。按真实身份计费，不保留额外强引用。
func accept_baked(texture: ImageTexture, cost: int) -> bool:
	if texture == null or cost != texture.get_width() * texture.get_height() * 4:
		return false
	var identity: int = texture.get_instance_id()
	_reap()
	if _resident.has(identity):
		return int(_resident[identity].bytes) == cost
	if not can_accept_baked(cost):
		return false
	_resident[identity] = {"ref":weakref(texture),"bytes":cost}
	_resident_bytes += cost
	return true
