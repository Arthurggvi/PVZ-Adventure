## 阶段交接只切换展示与输入；真实战斗门禁仍由runtime执行。
extends RefCounted
class_name RiftBattleHudPhase
## 冻结排程的棋盘预告层，与其他备战工具一起退场。
const EnemyForecast = preload("res://scripts/rift/ui/battle/rift_battle_enemy_forecast.gd")

## 给 [param hud] 接上真实本体查看，并在备战棋盘展示完整固定阵容。
static func bind_inspection(hud: RiftBattleHud) -> void:
	hud._pointer.tooltip=hud._tip
	hud._surface.move_child(hud._tip,-1) # 长签必须同时位于结算页的输入层之上，z_index只负责绘制顺序。
	var rows: Array[Dictionary]=hud._port.enemy_preview_rows() # 已在场和将到场的计划单位。
	if rows.is_empty():
		return
	var forecast: EnemyForecast = EnemyForecast.new() # 按导演的固定队列和实际待命状态展示。
	forecast.name = "EnemyForecast"
	hud._header._prep.add_child(forecast)
	forecast.inspected.connect(_inspect_forecast.bind(hud))
	forecast.inspection_ended.connect(hud._tip.dismiss)
	forecast.opened.connect(hud._quick.dismiss)
	forecast.setup(hud._port.game, rows, hud._tip)

## 由 [param hud] 展开 [param row] 的情报，[param anchor] 是视口中的预告卡位置。
static func _inspect_forecast(row: Dictionary, anchor: Rect2, hud: RiftBattleHud) -> void:
	# 抢先结束刚离开的本体悬停，避免旧本体的延迟收签关闭新情报。
	hud._pointer._inspection.reset(hud._pointer)
	hud._inspect(row, anchor)
## [param hud] 开战边界清空全部旧手势；灰烬由之后新的手势施放。
static func engage(hud: RiftBattleHud) -> void:
	var forecast: EnemyForecast = hud._header._prep.get_node_or_null("EnemyForecast") as EnemyForecast # 开战即结束查看并退至原入口。
	if forecast != null:
		forecast.depart()
	hud._cancel()
	hud._quick.retire()
	if hud._pointer!=null: hud._pointer.cancel_gesture()
	for ribbon: RiftBattleRibbon in [hud._header.roster,hud._header.ashes]: # 保留的灰烬栏也必须消费开战前尚未起拖的触点。
		ribbon.set_input_locked(true)
		ribbon.set_input_locked(false)
## [param base]、[param slot]、[param ammo] 原意图，[param hud] 发起者；交战不发出装备请求。
static func equip(base: String,slot: int,ammo: String,hud: RiftBattleHud) -> void:
	if not hud._fighting and not hud._finished and hud._port!=null and hud._port.can_edit_loadout():
		hud.equip_requested.emit(base,slot,ammo)
		var equipped: Array[String]=hud._build.sockets(base)
		if slot>=0 and slot<equipped.size() and equipped[slot]==ammo:
			RiftTutorialCue.complete(hud._surface,"rift_equip")
