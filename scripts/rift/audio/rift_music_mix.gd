## 正式裂隙的八小节母题；向量依次为 Bass、鼓、完整版、交响版的校准线性增益。
extends RefCounted

## 编码器输入的采样数与频率，避免把录屏帧率引入音乐时钟。
const PERIOD := 703511.0 / 48000.0
## 一个四分音符的实测秒数。
const BEAT := PERIOD / 32.0
## 鼓桥用同一解码相位贯穿非相干的交响版进出。
const BRIDGE := Vector4(0, 1, 0, 0)
## 完整版实测 -16.9 LUFS-I；模式总线校准至 -16 LUFS-I，保留声部相对电平。
const LOUDNESS_DB := 0.9
## 文件名顺序与增益向量对应；仅首次进入正式模式时解析。
const STEMS := ["rift_b", "rift_d", "rift_f", "rift_o"]
## 满编曲互斥；普通界面以 Bass 与不同份量的鼓区分。
const GAINS := {
	&"lobby": Vector4(1, 0, 0, 0), &"route": Vector4(1, .20, 0, 0),
	&"shop": Vector4(1, .35, 0, 0), &"forge": Vector4(1, .055, 0, 0),
	&"event": Vector4(1, .12, 0, 0), &"prep": Vector4(1, .70, 0, 0),
	&"battle": Vector4(0, 0, 1, 0), &"boss": Vector4(0, 0, 0, .99),
	&"win": Vector4(1, .18, 0, 0), &"loss": Vector4(1, 0, 0, 0),
	&"final": Vector4(1, 0, 0, 0)
}
