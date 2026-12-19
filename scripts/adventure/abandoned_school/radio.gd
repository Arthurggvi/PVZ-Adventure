## 废弃学校的实时收音机。以同一批 PCM 在设备速率的干声与降采样湿声之间混合。
extends RefCounted

## 每四帧取平均后送入单声道收音机，44100/48000 Hz 时为 11025/12000 Hz。
const DECIMATION := 4
## 降低三个半音后的频率倍率，分数延时变调保留原曲速度。
const PITCH := 0.8408964153
## 低、中、高频的包络拐点，按线性 PCM 峰值设置。
const KNEES := Vector3(0.083, 0.048, 0.029)
## 动态及随机故障每 32 个降采样帧更新一次目标，逐采样平滑。
const CONTROL_FRAMES := 32
## 收音机湿声补偿，补回部分频宽损失并为战斗瞬态留出余量。
const MAKEUP := 1.62

## 二阶低通或高通，共用同一 Butterworth 系数和单声道状态。
class Filter:
	## 归一化后的前馈系数，从当前采样到前两帧。
	var _b := Vector3.ZERO
	## 归一化后的两项反馈系数。
	var _a := Vector2.ZERO
	## 转置直接二型的两项延迟状态。
	var _z := Vector2.ZERO

	## [param rate] 和 [param cutoff] 为 Hz，[param high_pass] 选择阻带方向。
	func _init(rate: float, cutoff: float, high_pass: bool) -> void:
		var omega := TAU * cutoff / rate # 数字角频率。
		var c := cos(omega) # 归一化截止频率的余弦。
		var alpha := sin(omega) * sqrt(0.5) # Butterworth Q 值的带宽项。
		var b0 := (1.0 + c) * 0.5 if high_pass else (1.0 - c) * 0.5 # 分子对称端点。
		_b = Vector3(b0, -2.0 * b0 if high_pass else 2.0 * b0, b0) / (1.0 + alpha)
		_a = Vector2(-2.0 * c, 1.0 - alpha) / (1.0 + alpha)

	## 滤过 [param sample]，并保留本声道的历史状态。
	func tick(sample: float) -> float:
		var result := _b.x * sample + _z.x # 当前帧输出。
		_z = Vector2(_b.y * sample + _z.y - _a.x * result, _b.z * sample - _a.y * result)
		return result


## 本场独立随机数，故障与玩法随机流无关。
var _rng := RandomNumberGenerator.new()
## 降采样后的每秒采样帧数。
var _rate: float
## 时变变调的单声道历史缓冲。
var _delay := PackedFloat32Array()
## 延时缓冲的当前写指针。
var _write := 0
## 一个读窗覆盖的降采样帧数，另一个读窗错开半周期。
var _grain: float
## 两个读窗共用的归一化相位。
var _phase := 0.0
## 上一个降采样输出，用于还原到设备速率时的线性插值。
var _previous := 0.0
## 混音包络的当前湿声比例。
var _wet: float
## 平滑后的变调频率倍率与下一漂移目标。
var _pitch := PITCH
## 漂移目标倍率，围绕三个半音轻微摆动。
var _pitch_target := PITCH
## 到下一次漂移选点的音频秒。
var _drift_left := 0.0
## 剩余至下一次断讯的黑白音频秒。
var _fault_left: float
## 当前断讯的剩余音频秒。
var _drop_left := 0.0
## 断讯中剩余的音乐比例，噪声床独立于此包络。
var _drop_floor := 0.08
## 平滑后的信号包络。
var _signal := 1.0
## 电流噪声上个随机样本，用于去除低频积累。
var _noise := 0.0
## 轻微市电谐波的相位。
var _hum := 0.0
## 收音机带宽的两端约为 250 至 2200 Hz。
var _highpass: Filter
## 失真和底噪都经过扬声器端的 2200 Hz 低通。
var _lowpass: Filter
## 两个互补分频点的递推系数和滤波状态。
var _split_rate: Vector2
## 下分频点下方和上分频点下方的当前值。
var _split := Vector2.ZERO
## 三段峰值包络及每采样释放倍率。
var _levels := Vector3.ZERO
## 信号高峰衰减到原来的约 37% 所需的时间设为 90 毫秒。
var _release: float
## 三段平滑增益及目标增益，分别上抬弱音和压低强音。
var _gain := Vector3.ONE
## 上一控制步计算的线性增益目标。
var _gain_target := Vector3.ONE
## 下次动态及故障控制更新前剩余的降采样帧。
var _control_left := 1


## [param rate] 为设备采样率，[param wet] 为曲目起播时的收音机比例。
func _init(rate: float, wet: float) -> void:
	_rate = rate / DECIMATION
	_wet = wet
	_grain = 0.060 * _rate
	_delay.resize(ceili(_grain) + 4)
	_highpass = Filter.new(_rate, 250.0, true)
	_lowpass = Filter.new(_rate, 2200.0, false)
	_split_rate = Vector2(1.0 - exp(-TAU * 650.0 / _rate), 1.0 - exp(-TAU * 1320.0 / _rate))
	_release = exp(-1.0 / (0.09 * _rate))
	_rng.randomize()
	_fault_left = _rng.randf_range(2.6, 4.4)


