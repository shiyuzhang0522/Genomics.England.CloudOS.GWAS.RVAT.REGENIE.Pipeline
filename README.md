# 🧬 GWAS, rare-variant tests and PRS on Genomics England CloudOS

Nextflow workflows, scripts and containers for analysing **Genomics England (GEL) AggV3 whole-genome sequencing data** on **CloudOS**, with a step-by-step guide for each analysis.

> [!IMPORTANT]
> **You need access granted by Genomics England before you can use this repository on GEL data.**
> - **Research Environment (RE):** apply through the [Genomics England Research Network](https://www.genomicsengland.co.uk/join-us).
> - **CloudOS:** needs a **separate registration** with GEL ([how to request it](https://re-docs.genomicsengland.co.uk/cloudos/)).
>
> This repository contains **code and documentation only**: no participant data, and no access to any. All sample IDs in the examples are made up.

## Which track do I need?

| Track | Question it answers | Method | Code | Guide |
|---|---|---|---|---|
| **A. GWAS** | Which single variants are associated with the trait? | REGENIE Steps 1 and 2 | [`gwas/`](gwas/) | [docs/GWAS.md](docs/GWAS.md) |
| **B. RVAT** | Do rare variants in a gene or region, taken together, affect the trait? | REGENIE set-based tests (burden, SKAT-O, ACAT) | [`rvat/`](rvat/) | [docs/RVAT.md](docs/RVAT.md) |
| **C. PRS** | What is each participant's polygenic score, from weights estimated elsewhere? | PLINK2 `--score` | [`prs/`](prs/) | [docs/PRS.md](docs/PRS.md) |

Track B needs the REGENIE Step 1 LOCO predictions, so **for RVAT alone, first run GWAS steps 1–4** (step 5 is not needed). Track C is independent of both.

## Overview

<p align="center">
  <img src="docs/figures/overview.svg" width="100%" alt="Overview of the three tracks inside the GEL CloudOS environment. Track A, GWAS: shared QC, LD pruning, Step 1 genotypes, REGENIE Step 1, REGENIE Step 2, giving an association result per variant. Track B, RVAT: VEP annotation, masks for coding genes, cCREs and ncRNAs, then set-based tests that also use the LOCO predictions from REGENIE Step 1, giving a result per gene or region. Track C, PRS: check weights, extract variants, score, giving a score per participant.">
</p>

Read each row from left to right. The one link between tracks is the **LOCO file**: REGENIE Step 1 (A 04) must finish before the rare-variant tests (B 03).

## Quick start

1. **Prepare:** get access, fork this repository, and put your cohort files in the expected formats: [docs/SETUP.md](docs/SETUP.md).
   For another trait or cohort, read [Adapting to your study](#adapting-to-your-study) first.
2. **Open the guide** for your track and follow the numbered steps. Folder numbers are the running order.
3. **Launch** each Nextflow step from a deployment branch: [how to launch](docs/SETUP.md#4-launch-a-workflow-on-cloudos).
4. **Check** each step's outputs before starting the next; every step in the guides ends with what to check.
5. **If something fails:** [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Agent skill

Using Claude? This repository includes a skill, [`gel-cloudos-guide`](.claude/skills/gel-cloudos-guide/SKILL.md), that teaches it to guide you: choose a track, prepare the inputs, launch each step, check the outputs and avoid the common mistakes.

1. Clone your fork **outside** the GEL environment and open the folder in [Claude Code](https://claude.com/claude-code). The skill is found automatically.
2. Ask in your own words, for example: *"Help me run a GWAS on GEL CloudOS. What do I need first?"* Or type `/gel-cloudos-guide`.

With another AI agent, ask it to read `.claude/skills/gel-cloudos-guide/SKILL.md` first.

> [!WARNING]
> **Never give an AI agent participant-level data**, sample IDs, or anything copied out of the GEL environment. The agent only needs this repository's code and guides. Check Genomics England's current rules before using any AI tool in your project.

## Repository map

```text
gwas/                       Track A
  01_shared_qc/               high-quality common SNPs, per chromosome
  02_ld_pruning/              LD-pruned marker lists
  03_step1_genotypes/         extract + merge into one genotype set (interactive)
  04_regenie_step1/           whole-genome regression -> LOCO predictions
  05_regenie_step2/           single-variant association
rvat/                       Track B
  01_vep_annotation/          VEP fields per variant, merged by chromosome
  02_masks/                   coding/  ccre/  ncrna/
  03_association/             coding/  ccre/  ncrna/
prs/                        Track C
containers/                 Dockerfiles: plink2, regenie, vep_extractor
tools/                      make_deploy_branch.sh
.claude/skills/             agent skill: gel-cloudos-guide
docs/                       guides, setup, troubleshooting, old file names
```

Every Nextflow folder contains one `main.nf` and one `nextflow.config`. Files were renamed in December 2026; to trace an earlier run or log, see [docs/FILE_NAMES.md](docs/FILE_NAMES.md).

## Adapting to your study

The worked example is **cutaneous melanoma (`CM`, binary trait)**. Treat the scripts as templates to adapt, not as a black box.

**What must change?**

| Your study | GWAS and RVAT | PRS |
|---|---|---|
| Another **binary** trait, same 23 covariates | **No code edits:** keep the phenotype column header `CM` and code it 0/1/NA. Outputs will still be labelled `CM`, so record the real trait | Set your own cut-offs and counts: [PRS guide](docs/PRS.md#other-cut-offs-or-a-single-weight-file) |
| Other covariates | Edit `--catCovarList` in every REGENIE `main.nf`, and the 25-column header check in `rvat/03_association/*/main.nf` | Not used |
| A **quantitative** trait | Not supported as written: `--bt`, the Firth options and the RVAT 0/1/NA check are fixed. In Steps 1 and 2 and RVAT, replace `--bt` with REGENIE's `--qt`, and remove the Firth options and `--pThresh`; relax the RVAT check; then rerun Step 1. Untested here | Works; interpret the weights on their own scale |
| Another tissue's regulatory elements | The cCRE class is **melanocyte-specific**. Supply your own BED in the [same format](docs/RVAT.md#22-melanocyte-ccre); outputs keep the `Melanocyte` label | Not used |

To find every line to edit:

```bash
grep -nE -- '--phenoCol|CM GEL|_CM[.]|--bt|--firth|--approx|--pThresh|--catCovarList|NF!=' gwas/0[45]*/main.nf gwas/05*/interactive/*.sh rvat/03_association/*/main.nf
```

**Also keep in mind**

- **Autosomes only:** chromosomes 1–22.
- **New regions or gene annotations:** reconsider the cCRE/exon reference, coordinate conventions, transcript-selection rules, score thresholds and the chromosome 16 exclusion. An exception made for our reference may not apply to yours.
- **Record for each run:** the commit (*Revision* in CloudOS), Nextflow version, container tags (and digests where available), input dataset and reference versions, every parameter, final resources, the analysis ID, the cohort definition, mask-builder logs, and the Step 1 model used for each Step 2 run.
- **Data privacy:** per-sample outputs, logs and mask lists may contain participant or controlled-data identifiers. Keep them inside the GEL environment and export only aggregate results through the airlock.

## Contact and licence

Questions or ideas? Contact **Shelley (Shiyu Zhang)** at [shiyuzhang0522@gmail.com](mailto:shiyuzhang0522@gmail.com), or [open an issue](https://github.com/shiyuzhang0522/Genomics.England.CloudOS.GWAS.RVAT.REGENIE.Pipeline/issues/new).

Code: [MIT licence](LICENSE). Access to GEL data is governed separately by Genomics England.
