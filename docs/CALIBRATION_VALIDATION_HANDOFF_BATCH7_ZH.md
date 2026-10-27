# 第七批：正式 calibration → independent validation 交接

依据 Overleaf 项目 `6a31e0df97c5bf29b22afaf8`。本轮远端与本地均核对为
`386214537f8dac33967dbc7576053ab533f0e262`，阅读 Section 4.2、Sections 3–6 及 Supplement S2/S3。
未修改稿件。正式运行接口已接通，本轮仅做局部／合成测试和 40 条 workflow debug。

## 已实现的代码链

`prespecified search → requested records → producer → recomputing adapter → winner/frozen bundle → explicit validation plan → independent dispatcher`。

| 文件 | 模块及输入／输出 |
|---|---|
| `R/production_runtime.R` | 独立调度、运行上下文、正式 profile 与 search 验证；输入明确 seed/R/phase/规则，输出组件流及新 trial 的来源证据 |
| `R/calibration_contract.R` | 从旧候选模块提取的纯 config／feasibility／Binomial-reference／preparation 验证函数，不生成候选、不运行 trial |
| `R/calibration_candidates.R` | 保留原候选 builder，改为加载纯 contract；原 7 个函数的表达式保持不变 |
| `R/calibration_production.R` | `prepare_hybrid_calibration()`、`run_hybrid_calibration()`：固定搜索与预算 → 全部 requested records、producer artifact、selection、adapter 和 audit |
| `R/calibration_handoff.R` | `make_calibration_evidence()`、`adapt_calibration_evidence()`、`freeze_calibration_winner()`：从记录重算资格／入组／排序并产生可追溯 winner 或真 NULL |
| `R/validation_frozen.R`、`R/validation_entry.R` | 保留旧前 4 个参数及 debug 行为；生产 loader 下连接 adapter/readiness，合法 evidence＋bundle＋plan 才能 dispatch |
| `R/validation_production.R` | `make_independent_validation_plan()`、正式 dispatcher、读取入口；固定 winner → 新独立 trial／汇总／分类／audit／resume |
| `R/simulation_replicates.R` | 尾部新增独立 `production_context`；复用旧任务、checkpoint、错误与 resume 引擎，旧四槽及 debug 随机流不变 |
| `R/load_calibration.R`、`R/load_validation.R` | 显式加载生产能力；validation loader 不加载候选 builder 或 calibration controller |
| `scripts/run_batch7_debug.R` | 本轮 30＋10 条调试入口，不执行正式预算，不将未选中 fixture 替代 winner |
| `tests/test_production_runtime.R`、`test_calibration_handoff.R`、`test_handoff_production.R` | 新增调度／证据／合成交接／篡改／dispatcher 局部检查；入口 `tests/run_batch7_tests.R` |
| `scripts/restore_batch7_audit.py` | 核验完整归档及逐文件 SHA256 后还原，不运行 trial，不覆盖不同内容的现有文件 |

每个函数保留简短目的、输入、输出及稿件依据。第一批 config/TrialRecord 未扩展成整包重构。

## 资格、冻结和生产入口

producer 三态为 `completed_with_winner`、`no_admissible_design`、`incomplete_execution`。
所有 requested slots（含 failed/pending）保留；没有资格或未完成搜索不能产生正式可交接 winner。
adapter 重新核对每条 task 身份、Stage 1 gate、完整 M(x)（含零）、actual enrollment、决定、CP 和排序，
不信任人工 passed/admissible/calibrated 标签。哈希只用于完整性，不单独授予科学资格。

正式 profile 明确绑定当前稿件版本、完整固定 grid 和 primary downstream 规则；不接受 subgrid/unit/debug 冒充。
正式预算必须由调用者明确提供并符合稿件：calibration 每情景 R=2000、B=1000、B_boot=1000；
validation 每情景 R=5000，B/B_boot 来自被评价并冻结的 implementation（均 1000）。本轮没有执行这些预算。
planning map 的完整性锁仍标 `not_calibrated`，完整 design 资格由外层证据授予。

validation plan 绑定 evidence、bundle、全部任务、seed、R、B/B_boot、来源、随机流及明确输出目录；
原 calibration 随机状态不能被移除，validation 状态按 seed/R/phase 重新核对。
规则、来源、预算、identity 或路径不同不能复用同一 plan/续跑。新数据与 calibration 样本分离。
validation 不搜索、不重新排名，也不根据结果增加 R、换 seed、改规则或启用下一候选。

**13 个统计引擎文件保持原字节。** 新运行层调用原完整 trial 内核生成现场新数据；
内核原始 `single_complete_trial_debug` metadata、record 与 run spec 保留，外层另存生产任务上下文、
来源、规则／预算、kernel-record hash 和实际流，不能把历史 debug 结果改标签当生产结果。
旧 audit writer 使用明确 legacy compatibility view；生产 envelope/record/run spec 另行保存并列出 manifest。
纯 CP/排序诊断行保留旧 debug 限定语，正式资格由重算的外层 evidence/selection 判断。

