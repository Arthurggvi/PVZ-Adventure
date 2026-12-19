# 原生优化采集汇总

生成时间：2026-12-03T02:24:13.735276+00:00

主表分位数沿用 report.frame_ms 的逐帧间隔；取三轮分位点中位数。post_draw 完整周期另用于 mean、阶段和补步。

## accept_ 三轮重复组

| 变体/模式 | 有效/记录 | 三轮同源数据完整 | post_draw mean ms | report P50 ms | report P95 ms | report P99 ms | 主线程单核占比 |
|---|---:|---|---:|---:|---:|---:|---:|
| baseline/fixed | 3/3 | 是 | 24.989 | 24.770 | 28.617 | 29.936 | 93.9% |
| baseline/free | 3/3 | 是 | 32.812 | 32.485 | 37.787 | 40.742 | 92.4% |
| final/fixed | 3/3 | 是 | 22.903 | 22.884 | 26.006 | 27.992 | 92.1% |
| final/free | 3/3 | 是 | 27.202 | 27.331 | 32.885 | 35.991 | 92.2% |

各单次结果（探索与验收标签分列，未合并样本）：

| 标签 | 组别 | 可汇总 | 周期/物理步/补步 | post_draw mean ms | report P95 ms | 固定逻辑 | 其他 Godot CPU增量 s |
|---|---|---|---:|---:|---:|---|---:|
| accept_baseline_fixed01 | acceptance | 是 | 299/299/0 | 24.989 | 28.595 | 一致 | 0.750 |
| accept_baseline_fixed02 | acceptance | 是 | 299/299/0 | 25.007 | 28.617 | 一致 | 0.828 |
| accept_baseline_fixed03 | acceptance | 是 | 299/299/0 | 24.978 | 28.688 | 一致 | 0.688 |
| accept_baseline_free01 | acceptance | 是 | 241/479/238 | 33.070 | 38.309 | 不适用 | 0.609 |
| accept_baseline_free02 | acceptance | 是 | 249/480/231 | 32.043 | 37.118 | 不适用 | 0.953 |
| accept_baseline_free03 | acceptance | 是 | 243/479/236 | 32.812 | 37.787 | 不适用 | 1.062 |
| accept_final_fixed01 | acceptance | 是 | 299/299/0 | 22.754 | 25.877 | 一致 | 0.891 |
| accept_final_fixed02 | acceptance | 是 | 299/299/0 | 22.903 | 26.006 | 一致 | 0.625 |
| accept_final_fixed03 | acceptance | 是 | 299/299/0 | 23.264 | 26.428 | 一致 | 0.859 |
| accept_final_free01 | acceptance | 是 | 293/481/188 | 27.255 | 32.924 | 不适用 | 0.828 |
| accept_final_free02 | acceptance | 是 | 294/480/186 | 27.202 | 32.885 | 不适用 | 0.984 |
| accept_final_free03 | acceptance | 是 | 295/480/185 | 27.091 | 32.844 | 不适用 | 0.531 |
| baseline_fixed_01 | exploration | 是 | 299/299/0 | 24.954 | 28.785 | 一致 | 2.031 |
| baseline_free_01 | exploration | 是 | 252/480/228 | 31.727 | 37.978 | 不适用 | 1.031 |
| coalesced_all_fixed_01 | exploration | 是 | 299/299/0 | 24.130 | 27.285 | 一致 | 0.516 |
| coalesced_all_free_01 | exploration | 是 | 281/479/198 | 28.434 | 33.770 | 不适用 | 0.812 |
| coalesced_fixed_01 | exploration | 是 | 299/299/0 | 24.480 | 27.763 | 一致 | 0.859 |
| coalesced_free_01 | exploration | 是 | 261/478/217 | 30.515 | 36.109 | 不适用 | 0.719 |
| combined_fixed_01 | exploration | 是 | 299/299/0 | 22.635 | 25.898 | 一致 | 0.906 |
| combined_free_01 | exploration | 是 | 291/480/189 | 27.476 | 32.504 | 不适用 | 1.203 |
| combined_impact_fixed_01 | exploration | 是 | 299/299/0 | 22.753 | 26.017 | 一致 | 0.734 |
| combined_impact_free_01 | exploration | 是 | 294/480/186 | 27.142 | 32.865 | 不适用 | 0.859 |
| fixed_primitives_fixed_01 | exploration | 是 | 299/299/0 | 23.553 | 27.220 | 一致 | 0.734 |
| fixed_primitives_free_01 | exploration | 是 | 270/479/209 | 29.573 | 35.603 | 不适用 | 0.859 |
| impact_fixed_01 | exploration | 是 | 299/299/0 | 25.036 | 28.690 | 一致 | 0.875 |
| impact_free_01 | exploration | 是 | 251/478/227 | 31.766 | 37.212 | 不适用 | 0.953 |
| primitive_fixed_01 | exploration | 是 | 299/299/0 | 24.814 | 28.435 | 一致 | 0.812 |
| primitive_free_01 | exploration | 是 | 251/479/228 | 31.821 | 36.757 | 不适用 | 0.938 |
| rank_fixed_01 | exploration | 是 | 299/299/0 | 24.977 | 28.535 | 一致 | 1.109 |
| rank_free_01 | exploration | 是 | 252/478/226 | 31.672 | 37.112 | 不适用 | 0.969 |

## 口径与未完成项

- 外部 CPU 窗口与精确完整周期不同；单核占比不能与阶段墙钟相减。
- report.frame_ms 与完整 post_draw 周期的边界、样本数不同；JSON 分别保留统计与 baseline 差值，不混用两类分位数。
- 其他 Godot 增量覆盖整个 runner（含预热），不证明它在稳态窗口中的精确重叠；仅单侧出现的进程增量未知。
- 内存峰值保留引擎 bytes 计数；系统可用内存只有起止值，不能称为进程 RSS 峰值。
- JSON 保留原始 frame_ms、三层重绘分布、逻辑逐项差异、census、输入 SHA、variant 来源和 phase audit。
- 未就绪/非性能报告目录：0；细节见 JSON。
