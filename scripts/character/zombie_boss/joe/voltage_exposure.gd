## 乔落雷的无纹理短曝光，只遮熔炉背景与远景；角色、技能和界面保持原绘制层。
extends CanvasLayer

## 一个普通透明矩形，不采样屏幕，不分配贴图、子视口或独立时钟。
var _veil: ColorRect

## 背景世界效果位于-9层，本层-8仍处于原生角色所在的默认画布下方。
func _ready() -> void:
	layer = -8
	_veil = ColorRect.new()
	_veil.name = "VoltageBackgroundExposure"
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color.TRANSPARENT
	_veil.visible = false
	add_child(_veil)

## 用动作时钟 [param t] 重建曝光；[param release] 为出手拍，[param arrivals]、[param delay] 确定真实回击时刻。
## [param target_count] 限制实际存在的节点数，前导70毫秒、主峰36毫秒，随后快速回弹。
func sample(t: float, release: float, arrivals: Array[float], delay: float, target_count: int) -> void:
	var charge: float = smoothstep(release - 0.23, release - 0.04, t) # 手掌即将击穿时短暂压低炉光。
	var darkness: float = charge * (1.0 - smoothstep(release + 0.035, release + 0.17, t)) * 0.31 # 出手和各回击窗口只取最暗的一拍。
	for index: int in range(mini(arrivals.size(), target_count)): # 五次独立前导与回击。
		var age: float = t - arrivals[index] - delay # 与落雷完全同源的局部时钟。
		if age < -0.07 or age > 0.18:
			continue
		var pulse: float = smoothstep(-0.07, -0.016, age) * 0.34 if age < 0.0 else 0.56 * (1.0 - smoothstep(0.036, 0.18, age)) # 短暂停在主峰，白芯消退时归还熔炉暖光。
		darkness = maxf(darkness, pulse)
	_veil.size = get_viewport().get_visible_rect().size
	_veil.color = Color(0.005, 0.012, 0.028, darkness)
	_veil.visible = darkness > 0.001

## 停止时立即撤回遮色；拥有者随后释放整个层，不保留跨动作引用。
func stop() -> void:
	if is_instance_valid(_veil):
		_veil.visible = false
		_veil.color = Color.TRANSPARENT
