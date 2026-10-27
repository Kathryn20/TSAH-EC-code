# 第十批 true-X planning-only pilot

2026-10-27。远端与本地稿件均为 `386214537f8dac33967dbc7576053ab533f0e262`；依据 Section 5、Section 7.1 的联合基线分布和 Supplement S3。稿件、主设计和既有入口均未修改。`x=41, M=140` 为未选中的 manuscript illustration，没有正式 winner。

## 实现与边界

隔离入口为 `R/load_true_x_pilot.R`。`R/pilot_true_x_models.R` 复用 `.prototype_draw_baselines()`，每个 cohort 独立生成 140 行完整的六维 `F_trial` 基线，再由第九批冻结的 working 或 oracle provider 评分。没有重新拟合 Source PS，也没有按新 X 改变来源比例 `68/230`、历史 scores、screening radius、截尾、ESS quantile 或 CC 公式。

`R/pilot_true_x_controller.R` 固定任务、输入、源码、环境和随机流，支持错误现场保存与原任务续跑。`R/pilot_true_x_summary.R` 保存尾部、范围、EC 成员和权重诊断，并提供冻结 working 六主效应 score 的精确 8-component Normal-mixture CDF。常数分量按点质量计算，严格/非严格尾概率分别处理，不加 jitter。

True-X 定义为 `X ~ F_trial, Z=g_frozen(X)`。这是已知 DGP 下、条件于固定 provider 的预测参考，不是可直接部署的新主预测方法。Oracle 为未筛选来源上的联合总体密度比

`f_trial(X) / [.5*f_trial(X) + .5*f_shift(X)]`，score 加上固定 `log(68/230)`。总体 oracle 仍未接入锁定 EC 的 final estimator；数据依赖选择后的 selection-adjusted oracle 问题没有解决。

## 冻结预算与实际执行

- 原 Stage 1/history packets、frozen fits 和 held-out evaluation set 全部复用，没有新增 Stage 1 数据或结局。
- 新建 6 个物理 X banks：2 packets × 3 streams，每个 250 cohorts × 140 行，共 1,500 个 reference cohorts、210,000 行六维诊断基线。
- 每个物理 X bank 同时供两个 provider 使用，共 12 个 score/planning banks、3,000 个 score-cohort views。两 provider 的 X 行、ID 和次序完全相同。
- B=50/100/250 均取同一最大 bank 的嵌套前缀，得到 36 个新汇总；第九批 36 banks/108 汇总保持只读，共 48 score/planning banks、144 前缀汇总。12,000 个 cohort 诊断行包含 9,000 个继承视图与 3,000 个新视图，不能称为 12,000 个新物理 cohorts。
- 新 master seed 在生成前固定为 20261103；6 个登记流与第四至九批的 1,736 个唯一登记状态不重用。完整清单见 `preexecution_budget.json` 和 `rng_schedule.csv`。
- 同一编号的第九批与 true-X 流不构成 CRN 配对；它们共享输入基线及 provider，随机数独立。
- 实际入组、结局、Stage 2、final bootstrap、完整 two-stage trial、正式 calibration 和 validation 执行数均为 0。

每个 stream j 的范围评价样本固定为同 packet 另外两条 true-X 流的全部 70,000 行；同 packet/provider/j 的所有方法与 B 使用相同评价样本，不用自身数据评价自身范围。三个 evaluator 互相重叠，不能当作独立重复。已有 held-out trial/history 各 1,000 行仅用于辅助描述，没有参与拟合、经验边界或阈值选择。

## 尾部与预测范围

冻结 working score 下，Stage 1 观测范围之外的精确 trial 总体概率分别为 **6.094689%** 和 **2.938427%**。其下尾/上尾分别为 5.991853%/0.102836% 和 1.795680%/1.142748%。M=140 的独立 true-X cohort 至少一次越出该观测范围的概率分别为 99.984982% 和 98.463172%。该 iid 公式仅适用于本批 true-X，不能套用于共享参数的 Normal cohort 或共享 Dirichlet 的 BB cohort。

B=250 三条流中，working true-X 的 score 越出观测范围比例约为 5.89–6.09% 和 2.83–3.00%；Normal 为 3.71–3.88% 和 2.17–2.45%。empirical/BB 必定局限于观测范围，其零越界不是预测优越性的证据。empirical 每 cohort 重复值比例约 57.4–57.8%，BB 约 67.0–67.5%；这些是离散预测支持的表现，重复观测均被保留。

按独立的跨流评价样本计算，B=250 三条流的平均 cohort 范围所涵盖的参考 score 质量如下。范围是每个 cohort 的样本最小/最大值，并非标定的预测区间。

| Packet/provider | Normal | empirical | BB | true-X |
|---|---:|---:|---:|---:|
| 01/working | 97.44–97.61% | 93.57–93.63% | 92.69–92.80% | 98.47–98.64% |
| 02/working | 97.53–97.81% | 96.37–96.67% | 95.19–95.37% | 98.59–98.62% |
| 01/oracle | 91.59–91.74% | 90.96–91.03% | 90.58–90.66% | 98.51–98.71% |
| 02/oracle | 94.92–95.03% | 95.65–95.92% | 93.89–94.18% | 98.50–98.67% |

