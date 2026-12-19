## 借用战场调度的短镜头。只冻结植物、子弹和敌人，直播、城市、雨和声音保持运转。
extends RefCounted

## 独立的暂停原因，不清除菜单或其它界面的暂停。
const FACTOR:=TreePauseManager.E_PauseFactor.MidnightHeart
## 临时改成始终处理的节点及原处理模式。
var modes:Dictionary={}
## 演出前各个 HUD 层的可见性。
var panels:Dictionary={}
## 当前是否拥有暂停。中途离树也必须归还。
var active:=false


## 在 [param owner] 表演时继续驱动 [param city]。只隐藏 [param battle] 的交互与掉落层。
func take(owner:Node,city:Node,battle:MainGameManager) -> void:
	if active:
		return
	active=true
	var live:Array[Node]=[owner,SoundManager.bgm_play,owner.get("boss").visual.get_node("Phase2FX")] # 只放行当前演员的灯效与音轨。
	for cloud:Node in battle.bombs.get_children(): # 这个容器也可能挂载伤害节点，只让已经播放的粒子收尾。
		if cloud is BombEffectBase:
			live.append(cloud)
	if is_instance_valid(city):
		live.append(city)
		live.append(city.get("_world"))
		live.append(city.get("_broadcast"))
	for node:Node in live: # 自由镜头结束后逐项还原，绝不改变全局时间倍率。
		if is_instance_valid(node):
			modes[node]=node.process_mode
			node.process_mode=Node.PROCESS_MODE_ALWAYS
	for path:NodePath in [^"CanvasLayerCardSlot",^"CanvasLayerDropItem",^"CanvasLayerCardSlotFront",^"CanvasLayerUI"]: # 不动前景和天气。
		var hud:=battle.get_node_or_null(path) as CanvasLayer # 一些预览可能没有玩家 UI。
		if is_instance_valid(hud):
			panels[hud]=hud.visible
			hud.hide()
	TreePauseManager.start_tree_pause(FACTOR)


## 若玩家已被其它弹窗暂停，演出也应停下。
func suspended() -> bool:
	for cause:Variant in TreePauseManager.curr_pause_factor: # 不接管其它对话框的控制权。
		if cause!=FACTOR and TreePauseManager.curr_pause_factor[cause]:
			return true
	return false


## 归还借用的节点和独立暂停状态；离树及提前结束时可多次调用。
func release() -> void:
	if not active:
		return
	active=false
	if is_instance_valid(TreePauseManager) and TreePauseManager.is_paused_for(FACTOR):
		TreePauseManager.end_tree_pause(FACTOR)
	for key:Variant in modes: # 弱生命周期允许切场先行销毁场景节点。
		if is_instance_valid(key):
			key.process_mode=modes[key]
	modes.clear()
	for key:Variant in panels: # 不打开原先隐藏的界面。
		if is_instance_valid(key):
			key.visible=panels[key]
	panels.clear()
