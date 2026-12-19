## 战斗中的剪辑表。共享主持人的计时与麦克风，只能在上层换画幅，绝不接管战斗机位或输入。
extends RefCounted

## 声音、台面、嘴型和观众席均借用同一场演出。
const Blocking := preload("res://scripts/adventure/carnival/blocking.gd")
## 当前舞台，演员在舞台中线而非另贴在镜头前。
const Theatre := preload("res://scripts/adventure/carnival/theatre.gd")
## 乐池发出道具和观众的声音。
const Band := preload("res://scripts/adventure/carnival/orchestra.gd")
## 正在发声的段号，含插入的无声表演。
const Prompter := preload("res://scripts/adventure/carnival/prompter.gd")
## 现场调度，负责两次台词间的走位。
var cast: Blocking
## 麦克风与效果声。
var pit: Band
## 圆台与观众。
var stage: Theatre
## 在一段表演中单调递增。切段从首次曝光重新计算。
var u := 0.0
## 上次曝光的相对位置，用于补齐漏掉的拟音。
var previous := -1.0
## 绝对曝光格，支持离线录制和音频时钟的跳帧。
var tick := 0
## 用于倒放与撞镜的拍点，不含上一拍。
var age := 0.0
## 声轨换段时同步清零，用于在重播片里使用绝对秒数。
var _previous_age := -1.0

## [param troupe] 与主编排共享同一个控制台，不续持战斗生命周期。
func setup(troupe: Blocking) -> void:
	cast = troupe
	pit = cast.band
	stage = cast.stage

## 入拍。空拍的时长可以为零，由总控跳过。
func cut() -> void:
	previous = -1.0
	_previous_age = -1.0

## [param words] 给出台词和声轨长度，[param move] 是哑剧动作，[param time] 是实际播到的秒数。
func expose(words: Prompter, move: StringName, time: float) -> void:
	age = time
	tick = floori(age*24.0)
	u = clampf(age/maxf(0.001,words.duration),0,1)
	stage.strip.clear()
	stage.relay.closeup.clear()
	stage.relay.draft = 0.0
	stage.trucks.clear()
	cast.camera.afterimage()
	stage.lamps.cue = &""
	stage.relay.outrage = 0
	stage.relay.insert = false
	stage.relay.tie = 0.0
	stage.relay.take = &""
	stage.relay.u = u
	sample(words,move)
	previous = u
	_previous_age = age

## 子表按 [param _words] 的编号或 [param _move] 写镜头表，不移动播放头。
func sample(_words: Prompter, _move: StringName) -> void:
	pass

## 本段首次越过 [param target] 时返回真。停帧不重复执行音效。
func hit(target: float) -> bool:
	return previous<target and u>=target

## 真实时间首次越过 [param target] 秒时返回真。回放电机不跟着说话速度走。
func at_second(target: float) -> bool:
	return _previous_age<target and age>=target

## [param drive] 控制两块屏幕的共同反冲。按 [param sound] 选拟音，[param level] 是分贝，[param pitch] 只改变道具的速度。
func strike(drive: float, sound: StringName, level := -7.5, pitch := 1.0) -> void:
	stage.relay.jolt(drive)
	stage.impact = maxf(stage.impact,drive*0.69)
	if sound==&"shutter":
		stage.stalls.snapshot(0)
	pit.fx(sound,level,pitch)

## 台下突然发现摄影机后还有一位观众。[param seconds] 控制凝视的时长，[param side] 为起哄的方向。
func catch_you(seconds: float, side := 0) -> void:
	stage.stalls.stare(seconds,side)
	pit.fx(&"turn",-7.8,0.92 if side==0 else 1.08)

## [param key] 由画谱选片，[param point] 是原画上的眼睛或嘴，[param lens] 依次为倍率、滚转与曲率。
## [param span] 只改变上层斜切口，[param slant] 取正斜或反斜，最大宽度会裁在台口。
func slice(key: StringName, point: Vector2, lens: Vector3, span := 1.26, slant := 1.0) -> void:
	stage.strip.panel(slant,span)
	stage.strip.expose(key,point,lens,stage.mouth,tick)

## 用右侧人像摄影机放大单张 [param key]。取景中心 [param point] 和焦段 [param lens] 沿用宽银幕口型。
## 左侧有现场节目的时候，只占用右侧屏幕。
func portrait(key: StringName, point: Vector2, lens: Vector3) -> void:
	stage.relay.take = &"portrait"
	stage.relay.closeup.expose(key,point,lens,stage.mouth,tick)

## [param track] 是转播机位，[param cursor] 是卷内时间，[param zoom] 是指向现场的倍率，[param pen] 是油笔进度。
## [param counter] 为非负时，在另一屏改用不同的放映时刻，支持一正一反。
func replay(track: StringName, cursor: float, zoom: float, pen := 0.0, counter := -1.0) -> void:
	stage.relay.take = track
	var tape := stage.relay.tape # 同一卷底片在投影前分别取样，避免第二次采集。
	tape.wind(0,cursor,zoom,pen)
	tape.wind(1,counter if counter>=0 else cursor,1.27*zoom,pen*0.87)

## [param beat] 从蓄力到松口。合嘴帧只影响嘴片，整张画稿不随每个音节来回跳。
func scream(beat: float) -> void:
	stage.relay.take = &"jab"
	stage.relay.outrage = 1 if beat<0.24 else 2

## [param where] 为一次发作的局部进度。先留一拍认清对象，再只给一次定格。
func tantrum(where: float) -> void:
	var part := clampf(where,0.0,1.0) # 短句到句尾要把视线交还圆台。
	stage.relay.take = &"aside"
	if part<0.22 or part>=0.74:
		return
	var snap := 1.0-smoothstep(0.22,0.32,part) # 只给入画两三格的形变，停稳后仍按字开口。
	slice(&"howler",Vector2(0.501,0.583),Vector3(1.17+0.18*snap,0.046,0.48),1.03,-1.0)
	stage.strip.burst(0.34,0.42*snap,0.0)

## [param where] 为一口笑声的进度。先忍再笑，留台上人物自己收住，双屏不跟着切三次。
func cackle(where: float) -> void:
	var part := clampf(where,0,1) # 由调用者决定在哪个字上笑出声。
	stage.relay.take = &"aside"
	if part>=0.29:
		portrait(&"laugh",Vector2(0.506,0.58),Vector3(1.12,-0.058,0.26))
