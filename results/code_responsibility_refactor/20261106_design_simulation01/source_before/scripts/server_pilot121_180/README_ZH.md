# 独立服务器 pilot：M=121:180，R=50，B=B_boot=1000

本入口复用已经验收的已安装 `tsahec 0.1.0`。无需重新安装；不修改包内函数、正式 calibration 部署、正在准备的正式搜索或历史 audit。

## 冻结的科学配置

- Stage 1：n_S=68，r_L=28，r_U=45；完整 trial 自行联合生成 Stage 1 基线和结局。
- H0：p_E=p_C=.45；H1：p_E=.60，p_C=.45。
- E planning prior=Beta(1,1)，C planning prior=Beta(9,11)，theta_L=.10。
- eta=.90,.91,.92,.93,.94,.95；theta_U=.35,.40,.45,.50,.55,.60。
- 候选 M=121:180，步长1。完整 continuation 集合 x=29,...,44，保留 M=0。
- PreP minimum-M、完整映射去重、Binomial reference 初筛/可行性界/排序均复用现有内核；reference 阈值 .10/.80，最多3个 shortlist。
- Working 六主效应 Source PS + Normal prediction、primary support screening。
- xi=.50，kappa=.50，rho_min=.10，CC cap=M，alpha_star=.05（单侧）。
- 历史 n_H=230，lambda=.50，primary stable baseline，复用原 DGP 且不增加历史结局偏移。
- 每候选每情景 R=50，B=1000，B_boot=1000；最多300条完整 trial。
- independent validation=0；x=41只用于报告 M，不替代完整 trial 中实际生成的 x。

这是变更范围后的 `exploratory_pilot`，`grid_scope=debug_subgrid`，`test_only=TRUE`。不生成正式 producer artifact、正式 winner 或 validation bundle。原正式作业保留原 grid 和预算。

## 随机流与候选配对

配置模板预先指定新 pilot seed=2026110552。运行前核对208份来源组成的历史 registry，并从 `active_formal_config` 的实际 master seed 重新计算正式 R=2000 的44,000个组件状态预留；只计算 RNG states，不为该正式计划生成患者。pilot 的1,100个组件状态不得与这些预留和历史状态重叠。冲突时停止，不在程序中寻找其他 seed。

各候选共用 H0/H1 每情景50份、capacity_M=180的基线储备：每份历史230行、Stage 2 候选基线360行。每条 trial 按实际 M 取前2M行；储备人数不等于实际招募人数。Stage 1、结局、allocation、prediction、bootstrap 使用现有11个命名组件。候选共用组件起始状态，并不保证不同 cohort 的结局或 bootstrap indices 逐行相同。

## 服务器部署与准备

服务器既有 package library：

```bash
export R_LIBS_USER=/gpfs/home/yk20y/R/x86_64-redhat-linux-gnu-library/4.2
```

将交付的 `tsahec_pilot121_180_20261105.tar.gz` 和同名 `.sha256` 上传到 `/gpfs/home/yk20y/tsahec_server_smoke`。在服务器终端执行：

```bash
WORK=/gpfs/home/yk20y/tsahec_server_smoke
cd "$WORK"
sha256sum -c tsahec_pilot121_180_20261105.tar.gz.sha256
test ! -e "$WORK/tsahec_pilot121_180_20261105" || { echo 'Deployment already exists; inspect before extracting.'; exit 1; }
tar -xzf tsahec_pilot121_180_20261105.tar.gz
PILOT_CODE="$WORK/tsahec_pilot121_180_20261105"
cd "$PILOT_CODE"
sha256sum -c SHA256SUMS
cat config.example.json
```

注意：模板指向实际已验收的 server registry 和正在准备的 formal config，不读取 Mac mini。若这些路径有改动，先在独立 config 文件中显式修改；一旦 plan 冻结，改动来源、预算、规则或旧 registry 会拒绝续跑。

准备阶段包含精确映射计算和100份 baseline-only 储备，会占用 CPU。请提交到计算节点：

```bash
export R_LIBS_USER=/gpfs/home/yk20y/R/x86_64-redhat-linux-gnu-library/4.2
PILOT_CODE=/gpfs/home/yk20y/tsahec_server_smoke/tsahec_pilot121_180_20261105
sbatch --parsable --job-name=tsahec-p50p --ntasks=1 --cpus-per-task=1 \
  --mem=8G --time=24:00:00 \
  --output="$PILOT_CODE/prepare-%j.log" \
  --export=ALL,R_LIBS_USER="$R_LIBS_USER",OMP_NUM_THREADS=1,OPENBLAS_NUM_THREADS=1,MKL_NUM_THREADS=1 \
  --wrap="/usr/bin/time -v /usr/bin/Rscript --vanilla '$PILOT_CODE/pilot.R' prepare '$PILOT_CODE/config.example.json'"
```

