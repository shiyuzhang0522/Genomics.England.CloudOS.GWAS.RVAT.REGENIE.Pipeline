# PRS scoring: technical details

[← Track C guide](../docs/PRS.md) · [Main README](../README.md)

Nextflow (DSL2) workflow that computes three cutaneous melanoma (CM) polygenic risk scores for every sample of the GEL CM GWAS cohort from AggV3 WGS genotypes, and exports the genotypes of all weighted variants.

- Entry script: `main.nf`; configuration: `nextflow.config`.
- CloudOS only detects a root-level `main.nf`, so runs use a [deployment branch](../docs/SETUP.md#41-create-a-deployment-branch), where these two files are copied to the repository root. The code of our run below is kept under the tag [`prs-run-2026-12-12`](https://github.com/shiyuzhang0522/Genomics.England.CloudOS.GWAS.RVAT.REGENIE.Pipeline/tree/prs-run-2026-12-12). The files in this folder are the canonical source.

## Model

For sample $i$ and P-value cut-off $c$ (5e-8, 5e-7, 5e-6):

$$
\mathrm{PRS}_{i}^{(c)} = \sum_{j \in S_c} \hat{\beta}_{J,j}^{(c)}\, \tilde{g}_{ij},
\qquad
\tilde{g}_{ij} =
\begin{cases}
g_{ij}, & \text{observed} \\
2\hat{p}_j, & \text{missing}
\end{cases}
$$

| Symbol | Meaning |
|---|---|
| $S_c$ | variants in `PRS_weights_p<c>.tsv` |
| $\hat{\beta}_{J,j}^{(c)}$ | `WEIGHT`: COJO joint log-OR per copy of `EFFECT_ALLELE`, estimated separately for each cut-off |
| $g_{ij}$ | copies of `EFFECT_ALLELE` (0, 1, 2) |
| $\hat{p}_j$ | `EFFECT_ALLELE` frequency among scored samples with an observed genotype (plink2 default mean imputation) |

The score is plink2's `SCORE1_SUM` (requested with `cols=+scoresums`), not the per-allele average. Scores are not split by allele frequency.

## Steps

| Process | Tasks | Work |
|---|---|---|
| PREP | 1 | Validate the three weight files (19-column header, expected row counts, `GEL_ID` = `chrCHR:BP:REF:ALT`, `SNP` = `DRAGEN:` + `GEL_ID`, `EFFECT_ALLELE` is REF or ALT, numeric `WEIGHT`, no duplicated IDs, one `EFFECT_ALLELE` per variant across files); record SHA-256; build the keep list (`#FID IID`) from the GWAS phenotype file; write one score file per cut-off (`ID A1 WEIGHT`); split the union of variant IDs by chromosome |
| EXTRACT | 1 per chromosome carrying weighted variants, in parallel | `plink2 --pfile dragen --keep --extract --make-pgen`; check variant and sample counts |
| SCORE | 1 | Merge (`--pmerge-list`); check counts; `--score <file> 1 2 3 header cols=+scoresums list-variants` per cut-off and check the number of variants used; `--export A include-alt --export-allele` (counted allele = `EFFECT_ALLELE`, checked for every column); `--freq`; `--missing`; variant QC table; run summary |

Every check stops the run on failure.

## Parameters

| Parameter | Default | Note |
|---|---|---|
| `pgen_root` | required | `<root>/chrom-N/postproc-pgen/dragen.{pgen,pvar,psam}` (AggV3 chromosome-level bi-allelic PGEN) |
| `pheno_file` | required | `GEL_CM_REGENIE.phenotype.tsv` (`FID IID CM`); every sample is scored |
| `weights_p5e8`, `weights_p5e7`, `weights_p5e6` | required (or `weights_dir`) | one weight file per cut-off; on CloudOS pick each file as a data item (virtual folders cannot be selected). Each file must be named `PRS_weights_p<cut-off>.tsv`, so a file given under the wrong cut-off stops the run |
| `weights_dir` | alternative | directory holding all three `PRS_weights_p<cut-off>.tsv`; not together with the per-file parameters |
| `cutoffs` | `5e-8,5e-7,5e-6` | |
| `expected_variants` | `5e-8:148,5e-7:217,5e-6:440` | |
| `expected_samples` | required | Number of samples in `pheno_file`; the run stops if any step has a different number |
| `chromosomes` | `1-22` | a subset marks the run as incomplete in the run summary |
| `outdir` | `PRS-Scoring/Results` | |
| `extract_cpus`, `extract_memory` | `2`, `128 GB` | 8 GB failed on chr2, 128 GB completed (see [CloudOS runs](#cloudos-runs-gel-cm-cohort)); values in between are untested |
| `score_cpus`, `score_memory` | `4`, `16 GB` | |
| `plink2_image` | `ghcr.io/shiyuzhang0522/gel-gwas-regenie-plink2:alpha7-20260808` | |

## Outputs (`<outdir>/`)

| Folder | Files |
|---|---|
| `scores/` | `PRS_scores.tsv` (`IID`, `PRS_p5e-8`, `PRS_p5e-7`, `PRS_p5e-6`, `ALLELE_CT_p*`); plink2 `.sscore` and `.sscore.vars` |
| `genotypes/` | `PRS_variants_GT.raw` (effect-allele counts, `NA` = missing); merged `PRS_variants.{pgen,pvar,psam}` |
| `qc/` | `variant_qc.tsv` (GEL effect-allele frequency next to `freq` and `freq_geno`, missingness), `run_summary.tsv`, `.afreq`, `.vmiss`, `.smiss`, logs |
| `prep/` | score files, `union_variants.tsv`, `keep.txt`, `expected_counts.tsv`, `weights.sha256` |
| `pipeline_info/` | Nextflow trace, report, timeline |

Per-sample files are individual-level data and stay inside CloudOS.

## Local test (synthetic data, 2026-12-11)

Run with Nextflow 26.04.6 and PLINK v2.0.0-b.1.4 (bioconda, osx-arm64), `-profile local_test`, on synthetic AggV3-like data: 3 chromosomes (chr2 without weighted variants), 300 genotyped samples, 250 in the phenotype file, 3% missing genotypes, 12 weighted variants (6 with `EFFECT_ALLELE` = REF, 6 = ALT, one indel), nested 4 / 8 / 12 variants with different weights per cut-off.

| Check against an independent calculation | Result |
|---|---|
| Three scores, 250 samples, mean-imputed | max absolute difference 5.0e-06 (plink2 prints 6 significant digits) |
| Same, if missing genotypes were dropped | differences up to 0.65 (confirms mean imputation) |
| Genotype export, 3,000 cells | 0 differ from the effect-allele count |
| GEL effect-allele frequency | max absolute difference 4.9e-07 |

Seven failure tests each stopped the run with the intended message: wrong expected variant count; `EFFECT_ALLELE` not REF/ALT; alleles swapped in one file; weighted variant absent from the genotypes; wrong expected sample count; phenotype sample not genotyped; non-numeric weight.

Weight input modes (2026-12-11): the three per-file parameters with each file in its own folder (as CloudOS stores uploads) gave scores byte-identical to `weights_dir`, and the same hand-calculation agreement. The run stopped, as intended, when both modes were given, when one file was missing, when a file did not exist, and when the 5e-7 file was given as `weights_p5e8`.

Not covered locally: the container's plink2 build (alpha7, 2026-08-08) and AWS Batch staging of the chromosome-level files.

## CloudOS runs (GEL CM cohort)

| Date | Analysis ID | Revision | Change | Result |
|---|---|---|---|---|
| 2026-12-11 | `6b1c037568bb871b09fed217` | `bf7b896` | defaults at that revision (`extract_memory = 8 GB`) | Failed: `EXTRACT (chr2)` plink2 `Out of memory` at `--memory 6963`, exit status 2 (not retried). PREP and 10 EXTRACT tasks had completed |
| 2026-12-12 | `6b1ca99be010458004e3583d` | `bf7b896` | `extract_memory = 128 GB` | Complete: 24 tasks (PREP, 22 EXTRACT, SCORE), 0 failed, 0 retried; 12 min 15 s |

Output content checks (`qc/run_summary.tsv`, `qc/variant_qc.tsv`) are recorded separately once reviewed.

## References

- PLINK 2.0: [--score](https://www.cog-genomics.org/plink/2.0/score), [--export / --pmerge-list](https://www.cog-genomics.org/plink/2.0/data), [--freq / --missing](https://www.cog-genomics.org/plink/2.0/basic_stats), [sample ID files](https://www.cog-genomics.org/plink/2.0/filter)
- GEL: [AggV3 data structure and locations](https://re-docs.genomicsengland.co.uk/aggv3_data_overview/)
