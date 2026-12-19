## 手册逐页验收：真实纸张、纹理、规则、动画与最终停帧；不进入存档事务。
extends Node
var failures: int=0
var pages: int=0

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error("FAIL "+message)

func _run() -> void:
	var rules: RiftRunRules=load("res://resources/rift/run_event_rework_v2.tres")
	_check(rules!=null and rules.is_valid(),"formal rules")
	var capture: bool=DisplayServer.get_name()!="headless"
	var out: String=""
	var only: PackedStringArray=[]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only=arg.trim_prefix("--only=").split(",")
	if capture and not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	for chapter: Array in RiftTutorialLessons.CHAPTERS:
		for lesson: Array in chapter[2]:
			if not only.is_empty() and not str(lesson[1]) in only: continue
			var sheet:=RiftTutorialSheet.new()
			add_child(sheet)
			sheet.setup(rules,lesson)
			var diagram: RiftTutorialDiagram=sheet.diagram
			var id: String=lesson[1]
			if id in diagram.Study.MODES:
				_check(diagram._study!=null,id+" sample model")
				if diagram._study!=null and id!="rank":
					_check(diagram._study.plant!=null and diagram._study.stock!=null,id+" sample texture")
			else:
				_check(diagram.art.size()==lesson[2].size(),id+" art count")
				for index: int in diagram.art.size():
					_check(diagram.art[index]!=null,id+" texture "+str(lesson[2][index]))
			diagram.replay()
			diagram.set_process(false)
			# 三个状态覆盖拖动、取弹、选择和最后静止帧，实际执行绘制路径。
			for t: float in [.65,1.85,4.65]:
				diagram.time=minf(t,diagram.Study.DURATION if diagram._study!=null else diagram.DURATION)
				diagram.queue_redraw()
				sheet.render_target_update_mode=SubViewport.UPDATE_ONCE
				if capture:
					await get_tree().process_frame
					await RenderingServer.frame_post_draw
					if not out.is_empty():
						var image: Image=sheet.get_texture().get_image()
						_check(image!=null and not image.is_empty(),id+" rendered")
						if image!=null and not image.is_empty():
							_check(image.save_png(out.path_join("%02d_%s_%d.png"%[pages,id,roundi(t*100)]))==OK,id+" saved")
				else:
					await get_tree().process_frame
			pages+=1
			print("PAGE ",pages," ",id)
			sheet.queue_free()
			await get_tree().process_frame
	print("RIFT_TUTORIAL_VISUAL pages=",pages," failures=",failures)
	get_tree().quit(int(failures>0))
