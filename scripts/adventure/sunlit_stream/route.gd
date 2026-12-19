## 海图独立战场的返航落点。战场进入、阶段结算和回程交给冒险会话，这里只在目标接纳后还原原来的海图。
extends RefCounted

## 与完整关卡配置一致的战场路径，不预载战场。
const SCENE := "res://scenes/adventure/sunlit_stream_battle.tscn"
## 阴霾沿用相同的交接协议。
const FRONT := "res://scenes/adventure/haze_battle.tscn"
## 海图用稳定的目的地编号复原选择。
const Catalog := preload("res://scripts/adventure/destination_catalog.gd")

## 在 [param transition] 接纳请求后等 [param tree] 的实际交接；失败立即撤销对 [param harbor] 的一次性观察。[param port] 是本次进入的海图落点。
static func follow(tree: SceneTree, harbor: String, transition: Node, port: String = Catalog.STREAM) -> void:
	var arrival := _arrive.bind(tree,harbor,false,port) # 闭包不持有宿主节点或存档。
	tree.scene_changed.connect(arrival,CONNECT_ONE_SHOT)
	transition.transition_failed.connect(func() -> void:
		if tree.scene_changed.is_connected(arrival):
			tree.scene_changed.disconnect(arrival)
	,CONNECT_ONE_SHOT)

## [param tree] 已经完成场景交接。只给当前关卡副本指定 [param harbor]；[param returning] 允许重开后继续追踪同一来源和原先的 [param port]。
static func _arrive(tree: SceneTree, harbor: String, returning: bool, port: String) -> void:
	var host := tree.current_scene # 切场失败、编辑器预览和其它目的地均不复用本次落点。
	if not is_instance_valid(host):
		return
	var stage := AdventureStageRegistry.HAZE if port==Catalog.HAZE else AdventureStageRegistry.SUNLIT_STREAM # 校验承接的关卡。
	if host.scene_file_path==(FRONT if port==Catalog.HAZE else SCENE) and AdventureSession.active_stage_number==stage \
			and AdventureSession.owns_battle(Global.game_para) and not AdventureSession.is_stage_preview:
		AdventureSession.active_stage.return_scene = harbor
		tree.scene_changed.connect(_arrive.bind(tree,harbor,true,port),CONNECT_ONE_SHOT)
	elif returning and host.scene_file_path==harbor:
		AdventureToolbar.restore_map_navigation.call_deferred(host,port)
