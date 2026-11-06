# TSAH-EC R 代码使用与运行说明

> 本文保留原批次／开发过程说明。当前使用入口见 [user guide](../../user/README.md)，当前函数位置见 [core map](CORE_CODE_MAP.md)，文件移动见 [migration](CODE_MIGRATION_20261106.md)。历史路径和结果不代表当前可执行来源。

> 2026-10-28 目录迁移说明：当前路径与干净 runtime 入口见
> [代码导航](../CODE_LAYOUT_GUIDE_ZH.md)。原 loader 和旧 scripts 命令入口保留兼容；
> 本文的源码定位及2026-10-27状态说明保留为当时快照。已有冻结任务不能在新来源下静默续跑。

> 历史源码链接已转向本次迁移前保存的 `source_before/` 文件；原行号与来源标签保留。当前函数位置另见[当前函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)。

本册回答：从哪里进入、怎样提供输入、哪些调用真正运行、如何读取输出。
架构和函数设计依据见另一个文档包 `docs/code_review/`。

整理日期：2026-10-27。依据当前本地代码、第十二批冻结稿件
`386214537f8dac33967dbc7576053ab533f0e262` 及已保存的审计结果。
本轮仅静态核对并编写文档，没有执行下列 R 示例、重新测试或运行模拟。

## 1. 先选择要解决的问题

| 你的问题 | 建议入口 | 会生成患者／bootstrap 吗 | 结果含义 |
|---|---|---|---|
| 看当前参数、Stage1 gate、已有候选 M | 本册第3节：加载 design、读取 Batch12 RDS | 不会 | 参数或未校准 planning lookup |
| 给定 x、prior、eta、thetaU 重新算最小 M | 第4节：`select_target_size()` | 不会；会枚举概率 | 满足 PreP 门槛的候选 M |
| 看 supplied x、M 的 Stage2 如何实施 | 第5节：fixed-input debug | 会 | 条件于调试输入的一条 Stage2 路径 |
| 从 Stage1 X/Y 开始跑完整试验 | 第6节：single complete trial debug | 会；停止路径可以没有 Stage2 | 一条真实经过 gate 的合成试验 |
| 做重复运行、checkpoint、汇总 | 第7节：workflow pilot／batch APIs | 会 | 小规模流程检查，不能代替正式校准 |
| 阅读已做过的8–11批 pilot | 第8节：直接读报告和 artifact | 不会 | 条件诊断与数值精度证据 |
| 重新做无数据 preflight | 第9节：专用 Batch12 runner | 不生成患者或 bootstrap；会预留 RNG 状态 | 候选、MC、来源、资源准备 |
| 选满足 hybrid 条件的最终规则 | 第10节：正式 calibration APIs | 会 | 当前尚不能直接启动 |

当前正式 calibration readiness 为 `not_ready`，真实 winner 为 `NULL`。
不要把“存在某个入口函数”理解为“所有运行条件已经满足”。

## 2. 工作目录、R 和依赖

### RStudio／R Console

```r
setwd("/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2")
getwd()
R.version.string
source("R/load_design.R")
```

所有 loader 使用项目根目录下的相对路径。仅打开一个 `.R` 文件，不会自动
设置工作目录；推荐从干净的 R session 开始，按任务选择 loader。

### Terminal

```bash
cd "/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2"
/opt/homebrew/bin/Rscript --version
```

Terminal 中运行的是 `Rscript`；R Console 中输入的是 R 表达式。
不要把整行 `/opt/homebrew/bin/Rscript ...` 当成 R 语句粘贴进 Console。
带 `commandArgs()` 的 runner 应通过 Terminal 使用，不建议直接 `source()`。

### 包

纯 PoP／PreP 使用 base R／stats。完整 Stage2 依赖 `brglm2`、
`detectseparation`、`jsonlite`。加载 `prototype_core.R` 后，已存在的
`.prototype-lib` 会加入 `.libPaths()`；不会自动安装包。

```r
source("R/load_simulation.R")
require_prototype_dependencies()  # 只检查；缺包则停止，不生成患者
.libPaths()
```

