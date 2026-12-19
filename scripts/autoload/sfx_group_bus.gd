## 为啃咬和爆炸分别租用环境子总线，沿原近战路线发送，不持有音频资源或声源。
extends RefCounted

## 普通及空间池共用的基础啃咬总线。
const BITE_BUS := &"SFX Bite"
## 只识别普通僵尸的 Chomp，不改变吞咽、大嘴花或其他攻击音色。
const BITE_FAMILY := &"Chomp"
## 项目默认布局中存放本组效果链的总线。
var _base_bus: StringName
## 当前近战租约的子总线，空表示使用基础总线。
var _scoped_bus: StringName = &""

## [param base_bus] 为该音效组在默认布局中的总线名。
func _init(base_bus: StringName) -> void:
	_base_bus = base_bus

## 返回旧租约名称；[param parent] 为新近战总线。调用方迁移播放器后再释放旧租约。
func replace_route(parent: StringName) -> StringName:
	var old := _scoped_bus # 旧路由在迁移完成前继续存活。
	_scoped_bus = &""
	var source := AudioServer.get_bus_index(_base_bus) # 基础配置是唯一压缩参数来源。
	if parent == &"SFX" or source < 0 or AudioServer.get_bus_index(parent) < 0:
		return old
	var requested := StringName("%s %s" % [_base_bus, parent]) # 每个环境租约独占效果状态。
	while AudioServer.get_bus_index(requested) >= 0:
		requested = StringName(String(requested) + "_")
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1 # 发送方向始终指向较早的近战总线。
	AudioServer.set_bus_name(index, requested)
	AudioServer.set_bus_send(index, parent)
	for effect_index: int in AudioServer.get_bus_effect_count(source): # 复制配置，不共享可变效果。
		var effect := AudioServer.get_bus_effect(source, effect_index).duplicate() as AudioEffect # 该路由独占的 DSP 参数。
		AudioServer.add_bus_effect(index, effect)
	_scoped_bus = requested
	return old

## 返回当前普通池的分组路由，空间池始终沿用对应基础总线。
func bus() -> StringName:
	return _scoped_bus if AudioServer.get_bus_index(_scoped_bus) >= 0 else _base_bus

## 迁移完成后释放 [param name]，不会删除基础总线或环境近战总线。
func release(name: StringName) -> void:
	if name == &"" or name == _base_bus:
		return
	var index := AudioServer.get_bus_index(name) # 其它环境总线可能已经移动。
	if index >= 0:
		AudioServer.remove_bus(index)
