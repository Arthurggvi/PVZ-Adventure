## 原版约翰待机的原式采样；只把资源来源换为已准备的同一批原文件。
extends RefCounted

## 与原27秒周期逐项对应的一次性事件时刻。
const EVENTS: Array[float] = [4.25,9.0,12.2,17.65,22.05]
## 与原事件一一对应的原音效键。
const SOUNDS: Array[String] = ["idle_arc","idle_vent_l","idle_vent_r","idle_arc_r","idle_core"]
## 原约翰资源路径，不创建任何替代图像或音频。
const ROOT: String = "res://assets/adventure/zombies/john/"

## [param p]恢复原始站姿；[param bank]只持有原待机资源，无同步读取。
static func begin(p: Node2D, bank: RefCounted) -> void:
	p._extended.stop()
	p.action=&"idle";p.elapsed=0.;p.idle_clock=0.;p._previous=-1.
	p._stellar_pose.reset();p._field.hide();p._field.material=null;p._fx.hide()
	p._stomp=null;p._stellar=null;p._audio.stop();p._audio.stream=null
	p._mesh.bank=bank;p._transition.bank=bank
	p._mesh.position=Vector2.ZERO;p._mesh.select_clip("idle","stand");p._mesh.sample(0.);p._mesh.show()
	p._idle_fx.puff=bank.resource(ROOT+"steam.png")
	p._idle_fx.show();p._idle_fx.clock=0.;p._idle_fx.queue_redraw();p._body_values(0.,.15,0.,0.)
	var stream: AudioStreamOggVorbis = bank.resource(ROOT+"idle_loop.ogg") as AudioStreamOggVorbis # 原循环音床。
	stream.loop=true;p._idle_audio.stream=stream;p._idle_audio.play()

## [param delta]推进原27秒循环；数值轨、脉冲、音效门槛均保持原公式。
static func advance(p: Node2D, bank: RefCounted, delta: float) -> void:
	var old: float = p.idle_clock # 上一待机时刻，防止一次性事件重复。
	p.idle_clock=fposmod(p.idle_clock+delta,27.)
	p._mesh.sample(p.idle_clock);p._idle_fx.clock=p.idle_clock;p._idle_fx.queue_redraw()
	var stress: float = p._idle_fx.pulse(p.idle_clock,22.05,1.08) # 原反应炉短时增亮包络。
	p._body_values(p.idle_clock,.15+.8*stress,0.,0.)
	for index: int in range(EVENTS.size()): # 原周期一次性事件索引。
		if old<=EVENTS[index] and p.idle_clock>EVENTS[index]:
			p._event_audio.stream=bank.resource(ROOT+SOUNDS[index]+".ogg");p._event_audio.play()
