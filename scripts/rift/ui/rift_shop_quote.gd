## 开发界面报价绑定；只展示事务权威结果，不在界面计算费用。
extends RefCounted
class_name RiftShopQuote

## [param button] 房间按钮，[param state] 已提交快照，[param id] 动作，[param target] 当前选中卡。
static func refresh(button: Button,state: RiftRunState,id: String,target: String) -> void:
	var action: Dictionary=state.rules.actions[id]
	var cost: int=RiftRoomTransactions.quote(state,str(state.room_definition().kind),action,{"target":target},RiftRunFlow.action_scope(state,id))
	button.text="%s · %s"%[action.label,("%d 阳光"%cost if cost>=0 else "选择合法目标")]
	button.disabled=id in state.data.used_actions or cost<0 or int(state.data.sun)<cost
