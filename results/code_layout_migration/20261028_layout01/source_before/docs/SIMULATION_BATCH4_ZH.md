# 第四批：重复运行、汇总与小规模 pilot

依据 Overleaf `6a31e0df97c5bf29b22afaf8` 的远端及本地 commit
`386214537f8dac33967dbc7576053ab533f0e262`，开始及交付前核对一致。
复用第三批完整 trial 和现有 design engine；没有修改稿件、DGP、统计公式或选择规则。

## 代码与接口

| 文件 | 目的、输入与输出 |
|---|---|
| `R/simulation_replicates.R` | `prepare_trial_batch()` 绑定已有 mapping、design、固定 scenarios、profiles 和 master seed，输出带完整性签名的任务及随机流计划；`run_trial_batch()` 串行运行或续跑，输出全部请求记录、timings、manifest；`read_trial_batch()` 只读查看中断或完成状态 |
| `R/simulation_summary.R` | `summarize_trial_records(records)` 输入每个请求任务一行的记录，输出按 phase/scenario/profile 分组的 decisions、enrollment、inference、paths、status、fallback 和 ESS 可用性表 |
| `R/simulation_pilot.R` | 一次准备两套有限 pilot；汇总成本并保存表。准备 mapping/truth 不计入逐条 trial 耗时 |
| `R/load_simulation_pilots.R` | 明确加载重复运行层；旧 `load_design.R` 和 `load_simulation.R` 的加载范围保留 |
| `R/simulate_complete_trial.R` | 只增加尾部可选 `component_streams=NULL` 参数及严格状态检查；默认行为和原十一条流完全保留 |
| `scripts/run_batch4_pilots.R` | 运行预定两个 pilot，保存配置、历史文件哈希和来源；不搜索、排序或判定设计合格 |
| `examples/run_small_workflow_pilot.R` / `examples/run_runtime_pilot.R` | 分别运行 workflow 或 runtime 的有限入口 |
| `tests/test_simulation_replicates.R` / `test_simulation_summary.R` / `test_batch4_compatibility.R` / `test_simulation_pilot.R` | 调度与恢复、人工记录分母、旧数值兼容、成本汇总检查；统一入口 `tests/run_batch4_tests.R` |

第一批正式 config 类和 TrialRecord 类仍未扩展；继续使用独立、显式的普通 lists 和紧凑记录。

## 本次预定任务

使用第三批单候选 `M=140` 的 **test-only、not-calibrated mapping**，覆盖 `x=29:44`。
`x=29:32` 的 `M=0` 保留；没有搜索正式 `140:200` grid。
Stage 1 为 `nS=68, rL=28, rU=45`；每条真实生成 X/Y 后再计算 x、执行 gate、查询 M。
固定六协变量 DGP、H0/H1 的 marginal risks、history `nH=230, lambda=.5` 与稿件一致。
mapping 和两套 scenario truth 只在准备阶段生成，不逐条重建或求解。

| Pilot | 每个情景 | B | B_boot | 实际任务 |
|---|---:|---:|---:|---:|
| Workflow | H0/H1 各 R=20 | 50 | 100 | 40 |
| Runtime profile 1 | H0/H1 各 R=5 | 20 | 20 | 10 |
| Runtime profile 2 | H0/H1 各 R=5 | 50 | 100 | 10 |
| Runtime profile 3 | H0/H1 各 R=5 | 100 | 100 | 10 |

这是用户指定的较小实现预算；没有运行稿件 R=100 的 workflow profile、正式 simulation、
R=2000 hybrid calibration 或 R=5000 independent validation。

## 随机流和恢复

Master seed 为 `20261026`。Workflow/runtime × H0/H1 使用四个固定槽位；
每个 replicate 保留 44 条 whole L'Ecuyer streams，十一组件每隔四条取一条。
不同 phase、scenario、replicate 和 component 无重叠，增加 R 保留原前缀。
runtime 同一 scenario/replicate 在三个 profile 间有意复用组件流；这些结果不合并为独立重复。
保存的 `rng_schedule.csv` 及 trial checkpoint 是重放依据，不能仅将 master seed 交回旧 factory。

