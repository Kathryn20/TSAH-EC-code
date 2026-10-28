# 第九批：prediction 支持、原因诊断与候选方案

本批是 planning-only 方法诊断。主设计、稿件、正式预算及现有默认 prediction 均不改变；不选择 prediction winner 或 design winner。实际 pilot 比较 Normal、等权经验预测及 shared-Dirichlet Bayesian-bootstrap prediction。bounded-continuous prediction 与 true-X prediction 仅列出方案。

稿件依据：本地 `template.tex` 的 Section 5.1（`sec:ec_planning_overlap`）、5.2（`sec:ec_planning_ess`）及 Supplement S3（`supp:matching_safeguards`），本地来源基线 `386214537f8dac33967dbc7576053ab533f0e262`。远端核对、代码和输入哈希见本批运行 audit；本文件不替代来源检查。

## 数学上界与 prediction 支持

历史总体为联合 mixture：

\[
f_H(x)=\lambda f_T(x)+(1-\lambda)f_{\rm shift}(x),\qquad
r(x)=\frac{f_T(x)}{f_H(x)}.
\]

对 \(\lambda>0\)，\(r(x)\leq1/\lambda\)，因此未筛选来源的 oracle score 满足

\[
Z_{\rm oracle}(x)=\log r(x)+\log(n_T/n_H)
\leq u=\log(1/\lambda)+\log(n_T/n_H).
\]

这里使用六维联合密度；各 component 内的独立性不意味着可以把 marginal mixture densities 相乘。oracle 不使用已生成的 `hist_component` 标签。第八批实现直接在 log-domain 计算联合比值，保持两种来源的样本量 offset 一致，避免由 probability/logit 往返制造假边界。\(\lambda=0\) 没有这一有限总体上界；\(\lambda=1\) 时 \(r=1\)，oracle score 是常数 \(\log(n_T/n_H)\)。

该上界属于已知总体 density ratio。拟合的 working logistic linear predictor 没有同一个已知上界，故其 oracle-bound 指标应为 `not_applicable`。Stage 1 的 observed min/max 只是样本极值，不能称作 working 的总体支持边界。

稿件的 Normal 模型条件于 frozen fitted score provider，采用

\[
V_b\sim\chi^2_{n_S-1},\quad
\sigma_b^2=(n_S-1)s_Z^2/V_b,\quad
\mu_b\mid\sigma_b^2\sim N(\bar Z,\sigma_b^2/n_S),
\]

随后同一 draw 的全部 \(M\) 个 scores 条件于同一 \((\mu_b,\sigma_b^2)\) 独立生成。只要 \(s_Z>0\)，单个未来 score 的 marginal predictive distribution 是

\[
Z_{\rm new}=\bar Z+s_Z\sqrt{1+1/n_S}\,T_{n_S-1}.
\]

因此它在整个实数轴有支持；把此模型用于有上界且强偏斜的 oracle score 时，越界是模型支持不匹配的可预期结果。它不自动证明 working 主方法存在同样问题。先以该 marginal-t 尾概率复核生成器，再分析筛选的实际后果。

同一 cohort 的 scores 在 marginal 上依赖，不能把 \(M B\) 个 scores 当作独立样本计算误差。若给定一组 \((\mu_b,\sigma_b)\)，单个越界概率为 \(1-\Phi((u-\mu_b)/\sigma_b)\)，cohort 至少一次越界概率为 \(1-\Phi((u-\mu_b)/\sigma_b)^M\)；再对参数 draw 求平均。不能把 marginal 尾概率直接代入独立 cohort 公式。

## 第八批原始 bank 的只读复核

本节直接读取 `results/batch8_pilot/20261027_batch8/source_banks/*.rds` 的全部 12 个 Normal bank，以及两个 packet、原有 trial/history 各 1000 行 held-out baselines。没有新建预测 bank、患者或结局。这里的结果属于第八批历史数据，不计作第九批独立样本。

共同设置为 \(n_S=68,n_H=230,\lambda=.5,M=140\)，故
\(u=-0.525424423187143\)。两个 packet 的 observed oracle scores 均未越界。

| 原始 oracle 诊断 | packet01 | packet02 |
|---|---:|---:|
| Stage 1 score mean | -0.525521932565 | -0.525555176112 |
| Stage 1 score SD | 0.000216450640428 | 0.000589070504996 |
| 原 pooled support radius | 4.262575236485 | 4.074777163874 |
| 单 score marginal-t 理论越界概率 | 0.328080750248 | 0.413134124624 |
| 三流保存 scores 的越界比例范围 | 0.328800–0.332629 | 0.411143–0.413771 |
| 每流 cohort 至少一次越界比例 | 1.000 | 1.000 |
| 各流最大 logit overshoot 范围 | 0.000822227–0.000988296 | 0.002363540–0.002881853 |
| 各流最大 probability-scale overshoot 范围 | 0.000192018–0.000230806 | 0.000552076–0.000673189 |
| held-out trial scores 在 observed Stage 1 range 外的比例 | 0.106 | 0.035 |

