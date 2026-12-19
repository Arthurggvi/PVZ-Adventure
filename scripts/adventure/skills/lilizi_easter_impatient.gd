## 假冷却在真实HUD上溢出、反冲并归还显示。不修改真实数字/技能状态。
extends Control
var _elapsed: float=0.0
var _font: Font=ThemeDB.fallback_font
var _true_remaining: int=0
const DURATION: float=1.36
const MINT:=Color("#a1f3cd")
const ROSE:=Color("#ff8db1")

func _init(label: Label,remaining: float) -> void:
	position=label.position
	size=label.size
	_true_remaining=ceili(remaining)
	_font=label.get_theme_font("font")

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	SoundManager.play_other_SFX(&"buzzer")

func _process(delta: float) -> void:
	_elapsed+=delta
	if _elapsed>=DURATION: queue_free();return
	queue_redraw()

func _draw() -> void:
	var t: float=_elapsed
	var expand: float=smoothstep(0.0,0.18,t)
	var leave: float=smoothstep(1.0,DURATION,t)
	var alpha: float=expand*(1-leave)
	var center: Vector2=size*0.5
	var width: float=maxf(size.x,lerpf(size.x,98.0,expand*(1-leave)))
	var rect:=Rect2(center-Vector2(width,size.y)*0.5,Vector2(width,size.y))
	draw_rect(rect,Color(0.06,0.08,0.12,0.96*alpha))
	draw_rect(rect,Color(ROSE,alpha*0.86),false,1.3)
	var tick: int=floori(t*24.0)
	var values: Array[String]=[str(_true_remaining),"999","65535","214748","114514"]
	var value: String=values[mini(4,floori(t*11.0))]
	if t>1.03: value=str(maxi(0,_true_remaining-1))
	var font_size: int=clampi(floori(width/float(maxi(3,value.length()))*1.42),11,21)
	var pos: Vector2=center+Vector2(-_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x*0.5,font_size*0.32)
	var jitter: Vector2=Vector2((tick%3-1)*2.0,0) if t<0.4 else Vector2.ZERO
	draw_string(_font,pos+jitter+Vector2(-1,0),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(MINT,alpha*0.66))
	draw_string(_font,pos+jitter+Vector2(2,0),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(ROSE,alpha))
	draw_string(_font,pos+jitter,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(1,0.94,0.95,alpha))
	for i: int in range(5):
		var u: float=clampf((t-0.045*i)/0.45,0,1)
		var p: Vector2=center+Vector2.from_angle(-2.8+0.8*i)*(18+u*26)
		draw_line(p,p+Vector2.from_angle(-2.8+0.8*i)*8,Color(ROSE,(1-u)*alpha),2,true)
