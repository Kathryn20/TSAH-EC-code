# Aim 2 使用入口

最新版稿件的输入、运行前检查和正式入口状态见
[新版 Aim 2 校准使用说明](AIM2_N70_CALIBRATION_USER_MANUAL_EN.md)。

新版 `n_S=70` 的精确参考搜索使用
[`user/aim2_reference_n70.R`](../../user/aim2_reference_n70.R)。从项目根目录
加载脚本后调用 `aim2_n70_reference_config()` 查看设定，再调用
`run_aim2_n70_reference(output_dir)` 生成参考结果。`n_H=300` 记录在配置中，
供后续完整 hybrid 模拟使用。

原安装包的完整试验流程使用 `user/simulation_aim2.R`，依次调用
`aim2_config()`、`prepare_aim2_user()` 和 `run_aim2_user()`。

参数、输入输出及可直接粘贴的例子见
[最新 Aim 2 使用说明](AIM2_PACKAGE_USER_MANUAL_EN.md)。

旧版长说明已原样归档到
[历史文档](../../development/history/AIM2_PACKAGE_USER_MANUAL_ZH_before_user_entries_20261106.md)，
不再作为日常操作入口。现有 server 作业仍使用其冻结副本，本轮未更新。