仅在确实缺包且决定安装时，才使用以下独立安装入口。它访问 CRAN 并从源码
安装到项目 `.prototype-lib`，不是每次运行前的必做步骤：

```bash
/opt/homebrew/bin/Rscript scripts/install_prototype_dependencies.R
```

### Loader 与 runner 的区别

| `source()` 的文件 | 加载内容 | 是否立即跑试验 |
|---|---|---|
| `R/load_design.R` | D1–D6 与概率／基础接口 | 否；不加载 DGP 或外层 controller |
| `R/load_fixed_input_prototype.R` | 历史 fixed-input 引擎、DGP、audit 函数 | 否 |
| `R/load_simulation.R` | design、DGP、完整单条 trial | 否 |
| `R/load_simulation_pilots.R` | 再加 batch／resume／summary | 否 |
| `R/load_calibration_debug.R`／`R/load_calibration.R` | 对应 calibration 定义 | 否 |
| `R/load_validation_debug.R`／`R/load_validation.R` | 对应 validation 定义 | 否 |
| `R/load_calibration_preflight12.R` | 隔离的无数据预检定义 | 否 |
| `R/load_precision_pilot.R` 等8–11批 pilot loaders | 对应实验诊断定义 | 否 |
| `examples/*.R`、`scripts/run_*.R` | 顶层调用、输出、可能启动子进程 | 通常会；先看下文对应条目 |

这里的“否”指不生成试验患者／bootstrap；加载仍会向当前 session 定义函数，
部分基础文件还会设置本地库路径或建立缓存环境。

## 3. 推荐起点：读取已计算好的 M，而不重新计算

第十二批已经完成完整 deterministic planning/reference screening：
60组阈值 → 59个不同 mapping → 3个 reference shortlist。先直接查看：

```r
source("R/load_design.R")
audit_root <- "results/batch12_preflight/20261027_batch12"
preparation <- readRDS(file.path(audit_root, "preparation.rds"))
preparation$shortlist_ids
preparation$candidate_table[
  preparation$candidate_table$advanced,
  c("candidate_id", "eta", "theta_U", "shortlist_rank",
    "pi_tilde_0", "pi_tilde_1", "reference_expected_enrollment")
]

id <- preparation$shortlist_ids[[1L]]  # 排名第一的 reference 候选，非 winner
candidate <- preparation$candidates[[id]]
rule <- candidate$target_rule
rule$mapping

gate <- stage1_gate(x = 41L, n_S = 68L, r_L = 28L, r_U = 45L)
gate
answer <- query_target_size(
  rule, x = 41L,
  expected_config = rule$config,
  expected_manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262"
)
answer[c("x", "M", "status", "PreP_at_M", "calibration_status")]
```

保存的 shortlist 在 x=41 均给 M=140。这里调用的是经过审计 artifact 的
planning lookup；`expected_config=rule$config` 便于查看同一份已锁定配置，
不替代生产交接中对独立来源、冻结计划和证据的核对。

`query_target_size()` 只接受 continuation x；Stage1 停止后不应继续查询。
M=0 是保存的有效路径状态，需要查看 `status`，不能丢掉这一行。

读取当前 readiness：

```r
manifest <- readRDS(file.path(audit_root, "manifest.rds"))
manifest[c("readiness", "readiness_issues", "selected_candidate_id",
           "calibration_status", "validation_status", "launch_authorized")]
```

`freeze_target_map()` 锁定完整性，不赋予“已校准设计”资格。

## 4. 自己调用一次 PreP／minimum-M 计算

这是一条可在 R Console 使用的显式 planning 示例，采用当前第一个 reference
候选的阈值。它不生成未来患者，只枚举未来 responder counts：

```r
source("R/load_design.R")
gate <- stage1_gate(x = 41L, n_S = 68L, r_L = 28L, r_U = 45L)
stopifnot(gate$is_continuation)

planning <- select_target_size(
  n_S = 68L, x = 41L,
  experimental_prior = c(1, 1),
  control_prior = c(9, 11),
  eta = 0.93, theta_L = 0.10, theta_U = 0.45,
  candidates = 140:200,
  M_cap = 200L
)
planning[c("M", "status", "calibration_status")]
head(planning$grid)
planning$config
```

