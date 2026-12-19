## 时空路线牌的纯姿态曲线，复现已确认的抬牌、翻面和短促落桌。
extends RefCounted
class_name RiftRouteTrajectory

## 从点击到第一次接触桌面的秒数。
const IMPACT_TIME := 0.76
## 接触桌面后的停顿与短回弹时长。
const SETTLE_TIME := 0.24
## 翻腕起点，拟音从同一时刻进入。
const FLIP_START := 0.13

## 内卡离开封套后翻转并触桌的真实秒数。
const TURN_SECONDS := 0.78
## 跟随的两张牌从出发到触桌的真实秒数。
const DEAL_CONTACT := 0.46
## 附带一次短余势的总时长。
const DEAL_SECONDS := 0.57

## [param elapsed] 离开封套后的秒数，[param origin] 原画卡姿态，[param base] 冻结的中央牌位。
## 在接近侧面对镜头时收拢画框，使两面不同宽高的构图藏在翻转里。
static func turn_pose(elapsed: float, origin: Dictionary, base: Dictionary) -> Dictionary:
	var result := RiftRouteProjection.normalized(base) # 保留终点的实体尺寸与基础明暗。
	var flight := _unit(elapsed / TURN_SECONDS) # 整个抛转的真实时间比例。
	var travel := smoothstep(0.0, 1.0, flight) # 牌心抬起、沿桌面移动、柔和降落。
	var turn := smoothstep(0.14, 0.82, flight) # 先离桌再转腕，入桌时已平放。
	var arc := sin(PI * travel) # 取景开始与落桌时没有位置跳变。
	result["x"] = lerpf(float(origin["x"]), float(base["x"]), travel)
	result["y"] = lerpf(float(origin["y"]), float(base["y"]), travel) - 52.0 * arc
	result["z"] = 92.0 * arc
	result["ry"] = PI * turn
	result["rx"] = -0.10 * sin(PI * turn)
	result["rz"] = lerpf(float(origin["rz"]), float(base["rz"]), travel) - 0.10 * arc
	result["w"] = lerpf(float(origin["w"]), float(result["w"]), smoothstep(0.35, 0.65, turn))
	result["h"] = lerpf(float(origin["h"]), float(result["h"]), travel)
	result["alpha"] = lerpf(float(origin["alpha"]), 1.0, smoothstep(0.0, 0.18, flight))
	return result

## [param elapsed] 离开中央牌后的秒数，[param origin] 叠放的牌位，[param base] 实际路线牌位。
## 其余牌从焦点牌下方滑出，保留实体边缘与跟随高度变化的软阴影。
static func deal_pose(elapsed: float, origin: Dictionary, base: Dictionary) -> Dictionary:
	var result := RiftRouteProjection.normalized(base) # 保留原牌的大小、旋转和最终中心。
	if elapsed >= DEAL_SECONDS:
		return result
	if elapsed >= DEAL_CONTACT:
		var settle := _unit((elapsed - DEAL_CONTACT) / (DEAL_SECONDS - DEAL_CONTACT)) # 一次短回弹后静止。
		result["z"] = 3.4 * sin(settle * PI) * (1.0 - settle)
		return result
	var fall := _unit(elapsed / DEAL_CONTACT) # 离开牌叠后沿弧线回到桌面。
	var glide := 1.0 - pow(1.0 - fall, 2.65) # 保留纸牌离手时的速度，横移逐渐减速。
	var arc := sin(PI * fall) # 投影与轻微转腕使用同一个平滑包络。
	result["x"] = lerpf(float(origin["x"]), float(base["x"]), glide)
	result["y"] = lerpf(float(origin["y"]), float(base["y"]), glide) + 37.0 * arc
	result["z"] = 58.0 * arc
	result["rz"] = lerpf(float(origin["rz"]), float(base["rz"]), glide)
	result["rz"] += 0.12 * arc * signf(float(base["x"]) - float(origin["x"]))
	return result

## 计算悬停终态；[param base] 为静止姿态，[param amount] 为零到一悬停强度。
static func hover_pose(base: Dictionary, amount: float) -> Dictionary:
	# 返回独立字典，调用方仍保有静止姿态。
	var result := RiftRouteProjection.normalized(base)
	# 强度只产生轻浮与微倾，不改变牌的物理宽高。
	var hover := clampf(amount, 0.0, 1.0)
	result["y"] = float(result["y"]) - hover * 21.0
	result["z"] = float(result["z"]) + hover * 31.0
	result["rx"] = -hover * 0.039
	result["ry"] = hover * 0.034
	result["rz"] = float(result["rz"]) + signf(float(result["x"]) - 960.0) * hover * 0.012
	result["hover"] = hover
	return result

## 计算选中姿态；[param elapsed] 为点击后秒数，[param origin] 为点击瞬间姿态。
static func select_pose(elapsed: float, origin: Dictionary) -> Dictionary:
	# 从当前实际姿态起步，避免悬停与点击之间跳变。
	var result := RiftRouteProjection.normalized(origin)
	result["hover"] = float(origin.get("hover",0.0))*(1.0-smoothstep(0.0,.20,elapsed))
	if elapsed >= IMPACT_TIME:
		result.merge({"x": 960.0, "y": 540.0, "ry": PI, "rx": 0.0, "rz": -0.026, "z": 0.0}, true)
		var rest: float=_unit((elapsed-IMPACT_TIME)/SETTLE_TIME) # 一次低回弹，收尾准确落回原点。
		if rest<1.0:
			var bounce: float=sin(PI*rest)*exp(-2.6*rest) # 仅前段能看出纸芯回弹与阴影分离。
			result["z"]=19.0*bounce
			result["y"]=540.0-9.0*bounce
			result["rx"]=.12*bounce
			result["rz"]=-.026+.041*bounce
		return result
	var lift: float=smoothstep(.045,.33,elapsed) # 抽离桌面，沿稍向上的弧线带起纸芯。
	var flip: float=smoothstep(FLIP_START,.55,elapsed) # 翻面先完成，再让完整牌面摔下。
	var drop: float=pow(_unit((elapsed-(IMPACT_TIME-.19))/.19),2.55) # 下坠末段加速，触桌时明显收紧。
	var travel: float=smoothstep(.065,.62,elapsed) # 起落都留在真实牌位，不在悬停和确认之间跳变。
	var press: float=sin(PI*_unit(elapsed/.12)) # 短促压纸，接着反向抬起。
	var airborne: float=lift*(1.0-drop) # 抬升后尚未落下的高度比例。
	result["x"]=lerpf(float(origin.x),960.0,travel)
	result["y"]=lerpf(float(origin.y),540.0,travel)-108.0*airborne+5.0*press
	result["z"]=maxf(0.0,lerpf(float(origin.z),244.0,lift)*(1.0-drop)-7.0*press)
	result["ry"]=lerpf(float(origin.ry),PI,flip)
	result["rx"]=lerpf(float(origin.rx),0.0,flip)+(.22*sin(PI*flip)+.075*flip)*airborne
	result["rz"]=lerpf(float(origin.rz),-.026,travel)-.081*sin(PI*flip)
	return result

## 限定插值范围；[param value] 为未限定的比例。
static func _unit(value: float) -> float:
	return clampf(value, 0.0, 1.0)