working score 对应的 held-out outside-observed-range 比例为 0.075、0.037；oracle 上界指标不适用于 working。

这些数据说明高越界频率与小绝对 overshoot 可以同时发生：oracle Stage 1 mean 非常接近其上界。原 oracle radius 则由 trial/history 的 pooled within-source variation 计算，并不等于 Stage 1 的小 SD。range 条件和 radius 条件是两道同时成立的筛选，因此仍须单独检查预测上界改变的 EC membership。仅凭这张表，不能把第八批 working/oracle Planning ESS 差异归因于越界，也不能认为它无关紧要。

empirical/BB 的零越界率是有限支持的结构结果；held-out 落在 observed range 外的比例显示这种有限支持也有代价。尤其 \(M=140>n_S=68\)，未来 cohort 的范围不能由 Stage 1 样本极值直接确定。

## 五种候选方案

| 方案 | 定义与信息 | 预测不确定性与支持 | 退化边界、实现与局限 | 本批状态 |
|---|---|---|---|---|
| Original Normal | 同一 frozen provider 的 Stage 1 scores；按稿件共享参数抽样 | 包含该 Normal 模型的 \(\mu,\sigma^2\) 不确定性；非零方差时无界 | 常数 score 保留原 planner 的明确数值状态；不加 jitter；正态近似与 score-provider 拟合是两个不同假设 | 实际对照 |
| Equal-weight empirical predictive | 从 Stage 1 scores 按固定 \(1/n_S\) 权重有放回抽取每个未来 score | 条件于固定 empirical distribution 的未来抽样变化；不额外加入分布参数不确定性；仅支持 observed scores | 保留重复观测和 ties；常数数据对应数学点质量；可能遗漏未见尾部并限制未来极值；实现成本低 | 实际对照 |
| Shared-Dirichlet Bayesian-bootstrap predictive | 每 draw 抽一套 \(w_b\sim Dirichlet(1,\ldots,1)\)，再由同一 \(w_b\) 抽全部 \(M\) 个索引 | 在 observed atoms 上加入随机分布权重；未来 scores 共享权重引起 marginal 依赖；仍无 observed range 外质量 | 不能逐患者重新抽权重；权重不是新的 Source PS 权重；不自动包含 Source PS 系数不确定性；未见尾部问题仍存在 | 实际对照 |
| Oracle-only bounded continuous prediction | 使用已知 oracle 上界，拟合归一化 truncated distribution，或拟合 gap transformation | 取决于选定 likelihood/prior；可连续且满足已知边界 | 需明确参数、prior、零 gap/数值饱和、尾部及退化规则；仅截断未来分布但保留原 posterior 时，不能称作完整 truncated-model posterior；clipping 会制造 boundary atom | 仅讨论；不运行 |
| True-X prediction | 从已知 \(F_T\) 生成未来 \(X\)，再由 frozen working/oracle provider 评分 | 使用真实 DGP 信息的 diagnostic prediction benchmark | 改变 prediction model，非仅修正 Source PS；现实中 \(F_T\) 通常未知；不能把 benchmark 的表现视为可部署方法 | 仅讨论；不运行 |

Bayesian-bootstrap 的随机分布权重方法依据：[Rubin (1981), *The Bayesian Bootstrap*](https://people.eecs.berkeley.edu/~jordan/sail/readings/rubin.pdf)。本批将其用于显式的 posterior-predictive score 候选；不是原 Normal/reference-prior 模型的等价改写。

## Pilot 的解释与待讨论内容

在同一 packet/provider 内固定 source fit、observed/history scores、原 radius、截尾、weights、ESS quantile 和 CC 公式，只改变 predictive-score law。新方法必须使用隔离入口；本批的实验结果不进入正式 calibration/validation 的资格链。

比较同时覆盖分布与决策传播：predictive 分位数/极值、held-out 描述差异、越界频率与幅度、经验支持/重复值、EC IDs、空池、unavailable、ESS、recruitment credit、初始 CC 目标及 numeric-stream 波动。draw 或 stream 是比较层级；相同 packet 不等于相同随机 innovations。不得仅按更高 ESS、更少 CC 或零越界排名。此处不设新的“精度合格”阈值。

本批之后仍需讨论：working score 的 Normal 近似是否足以支持实际 planning；有限支持预测是否遗漏重要未来极值；是否值得研究可部署的连续/半参数方案；是否需要传播 source-fit 不确定性；以及更广泛 baseline 设置和完整下游评估的设计。总体 oracle ratio 在 data-dependent locked EC 上不自动成为真实 final Source PS，selection-adjusted oracle 仍是另一个科学问题。

以上诊断不能估计 \(q_0/q_1\)、\(\pi_0^+/\pi_1^+\)、Type I error 或 power，也不能证明正式 \(B\) 或 \(B_{\rm boot}\) 足够。
