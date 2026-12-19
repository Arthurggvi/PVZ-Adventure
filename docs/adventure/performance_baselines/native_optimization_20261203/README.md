# 本轮证据索引

主交付记录：../native_optimization_20261203.txt。正式运行源码已按 final_source_identity.json 接入；完整 P5/R5 GPU 姿态代理未合入。

- `optimization_analysis.json`、`optimization_summary.md`：30 次性能采集；只有 12 个 accept_ 样本进入三轮前后中位数。主表使用 report.frame_ms，完整 post_draw 阶段另列。
- `raw_evidence.zip`：39 次有界运行的原报告、命令、日志、逐击记录及少量 PNG。两次严格像素失败和两次 impact 检查器失败全部留存。
- `reproduction_sources.zip`：实际 runner、分析器、原始/候选源码和隔离 overlay；其 `local_review_sources.tar.xz` 保存本地独立审阅及各探针历史版本。执行源码以顶层 runner/、overlay/、candidates/ 为准；历史文件只用于追溯。
- `final_source_review.md`、`final_evidence_review.md`：独立源码与原始结果复算。`p5_review.md` 是旧 R5 片段处置依据。
- `integration_decision.json`：明确保留 strict FAIL，并给出本设备/输入中有界 FP16 颜色精度接受及负向指标。
- `runtime_input_verification.json`：18,552 份逻辑源与 14,783 份导入缓存全量核验；`formal_integration.json` 是六份已测源的正式接入 SHA 与新 UID 来源。
- `archive_identity.json`：归档与每一成员 SHA；`cleanup_record.json` 记录本轮临时数据清理。提交号通过该目录的 Git 历史定位。

旧未跟踪输入继承此前诊断的独立归档，本轮只有原本未跟踪的 torchwood_charge_ledger.gd.uid 为新增输入备份，未暂存该无关文件。项目总交接与其外部原件原先已分离且内容不同；本轮未修改两者，交接更新放在性能权威协议中。

复现时先恢复冻结 d8ced098 源与必要未跟踪输入、校验清单，再使用同一官方 4.7.2 引擎及新的隔离输出目录。不要直接在玩家 user:// 或正式工程执行探针。每轮150秒、每份日志8MiB，串行运行并记录竞争进程；性能窗口不做GPU读回或侵入式profile。原始输出只能追加，不能用新通过覆盖旧失败。
