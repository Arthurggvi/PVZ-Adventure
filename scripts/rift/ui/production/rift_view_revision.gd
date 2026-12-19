## 已提交 Run 的视图接纳协议；不保存第二份业务状态。
extends RefCounted

## [param replace_run] 仅显式导航可换局；保留原页面时禁止跨局。
static func accepts(current: RiftRunState, incoming: RiftRunState, replace_run: bool=false) -> bool:
	if current == incoming:
		return true
	if current == null or incoming == null:
		return replace_run
	if current.data.run_id != incoming.data.run_id:
		return replace_run
	if current.data.content_id != incoming.data.content_id:
		return false
	var old_revision: int = int(current.data.revision)
	var new_revision: int = int(incoming.data.revision)
	if new_revision != old_revision:
		return new_revision > old_revision
	# 只在不同对象且同修订时比对完整内容；正常递增提交为 O(1)。
	return current.to_dict() == incoming.to_dict()


## 语义相等（包含完整快照）才允许保留现有展示；同房间并不代表同修订。
static func same(current: RiftRunState,incoming: RiftRunState) -> bool:
	if current==incoming: return true
	return current!=null and incoming!=null and int(current.data.revision)==int(incoming.data.revision) and accepts(current,incoming)

## [param current] 已完成结算的旧局，[param incoming] 仓库显式重开后新建的初始快照。
## 只有重开导航可使用此协议；普通事务不能借较新的修订跨局。
static func restarts(current: RiftRunState,incoming: RiftRunState) -> bool:
	return current!=null and incoming!=null and current.data.phase==RiftRunState.FINISHED \
		and incoming.data.phase!=RiftRunState.FINISHED and current.data.content_id==incoming.data.content_id \
		and current.data.run_id!=incoming.data.run_id and int(incoming.data.revision)==0

## 成功事务的展示必须消费严格递增的同局修订；重读和失败反馈走 reconcile。
static func advances(current: RiftRunState,incoming: RiftRunState) -> bool:
	return current!=null and incoming!=null and int(incoming.data.revision)>int(current.data.revision) and accepts(current,incoming)
