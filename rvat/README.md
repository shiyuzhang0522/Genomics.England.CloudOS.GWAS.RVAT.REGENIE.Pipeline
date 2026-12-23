# Track B: rare-variant association tests

Follow **[docs/RVAT.md](../docs/RVAT.md)**. Folders are numbered in running order; in stages 02 and 03, open the sub-folder for your region class.

| Folder | Runs as | Reads | Writes |
|---|---|---|---|
| [`01_vep_annotation/`](01_vep_annotation/) | Nextflow, then an interactive merge | GEL functional-annotation VCFs | One VEP table per chromosome |
| [`02_masks/`](02_masks/) `coding/`, `ccre/`, `ncrna/` | Interactive | VEP tables, reference files; for cCRE and ncRNA also PVARs | REGENIE annotation, set-list and mask files |
| [`03_association/`](03_association/) `coding/`, `ccre/`, `ncrna/` | Nextflow | AggV3 genotypes, masks, site-QC and gnomAD lists, phenotype, covariates, LOCO from [`gwas/04_regenie_step1/`](../gwas/04_regenie_step1/) | Gene or region results |
