# Old and new file names

[← Back to the main README](../README.md)

In December 2026 the repository was reorganised by track. Use this page to match an earlier run, log or link to the current file.

**Most scripts are unchanged**, so the SHA-256 recorded by an earlier run still equals that of the current file. The exceptions are: `rvat/01_vep_annotation/main.nf` (default location of the extractor script), `rvat/03_association/coding/main.nf` (header comment only), `prs/main.nf` and `prs/nextflow.config` (`expected_samples` now required; `extract_memory` default raised from 8 GB to 128 GB), `gwas/05_regenie_step2/nextflow.config` (comment only), `gwas/02_ld_pruning/main.nf` (the combine task's file check now follows symbolic links), the two `gwas/03_step1_genotypes/*.sh` scripts (paths can be set from the command line; defaults unchanged), and the three `rvat/02_masks/ccre/0[1-3]_extract_*.sh` scripts (example variants in comments replaced with made-up ones). Later commits may change any file; check the git history. Usage comments inside some scripts still show the old names.

The PRS run of 2026-12-12 used the old layout, on a branch named `deploy/prs-scoring`. That branch has been replaced by `deploy/prs`; the exact code of the run is kept under the tag [`prs-run-2026-12-12`](https://github.com/shiyuzhang0522/Genomics.England.CloudOS.GWAS.RVAT.REGENIE.Pipeline/tree/prs-run-2026-12-12).

| Old path | New path |
|---|---|
| `01_shared_QC/main.nf` | [`gwas/01_shared_qc/main.nf`](../gwas/01_shared_qc/main.nf) |
| `01_shared_QC/nextflow.config` | [`gwas/01_shared_qc/nextflow.config`](../gwas/01_shared_qc/nextflow.config) |
| `01_shared_QC/README_01_shared_QC.md` | [`gwas/01_shared_qc/README.md`](../gwas/01_shared_qc/README.md) |
| `02_LD_pruning/main.nf` | [`gwas/02_ld_pruning/main.nf`](../gwas/02_ld_pruning/main.nf) |
| `02_LD_pruning/nextflow.config` | [`gwas/02_ld_pruning/nextflow.config`](../gwas/02_ld_pruning/nextflow.config) |
| `02_LD_pruning/README_02_LD_pruning.md` | [`gwas/02_ld_pruning/README.md`](../gwas/02_ld_pruning/README.md) |
| `02_LD_pruning/01_extract_LD_pruned_variants.sh` | [`gwas/03_step1_genotypes/01_extract_pruned_variants.sh`](../gwas/03_step1_genotypes/01_extract_pruned_variants.sh) |
| `02_LD_pruning/02_merge_HQ_pruned_variants.sh` | [`gwas/03_step1_genotypes/02_merge_chromosomes.sh`](../gwas/03_step1_genotypes/02_merge_chromosomes.sh) |
| `Step.1.REGENIE/main.nf` | [`gwas/04_regenie_step1/main.nf`](../gwas/04_regenie_step1/main.nf) |
| `Step.1.REGENIE/nextflow.config` | [`gwas/04_regenie_step1/nextflow.config`](../gwas/04_regenie_step1/nextflow.config) |
| `Step.2.GWAS/main.nf` | [`gwas/05_regenie_step2/main.nf`](../gwas/05_regenie_step2/main.nf) |
| `Step.2.GWAS/nextflow.config` | [`gwas/05_regenie_step2/nextflow.config`](../gwas/05_regenie_step2/nextflow.config) |
| `Step.2.GWAS/run_REGENIE_step2_chr.sh` | [`gwas/05_regenie_step2/interactive/run_REGENIE_step2_chr.sh`](../gwas/05_regenie_step2/interactive/run_REGENIE_step2_chr.sh) |
| `Step.2.GWAS/generate_chr_scripts.sh` | [`gwas/05_regenie_step2/interactive/generate_chr_scripts.sh`](../gwas/05_regenie_step2/interactive/generate_chr_scripts.sh) |
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/main.nf` | [`rvat/01_vep_annotation/main.nf`](../rvat/01_vep_annotation/main.nf) |
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/nextflow.config` | [`rvat/01_vep_annotation/nextflow.config`](../rvat/01_vep_annotation/nextflow.config) |
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/extract_v8.py` | [`rvat/01_vep_annotation/extract_vep.py`](../rvat/01_vep_annotation/extract_vep.py) |
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/merge_VEP_subshards_by_chromosome.sh` | [`rvat/01_vep_annotation/merge_vep_by_chromosome.sh`](../rvat/01_vep_annotation/merge_vep_by_chromosome.sh) |
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/02_build_GEL_regenie_rare_coding_masks_chr16fix.py` | [`rvat/02_masks/coding/build_masks.py`](../rvat/02_masks/coding/build_masks.py) |
| `WGS-RV-pipeline/RV-cCRE/masks/01_retrieve_melanocyte_cCRE_variant_GERP.GEL.sh` | [`rvat/02_masks/ccre/01_extract_gerp.sh`](../rvat/02_masks/ccre/01_extract_gerp.sh) |
| `WGS-RV-pipeline/RV-cCRE/masks/02_retrieve_melanocyte_cCRE_variant_CADD.GEL.sh` | [`rvat/02_masks/ccre/02_extract_cadd.sh`](../rvat/02_masks/ccre/02_extract_cadd.sh) |
| `WGS-RV-pipeline/RV-cCRE/masks/03_retrieve_melanocyte_cCRE_variant_JARVIS.GEL.sh` | [`rvat/02_masks/ccre/03_extract_jarvis.sh`](../rvat/02_masks/ccre/03_extract_jarvis.sh) |
| `WGS-RV-pipeline/RV-cCRE/masks/04_build_REGENIE_cCRE_masks.GEL.R` | [`rvat/02_masks/ccre/04_build_masks.R`](../rvat/02_masks/ccre/04_build_masks.R) |
| `WGS-RV-pipeline/RV-ncRNA/masks/01_retrieve_ncRNA_pseudogene_exonic_variant_GERP.GEL.sh` | [`rvat/02_masks/ncrna/01_extract_gerp.sh`](../rvat/02_masks/ncrna/01_extract_gerp.sh) |
| `WGS-RV-pipeline/RV-ncRNA/masks/02_retrieve_ncRNA_pseudogene_exonic_variant_CADD.GEL.sh` | [`rvat/02_masks/ncrna/02_extract_cadd.sh`](../rvat/02_masks/ncrna/02_extract_cadd.sh) |
| `WGS-RV-pipeline/RV-ncRNA/03_retrieve_ncRNA_pseudogene_exonic_variant_JARVIS.GEL.sh` | [`rvat/02_masks/ncrna/03_extract_jarvis.sh`](../rvat/02_masks/ncrna/03_extract_jarvis.sh) |
| `WGS-RV-pipeline/RV-ncRNA/masks/05_build_REGENIE_ncRNA_pseudogene_exonic_masks.GEL.R` | [`rvat/02_masks/ncrna/04_build_masks.R`](../rvat/02_masks/ncrna/04_build_masks.R) |
| `WGS-RV-pipeline/RV-protein-coding/RV-protein-coding.main.nf` | [`rvat/03_association/coding/main.nf`](../rvat/03_association/coding/main.nf) |
| `WGS-RV-pipeline/RV-protein-coding/RV-protein-coding-nextflow.config` | [`rvat/03_association/coding/nextflow.config`](../rvat/03_association/coding/nextflow.config) |
| `WGS-RV-pipeline/RV-cCRE/RV-cCRE.main.nf` | [`rvat/03_association/ccre/main.nf`](../rvat/03_association/ccre/main.nf) |
| `WGS-RV-pipeline/RV-cCRE/RV-cCRE-nextflow.config` | [`rvat/03_association/ccre/nextflow.config`](../rvat/03_association/ccre/nextflow.config) |
| `WGS-RV-pipeline/RV-ncRNA/main.nf` | [`rvat/03_association/ncrna/main.nf`](../rvat/03_association/ncrna/main.nf) |
| `WGS-RV-pipeline/RV-ncRNA/nextflow.config` | [`rvat/03_association/ncrna/nextflow.config`](../rvat/03_association/ncrna/nextflow.config) |
| `PRS-scoring/main.nf` | [`prs/main.nf`](../prs/main.nf) |
| `PRS-scoring/nextflow.config` | [`prs/nextflow.config`](../prs/nextflow.config) |
| `PRS-scoring/README_PRS_scoring.md` | [`prs/README.md`](../prs/README.md) |
| `containers/GEL.VEP.Extractor/Dockerfile` | [`containers/vep_extractor/Dockerfile`](../containers/vep_extractor/Dockerfile) |

## Removed files

| File | Why |
|---|---|
| `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/02_build_GEL_regenie_rare_coding_masks.py` | Superseded by the `chr16fix` version, now `rvat/02_masks/coding/build_masks.py`. The only functional difference is the exclusion of `ENSG00000310590` on chromosome 16 |
| `WGS-RV-pipeline/Inputs.md` | Empty |
| `Step.2.GWAS/REGENIE.Step.2.interactive.session` | Empty |
| `docs/REFERENCE.md` | Content moved to [SETUP.md](SETUP.md), [TROUBLESHOOTING.md](TROUBLESHOOTING.md) and the main README |

All remain in the git history, last present in commit `4bd1395`.
