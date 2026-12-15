# Table 6 | Baseline shifts between stages

The December 7 manuscript combines two fixed-input Aim 1 runs. The first run supplies the two original columns. The extension adds two larger shifts and reads the original records when it builds the four-column comparison. **The primary export's `tables/table7.csv` contains only the two original levels.** The manuscript table number changed during revision.

| Stage 2 mean of X5 | Shift in SDs | Setting ID | Source | Plan seed |
|---:|---:|---|---|---:|
| 0 | 0 | `moderate` | Primary, moderate overlap | 2026112091 |
| 0.10 | 0.4 | `mild_baseline_shift` | Primary, shift plan | 2026112092 |
| 0.25 | 1 | `x5_shift_025` | Additional | 2026112591 |
| 0.50 | 2 | `x5_shift_050` | Additional | 2026112592 |

The reference X5 SD is 0.25. Only the Stage 2 X5 mean changes in this comparison. The conditional response model stays fixed. The [marginal risks and true ATE](planning/true_ate_reference.csv) therefore vary by shift under H1. Each setting uses nS = 70, x = 42, M = 155, nH = 300, lambda = kappa = 0.50, B = B_boot = 1,000 and a one-sided 0.05 test. The passing Aim 2 validation supplies M(42). These rates describe Stage 2 at a fixed input. Overall trial error and power require the separate two-stage validation.

## Sources and execution history

| Component | Original levels | Additional levels |
|---|---|---|
| Captured run configuration | [Primary](primary_configuration.json) | [Additional](additional_configuration.json) |
| Batch layout | [80 batches](planning/primary_batch_plan.csv) | [40 batches](planning/batch_plan.csv) |
| R entry | [aim1_rcc.R](../../user/aim1_rcc.R) | [aim1_shift_rcc.R](../../user/aim1_shift_rcc.R) |
| Controller | [Primary](../../R/simulation/aim1_rcc.R) | [Extension](../../R/simulation/aim1_shift_rcc.R) |
| Server configuration and scripts | [Primary](../../scripts/server_aim1/current/) and [preparation launcher](../../exports/TSAH-EC-aim1-launch/TSAH-EC-aim1-launch/) | [Extension](../../scripts/server_aim1_shift/) |
| Saved-record reporting | [Primary](../../R/reporting/aim1_tables.R) | [Combined comparison, paired differences, forecast, status and reuse](../../R/reporting/aim1_shift_tables.R) |

The original [sensitivity definition](../../R/simulation/aim1_sensitivity.R) sets the 0.10 shift. Both studies use the [same RCC engine adapter](../../R/simulation/aim1_rcc_engine.R) and the accepted `tsahec` 0.1.0 build from `b5ae76e`. The primary deployment identifies controller source `fd5d1c6`. The additional deployment is identified by its November 25 archive digest and 14 frozen source fingerprints. [versions.json](versions.json) records the full identifiers, archived runtime, study and collection signatures, and December 7 manuscript snapshot. The earlier manuscript ID in run metadata refers to the design inputs.

The primary run contains 16,000 packets and 56,000 method rows. Select the support and planning-only records at the two listed settings, giving 8,000 pairs. The additional run contributes all 8,000 of its pairs. Together these give 2,000 pairs per shift and hypothesis, 16,000 distinct packets and 32,000 evaluable method rows. Neither method used the CC-only fallback in this subset. Participants, planning draws and the initial allocation are shared within each pair. Pairing applies only within a shift and hypothesis.

## Verify existing results without running trials

Use the original, unedited exports in separate directories. The full check uses `configuration.json`, `preparation.json`, `frozen.rds`, `collection.rds`, `method_records.csv`, `task_status.csv` and the collected `tables/` in each directory. The SHA-256 inventories list [14 primary files](primary_export.sha256) and [11 additional files](additional_export.sha256). Keep these private exports outside the checkout.

