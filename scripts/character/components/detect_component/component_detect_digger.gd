## 矿工专用接触检测：地下只啃尚未成熟的土豆雷，出土后复用普通僵尸索敌。
extends DetectComponent

## [param areas] 是原生攻击区域当前重叠快照；地下绕开保护层、屏障、脑子及普通植物。
func judge_enemy_in_areas(areas: Array[Area2D]) -> bool:
	if owner is Character000Base and not owner.phase_allows_aim():
		enemy_can_be_attacked = null
		return false
	var miner := owner as Zombie018Digger # 本检测器只安装在矿工场景。
	if not miner.is_mining():
		return super(areas)
	for area: Area2D in areas: # 同行真实土豆雷的接触区域。
		if not is_instance_valid(area):
			continue
		var mine := area.owner as Plant005PotatoMine # 不经普通同格保护层重定向。
		if not is_instance_valid(mine) or mine.is_death or mine.is_queued_for_deletion() \
				or mine.lane != miner.lane or mine.is_cold_frozen():
			continue
		if mine.is_armed_for_digger():
			continue
		var callback: Callable = _on_mine_armed.bind(mine) # 当前雷成熟时立即释放旧啃食引用。
		if not mine.signal_potato_armed.is_connected(callback):
			mine.signal_potato_armed.connect(callback, CONNECT_ONE_SHOT)
		enemy_can_be_attacked = mine
		signal_can_attack.emit()
		return true
	enemy_can_be_attacked = null
	signal_not_can_attack.emit()
	return false

## [param mine] 刚完成出土，必须先撤销地下啃食，再由土豆雷的原生检测引爆。
func _on_mine_armed(mine: Plant005PotatoMine) -> void:
	var miner := owner as Zombie018Digger # 地面普通啃食不受地下资格影响。
	if miner.is_mining() and enemy_can_be_attacked == mine:
		enemy_can_be_attacked = null
		signal_not_can_attack.emit()
		need_judge = true
