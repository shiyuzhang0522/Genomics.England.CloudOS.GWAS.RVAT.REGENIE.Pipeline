# Track C: Polygenic risk scores (PRS) on GEL CloudOS

[← Back to the main README](../README.md)

This guide scores every sample in a cohort with **your own variant weights** (for example COJO joint effects from a meta-analysis that excluded GEL), using AggV3 WGS genotypes. It computes one score per weight file and exports the effect-allele genotypes of every weighted variant.

Full technical details (model, every check, local test record): [`PRS-scoring/README_PRS_scoring.md`](../PRS-scoring/README_PRS_scoring.md).

```mermaid
flowchart LR
  W[Weight files<br/>one per P-value cut-off] --> P[PREP<br/>validate weights,<br/>build keep list]
  Ph[Phenotype file] --> P
  P --> E[EXTRACT<br/>1 task per chromosome,<br/>in parallel]
  G[AggV3 chromosome PGENs] --> E
  E --> S[SCORE<br/>merge, plink2 --score,<br/>genotype export, QC]
```

## The score

For sample $i$ and weight file $c$:

$$
\mathrm{PRS}_{i}^{(c)} = \sum_{j \in S_c} \beta_j^{(c)}\, g_{ij}
$$

| Symbol | Meaning |
|---|---|
| $S_c$ | variants in weight file $c$ |
| $\beta_j^{(c)}$ | `WEIGHT`: log-OR per copy of `EFFECT_ALLELE` |
| $g_{ij}$ | copies of `EFFECT_ALLELE` (0, 1, 2); a missing genotype is replaced by its mean, $2\hat p_j$ (plink2 default) |

The reported score is the **sum** (plink2 `SCORE1_SUM`), not the per-allele average.

## 1. Prepare the weight files

One tab-separated file per cut-off, named exactly `PRS_weights_p<cut-off>.tsv` (e.g. `PRS_weights_p5e-8.tsv`), with this 19-column header:

```text
CHR BP SNP GEL_ID REF ALT EFFECT_ALLELE OTHER_ALLELE WEIGHT bJ_se pJ freq freq_geno FREQ_RATIO MAF_CLASS b se p n
```

The columns the pipeline uses:

| Column | Rule |
|---|---|
| `GEL_ID` | `chrCHR:BP:REF:ALT`, exactly as in the AggV3 PVAR (no `DRAGEN:` prefix) |
| `EFFECT_ALLELE` | must be `REF` or `ALT`; the score counts this allele |
| `WEIGHT` | numeric effect per copy of `EFFECT_ALLELE` |

Bring the files into the GEL environment through the **airlock**, then upload them to your CloudOS project.

## 2. Launch on CloudOS

Follow the [general launch checklist](../README.md#how-to-launch-a-workflow-on-cloudos). For this track:

| Setting | Value |
|---|---|
| Repository branch (Version) | `deploy/prs-scoring` |
| Main file | `main.nf` |
| Nextflow | `24.04.4` |
| Profile | leave empty |

**Parameters** (each file or folder picked as a *data item*):

| Name | Value |
|---|---|
| `pgen_root` | `…/euw2-dragen-igg-20250430075006-msvcf-version-1/data/chrom-msvcf` (Added Catalog Data → GEL Germline DRAGEN 3.7.8) |
| `pheno_file` | your phenotype file (`FID IID <trait>`); **every sample in it is scored** |
| `weights_p5e8`, `weights_p5e7`, `weights_p5e6` | one weight file each |
| `outdir` | e.g. `PRS-Scoring/Results` (plain text) |
| `expected_variants` | `<cut>:<n>,...` matching your files (defaults are our melanoma counts `5e-8:148,5e-7:217,5e-6:440`) |
| `expected_samples` | number of samples in your phenotype file (default `88690`) |
| `extract_memory` | **raise it** for the full genome (see the caveat below) |

> **Our run (2026-12-12):** analysis `6b1ca99be010458004e3583d`, revision `bf7b896`, `extract_memory = 128 GB`; 24 tasks completed (PREP, 22 × EXTRACT, SCORE), 0 failed, 0 retried; 12 min 15 s.
>
> **Our example:** cutaneous melanoma, 88,690 samples (1,031 cases, 87,659 controls), three COJO weight sets at P < 5e-8 / 5e-7 / 5e-6 (148 / 217 / 440 variants).

## 3. Outputs

| Folder | What is there |
|---|---|
| `scores/` | `PRS_scores.tsv`: one row per sample, one `PRS_p<cut>` column per weight file |
| `genotypes/` | `PRS_variants_GT.raw`: effect-allele counts for every weighted variant |
| `qc/` | `run_summary.tsv` (counts, versions, checksums), `variant_qc.tsv` (GEL effect-allele frequency next to the weight file's frequencies) |

**First checks:** `run_summary.tsv` shows the expected samples and variants used; in `variant_qc.tsv` the GEL effect-allele frequency tracks `freq`. A variant near $1-f$ would point to a flipped allele.

Per-sample files are individual-level data: keep them inside the GEL environment.

## Caveats we hit

| Problem | What happened | Fix |
|---|---|---|
| Out of memory on chr2 | `EXTRACT (chr2)` failed: `Error: Out of memory`, exit status 2, with the default `extract_memory = 8 GB`. plink2 loads the whole chromosome's variant list before extracting. plink2's exit 2 is not in the automatic-retry list | Set `extract_memory` much higher: our rerun with `128 GB` completed all 24 tasks with no failures or retries |
| Folder cannot be selected | CloudOS "virtual folders" are not real storage folders, so `weights_dir` could not be picked | Use the three per-file parameters `weights_p5e8/7/6` |
| A file under the wrong parameter | e.g. the 5e-7 file picked for `weights_p5e8` | The run stops: each file must be named `PRS_weights_p<cut>.tsv` for its own parameter |
