## 返听与提词。沿用导播的录音、字幕和发话信号，动作打断台词时同时切掉声道与剩下的分句。
extends RefCounted

## 全场现用的词本与呼吸轴。
const ScriptBook := preload("res://scripts/adventure/carnival/libretto.gd")
## 提词器的音素时钟。
const Prompter := preload("res://scripts/adventure/carnival/prompter.gd")
## 正常节目与压轴共用一个控制台，引用随战场销毁。
var desk: Node
## 当前唯一的提词器。
var words: Prompter
## 每一段无录音时的目标时长；空数组交给音素时钟。
var spans: Array = []
## 表情号。愤怒和勉强赔笑的唇片不同。
var face := 0
## 台词与下一段闲谈之间的换气时间。
var breath := 0.0
## 观众喊叫或怒吼时的全脸重音记号。
var stress := false

## 绑定 [param booth] 的声道和演员，不复制剧本与录音字典。
func patch(booth: Node) -> void:
	desk = booth
	words = booth.speech

## 闭麦，终止所有尚未轮到的分句。只在确实有在读台词时通知中断。
func clear() -> void:
	desk._end_line(true)
	desk.film.subtitle("")
	desk.band.speak(null)
	desk.house.mouth = 0
	desk.cues.time = 0.0
	breath = 0.0

## 可以临时接话时返回真。发力音和受击音都不抢一条已经开始的对白。
func room() -> bool:
	return words.key.is_empty() and breath<=0.0

## 插入 [param code]，按 [param mood] 配唇。只有 [param cut] 的决定性动作可以打断已经开始的对白。
## [param slots] 是首演无干音时的各个分句秒数。真正录音接手时按校准的音节和切分点演出。
func say(code: StringName, mood := 0, cut := false, slots: Array = []) -> bool:
	if not cut and not room():
		return false
	if not words.key.is_empty():
		clear()
	spans = slots
	face = mood
	_open(code,0)
	return true

## [param code] 的第 [param part] 段。跨段整条不重复播放。
func _open(code: StringName, part: int) -> void:
	var slot := float(spans[part]) if part<spans.size() else 0.0 # 可按乐句摊分无声时间。
	words.start(code,part,desk.takes,desk.syllable_starts,slot,desk.segment_starts)
	desk._elapsed = 0.0
	desk._onset = -1.0
	desk.cues.time = 0.0
	if words.offset==0.0:
		desk.band.speak(words.recording)
	else:
		desk._advance_take(0.0)
	desk.line_started.emit(words.key,words.text,words.duration)

## [param dt] 为不受战斗倍速影响的实秒。[param artist] 在台上时留空，换到棋盘的同一格接手唇片。
func advance(dt: float, artist: Sprite2D) -> void:
	breath = maxf(0.0,breath-dt)
	if not words.key.is_empty():
		desk._advance_take(dt)
		if desk.cues.time>=words.duration:
			var id := words.line # 结束通知之后提词器会重置编号。
			var next := words.segment+1 # 同一条干音的下一切点。
			var count: int = ScriptBook.LINES[id].size() # 最后一句说完才真正闭麦。
			var left: float = desk.cues.time-words.duration # 串联语速保持，不积累逐帧舍入误差。
			desk._end_line(false)
			if next<count:
				_open(id,next)
				if words.recording==null:
					desk.cues.time = left
			else:
				breath = 0.57 if str(id).begins_with("AC") else 0.37
				desk.cues.time = 0.0
	var talking := not words.key.is_empty() # 休止时保留全身画稿里的表情。
	var mouth := words.sample(desk.cues.time) if talking else 0 # 原生分段音素。
	desk.film.subtitle(words.caption() if talking else "")
	desk.house.mouth = mouth
	stress = talking and mouth==1 and face in [6,9,10]
	desk.house.screen.accent = stress
	if artist!=null:
		artist.speak(mouth,face if talking else desk.house.expression,stress)
