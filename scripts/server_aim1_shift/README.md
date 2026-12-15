# Additional Aim 1 X5-shift study

Use this deployment separately from the running supplementary study. The accepted
`tsahec` installation, validation evidence and existing results are read without
being modified.

The new study runs Stage 2 X5 mean shifts 0.25 and 0.50, H0/H1, 2,000 packets per
shift/scenario. Each packet compares Support and Planning-only using shared
inputs and outcomes paired by ID and arm. The budget is fixed at 8,000 new packets
and 16,000 method analyses. Existing shifts 0 and 0.10 are reused in reporting.

1. Upload and verify the deployment; run `submit_aim1_shift.sh check`.
2. Submit only `submit_aim1_shift.sh prepare`; inspect its saved preparation.
3. After review, run `submit_aim1_shift.sh submit` for the 40-task array and its
   `afterok` collector. Use `submit_aim1_shift.sh status` to inspect progress.

Scripts are in `scripts/server_aim1_shift/`. The complete inputs, batch layout,
output definitions and commands are in `docs/AIM1_X5_SHIFT_RCC_EN.md`.
