## 指针查看状态。动作提交由Pointer负责；这里只读事实并投影浮签。
extends RefCounted
class_name RiftBattleInspection
## 当前稳定目标的身份。
var _key: String=""
## 本目标驻留起点，使用真实毫秒。
var _since: int=0
## 累积采样间隔，单位秒。
var _tick: float=0.0
## 最近内容采样时间，单位真实毫秒。
var _updated: int=0
## 离开目标的真实毫秒；0表示未离开，短暂跨缝不关闭长浮签。
var _departed: int=0
## 最近内容签名，避免相同浮签反复布局。
var _signature: String=""
## [param owner] 当前单场指针；只清除自己拥有的查看。
func reset(owner: RiftBattlePointer) -> void:
	_key=""
	_signature=""
	_departed=0
	owner.inspection_ended.emit()
## [param owner] 当前指针，[param delta] 实时采样间隔。
func step(owner: RiftBattlePointer,delta: float) -> void:
	_tick+=delta
	if _tick<0.08: return
	_tick=0.0
	if owner.get_viewport().gui_is_dragging() or owner._touch_drag or (owner.touch_session!=null and owner.touch_session.active()): return
	var now: int=Time.get_ticks_msec() # 长按使用真实时间。
	if is_instance_valid(owner.tooltip) and owner.tooltip.owns_pointer(): _departed=0; return
	if owner._down_at.is_finite():
		var point: Vector2=owner._touch_at if owner._touch_id>=0 else owner.get_global_mouse_position() # 本次接触的位置。
		if not owner._consumed and point.distance_to(owner._down_at)<=12 and now-owner._down_ms>=380:
			owner._consumed=true
			show_at(owner,point,true)
		return
	if not owner.held.is_empty() or owner._touch_id>=0: return
	var hovered: Control=owner.get_viewport().gui_get_hovered_control() # 上层工具优先拥有查看。
	if hovered!=owner and hovered!=null:
		_depart(owner,now)
		return
	var at: Vector2=owner.get_global_mouse_position() # 世界悬停点。
	var enemy: Node=owner.port.enemy_at(at) # 备战待命与开战行动始终是同一个真实敌人。
	var key: String=str(enemy.get_instance_id()) if enemy!=null else owner.port.plant_uid_at(at) # 稳定原生身份，开战不替换美术本体。
	if key.is_empty(): _depart(owner,now); return
	_departed=0
	if key!=_key:
		reset(owner)
		_key=key
		_since=now
	if key.is_empty() or now-_since<220 or now-_updated<240: return
	_updated=now
	show_at(owner,at,false)
## [param owner] 指针，[param point] 画布位置，[param held_first] 长按手持时查看该物件而非投放。
func show_at(owner: RiftBattlePointer,point: Vector2,held_first: bool) -> void:
	var data: Dictionary={} # 权威只读说明。
	if held_first and not owner.held.is_empty():
		data=RiftBattleCards.item(owner.port.build,owner.held,"ash" if bool(owner.port.build.base_definition(owner.held).get("ash",false)) else "base")
	else:
		var enemy: Node=owner.port.enemy_at(point) # 场上真实敌人在重叠时优先。
		if enemy!=null: data=owner.port.enemy_info(enemy)
		else: data=RiftBattlePlantInfo.for_uid(owner.port,owner.port.plant_uid_at(point))
	if data.is_empty():
		reset(owner)
		return
	var signature: String=str(data.get("title",""))+str(data.get("body",""))+str(hash(data.get("detail",{})))+str(point.round()) # 生命、装配和词条变化独立刷新。
	if signature==_signature: return
	_signature=signature
	owner.inspected.emit(data,Rect2(point-Vector2(12,20),Vector2(24,40)))
## [param owner] 当前指针，[param now] 单调时间；只给离开已有目标短暂过渡。
func _depart(owner: RiftBattlePointer,now: int) -> void:
	if _key.is_empty(): return
	if _departed==0: _departed=now
	elif now-_departed>=140: reset(owner)
