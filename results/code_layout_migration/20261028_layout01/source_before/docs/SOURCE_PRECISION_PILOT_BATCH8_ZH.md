# 第八批：working Source PS、oracle ratio 与内层数值精度 pilot

依据 Overleaf `6a31e0df97c5bf29b22afaf8`，远端／本地核对为
`386214537f8dac33967dbc7576053ab533f0e262`。阅读 Sections 5–7 和 Supplement S3。
未修改稿件、mapping 或正式预算；没有正式 winner，也没有正式 calibration／validation 执行。

## 代码与范围

| 新文件 | 目的、输入、输出 |
|---|---|
| `R/pilot_source_oracle.R` | 六维 baseline＋lambda／来源人数 → 联合 log densities、总体 ratio、source score；baseline／固定 M／prediction stream → 最大 planning bank 与嵌套前缀 |
| `R/pilot_bootstrap_precision.R` | 完成的 E/CC、locked EC、固定 review／config、两个 bootstrap streams → lazy 分支 bank、100/250/500 前缀分析与完整索引 |
| `R/pilot_precision_controller.R` | 显式 seed／来源 → 固定 plan／50 个组件状态；39 个原子任务的 checkpoint、错误现场、resume 和读取入口 |
| `R/pilot_precision_summary.R` | 保存的任务结果 → held-out、Normal 预测、planning／招募传播、bootstrap 条件数值变化和 runtime 表格 |
| `R/load_precision_pilot.R` | 显式 pilot loader，不加载候选搜索或 calibration／validation controller |
| `scripts/run_batch8_pilot.R`、`scripts/restore_batch8_audit.py` | 授权的小 pilot 入口；完整审计包哈希核验与还原，后者不运行任何模拟 |
| `tests/test_pilot_source_oracle.R`、`test_pilot_bootstrap_precision.R`、`test_pilot8_interfaces.R`、`test_precision_controller.R` | 新局部检查；入口 `tests/run_batch8_tests.R` |

原 13 个统计引擎文件保持原字节，全局 working 函数未替换。Oracle 通过 planning 的局部 provider 适配，
bootstrap 通过原 analyzer 的局部 prefix provider 适配；原 Normal prediction、screening、截尾、ESS、
招募、point estimator、Source PS resample refit 和 whole-analysis fallback 均复用。
正式入口／来源／预算要求未放宽。每个新函数有简短目的、输入、输出及稿件注释。

## Oracle 的准确含义

令 `fT` 为 trial 六维联合密度、`fshift` 为 shifted component 的六维联合密度，
`fH=lambda*fT+(1-lambda)*fshift`。实现
`r(X)=fT/fH`，使用 log-density、log-sum-exp 与稳定的分量 log-ratio。
不是各变量边际 mixture 的乘积，也不读取已生成的 `hist_component`、Y 或治疗结果。
在未筛选来源中，source logit 为 `log r + log(n_trial/n_history)`；
working 的 fitted logit 去掉同一来源比例常数后，才与 oracle log-ratio 比较。

`lambda=1` 时 ratio 恒为 1；`lambda>0` 时 ratio 不超过 `1/lambda`。
极端尾部的不可表示值明确标记，不静默 clipping。常数 score／零方差仍走原 planning unavailable fallback，
没有加 jitter 或临时阈值。

Oracle **仅用于未筛选来源与 planning**；保留原 Normal logit-score prediction，没有改为从真实 F_trial 预测 X。
数据依赖的 EC 筛选／锁定改变了分析来源，故这个总体比率不是 selection-adjusted final Source PS。
本批所有 operational/final/ATE/bootstrap 分析都使用原 working 方法；不宣称实现真实 final oracle。

## 固定运行与可复现性

输入为未选中的 illustration：nS=68、x=41、M=140、nH=230、lambda=.5；其余为当前 primary 规则。
master seed=20261031，独立 namespace 使用 substream offset 5。
两组新的 unconditional baseline packets，H0/H1 共用每组 baseline；x 单独给定，没有 Stage 1 Y。
另外生成一份 trial/history 各 1000 行的独立 evaluation set，无结局、无招募贡献。

- Source/planning：2 packets × 2 methods × 3 prediction streams = 12 个 Bmax=250 bank，
  合计 3000 个独立指定的 predictive draws；B=50/100/250 前缀共 36 行。
- 保存完整预测 score 向量、draw IDs、权重、截尾、ESS 和 stream 状态。
  score 向量由同一 stream 确定性重建，并核对原 mu/sigma2/range；这是 audit replay，不是新独立 bank。
- B 传播：4 fixed-input cases × 3 B = 12 条 working Stage 2 执行，初始 B_boot 固定 100。
- B_boot：预先指定 B=100 的四个完成数据包，每个 3 套新 numeric streams，生成 12 个最大 500 的 bank；
  100/250/500 前缀共 36 行，实际 6000 次条件 bootstrap draws。原 12 路径另有 1200 次初始 bootstrap。
- 所有 39 个原子任务完成，工程错误 0；driver elapsed 100.568 秒，仅描述本次机器／任务。
- 50 个新 physical RNG states 与此前 1650 个登记状态无重用。配对复用的用途明确记录，不当成独立样本。

