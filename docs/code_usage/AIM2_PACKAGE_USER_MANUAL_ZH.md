# tsahec 使用手册 · Simulation Aim 2

适用版本为 `tsahec 0.1.0`，对应稿件 commit `386214537f8dac33967dbc7576053ab533f0e262`。更新日期为 2026-11-05，当前正式 winner 尚未产生。

Aim 2 的完整流程为 PreP 生成 `M(x)` → reference 初筛 → 完整 hybrid trial 校准 → 选择并冻结规则 → 独立验证 → Table 8。`local_preview` 用于小样本试运行，`formal` 在选出 winner 后自动继续独立验证。

## 1. 准备文件

| 文件 | 来源 |
|---|---|
| `tsahec_0.1.0.tar.gz` | 维护者提供的源码安装包，可直接安装 |
| `run_simulation_aim2.R` | [下载固定版本](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_simulation_aim2.R)，在 GitHub 文件页下载原始文件 |

安装包的 SHA-256 为 `366e3f8179b4a3ad414222232913662219dbef22b56fc11adad342f5681e3d95`，runner 为 `3eb77844add0e64ea0a96560044085dfd1907d640d8cd626ef1af283d4d6704f`。runner 链接固定到已有工作分支的 commit。

将两个文件放进 `~/tsahec_server_smoke/input/`。本文使用以下目录，`~` 表示当前机器的 home。

```text
tsahec_server_smoke/
├── input/        # 安装包和 runner
├── R-library/    # 当前 R 环境安装的包
├── runs/         # 每次运行的独立目录
└── prior_rng/    # 正式运行需要的实际既往 RNG 登记
```

## 2. 安装并加载

从新的 RStudio 会话开始，在 Console 执行。安装和后续运行使用同一 R 版本。更换 R 环境时，为该环境重新安装包和依赖。

```r
work <- path.expand("~/tsahec_server_smoke")
lib <- file.path(work, "R-library")
pkg <- file.path(work, "input", "tsahec_0.1.0.tar.gz")
stopifnot(file.exists(pkg))
dir.create(lib, recursive = TRUE, showWarnings = FALSE)
.libPaths(c(lib, .libPaths()))

deps <- c("brglm2", "detectseparation", "jsonlite")
missing <- deps[!vapply(deps, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing)) {
  install.packages(missing, lib = lib, repos = "https://cloud.r-project.org")
}
stopifnot(all(vapply(deps, requireNamespace, logical(1), quietly = TRUE)))
install.packages(pkg, lib = lib, repos = NULL, type = "source")
library(tsahec, lib.loc = lib)

stopifnot(as.character(packageVersion("tsahec", lib.loc = lib)) == "0.1.0")
stopifnot(tsahec::stage1_gate(41L, 68L, r_L = 28L, r_U = 45L)$decision == "continue")
cat("PASS — tsahec 已加载\n", R.version.string, "\n")
cat("安装路径 ", find.package("tsahec", lib.loc = lib), "\n")
print(vapply(c("tsahec", deps), function(p) {
  as.character(packageVersion(p))
}, character(1)))
```

安装日志应出现 `* DONE (tsahec)`，最后输出 `PASS`。以后打开新的 R 会话，执行下面这段即可加载包和 runner。

```r
work <- path.expand("~/tsahec_server_smoke")
lib <- file.path(work, "R-library")
.libPaths(c(lib, .libPaths()))
library(tsahec, lib.loc = lib)
runner_file <- file.path(work, "input", "run_simulation_aim2.R")
stopifnot(file.exists(runner_file))
source(runner_file)
stopifnot("mode" %in% names(formals(prepare_aim2)))
```

`prepare_aim2()` 和 `run_aim2()` 由 runner 定义，其余执行引擎由包提供。

## 3. 配置并试运行

加载后，输入下面的例子。它生成一张候选 `M(x)` 表，H0/H1 各运行 5 条完整 trial，`B=B_boot=1000`。

```r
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

主方法为 working Source PS + Normal。固定规划参数为实验组 `Beta(1,1)`、对照组 `Beta(9,11)`、`theta_L=.10`、`alpha_star=.05`、`kappa=.50`、`rho_min=.10`、`xi=.50`。`M` 同时是 Stage 2 实验组人数目标和对照信息目标，实际 CC 招募由 EC 信息与招募规则计算。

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
| `file.exists(pkg) is not TRUE` | 用 `list.files(file.path(work,"input"))` 核对文件名和当前机器路径 |
| 缺依赖 | 安装依赖，保存首条 ERROR 及前后日志 |
| `unused argument (mode=...)` | 将 `mode` 传给 `prepare_aim2()`，并核对 runner 版本 |
| `sys.source()` 的参数变成 function | 把 `runner_file` 重新设为文件路径字符串 |
| formal 拒绝网格或预算 | 按第 6 节填写冻结参数，探索性改动使用新 preview 计划 |
| integrity 或 resume 核对失败 | 核对原路径、配置、包、R 和源码，保留原 checkpoint |
| preview 没有 trial 输出 | 查看 `plan_summary.csv`，可能没有候选通过初筛 |

定位问题时保留执行行、第一条完整错误、`R.version.string`、`.libPaths()` 和输出目录。源码位置见 [函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)，随机流与 audit 机制见 [运行机制](CURRENT_RUN_MECHANISM_ZH.md)。
