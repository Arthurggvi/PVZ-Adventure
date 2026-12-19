## 保留乔终场最后一帧的断电材质，直至离开本战场或进入新一轮。
extends Node
## 此次终爆所处的战场实例。
var game:MainGameManager
## 已停止角色采样、仍持有本炉膛材质的二阶段权限。
var lease:Node
## 同一战场节点进入新轮时释放原轮材质。
var round_id:int
## 同节点续战保持原轮数，已提交的新阶段 ID 会结束旧租约。
var phase_id:StringName
## 结算期间保持隐藏的两层战斗卡槽，保留两者各自原有的可见性。
var card_layers:Array[Dictionary]=[]

## 返回 [param battle] 实际生效的阶段 ID，原版无冒险阶段时返回空名。
static func battle_phase_id(battle:MainGameManager)->StringName:
	var phase:StagePhaseDefinition=AdventureSession.get_active_phase(battle.game_para) # 续关切换以会话当前阶段为准。
	return phase.phase_id if phase!=null else &""

## 从 [param authority] 接过 [param battle] 在 [param stage_id] 的断电状态，同时持有 [param held_cards] 的隐藏状态。
func bind(battle:MainGameManager,authority:Node,stage_id:StringName,held_cards:Array[Dictionary])->void:
	game=battle;lease=authority;round_id=game.curr_game_round
	phase_id=stage_id;card_layers=held_cards
	lease.suspend_for_death()
	lease.furnace.terminal_outage=true
	# 若结算恰好提前打断爆后余波，不能让最后采到的临时光源冻结在桥上。
	lease.lighting.publish_fields({"storm_active":0.}) # 原生炉膛与演员共用唯一发布接口。
	if is_instance_valid(lease.alarm_player):lease.alarm_player.stop();lease.alarm_player.stream=null
	for child:Node in lease.get_children(): # 收起阶段警报与旧供电路线画布。
		if child is CanvasLayer:child.hide()
	# 不再采样已死亡角色；只保留原炉膛材质租约。
	lease.body=null;lease.boss=null;lease.p=null;lease.rig.body=null
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_process(true)

## [param _delta] 为帧间隔；暂停期间也能识别换轮或续关，原阶段的奖杯与继续挑战弹窗可以一直显示。
func _process(_delta:float)->void:
	if not is_instance_valid(game) or game!=Global.main_game or game.curr_game_round!=round_id or battle_phase_id(game)!=phase_id:
		_release();queue_free()

## 离开原轮后撤销灯光接管，允许新轮按原炉膛时钟恢复。
func _release()->void:
	if is_instance_valid(lease):
		if is_instance_valid(lease.furnace):lease.furnace.terminal_outage=false
		lease.stop()
		if not lease.is_queued_for_deletion():lease.queue_free()
	lease=null
	for record:Dictionary in card_layers: # 下一轮复用原卡槽对象，恢复各层移交前的可见性。
		if is_instance_valid(record.node):record.node.visible=record.visible
	card_layers.clear()

## 重开和离场均随炉膛退出树，只清理当前实例。
func _exit_tree()->void:_release()
