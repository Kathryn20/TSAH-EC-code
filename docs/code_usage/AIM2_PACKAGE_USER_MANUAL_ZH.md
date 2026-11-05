# tsahec 使用手册 · Simulation Aim 2

适用版本为 `tsahec 0.1.0`，对应稿件 commit `386214537f8dac33967dbc7576053ab533f0e262`。更新日期为 2026-11-05，当前正式 winner 尚未产生。

Aim 2 的完整流程为 PreP 生成 `M(x)` → reference 初筛 → 完整 hybrid trial 校准 → 选择并冻结规则 → 独立验证 → Table 8。`local_preview` 用于小样本试运行，`formal` 在选出 winner 后自动继续独立验证。

## 1. 准备文件

| 文件 | 来源 |
|---|---|
| `tsahec_0.1.0.tar.gz` | 维护者提供的 R 安装包 |
| `run_simulation_aim2.R` | [下载固定版本](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_simulation_aim2.R)，在 GitHub 文件页下载原始文件 |

下载并保存这两个文件。安装包可直接使用 `.tar.gz` 格式。

## 2. 安装并加载

在 RStudio Console 安装依赖和本地安装包。弹出文件窗口时，选择 `tsahec_0.1.0.tar.gz`。

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
install.packages(file.choose(), repos = NULL, type = "source")
library(tsahec)
```

再加载 Aim 2 入口，选择 `run_simulation_aim2.R`。

```r
source(file.choose())
```

以后打开新会话，执行 `library(tsahec)` 并重新加载 runner 即可。

## 3. 配置并试运行

加载后，输入下面的例子。它生成一张候选 `M(x)` 表，H0/H1 各运行 5 条完整 trial，`B=B_boot=1000`。

```r
work <- path.expand("~/tsahec_server_smoke")
dir.create(file.path(work, "runs"), recursive = TRUE, showWarnings = FALSE)
aim2 <- list(
  stage1 = list(n_S = 68L, r_L = 28L, r_U = 45L),
  reference = list(p0 = 0.45, p1 = 0.60),
  search = list(
    M_range = 140:200,
    eta_grid = 0.93,
    theta_U_grid = 0.45
  ),
  budget = list(
    R_calibration = 5L,
    R_validation = 0L,
    B = 1000L,
    B_boot = 1000L
  ),
  run = list(
    output_dir = tempfile("aim2_preview_", tmpdir = file.path(work, "runs")),
    calibration_seed = 2026110511L
  ),
  report = list(x_for_aim1 = 41L)
)

