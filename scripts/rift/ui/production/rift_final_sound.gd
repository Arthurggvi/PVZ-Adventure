## 终局的短音符与木桌拟音。所有声部走已有 SFX，总线设置仍由游戏持有。
extends Node

## 用少量声部容纳结算尾音、和弦及下一件实物。
const VOICES := 6
## 四拍输入由较安静的音区逐级抬高。
const COUNT_NOTES := [0,2,4,7]
## 金币到高档生长剂，使用同一组和声音色。
const PRIZE_NOTES := [5,9,12,16]
## 个位至万位的止动音符，依次解决到亮的高音。
const DIGIT_NOTES := [0,4,7,9,12]
## 计数声和落桌声复用温室路线的真实拟音。
var _foley: RiftRouteSound
## 独立声部各自保留音高，避免改写仍在响的前一件奖品。
var _voices: Array[AudioStreamPlayer] = []
## 声部轮转下标。
var _cursor: int
## 真正破纪录时的落印底音。
var _stamp: AudioStreamPlayer

## 布置有界的本页声部，准备短衰减铃音。
func _ready() -> void:
	_foley = RiftRouteSound.new()
	add_child(_foley)
	var tone: AudioStream = load(RiftRouteConfig.ART+"final_chime.ogg") as AudioStream # 小型原音预先合成，不和进场争用主线程。
	for index: int in VOICES: # 独立音符同时有效的上限。
		var voice := AudioStreamPlayer.new() # 音高各自设定。
		voice.bus = &"SFX"
		voice.stream = tone
		add_child(voice)
		_voices.append(voice)
	_stamp = AudioStreamPlayer.new()
	_stamp.bus = &"SFX"
	_stamp.stream = load("res://assets/rift/ui/commerce/v3/sfx/stamp.ogg") as AudioStream
	_stamp.volume_db = -11.0
	add_child(_stamp)

## [param offsets] 以基音为零的半音差，[param level] 分贝。逐个占用空闲或最早的声部。
func _note(offsets: int, level: float) -> void:
	var voice: AudioStreamPlayer = _voices[_cursor % VOICES] # 固定池，操作频率不增加节点数。
	_cursor += 1
	voice.stop()
	voice.pitch_scale = pow(2.0,float(offsets)/12.0)
	voice.volume_db = level
	voice.play()

## [param index] 当前分项，[param points] 本拍的有符号贡献。扣分使用较软较低的声部。
func count(index: int, points: int) -> void:
	_foley.cue("flip",-17.0,1.12+index*.07)
	_note(COUNT_NOTES[index] if points>=0 else COUNT_NOTES[index]-3,-17.0 if points>=0 else -21.0)

## [param index] 当前分项，[param progress] 累加比例。短拟音间隔由计分时间轴控制。
func tick(index: int, progress: float) -> void:
	_foley.cue("hover",-24.0,.92+index*.06+progress*.22)

## 纸套接住相片或收回印件的近场纸声。
func sleeve() -> void:
	_foley.cue("flip",-11.0,.87)

## [param index] 从零开始的分数位数。每一格同时有机械止动和更高的铃音。
func digit(index: int) -> void:
	_foley.cue("hover",-19.0,1.02+index*.09)
	_note(DIGIT_NOTES[mini(index,DIGIT_NOTES.size()-1)],-14.8+index*.72)

## [param record] 仅真正破纪录时叠加印章和高音；普通成绩也有明确的和声落点。
func total(record: bool) -> void:
	_foley.cue("slam",-12.0)
	_note(0,-13.0)
	_note(7,-14.5)
	_note(12,-12.4)
	_note(16,-16.0)
	if record:
		_stamp.play()
		_note(24,-17.0)

## [param tier] 零为金币，一级起为生长剂。高档增加泛音与力度。
func reward(tier: int) -> void:
	_foley.cue("materialize",-18.0+float(tier),1.0+tier*.11)
	_note(PRIZE_NOTES[tier],-11.0+tier*.92)
	if tier>0:
		_note(PRIZE_NOTES[tier]+7,-21.0+tier)
	if tier>=2:
		_note(PRIZE_NOTES[tier]-12,-20.0)

## 跳分时停止剩余计数声；新一拍使用独立的总分和揭奖和声。
func end_count() -> void:
	for voice: AudioStreamPlayer in _voices: # 停止被跳过的分项尾音，时钟回调已取消。
		voice.stop()
