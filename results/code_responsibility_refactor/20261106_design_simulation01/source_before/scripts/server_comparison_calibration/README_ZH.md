# 独立、预先规定的范围对照 calibration

用户于2026-11-05确认本组采用每候选每情景 **R=2000、B=B_boot=1000、validation=0**。本目录是包外调度、范围资格和证据适配，不修改已安装 `tsahec 0.1.0` 的函数或原主任务部署。原任务与本组各自有预先冻结的完整范围、候选、随机流、输出、MC评价及winner。

## 两组冻结范围

| 项目 | 原主任务 | 本组独立对照 |
|---|---|---|
| eta | .90,.91,...,.99 | .90,.91,...,.95 |
| theta_U | .35,.40,.45,.50,.55,.60 | .35,.40,.45,.50,.55,.60 |
| M grid | 140:200 | 121:180 |
| 阈值组合 | 60 | 36 |
| 完整映射去重后 shortlist | 最多3 | 最多3 |
| 每候选每情景 R | 2000 | 2000 |
| B、B_boot | 1000、1000 | 1000、1000 |
| 完整 trial 最大数 | 12000 | 12000 |
| independent validation | 本阶段不执行 | 0 |

共同固定：n_S=68、r_L=28、r_U=45；p0=.45、p1=.60；E prior Beta(1,1)、C prior Beta(9,11)；theta_L=.10；reference 初筛 .10/.80、原可行性界；working六主效应 Source PS + Normal prediction、primary support screening；xi=.50、kappa=.50、rho_min=.10、CC cap=M、单侧alpha_star=.05；n_H=230、lambda=.50、primary stable baseline、原DGP，无新增历史结局偏移。完整 trial 联合生成实际 Stage 1 基线及Y，x=41仅用于报告M。

本组 seed=2026110553，独立于原主任务 seed=2026110551。准备时读取原主任务的真实 config，计算其44000个已预留组件状态，同时保留此前未执行 R50 pilot 的 seed=2026110552 /1100个状态，再检查新44000个状态与全部历史登记不重用。不会为了获得不同结果自动换 seed。

各候选内部共用每情景2000份、capacity_M=180的基线储备及适用的11个组件流。每份历史基线230行、候选Stage 2基线360行；候选按实际M读取前2M行，实际入组由原设计决定。两组搜索之间使用不同流，并非逐条配对比较。

## 为什么需要独立的资格合同

已安装包的主正式 search validator 严格固定60对阈值和M140:200。该检查保持原样，新组不能套用主任务的来源或资格。

`comparison_contract.R` 定义另一套显式、固定的36对阈值和M121:180合同，并强制R2000/B1000/bootstrap1000、完整候选准备、原下游规则、真实production trial来源、任务和checkpoint一致性。底层仍调用原包的 `prepare_trial_batch(... production_context=...)`、`run_trial_batch()` 和 `simulate_production_trial()`，原始kernel record与production execution evidence均保留。

旧 mapping builder 的枚举仅有 `manuscript_grid`/`debug_subgrid`。本组在建表兼容字段中保留 `debug_subgrid` 表示非主网格；该枚举不是运行预算或校准证据。完整对照资格由新外层的 `prespecified_comparison_calibration` 规格、4000个真实requested任务/候选、来源和证据合同授予，不把已保存debug结果重新盖章。

本组search/evidence/frozen-winner使用独立schema。原主校准与validation validator继续拒绝这些schema。后续若要独立验证本组winner，需要显式支持该对照范围的validation合同；本次validation=0，不实现或启动这一步。

## 上传并校验

上传这两个文件至 `/gpfs/home/yk20y/tsahec_server_smoke`：

- `tsahec_comparison_R2000_20261105.tar.gz`
- `tsahec_comparison_R2000_20261105.tar.gz.sha256`

在服务器终端执行：

```bash
(
  set -euo pipefail
  WORK=/gpfs/home/yk20y/tsahec_server_smoke
  cd "$WORK"
  sha256sum -c tsahec_comparison_R2000_20261105.tar.gz.sha256
  test ! -e "$WORK/tsahec_comparison_R2000_20261105"
  tar -xzf tsahec_comparison_R2000_20261105.tar.gz
  cd "$WORK/tsahec_comparison_R2000_20261105"
  sha256sum -c SHA256SUMS
  printf '\nPASS: comparison deployment verified.\n'
)
```

上传包不包含替换的R package，无需重新安装。`config.example.json` 已配置现有208份来源的server registry、原正式config路径、新seed及新输出目录。原registry不追加或覆盖；其hash也会被冻结。

## 第一步：提交准备作业

先检查配置，随后提交：

```bash
CODE=/gpfs/home/yk20y/tsahec_server_smoke/tsahec_comparison_R2000_20261105
cat "$CODE/config.example.json"
JOB=$(sbatch --parsable "$CODE/prepare.sbatch")
JOB=${JOB%%;*}
printf 'Comparison preparation job ID: %s\n' "$JOB"
printf 'Preparation log: %s/prepare-%s.log\n' "$CODE" "$JOB"
squeue -j "$JOB"
```

`prepare.sbatch`：1CPU、8G、24小时，使用已验收个人library，数值线程固定为1。该阶段做精确PreP/最小M、去重/初筛/shortlist，生成本组4000份baseline-only储备、冻结search和运行清单。**完整trial/患者结局/bootstrap执行数为0。** 8G/24小时是资源上限，最终耗时与峰值RSS以日志为准。

准备成功日志：

```text
PASS: comparison plan prepared; no trial/bootstrap executed.
Plan directory: /gpfs/home/yk20y/tsahec_server_smoke/comparison121_180_R2000_20261105
```