plan_dir <- prepare_aim2(aim2, mode = "local_preview")
print(read.csv(file.path(plan_dir, "plan_summary.csv")))
print(read.csv(file.path(plan_dir, "reference_shortlist.csv")))
cat("本次目录 ", plan_dir, "\n")
```

`prepare_aim2()` 计算 PreP、去重和初筛并保存计划。核对任务数后，下面这行开始生成患者并执行适用的 Stage 2 分析。

```r
preview <- run_aim2(plan_dir)
```

| 参数 | 含义或限制 |
|---|---|
| `n_S`, `r_L`, `r_U` | Stage 1 人数及边界。`x<=r_L` futility，`x>=r_U` early positive，其余 continuation |
| `p0`, `p1` | H0/H1 的实验组边际响应率，对照参考率为 `p0` |
| `M_range` | 预定 Stage 2 实验组人数范围，各 `x` 在其中寻找满足 PreP 的最小人数 |
| `eta_grid`, `theta_U_grid` | posterior superiority 与 PreP 门槛的候选值 |
| `R_calibration` | 每张候选映射、每种情景的完整 trial 数，preview 允许整数 1–200 |
| `R_validation` | preview 固定为 0 |
| `B`, `B_boot` | 每条适用 trial 的 planning 预测次数和最终 bootstrap 预算 |
| `x_for_aim1` | 报告映射的位置，模拟 trial 的 `x` 仍逐条生成 |
| `output_dir`, `calibration_seed` | 新任务目录和事先登记的主 seed |

### Design 参数

主方法用 working logistic model 根据基线协变量估计 Source PS。Normal prediction 抽取包含均值与方差不确定性的未来 logit Source PS，用于预测可用 EC 信息。

| 参数 | 当前值 | 作用 |
|---|---|---|
| `experimental_prior` | `c(1, 1)` | 实验组响应概率的 `Beta(1,1)` prior，均值为 .50。Stage 1 后更新为 `Beta(1+x, 1+n_S-x)`，用于 PreP |
| `control_prior` | `c(9, 11)` | PreP 中参考对照响应概率的 `Beta(9,11)` prior，均值为 `9/(9+11)=.45`，集中度为 `9+11=20` |
| `theta_L` | `.10` | PreP 下阈值。无候选达到 `theta_U` 且网格内最大 PreP 小于 .10 时，记录 `M=0`、`post_continuation_futility`。其余无解情况记录 `M=0`、`target_size_infeasible_within_grid` |
| `alpha_star` | `.05` | 最终 Stage 2 ATE 检验的单侧 nominal level。校准另行检查 H0/H1 的 program-decision probabilities |
| `kappa` | `.50` | 首次同时满足 E 达到 `ceiling(kappa*M)`、CC 达到 `ceiling(kappa*n_cc_plan)` 时触发 reassessment |
| `rho_min` | `.10` | CC 招募下限为 `ceiling(.10*M)`。最终对照均值中 EC 混合权重上限为 .90，CC 均值保留至少 .10 权重 |
| `xi` | `.50` | 预测 draw-level ESS 的汇总分位数，.50 表示使用中位数作为 Planning ESS |
| `M` | 来自候选映射 | Stage 2 实验组人数目标和对照信息目标。EC recruitment credit 决定还需招募多少 CC 来满足该信息目标 |

EC planning 信息可用时，初始 CC 目标为

```text
n_cc_plan = max(ceiling(rho_min*M), ceiling(M - EC recruitment credit))
```

例如 `M=140` 时至少需要 14 名 CC，实际目标还取决于 EC credit，reassessment 后可按规则进行 capped top-up。

### 在哪里修改 Beta prior

`Beta(a,b)` 的 `a`、`b` 是正形状参数，R 中写成 `c(a,b)`，第二项是形状参数 `b`。均值为 `a/(a+b)`，集中度为 `a+b`。保持对照均值 .45 时，用 `c(.45*k, .55*k)` 调整集中度。`k=10` 对应 `Beta(4.5,5.5)`，`k=20` 对应当前的 `Beta(9,11)`。

默认值在 `R/design/design_reference.R` 的 `design_reference_parameters()` 中定义。preview 和 formal 的 `prepare_aim2()` 都从已安装包读取这些值，当前用户配置尚未开放 prior 覆盖字段。 [Prior 默认值](../../R/design/design_reference.R#L13) · [Runner](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_simulation_aim2.R#L268)

探索性 planning 可以通过公开的 `build_design_target_map()` 显式传入 prior。修改下面的 `k` 或实验组 prior 的两项即可。

```r
k <- 20
target_map <- tsahec::build_design_target_map(
  n_S = 68L, r_L = 28L, r_U = 45L,
  experimental_prior = c(1, 1),
  control_prior = c(0.45 * k, 0.55 * k),
  eta = 0.93, theta_L = 0.10, theta_U = 0.45,
  candidates = 140:200
)
target_map$mapping
```

此调用计算 planning 映射，随后通过完整 hybrid calibration 评价候选规则，并对选中规则进行独立验证。完整 Aim 2 使用新 prior 时，应更新 specification 与 package，重新构建、安装并创建新计划。仓库源码改动在重新构建后进入安装包。 [Planning 接口](../../R/design/design_target_size.R#L64)

扩大阈值网格后，完全相同的映射会去重，最多推进 3 张表，任务数最多为 `3 × 2 × R_calibration`。seed 为文档示例，运行前应与实际既往登记核对。preview 的预算合法范围是 `B>=1`、`B_boot>=2`，正式预算见第 6 节。

## 4. 读取试运行结果

```r
summary_file <- file.path(plan_dir, "preview_candidate_summary.csv")
if (file.exists(summary_file)) print(read.csv(summary_file))

