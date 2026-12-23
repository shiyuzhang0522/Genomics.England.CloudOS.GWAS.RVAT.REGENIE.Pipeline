# Track A: GWAS

Follow **[docs/GWAS.md](../docs/GWAS.md)**. Folders are numbered in running order.

| Folder | Runs as | Reads | Writes |
|---|---|---|---|
| [`01_shared_qc/`](01_shared_qc/) | Nextflow | AggV3 genotypes, site-QC lists, keep file | High-quality common SNPs per chromosome |
| [`02_ld_pruning/`](02_ld_pruning/) | Nextflow | Output of 01 | Pruned marker lists |
| [`03_step1_genotypes/`](03_step1_genotypes/) | Interactive | Outputs of 01 and 02 | One genome-wide genotype set |
| [`04_regenie_step1/`](04_regenie_step1/) | Nextflow | Output of 03, phenotype, covariates | LOCO predictions |
| [`05_regenie_step2/`](05_regenie_step2/) | Nextflow | **AggV3 genotypes**, site-QC lists, phenotype, covariates, LOCO from 04 | Association results per chromosome |
