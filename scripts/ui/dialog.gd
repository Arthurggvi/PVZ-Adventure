extends Control
class_name Dialog


## 只翻译本场景约定的返回按钮，不覆盖调用者设置的消息。
func _ready() -> void:
	if Global.localization.get_locale() != "zh_CN" and $PVZButton/Label.text == "返回":
		$PVZButton/Label.text = Global.localization.text("scene.dialog.back", "返回")


func appear_dialog():
	await get_tree().create_timer(0.1).timeout
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP

func _on_button_pressed() -> void:
	await get_tree().create_timer(0.1).timeout
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

