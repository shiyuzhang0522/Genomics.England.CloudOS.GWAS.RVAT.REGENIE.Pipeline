# 🧬 GWAS, rare-variant tests and PRS on Genomics England CloudOS

Ready-to-use Nextflow workflows and containers for analysing **Genomics England (GEL) AggV3 whole-genome sequencing data** on **CloudOS**.

This repository shows how to run three analyses:

| Track | Question it answers | Tools | Guide |
|---|---|---|---|
| **A. GWAS** | Which single variants are associated with the trait? | PLINK2, REGENIE | [docs/GWAS.md](docs/GWAS.md) |
| **B. RVAT** | Do rare variants in a gene or region, taken together, affect the trait? | VEP, REGENIE set-based tests | [docs/RVAT.md](docs/RVAT.md) |
| **C. PRS** | What is each participant's polygenic score, from weights estimated elsewhere? | PLINK2 `--score` | [docs/PRS.md](docs/PRS.md) |

Everything is shown with a **worked example: cutaneous melanoma (`CM`, binary trait)**. Phenotype names, covariates and some thresholds are specific to that study: treat the scripts as templates to adapt, not as a black box.

```mermaid
flowchart TB
  IN[AggV3 chromosome PGENs<br/>+ site-QC lists<br/>+ phenotype / covariates]
  IN --> A1[QC + LD pruning] --> A2[REGENIE Step 1<br/>LOCO predictions] --> A3[A. GWAS<br/>REGENIE Step 2]
  IN --> A3
  IN --> B1[VEP annotation + masks] --> B2[B. RVAT<br/>REGENIE set-based tests]
  A2 --> B2
  W[PRS weights<br/>via airlock] --> C1[C. PRS<br/>extract + score]
  IN --> C1
```

## Contents

