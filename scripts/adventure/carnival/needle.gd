## 从三份录音分别测出的节拍和灯控信号。第零拍是第一记四踩，滚奏、前奏都在负拍。
## 这些数据只驱动台上的表演，对战斗结算或真实音频没有反馈。
extends Resource

## 第一根小节线对应的拍号。两份节目乐从滚奏起，压轴乐从钢琴起。
@export_storage var pickup := -68
## 录音内首尾乐句重叠的切拍点。该拍开始，灯光重新跟随曲首。
@export_storage var reprise := 280
## 接回曲首的拍号，早于音频流真正的循环点。
@export_storage var call_beat := -64
## 每秒采样四十次。每组灯控数据含四个字节，键盘数据另存。
const HZ := 40
## 每四拍的时标，以万分之一秒计。局部插值保留尾段加速，跳转不丢拍。
@export_storage var bars := PackedInt32Array()
## 对应时标上的底鼓、镲片、铜管与琴键强度、起音强度，零至二百五十五。
@export_storage var stems := PackedByteArray()

## 每帧有低、高两个音区的十二个音级强度。由原录音频谱估算，用于琴键的物理行程，不当作曲谱。
@export_storage var register := PackedByteArray()

## 从 [param seconds] 取到左右乐池共用的帧序号。尾帧保留前一次可靠测量。
func key_index(seconds: float) -> int:
	return clampi(roundi(seconds*HZ)*24,0,maxi(0,register.size()-24))

## [param count] 为小节中的任意拍（可带小数）。返回从这份录音第一帧起的秒数。乐首前沿用第一小节速度。
func time_of(count: float) -> float:
	var pos := (count-pickup)*0.25 # 录音中的小节位置。
	var i := clampi(floori(pos),0,bars.size()-2) # 两端保持最近的小节速度。
	return lerpf(bars[i],bars[i+1],pos-i)*0.0001

## [param seconds] 按录音而非渲染帧定位，返回带小数拍的位置。末尾的交叠段使用曲首的拍长。
func count_at(seconds: float) -> float:
	var ticks := seconds*10000.0 # 录音坐标不取整，避免慢速摇镜阶梯感。
	var join := bars[(reprise-pickup)>>2] # 回接点总在小节线上。
	if ticks>=join:
		ticks = bars[(call_beat-pickup)>>2]+ticks-join
	var i := clampi(bars.bsearch(roundi(ticks))-1,0,bars.size()-2) # 常数规模的二分，不按帧追拍。
	return pickup+4.0*(i+inverse_lerp(bars[i],bars[i+1],ticks))

## 在 [param seconds] 两侧的灯控采样间插值。只在整首曲目静音时才由导播另外收灯。
func read(seconds: float) -> Vector4:
	var sample := maxf(0.0,seconds)*HZ # 每 25 毫秒一组。
	var index := mini(floori(sample)*4,stems.size()-8) # 保护末尾的音频缓冲块。
	return _sample(index).lerp(_sample(index+4),sample-floorf(sample))*(1.0/255.0)

## [param index] 为组首的字节偏移。返回分离的四路原始读数。
func _sample(index: int) -> Vector4:
	return Vector4(stems[index],stems[index+1],stems[index+2],stems[index+3])