逐条原子保存 checkpoint 和 manifest。Resume 核对配置、来源文件哈希、R/platform/package 版本、
任务身份、checkpoint bytes 和 RNG 状态；跳过已完成任务，失败任务使用原状态重试。
可恢复 checkpoint 已写而 manifest 尚未更新的中断窗口。预留 attempt 先持久化。
失败尝试的 wall/user/system 时间保留，不能作为新的独立 trial。
程序或数据错误保存现场并停止，不转换成不拒绝。
若中断发生于 checkpoint 写入和记录其自身写入耗时之间，该次 checkpoint I/O 耗时可能不可用；
不会补造测量值。Progress callback 错误保留已经完成的科学决策。

## 分母与解释

所有请求任务保留在 program decision 的分母。提前停止或 M=0 时 phi2=NA 为未运行，
phi_pos 已知；它们不是 unresolved。未知决策给出 `[r/R,(r+u)/R]`，不删除后报告完整概率。
π0+、π1+ 包括 Stage 1 positive 路径，不另加解析 tail probability。
仅在全部招募已知时报告完整平均 enrollment 及 MCSE；不完整时只给有明确 n 的诊断汇总。
Stage 2 rejection、估计可用率及 CI availability 使用相应 Stage 2 分母，
coverage 另报告有效 CI 数；不把没有区间的试验解释为有效不拒绝。
空 EC 的实测 ESS=0 保留，未执行或 unavailable ESS 保持 NA。

## 实际运行与成本

输出目录：`results/batch4_pilots/20261026_batch4/`。
70/70 completed，程序错误和未知决策均为 0；总 driver elapsed 59.058 秒，
mapping/scenarios/schedule 准备为 2.442 秒。此耗时反映本次机器与调用，不是正式预算预测。

Workflow H0：4 futility、10 continuation M0、6 Stage 2；
H1：3 early positive、17 Stage 2。H0 positive 为 1/20，H1 为 18/20。
这些小样本描述不能判定 admissibility、power、coverage 或 Type I error control。

Runtime 每个 scenario/profile 均有 4 条 Stage 2 和 1 条提前停止。

| B / B_boot | H0 全 trial 平均秒 | H1 全 trial 平均秒 | H0 Stage 2 平均秒 | H1 Stage 2 平均秒 |
|---|---:|---:|---:|---:|
| 20 / 20 | .2326 | .2338 | .28975 | .29150 |
| 50 / 100 | 1.0070 | 1.0428 | 1.25800 | 1.30275 |
| 100 / 100 | 1.0292 | 1.0682 | 1.28575 | 1.33450 |

trial_total 不含外部 audit/checkpoint I/O；final_analysis 包括 bootstrap，未另拆 bootstrap 时间。
没有丢弃 warm-up trial；首次调用开销保留在原任务。另存实际预测 draw、bootstrap attempt、
Firth retry 次数以及各阶段耗时。B 改变可以改变 ESS、CC 目标、checkpoint、lock 和招募。

## 检查、audit 与运行

新增四套局部检查共 125 项；既有单条三套检查 162 项及原单条/历史同样本回归通过。
显式传入旧十一流并改变 seed metadata，仍恢复相同科学对象；原默认 factory 未变。
另对实际 70 条结果执行完成后 resume smoke check，禁止 runner 被调用，以检查无重复执行。
独立检查及机器报告位于 `results/batch4_verification/`。

保存全部任务的 compact checkpoint、records、随机流、stage timings、runtime evidence、
分组汇总、来源、环境及历史校验。两个完整 audit 预先指定为 workflow H0/H1 的 replicate 1，
没有按显著性挑选。完整二进制恢复包及校验说明位于 `results/batch4_delivery/`；
GitHub 同时保留可直接查看的汇总和本批代码，避免逐条生成全部展示文件。

```sh
/opt/homebrew/bin/Rscript tests/run_batch4_tests.R
/opt/homebrew/bin/Rscript scripts/run_batch4_pilots.R results/batch4_pilots/new_run all
/opt/homebrew/bin/Rscript scripts/run_batch4_pilots.R results/batch4_pilots/new_run all resume
```

新运行目录必须不存在；resume 必须显式指定原目录与完全一致的配置及来源。
本次没有更改旧 audit 的 manuscript 标识，也没有改变 D1–D6 的统计公式。

待后续讨论/实现：working Source PS versus oracle pilot、正式 B/B_boot 精度/稳定性、
完整候选筛选与 hybrid calibration、independent validation、跨候选 M 的共同患者序列。
本批 cost pilot 不回答这些科学问题；临床 review 继续明确标为 synthetic DGP 假设。
