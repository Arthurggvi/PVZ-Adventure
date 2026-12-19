## 熔炉兄弟图鉴的真实详情页、搜索、资源范围及动作验收，不创建任何战斗实例。
extends Node
const Data=preload("res://scripts/adventure/ui/boss_almanac_data.gd")
const Detail=preload("res://scripts/adventure/ui/boss_almanac_detail.gd")
const Presenter=preload("res://scripts/adventure/ui/almanac_resource_presenter.gd")

func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _require(ok:bool,label:String)->bool:
	if ok:return true
	push_error("FURNACE_ALMANAC_FAIL "+label)
	get_tree().quit(1)
	return false

func _frames(n:int)->void:
	for i:int in n:await get_tree().process_frame

func _wait_action(p:Node2D,action:StringName)->bool:
	var started:bool=false
	var deadline:int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and is_instance_valid(p):
		if p.action==action and float(p.elapsed)>.05:started=true
		if started and p.action==&"idle":return true
		await get_tree().process_frame
	return false

func _run()->void:
	get_tree().create_timer(160.,true,false,true).timeout.connect(func():push_error("ALMANAC_TEST_TIMEOUT");get_tree().quit(2))
	var presenter:RefCounted=Presenter.new()
	Engine.time_scale=5.0
	for id:int in [Data.JOHN,Data.JOE]:
		var name_text:String=Data.title_for(id)
		var expected: int = 160000 if id == Data.JOHN else 140000 # 主线图鉴显示实际遭遇生命。
		if not _require(Data.rows(name_text).size()==1,"search "+name_text):return
		var profile:Dictionary=Data.profile(id)
		if not _require(profile.health==expected and profile.portrait!=null,"mainline profile"):return
		if not _require(presenter._required_paths("boss",id,1,false).size()==1,"portrait-only request"):return
		var paths:PackedStringArray=presenter._required_paths("boss",id,1,true)
		if not _require(paths.size()==3,"bounded detail resource paths"):return
		var page:Control=Detail.new();page.type_id=id;add_child(page)
		await _frames(5)
		for phase:int in [1,2]:
			if phase==2:page.call("_choose_phase",phase)
			page.call("_show_page",&"skills")
			page.call("_show_idle")
			await _frames(5)
			var preview:Control=page.get("_preview")
			var p:Node2D=preview.get("_visual")
			if not _require(is_instance_valid(p) and p.get_node_or_null("HpComponent")==null,"visual-only root"):return
			if not _require(page.get("_skill_grid").get_child_count()<=8,"skill grid capacity"):return
			if not _require(page.get("_interval").text.get_slice(" ",0)==("3" if phase==1 else "1.5"),"phase cooldown"):return
			var skills:Array=page.get("_skills")
			for i:int in range(skills.size()):
				var entry:Dictionary=skills[i]
				page.call("_choose_skill",i,false)
				if entry.clips.is_empty():continue
				if phase==2 and entry.id not in ["stomp","voltage"]:continue
				page.call("_play_selected")
				preview=page.get("_preview")
				p=preview.get("_visual")
				if not _require(await _wait_action(p,entry.clips[0]),"native action "+name_text+" "+entry.id+" phase "+str(phase)):return
				print("FURNACE_ALMANAC_ACTION_PASS id=",id," phase=",phase," action=",entry.id)
			page.call("_show_idle")
		remove_child(page);page.queue_free()
		await _frames(6)
		if not _require(not is_instance_valid(page),"detail disposed"):return
		print("FURNACE_ALMANAC_BOSS_PASS id=",id," hp=",expected)
	Engine.time_scale=1.0
	print("FURNACE_ALMANAC_PASS")
	get_tree().quit(0)
