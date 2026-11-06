# 从这里开始

日常使用只需要选择一个入口，再按 **配置 → 准备 → 运行** 三步执行。

| 任务 | 加载文件 | 输入 | 主要输出 |
|---|---|---|---|
| Aim 1：固定输入的四方法比较 | `simulation_aim1.R` | x、M、n_H、情景、lambda、R、B、B_boot | 四方法明细、任务状态、完整 audit |
| Aim 2：完整两阶段规则评价 | `simulation_aim2.R` | Stage 1 规则、M 搜索范围、eta/theta_U、预算 | 完整 M(x) 候选表、两条 positive 路径、pi+、MC bounds、入组汇总 |

- [Aim 1 使用说明](../docs/code_usage/AIM1_USER_MANUAL_EN.md)
- [Aim 2 使用说明](../docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md)
- [核心函数与文件对应表](../docs/code_usage/CORE_CODE_MAP.md)

本地与 server 使用同一份文件树。上传时保留目录结构，不把 R 文件平铺复制到已安装的 R package 中。两端只改变代码根目录、独立输出目录和预先登记的随机流；准备新的计划，不改写另一台机器的旧计划指纹。不要覆盖正在运行的 server 副本。

`source()` 只加载定义。`prepare_*_user()` 会检查输入并保存计划；Aim 2 同时做精确 planning/reference 计算。`run_*_user()` 才开始生成患者并执行适用的分析。

当前小例子是 debug/preview。Aim 1 的 supplied M 不是正式校准结果；Aim 2 preview 不执行独立验证。当前 Aim 1 尚不自动导出正式 Tables 3–7。需要审核底层规则时，再沿对应表进入 `R/`；日常用户无需读取 `development/`、`tests/` 或历史 audit。

底层职责：`R/design/` 只负责试验规则和分析；`R/simulation/` 负责虚拟数据、
单独 Stage 2／完整 trial 的执行和用户调度。随机分配、prediction draws 和
bootstrap 仍属于设计方法。两个入口均只加载用户接口定义，不自动加载测试或
pilot。

未来 R package 的模块和公开函数见 [package API 计划](../docs/code_usage/PACKAGE_API_PLAN.md)。
本轮没有重新打包或安装；既有 ZIP／安装包仍代表其原始版本。
