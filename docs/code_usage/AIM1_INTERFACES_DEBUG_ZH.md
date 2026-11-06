# Aim 1：准备计划与单条四方法执行

> 本文保留原批次／开发过程说明。当前使用入口见 [user guide](../../user/README.md)，当前函数位置见 [core map](CORE_CODE_MAP.md)，文件移动见 [migration](CODE_MIGRATION_20261106.md)。历史路径和结果不代表当前可执行来源。

状态：仓库源码接口已实现并完成一组固定输入调试；尚未加入已安装的 `tsahec` 包公开接口。

## 两个入口

| 接口 | 目的与输入 | 输出 |
|---|---|---|
| `prepare_aim1_plan(spec)` | 检查显式设定，冻结固定 `x/M`、情景、方法、预算、来源和随机流；不生成患者 | 带完整性签名的 `tsah_aim1_plan`，包含任务表、真值、16 个组件随机状态及来源指纹 |
| `run_aim1_replicate(plan, setting_id, scenario_id, replicate_id)` | 执行计划中一条固定输入任务，生成一次共享基线，运行四种方法 | 四行方法结果、共享 packet、逐方法完整结果和独立 audit 目录 |

本轮 `x` 是 supplied fixed input。Stage 1 基线无条件生成，不生成 Stage 1 结局，也不执行 gate 或查询 M(x)。正式 Aim 1 的 M 交接需要后续接入 Aim 2 已选中并验证的规则。

## 当前用法

在项目根目录的 R 会话中：

```r
source("R/load_aim1.R")

spec <- list(
  n_S = 68L, x = 41L, M = 140L, n_H = 230L,
  scenario_ids = "H1",
  settings = list(stable_moderate = list(
    lambda = .50, baseline_profile = "stable"
  )),
  methods = c("support", "matching", "planning_only", "rct_only"),
  R = 1L, B = 100L, B_boot = 100L,
  master_seed = 2026110581L,
  manuscript_commit = "f7494c47be9e8f1caee6365d8affeedfb35d93d6",
  output_dir = "一个尚未使用的输出目录",
  M_source = "supplied_debug",
  kappa = .50, rho_min = .10, xi = .50,
  alpha_star = .05, p0 = .45, p1 = .60,
  prior_rng_schedule_files = list.files(
    "results", pattern = "^(rng_schedule|rng_streams)\\.csv$",
    recursive = TRUE, full.names = TRUE
  )
)

# 准备阶段不生成患者、不创建输出目录，也不改变调用者 RNG。
plan <- prepare_aim1_plan(spec)

# 执行时才生成患者、预测和结局，并运行四种方法。
# 本轮已完成这一执行；阅读结果无需再次调用。
# result <- run_aim1_replicate(plan, "stable_moderate", "H1", 1L)
```

示例封装位于 `examples/aim1_single_replicate.R`。`R` 声明计划中的重复任务数；当前没有新增外层批次调度器，单次 `run_aim1_replicate()` 只执行指定的一条任务。已完成任务的目录会被拒绝覆盖。

## 四种方法共享什么

- 共用同一组 68 人 Stage 1 基线、230 人历史基线及最多 280 人 Stage 2 候选基线和 ID 顺序。
- Support、Matching、planning-only 共用同一次 working Source PS 拟合和 100 × 140 的 Normal 预测 score bank。Matching 仅替换 planning 与 checkpoint 的筛选器；planning-only 复用 Support 的 planning 和完整初始分配序列。
- Support 与 Matching 各自按实际配额到首次 simultaneous checkpoint，执行重估、锁定及 capped CC top-up。Planning-only 完成初始配额后才筛选和锁定，不执行 checkpoint 重估或 top-up。RCT 每臂 140 人，不使用 EC。
- 四种方法完成全部 baseline-only 招募和 lock 后，才打开共同结局层。每个候选 ID 各有独立的 E/CC uniform；同一 ID、同一 arm 在不同方法下的概率、uniform 和 Y 一致。历史患者按 ID 共用结局。
- 各方法的 bootstrap 使用独立组件随机流。不同 cohort 之间不宣称 bootstrap 索引完全配对。

## 文件分工

| 文件 | 内容 |
|---|---|
| `R/simulation/aim1_plan.R` | 计划准备、校验、任务身份和随机流 |
| `R/simulation/aim1_replicate.R` | 共享 packet、ID/arm 结局 bank、四方法执行与错误现场 |
| `R/simulation/aim1_records.R` | 102 列方法记录与适用性检查 |
| `R/design/aim1_methods.R` | Matching bank 复用、Matching 实施和 planning-only end lock |
| `R/design/prototype_ec.R` | 原 planner 的可选 `capture_bank=TRUE`；默认路径保持不变 |
| `R/load_aim1.R` | 隔离加载入口 |
| `tests/test_aim1_methods.R` | 比较方法与 bank 接口局部测试 |
| `tests/test_aim1_interfaces.R` | 计划、配对、记录及错误停止的 50 项接口检查 |

## 读取本轮已保存结果

```r
audit <- "results/aim1_interface_debug/20261105_x41_M140_H1/stable_moderate__H1__00001"
records <- read.csv(file.path(audit, "method_records.csv"))
records[, c("method", "planning_ess", "n_cc_plan", "n_cc_final",
            "n_locked_ec", "ess_op", "ess_lock", "final_ec_ess",
            "ate", "se", "ci_lower", "ci_upper", "analysis_status")]
```

`shared_packet.rds` 保存完整预测 scores、planning 拟合、逐 draw 名单及共同结局 bank。每个 `methods/<method>/result.rds` 保留实际分配、lock、权重、bootstrap 索引和分析结果；对应 CSV 便于查看。

Planning-only 的 operational ESS 为 NA，完成招募时的 ESS 单独放在 `ess_lock`。RCT 的 EC ESS 为 NA、锁定人数为 0。Stage 2 入组和相对 RCT 节省使用 `N2=n_e+n_cc` 与 `2M-N2`，不把 Stage 1 的 68 人基线加入该列。

## 本轮边界

仅实现 stable primary baseline profile 和 `M_source="supplied_debug"`。尚未实现 Table 7 的 shift profile、正式 M 交接、Aim 1 外层批次控制器及 Tables 3–7 的正式汇总导出。本轮没有重新打包、安装或同步 GitHub，也没有运行正式 simulation、calibration 或 validation。单条结果不能证明 bias、coverage、Type I error 或 power。
