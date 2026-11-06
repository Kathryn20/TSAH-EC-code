# TSAH-EC 包外正式校准调度

本目录调用已验收的 `tsahec 0.1.0`，包内统计函数、安装包和历史 audit 保持原有字节。每个 Slurm array 元素负责一张候选 mapping 的完整 H0/H1 batch。候选间使用包预先生成的共同随机组件与 baseline reservoirs。每个候选目录只有一个写入者。

运行分为 `preflight`、`prepare`、候选作业、`collect` 四个阶段。校准完成后停在证据与 winner 交接处。Independent validation 由后续独立任务处理。

**已核对的科学规格**

`prepare` 从包的 reference parameters 读取全网格，再由包的正式资格检查核对。当前规格为 nS=68、rL=28、rU=45、实验 prior Beta(1,1)、对照 prior Beta(9,11)、M=140:200、eta=.90:.99、thetaU=.35:.60。完整搜索含60对阈值，保留所有 continuation 路径和 M=0，最多3张 shortlist。

每候选每情景 R=2000，B=B_boot=1000。候选资格、保守 MC bounds、入组统计和完整 tie-break 均调用现有包。包内 producer／adapter 从实际 requested records 重算证据。无合格规则保持 JSON null，执行未完成保持 incomplete。

**文件**

| 文件 | 职责 |
|---|---|
| `calibration.R` | 准备冻结计划、执行指定候选、检查实际 checkpoint、收集原有证据、查看状态与显式锁恢复 |
| `submit_calibration.sh` | 提交候选 array 与 `afterany` 汇总依赖，保存提交 job IDs |
| `build_rng_registry.R` | 将指定历史来源的随机流整理到新的、可搬迁的登记目录 |
| `config.example.json` | 需要填写的正式任务配置 |

`calibration.R` 与提交脚本纳入正式 search 的 source fingerprints。控制器固定依赖 0.1.0 的内部校验和证据 helper，这一版本依赖有局部测试覆盖。

**先整理随机流登记**

历史 source roots 必须覆盖适用的既往批次、预留状态和本次服务器任务。登记清单的完整性需要维护者核对。工具只扫描显式提供的根目录。

本地可用下面的命令整理项目已有登记，输出目录须为新目录。命令会读取 `rng_schedule.csv`、`rng_streams.csv`、命名组件状态的 `rng_streams.json`、`probe_context.rds` 和 `reserved_rng_states.rds`，保留原来源及 MD5，复制原 CSV 的原始字节。

```bash
Rscript --vanilla scripts/server_calibration/build_rng_registry.R /absolute/new/historical_registry /absolute/project/results
```

上传该 registry 时保留整个目录结构。各 schedule 使用相对路径，可搬迁后验证。原项目文件保持原样。

将本次服务器 smoke 与容量测量也加入一个新的最终登记目录。例如，历史资料上传到 `/gpfs/home/yk20y/tsahec_history_rng` 后，可在计算节点执行以下命令。

```bash
cd /gpfs/home/yk20y/tsahec_server_smoke/server_calibration
Rscript --vanilla build_rng_registry.R \
  /gpfs/home/yk20y/tsahec_prior_rng_merged01 \
  /gpfs/home/yk20y/tsahec_history_rng \
  /gpfs/home/yk20y/tsahec_server_smoke/run_ovgPlQ \
  /gpfs/home/yk20y/tsahec_server_smoke/parallel_2workers_4eb221f296da3 \
  /gpfs/home/yk20y/tsahec_server_smoke/capacity_4000_YJy1Ud
```

配对重跑沿用了同一任务的流，登记中允许出现这些重复。正式 seed 的全部组件状态要与登记的唯一状态集合核对。此前 Batch12 的20261106属于已预留的 seed，使用前须核对预留归属。示例配置的 master_seed 保留 null，避免自动指定正式 seed。

**填写配置并做只读 preflight**

复制 `config.example.json` 为自己的配置文件，填写 calibration_id、master_seed、output_dir 和 prior_rng_dir。`output_dir` 的父目录需要存在，任务目录须为新目录。可以显式提供已有完整 `preparation_file`，包会重新验证其配置和完整性。

workers=2、每候选1 CPU、8GiB、72小时是部署模板的初始资源提案。该资源提案并非完整正式 worker 的已测容量。按所选 Slurm account 的允许范围及任务准备实测审核后冻结。

