## 阴霾的六种战场事件只占用正式波次名额。以波号编排，慢打或暂停不会漏掉下一组前兆。
extends RefCounted

## 引信决定破坏范围、音色和是否留下封坑。
enum Round { AIR, FIELD, PACK, GRENADE, FUEL }
## NONE 为空档或普通接战，后六种互斥。
enum Event { NONE, RAID, CHARGE, GAS, LIGHT, BARRAGE, DROP }
## 先交代枪线和火线，再逐步拉开前后两条战线。每十波后的第一波都减员整顿。
const EVENTS := {
	4:Event.LIGHT, 7:Event.GAS, 10:Event.RAID,
	13:Event.DROP, 16:Event.BARRAGE, 20:Event.CHARGE,
	23:Event.LIGHT, 26:Event.DROP, 30:Event.RAID,
	33:Event.BARRAGE, 36:Event.CHARGE, 40:Event.GAS,
	43:Event.DROP, 46:Event.BARRAGE, 50:Event.CHARGE,
	53:Event.GAS, 56:Event.LIGHT, 60:Event.RAID
}
## 三列编队现身前留出的警笛和远航时间。过境、机影、音轨和投弹共用同一零点。
const APPROACH := 5.68
## 第一枚重弹的爆心时刻，单位秒。
const IMPACT := APPROACH+4.65
## 岗位数字与步兵 Job 一致。普通接战轮换两翼，避免每波定时呼叫电台或军哨。
const PLATOONS := ["0100101030010","10401003001200","1020001310010","0310011001200","50100130200100","00410120030100"]
## 以原生兵种的生命组件承受伤害，装甲车等同两个普通巨人。
const HEALTH := [600,585,1140,531,796,567,6000,1050]
## 军官与电台在队尾。装甲车从更深的雾里赶上步兵。
const STEP := [1.08,1.04,.88,1.22,.79,.83,2.28,1.74]

## [param wave] 从一计数，查询缺省哨位。
static func event(wave: int) -> Event:
	return EVENTS.get(wave,Event.NONE)

## [param wave] 的先遣分队按 [param rank] 依次到场，[param night] 调整续战编制。
static func role(wave: int,rank: int,night: bool) -> int:
	var roster: String = PLATOONS[(wave+int(night)*3)%PLATOONS.size()] # 除专项装备外主要是普通步兵。
	match event(wave):
		Event.RAID:
			roster = "01400131002001031020100" if wave<60 else "61004203110700210310010"
		Event.CHARGE:
			roster = "660010010010010010010010" if wave<50 else "66601001010010010010100"
		Event.GAS:
			roster = "7701001001300101" if wave<40 else "77701003001012001103"
		Event.LIGHT:
			roster = "211001100" if wave<20 else "21211021000100110"
		Event.BARRAGE:
			roster = "5500100100130100" if wave<40 else "5550010013012001"
		Event.DROP:
			roster = "00010210010130001"
		_:
			if wave<=3 and not night:
				roster = ["00","100","010"][wave-1]
			elif wave%10==1:
				roster = "00100010010"
			elif wave<10:
				roster = "4100010" if wave==8 else "100310"
	return int(roster[rank%roster.length()])

## [param job] 的基准血量，每面旗帜换一批新军，[param wave] 决定加固程度，[param night] 为续战增量。
static func health(job: int,wave: int,night: bool) -> int:
	if job==6:
		return HEALTH[job]
	var reinforce := floorf((wave-1)/10.)*.081 # 分段提升，旗后小波靠人数减压。
	return roundi(HEALTH[job]*(1.+reinforce)*(1.37 if night else 1.))
