## 一次将实际候选名与触发数值排印成独立印版，纸张在滚筒之后逐段显墨。
extends RefCounted
class_name RiftForgeProofPlate

## [param host] 负责销毁纸样的房间节点，[param facts] 已付候选描述，返回有厚度、可弯折的纸样。
static func make(host:Node3D,facts:Dictionary)->RiftMaterialDeform:
	var paper:=RiftMaterialDeform.new() # 可从槽中送出的真实纸张。
	paper.build(host,"CandidateProof",Vector2(1.34,.74),.016,Color("e4cda0"))
	var vp:=SubViewport.new() # 字形只在候选改变时绘制一次，成品及印筒共用同一贴图。
	vp.size=Vector2i(536,296)
	vp.disable_3d=true
	vp.world_2d=World2D.new()
	vp.render_target_update_mode=SubViewport.UPDATE_ONCE
	paper.add_child(vp)
	var base:=ColorRect.new() # 墨层下的蛋壳色纸底。
	base.size=Vector2(vp.size)
	base.color=Color("e5cea1")
	vp.add_child(base)
	for y:int in [27,268]: # 平行铜版花线与套准十字。
		var rule:=ColorRect.new() # 纸边压线。
		rule.position=Vector2(36,y)
		rule.size=Vector2(464,3)
		rule.color=Color("96764d")
		base.add_child(rule)
	for i:int in 6: # 送纸针孔在两长边成双对称。
		for y:int in [12,281]: # 孔列间保留足够的有效印刷面。
			var hole:=ColorRect.new() # 卡孔投影在印版中呈深褐色。
			hole.position=Vector2(47+i*86,y)
			hole.size=Vector2(7,4)
			hole.color=Color("5f523c")
			base.add_child(hole)
	_label(base,str(facts.get("title","")),Vector2(39,32),Vector2(458,70),35)
	_label(base,str(facts.get("detail","")),Vector2(39,103),Vector2(458,161),21)
	paper.ink(vp.get_texture())
	paper.set_meta("signature",str(facts.get("signature",facts.hash())))
	return paper

## [param parent] 印版，[param content] 权威文字，[param at] 起始坐标，[param area] 排版范围，[param px] 字号。
static func _label(parent:Control,content:String,at:Vector2,area:Vector2,px:int)->void:
	var lab:=Label.new() # 原生排版保留中文换行与标点。
	lab.text=content
	lab.position=at
	lab.size=area
	lab.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	lab.clip_text=true
	lab.add_theme_font_size_override("font_size",px)
	lab.add_theme_color_override("font_color",Color("413729"))
	if ResourceLoader.exists("res://assets/fonts/方正少儿_GBK.ttf"): lab.add_theme_font_override("font",load("res://assets/fonts/方正少儿_GBK.ttf"))
	parent.add_child(lab)