1. [Before you start](#before-you-start)
2. [How to launch a workflow on CloudOS](#how-to-launch-a-workflow-on-cloudos)
3. [Track A: GWAS](#track-a-gwas)
4. [Track B: RVAT](#track-b-rvat)
5. [Track C: PRS](#track-c-prs)
6. [Lessons learned on GEL CloudOS](#lessons-learned-on-gel-cloudos)
7. [Adapting to your study](#adapting-to-your-study)
8. [Contact and licence](#contact-and-licence)

---

## Before you start

**You need**

- A GEL CloudOS account and access to AggV3 ([GEL CloudOS guide](https://re-docs.genomicsengland.co.uk/cloudos/)).
- Your own cohort files: a phenotype file, a covariate file, and per-chromosome site-QC variant lists. These are **not** created by this repository.

**Genotypes.** All tracks read the AggV3 chromosome-level bi-allelic PGENs ([GEL docs](https://re-docs.genomicsengland.co.uk/aggv3_data_overview/)). On CloudOS they are under *Added Catalog Data → GEL Germline DRAGEN 3.7.8*:

```text
357851407625-germline-aggregate-v3/data/euw2-dragen-igg-20250430075006-msvcf-version-1/data/chrom-msvcf/
  chrom-N/postproc-pgen/dragen.{pgen,pvar,psam}
```

Use the `chrom-msvcf` folder as `pgen_root`.

**Variant IDs** are `chrN:POS:REF:ALT`, exactly as in the PVAR (e.g. `chr21:10000001:A:G`). Do not add a `DRAGEN:` prefix.

**Phenotype and covariates** (whitespace-delimited; IDs below are synthetic):

```text
FID        IID        CM          # 0 = control, 1 = case, NA = missing
sample001  sample001  0
```

```text
FID IID genetic_sex study_source year_of_birth PC1 ... PC20    # 25 columns
```

**Containers** (public, on GitHub Container Registry; Dockerfiles in [`containers/`](containers/)):

| Image | Used by |
|---|---|
| `ghcr.io/shiyuzhang0522/gel-gwas-regenie-plink2:alpha7-20260808` | QC, pruning, PRS |
| `ghcr.io/shiyuzhang0522/regenie:4.1.2` | REGENIE Steps 1 and 2 |
| `ghcr.io/shiyuzhang0522/gel-vep-extractor:v1.1.0` | VEP annotation extraction |

More detail on software and environments: [docs/REFERENCE.md](docs/REFERENCE.md).

---

## How to launch a workflow on CloudOS

The same steps apply to every Nextflow workflow in this repository.

1. **Use a deployment branch.** CloudOS needs `main.nf` and `nextflow.config` at the **root** of the branch it imports. In this repository the code lives in sub-folders, so each workflow is deployed from a branch that copies its two files to the root (example: `deploy/prs-scoring`). Keep the canonical code in its folder on `main`.
2. **Import the pipeline.** *Pipelines & Tools → New → Nextflow*: enter the repository URL **without** `/tree/...`. Under *Advanced*, set **Main file** = `main.nf` and **Version** = the deployment branch.
3. **Set the launch options.** Nextflow `24.04.4`, Profile empty, Parameter setup *Custom*.
4. **Add parameters.** Names without `--`. Pick inputs as **data items**: catalog data (AggV3) or files in your project. Type plain text only for values such as `outdir`.
5. **Choose the project and run.** On the Monitor page, check that **Revision** shows the commit you expect, and record the analysis ID.
6. **If a task fails,** open *View log*: the message names the failed task and its exit status. Clone the analysis to rerun with changed parameters.

---

## Track A: GWAS

```text
Shared QC → LD pruning → extract + merge (interactive) → REGENIE Step 1 → REGENIE Step 2
```

| Step | Entry script | Output |
|---|---|---|
| 1. Shared QC | [`01_shared_QC/main.nf`](01_shared_QC/main.nf) | High-quality common SNPs per chromosome |
| 2. LD pruning | [`02_LD_pruning/main.nf`](02_LD_pruning/main.nf) | Pruned marker lists |
| 3. Extract + merge | `02_LD_pruning/01_*.sh`, `02_*.sh` (interactive) | Genome-wide Step 1 genotypes |
| 4. REGENIE Step 1 | [`Step.1.REGENIE/main.nf`](Step.1.REGENIE/main.nf) | `GEL_CM_REGENIE_step1_1.loco` |
| 5. REGENIE Step 2 | [`Step.2.GWAS/main.nf`](Step.2.GWAS/main.nf) | `chrN.GEL_CM_REGENIE_step2_CM.regenie.gz` |

Example settings: binary trait with Firth correction (`--bt --firth --approx --firth-se`), `--minMAC 20`.

👉 Full guide, parameters and outputs: **[docs/GWAS.md](docs/GWAS.md)**

---

## Track B: RVAT

```text
VEP annotation → masks (coding / cCRE / ncRNA) → pilot (1 task) → full REGENIE set-based run
```

| Region class | Masks | Association entry script |
|---|---|---|
| Protein-coding genes | `pLoF_only`, `pLoF_Dmis`, `Missense`, `Synonymous` | [`RV-protein-coding.main.nf`](WGS-RV-pipeline/RV-protein-coding/RV-protein-coding.main.nf) |
| Melanocyte cCREs | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` | [`RV-cCRE.main.nf`](WGS-RV-pipeline/RV-cCRE/RV-cCRE.main.nf) |
| ncRNA / pseudogene exons | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` | [`RV-ncRNA/main.nf`](WGS-RV-pipeline/RV-ncRNA/main.nf) |

Example settings: AAF thresholds 0.01 / 0.001 / 0.0001; SKAT-O and ACAT tests; gnomAD NFE AF > 0.01 excluded. It needs the Step 1 LOCO file from Track A.

👉 Full guide, mask formats and outputs: **[docs/RVAT.md](docs/RVAT.md)**

---

## Track C: PRS

```text
weights (via airlock) → PREP (checks) → EXTRACT (per chromosome, parallel) → SCORE
```

- **Input:** one weight file per P-value cut-off (variant ID, effect allele, weight).
- **Output:** one score per weight file for every sample, plus effect-allele genotypes of all weighted variants.
- **Deployment branch:** `deploy/prs-scoring`.

👉 Full guide: **[docs/PRS.md](docs/PRS.md)**; technical details: [`PRS-scoring/README_PRS_scoring.md`](PRS-scoring/README_PRS_scoring.md)

---

## Lessons learned on GEL CloudOS

Problems we actually ran into, so you don't have to.

| Problem | Cause | What to do |
|---|---|---|
| *"We could not fetch the repository configuration data"* when importing | The branch has no `main.nf` / `nextflow.config` at its root | Import a deployment branch and set *Main file* and *Version* under *Advanced* |
| A folder cannot be picked as a data item | CloudOS "virtual folders" only group files in the interface | Pick each file as its own data item (the PRS workflow has one parameter per weight file) |
| Batch tasks cannot find an input | `/home/vscode/session_data/...` paths exist only inside an interactive session | Use data items, or files saved to the project |
| plink2 `Error: Out of memory` (exit status 2) on a large chromosome | plink2 loads the whole chromosome's variant list first; exit 2 is not retried automatically | Raise the task memory (e.g. `extract_memory` in the PRS workflow) |
| LD-pruning combine step fails although all 22 chromosomes succeeded | Its `find -type f` check misses Nextflow's staged symlinks | Check the chromosome outputs and combine the lists manually ([docs/GWAS.md](docs/GWAS.md)) |
| Coding masks: chromosome 16 coordinate error | One gene (ENSG00000310590) is missing from the shared coordinate reference | Use the `chr16fix` mask builder ([docs/RVAT.md](docs/RVAT.md)) |
| A per-chromosome loop takes hours in an interactive session | Reading AggV3 files is I/O-bound | Run chromosomes in parallel (Nextflow, or several jobs at once) |

More symptoms and fixes: [docs/REFERENCE.md](docs/REFERENCE.md#troubleshooting-table).

---

## Adapting to your study

- **Hard-coded in the example:** the phenotype name `CM`, the binary-trait flags, the 25-column covariate set, output names and some thresholds. Change them in your own fork, then validate.
- **Autosomes only:** chromosomes 1–22.
- **For reproducibility, record:** the commit (shown as *Revision* in CloudOS), the Nextflow version, container tags, every parameter, the analysis ID, and the cohort definition.
- **Data privacy:** per-sample outputs and logs may contain participant identifiers. Keep them inside the GEL environment and export only aggregate results through the airlock.

---

## Contact and licence

Questions or ideas? Contact **Shelley (Shiyu Zhang)** at [shiyuzhang0522@gmail.com](mailto:shiyuzhang0522@gmail.com), or [open an issue](https://github.com/shiyuzhang0522/Genomics.England.CloudOS.GWAS.RVAT.REGENIE.Pipeline/issues/new).

Code: [MIT licence](LICENSE). Access to GEL data is governed separately by Genomics England.
