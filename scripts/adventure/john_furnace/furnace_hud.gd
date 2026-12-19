## 与 V10 掠射共用时钟，保护 HUD 交互与模态，无屏幕拷贝。
extends CanvasLayer
const LENS := preload("res://shaders/adventure/wonderland/john_furnace_hud.gdshader") # 一张边缘合成。
var _game: MainGameManager # 当前战场。
var _plane: ColorRect # 单一忽略输入的屏幕矩形。
var _mat: ShaderMaterial # 本场共享时钟。
var _pause_menu: Control # 暂停保护。
var _dialog: Control # 对话框保护。
var _warning: Control # 红字保护。
var _final: Control # 最终旗帜保护。
var _energy := 0.0 # 当前有效光效。

func configure(game: MainGameManager, low: bool) -> void:
	_game = game
	layer = 51
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_menu = game.get_node_or_null("%BattlePauseMenu") as Control
	_dialog = game.get_node_or_null("%Dialog") as Control
	_warning = game.get_node_or_null("%UIRemindWord/Approaching") as Control
	_final = game.get_node_or_null("%UIRemindWord/FinalWave") as Control
	_mat = ShaderMaterial.new()
	_mat.shader = LENS
	_mat.set_shader_parameter("reduced",1.0 if low else 0.0)
	_plane = ColorRect.new()
	_plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plane.focus_mode = Control.FOCUS_NONE
	_plane.material = _mat
	add_child(_plane)
	_plane.hide()
	get_viewport().size_changed.connect(_resize)
	_resize()

func _resize() -> void:
	_plane.size = get_viewport().get_visible_rect().size

func advance(age: float, flash: float, after: float, failure: float) -> void:
	_energy = maxf(flash,after)
	_mat.set_shader_parameter("event_age",age)
	_mat.set_shader_parameter("flash",flash)
	_mat.set_shader_parameter("after_flash",after)
	_mat.set_shader_parameter("failure",failure)

func _process(_delta: float) -> void:
	_plane.visible = _energy>.012 and not get_tree().paused and _game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME and not _visible(_pause_menu) and not _visible(_dialog) and not _visible(_warning) and not _visible(_final)

func _visible(control: Control) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree()

func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_resize):
		get_viewport().size_changed.disconnect(_resize)
