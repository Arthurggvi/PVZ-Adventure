## 原生旗帜波将出兵机会交给警报和由远及近的机群。
extends UIRemindWord

## 开始创建本次袭击，随预警结束交回原生波次。
signal alarm(final: bool)

## 每次鸣警同步决定旗帜波的先遣时间，跟随暂停和游戏倍率。
var lead := 0.

## [param final] 为最后一批，[param _classic_timing] 沿用上游计时请求。
func zombie_approach(final: bool, _classic_timing: bool = false) -> void:
	alarm.emit(final)
	await get_tree().create_timer(lead,false).timeout
