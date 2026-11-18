# Synthetic reporting fixtures

These Tables 3--7 and status.csv are deterministic test_only/unit_test fixtures.
Saved debug scalar rows were copied under synthetic task identities to exercise
the 16000-packet / 56000-method-row aggregation contract. No new patients,
outcomes, trials, model fits or bootstrap samples were generated.
manuscript_budget_met checks the requested count structure only; it is not
calibration, validation or evidence about statistical performance.
