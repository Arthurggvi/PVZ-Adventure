## 墓碑吞噬者四阶转职书，属性与运行时效果共用冻结配方。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_grave_rest": {"title":"安息","summary":"吞噬速度增加50%，吞噬期间无敌。","plant_type":12,"tier":1,"effects":[{"kind":"grave_rest"}]},
	"promotion_grave_memory": {"title":"回忆","summary":"冷却减半，阳光消耗减少50。","plant_type":12,"tier":1,"effects":[{"kind":"stat","stat":"cooldown","final_multiplier":0.5},{"kind":"stat","stat":"sun_cost","flat":-50}]},
	"promotion_grave_solar": {"title":"阳光转化","summary":"成功吞噬后额外生产125阳光。","plant_type":12,"tier":2,"effects":[{"kind":"grave_solar"}]},
	"promotion_grave_rich": {"title":"大富翁","summary":"成功吞噬后额外掉落5枚金币，每局最多1000枚。","plant_type":12,"tier":2,"effects":[{"kind":"grave_rich"}]},
	"promotion_grave_recycle": {"title":"植物回收","summary":"可吞噬植物并返还其阳光费用的两倍，触发吞噬词条。","plant_type":12,"tier":3,"effects":[{"kind":"grave_recycle"}]},
	"promotion_grave_cleanup": {"title":"清理服务","summary":"可吞噬剩余总生命低于500的敌方僵尸，成功后本卡下一次种植冷却翻倍，触发吞噬词条。","plant_type":12,"tier":3,"effects":[{"kind":"grave_cleanup"}]},
	"promotion_grave_living": {"title":"大变活人","summary":"成功吞噬后在可用原格生成同星级、随机四转路线的植物。","plant_type":12,"tier":4,"effects":[{"kind":"grave_living"}]},
	"promotion_grave_dead": {"title":"大变死人","summary":"成功吞噬后在原地生成随机五阶魅惑僵尸。","plant_type":12,"tier":4,"effects":[{"kind":"grave_dead"}]},
}
