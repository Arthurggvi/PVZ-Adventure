## 战场交互视图契约。运行时持有实际构筑；正式和旧验证面板都只发出意图。
extends PanelContainer
class_name RiftBattleView

## [param uid] 选中基座。
signal base_selected(uid: String)
## [param uid]、[param slot]、[param projectile] 真实装配目标，空弹药卸下。
signal equip_requested(uid: String,slot: int,projectile: String)
## 开战与退出请求。
signal start_requested
signal exit_requested

## [param _build] 当前构筑，[param _battle_controls] 是否显示战斗控制，[param _initial_uid]、[param _initial_slot] 恢复选择。
func setup(_build: RiftBuildState,_battle_controls: bool=true,_initial_uid: String="",_initial_slot: int=0) -> void:
	pass

## 当前选择。
func selected_base() -> String:
	return ""

## [param _message] 实际反馈，[param _fighting]、[param _finished] 战场阶段。
func refresh(_message: String,_fighting: bool,_finished: bool=false) -> void:
	pass

## [param _amount] 本场待结算阳光。
func set_pending_sun(_amount: int) -> void:
	pass

## [param _victory] 已成功持久化的正式胜负；原型视图无需纹章。
func show_committed_result(_victory: bool) -> void:
	pass

## [param _detail] 已冻结敌军详情。
func set_enemy_preview(_detail: String) -> void:
	pass

## [param _port] 正式控件使用的场景内交互接口。
func bind_battle(_port: RiftBattleUiPort) -> void:
	pass

## 同步确认输入；仅释放手持，禁止重建卡列、动画或保存档案。
func deployment_accepted() -> void:
	pass

## [param _uid] 事务涉及的卡，[param _from_cell]、[param _to_cell] 为空代表卡栏，[param _accepted] 为提交结果。
func deployment_feedback(_uid: String, _from_cell: StringName, _to_cell: StringName, _accepted: bool) -> void:
	pass

## [param _uid] 对应的卡栏中心（视口坐标）；旧面板没有独立锚点。
func card_anchor(_uid: String) -> Vector2:
	return Vector2.INF

## [param _receipt] 本场已实际保存的结构化战果。正式界面等待玩家主动继续。
func show_battle_receipt(_receipt: Dictionary) -> void:
	pass
