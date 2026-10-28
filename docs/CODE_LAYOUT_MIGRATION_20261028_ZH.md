# 目录整理交付：2026-10-28

按原目录方案完成本地迁移。论文、统计公式、候选 grid、主 prediction 方法及科学阈值均未修改。正式资格适配 P1 和资源前置条件仍然存在，真实 winner 仍为 NULL。

## 结构和兼容入口

50 个原实现文件迁入 `R/common`、`R/design`、`R/simulation`、`R/calibration`、`R/validation` 与 `development/{debug,pilots,preflight}`。13 个旧 loader 路径保留；新增干净的 `R/load_trial_runtime.R`，加载完整 trial 和重复/汇总能力，不加载 debug builder 或 pilot controller。

15 个运行/检查脚本的实现迁入 `scripts/run`、`scripts/verify`，原路径保留薄兼容入口。安装和 audit restore 工具保留原位；`tests/` 继续独立存放自动检查。

新增 `R/source_manifest.R`，显式登记全部 66 个主实现/development R 文件，并按 design、simulation、calibration、validation、production、all 声明来源覆盖。正式入口只加载主流程；旧 `load_simulation.R` 兼容入口仍提供原 debug input builder。

只抽出一个共用纯函数：`summarize_pilot_runtime()` 从 debug pilot 移到 `R/simulation/simulation_runtime.R`，函数 AST 完全相同。正式 validation 不再为了获取它而加载 debug controller。4 个来源辅助函数按新路径整理；其他函数的计算结构未改动。

## 实际检查

使用 `/opt/homebrew/bin/Rscript`：

| 项目 | 结果 |
|---|---|
| 目录、loader、来源及函数结构检查 | 759 项通过；14 个 loader 分别在新 R 进程中加载，阻止随机抽样及 `set.seed`，RNG 不变 |
| 原函数保留 | 330 个原顶层函数全部保留；326 个在仅规范化路径/来源清单后 AST 相同；另 4 个是明确整理的来源辅助函数 |
| 既有局部检查 | 285 项通过：design 接口 5、D1/D2 62、replay 契约 31、fixture 形状 30、audit 语义 37、audit 序列化 33、招募规则 62、资源契约 25；另核对资源扫描的 3 个真实源文件存在 |
| 保存输入的精确回归 | 10 项 `identical()` 比较通过；完整历史 trial（x=44、M=140）与历史 fixed-input（nS=49、x=30、M=52）各重执行一次，均 B=50、B_boot=100 |
| 原 audit 保留 | 2,787 个迁移前 results 文件 SHA256 全部一致；旧来源标签、快照、RNG 登记未重写 |
| 旧来源漂移 | 保存的旧 batch 与有来源绑定的 replay 在执行前拒绝新路径/来源，没有自动翻译或重新盖章 |

两次回归使用原输入及命名随机流，比较数据、M(x) 查询结果、EC planning、招募、lock、权重、估计、SE/CI、decision 和 bootstrap indices。计时及 audit 墙钟字段不参与科学对象一致性比较。完整历史 packet 原本未绑定执行来源，仍明确标为 legacy unbound，没有补写当前版本。

本轮新增独立 Monte Carlo trial=0；同样本 kernel 重执行=2；正式 calibration=0；正式 validation=0。两条同样本路径各执行原有 100 次 bootstrap。这些工程检查不建立设计已校准或已独立验证的结论。

结构检查首次尝试在读取映射时找不到 `jsonlite`，尚未加载任何工作流或生成数据即停止；保留首次目录后，按项目既有 `.prototype-lib` 路径完成检查。既有局部检查的首轮 165 项记录控制台输出及组合 shell 退出状态；其余 120 项分别保存进程日志和退出状态。

## 导航和审计

- 当前入口：[目录使用导航](CODE_LAYOUT_GUIDE_ZH.md)。
- 当前函数及位置：[主实现函数索引](code_review/CURRENT_FUNCTION_INDEX_ZH.md)。
- 审计目录：`results/code_layout_migration/20261028_layout01/`。
- `path_mapping.json`、`migration_changes.json`：65 项文件迁移的对应关系和前后哈希。
- `source_before/`、`source_before_manifest.json`：迁移前全部 181 个代码/文档文件的字节快照。
- `structural_checks_retry01/`：759 项结构检查、330 个函数 AST 对照及各 loader 证据。
- `local_checks/`、`first_local_check_console_evidence.json`：局部检查记录。
- `regression/`：两条同样本执行包、10 项精确对照及当前执行来源。
- `historical_preservation.json`：原 2,787 个结果文件的完整性核对。

旧手册的源文件链接已指向迁移前快照并保留原行号/来源；新导航和索引指向当前代码。恢复旧冻结任务必须使用对应旧 checkout/执行快照，不能在新目录上静默续跑。

本次只完成本地整理，没有 GitHub 写入或远端提交。此前 code+audit 的 main 写入被自动审批拒绝，且尚未获得针对新迁移范围的远端写入授权；本次未绕过该限制。
