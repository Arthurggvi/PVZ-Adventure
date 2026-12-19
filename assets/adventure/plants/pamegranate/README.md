# 机枪石榴 Machine Gun Pomegranate
原版来源：官方中文版 4.3.0 Android 安装包 plant2.rsb.smf 的 PlantPamegranate_1200/Common/Audio。
普通本体保留原版 PAM 的 idle、idle2、idle3、attack，剔除 custom 装扮槽。原动作第29帧 begin_fire，原始散射 PAM 第0、2、4、6、8、10帧出现六颗实色种子，方向及本体对应嘴唇位置由构建工具自动计算。单粒种子与拖尾从原始图集提取，命中动画来自原始 PAMEGRANATE_BULLET_HIT，攻击声为 Wwise Play_Plant_Pamegranate_Attack。
公开图鉴 https://plantsvszombies.wiki.gg/wiki/Machine_Gun_Pomegranate 记录325阳光、5秒冷却、300生命、2秒攻速、75伤害和2×3范围；3.9.4提高基础伤害45至75。适配为每枚75伤害、前方两格末边缘及相邻行的物理散射；每枚精确内部伤害、速度、碰撞盒和射程仍未得到原版数值表直接证实。以真实场景尺度调整飞行速度与纵横比，并将原始攻击的水平根位移压缩至 20%，保留竖向跳跃和相对分层动作；嘴唇挂点同步重算，以避免前冲直接穿过近距目标。原银行未确定普通命中事件名，沿用工程通用命中音效。
只完成普通攻击及合成配方登记，不含大招、装扮、转职和关卡掉落。卡面由原版无装扮待机帧渲染。
