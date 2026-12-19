# 两个共享效果层的_draw重建计时：六组证据

本报告分析既有三组fixed和三组free输入，没有新运行Godot、没有修改业务或绘制实现。

## 核心结果

均值以完整postdraw周期数加权；P95是各模式三次运行的P95中位数。时间均为ms/完整周期。

| 模式 | 完整周期 | 正文均值 | 正文P95中位数 | 较早正文均值 | 较早正文P95中位数 | 最终正文均值 | 较早/正文 |
|---|---:|---:|---:|---:|---:|---:|---:|
| fixed | 897 | 0.902205 | 1.278000 | 0.373829 | 0.676000 | 0.528376 | 41.435% |
| free | 763 | 1.197452 | 1.750000 | 0.677501 | 1.218000 | 0.519952 | 56.579% |

| 模式/层 | 正文均值 | 较早正文均值 | physics均值 | idle均值 | calls/周期 | 正文/周期墙钟 | 较早/周期墙钟 |
|---|---:|---:|---:|---:|---:|---:|---:|
| fixed/torchwood_pass_visual | 0.528913 | 0.235149 | 0.235149 | 0.293764 | 1.692308 | 2.131% | 0.948% |
| fixed/cactus_effect_layer | 0.373292 | 0.138680 | 0.138680 | 0.234612 | 1.501672 | 1.504% | 0.559% |
| fixed/combined | 0.902205 | 0.373829 | 0.373829 | 0.528376 | 3.193980 | 3.636% | 1.507% |
| free/torchwood_pass_visual | 0.707211 | 0.421299 | 0.421299 | 0.285912 | 2.233290 | 2.256% | 1.344% |
| free/cactus_effect_layer | 0.490241 | 0.256202 | 0.256202 | 0.234039 | 1.912189 | 1.564% | 0.817% |
| free/combined | 1.197452 | 0.677501 | 0.677501 | 0.519952 | 4.145478 | 3.819% | 2.161% |

## 每次运行

| 运行 | 完整周期 | 正文均值 | 较早正文均值 | 正文P95 | 较早正文P95 | 保留/纳入行数 |
|---|---:|---:|---:|---:|---:|---:|
| timer_fixed01 | 299 | 0.908167 | 0.376602 | 1.288000 | 0.676000 | 959/955 |
| timer_fixed02 | 299 | 0.897963 | 0.371288 | 1.278000 | 0.665000 | 959/955 |
| timer_fixed03 | 299 | 0.900485 | 0.373599 | 1.272000 | 0.678000 | 959/955 |
| timer_free01 | 256 | 1.191906 | 0.673184 | 1.702000 | 1.113000 | 1061/1057 |
| timer_free02 | 253 | 1.188818 | 0.670929 | 1.750000 | 1.218000 | 1051/1047 |
| timer_free03 | 254 | 1.211642 | 0.688398 | 1.841000 | 1.251000 | 1062/1059 |

## 完整性与事件一致性

- 六组overflow、foreign-thread事件、阶段无效周期、计时周期排除均为0；剔除记录只来自首尾不完整帧。
- 全窗口原draw信号和计时行按(process_frame,physics_frame,kind)核对完全一致，缺失和额外调用均为0。
- 两类各连接一个CanvasItem。全部完整周期均为零或多次physics正文，随后恰一次最终idle正文；较早idle正文为0。
- 三组fixed的trace_sha256、完整HP数组、shots=961、hits=4022彼此一致，并与ab_full_fixed01逐字段一致。
- fixed轨迹摘要：`4e0ef35898f4407dc2a3ff3f5203a0ebcc88c682c24a246484fe70605cbd3e1b`；HP规范JSON摘要：`d5111a227f605c6f06b57d7df2b569c76c749a262837d49e0d7d801f484d6c56`。
- 轨迹核对的是报告内trace_sha256；本次未重新计算原始battle_trace文件摘要。
- free三组只汇总观测成本分布，不宣称事件匹配；其shots、hits和物理步数保留在JSON。

## 可解释边界

- 这些数字包围两个原_draw正文，包含其同步原生绘图命令；不是总渲染CPU，也不是线程独占CPU计时。时钟还可能包含调度等待。
- 没有包围queue_redraw调度、CanvasItem回调清除旧命令、draw信号派发、效果寿命更新、后续渲染服务和GPU执行。
- 较早正文是窄范围的重复工作候选。它不是已实现收益，也不是整个潜在改动收益的严格上界：回调外成本可能同时变化，最终一次正文成本也可能变化。
- 多次_draw表示画布命令重建次数；不能据此推定GPU绘制次数等倍增加。
- 周期墙钟份额只作量级定位，不解释为总CPU占比；不与不同窗口的Windows线程CPU读数直接相除。
- 三次重复是描述性证据，不提供收益预测或统计置信区间；未实施重建合并。

