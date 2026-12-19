## 一条原生线程请求的状态；不持有窗口、场景或档案数据。
extends RefCounted
## 引擎请求的原始路径。
var path: String
## 请求开始时的单调时间，提供每个资源独立的三秒显示门槛。
var started_msec := Time.get_ticks_msec()
## 当前原生请求对应的持久化断点 ID。
var checkpoint_id := 0
## Godot 原生线程请求状态。
var status := ResourceLoader.THREAD_LOAD_IN_PROGRESS
## 已见到的最大进度。
var progress := 0.0
## 最近一次状态推进时间。
var advanced_at_msec := Time.get_ticks_msec()
## 最近一次查询时的渲染帧，避免重复轮询。
var polled_frame := -1
## 后端身份对应的弱引用；批次销毁时不延长其生命周期。
var _owners: Dictionary[int, WeakRef] = {}
## 仍存活的观察者数量；同时剔除已销毁的后端。
var observers: int:
	get:
		for id: int in _owners.keys():
			if _owners[id].get_ref() == null:
				_owners.erase(id)
		return _owners.size()

## 登记 [param owner]，相同后端只占一个观察者名额。
func add_observer(owner: RefCounted) -> void:
	_owners[owner.get_instance_id()] = weakref(owner)

## 解除 [param owner] 的观察关系；重复撤销无副作用。
func remove_observer(owner: RefCounted) -> void:
	_owners.erase(owner.get_instance_id())
## 已失效的请求不得被新批次复用。
var quarantined := false
## Godot 确认加载成功后取得的资源。
var resource: Resource
