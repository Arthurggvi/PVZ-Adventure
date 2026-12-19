## 怀表沿用小丑的身形与吃走动画。老发条盒的定时器和曲柄均不参与新引信。
extends Zombie016Jackbox

## 只有独立的 3 至 15 秒表盘可归零。停用旧组件，保留原始动画树引用的节点。
func ready_norm() -> void:
	is_pot_zombie = false
	super()
	bomb_component_jackbox.disable_component(ComponentNormBase.E_IsEnableFactor.Lose)
	bomb_component_jackbox.jack_bomb_timer.stop()

## 旧动画的方法轨或被延迟投递的盒盖信号都不能炸掉附近植物。
func _strigger_bomb() -> void:
	is_pop = false
