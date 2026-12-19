# 原生CPU诊断证据索引

本目录配套`../native_cpu_diagnosis_20261203.md`。所有结果属于2026-12-03的冻结密集战斗夹具，不能与不同版本、渲染器或负载的历史数字混作A/B。

## 直接阅读

| 文件 | 用途 |
|---|---|
| `final_numerical_evidence.md/json` | v1/v2未profile重复组、完整周期账本、消融与事件匹配 |
| `capture_semantics_audit.md/json` | 官方通用/visual profiler覆盖、计时与GPU语义、精确源码依据 |
| `draw_rebuild_evidence.md/json` | 六组官方引擎正文计时、重复重建边界、完整性与行为对照 |
| `native_attribution.md/json` | 四组原生墙钟栈，函数族、交集、外部DLL祖先与采样质量 |
| `native_attribution_v4.md/json` | 第一轮有模块枚举空窗的原生观察，保留其限制 |
| `native_attribution_v5.md/json` | 第二轮移出周期刷新并预热后的原生观察，保留头部覆盖和展开截断限制 |
| `diagnosis_interpretation_review.md` | 预算模型、补步、消融上界、GPU和历史外推的独立复核 |
| `v3_audit.json` | 六组官方正文计时及两轮符号构建共14次运行的原始边界复算 |
| `run_index.json` | 所有尝试、状态、文件大小/摘要、失败与组别 |
| `artifact_manifest.json` | 本目录交付内容与压缩证据包摘要 |
| `cleanup_record.json` | 归档后保留的必要源件与本轮临时目录清理记录 |

## 原始证据与工具

`raw_evidence.zip`保存各run的原始`report/status/command`、游戏日志、逐击记录、原始通用profiler和原生栈、离线符号映射。原始失败与不匹配样本一并保留；不完整的累计profile_total不会被改写成有效结果。

`diagnostic_sources.zip`保存实际使用的探针、覆盖层、快照安装脚本、运行器历史版本、采样器与自测/审阅记录。GDScript仅在隔离工程加载，未接入正式场景。v3是探针/输入版本；运行器rev4采集六组正文与第一轮原生组，rev5调整原生采样器预热及模块刷新间隔。它们是两套版本号，不要混淆。

`analysis_tools/`保存只读复算器。`run_diagnosis_v4_captured.py`是rev4实际源码，`run_diagnosis.py`是后续rev5；分析六组正文时不要把后者哈希倒填成旧运行器身份。脚本中的原始绝对路径保留采集时环境，不应直接在正式工程运行。

## 复现顺序

1. 在新的独立目录取项目冻结HEAD `58670f1111f46780b467e72a79eabdf46fb2b4ca`；不要回退正在施工的工作区。
2. 用`source_manifest.json`核对逻辑/资源输入。冻结版本中有7062份未跟踪输入、约241 MB；唯一压缩源件保留在`D:\Dev\PvZ\_review\native_diagnosis_20261203\untracked_inputs_58670f11.zip`，其摘要和成员见存储/清理记录。
3. 用官方4.7.2完成导入，按历史安装脚本重建探针和对应版本覆盖层。v1/v2的复用导入缓存当时未独立做起始哈希；v3完整输入清单包含导入缓存，前后33329份文件一致。后续复现若清单不符，必须作为新基线处理。
4. 给runner中的`root/out/exe`配置新的独立路径，不复用已有run目录。固定组`fixed`执行300步，自由组`free`测量8秒；所有组串行。`both_visual`仅为改变画面的诊断消融。
5. 先运行无通用profiler的官方引擎组，再独立运行profiler/原生采样组；不要同时打开两种侵入式采集，也不要与编译、其他基准或视频处理负载并跑。
6. 原生符号只能用于精确SHA匹配的诊断可执行文件。该引擎、源码发布包、最小解析工具与构建记录保留在本轮`_review`目录；按清理记录给出的新路径传入`--engine`，不可拿它解析官方二进制RVA。
7. 对原始JSON运行只读复算器。原生窗按`context_perf_ns`裁掉检测标记两端各50ms，仍需报告首段未覆盖、采样间隔及展开截断；不能把栈命中比例转为独占CPU毫秒。

正文计时复算示例：

```bash
python analysis_tools/analyze_redraw_timing.py <run>/report.json --out <new-analysis-directory>
python analysis_tools/native_diagnosis_audit.py <run>/report.json --frames
```

原生地址复算使用`symbolize_native.py`，参数依次是`native_stacks.json`、精确引擎、llvm-symbolizer和全新输出目录。该工具核对引擎SHA，并比较RVA与首选映像地址解析。编译器不同、无LTO及可选模块差异均在`build_binary_identity.json`中列出。

## 验收边界

34次正常完成的诊断运行不等于完整功能/发行验收；首次不完整快照尝试被排除，固定视觉消融02事件不匹配，profile停止汇总溢出保留，第二次自由原生组存在环境竞争风险。没有新开R5正式合入或R6施工，没有自动push，没有修改正式玩家档，也没有运行全套回归测试。