完整 banks、患者数据、review、allocation、lock、outcomes、分析、重复 bootstrap 索引、runtime 和来源均在
`results/batch8_pilot/20261027_batch8/` 的 checkpoint 中。候选容量不是实际入组人数。

## 本轮观察

### Working 与 oracle planning

以下使用预定的 prediction stream 1、B=100，不按结果挑选：

| Baseline packet | Working Planning ESS | Oracle Planning ESS | Working 初始 CC | Oracle 初始 CC |
|---|---:|---:|---:|---:|
| packet01 | 81.9071395 | 97.9999993 | 59 | 43 |
| packet02 | 100.6849523 | 117.9999939 | 40 | 23 |

全部前缀／numeric streams 中，oracle-minus-working ESS 为 15.47–18.32；oracle 初始 CC 少 15–18 人。
ESS 按原公式的未四舍五入值计算 `ceiling(M-ESS)`；接近整数不自动取整，因此 ESS 约 98 时 CC=43 合乎当前规则。
该对照没有执行 oracle 下游招募或 final analysis，不能解释为实际节省或 ATE 改善。

两个 working fits 的 held-out source-probability RMSE 为 0.081–0.119（按 evaluation source 分组）；
trial 上 log-ratio RMSE 约 .52–.56，history 上约 29.5–29.8，后者反映 shifted 尾部尺度差异。
两次拟合不足以区分函数形式误设与有限样本估计误差，更不能据此证明最终 ATE 偏差。

Oracle Stage 1 score 明显左偏（本次 skewness 约 −3.00、−7.14）。保留的 Normal 预测中，
约 32.88%–41.38% 的预测 score 超过已知 oracle score 上界。
这是 **prediction 近似的诊断**，不是 oracle density identity 失败；更准确的 score 不会自动修复 Normal prediction。
本批没有加界限、换预测模型或优化参数。

### B 的传播

Working 的三个 B 在这两组 packets、三个 numeric streams 中均给出相同初始 CC（59、40）。
在预定 stream 1 的四个 cases 中，B=50/100/250 的 allocation、checkpoint、lock、cohort、outcomes、ATE 和 SE 全部相同。
实际锁定 EC 分别为 102、121 人；没有 CC top-up。这里只说明这些数据没有出现传播差异，不是普遍稳定性保证。
Oracle planning 在部分 streams／B 的初始 CC 有 1 人差异。

### B_boot 的条件数值变化

| B_boot | 四个数据包各自三套 numeric streams 的 SE CV 范围 |
|---|---:|
| 100 | 1.35%–7.70% |
| 250 | 1.43%–7.80% |
| 500 | 0.78%–4.36% |

所有实际 prefixes 均为 hybrid；同一数据包的 point estimate 不变，decision 未随预算／stream 改变。
三套 streams 的变化不保证单调，也不能凭四个数据包宣称 500 已充分或正式 1000 已达精度要求。
CI 仍按原单侧 alpha_star=.05 对应的双侧 90% Wald interval；没有改为新推断方法。
分支不同时不混合报告 SE CV；fallback 路径本次只由局部故障测试覆盖，实际数据没有触发。
最大 bank 成本由多个前缀共享；首个 prefix 计时包含该成本，不能作为三个预算独立运行的 runtime 比较。

## 验证与审计

- 新增 152 项局部检查通过（source 55、bootstrap 45、接口 30、controller 22）。
- 原 data/source 24 项通过，含真实 complete separation 后的一次 Firth retry 与数值失败恢复。
- 第七批 113 项兼容检查、原单条 162 项、历史 nS49/x30/M52 和第三批同样本精确 replay 通过；
  这些历史 replay 不是新增独立 Monte Carlo trial。
- 完成后将所有数据／bank／Stage 2 provider 替换为报错 trap 再 resume：5 项检查通过、调用 0，
  39 个 checkpoint 和 56 个受保护文件字节、记录及 attempts 不变。
- 独立数学／artifact／CSV 761 项通过：联合密度、3000 个保存的 predictive vectors、support／截尾／Kish ESS、
  36 planning prefixes、12 个完成路径、12 个 bootstrap jobs／36 prefixes 的索引、refit 证据、sd／CI／p／决定均复核。
- 1447 个历史文件 SHA256 未变，13 个原统计引擎文件与第七批指纹相同。

核验脚本／结果：`results/batch8_verification/`。可核验完整交付：`results/batch8_delivery/`。
局部测试：`/opt/homebrew/bin/Rscript tests/run_batch8_tests.R`。
只有另获新增运行授权时，才使用新的目录执行 `scripts/run_batch8_pilot.R NEW_ROOT`；
已有目录只用原 plan 的 `resume`，不能换 seed／规则／预算。

本批不估计 q0/q1、pi0+/pi1+、Type I error、power、bias 或 coverage，不给精度 passing 阈值。
没有 mapping 搜索、winner 选择、完整 two-stage 新 trial、正式 calibration 或 independent validation。
下一步科学问题仍包括 Normal score prediction 的适配、selection-adjusted final oracle 的定义，
以及更广数据情景／正式内层预算的预定精度评估；本批结果不回流调整规则。
