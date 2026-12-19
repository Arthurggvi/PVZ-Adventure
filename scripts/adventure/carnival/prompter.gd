## 按录音编号工作的提词器。字幕与近景、全身共用一个音节游标。
## 未交付的录音只计算时长与口型；以后可按 take 覆写逐字起点，保持原片表演速度。
extends RefCounted

## 保留桌面文案编号，长台词在语义停顿处分成连续镜头。
const Book := preload("res://scripts/adventure/carnival/libretto.gd")
## 标点也占用曝光格。长横线保留上个元音，省略号立即闭嘴。
const PAUSES := {"，":0.16,"。":0.24,"！":0.14,"？":0.22,"、":0.13,"…":0.25,"—":0.18,"~":0.23,"：":0.18,"·":0.022}
## 韵母到原画表的映射。
const VOWELS := {"A":1,"I":2,"O":3,"E":4,"U":5}
## 本次逻辑台词号，对应整句。
var line: StringName
## 当前台词内从零起的镜号，便于道具卡在同一句里的分段进出。
var segment := 0
## 每段唯一录音键，单段即台词号，多段为「台词号_两位段号」。
var key: StringName
## 当前整行字幕，不用打字机干扰读台词。
var text := ""
## 本次干音，可能覆盖多个镜头。默认空。
var recording: AudioStream
## 该镜头在连续干音上的入点。大于零时不得重新播放或逐段 seek。
var offset := 0.0
## 本条完整时长，单位秒。
var duration := 0.0
## 无声预演的字符－口型序列，保留闭口标点。
var _symbols := ""
## 逐字起点，末尾再附一个闭口点。
var _starts := PackedFloat32Array()
## 当前已经发出的音节，可在横线延长上一音。
var _held := 0
## 游标只在同一段内向前移动。
var _cursor := -1

## [param code] 和 [param part] 指定逻辑行与零起分段，返回实际应使用的独立录音编号。
static func recording_key(code: StringName, part: int) -> StringName:
	return code if Book.LINES[code].size()==1 else StringName("%s_%02d"%[code,part+1])

## [param code] 对应剧本编号，[param part] 为从零起的分段。[param takes] 只引用完成的真实录音。
## [param markers] 存放该段每字起始秒和最后闭口秒，[param seconds] 可给默剧等短拍定长。
## [param segments] 按逻辑编号给出整条干音里每段起点及可选的最终切断点。
func start(code: StringName, part: int, takes: Dictionary, markers: Dictionary, seconds := 0.0, segments := {}) -> void:
	reset()
	line = code
	segment = part
	if line == &"":
		duration = seconds
		return
	key = recording_key(line,part)
	var entry: Array = Book.LINES[line][part] # 文字和对应的标点／发音提示。
	text = entry[0]
	_symbols = entry[1]
	_starts = _meter(code,_symbols)
	var time := _starts[-1] # 每个镜头保留收尾呼吸。
	duration = maxf(time+0.22,0.97)
	if line == &"P03":
		duration = 0.87
	elif line == &"W04" and part==2:
		duration = 0.59
	elif line == &"X02" and part==1:
		duration = time+0.12 # 先给出完整的标点轴，再从真正的「傻」字起点量切口。
	elif line == &"W03":
		duration = 1.4
	elif line in [&"ST03",&"ST04"]:
		duration = 3.62
	elif line==&"RE06":
		duration = 0.41
	elif line==&"RE10":
		duration = 1.42
	elif line == &"ST05":
		duration = 1.48
	elif line == &"ST06":
		duration = 0.47
	if line in [&"AC01",&"AC02",&"AC05",&"AC06"]:
		duration = 0.34
	elif line==&"AC11":
		duration = 2.37
	elif line==&"AC12":
		duration = 1.26
	if seconds>0:
		duration = seconds
	recording = takes.get(line) as AudioStream
	if recording != null and recording.get_length()>0.0:
		var points := _cuts(segments.get(line,PackedFloat32Array()),recording.get_length()) # 整句只入场一次。
		offset = points[part]
		duration = points[part+1]-offset
	else:
		recording = takes.get(key) as AudioStream
		if recording != null and recording.get_length()>0.0:
			duration = recording.get_length()
		else:
			recording = null
	var supplied: PackedFloat32Array = markers.get(key,PackedFloat32Array()) # 允许按真实波形精校音节。
	if _valid(supplied):
		_starts = supplied
	elif line==&"W03" and recording==null:
		_starts = PackedFloat32Array([0.03,0.27,0.55,0.86,1.32,1.37,1.4])
	elif recording != null or seconds>0.0 or time>duration+0.24:
		for i: int in _starts.size(): # 未标注时按整段长度适配，绝不改变录音速度。
			_starts[i] *= duration/(time+0.12)
	if key==&"X02_02" and (recording==null or _valid(supplied)):
		duration = minf(duration,_starts[text.find("傻")]+0.112) # 只留三格，随即啸叫。未标字的干音以录音棚交付的尾切为准。

