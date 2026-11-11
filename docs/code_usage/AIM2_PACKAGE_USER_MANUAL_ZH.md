# Aim 2 使用说明

统一使用 [Aim 2 英文 user manual](AIM2_PACKAGE_USER_MANUAL_EN.md)。

1. **Calibration** 包含参数输入、候选映射、完整 hybrid 评价、选规则和输出。
2. **Independent validation** 包含冻结规则输入、独立运行和 Table 8 输出。

每部分均按输入、操作和输出排列。本地 Calibration 已接通显式参数、完整候选映射、
H0/H1 完整 hybrid trial 和汇总。1111 的正式入口使用 40 组阈值，
调试入口为 `local_debug`。Independent validation 已提供独立的配置、准备、运行和读取接口。主入口在无合格规则时
保存 readiness 并于 RNG／患者生成前停止。单独的 fixture 调试入口明确保留 test-only 标识。
