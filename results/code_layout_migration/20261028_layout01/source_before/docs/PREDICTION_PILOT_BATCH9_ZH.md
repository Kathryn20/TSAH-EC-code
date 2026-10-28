# 第九批：预测分布支持诊断与 planning-only pilot

远端 `git ls-remote origin HEAD` 与本地稿件均为
`386214537f8dac33967dbc7576053ab533f0e262`。依据 Section 5、Supplement S3
以及 Section 7 的联合 historical mixture；稿件、主设计、正式入口和历史数值引擎未修改。
原因与五种方案的定义见 [PREDICTION_OPTIONS_BATCH9_ZH.md](PREDICTION_OPTIONS_BATCH9_ZH.md)。

## 原因与边界

在未筛选来源中，oracle 的 `r=f_trial/[lambda*f_trial+(1-lambda)*f_shift]`，
故 `lambda>0` 时 `Z=log(r)+log(n_trial/n_history)<=u`。
本例 `u=-0.525424423187143`。这个已知总体上界不适用于 fitted working logistic score。
联合 mixture、来源 offset 和 log-domain 运算通过复核；没有使用 hist_component 或结局。

原 Normal/reference-prior 预测的单个未来 score 是无界的 marginal Student-t：
df=67、location=Stage 1 mean、scale=SD*sqrt(1+1/68)。两个 packets 的理论越界率为
0.328081、0.413134，与第八批原始 12 banks 的只读复算一致。每个 cohort 共享 mu/sigma²，
所以不能将 M*B 当独立样本或用独立 marginal 概率计算 cohort 越界率。

本批 Normal 的 B=250、三流越界率分别为 32.35%–33.28%、40.93%–41.66%；
oracle Normal cohorts 均至少有一次越界。最大 logit overshoot 约 0.001005、0.002502，
最大 probability-scale overshoot 约 0.000235、0.000584。范围筛选仍有硬边界，
不能由幅度小推出 EC membership 不受影响。

经验预测与 shared-Dirichlet BB 本次均不越 oracle 上界；它们只支持 observed Stage 1 scores。
Held-out trial scores 在 observed range 外的比例为 working 7.5%/3.7%、oracle 10.6%/3.5%。
因此零越界不是充分的改进证据，替代预测也可能低估未来极值。所有方法条件于同一冻结 fit，
没有加入 Source PS 系数不确定性。总体 oracle 未接入 data-dependent locked EC 的 final estimator。

## 代码与接口

| 文件 | 目的、输入、输出及依据 |
|---|---|
| `R/pilot_prediction_models.R` | Stage 1/history、原 config、原 fit → 冻结 provider/scores/radius；同一 provider、stream、明确预测方法 → 完整 planning bank/prefix。Normal 复用原函数体，empirical/BB 复用原筛选、权重、ESS/CC。Section 5/S3 为原参照；替代法仅为实验候选。 |
| `R/pilot_prediction_controller.R` | 第八批原始 inputs、来源证据、显式 seed → 36 个冻结任务及独立 RNG 状态；任务计划/目录 → 原子 checkpoint、失败现场、resume ledger。 |
| `R/pilot_prediction_summary.R` | 保存 banks/fit/held-out → 越界幅度、分布、重复值、pool/weights/ESS、108 前缀、方法差异和三流范围。无随机生成。 |
| `R/load_prediction_pilot.R` | 显式隔离 loader；production loaders 不引入新预测器。复用 simulation_data 的兼容辅助定义，不执行 DGP，不加载完整 trial、Stage 2 runner 或正式 controllers。 |
| `scripts/run_batch9_pilot.R` | 新任务或原计划 resume 的显式入口，不提供来源/预算绕过。 |
| `tests/test_prediction_models.R`、`test_prediction_controller.R`、`test_prediction9_interfaces.R`、`run_batch9_tests.R` | 保存 draw 同流 replay、纯数学积分、边界、盲性、接口和 mocked 中断/错误检查；无新 trial。 |

结构复用与新增：冻结 provider、预测器、planning-only controller、audit/prefix 接口。
工程缺陷修正：controller 的任务身份比较（下文）。没有修改原统计公式、筛选、截尾或 CC 规则。
科学选择：是否替换主预测、支持外尾部的处理和正确 bounded posterior，仍未确定。

## 固定预算与观察

复用第八批两个 packets、held-out trial/history 各1000行；nS=68、nH=230、lambda=.5、
x=41、M=140。x 独立给定，没有构造条件 Stage 1 样本。H0/H1 不重复 baseline planning。
两 providers × 三预测法 × 两 packets × 三独立 numeric streams：36 个最大 B=250 banks，
9000 个唯一指定 predictive cohorts、1,260,000 个 reference scores；50/100/250 嵌套前缀共108行。
所有36个新流与第四至八批1700个登记状态无重用。方法比较共享 baselines/fit，numeric streams
按方法独立，draw 编号对齐不代表 common random numbers。没有按结果挑 stream 或增加预算。

