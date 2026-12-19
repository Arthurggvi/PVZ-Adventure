## 单张可卷曲的真实印面；当前页短动画结束即停止离屏渲染。
extends SubViewport
class_name RiftTutorialSheet

## 正文独立画幅，纸边来自正式试炼册。
const EXTENT := Vector2i(920,664)
## 现有书页纹理的右半张。
const PAPER := "res://assets/rift/ui/trial_ledger.webp"
## 当前页的短动画与文字。
var diagram: RiftTutorialDiagram
var _heading: Label
## 页面播放代号，避免旧结束回调冻结重播。
var _serial: int=0

## [param rules] 只读规则，[param lesson] 当前章节内容。先印出第一帧，不自动播放。
func setup(rules: RiftRunRules,lesson: Array) -> void:
	size=EXTENT
	disable_3d=true
	transparent_bg=true
	render_target_update_mode=SubViewport.UPDATE_ONCE
	var paper := TextureRect.new() # 使用真实页边、纤维及装订孔。
	var atlas := AtlasTexture.new()
	atlas.atlas=load(PAPER) as Texture2D
	var source: Vector2=atlas.atlas.get_size()
	atlas.region=Rect2(source.x*.514,source.y*.055,source.x*.455,source.y*.885)
	paper.texture=atlas
	paper.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	paper.size=Vector2(EXTENT)
	paper.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	_heading=RiftRouteConfig.caption(self,str(lesson[0]),Vector2(21,17),Vector2(878,69),44)
	_heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_heading.add_theme_color_override("font_color",Color("3d392b"))
	diagram=RiftTutorialDiagram.new()
	diagram.position=Vector2(0,92)
	diagram.size=RiftTutorialDiagram.AREA
	diagram.scale=Vector2.ONE*.938
	add_child(diagram)
	diagram.setup(rules,lesson,false)
	diagram.completed.connect(_settle)

## 在真正落页时启动墨迹与示意物的同一段演出。
func play() -> void:
	_serial+=1
	render_target_update_mode=SubViewport.UPDATE_ALWAYS
	diagram.replay()
	_heading.modulate.a=0.0
	_heading.position.y=15.0
	var ink := create_tween().set_parallel(true).set_ignore_time_scale(true)
	ink.tween_property(_heading,"modulate:a",1.0,.30).set_trans(Tween.TRANS_SINE)
	ink.tween_property(_heading,"position:y",17.0,.37).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 暂停旧页时冻结真实已完成的纸面；不进行 GPU 回读。
func freeze() -> void:
	_serial+=1
	diagram.set_process(false)
	render_target_update_mode=SubViewport.UPDATE_ONCE

## [param unused] 由短演出完成触发；最后一帧提交后关闭渲染目标。
func _settle() -> void:
	var serial: int=_serial
	if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
	if is_inside_tree() and serial==_serial:
		render_target_update_mode=SubViewport.UPDATE_DISABLED