## 本轮实际调试结果

直接复用第五批保存的六对 threshold 子网格、去重／初筛及 3 个 shortlist mapping，不重新跑完整候选搜索。
calibration handoff：H0/H1 各 R=5、B=50、B_boot=100，seed=20261029；3×2×5=30 条。
另外独立使用第六批未选中的 `.93/.35` manuscript fixture：H0/H1 各 R=5、同 B/boot，seed=20261030；10 条。
该 fixture 不替代实际 winner，origin 始终是未选中、未校准的 workflow 示例。

| 部分 | 实际 program positive | 原 95% CP 对应端点 | 结论 |
|---|---|---|---|
| 三个 calibration debug 候选，各自 H0/H1 | 0/5、4/5 | U0=.52182375；L1=.28358206 | 均不满足；`no_admissible_design`，winner=null |
| 独立 validation fixture，H0/H1 | 0/5、5/5 | U0=.52182375；L1=.47817625 | `inconclusive`，`not_validated` |

40/40 完成，工程错误 0、未知决定 0。其中 24 条进入 Stage 2，另外 16 条为停止／M=0 路径；
所有路径保留在 program-positive 分母。calibration 每候选 H1 平均新入组 223.6（MCSE 39.0033）。
fixture H0/H1 平均新入组分别为 189.8、268.4（MCSE 49.7608、7.5538）。
driver elapsed 36.630 秒，仅为本机本次流程成本，不外推正式运行时间。

真实 selection 仍为 NULL；正式入口返回 `not_ready_no_selected_rule`，在 validation 流／患者生成前停止。
正式 calibration trial 执行数 **0**；正式 validation trial 执行数 **0**。
R5 本来就不足以满足 null 的 CP 上界条件；没有追加 R、调阈值或制造 winner。

## 验证及证据

- 新增 113 项局部检查：runtime 23、evidence 54、独立 integration 36，均通过。
- 合成成功路径使用手工 H0=0/100、H1=100/100，自然满足原 MC 条件；producer→adapter→freeze 通过，
  但保留 `unit_test/test_only`，真实完整 trial 调用 0，正式公开入口仍拒绝。
- 公有入口无 test runner/force/override；私有 dispatcher 通过局部 unit 环境覆盖执行、续跑、异 plan 拒绝及错误现场保存。
- 第四／五／六批 125／156／152 项兼容检查通过。原单条 162 项及历史 nS49/x30/M52、第三批同样本精确回归通过。
  历史回归是同样本 replay，不计为新增 Monte Carlo trial。
- 实际 40 条完成后，在两个 trial 内核均替换为报错 trap 的情况下执行 resume：9 项检查通过，调用数 0；
  57 个受保护文件（含 40 个 checkpoint）字节及 attempts 不变。只允许正常 manifest/checkpoint 更新时间更新。
- 独立数学／artifact 218 项核验通过：`stats::binom.test` 重算 CP、入组与 MCSE、全部任务与实际流、
  kernel metadata／外层证据、fresh baselines/Stage1、13 engine 原字节均一致。
- 220 个新组件状态与此前 1430 个登记状态无重用；940 个既有历史文件 SHA256 不变。

本地运行目录：`results/batch7_debug/20261027_batch7/`。
局部测试、resume、独立核验及历史 replay 证据：`results/batch7_verification/`。
GitHub 紧凑可核验交付：`results/batch7_delivery/`。

## 仍未完成与使用边界

生产交接／执行代码已实现并做局部与 mock 路径检查；没有真实正式 calibration winner，也没有正式 validation 结果。
将来必须先完成预定正式搜索／校准、取得合格 winner 及一致证据，才能建立并执行正式独立 plan。
正式预算在稿件中已明确，本轮没有另设或放宽。working Source PS/oracle pilot、精度稳定性及真实临床 review
规范仍是此前的科学工作项；本批不新增方法或临床排除标准，模拟 review 仍明确是 DGP harmonization 假设。

仅重跑局部测试：
```sh
/opt/homebrew/bin/Rscript tests/run_batch7_tests.R
```
40 条调试入口（只有明确授权新增调试时才使用新的目录）：
```sh
/opt/homebrew/bin/Rscript scripts/run_batch7_debug.R results/batch7_debug/NEW_ROOT
/opt/homebrew/bin/Rscript scripts/run_batch7_debug.R results/batch7_debug/NEW_ROOT resume
```
正式入口须显式准备 `prepare_hybrid_calibration(...)` / `run_hybrid_calibration(...)`，
再经 `adapt_calibration_evidence()` / `freeze_calibration_winner()` 与
`make_independent_validation_plan(..., R, master_seed, validation_id, output_dir)`、
`run_independent_validation(..., validation_plan=...)` 交接；本报告不调用这些正式预算。