下表为预先规定的 numeric stream 1、B=100；ESS 保留近似展示，CC 按未四舍五入数值计算。

| Packet/provider | Normal ESS / CC | Empirical ESS / CC | BB ESS / CC |
|---|---:|---:|---:|
| 01 working | 81.526151 / 59 | 79.813893 / 61 | 79.813893 / 61 |
| 02 working | 100.684952 / 40 | 99.755808 / 41 | 99.384804 / 41 |
| 01 oracle | 97.999999 / 43 | 97.999997 / 43 | 97.999997 / 43 |
| 02 oracle | 117.999994 / 23 | 119.999989 / 21 | 114.999998 / 26 |

三流/三个B中，working Normal 初始 CC 恒为59/40，经验/BB为61/41。
Oracle packet02 的 BB 在 B=50/100 时跨流 CC 为21–26，B=250 时三流均26；
经验法均21，Normal为22–23。不能将整套 predictive law 的变化归因于上界越界一个因素，
也不能将更多 ESS/更少 CC 自动解释为更准确。未执行任何下游招募，故这些只是初始目标差异。

最大 banks 记录的总成本约14.092秒（含原 bank 生成和审计捕获，不含测试/外部工具等待）。
多个 B 共用一个 bank；没有把前缀当成三次独立运行来比较 runtime。
不定义稳定 passing 阈值、不选择方法 winner、不修改正式 B/B_boot。

## 检查与工程恢复

1404项局部检查通过：模型1326、controller41、独立接口/数学37。
其中同流 Normal 回归覆盖原第八批 working/oracle 四个 provider 的保存前缀；
marginal-t 身份通过独立数值积分复核。覆盖 indices/重复观测、共享 BB 权重、前缀、盲性、
lambda0/1、零方差、空历史、不可用 ESS、数据错误停止及异配置/来源漂移拒绝。
测试为保存 draws 的确定性 replay 或纯 unit 路径；开发阶段另有3个临时 test-only empirical
cohort draws 的接口 smoke check，不是额外 pilot bank，不计作独立证据。

827项原始数据及CSV独立复算通过，覆盖全部36banks、9000cohorts、108prefixes、
joint density/offset、support IDs、截尾/Kish ESS、CC、Student尾率和六张汇总表。
1753个历史文件 SHA256 未变。起始快照的第1754项是并行创建中的本批新模型文件，
已在独立说明中单列，未将其伪报为历史原件。没有重跑历史完整 Stage 2 或 bootstrap。

预定在两个完成 bank 后中断时，旧 controller 用 strict identical 比较 RDS 读回的模型环境，
错误拒绝相同计划。失败目录 `20261027_batch9_initial_control_failure`、旧来源及两个原件保留。
修正为验证两份完整 sealed payload、来源和环境后比较 plan signature；普通 resume 仍拒绝来源漂移。
这是 controller 身份检查修正，不是统计模型修正。

为避免静默改来源续跑，建立新来源任务，并通过 `engineering_recovery.json` 显式导入原两个
bank：核对原件MD5、data/config/fit/tasks/streams及所有数值源不变，仅 controller 发生变化。
导入 bank value 与原件序列化字节一致，未重新抽取。其余34个 bank各执行一次；唯一 bank 总数36。
独立审计核对了该恢复链。之后完整任务 resume 的 provider调用为0，38个bank/ledger文件及
attempts/records均不变。纯mock中断测试另覆盖失败任务重试和完成任务不重跑。

## 审计与未定事项

实际结果：`results/batch9_pilot/20261027_batch9/`。
原因/方案、测试、来源、独立复算和历史保护：`results/batch9_verification/`。
每个 bank 保存 fit 身份、scores、Normal参数或经验/BB indices/weights、RNG前后状态、
pool IDs、weights/截尾/ESS与状态。原始失败目录、恢复来源和旧 controller 原文一并归档。

未实施：oracle-only bounded posterior/predictive transformation、true-X benchmark、
selection-adjusted final oracle，以及主方法替换。需要讨论未观测尾部、预测不确定性、
更多情景下的规划适配及预先规定的正式精度目标。

本批新 baselines/outcomes、Stage 2、final bootstrap、完整 two-stage trial、
正式 calibration/validation 均为0。没有 winner；不估计q0/q1、pi0+/pi1+、Type I error或power，
不证明正式B/B_boot充分。报告只支持这两组固定输入的条件预测和规划比较。
