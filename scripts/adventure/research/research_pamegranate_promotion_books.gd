## 机枪石榴八项正式转职目录。
extends RefCounted

## 四阶各两项，按冻结出战事件安装。
const BOOKS: Dictionary = {
	"promotion_pamegranate_capacity": {
		"title": "弹药扩容",
		"summary": "每轮额外发射4枚全伤种子。",
		"plant_type": 58,
		"tier": 1,
		"effects": [
			{
				"kind": "pamegranate_capacity"
			}
		]
	},
	"promotion_pamegranate_fragment": {
		"title": "破片弹",
		"summary": "每枚主弹实伤后分裂3枚20%伤害破片，继承弹药，排除原受害者。",
		"plant_type": 58,
		"tier": 1,
		"effects": [
			{
				"kind": "pamegranate_fragment"
			}
		]
	},
	"promotion_pamegranate_coldfire": {
		"title": "冷焰弹药",
		"summary": "交替施加2秒灼烧与2点无附伤冻结值。",
		"plant_type": 58,
		"tier": 2,
		"effects": [
			{
				"kind": "pamegranate_coldfire"
			}
		]
	},
	"promotion_pamegranate_bio": {
		"title": "生化弹药",
		"summary": "交替施加原生感电与3秒中毒。",
		"plant_type": 58,
		"tier": 2,
		"effects": [
			{
				"kind": "pamegranate_bio"
			}
		]
	},
	"promotion_pamegranate_barrage": {
		"title": "弹幕压制",
		"summary": "每枚主弹追加两枚40%伤害种子，间隔0.12秒。",
		"plant_type": 58,
		"tier": 3,
		"effects": [
			{
				"kind": "pamegranate_barrage"
			}
		]
	},
	"promotion_pamegranate_infection": {
		"title": "交叉感染",
		"summary": "主弹实伤时，目标已有的每类异常各有25%概率追加对应弹药。",
		"plant_type": 58,
		"tier": 3,
		"effects": [
			{
				"kind": "pamegranate_infection"
			}
		]
	},
	"promotion_pamegranate_arsenal": {
		"title": "无限军火库",
		"summary": "本株实际击杀增加每轮1枚种子，最多额外24枚。",
		"plant_type": 58,
		"tier": 4,
		"effects": [
			{
				"kind": "pamegranate_arsenal"
			}
		]
	},
	"promotion_pamegranate_disaster": {
		"title": "四重灾变",
		"summary": "四类弹药混装，二转选定弹药权重翻倍；每类活跃异常使本株灼烧与中毒跳伤增加50%，最高3倍。",
		"plant_type": 58,
		"tier": 4,
		"effects": [
			{
				"kind": "pamegranate_disaster"
			}
		]
	}
}