## 版本与输入

Runner revision=4，profile=false，native_sampling=false，ablation=full。
本地与远端runner逐字节摘要一致：`3149d41b7785670564a1fddeba8945d9c076b2b3040f4ed4b7b1559618131255`。引擎路径见各status输入，为stock Godot 4.7.2。

| 输入 | SHA-256 |
|---|---|
| ab_full_fixed01/report.json | `050973a1d2d2248017f78dbf7bacdfb017000da1d05ded919e431d255590e3de` |
| timer_fixed01/report.json | `33925603d309ba501f1fd3a00e998cda3eab6fd6eb4733878a7565c0ed439119` |
| timer_fixed01/status.json | `ba4fc4457ec3df5230be4c56161c9f90bb800776aa539a0d2daa5d1f41fe3268` |
| timer_fixed01_draw/summary.json | `e5861d99b6cf9a2621179510d6243c6501062b2be68b1fc58b0ba171fac3c05c` |
| timer_fixed01_draw/cycles.csv | `80a174ac449a23080513cee5b886e068023caa2b615834b16d5cc595d6d76756` |
| timer_fixed02/report.json | `f97229c26ae23d77805dd6f1d80d2a4d50d41499b61ce1ff029fbf13c2231c15` |
| timer_fixed02/status.json | `05f10fb5f7cb4d82021f1ed8c014e8fdce0a41f516d280dedc62c83c9722e77e` |
| timer_fixed02_draw/summary.json | `76b9d195737c482a98b8808ad66881e077a977acca1d77850bd4230e5d80da9a` |
| timer_fixed02_draw/cycles.csv | `665555bf7d84782225bc57e6da37491e6d03786d971020e81b54b63b1f640216` |
| timer_fixed03/report.json | `db3dad8913f32e7d13feefcc155f412d13d424c0e1d1211e3aaeb75d150693e8` |
| timer_fixed03/status.json | `86b4584757daae7c090c55a734fa4446cb37ed51c4b56492b7e414285ebe9540` |
| timer_fixed03_draw/summary.json | `6650437a1544e4d9f1cd0b17f21fddde76d4c0bd8869fea0cb116e2e9a913cde` |
| timer_fixed03_draw/cycles.csv | `613ef5e049a2333ecf1036214f8a886ccb844f196724657b850bb6c54f96c027` |
| timer_free01/report.json | `5be73de411be85e5086c3a9941febcdd9571cbd063b89e5723e5b5540d086004` |
| timer_free01/status.json | `f2ce8a312995e7f5d9324141308fab4ffee256becf8e3276364e788fe43a4230` |
| timer_free01_draw/summary.json | `ba849a16e8c8b2adf327379ab81ce302eccb6adb7d37e5735a2882b38fb43072` |
| timer_free01_draw/cycles.csv | `6b45ee09bb586b0439bb5194ccd81b04468d99571f810cfcc82e2b1733e60ce7` |
| timer_free02/report.json | `edd8caebb7db0d9ba8909c5f2ed0c765a2e0311e0792df4c971088e42693be43` |
| timer_free02/status.json | `7fba75aaf199d3eac127b64299ccfe122187b69ba40b2add085ee121fbbb1cb7` |
| timer_free02_draw/summary.json | `c3b87708b6104943a13efcda48bc3f6c4505cfade2c54d2596ac2b21a22b51e0` |
| timer_free02_draw/cycles.csv | `ff6f3f5875de21a362c65bae7951f987ee1fb826397cf0c7c61f1e234edfaac2` |
| timer_free03/report.json | `6a2e10ccce0e484b6d4dd325e2fb267e995d8e52e793e4a6b9df957b845a457c` |
| timer_free03/status.json | `41c61b038f9e3176c2a1b2064535cdf348d7aeeedb39f498fa1e8ae275c7a85b` |
| timer_free03_draw/summary.json | `a2061950e66243b93c34f4e71a4a38461a01b89e184cd147c08e877dbdcc8ba7` |
| timer_free03_draw/cycles.csv | `58c8ee5e6bd1e26ed31e053baf5dc3a6adde292784a00c176555f09d3fdfc8fd` |

## 重放

原始报告、status、逐组summary和逐周期CSV保存在draw_rebuild_replay/inputs；同目录保存本次汇总脚本和runner源码。

```bash
cd draw_rebuild_replay
python build_draw_rebuild_evidence.py --root inputs --runner runner/run_diagnosis.py --out ../draw_rebuild_replayed
```