准备失败保存 `preparation_failure.rds`。不得直接覆盖失败目录；先检查现场和job状态。完成后可查看：

```bash
PLAN=/gpfs/home/yk20y/tsahec_server_smoke/comparison121_180_R2000_20261105
cat "$PLAN/candidate_slots.csv"
```

`target_mappings.csv` 保存全体候选的完整x=29,...,44映射及是否进入shortlist，包括M=0。reference初筛没有候选时报告相应无可行设计，不扩大范围。

## 第二步：提交完整对照 calibration

准备结束、配置与shortlist核对后，在登录节点执行：

```bash
export R_LIBS_USER=/gpfs/home/yk20y/R/x86_64-redhat-linux-gnu-library/4.2
CODE=/gpfs/home/yk20y/tsahec_server_smoke/tsahec_comparison_R2000_20261105
PLAN=/gpfs/home/yk20y/tsahec_server_smoke/comparison121_180_R2000_20261105
bash "$CODE/submit_comparison.sh" "$PLAN"
squeue --me
```

每个array element独占一张候选的H0/H1各2000条，共4000条trial；最多2个候选并行。每个worker请求1CPU、8G、72小时，与原主任务分开由Slurm调度。两组各有2个worker时，合计最多4个候选worker；不保证集群同时分配全部请求。

每个worker与汇总log均用 `/usr/bin/time -v` 记录耗时和RSS。每条trial沿原引擎执行Stage 1→gate→M(x)→EC planning→recruitment/checkpoint→lock/top-up→final ATE/bootstrap。程序错误保存现场并停止，不转换为统计不拒绝。

`submit_comparison.sh` 保存array和collection job ID，collection依赖 `afterany`。不完整或失败时仍保留所有requested rows；不产生可交接winner。目录已有submission记录时拒绝伪装首次提交。

## 输出、证据和选择

- `comparison_manifest.rds`：已冻结规格、R2000预算、运行环境、来源/registry/所有不可变artifact指纹、任务数和Slurm文件。
- `candidate_preparation.rds`、`candidate_table.csv`、`aliases.csv`、`target_mappings.csv`、`candidate_slots.csv`：完整候选构建与筛选记录。
- `search_spec.rds`：全部候选batch、原下游规则、共享储备和随机流；test_only=FALSE、unit_test=FALSE。
- `rng_schedule.csv`、`main_reserved_rng.csv`、`unexecuted_pilot_reserved_rng.csv`：本组和既有任务预留状态；不改旧registry。
- `candidates/<id>/`：原包保存的逐条checkpoint、records、attempts、timings、失败现场；每情景第一条额外保存完整representative audit。
- `comparison_summary.csv`：每候选、每情景的M(41)、两条positive贡献、pi_plus、MCSE、CP上下界、入组人数和未知决策数。
- `comparison_evidence.rds`、`comparison_adapter.rds`：producer从原requested records计算，adapter再从实际checkpoint重读复算，并核对完整性、计数、预算、来源、排名与winner。
- `candidate_assessments.csv`、`ranking.csv`：保留原包不带资格的算术结果，数值未经四舍五入用于选择。
- `selection.json`：`completed_with_winner`、`no_admissible_design`或`incomplete_execution`；没有winner时必须JSON null。
- `frozen_comparison_winner.rds`：仅实际合格且完整执行后生成，包含完整M(x)、下游implementation、B/B_boot及证据来源；不是原主任务的winner。

MC条件与原主任务相同：H0的95% CP上界≤.05、H1的95% CP下界≥.80。现用R2000对应H0已知positive≤80、H1已知positive≥1636；未知和未完成任务不能当阴性或从分母删除。

合格规则按原顺序选择：H1 expected total enrollment最小；再按pi1+较高、maxM较小、meanM较小，以及原补充材料的eta/theta_U确定性并列顺序。保留所有candidate结果，不按中途表现追加R或重新搜索。冻结mapping的完整性锁与校准资格分开。

## 断点续跑和锁

`run_trial_batch()` 沿同一plan、同一candidate slot和原目录自动resume，完成任务不重跑；源文件、预算、规则、runtime或registry改变均拒绝混入。正常错误释放owned锁，强制kill可能留下锁。

原owner确认不在Slurm活动队列后，可以执行：

```bash
# 将candidate-REPLACE换成candidate_slots.csv中的真实ID。
Rscript --vanilla "$CODE/comparison.R" unlock "$PLAN" candidate-REPLACE
# 将1换成要恢复的slot，保留原冻结脚本和submission记录。
sbatch --array=1-1 "$PLAN/candidates.sbatch"
```

`unlock`会查询scheduler；owner仍运行或状态无法确认时停止。恢复作业结束后再提交原 `collect.sbatch`，不修改旧attempt/结果/随机流。

## 比较结论与验证边界

两组目前都只完成calibration阶段的选择，不等于independent validation。比较shortlist、M(41)、完整mapping、pi0+/pi1+的MC区间、H1预计入组和各自winner状态。pi1+包含Stage 1 early-positive，不能当作单独Stage 2 comparative power；参考情景条件不等于所有ATE-null下的uniform错误控制。

本组同时改变eta候选范围和M候选范围，观察到的差异不能全部归因于M下限。两组使用独立随机流，不能声称逐条配对。在两组之间再挑一条作为论文主规则，应另行明确选择对象和随后独立验证计划；本次不跨组挑选或启动验证。

本地测试审计列明真实检查数与0新增trial。合成R2000成功handoff只验证选择算术/接口，真实公共入口拒绝这些fixture。服务器新入口的准备、完整运行和实际winner状态，必须以服务器日志与checkpoint确认。
