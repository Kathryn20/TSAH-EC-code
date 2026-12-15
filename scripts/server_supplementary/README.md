# Supplementary RCC entry

For a read-only preview of the planned 120 batches, run this command from
the repository root with the original R dependencies available.

```sh
Rscript --vanilla scripts/server_supplementary/run_supplementary.R preview
```

[Configuration](supplementary_config.R) defines the seven seeds and locations.
The public paths use `/example/rcc`. The historical shell entry points expect
a verified standalone deployment, the accepted package, original validation
launcher and the primary output directory. See the [archive guide](../../docs/supplementary/README.md)
for local result checks and the [original server notes](../../docs/supplementary/planning/SERVER_README.md)
for the deployment sequence. The standalone recovery adapter is kept separate.
