## 回收口吐出的铜币先落在右侧收款盘，短暂弹起，再向余额牌汇集。
extends Node2D

## 此次回收的动画时间，单位秒。
var elapsed: float=0.0
## 正在收款的真实营业台绝对坐标。
const DISH:=Vector2(1202,646)
## 当前室内余额牌位置。
const WALLET:=Vector2(1122,53)

## 仅在真实回执后启动，整段结束立即释放。
func play() -> void:
	z_index=31
	var motion:=create_tween() # 生命周期跟随本房间，不阻塞另一笔交易。
	motion.tween_method(_advance,0.0,.84,.84)
	motion.tween_callback(queue_free)

## [param time] 当前运动秒数；钱币首次入盘发出材质声。
func _advance(time: float) -> void:
	if elapsed<.17 and time>=.17: RiftUiFeedback.cue(self,"coin")
	elapsed=time
	queue_redraw()

## 硬币先翻滚落盘，再沿短弧飞向余额；阴影留在盘内。
func _draw() -> void:
	for i: int in 3: # 错开三枚表现币，不用其枚数表示实际回收金额。
		var t: float=elapsed-i*.044 # 单币时间。
		if t<0 or t>.73: continue
		var at: Vector2=DISH+Vector2((i-1)*13,(-1 if i%2 else 1)*3) # 盘底三个独立接触点。
		var spot:=at # 世界坐标经下列轨迹更新。
		var face:=.72 # 钱币翻转投影率。
		if t<.17:
			var ratio:=t/.17 # 重力入盘。
			spot+=Vector2(30*(1-ratio),-57*(1-ratio*ratio))
			face=.23+.70*absf(cos(ratio*PI*1.42))
		elif t<.34:
			var ratio: float=(t-.17)/.17 # 铜盘反弹一次。
			spot.y-=9*sin(ratio*PI)
			face=.55+.27*sin(ratio*PI)
		else:
			var ratio: float=clampf((t-.34)/.39,0,1) # 静置后迅速收入余额。
			spot=at.lerp(WALLET,ratio*ratio)
			spot.x+=30*sin(ratio*PI)
			face=.28+.58*absf(cos(ratio*PI*1.6))
		draw_set_transform(spot,-.16,Vector2(1,face))
		draw_circle(Vector2(0,2),8.3,Color("#78522c"))
		draw_circle(Vector2.ZERO,8.0,Color("#e4b960"))
		draw_arc(Vector2.ZERO,5.8,0,TAU,16,Color("#a17c43"),1.1,true)
		draw_line(Vector2(-1,-3),Vector2(1,3),Color("#fff1b4"),1.4,true)
		draw_set_transform(Vector2.ZERO)