## 由 [param code] 的语气和带标点的 [param symbols] 推算每个口型的开始时间。
func _meter(code: StringName, symbols: String) -> PackedFloat32Array:
	var rate := _reading_rate(code) # 台词的语速变化和角色的情绪一致。
	var time := 0.081 # 切到脸后先给两格吸气。
	var points := PackedFloat32Array() # 供初排和分段估时共用。
	for i: int in symbols.length(): # 全角标点和字的切分均以字表为准。
		var letter := symbols[i] # 小写的唇音多留很短的闭合。
		points.append(time)
		var d := float(PAUSES.get(letter,rate)) # 单字正常曝光长度。
		# 电话里听完母亲的反问再看自己，走到谢幕也只给失态留半拍。
		if key==&"X10_03" and letter=="…":
			d = 0.49
		if key in [&"E02_02",&"P05",&"X17_02"] and letter=="…":
			d = 0.36
		if code==&"I05" and letter=="…":
			d = 0.486 # 等全场救她，冷场时间在 CV 导入后由实际音节接管。
		if key==&"O00_05" and letter=="？":
			d = 0.475 # 故意等观众接麦。真实录音优先读取交付的音节点。
		if i>0 and letter==symbols[i-1] and letter in ["！","？"]:
			d = 0.055
		if letter.to_upper() in VOWELS:
			if i%4==0:
				d *= 1.08
			if i+1 == symbols.length() or symbols[i+1] in PAUSES:
				d *= 1.15
		time += d
	points.append(time)
	return points

## 在 [param length] 秒的同一条录音内验收 [param cuts]。未校轴时按各句预演时间预分镜，绝不切碎音频。
func _cuts(cuts: PackedFloat32Array, length: float) -> PackedFloat32Array:
	var parts: Array = Book.LINES[line] # 以整条对白为单位分镜。
	if cuts.size()==parts.size():
		cuts = cuts.duplicate()
		cuts.append(length)
	if cuts.size()==parts.size()+1 and cuts[0]==0.0 and cuts[-1]<=length+0.001:
		var valid := true # 非法入点不能让节目无限停在一帧。
		for i: int in range(1,cuts.size()): # 不接受重叠或反向片段。
			if not is_finite(cuts[i]) or cuts[i]<=cuts[i-1]:
				valid = false
				break
		if valid:
			return cuts
	var marks := PackedFloat32Array([0.0]) # 估算出每次切镜的时刻。
	for piece: Array in parts: # 各段长度不一，省略号和拖音有自己的时长。
		marks.append(marks[-1]+_meter(line,piece[1])[-1]+0.22)
	var scale := length/marks[-1] # 曝光格随声音缩放。
	for i: int in range(1,marks.size()): # 保持首格为零。
		marks[i] *= scale
	return marks

## [param code] 选择无声预演的语速。实际录音保留演员的重音和停顿。
func _reading_rate(code: StringName) -> float:
	if code in [&"E01",&"E02",&"N01",&"AW01",&"AW02",&"P05",&"X07"]:
		return 0.183
	if code in [&"B01",&"B03",&"B04",&"B06",&"B20",&"B22",&"B26"]:
		return 0.127
	if code in [&"X09",&"X10"]:
		return 0.129 if segment<=1 else 0.161
	if code in [&"S01",&"S04",&"M01"]:
		return 0.116
	if code in [&"W01",&"W02",&"P06",&"X11",&"K04",&"R24",&"RE04",&"S02",&"S03",&"S05",&"S06",&"K02",&"K07",&"R39",&"M02"]:
		return 0.128
	return 0.153