执行链：`select_target_size()` → `predictive_probability()` →
`beta_binomial_mass()` 与 `posterior_superiority()`。

- `grid$m` 是逐一评价的候选；`grid$PreP` 是预测成功概率。
- `M` 是 grid 内第一个满足 PreP≥thetaU 的 m；不保证 PreP 随 m 严格单调。
- 无候选满足时 M=0；区分预测 futility 和 grid 内不可行。
- 该调用不检查真实 hybrid pi0+／pi1+，不输出正式 winner。
- 底层 `select_target_size()` 存在 `M_cap` 扩展能力；本例将 cap 固定为 grid
  最大值。完整正式 mapping 使用 `build_design_target_map()`，不传扩展 cap。

若要保存这次探索，单独选择一个**尚不存在**的目录：

```r
out <- "results/manual_planning/example_01"
if (file.exists(out)) stop("请选择新的输出目录")
dir.create(out, recursive = TRUE)
saveRDS(planning, file.path(out, "planning.rds"))
write.csv(planning$grid, file.path(out, "prep_grid.csv"), row.names = FALSE)
```

历史脚本 `examples/fixed_input_target_size.R` 用 nS49/x30、control
Beta(0.45,0.55)、eta0.95、thetaU0.55、M=1:150，并直接写固定的
`results/target_size_example/`，会覆盖其中同名输出。它没有接收新输出目录的
CLI 参数，不能当作当前稿件默认示例直接重跑。上面的函数式调用更适合学习。

## 5. 运行一条 fixed-input Stage2：历史复现示例

这是 nS49、supplied x30、M52 的历史调试路径；没有联合生成 Stage1 Y，
不估计条件 q0/q1。默认稿件来源为 `254281e`，不能重新标为3862145。
以下调用会生成患者基线、Stage2 结局和 bootstrap，本轮未执行。

```r
source("R/load_fixed_input_prototype.R")
out <- "results/manual_replay/fixed_input_01"
if (file.exists(out)) stop("请选择新的输出目录")
config <- prototype_config(
  n_S = 49L, x = 30L, M = 52L, scenario = "H1",
  B = 50L, B_boot = 100L, seed = 20261026L
)
result <- run_fixed_input_replicate(config)
prototype_replicate_summary(result)
write_replicate_audit(result, out)
```

应先核对 `run_status`、`analysis_status`、`fallback_reason` 和实际分支，
再看 ATE／SE／CI／phi2。保存 `replicate.rds` 是完整对象，summary 和 CSV
用于阅读，并不替代原对象。

Terminal 对应入口为 `examples/fixed_input_replicate.R NEW_DIR`。
这个历史脚本会先运行 replicate，再在写 audit 时检查目录非空；推荐上面的
R 调用顺序，先验证新目录，避免计算完成后才发现不能写入。

相同 seed 的复现不算新增独立证据；换一个目录也不会变成新的独立样本。

## 6. 运行一条从 Stage1 开始的完整 trial：历史 debug 规则

以下 Terminal 示例会生成联合的 Stage1 X/Y，执行 gate，再查询 M：

```bash
/opt/homebrew/bin/Rscript examples/single_complete_trial.R "results/manual_replay/complete_trial_01"
```

脚本先拒绝已存在的输出路径。默认 seed20261026、B50、Bboot100；
规则使用 nS68/rL28/rU45、eta0.93/thetaU0.35，但仅搜索 m=140，属于
`test_only_single_candidate_not_calibrated`，不是完整140:200正式搜索。

Console 中的等价接口：

