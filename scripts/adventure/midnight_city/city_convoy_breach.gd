## 不日城失守演出的时间轴；游戏失败已由 MainGameManager 接纳。
## 只驱动车队环境，不搬移敌人、不解冻战斗，也不自行结算或切换场景。
extends RefCounted

## 行号和实体脚点共用棋盘的几何定义，四行配置不另存一份。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")
## 完整刹车演出的实际秒数，快进倍率不压缩警报与动力中断。
const DURATION: float = 4.6

## [param battle] 是已锁定 GameOver 的当局；[param zombie] 保持在真实失守位置。
## [param environment] 实现 set_convoy_failure(progress, lane)，只接收表现进度。
## Tween 绑定战场寿命，离场即取消；返回后由基类统一执行失败返回。
static func play(battle: MainGameManager, zombie: Zombie000Base, environment: Node) -> void:
	if not is_instance_valid(battle) or not battle.is_inside_tree():
		return
	var lane: int = Deck.nearest_row(zombie.global_position.y) if is_instance_valid(zombie) else 0 # 真实失守行。
	var menu := battle.get_node_or_null(^"CanvasLayerUI/All_UI/MainGameMenuButton") as Control # 失联后不再允许点入战斗菜单。
	if menu!=null:
		menu.hide()
	if is_instance_valid(battle.coin_bank_label):
		battle.coin_bank_label.hide()
	SoundManager.play_other_SFX("losemusic")
	# 缺失可选的环境表现时也保留确定的等待与通用结算，绝不退回庭院搬移。
	if not is_instance_valid(environment) or not environment.has_method(&"set_convoy_failure"):
		await battle.get_tree().create_timer(DURATION, true, false, true).timeout
		return
	environment.call(&"set_convoy_failure", 0.0, lane)
	var timeline: Tween = battle.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true) # 暂停中的纯表现时钟。
	timeline.tween_method(Callable(environment, &"set_convoy_failure").bind(lane), 0.0, 1.0, DURATION)
	await timeline.finished