plan <- readRDS(file.path(plan_dir, "aim2_plan.rds"))
ids <- plan$preparation$shortlist_ids
if (length(ids)) {
  id <- ids[[1L]]
  print(plan$preparation$candidates[[id]]$target_rule$mapping)
  batch <- tsahec::read_trial_batch(file.path(plan_dir, "preview", id))
  print(batch$records[, c("task_id", "scenario_id", "status", "x", "M",
                         "path", "stage1_positive", "stage2_positive",
                         "phi_pos", "n_new")])
}
```

每条 trial 按自己生成的 `x` 查询同一张完整映射。Stage 1 stop 或 continuation 查到 `M=0` 时结束，其余执行相应 `M(x)` 的 Stage 2。

| 汇总列 | 含义 |
|---|---|
| `M_at_report_x` | 候选表在 `x_for_aim1` 处的人数 |
| `R`, `stage2_started` | 请求的 trial 总数、实际进入 Stage 2 的条数 |
| `early_positive`, `ate_positive` | Stage 1 early positive、Stage 2 ATE 检验阳性次数 |
| `pi_plus` | 全部决策已知时，`(early_positive + ate_positive) / R` |
| `mc_lower`, `mc_upper` | 95% Clopper–Pearson 端点，未知决策按保守方式计入 |
| `unresolved` | 决策未知数 |
| `mean_new_enrollment` | Stage 1 加实际 Stage 2 E/CC 的平均新入组人数 |
| `validation_status`, `test_only` | preview 为 `not_performed`、`TRUE` |

`pi0+`、`pi1+` 是 H0/H1 下任一 positive program decision 的概率，包含 Stage 1 early positive。分母是全部 requested trial。正式 MC 合格条件为 `H0 mc_upper<=.05` 且 `H1 mc_lower>=.80`，并要求预定搜索完整。小样本的点估计需结合 MC bounds 和运行资格读取。

候选使用适用的共享组件流。若实际访问的 `x` 给出相同 `M`，候选汇总可能一致。

## 5. 续跑

重新加载同版本包和 runner，将下面路径换成先前打印的真实 `plan_dir`。

```r
plan_dir <- "/absolute/path/to/the/existing/aim2_run"
stopifnot(file.exists(file.path(plan_dir, "aim2_plan.rds")))
result <- run_aim2(plan_dir, resume = TRUE)
```

续跑跳过已完成 trial，核对原目录、配置、R 环境和源码，正式模式还核对 RNG 登记。改变参数、预算、seed、包或执行环境时创建新计划，保留原 audit。

## 6. 正式配置与运行

正式启动需完成运行环境验收、容量与资源确认，并准备真实既往 RNG 登记。详细资源条件见 [Batch 12 preflight](../BATCH12_PREFLIGHT.md)。`prior_rng/` 内应有适用既往任务的 `rng_schedule.csv`，保留原相对目录，CSV 含有效的 `rng_state` 列。

正式入口固定 60 对阈值、每候选每情景 calibration `R=2000`、每情景 validation `R=5000`、`B=B_boot=1000`。先加载第 2 节代码并创建 `runs/`，再准备计划。两个 seed 均为待核对、登记的示例。

```r
work <- path.expand("~/tsahec_server_smoke")
dir.create(file.path(work, "runs"), recursive = TRUE, showWarnings = FALSE)
registry <- file.path(work, "prior_rng")
schedules <- list.files(registry, pattern = "^rng_schedule\\.csv$",
                        recursive = TRUE, full.names = TRUE)
if (!length(schedules)) stop("请先整理实际既往 RNG 登记。")

formal <- list(
  stage1 = list(n_S = 68L, r_L = 28L, r_U = 45L),
  reference = list(p0 = 0.45, p1 = 0.60),
  search = list(
    M_range = 140:200,
    eta_grid = (90:99) / 100,
    theta_U_grid = seq.int(35L, 60L, by = 5L) / 100
  ),
  budget = list(
    R_calibration = 2000L,
    R_validation = 5000L,
    B = 1000L,
    B_boot = 1000L
  ),
  run = list(
    output_dir = tempfile("aim2_formal_", tmpdir = file.path(work, "runs")),
    rng_registry_dir = registry,
    calibration_seed = 2026110521L,
    validation_seed = 2026110522L
  ),
  report = list(x_for_aim1 = 41L)
)