```r
source("R/load_simulation.R")
out <- "results/manual_replay/complete_trial_02"
if (file.exists(out)) stop("请选择新的输出目录")
inputs <- build_complete_trial_debug_inputs(
  seed = 20261026L, B = 50L, B_boot = 100L, scenario_id = "H1"
)
result <- simulate_complete_trial(
  inputs$target_rule, inputs$design_spec,
  inputs$scenario_spec, inputs$run_spec
)
result$record
write_complete_trial_audit(result, out)
```

正常结果有四条路径：Stage1 futility、Stage1 early positive、continuation
但M0、Stage2 completed。前面三条没有最终 Stage2 ATE 很正常；不能换 seed
挑选一条“能进入 Stage2”的结果来替代完整试验记录。

`simulate_complete_trial()` 成功返回对象后，需显式调用 audit writer；
程序错误会保存失败现场并停止。`record$phi_pos` 是整个 program 的 positive
decision，不能与 `record$phi2` 混用。

## 7. 重复运行和断点续跑

已实现的历史 workflow 示例：H0/H1 各R20，B50/Bboot100，固定历史 seed。
这是复现入口，不是给当前正式 calibration 换小 R 的方法：

```bash
/opt/homebrew/bin/Rscript scripts/run_batch4_pilots.R "results/manual_replay/workflow_01" workflow
```

恢复**同一任务**时，目录和 `workflow` 都保留：

```bash
/opt/homebrew/bin/Rscript scripts/run_batch4_pilots.R "results/manual_replay/workflow_01" workflow resume
```

`resume` 是该脚本第3个位置参数，不是第2个。省略所有参数会跑默认 `all`
两种 pilot，不是只查看状态，因此使用时应显式给目录和 phase。

底层流程为 `prepare_trial_batch()` → `run_trial_batch()` →
`summarize_trial_records()`。保存原始 plan、source/runtime、budget、seed、
task IDs 与 checkpoints 后，才能恢复同一任务。不能一边 resume 一边更改规则、
预算或来源。完成任务不重新执行；部分派生状态／汇总文件可以在同一任务内更新。

只读查看已有 batch，不调用 runner：

```r
source("R/load_simulation_pilots.R")
batch <- read_trial_batch("results/batch4_pilots/20261026_batch4/workflow")
head(batch$records)
batch$manifest$status
```

上面的历史目录应先通过第8节目录检查确认；若本地名称不同，改成实际包含
`batch_spec.rds` 与 `checkpoint.rds` 的目录。读取失败不应自动启动补跑。

## 8. 先读报告与保存结果，再决定是否重跑

```r
list.files("docs", pattern = "ZH[.]md$", full.names = TRUE)
list.files("results/batch4_pilots", recursive = FALSE, full.names = TRUE)
list.files("results/batch12_preflight/20261027_batch12")
```

| 关注点 | 优先阅读 |
|---|---|
| fixed-input历史路径 | `docs/PROTOTYPE_FUNCTION_GUIDE_ZH.md`、`PROTOTYPE_DELIVERY_REPORT_ZH.md` |
| 完整trial／重复框架 | `docs/COMPLETE_TRIAL_BATCH3_ZH.md`、`SIMULATION_BATCH4_ZH.md` |
| calibration／evidence交接 | `docs/HYBRID_CALIBRATION_BATCH5_ZH.md`、`CALIBRATION_VALIDATION_HANDOFF_BATCH7_ZH.md` |
| independent validation | `docs/INDEPENDENT_VALIDATION_BATCH6_ZH.md` |
| working/oracle、prediction、true-X | `docs/SOURCE_PRECISION_PILOT_BATCH8_ZH.md`、`PREDICTION_PILOT_BATCH9_ZH.md`、`TRUE_X_PILOT_BATCH10_ZH.md` |
| B／Bboot精度 | `docs/NUMERICAL_PRECISION_PILOT_BATCH11_ZH.md` |
| 当前冻结候选与资源 | `docs/BATCH12_PREFLIGHT.md` |

8–11批 `scripts/run_batch*_pilot.R` 启动的是实际任务，不是读取报告。
其中第11批还会生成新 baseline packets、Stage2 数据和 bootstrap banks。
`run_batch10_debug_workflow.R`／`run_batch11_debug_workflow.R` 是包含固定路径和
暂停／续跑安排的一次性历史 driver，不作为通用运行入口推荐。