这个 job **只准备 pilot**：精确筛选36对参数、保存 shortlist、共享储备、随机流、冻结 plan 和后续 sbatch 文件。执行 trial 数仍为0。8G/24小时是本轮调度资源上限，不能当作实测耗时或内存。

准备成功应出现：

```text
PASS: independent pilot prepared; zero trial executions.
Pilot directory: /gpfs/home/yk20y/tsahec_server_smoke/pilot121_180_R50_20261105
```

## 检查计划，再提交候选作业

准备 job 正常结束、日志显示 PASS 后，先查看实际 shortlist：

```bash
PLAN=/gpfs/home/yk20y/tsahec_server_smoke/pilot121_180_R50_20261105
cat "$PLAN/candidate_slots.csv"
cat "$PLAN/shortlist_mappings.csv"
```

若没有候选通过 reference screen，不扩大搜索范围。此时没有 `shortlist_mappings.csv`，collection 会报告 `no_reference_shortlist`。

确认后提交：

```bash
bash "$PILOT_CODE/submit_pilot.sh" "$PLAN"
```

每个 array element 独占一张候选的 H0/H1 两组共100个任务；最多2个候选同时运行。每个进程1CPU、8G、24小时。现有正式 preparation 可继续单独排队/运行，不修改其参数。总资源由 Slurm 队列决定，不承诺同时调度成功。

`collect.sbatch` 在 array 所有任务结束后运行；候选不完整时保持 `incomplete_execution`。软件错误保存快照并停止，不转成统计不拒绝。每个 worker/collection log 使用 `/usr/bin/time -v` 记录耗时和峰值 RSS。

## 结果和解释

- `pilot_plan.rds`：完整冻结输入、candidate preparation、package/runtime/source hashes、RNG、共享基线及各 batch。
- `candidate_table.csv`、`candidate_aliases.csv`、`candidate_slots.csv`、`shortlist_mappings.csv`：全体候选、去重/初筛及最终 shortlist。
- `rng_schedule.csv`、`active_formal_reserved_rng.csv`：pilot 新状态和当前正式作业的状态预留。
- `candidates/<id>/`：原 `run_trial_batch()` 的逐条 checkpoint、records、attempts、timings、错误现场；每情景第1条任务额外保存完整 representative audit。
- `pilot_trial_records.csv`：所有 requested rows，包括未完成或失败的任务。
- `pilot_candidate_summary.csv`：每候选、每情景的两条 positive 贡献、pi_plus、MCSE、95% CP bounds、平均新增入组、M(41)。
- `pilot_status.json`：`selected_candidate_id` 始终 JSON null，正式 calibration/validation 计数均0。

H0 的 pi_plus 是 reference-null 下的任一 positive program decision 概率；H1 的 pi_plus 包括 Stage 1 early-positive，并非单独 Stage 2 comparative power。Stage 2 conditional rejection proportion 与完整 trial 的 pi_plus 分开。

**R=50 的精度限制：** 即使 H0 为0/50，现用95%双侧 CP 上界仍为 `1-.025^(1/50)=0.0711217`，不能达到0.05。本轮将 point target 与 conservative bound target 分列。不能据此宣布已校准设计；不根据本轮结果临时追加 R、改变 seed 或搜索范围。

## 断点续跑

沿用同一 plan、同一 candidate slot 与同一输出目录。`run_trial_batch()` 自动读取 checkpoint，只补未完成任务。已完成的任务保持原结果和 attempts。不要再次调用 `prepare` 覆盖已有目录，也不要把 R50 改成其他预算后混入同一任务。

若任务被时间限制终止，先检查 `squeue`/`sacct`。只有确认原 owner 不再运行时，才能在原环境执行：

```bash
# 把 candidate-... 替换为 candidate_slots.csv 中的真实 ID。
Rscript --vanilla "$PILOT_CODE/pilot.R" unlock "$PLAN" candidate-REPLACE
# 把1替换成需要恢复的实际 slot；保留原 candidates.sbatch。
sbatch --array=1-1 "$PLAN/candidates.sbatch"
```

`unlock` 会再次要求 scheduler 确认 owner 已离开活动队列并保存恢复证据；无法确认时停止。恢复作业结束后可重新提交 `collect.sbatch`。不要删除 `submission/` 来伪装首次提交。

## 本地验证边界

交付 audit 记录实际检查数。测试涵盖固定范围、RNG预留/冲突、public R50 batch接口、单个小网格的优化PreP与直接计算一致、已保存audit复算、缺失记录、调度/续跑参数、单writer锁、source/plan/budget篡改拒绝。调度成功路径和续跑通过合成 stand-in 验证；它们不是新增 Monte Carlo trials，也不是服务器新入口已经执行成功的证据。服务器已有串行/并行10条 trial 和实际 resume 验收结果保留原 audit。
