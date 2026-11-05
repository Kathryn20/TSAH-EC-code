# tsahec 使用手册 · Simulation Aim 2

更新日期为 2026-11-05。本文对应 `tsahec 0.1.0`、本地已核对的源码安装包和下文固定版本的 Aim 2 runner。包内正式执行规则对应稿件 commit `386214537f8dac33967dbc7576053ab533f0e262`。稿件或包更新后，应重新核对参数和接口。

本手册给出安装、参数输入、试运行、正式流程、续跑和结果读取的方法。本次文档更新进行了接口与语法检查。服务器安装和验收仍待执行，当前没有正式选中的规则。

## 1. 运行后会得到什么

Aim 2 从每条试验的 Stage 1 基线和结局开始，执行 gate，按完整候选映射查询 `M(x)`，再执行适用的 Stage 2 EC planning、招募、锁定、top-up 和最终 ATE 检验。`M` 表示 Stage 2 实验组人数目标，同时是对照信息目标。实际新招募 CC 人数由 EC 信息和招募规则计算。

运行顺序为

```text
输入参数
  → PreP 生成完整 M(x) 候选表
  → 去重和 Binomial reference 初筛
  → shortlist 中每张表分别运行 H0 / H1 完整 trial
  → 用完整 hybrid 结果和 MC 条件选择规则
  → 冻结实际 winner
  → 独立 validation
  → Table 8 和适用的 M_for_aim1
```

`local_preview` 执行到 shortlist 的小样本评价，供检查流程、结果字段和运行成本。`formal` 在完成实际校准并选出 winner 后，自动衔接独立验证和 Table 8 导出。当前正式 runner 把校准与验证连在同一次调用中。

| 你现在要做的事 | 入口 | 主要产物 |
|---|---|---|
| 验证服务器安装和续跑 | 第 4 节的服务器 smoke 脚本 | 10 条 trial、audit、runtime 和续跑核验 |
| 自己给参数，少跑几条完整 trial | 第 5 节的 `local_preview` | 候选表、逐条记录、H0/H1 试运行汇总 |
| 按冻结稿件完成规则选择和验证 | 第 8 节的 `formal` | 校准证据、实际 winner、独立验证和 Table 8 |

## 2. 需要取得的文件

配套使用以下三个文件。`run_simulation_aim2.R` 是独立 runner，安装包之外还需要取得这份文件。仓库根目录用于维护源码，直接安装现成的 `.tar.gz` 最便于复现本文步骤。

