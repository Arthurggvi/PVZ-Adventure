## 只有这条溪流在暂停离场时先收回镜头。选卡、重开和编辑器直开仍走原生菜单。
extends BattlePauseMenu

## 主流程退出仍由冒险会话结清本次挑战，镜头期间不接受第二次请求。
func return_main_menu() -> void:
	var game := Global.main_game # 信号到达时复核本次战场。
	if is_instance_valid(game) and AdventureSession.owns_battle(game.game_para) and not AdventureSession.is_stage_preview:
		game.call(&"close_stream")
	else:
		super()