Oracle 的参考尾概率来自 Monte Carlo 评价，未声称精确总体真值；working 另有解析 CDF 核验。True-X oracle scores 全部满足上界 `log(2)+log(68/230)`。该上界不适用于 working score，相关 working 指标保留 NA。原 Normal 的无限支持问题仍存在，本批没有 clipping 或截断修改。

## 对 EC planning 的传播

以下是预定最大 B=250 下三条 numeric streams 的范围，展示值经过四舍五入，CC 始终使用原始未四舍五入 ESS 计算。

| Packet/provider | 方法 | Planning ESS | 初始 CC 目标 |
|---|---|---:|---:|
| 01/working | Normal | 81.53–81.84 | 59 |
| 01/working | empirical / BB | 79.81 | 61 |
| 01/working | true-X | 82.90–83.01 | 57–58 |
| 02/working | Normal | 100.35–100.68 | 40 |
| 02/working | empirical / BB | 99.76 / 99.38 | 41 / 41 |
| 02/working | true-X | 100.77 | 40 |
| 01/oracle | Normal | 97.00–98.00 | 43–44 |
| 01/oracle | empirical / BB | 98.00 | 43 |
| 01/oracle | true-X | 105.00 | 36 |
| 02/oracle | Normal | 118.00–119.00 | 22–23 |
| 02/oracle | empirical / BB | 120.00 / 115.00 | 21 / 26 |
| 02/oracle | true-X | 121.00–122.00 | 19–20 |

True-X 每 draw 平均纳入的、score 在原 Stage 1 范围以外的 EC 数：working packet01 为 6.91–7.56、packet02 为 2.88–2.96；oracle packet01 为 7.14–7.55、packet02 为 2.20–2.26。对应截尾后权重份额分别约为 1.81–1.91%、1.01–1.06%、6.66–6.96%、1.79–1.83%。同一 provider 下，empirical/BB 因范围筛选而无法选入这些 ID。全部 ID、两层 masks、权重和选择频率均保存。

ESS 不可加，因此这些权重份额不能解释为可以直接减去的“尾部 ESS 贡献”。更大 ESS 或更少 CC 也不是方法选择规则。True-X Planning ESS 是条件规划参考，不是实际 operational ESS、真实有效信息或最终 CC 需求。

跨 B=50/100/250 和三条流，true-X CC 范围依次为 working 01:57–58、working 02:39–40、oracle 01:35–36、oracle 02:19–20。没有设置“稳定通过”阈值，也没有根据这些结果扩大 B、流数或 packet 数。

## 检查、续跑与审计

使用 `/opt/homebrew/bin/Rscript`：

- `tests/run_batch10_tests.R`：134 项局部检查通过，包括联合密度/log-domain、lambda=0/1、固定 offset、点质量、精确 CDF、重复观测、嵌套前缀、outcome blindness、空池/不可用 ESS/credit 区分、实验 loader 隔离、异配置拒绝和软件错误现场保存。
- 原 Normal 同输入/同登记流的单 cohort 回放：scores、EC IDs、权重、截尾和 ESS 完全一致；没有重新运行原完整 banks 或 Stage 2。
- `independent_true_x_audit.R`：922 项独立检查通过，直接从保存的 X、scores 和原始记录复算；未调用产品 loader、RNG、拟合或 trial 执行。
- 真实 workflow 在第一个物理 X bank 完成后有意暂停，再使用原 plan 恢复。全部 18 项任务 attempts=1；完成后再次 resume 没有执行任何新任务，首个 bank 哈希保持不变。该预定工程暂停单独保留现场，不是统计不拒绝或真实数值失败。
- 1937 个既有文件 SHA-256 全部不变；没有改写历史来源版本。
- 本机本次任务运行约 6.306 秒（X 生成 0.728 秒、评分/规划 5.578 秒），汇总约 34.503 秒，含准备与续跑检查的 workflow 共约 47.936 秒。单机观测耗时，不是正式规模的 runtime 保证。

审计目录：`results/batch10_pilot/20261027_batch10/` 和 `results/batch10_verification/`。包括冻结 plan、完整任务与随机流、所有 X/score/RNG states、screening masks、锁定 provider 身份、权重/ESS/credit/CC、跨流 evaluator ID、继承来源链、独立复算、测试及 resume 证据。`results/batch10_delivery/` 提供完整压缩 audit、逐文件 SHA-256 manifest 和只校验/解包的工具。

这些结果只用于已保存两个 packet、固定 provider 下的尾部和规划诊断。尚未解决实际试验中如何定义可用的连续尾部预测模型及其 prior、Source PS 系数不确定性、正式 B 精度要求，或数据依赖 EC lock 后的 oracle 定义。本批不选择 prediction/design winner，不能估计 q0/q1、pi0+/pi1+、Type I error、power、bias 或 coverage，也不能证明正式 B/B_boot=1000 足够。