某些完整审计以分卷保存在 GitHub。应按对应批次的 restore 脚本及 payload
manifest 重建后读取；缺少原始 RDS 时，不应靠重新运行 simulation 冒充恢复。

## 9. 无数据 preflight 的入口

专用 runner 的接口是：

```bash
/opt/homebrew/bin/Rscript scripts/run_batch12_preflight.R "results/manual_preflight/check_01"
```

它会重新枚举完整 planning grid、做reference初筛、计算CP条件并预留状态，
不会生成患者或 bootstrap；也没有 formal launch 参数。
它读取 `results/batch12_verification/` 的已保存稿件／host快照。
运行这个脚本本身**不会重新联网核对 Overleaf 或重新测量主机**。
未来新任务应先更新并独立记录来源／资源核对，而不是静默沿用旧快照。

若仅核对当前已完成任务，不重新计算：

```bash
/opt/homebrew/bin/Rscript scripts/run_batch12_preflight.R "results/batch12_preflight/20261027_batch12" resume
```

原始输入、来源或 payload 改变时应拒绝恢复。本轮没有运行该命令。

## 10. 正式 calibration／validation：目前只说明接口

目前没有可推荐直接复制执行的正式 launch 命令。完整统计函数已经存在，
但 Batch12 readiness 为 `not_ready`：正式峰值内存、存储预留、完整 context
逐trial hashing 成本仍待核定，预留流与正式调度的衔接也需要完成。

| 接口 | 做什么 | 实际副作用／前提 |
|---|---|---|
| `prepare_hybrid_calibration()` | 准备正式搜索对象 | 会分配流并生成共享 reservoirs，不能当无数据检查 |
| `run_hybrid_calibration()` | 执行全部冻结候选任务、输出evidence/selection | 真正启动 trial／bootstrap；不是仅计算PreP |
| `make_calibration_evidence()`／`adapt_calibration_evidence()` | 生产并重算核验完整证据 | 不信任一个手写passed/winner标签 |
| `freeze_calibration_winner()` | 从有效正式证据冻结实际winner | 无合格设计或不完整执行不能造winner |
| `make_independent_validation_plan()` | 为冻结winner准备独立任务 | readiness通过后会分配新流并生成reservoirs，不是只读计划生成 |
| `run_independent_validation()` | 先readiness，再按有效plan执行 | 缺winner/evidence/plan时零执行停止；不能拿fixture补位 |

正式预算为 calibration 每候选每情景R2000、B=Bboot1000。
验证的R属于独立的显式validation plan；当前没有被授权启动该计划。
完成后要区分“无合格设计”“未完成”“通过／失败／不确定”，不能只看脚本退出码。

## 11. 阅读结果时常见误区

| 现象 | 应如何理解 |
|---|---|
| M=0 | 读取路径状态，不删除该路径或悄悄扩grid |
| ESS=0与ESS=NA | 前者可以是真正空池；后者是unavailable或未使用；credit另读 |
| 锁定EC人数>0但ec_eligible=FALSE | 成员记录与是否允许借用分开 |
| phi2=0或no_valid_inference | 查看有效分析分支；无有效推断不能解释为有证据支持无效 |
| Stage1早停时phi2为NA | 没有Stage2检验；phi_pos仍按program路径定义 |
| fallback | 阅读原因和整次分支；不能只保留成功bootstrap draws |
| 文件／来源／预算不匹配 | 恢复原任务或创建有新来源记录的新任务，不改hash/资格标签绕过 |
| 软件／数据错误 | 保留现场并停止，不写成一次统计不拒绝 |
| tests／verify脚本 | 部分会生成患者和bootstrap，并可能写固定目录；不等同静态检查 |

后续初步审核可沿 `docs/code_review/ARCHITECTURE_REVIEW_ZH.md` 的模块顺序
阅读，再用 `FUNCTION_CATALOG_ZH.md` 定位具体函数。本册没有新增运行接口。
