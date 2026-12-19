## 树脂投手四转二选一目录；正式地形配方仅由冻结事件构建。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_sapfling_spread": {
		"title":"延展性","summary":"树脂落地覆盖横向3格；与泥沼降临联动时覆盖3行5列。","plant_type":62,"tier":1,
		"effects":[{"kind":"sapfling_spread","extra_columns":1}]},
	"promotion_sapfling_viscosity": {
		"title":"高黏度","summary":"普通僵尸在树脂中减速70%。载具仍按机械阻滞的固定比例减速。","plant_type":62,"tier":1,
		"effects":[{"kind":"sapfling_viscosity","rate":0.3}]},
	"promotion_sapfling_solvent": {
		"title":"溶剂","summary":"本株树脂中的僵尸受到的伤害增加30%；同类临时易伤取最强值。","plant_type":62,"tier":2,
		"effects":[{"kind":"sapfling_solvent","fraction":0.3}]},
	"promotion_sapfling_mechanical": {
		"title":"机械阻滞","summary":"树脂也可减缓地面载具40%移速，并对其索敌；仍遵守原生免控、地面与阵营限制。","plant_type":62,"tier":2,
		"effects":[{"kind":"sapfling_mechanical","rate":0.6}]},
	"promotion_sapfling_trail": {
		"title":"拖泥带水","summary":"离开本株直接生成的树脂后，僵尸在经过的后续两格留下同样的树脂；派生树脂不再传播。","plant_type":62,"tier":3,
		"effects":[{"kind":"sapfling_trail","cells":2}]},
	"promotion_sapfling_seal": {
		"title":"封存","summary":"僵尸每累计接触封存树脂3秒，尝试禁锢2秒。重叠的树脂只计算一次接触时间，禁锢受目标韧性影响。","plant_type":62,"tier":3,
		"effects":[{"kind":"sapfling_seal","dwell":3.0,"seconds":2.0}]},
	"promotion_sapfling_echo": {
		"title":"琥珀回声","summary":"本株树脂中的僵尸受到实际伤害时，对同格及直接相邻树脂格内其他僵尸造成该次实际损失15%的伤害；经过正常承伤结算，不再次触发回声。","plant_type":62,"tier":4,
		"effects":[{"kind":"sapfling_echo","fraction":0.15}]},
	"promotion_sapfling_mire": {
		"title":"泥沼降临","summary":"可跨行锁定前方地面敌人，树脂落地覆盖3×3格；延展性额外扩展左右各一格。","plant_type":62,"tier":4,
		"effects":[{"kind":"sapfling_mire","rows":1,"columns":1}]},
}
