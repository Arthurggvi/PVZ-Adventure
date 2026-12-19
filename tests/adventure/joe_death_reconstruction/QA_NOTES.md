# V6 隔离预览：审片与 AV 记录

**状态：V6 final/continue 已完成录制；两名独立审片者在已审关键帧中均未保留 blocking 项；两份 AV 报告均 passed=true。** 本记录对应独立 preview.tscn，生产死亡 hook、真实战斗接续和战斗性能仍未验收。

## 录制证据

原生日志 stage_final_v6.log、stage_continue_v6.log 分别记录 JOE_SCORE_END frames=240 / 150，均 lights=0；两档 JOE_NATIVE_DEPTH 都为3740、owner_absolute=true。原生 final 相机保护报告 violations=0。最终文件枚举和 ffprobe 同样确认240/150帧、30 fps、8.000/5.000秒。

外层 PowerShell 框架曾因打印引号错误显示 frames=0。该外层文本不作为帧数证据；采用原生 SCORE_END、打包器严格枚举与 ffprobe。V6 两个进程 exit0，不为此重复录制。

## 视觉观察与边界

以下来自两名独立审片者和主代理的具体检查记录：

| 检查材料 | 观察 |
| --- | --- |
| final 的 stage_contact_v2.jpg 与由原PNG转出的 review_0138.jpg | 135/138帧（4.5/4.6秒）胸口相连的宽压力面可见，没有长轴激光；V4的硬直线封顶与斜切护盾边界已消失。 |
| final 144/150帧（4.8/5.0秒） | 退光后头、胸、骨盆、衣摆与肢体仍可读。 |
| continue 的 review_0081.jpg、review_0116.jpg（2.7/3.8667秒） | Joe的脸发、胸核、肩甲位于John裙甲前，John仍可辨；右缘约x1048/1066，约18像素余量，没有身体截断。棋盘和HUD保持固定。 |
| final contact04（4.5秒）的 source/full/mobile 三联 | full保留了原帧主体与压力面的主要视觉；mobile存在可见的压缩纹理损失，作为轻量版本提供，不声明像素无损。 |
| V10裸身参考检查0.01/0.97秒 | 踝圈连接与脚底接地已检查。右小腿外仍有约6×10屏幕像素的少量游离源像素；不声称零瑕疵。 |

V6使用原Joe累计Canvas层3740；continue不靠换lane改变John/Joe关系。两名普通演员临时安排到原lane的col7/6，结束后归还原global_position。植物攻击禁用、普通僵尸移动暂停，演员和援军另有处理租约。因此这些受控画面不支持对自然AI、真实战斗负载、帧时或生产结算的结论。

## 编码与音轨实测

完整机器报告随源码保存：[av_final.json](docs/av_final.json)、[av_continue.json](docs/av_continue.json)。四份MP4均为H.264/AAC、48 kHz立体声；full为1066×600、AAC128k，mobile为854×480、AAC96k。

| 文件 | 字节数 | 秒 / 帧 | 样本峰值 dBFS | 4倍重采样峰值估计 dBFS | 五窗最低相关 | 最大采样偏移 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Joe_Final_full.mp4 | 5903585 | 8 / 240 | -1.6224 | -1.5744 | 0.991365 | 0 |
| Joe_Final_mobile.mp4 | 880528 | 8 / 240 | -1.9257 | -1.8216 | 0.977988 | 0 |
| Joe_Continue_full.mp4 | 3788780 | 5 / 150 | -2.1966 | -2.1486 | 0.987861 | 0 |
| Joe_Continue_mobile.mp4 | 553802 | 5 / 150 | -2.3563 | -2.2967 | 0.982952 | 0 |

四份编码音轨的样本削波计数与4倍重采样过载计数均为0。后者是采样间过载估计，不冒充专用标准表的认证true-peak测量。brace、restrike、main、ground、poweroff五个窗口相对各自源OGG的相关峰均为0采样偏移。

相关对齐不等于逐样本振幅相同。continue源OGG最大峰在2.7110417秒，full编码后的最大峰在2.7207917秒，mobile在2.7104375秒；有损编码改变了局部振幅最大点，五窗相关仍均为0 lag。

**AV结果证明编码音轨与源OGG没有测得的整窗位移，不能宣称声音与画面“0毫秒同帧”。** 视觉时刻由score与30 fps采样决定：continue主爆事件为2.6500秒，首次可见采样为2.6667秒；final主爆为4.4000秒。画面观察按上表列出的具体关键帧解释。

两条Continue MP4已通过私有分块回传，逐块和整文件SHA-256与远程编码原文件一致。完整文件身份和检查阈值在AV JSON中；视频和审片图另行交付，不混入源码安装目录。

## 工程范围

- 当前入口仍是隔离preview.tscn，依赖原PVZ-Adventure工程与Godot4.7.2。
- canonical pose04、刚性机械臂腿/靴、rig_hinges校正、13份材质及8+5接收分组属于本次实现。
- 未把此次预览接入生产死亡钩子，没有据此验收真实战斗性能、击杀统计、奖杯或通关流程。
- D1蓝图与旧QA是历史资料，当前交付状态以本记录、对应AV JSON和本次源码manifest为准。
