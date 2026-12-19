## 空中支援的演出交接时序。画质不会改变预警、实弹或运输舰的时刻。
extends RefCounted

## 云海有三批竖直发射。
const SKY_WAVES := 3
## 指天后第一批开始点火的战斗秒。
const SKY_FIRST := 0.055
## 相邻两批的点火间隔，单位为战斗秒。
const SKY_WAVE_GAP := 0.36
## 同批从左至右铺开的最长额外延迟。
const SKY_LATERAL_GAP := 0.23
## 用于避免同时点火的最长随机延迟。
const SKY_JITTER := 0.05
## 所有远层弹头完成升空所用的最长单发时长。
const SKY_LONGEST_FLIGHT := 1.86
## 从发令起计算，所有背景弹头完成升空的保守截止时刻。
const SKY_CLEAR := SKY_FIRST + (SKY_WAVES - 1) * SKY_WAVE_GAP + SKY_LATERAL_GAP \
	+ SKY_JITTER + SKY_LONGEST_FLIGHT
## 余烟仍会升散。空出一拍后，实弹才开始切入。
const REAL_ENTRY := SKY_CLEAR + 0.085
## 从发令到首弹命中的战斗秒。留约三秒供玩家拦截已经入场的实弹。
const FIRST_IMPACT := 6.05
