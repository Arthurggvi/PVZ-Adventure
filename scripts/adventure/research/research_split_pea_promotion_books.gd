## 裂荚射手四阶转职书：每阶分别强化前头或后头，可自由混选。
extends RefCounted

## 增弹按每轮总数累计，攻速与每阶25阳光增量沿用全物种共用属性聚合。
const BOOKS: Dictionary = {
	"promotion_split_pea_k": {"title":"K","summary":"前方每轮子弹数增加1（额外子弹造成70%伤害），阳光消耗+25。","plant_type":29,"tier":1,"effects":[{"kind":"split_pea_volley","front":1,"rear":0},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_2": {"title":"2","summary":"后方每轮子弹数增加1（额外子弹造成70%伤害），阳光消耗+25。","plant_type":29,"tier":1,"effects":[{"kind":"split_pea_volley","front":0,"rear":1},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_kk": {"title":"KK","summary":"前方每轮子弹数增加1（额外子弹造成70%伤害），攻速增加20%，阳光消耗+25。","plant_type":29,"tier":2,"effects":[{"kind":"split_pea_volley","front":1,"rear":0},{"kind":"stat","stat":"attack_rate","percent":0.2},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_22": {"title":"22","summary":"后方每轮子弹数增加2（额外子弹造成70%伤害），攻速增加10%，阳光消耗+25。","plant_type":29,"tier":2,"effects":[{"kind":"split_pea_volley","front":0,"rear":2},{"kind":"stat","stat":"attack_rate","percent":0.1},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_kkk": {"title":"KKK","summary":"前方每轮子弹数增加1（额外子弹造成70%伤害），攻速增加20%，阳光消耗+25。","plant_type":29,"tier":3,"effects":[{"kind":"split_pea_volley","front":1,"rear":0},{"kind":"stat","stat":"attack_rate","percent":0.2},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_222": {"title":"222","summary":"后方每轮子弹数增加2（额外子弹造成70%伤害），攻速增加10%，阳光消耗+25。","plant_type":29,"tier":3,"effects":[{"kind":"split_pea_volley","front":0,"rear":2},{"kind":"stat","stat":"attack_rate","percent":0.1},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_kkkk": {"title":"KKKK","summary":"前方每轮子弹数增加2（额外子弹造成70%伤害），攻速增加20%，阳光消耗+25。","plant_type":29,"tier":4,"effects":[{"kind":"split_pea_volley","front":2,"rear":0},{"kind":"stat","stat":"attack_rate","percent":0.2},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
	"promotion_split_pea_2222": {"title":"2222","summary":"后方每轮子弹数增加3（额外子弹造成70%伤害），攻速增加10%，阳光消耗+25。","plant_type":29,"tier":4,"effects":[{"kind":"split_pea_volley","front":0,"rear":3},{"kind":"stat","stat":"attack_rate","percent":0.1},{"kind":"stat","stat":"sun_cost","flat":25.0}]},
}
