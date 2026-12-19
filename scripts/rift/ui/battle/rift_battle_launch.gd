## 独立开战主操作；沿用路线字形与安静的边缘受光。
extends RiftBattleAction
class_name RiftBattleLaunch
## 主操作状态只在进入场景时构建。
func _ready() -> void:
	super()
	for state: String in ["normal","hover","pressed","disabled"]: # 按钮原生绘制状态。
		var fill: Color={"normal":Color("243b2c"),"hover":Color("344b37"),"pressed":Color("192b20"),"disabled":Color("232a24")}[state] # 明确受光状态。
		var edge: Color=Color("a2af8d") if state!="disabled" else Color("53604f") # 主操作的柔和边缘受光。
		var face: StyleBoxFlat=RiftBattleSkin.panel(fill,edge,0) # 仅此按钮拥有的有限状态饰面。
		face.shadow_size=9
		face.shadow_color=Color(0,0,0,.28)
		add_theme_stylebox_override(state,face)
	custom_minimum_size=Vector2(152,58)
## 剑形和唯一动词组成完整按钮，热区与主体不随悬停偏移。
func _draw() -> void:
	var color: Color=RiftBattleSkin.LIGHT if not disabled else RiftBattleSkin.MUTED # 不可开战时仍有明确身份。
	var center: Vector2=Vector2(32,size.y*.5) # 剑形相对按钮的固定中心。
	draw_colored_polygon(PackedVector2Array([center+Vector2(0,-15),center+Vector2(4,-7),center+Vector2(1,5),center+Vector2(-1,5),center+Vector2(-4,-7)]),color)
	draw_line(center+Vector2(-7,6),center+Vector2(7,6),color,2,true)
	draw_line(center+Vector2(0,6),center+Vector2(0,13),color,2,true)
	var font: Font=get_theme_default_font() # 同一套字体，不再混入手写标题。
	draw_string(font,Vector2(59,size.y*.5+8),Global.localization.revision_text("ui.rift.ui.battle.rift_battle_launch._draw", "开战"),HORIZONTAL_ALIGNMENT_LEFT,-1,25,color)
	if not disabled: draw_line(Vector2(15,3),Vector2(size.x-15,3),Color(color,.2),1,true)