| 文件 | 用途 | 取得位置 |
|---|---|---|
| `tsahec_0.1.0.tar.gz` | 安装真实的 R package | 由维护者提供的源码安装包，核对下表 SHA-256 |
| `run_simulation_aim2.R` | 定义用户层的 `prepare_aim2()` 和 `run_aim2()` | [固定版本文件](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_simulation_aim2.R) |
| `run_section42_server_smoke.R` | 服务器串行安装验收和跨进程续跑 | [固定版本文件](https://github.com/Kathryn20/TSAH-EC-code/blob/cd7c62eca4931efc0b1b5eb371898f471ade7c0a/scripts/package/run_section42_server_smoke.R) |

以上脚本目前位于已有工作分支 `codex/section42-three-grid-prescreen-20261104`。链接固定到已核对的 commit，登录有权限访问该 private 仓库的账号后，打开文件并使用 GitHub 的原始文件下载功能。`main` 上本手册的发布与脚本分支的合并是分别维护的事项。

| 文件 | SHA-256 |
|---|---|
| `tsahec_0.1.0.tar.gz` | `366e3f8179b4a3ad414222232913662219dbef22b56fc11adad342f5681e3d95` |
| `run_simulation_aim2.R` | `3eb77844add0e64ea0a96560044085dfd1907d640d8cd626ef1af283d4d6704f` |
| `run_section42_server_smoke.R` | `f1bdcabc84d7326868ebe108475b3a03997b02d823156c70d4eed59b08e6660f` |

在一台机器上建好以下目录。本文统一使用 `~/tsahec_server_smoke` 作为示例项目目录。FSU 用户 yk20y 对应 `/gpfs/home/yk20y/tsahec_server_smoke`。Mac 用户的 `~` 会展开为本机 home。

```text
tsahec_server_smoke/
├── input/                     # 上传或下载的安装包和两份 runner
├── R-library/                 # 本机、本 R 环境安装的包
├── runs/                      # 每次运行自动创建新子目录
└── prior_rng/                 # 正式运行前整理的实际既往 RNG 登记
```

安装包可以直接保持 `.tar.gz` 格式。R 安装时会解包。Linux 服务器需要在服务器上安装源码包，Mac 上的已安装 library 供本机使用。

## 3. 在 RStudio Console 安装并检查

先把三个输入文件放到 `input/`。从新的 R 会话开始，在 RStudio Console 粘贴下面的 R 代码。安装阶段会访问 CRAN 下载缺失依赖。

FSU 的 RStudio 安装与第 4 节终端验收使用同一个 R 版本。本文的终端例子加载 R/4.4.0，因此 RStudio 会话也选择 R 4.4.0。若选择其他版本，在该版本对应的环境重新安装并验收，给不同 R 环境分配各自的 library。

```r
work <- path.expand("~/tsahec_server_smoke")
input <- file.path(work, "input")
lib <- file.path(work, "R-library")
pkg <- file.path(input, "tsahec_0.1.0.tar.gz")
cat(R.version.string, "\n", R.version$platform, "\n")

if (!file.exists(pkg)) {
  stop("找不到安装包，请核对上传目录和文件名。预期路径为 ", pkg)
}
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
gate <- tsahec::stage1_gate(41L, 68L, r_L = 28L, r_U = 45L)
stopifnot(identical(gate$decision, "continue"))
cat("PASS — tsahec 已加载，x=41 的 gate 为 continue\n")
cat("安装路径 ", find.package("tsahec", lib.loc = lib), "\n")
print(vapply(c("tsahec", deps), function(p) {
  as.character(packageVersion(p))
}, character(1)))
```

安装时应看到 `* DONE (tsahec)`。最后的版本输出和 `PASS` 确认当前 R 会话能加载并调用该包。依赖版本随服务器已有安装或 CRAN 安装结果记录。历史本地验收使用 `brglm2 1.1.1`、`detectseparation 0.4.0`、`jsonlite 2.0.0`，服务器验收需要记录实际版本。

以后每次打开新的 R 会话，用下面几行加载已安装的包和配套 runner。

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

`source()` 只在这里加载函数定义。`prepare_aim2()` 和 `run_aim2()` 来自 runner 文件，调用时使用普通函数名。DGP、design engine、批处理和报告函数由已安装的 `tsahec` 提供。

## 4. FSU Open OnDemand 的首次服务器验收

在 Open OnDemand 的 Files 页面上传文件，在 RStudio Server 计算会话中安装。若从 HPC Shell Access 开始，先申请计算节点，再加载 R。FSU 的模块和队列可用性以当时系统为准。下列例子使用官方文档列出的 R/4.4.0 和 `webproxy`，后者提供计算节点安装依赖时的网络访问。 [FSU R 文档](https://docs.rcc.fsu.edu/software/R/) · [FSU 交互作业文档](https://docs.rcc.fsu.edu/hpc/submitting-jobs-tutorial/)

下面是终端命令，分别在分配前、分配后执行。

```bash
srun --pty --ntasks=1 --cpus-per-task=1 --mem=3G --time=01:00:00 /bin/bash -l
```

```bash
module load R/4.4.0 webproxy
hostname
Rscript --version
```

已有安装后，在该计算节点终端执行下段。先核对脚本哈希，再在两个独立 R 进程中执行 `start` 和 `resume`。`start` 在第 3 条持久化 checkpoint 后按计划结束，`resume` 继续同一批次。

```bash
(
  set -e
  set -o pipefail
  WORK="$HOME/tsahec_server_smoke"
  export R_LIBS_USER="$WORK/R-library"
  cd "$WORK/input"
  sha256sum -c <<'SHA256'
f1bdcabc84d7326868ebe108475b3a03997b02d823156c70d4eed59b08e6660f  run_section42_server_smoke.R
SHA256
  mkdir -p "$WORK/runs"
  RUN="$(mktemp -d "$WORK/runs/server_smoke_XXXXXX")"
  printf 'Audit directory: %s\n' "$RUN"
  /usr/bin/time -v Rscript --vanilla run_section42_server_smoke.R start "$RUN" 2>&1 |
    tee "$RUN/start.log"
  /usr/bin/time -v Rscript --vanilla run_section42_server_smoke.R resume "$RUN" 2>&1 |
    tee "$RUN/resume.log"
  cat "$RUN/workflow_summary.csv"
  cat "$RUN/runtime_summary.csv"
  cat "$RUN/resume_verification.csv"
  du -sh "$RUN"
)
```

此脚本固定 H0/H1 各 `R=5`、`B=B_boot=1000`，使用一张完整候选映射。检查 `completed_trials=10`、`skipped_previously_completed=3`，以及前 3 条 RDS 的 MD5 和 attempt 次数在续跑前后相同。`/usr/bin/time -v` 在 Linux 上把峰值 RSS 记为 kbytes。`formal_calibration_trials` 和 `formal_validation_trials` 都为 0。这些输出用于服务器实现与成本验收。

## 5. 用户自己输入参数的小样本 Aim 2

先执行第 3 节的加载代码。下面的例子输入一对阈值，在 `140:200` 生成完整候选映射，H0/H1 各跑 5 条。可以先单独运行到 `prepare_aim2()`，查看任务数后再调用 `run_aim2()`。

```r
dir.create(file.path(work, "runs"), recursive = TRUE, showWarnings = FALSE)
new_output <- tempfile("aim2_preview_", tmpdir = file.path(work, "runs"))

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
    output_dir = new_output,
    calibration_seed = 2026110511L
  ),
  report = list(x_for_aim1 = 41L)
)

plan_dir <- prepare_aim2(aim2, mode = "local_preview")
print(read.csv(file.path(plan_dir, "plan_summary.csv")))
print(read.csv(file.path(plan_dir, "reference_shortlist.csv")))
cat("请记录本次目录 ", plan_dir, "\n")
```

上面的 seed 是文档示例。每次新研究任务应事先登记实际使用的 seed，并核对自己的既往运行。此 preview 入口沿用 test-only 批处理，正式入口的既往 RNG 登记检查见第 8 节。

`prepare_aim2()` 进行精确 PreP、去重和 reference 初筛，保存配置和计划。它会消耗计算时间，但尚未生成患者。新输出目录由函数创建，因此这里用 `tempfile()` 取得一个尚不存在的路径。

确认计划后，下面这行才开始逐条生成患者并运行适用的 Stage 2 和 bootstrap。

```r
preview <- run_aim2(plan_dir)
```

若想重现此前的 30 对阈值试运行，将 `eta_grid` 改为 `(90:95) / 100`，`theta_U_grid` 改为 `seq.int(40L, 60L, by = 5L) / 100`。使用新的 `output_dir` 重新准备计划。多个参数组合可能给出完全相同的 `M(x)`，去重后最多推进 3 张映射。每张入选表运行 H0/H1 各 `R_calibration` 条，因此任务上限为 `3 × 2 × R_calibration`。

| 用户输入 | 含义及当前接口 |
|---|---|
| `n_S` | 每条 Stage 1 实验队列人数 |
| `r_L`, `r_U` | `x <= r_L` futility，`x >= r_U` early positive，其余 continuation |
| `p0`, `p1` | 两种参考情景的实验组边际响应率，对照参考率为 `p0` |
| `M_range` | 预先规定的候选 Stage 2 实验组人数，程序在此范围内逐值找 PreP 最小可行人数 |
| `eta_grid` | 后验 superiority probability 的门槛候选 |
| `theta_U_grid` | PreP 的规划门槛候选 |
| `R_calibration` | preview 中每张映射、每种情景的完整 trial 条数，允许整数 1–200 |
| `R_validation` | preview 固定为 0 |
| `B` | 每条进入 Stage 2 的 trial 的 EC planning 预测 cohort draw 数 |
| `B_boot` | 每条适用的最终分析的 bootstrap 预算 |
| `x_for_aim1` | 报告该位置的映射值，不固定模拟中实际生成的 Stage 1 响应数 |
| `calibration_seed` | 批处理主 seed，组件流由已有接口分配 |
| `output_dir` | 本次新计划的绝对目录，续跑时保持原目录 |

当前 preview 沿用的主方法为 working Source PS + Normal prediction。规划 priors 为实验组 `Beta(1,1)`、对照组 `Beta(9,11)`，`theta_L=.10`，Stage 2 单侧 `alpha_star=.05`，`kappa=.50`、`rho_min=.10`、`xi=.50`。这些值由当前版本实现提供。接口检查允许 preview 的 `B>=1`、`B_boot>=2`，预算是否达到研究精度要求需要另行评价。

## 6. 怎样读取并理解 preview 结果

```r
summary_file <- file.path(plan_dir, "preview_candidate_summary.csv")
if (file.exists(summary_file)) {
  preview_summary <- read.csv(summary_file)
  print(preview_summary)
}

plan <- readRDS(file.path(plan_dir, "aim2_plan.rds"))
ids <- plan$preparation$shortlist_ids
if (length(ids)) {
  id <- ids[[1L]]
  mapping <- plan$preparation$candidates[[id]]$target_rule$mapping
  print(mapping)
  batch <- tsahec::read_trial_batch(file.path(plan_dir, "preview", id))
  print(batch$records[, c("task_id", "scenario_id", "status", "x", "M",
                         "path", "stage1_positive", "stage2_positive",
                         "phi_pos", "n_new")])
}
```

每条 trial 使用自己生成的 `x` 查询同一张冻结映射。Stage 1 停止路径结束当次试验，continuation 查到 `M=0` 也结束当次试验。其余路径按对应 `M(x)` 执行 Stage 2。完整映射保留所有 continuation 的 `x` 和 `M=0`。

| 汇总列 | 如何阅读 |
|---|---|
| `M_at_report_x` | 候选表在 `x_for_aim1` 处的人数，仅供查看该候选 |
| `R` | 该候选、该情景的 requested trial 总数 |
| `early_positive` | Stage 1 达到上界的阳性次数 |
| `ate_positive` | continuation 后 Stage 2 ATE 检验阳性次数 |
| `stage2_started` | 实际进入 Stage 2 的 trial 数 |
| `pi_plus` | 两条互斥阳性路径计数相加后除以全部 requested R，全部决策已知时给出点估计 |
| `mc_lower`, `mc_upper` | 两侧 95% Clopper–Pearson 端点，未知决策按保守方式计入上下界 |
| `unresolved` | 决策未知数，软件错误仍会保存现场并停止 |
| `mean_new_enrollment` | Stage 1 加实际 Stage 2 E/CC 的平均新入组人数，历史 EC 不计入新招募 |
| `validation_status`, `test_only` | preview 固定为 `not_performed` 和 `TRUE` |

全部决策已知时，手工核对

\[
\widehat\pi_j^+
=\frac{N_{\text{early},j}+N_{\text{ATE},j}}{R_j}.
\]

例如 H1 请求 10 条，Stage 1 early positive 为 0，Stage 2 ATE positive 为 7，则 `pi_plus=.70`，分母为全部 10 条。`7 / stage2_started` 是进入 Stage 2 后的条件拒绝比例。两种分母回答不同的问题。

`pi0+` 和 `pi1+` 分别评价 reference null、reference alternative 下出现任一 positive program decision 的概率。`pi1+` 包含 benchmark-based Stage 1 early positive。Stage 2 的 `alpha_star=.05` 是比较检验的 nominal level。两种 reference 情景的结果用于稿件规定的校准范围。

当前实现的 MC 合格条件为 `H0 mc_upper <= .05` 且 `H1 mc_lower >= .80`，并要求预定搜索完整。小 R 时置信界很宽。即使 H0 的点估计为 0，仍需看上界。preview 汇总用于流程和成本检查，正式 winner 的资格由正式证据链判定。

preview 候选共用适用的组件随机流。若它们在实际生成的 `x` 处给出同样的 `M`，观察到相同汇总是可能的。配对比较应核对实际任务和流记录。

## 7. 中断以后怎样续跑

先记录 `plan_dir` 的完整路径。重新打开同版本 R、同一安装环境和同一 runner 后，执行第 3 节的加载代码，再把路径换成终端先前打印的真实路径。

```r
plan_dir <- "/absolute/path/to/the/existing/aim2_run"
stopifnot(file.exists(file.path(plan_dir, "aim2_plan.rds")))
result <- run_aim2(plan_dir, resume = TRUE)
```

续跑读取原 `aim2_plan.rds`、batch specification 和 checkpoint，跳过完成的 trial。它核对绝对输出目录、配置签名、R/runtime 和安装源码。正式模式还核对既往 RNG 登记指纹。

改变 grid、R/B/B_boot、seed、包或路径后，应建立新任务目录。Mac 上的 sealed plan 或 checkpoint 传到 Linux 后，原 runtime 和来源核对可能失败。在执行主机重新准备计划并登记随机流，保留原 audit 作为参照。

## 8. 正式 Aim 2 的条件和调用

正式启动前要完成服务器验收、正式容量测量和运行资源确认，并整理实际既往随机流登记。`prepare_aim2()` 保存计划，仍需完成这些运行前置工作。现有资源缺项见 [Batch 12 preflight](../BATCH12_PREFLIGHT.md)。

当前正式配置要求以下固定值。更换科学参数时先形成新的 preflight 和对应实现版本。

| 项目 | 正式值 |
|---|---|
| Stage 1 | `n_S=68, r_L=28, r_U=45` |
| Reference | `p0=.45, p1=.60` |
| 候选 M | `140:200` |
| eta | `(90:99)/100` |
| theta_U | `seq.int(35L,60L,by=5L)/100` |
| 参数组合和 shortlist | 60 对阈值，完整映射去重后初筛，最多 3 张表 |
| 每候选每情景 calibration R | `2000L` |
| 每情景 independent validation R | `5000L` |
| B、B_boot | `1000L`、`1000L` |
| MC 条件 | 95% CP 上界 `U0<=.05`、下界 `L1>=.80` |

正式 `rng_registry_dir` 需要现存的真实 `rng_schedule.csv`，CSV 中有可用的 `rng_state` 列。把所有适用既往登记按原相对目录组织到同一根目录，核对来源与完整性。仅创建空文件夹不能通过 installed-package 的正式检查。当前任务的输出放在登记目录之外。

在执行主机加载包和 runner 后，可以填写并准备下面的正式计划。两个 seed 是示例，运行前需要与实际登记核对并冻结。

```r
registry <- file.path(work, "prior_rng")
schedules <- list.files(registry, pattern = "^rng_schedule\\.csv$",
                        recursive = TRUE, full.names = TRUE)
if (!length(schedules)) {
  stop("请先整理和核对实际既往 RNG 登记，再准备正式计划。")
}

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

若最多 3 张表进入 shortlist，正式 calibration 共请求 12,000 条完整 trial。有实际 winner 时，independent validation 再请求 10,000 条。Stage 1 停止和 `M=0` 路径仍属于 requested trial，只是后续 Stage 2 工作量较少。

完成前置核对并决定启动后，下一行会执行正式校准，并在有 winner 时自动执行正式验证和 Table 8 导出。

```r
formal_result <- run_aim2(formal_plan_dir)
```

合格候选先按 H1 的平均总新入组最少排序，再按 H1 阳性概率更高、最大 `M(x)` 更小、平均 `M(x)` 更小排序。实现最后按 eta、theta_U 保持确定顺序，使用原数值进行排名。没有合格候选时返回 `no_admissible_design` 并保留空 selection。搜索未完成时产生 incomplete 证据，不能交接 winner。

当前两个 controller 和 `run_trial_batch()` 按串行执行。服务器有多核仍需专门核验调度、随机流和写盘。每个 batch 的 checkpoint 由一个执行进程管理。并行候选或分片接口需要完成专门实现和串并行一致性检查后使用。

## 9. 正式结果在哪里，以及如何交给 Aim 1

| 路径 | 产生时点和含义 |
|---|---|
| `aim2_plan.rds` | 准备阶段保存的完整计划 |
| `reference_shortlist.csv` | Binomial reference 初筛候选 |
| `plan_summary.csv` | 请求任务数和预算概览 |
| `calibration/` | 正式 search specification、任务、随机流、证据和选择结果 |
| `frozen_design.rds` | 实际 winner 存在时冻结的完整下游规则 |
| `selected_M_map.csv` | winner 的完整 `M(x)`，包括 `M=0` |
| `validation/` | 新随机流下的独立记录、classification 和运行状态 |
| `table8/table8.csv` | 正式验证记录汇总，含联合分类 |
| `table8/table8_rct_pairs.csv` | 逐 trial 的 RCT reference 入组比较 |
| `aim2_status.csv` | 最终状态、候选 ID、报告位置和适用的 `M_for_aim1` |

可在正式流程返回后读取已有文件。文件是否出现取决于实际推进到的阶段。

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

正式 validation 的联合分类包括 `passing`、`failing`、`inconclusive` 和 `incomplete_execution`。`aim2_status.csv` 的 `M_for_aim1` 仅在 validation 为 `passing` 且 `M(x_for_aim1)>0` 时填写。若有 winner 但验证未通过或尚不确定，保留完整记录和对应分类。

Table 8 的 `positive_lower`、`positive_upper` 是未知决策对应的概率范围，MC 的 CP 端点另存于 validation classification 的 `CP_bounds`。实际完整决策下，前两列可相等。以字段定义读取结果。

RCT reference 的逐条新入组为 Stage 1 停止或 `M=0` 时的 `n_S`，进入 Stage 2 时的 `n_S+2M`。TSAH-EC 实际新入组为 `n_S+n_E+n_CC`。逐条相减后按情景平均，得到 Table 8 的 `mean_reduction_vs_rct`。未完成的入组保留缺失。

Aim 1 的固定输入比较使用 `M_for_aim1` 对应的 `M_psi_star(41)`，各方法共享该目标值，后续的 CC 招募与 EC 使用按各自规则计算。现在用于调试的 `M=140` 可以检验 Aim 1 流程，正式数值结果需要实际校准和独立验证的交接。

## 10. 常见问题和定位

| 现象 | 核对与处理 |
|---|---|
| `file.exists(pkg) is not TRUE` | 在当前机器确认安装包真实路径。Open OnDemand Files 上传位置、RStudio `path.expand("~")` 和 `list.files(input)` 应一致 |
| 缺 `brglm2` 或 `detectseparation` | 在当前 R 的 library 中安装依赖，保留首条安装 ERROR 和上下文。FSU 计算节点安装时核对 webproxy |
| `unused argument (mode=...)` | `mode` 传给 `prepare_aim2()`。检查加载的 runner 是否有 `mode` 形参 |
| `sys.source()` 报参数像一段 function | 路径变量被覆盖。重新把 `runner_file` 赋值为字符串路径，再加载 |
| formal 要求 frozen `eta_grid` | 核对正式 60 对阈值，改变网格的探索用 `local_preview` 和新的输出目录 |
| frozen target integrity 失败 | 保留原文件，核对手工改动、包、R 版本和来源。新环境重新构造计划，原 audit 保留 |
| resume 配置或来源不一致 | 回到原路径和环境恢复原任务，或为新配置创建新任务 |
| preview 没有 trial 输出 | 先看 `plan_summary.csv` 和 shortlist，初筛可能没有推进候选 |
| 小 R 的 `pi_plus` 看起来符合阈值 | 同时看 MC 上下界和 `test_only`，正式资格取决于完整正式校准与证据核验 |

发生错误时，保存执行的那一行、第一条完整错误、前后日志、当前 `R.version.string`、`.libPaths()`、`find.package("tsahec")` 和本次输出路径。保留 checkpoint 和失败现场，继续定位原任务。

## 11. 进一步阅读

- [当前运行机制](CURRENT_RUN_MECHANISM_ZH.md) 说明输入、组件流、checkpoint 和 audit 的关系。
- [代码导航](../CODE_LAYOUT_GUIDE_ZH.md) 和 [当前函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md) 用于定位 design、simulation、calibration、validation 的实现。
- [历史运行指南](RUN_GUIDE_ZH.md) 保留 2026-10-27 的源码入口及旧状态快照，installed-package 的用户流程见本手册。

