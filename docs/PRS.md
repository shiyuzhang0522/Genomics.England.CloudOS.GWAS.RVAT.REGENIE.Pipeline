# Track C: polygenic risk scores (PRS)

[← Back to the main README](../README.md) · Before you start: [Setup](SETUP.md)

This guide scores every sample in a cohort with **your own variant weights** (for example COJO joint effects from a meta-analysis that excluded GEL), using AggV3 WGS genotypes. It computes one score per weight file and exports the effect-allele genotypes of every weighted variant.

Full technical details (model, every check, local test record): [`prs/README.md`](../prs/README.md).

<p align="center">
  <img src="figures/prs.svg" width="100%" alt="PRS workflow in three stages: PREP checks the weights and samples, EXTRACT pulls the weighted variants with one task per chromosome, SCORE merges and scores. A made-up example shows a score as the sum over variants of effect-allele copies times weight: 0.24 minus 0.05 plus 0 equals 0.19.">
</p>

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

## Step 1. Prepare the weight files

One tab-separated file per cut-off, named exactly `PRS_weights_p<cut-off>.tsv` (e.g. `PRS_weights_p5e-8.tsv`), with this 19-column header:

```text
CHR BP SNP GEL_ID REF ALT EFFECT_ALLELE OTHER_ALLELE WEIGHT bJ_se pJ freq freq_geno FREQ_RATIO MAF_CLASS b se p n
```

The columns the pipeline checks; any violation stops the run:

| Column | Rule |
|---|---|
| `CHR` | `1` to `22`, without `chr` |
| `BP`, `REF`, `ALT` | GRCh38 position and alleles, exactly as in the AggV3 PVAR |
| `GEL_ID` | `chrCHR:BP:REF:ALT`, the AggV3 variant ID; no duplicates |
| `SNP` | `DRAGEN:` followed by `GEL_ID` |
| `EFFECT_ALLELE`, `OTHER_ALLELE` | one is `REF`, the other `ALT`; the score counts `EFFECT_ALLELE`, which must agree across files |
| `WEIGHT` | numeric effect per copy of `EFFECT_ALLELE` |

The other ten columns must be present but are not checked, so `NA` is accepted if your weights do not come from COJO. Without `freq`, you lose the allele-flip check in Step 3.

**Weights from another study?** Every variant must exist in AggV3, or the run stops. Before launching: lift positions over to GRCh38, match variants to the PVAR by position and alleles, take `REF` and `ALT` from the PVAR, and remove (and record) variants that are absent. Then count the rows left in each file for `expected_variants`.

Bring the files into the GEL environment through the **airlock**, then upload them to your CloudOS project.

## Step 2. Launch on CloudOS

Follow [Setup, section 4](SETUP.md#4-launch-a-workflow-on-cloudos). For this track:

| Setting | Value |
|---|---|
| Repository branch (Version) | your deployment branch, e.g. `deploy/prs` |
| Main file | `main.nf` |
| Nextflow | `24.04.4` |
| Profile | leave empty |

**Parameters** (each file or folder picked as a *data item*):

| Name | Value |
|---|---|
| `pgen_root` | `…/euw2-dragen-igg-20250430075006-msvcf-version-1/data/chrom-msvcf` (Added Catalog Data → GEL Germline DRAGEN 3.7.8) |
| `pheno_file` | your phenotype file, **tab-separated**, with `FID` and `IID` columns; **every sample in it is scored** |
| `weights_p5e8`, `weights_p5e7`, `weights_p5e6` | one weight file each |
| `outdir` | e.g. `PRS-Scoring/Results` (plain text) |
| `expected_variants` | `<cut>:<n>,...` matching your files (defaults are our melanoma counts `5e-8:148,5e-7:217,5e-6:440`) |
| `expected_samples` | **required:** the number of samples in your phenotype file; the run stops if any step has a different number |
| `extract_memory` | default `128 GB`; 8 GB ran out of memory on chromosome 2 |

### Other cut-offs, or a single weight file

List your cut-offs in `cutoffs`, and give one count and one file for each. For a single file named `PRS_weights_p5e-8.tsv` with 120 variants (made-up number):

```text
--cutoffs 5e-8
--expected_variants 5e-8:120
--weights_p5e8 /PATH/PRS_weights_p5e-8.tsv
```

Labels must look like `5e-8`: whole number, `e-`, whole number. `0.05` and `1.5e-5` are rejected; write `5e-2` and `15e-6`. A score without a P-value threshold (for example from PRS-CS) still needs such a label. The label also names the output column, so record that no threshold was applied.

> **Our run (2026-12-12):** analysis `6b1ca99be010458004e3583d`, revision `bf7b896` (tag [`prs-run-2026-12-12`](https://github.com/shiyuzhang0522/Genomics.England.CloudOS.GWAS.RVAT.REGENIE.Pipeline/tree/prs-run-2026-12-12)), `extract_memory = 128 GB`; 24 tasks completed (PREP, 22 × EXTRACT, SCORE), 0 failed, 0 retried; 12 min 15 s.
>
> **Our example:** cutaneous melanoma, three COJO weight sets at P < 5e-8 / 5e-7 / 5e-6 (148 / 217 / 440 variants).

## Step 3. Check the outputs

| Folder | What is there |
|---|---|
| `scores/` | `PRS_scores.tsv`: one row per sample, one `PRS_p<cut>` column per weight file |
| `genotypes/` | `PRS_variants_GT.raw`: effect-allele counts for every weighted variant |
| `qc/` | `run_summary.tsv` (counts, versions, checksums), `variant_qc.tsv` (GEL effect-allele frequency next to the weight file's frequencies) |

**First checks:** `run_summary.tsv` shows the expected samples and variants used; in `variant_qc.tsv` the GEL effect-allele frequency tracks `freq`. A variant near $1-f$ would point to a flipped allele.

Per-sample files are individual-level data: keep them inside the GEL environment.

---

Problems? See [Troubleshooting](TROUBLESHOOTING.md#prs).