在同一套服务器 R4.5.2 环境执行。现有个人 library 的目录名为4.2，当前实际运行版本以 R 输出为准。

```bash
export R_LIBS_USER=/gpfs/home/yk20y/R/x86_64-redhat-linux-gnu-library/4.2
cd /gpfs/home/yk20y/tsahec_server_smoke/server_calibration
Rscript --vanilla calibration.R preflight calibration_config.json
```

preflight 检查包、配置、完整 registry 和正式 seed 的组件流重用。该命令产生0个患者、0条 trial、0个 bootstrap draw。

**准备正式计划**

在计算节点运行。准备过程计算全网格，完成去重与初筛，并生成正式校准的共享基线 reservoirs。全网格计算可能较慢。

```bash
/usr/bin/time -v Rscript --vanilla calibration.R prepare calibration_config.json
```

prepare 产生0条完整 trial、0个 bootstrap draw。输出包含完整 preparation、search_spec、全候选表、别名、随机流、候选 slot、带签名的部署清单及 Slurm 脚本。保存的完整 search 含多个候选 context，序列化成本可能高于此前只包含一份 reservoir context 的工程预演，准备阶段的峰值内存和磁盘也需实测。

准备成功后检查候选、总任务数、资源和日志路径，再进入提交阶段。正式任务期内沿用冻结的脚本、registry、R、包和数值线程控制。修改后使用新任务清单，保留历史清单与结果。

**提交与查询**

在登录节点执行已准备目录的提交命令。下面的 PLAN 替换为配置中的实际 output_dir。

```bash
bash submit_calibration.sh /absolute/prepared/PLAN
squeue --me
```

array 并发数由配置 workers 限制。作业运行时使用准备阶段记录的绝对 Rscript 路径和 R library。生成脚本把 OMP、OpenBLAS、MKL 的线程数设为1，外层采用候选并行。

汇总依赖采用 Slurm `afterany`，使失败或超时后也能汇总 incomplete 状态。汇总会核对每条 completed 记录对应的 trial RDS、MD5、随机流和记录内容，再调用包内 producer／adapter。原始失败现场保存在候选目录。

```bash
Rscript --vanilla calibration.R status /absolute/prepared/PLAN
```

status 会检查清单、来源、登记和冻结文件的哈希，并读取小型 checkpoint。完整 search RDS 的反序列化与正式资格复核在 worker 和 collector 中进行。

**续跑与锁恢复**

候选作业重复执行时，包的 `resume` 自动跳过已完成的 trial，并验证原配置、来源、预算与 checkpoint。正常退出和普通程序错误会释放候选锁。被强制终止的进程可能留下锁。

```bash
Rscript --vanilla calibration.R unlock /absolute/prepared/PLAN candidate-ID
```

unlock 记录原 lock owner，并查询该 Slurm job 是否已离开活动队列。作业仍活动或查询不确定时停止。

首次提交会保留 `submission/`，防止误重复提交。恢复时保留该目录，按原生成脚本重提 array。已完成候选会很快跳过。保存新的 job IDs，collector 使用新依赖。

```bash
PLAN=/absolute/prepared/PLAN
ARRAY=$(sbatch --parsable "$PLAN/candidates.sbatch")
ARRAY=${ARRAY%%;*}
printf '%s\n' "$ARRAY" >> "$PLAN/submission/resubmitted_arrays.txt"
sbatch --dependency="afterany:$ARRAY" "$PLAN/collect.sbatch"
```

原输入、全部候选结果、程序错误、完整性问题和未完成状态都有独立记录。目录存在但初始化不完整时，先检查保存现场再处理。

**校准输出与交接**

根目录包含 `calibration_evidence.rds`、`adapter_result.rds`、`candidate_assessments.csv`、`ranking.csv`、`selection.json`、`handoff_status.json` 和全部 requested records。只有真实合格 winner 才输出 `frozen_design.rds` 与 `selected_M_map.csv`。

状态为 completed_with_winner、no_admissible_design 或 incomplete_execution。Independent validation 执行数在此控制器中为0。后续 validation 继续使用既有正式资格检查与新随机流。

Slurm 的 array 并发上限、task ID 和 afterany 依赖规则依据官方文档。[Job Array Support](https://slurm.schedmd.com/job_array.html) 与 [sbatch](https://slurm.schedmd.com/sbatch.html)。