## 原地混合 [param pcm]。设备速率的过渡插值使 [param target] 的步进不会产生咔声。
func render(pcm: PackedVector2Array, target: float) -> void:
	var step := 1.0 / (0.040 * _rate) # 过渡参数的最大每采样变化量。
	var audible := target > 0.5 # 只在湿声占主导时允许新的断讯。
	for i in range(0, pcm.size() - DECIMATION + 1, DECIMATION): # 每次生成一帧湿声和完整的设备采样组。
		var sum := pcm[i] + pcm[i + 1] + pcm[i + 2] + pcm[i + 3] # 先平均再抽取，抑制高频折返。
		var next := _tick((sum.x + sum.y) / (2.0 * DECIMATION), audible) # 单声道收音机采样。
		_wet = move_toward(_wet, target, step)
		if _wet > 0.0:
			var angle := _wet * PI * 0.5 # 等功率淡化，增益在交叠两端平顺进入。
			var dry := cos(angle) # 保留原曲的两声道。
			var wet := sin(angle) # 混合带限、变调后的声部。
			var wet_sample := _previous * wet # 本组插值起点。
			var advance := (next * wet - wet_sample) / DECIMATION # 每个设备帧的湿声变化量。
			for j in range(DECIMATION): # 原地保留干声的立体声和完整频宽。
				wet_sample += advance
				pcm[i + j] = pcm[i + j] * dry + Vector2(wet_sample, wet_sample)
		_previous = next


## 写入 [param sample] 并返回带限、受动态控制的湿声帧。[param audible] 决定是否累积断讯时钟。
func _tick(sample: float, audible: bool) -> float:
	_control_left -= 1
	if _control_left == 0:
		_update_controls(audible)
		_control_left = CONTROL_FRAMES
	_pitch = lerpf(_pitch, _pitch_target, 0.0018)
	_delay[_write] = sample
	_phase = fposmod(_phase + (1.0 - _pitch) / _grain, 1.0)
	var other := fposmod(_phase + 0.5, 1.0) # 第二读窗接过第一个窗口的回绕。
	var window := 0.5 - 0.5 * cos(TAU * _phase) # 互补的 Hann 窗消除回绕突变。
	var received := _highpass.tick(lerpf(_read(other), _read(_phase), window)) # 喇叭的低频截止及变调输出。
	_write = (_write + 1) % _delay.size()
	_split += (Vector2(received, received) - _split) * _split_rate
	var bands := Vector3(_split.x, _split.y - _split.x, received - _split.y) # 互补分频的三段总和等于输入。
	_levels = (_levels * _release).max(bands.abs())
	_gain = _gain.lerp(_gain_target, 0.009)
	var music := tanh(1.70 * MAKEUP * bands.dot(_gain)) / 1.70 # 推入软饱和，避免补偿增益抬高尖峰。
	_signal = move_toward(_signal, _drop_floor if _drop_left > 0.0 else 1.0, 1.0 / (0.020 * _rate))
	var noise := _rng.randf_range(-1.0, 1.0) # 低电平电流底噪，断讯时略增。
	var static_noise := (noise - 0.70 * _noise) * (0.011 + (1.0 - _signal) * 0.015) # 差分衰减低频底噪。
	_noise = noise
	_hum = fposmod(_hum + TAU * 300.0 / _rate, TAU)
	return _lowpass.tick(music * _signal + static_noise + 0.0025 * sin(_hum))


## 从 [param phase] 指定的分数延时位置线性读取，窗口循环不改变解码进度。
func _read(phase: float) -> float:
	var size := _delay.size() # 延时环形缓冲长度。
	var position := _write + size - 1.0 - phase * _grain # 回绕前的分数读指针。
	var index := int(position) % size # 相邻两帧中的较旧帧。
	return lerpf(_delay[index], _delay[(index + 1) % size], position - floorf(position))


## 按音频而非帧率推进随机故障。[param audible] 仅在偏黑白时允许开始新的断讯。
func _update_controls(audible: bool) -> void:
	var dt := CONTROL_FRAMES / _rate # 本控制步对应的音频秒数。
	_drift_left -= dt
	if _drift_left <= 0.0:
		_pitch_target = PITCH * _rng.randf_range(0.987, 1.013)
		_drift_left = _rng.randf_range(0.24, 0.78)
	_drop_left = maxf(0.0, _drop_left - dt)
	if audible:
		_fault_left -= dt
		if _fault_left <= 0.0:
			_drop_floor = _rng.randf_range(0.06, 0.20)
			_drop_left = _rng.randf_range(0.07, 0.14)
			_fault_left = _rng.randf_range(3.0, 5.8)
	_gain_target = Vector3(_compression(_levels.x, KNEES.x), _compression(_levels.y, KNEES.y), _compression(_levels.z, KNEES.z))


## 对 [param envelope] 在 [param knee] 两侧做有界的上行与下行压缩。
func _compression(envelope: float, knee: float) -> float:
	var ratio := knee / maxf(envelope, 0.0001) # 目标幅度与实际包络之比。
	return clampf(pow(ratio, 0.58 if ratio < 1.0 else 0.33), 0.42, 2.45)
