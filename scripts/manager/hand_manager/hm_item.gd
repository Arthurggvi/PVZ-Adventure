extends Node
## 铲子与手套共享棋盘拾取；手套确认落点前植物仍在原格战斗。
class_name HM_Item

## 铲子工具位。
@onready var ui_shovel: UIShovel = %UIShovel
## 跟随鼠标的铲子。
@onready var real_shovel: RealShovel = %RealShovel
## 工具栏图标与选中态。
@onready var _glove_button: Button = %BattleGloveButton
## 按剩余冷却比例覆盖手套槽位。
@onready var _glove_cooldown_mask: ProgressBar = _glove_button.get_node("CooldownMask")
## 跟随鼠标的原版手套贴图。
@onready var _real_glove: Sprite2D = %RealGlove
## 用于挂载跟手植物静态图的战斗预览层。
@onready var _temporary_character: Node2D = %TemporaryCharacter
## 落点多边形按占格数量复用，第一格沿用场景节点。
@onready var _glove_target: Polygon2D = %GloveDropTarget
## 手套的选择、按压、视觉与提交拥有各自单一实现。
const Glove=preload("res://scripts/manager/hand_manager/hm_glove.gd")
@onready var glove: RefCounted=Glove.new(self,_glove_button,_glove_cooldown_mask,_real_glove,_temporary_character,_glove_target)

## 手持道具状态
enum E_HmItemStatus{
	Null,
	Shovel,
	Glove,
}
## 当前启用的工具；与 HandManager 的手持状态同步清理。
var curr_hm_item_status := E_HmItemStatus.Null

## 当前鼠标所在格子
var curr_plant_cell :PlantCell

## 当前高亮植物；预铲和手套都沿用原生高亮材质。
var _highlighted_plant: Plant000Base
## 当前铲子所在格子植物数量
var curr_shovel_look_plant_num:int = 0
## 切换到铲子工具；桌面使用随鼠标的光标，触屏显示槽位选中态和地块预铲高亮。
func click_shovel() -> void:
	curr_hm_item_status = E_HmItemStatus.Shovel
	ui_shovel.set_selected(true)
	real_shovel.change_is_using(not Global.mobile.touch)

## 触屏显示操作提示，桌面沿用鼠标手套。
func click_glove() -> void:
	curr_hm_item_status=E_HmItemStatus.Glove
	glove.activate(Global.mobile.touch)

## 切换道具高亮，先恢复旧目标，再高亮新目标。[br]
## [param candidate] 候选植物，可为空或已释放引用；失效引用按无目标处理。
func _set_highlight(candidate: Variant) -> void:
	# 本次有效的候选植物；先检查引用，再转换为植物类型。
	var next_plant: Plant000Base = null
	if is_instance_valid(candidate):
		next_plant = candidate as Plant000Base

	# 同格刷新仍选中同一植物时，保留现有预铲状态。
	if is_instance_valid(_highlighted_plant) and _highlighted_plant == next_plant:
		return

	if is_instance_valid(_highlighted_plant):
		_highlighted_plant.be_shovel_look_end()

	_highlighted_plant = next_plant
	if is_instance_valid(_highlighted_plant):
		_highlighted_plant.be_shovel_look()

## 同格有多株植物时更新选中层级；手套落点随棋盘移动和战斗状态实时重验。
func item_process() -> void:
	if curr_hm_item_status == E_HmItemStatus.Glove:
		glove.process(curr_plant_cell)
		return
	if curr_shovel_look_plant_num >= 2 \
			and is_instance_valid(curr_plant_cell):
		_set_highlight(
			curr_plant_cell.return_plant_be_shovel_look()
		)

## [param plant_cell] 当前进入或重新刷新的格子；没有植物时清理旧预铲。
func mouse_enter(plant_cell: PlantCell) -> void:
	curr_plant_cell = plant_cell
	if curr_hm_item_status == E_HmItemStatus.Shovel:
		curr_shovel_look_plant_num = plant_cell.get_curr_plant_num()
		_set_highlight(
			plant_cell.return_plant_be_shovel_look()
		)

## [param plant_cell] 移出的格子，保留接口参数；结束当前预铲并清理格子状态。
@warning_ignore("unused_parameter")
func mouse_exit(plant_cell: PlantCell) -> void:
	curr_plant_cell = null
	curr_shovel_look_plant_num = 0
	if curr_hm_item_status == E_HmItemStatus.Shovel:
		_set_highlight(null)


## 在 [param plant_cell] 使用铲子或通过棋盘按钮确认手套；成功后返回 true 退出手持。
func click_cell(plant_cell: PlantCell) -> bool:
	if curr_hm_item_status == E_HmItemStatus.Glove:
		# 键盘和无障碍按钮激活相当于一次无位移的点击。
		glove.press(plant_cell,Vector2.ZERO,6.0)
		return glove.release(plant_cell,Vector2.ZERO)
	if curr_hm_item_status == E_HmItemStatus.Shovel:
		# 确认时用本次点击的位置重新查层位，触屏无需提前悬停。
		_set_highlight(plant_cell.return_plant_be_shovel_look())
		if is_instance_valid(_highlighted_plant):
			SoundManager.play_other_SFX(&"plant2")
			_highlighted_plant.be_shovel_kill()
	return true

## 退出手持时还原高亮、工具按钮和光标，未提交的植物始终留在原处。
func exit_status() -> void:
	if curr_hm_item_status == E_HmItemStatus.Shovel:
		real_shovel.change_is_using(false)
		ui_shovel.set_selected(false)
	elif curr_hm_item_status == E_HmItemStatus.Glove:
		glove.clear()
	curr_hm_item_status = E_HmItemStatus.Null
	_set_highlight(null)
	curr_plant_cell = null
	curr_shovel_look_plant_num = 0