Run from the repository root with Python 3.9 or newer. Set `PRIMARY` and `ADDITIONAL` to the two export directories. The first command also works without arguments to check only the public source inventory.

```bash
python3 docs/table6/check_archive.py --primary "$PRIMARY" --additional "$ADDITIONAL"
python3 docs/table6/check_table6.py "$PRIMARY" "$ADDITIONAL"
```

The second command needs only both record/status CSV pairs and the additional comparison and paired CSVs. It reconstructs recruitment, checks one-sided decisions against recorded p-values, matches pairs by packet and replicate, checks reference risks, then prints the 13 rows. To compare directly with the December 7 manuscript, point `TABLE6_TEX` to the table fragment named in [versions.json](versions.json).

```bash
python3 docs/table6/check_table6.py "$PRIMARY" "$ADDITIONAL" --tex "$TABLE6_TEX"
```

With the accepted R package and `jsonlite` in the active library, run the original reporting functions in memory.

```bash
Rscript --vanilla docs/table6/check_results.R "$PRIMARY" "$ADDITIONAL"
```

This checks the two frozen source lists, the collection receipts, the primary inputs reused by the extension, all 120 batch assignments and the 42 package source references. It compares the original two-level summary and all five combined outputs with the archived CSVs, including missing-value positions and column order. The absolute tolerance for numeric entries is 1e-10. The scripts leave the exports unchanged.

### Reading the table

* Panel A uses H1 only. The two methods share planning ESS. Only support screening reassesses at checkpoint 2. Savings use the 310-patient randomized-only Stage 2 reference. Control information is the mean of final CC count plus final EC ESS, computed before rounding.
* Panel B reports the percentage of known rejections over 2,000 replicates per cell. Its Monte Carlo SE in percentage points is `100 * sqrt(p * (1 - p) / 2000)`, where p is the rejection proportion.
* For each H1 pair, let D be the support rejection indicator minus the planning-only indicator. The power difference in percentage points is `100 * mean(D)`. Its Monte Carlo SE is `100 * sd(D) / sqrt(2000)` using the sample SD. The three reported intervals use the estimate plus or minus 1.96 times this paired SE.

## Deployment provenance and limits

[sources.csv](sources.csv) distinguishes original hashes from public hashes. The primary driver and shared helpers already match the repository base. Two additional driver files (`aim1_shift_config.R` and `common.sh`) substitute `/example/rcc` for the original home prefix. The two configuration snapshots, historical [deployment guide](../AIM1_X5_SHIFT_RCC_EN.md) and [planning snapshot](planning/FIXED_PLAN.json) use the same placeholder. The planning snapshot also omits the private project ID. The run budgets, seeds, numerical settings and analysis logic are unchanged. The planning snapshot and the preparation status describe earlier milestones. The collection receipts and result records document completion.

To inspect the separate public source trees, the optional command below creates a **new** directory containing the seven original drivers and the fourteen extension drivers plus the local test reservation. It writes fresh checksums for these public copies. It does not prepare plans, submit jobs or modify an existing directory.

```bash
python3 docs/table6/check_archive.py --stage "$NEW_DIRECTORY"
```

These source snapshots need the original installed package, validation evidence, site-specific paths and full frozen inputs for RCC execution. The original preparation launcher uses two additional prior schedules. The extension requires the completed primary study, the supplementary preparation with 256,000 reserved component states and the earlier reservations. Its own 40 batches used 96,000 component states. The [reservation note](planning/RNG_RESERVATIONS.md) describes the pre-run checks. The review exports omit full server RNG schedules and patient-level files. The local audit therefore cannot independently replay stream allocation or re-fit individual trials. Do not use the public checksums to resume archived jobs.

The controller and reporting tests use fixed fixtures. The shell tests substitute a mock scheduler and mock R commands.

```bash
Rscript --vanilla tests/aim1_shift/test_controller.R
Rscript --vanilla tests/aim1_shift/test_reporting.R
python3 scripts/server_aim1_shift/tests/test_shell_guards.py
```
