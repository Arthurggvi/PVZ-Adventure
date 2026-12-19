## 惊喜盒仍以小丑方法轨的有效开盒为准。首爆和后续烟花各有自己的受击范围。
extends BombComponentJackbox

## 开盒后留在棋盘上的八枚礼花。
const Fireworks := preload("res://scripts/character/zombie/carnival/fireworks.gd")
## 拆礼物的拉带声。
const RIP := preload("res://assets/adventure/carnival/rush/ribbon.ogg")

## 保留原爆炸的声音，分叉哨响出现在礼花腾空时。
func _start_bomb_fx() -> void:
	SoundManager.play_world_sfx(RIP,self,global_position,-5.0,1.0,&"carnival_ribbon",true,2)

## 一次有效触发只生成一次。若幕后直接触发则本轮作废，不让棋盘最右一格隔空受伤。
func _bomb_all_enemy() -> void:
	var show := Fireworks.new() # 入树后立刻结算中格，周围格由演出自己的时钟结算。
	show.open(owner as Zombie000Base)