formal_plan_dir <- prepare_aim2(formal, mode = "formal")
print(read.csv(file.path(formal_plan_dir, "plan_summary.csv")))
```

确认前置条件和计划后启动。此调用在选出 winner 后自动继续独立 validation 和 Table 8 导出。

```r
formal_result <- run_aim2(formal_plan_dir)
```

合格候选依次按 H1 平均新入组最少、H1 阳性概率最高、最大 `M(x)` 最小、平均 `M(x)` 最小排序，最后按 eta、theta_U 保持确定顺序。无合格候选时返回 `no_admissible_design`，selection 为空。搜索不完整时保存 incomplete 证据。

最多 3 张映射共请求 12,000 条 calibration trial，有 winner 后再请求 10,000 条 validation trial。现有 runner 串行执行，每个 batch 由一个进程写 checkpoint。

## 7. 正式输出与 Aim 1 交接

| 路径 | 内容 |
|---|---|
| `aim2_plan.rds`、`plan_summary.csv` | 完整计划和请求预算 |
| `reference_shortlist.csv` | reference 初筛候选 |
| `calibration/` | 校准任务、随机流、证据和选择结果 |
| `frozen_design.rds`、`selected_M_map.csv` | 有实际 winner 时的冻结规则和完整映射，保留 `M=0` |
| `validation/` | 独立记录及 `classification.json` |
| `table8/table8.csv` | Table 8 汇总和联合分类 |
| `table8/table8_rct_pairs.csv` | 逐 trial 的 RCT reference 入组比较 |
| `aim2_status.csv` | 最终状态、候选 ID 和 `M_for_aim1` |

按实际完成阶段读取文件。

```r
status_file <- file.path(formal_plan_dir, "aim2_status.csv")
if (file.exists(status_file)) print(read.csv(status_file))
classification_file <- file.path(formal_plan_dir, "validation", "classification.json")
if (file.exists(classification_file)) {
  classification <- jsonlite::read_json(classification_file, simplifyVector = TRUE)
  print(classification[c("classification", "counts", "CP_bounds")])
}
table8_file <- file.path(formal_plan_dir, "table8", "table8.csv")
if (file.exists(table8_file)) print(read.csv(table8_file))
```

Validation 分类为 `passing`、`failing`、`inconclusive` 或 `incomplete_execution`。`M_for_aim1` 仅在分类为 `passing` 且报告位置 `M>0` 时填写。Aim 1 各方法共用该 `M_psi_star(41)`，按各自规则执行 CC 招募与 EC 使用。

Table 8 的 RCT reference 入组为停止路径的 `n_S`，或进入 Stage 2 后的 `n_S+2M`。逐条减去实际 `n_S+n_E+n_CC` 后按情景平均，得到 `mean_reduction_vs_rct`。未完成入组保留缺失。`positive_lower/upper` 表示未知决策的概率范围，CP 置信端点位于 classification 的 `CP_bounds`。

## 8. 常见错误

| 错误 | 处理 |
|---|---|
| 找不到文件 | 重新运行 `file.choose()` 并选择对应文件 |
| 缺依赖 | 安装依赖，保存首条 ERROR 及前后日志 |
| `unused argument (mode=...)` | 将 `mode` 传给 `prepare_aim2()`，并核对 runner 版本 |
| formal 拒绝网格或预算 | 按第 6 节填写冻结参数，探索性改动使用新 preview 计划 |
| integrity 或 resume 核对失败 | 核对原路径、配置、包、R 和源码，保留原 checkpoint |
| preview 没有 trial 输出 | 查看 `plan_summary.csv`，可能没有候选通过初筛 |

定位问题时保留执行行、第一条完整错误、`R.version.string`、`.libPaths()` 和输出目录。源码位置见 [函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)，随机流与 audit 机制见 [运行机制](CURRENT_RUN_MECHANISM_ZH.md)。
