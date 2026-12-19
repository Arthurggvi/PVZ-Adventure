## 《辉煌》的实际录音包络。四轨分别是底鼓、铜管与人声、碎拍和重音瞬态；循环完全跟随播放器。
extends Resource

## 离线分析的采样频率，单位帧/秒。
@export var frequency: int = 30
## 每帧按低、中、高、冲击的顺序存四个八位量，播放时不在音频总线新增效果。
@export var channels: PackedByteArray

## [param at] 是歌曲播放时间。片尾跨到第一帧作平滑插值。
func sample(at: float) -> Vector4:
	var count := channels.size() >> 2 # 有效音乐帧数。
	if count == 0:
		return Vector4.ZERO
	var cursor := fposmod(at * frequency, float(count)) # 正负偏移均按乐曲长度环绕。
	var index := floori(cursor) # 相邻采样点中的前一帧。
	return _key(index * 4).lerp(_key(((index + 1) % count) * 4), cursor - index) / 255.0


## [param offset] 为四路合并后的字节起点。
func _key(offset: int) -> Vector4:
	return Vector4(channels[offset], channels[offset+1], channels[offset+2], channels[offset+3])