## [param data] 需包含完整的一行起点和一个闭口点。漏字或乱序则回退到自动节拍。
func _valid(data: PackedFloat32Array) -> bool:
	if data.size()!=_starts.size() or data.is_empty() or data[0]<0.0 or data[-1]>duration+0.01:
		return false
	for i: int in range(1,data.size()): # 不能出现倒放和负时长字。
		if data[i]<=data[i-1] or not is_finite(data[i]):
			return false
	return is_finite(data[0])

## [param seconds] 是实际发声时间，返回一张嘴片。齿音的接触、圆唇和闭唇均为离散曝光。
func sample(seconds: float) -> int:
	if line in [&"AC11",&"AC12"]:
		var pant := floori(seconds*13.5) # 逃跑一长两短，濒败吸气到一半突然停住。
		return [0,5,3,3,2,0,4,1,2,4,1,0][pant%12] if line==&"AC11" else [0,0,3,5,0,4,1,1,0,4,1,2,2,0,3,5,0][clampi(pant,0,16)]
	if line in [&"RE06",&"RE10"]:
		var breath := clampi(floori(8.0*seconds/maxf(0.01,duration)),0,7) # 无词吸气和清嗓的闭合点。
		return [0,5,3,3,3,5,0,0][breath] if line==&"RE06" else [5,5,0,4,2,0,4,0][breath]
	if line in [&"ST03",&"ST04"]:
		var bar := floori(seconds*16.0/maxf(0.01,duration)) # 即兴哼唱只在乐句尾吸气。
		return [5,5,3,3,0,5,3,0,5,5,5,0,3,3,5,0][clampi(bar,0,15)]
	if line in [&"ST05",&"ST06"]:
		return 5
	if _symbols.is_empty() or seconds<_starts[0] or seconds>=_starts[-1]:
		return 0
	while _cursor+1 < _symbols.length() and seconds>=_starts[_cursor+1]:
		_cursor += 1
		var last := _symbols[_cursor].to_upper() # 瞬间跳过的格子也要更新延音。
		if last in VOWELS:
			_held = int(VOWELS[last])
	if _cursor<0:
		return 0
	var here := _symbols[_cursor] # 唇音与韵母的相位。
	if line==&"W03" and _cursor>=2 and _cursor<=3:
		return 1
	if here in ["—","~"]:
		return _held
	if not here.to_upper() in VOWELS:
		return 0
	var progress := inverse_lerp(_starts[_cursor],_starts[_cursor+1],seconds) # 使用真实音频时间对齐每一音节。
	if here==here.to_lower() and progress<0.29:
		return 0
	if progress<0.23:
		return 6 if _held in [2,4] else (5 if _held==3 else 4)
	if progress>0.77 and (_cursor+1==_symbols.length() or not _symbols[_cursor+1] in ["—","~"]):
		return 0 if _cursor%2==0 else (5 if _held==3 else 2)
	return _held

## 返回光标刚经过的字符下标，负数表示吸气或没有对白。
func letter() -> int:
	return _cursor

## [param index] 是含标点的字符下标，返回在本录音段中的相对位置，无轴时回到起点。
func position_of(index: int) -> float:
	if _starts.is_empty() or duration<=0.0:
		return 0.0
	return clampf(_starts[clampi(index,0,_starts.size()-1)]/duration,0.0,1.0)

## 字幕在停顿处换行，避免读者提前看见包袱。录音轨和对外发出的完整台词不拆。
func caption() -> String:
	if Book.PUNCH.has(key):
		var start := 0 # 字符区间的起点。
		for pivot: int in Book.PUNCH[key]: # 每个断点都和录音口型游标一起走。
			if _cursor<pivot:
				return text.substr(start,pivot-start)
			start = pivot
		return text.substr(start)
	return text

## 停止或切段时归还所有口型，不会留下上段最后一字。
func reset() -> void:
	line = &""
	segment = 0
	key = &""
	text = ""
	recording = null
	offset = 0.0
	_symbols = ""
	duration = 0.0
	_starts = PackedFloat32Array()
	_held = 0
	_cursor = -1
