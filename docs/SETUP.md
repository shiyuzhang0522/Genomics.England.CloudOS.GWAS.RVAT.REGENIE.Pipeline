# Setup: inputs, software and launching on CloudOS

[← Back to the main README](../README.md)

Read this once before starting any track.

1. [What you need](#1-what-you-need)
2. [Input files and formats](#2-input-files-and-formats)
3. [Software and containers](#3-software-and-containers)
4. [Launch a workflow on CloudOS](#4-launch-a-workflow-on-cloudos)
5. [Run an interactive step](#5-run-an-interactive-step)

## 1. What you need

**Access, granted by Genomics England.** Nothing in this repository gives access to data, and the workflows cannot be run on GEL data without it.

| Access | How to get it |
|---|---|
| **Research Environment (RE)** | Apply to join the Genomics England Research Network ([join us](https://www.genomicsengland.co.uk/join-us)). Registration includes information-governance training; see [Accessing the RE](https://re-docs.genomicsengland.co.uk/access/) |
| **CloudOS** | **Registered separately from the RE:** contact GEL to request it ([GEL CloudOS guide](https://re-docs.genomicsengland.co.uk/cloudos/)). The CloudOS application documentation is also available on request, through the GEL Service Desk |

You also need:

- Access to AggV3 in CloudOS, and a workspace that can run Nextflow jobs.
- The input files below. **This repository does not create them:**

| Input | GWAS | RVAT | PRS |
|---|:---:|:---:|:---:|
| AggV3 chromosome PGENs | ✓ | ✓ | ✓ |
| Phenotype file | ✓ | ✓ | ✓ |
| Covariate file | ✓ | ✓ | |
| Site-QC variant lists | ✓ | ✓ | |
| Sample keep file | ✓ | | |
| gnomAD exclusion lists | | ✓ | |
| Functional-annotation shard manifest, with its VCF and index files | | ✓ | |
| Reference files: Ensembl gene and exon tables, melanocyte cCRE BED, GERP and JARVIS bigWigs | | ✓ | |
| Weight files | | | ✓ |

Cohort definition, ancestry and relatedness decisions, and phenotype derivation are not automated here. A short recipe for the site-QC lists is [below](#site-qc-and-exclusion-lists).

## 2. Input files and formats

**All sample and variant IDs shown below are made up, not real data.**

### Genotypes

All tracks read the AggV3 chromosome-level bi-allelic PGENs ([GEL docs](https://re-docs.genomicsengland.co.uk/aggv3_data_overview/)). On CloudOS they are under *Added Catalog Data → GEL Germline DRAGEN 3.7.8*:

```text
357851407625-germline-aggregate-v3/data/euw2-dragen-igg-20250430075006-msvcf-version-1/data/chrom-msvcf/
```

Use the `chrom-msvcf` folder as `pgen_root`. The workflows expect this layout below it, for `N` = 1 to 22:

```text
<pgen_root>/chrom-N/postproc-pgen/dragen.pgen
<pgen_root>/chrom-N/postproc-pgen/dragen.pvar
<pgen_root>/chrom-N/postproc-pgen/dragen.psam
```

The three files must describe the same dataset. The workflows expect `.pvar`, not `.pvar.zst`.

### Variant IDs

IDs are `chrN:POS:REF:ALT`, exactly as in the PVAR. Do not add a `DRAGEN:` prefix, and do not rewrite IDs separately in masks and lists.

```text
chr21:10000001:A:G
chr21:10000002:C:T
```

### Site-QC and exclusion lists

```text
<variant_list_dir>/chrN.PASS_or_LowMLSQ.variant_ids.txt
<gnomad_exclude_dir>/chrN.variant.list               # RVAT only
```

One PVAR variant ID per line, no header.

- **Site-QC list:** variants with `FILTER = PASS` or `LowMLSQ`. For RVAT, do not pre-filter it to common variants. To make the 22 lists in an [interactive session](#5-run-an-interactive-step), four chromosomes at a time:

  ```bash
  export PGEN_ROOT=/PATH/chrom-msvcf OUT=/PATH/site_QC_lists; mkdir -p "$OUT"
  seq 1 22 | xargs -P 4 -I{} sh -c 'awk -F"\t" "/^#CHROM/{for(i=1;i<=NF;i++) c[\$i]=i; next} !/^#/ && (\$c[\"FILTER\"]==\"PASS\" || \$c[\"FILTER\"]==\"LowMLSQ\") {print \$c[\"ID\"]}" "$PGEN_ROOT/chrom-{}/postproc-pgen/dragen.pvar" > "$OUT/chr{}.PASS_or_LowMLSQ.variant_ids.txt"'
  wc -l "$OUT"/chr*.txt
  ```

  This is the rule used in our analysis. In effect it removes only `LowGTR` variants (genotyping rate below 0.9). We keep `LowMLSQ` because GEL reports that it also flags sites of good quality. The two flags do not occur together: GEL applies `LowMLSQ` only to variants that pass `LowGTR` ([AggV3 site QC](https://re-docs.genomicsengland.co.uk/aggv3_site_qc/)).
- **gnomAD exclusion list:** variants with gnomAD joint NFE AF > 0.01. The same lists are used at every tested AAF threshold. A file may be empty, but it must exist for each selected chromosome.

### Phenotype file

**Tab-separated** (the PRS workflow requires tabs), exactly these columns: `0` = control, `1` = case, `NA` = missing.

```text
FID IID CM
sample001 sample001 0
sample002 sample002 1
sample003 sample003 NA
```

FID and IID must match the genotype sample IDs: compare with the first lines of `dragen.psam`. Use the same cohort in REGENIE Steps 1 and 2.

### Covariate file

**25 columns**, one row per sample:

```text
FID IID genetic_sex study_source year_of_birth PC1 ... PC20
```

`genetic_sex` and `study_source` are categorical (`--maxCatLevels 30`); year of birth and the PCs are quantitative. All columns are used. The RVAT workflows check this exact header; they do not check the covariates or the cohort for you.

> **Different covariates?** The GWAS steps do not check the header. Any other category coded as numbers (batch, site) would be fitted as a **quantitative** variable without an error, unless you add it to `--catCovarList`.

### Sample keep file (GWAS shared QC)

FID and IID pairs, **without a header** (a header line would be counted as a sample and stop the run):

```text
sample001 sample001
sample002 sample002
```

To make it from the phenotype file:

```bash
awk -F'\t' 'NR>1 {print $1"\t"$2}' /PATH/GEL_CM_REGENIE.phenotype.tsv > /PATH/GEL_CM_REGENIE.keep.txt
```

### Reference files (RVAT only)

**Prepare these yourself and upload them to your CloudOS project before you start.** They are not in this repository.

| File the scripts expect | Needed for | Where to look |
|---|---|---|
| `Ensembl114_GRCh38_gene_coordinates.tsv` | Coding masks | Ensembl release 114 (columns in [RVAT 2.1](RVAT.md#21-protein-coding)) |
| `ENCODE4.Epidermal.Melanocyte.cCREs.chr1-22.bed` | cCRE masks | ENCODE4 cCREs, restricted to your cell type (columns in [RVAT 2.2](RVAT.md#22-melanocyte-ccre)) |
| `Ensembl116.GRCh38.autosomal.ncRNA_pseudogene.gene_union_exons.merged.tsv` | ncRNA masks | Ensembl release 116 (columns in [RVAT 2.3](RVAT.md#23-ncrna--pseudogene-exons)) |
| `gerp_conservation_scores.homo_sapiens.GRCh38.bw` | cCRE and ncRNA masks | [Ensembl Compara conservation scores](https://ftp.ensembl.org/pub/release-114/compara/conservation_scores/). **Use the mammals set**, as we did (`91_mammals` in release 114); the amniotes folder has a file with the **same name** but different scores |
| `jarvis.bw` | cCRE and ncRNA masks | [JARVIS](https://github.com/astrazeneca-cgr-publications/JARVIS) ([Vitsios et al. 2021](https://doi.org/10.1038/s41467-021-21790-4)), GRCh38, as bigWig |
| `chrN.variant.list` | Association | [gnomAD](https://gnomad.broadinstitute.org/downloads) joint NFE AF > 0.01, with IDs converted to the PVAR format |

Record the version and checksum of each file with your results.

### PRS weight files

See [docs/PRS.md](PRS.md#step-1-prepare-the-weight-files).

## 3. Software and containers

The workflows use Nextflow DSL2. Shared QC, LD pruning and PRS have been run on CloudOS with Nextflow `24.04.4`; the RVAT association configurations declare `>=22.10.0`. Record the version your run actually used.

**Batch containers** (public, GitHub Container Registry; Dockerfiles in [`containers/`](../containers/)):

| Image | Used by | Dockerfile |
|---|---|---|
| `ghcr.io/shiyuzhang0522/gel-gwas-regenie-plink2:alpha7-20260808` | Shared QC, LD pruning, PRS | [`containers/plink2/`](../containers/plink2/Dockerfile) |
| `ghcr.io/shiyuzhang0522/regenie:4.1.2` | REGENIE Steps 1 and 2 (GWAS and RVAT) | [`containers/regenie/`](../containers/regenie/Dockerfile) |
| `ghcr.io/shiyuzhang0522/gel-vep-extractor:v1.1.0` | VEP annotation extraction | [`containers/vep_extractor/`](../containers/vep_extractor/Dockerfile) |

**Interactive steps** need these tools in the session:

| Step | Needs |
|---|---|
| Step 1 genotypes (extract, merge) | PLINK2, Bash |
| Interactive GWAS alternative | REGENIE 4.1.2 |
| VEP merge by chromosome | Bash >= 4.3, GNU utilities |
| cCRE / ncRNA score extraction | bedtools, `bigWigToBedGraph` (both in the VEP image) |
| Coding masks | Python >= 3.10, numpy, pandas, **pyarrow** |
| cCRE / ncRNA masks | R with `data.table` and `optparse` |

No container is configured for the mask builders; [section 5](#5-run-an-interactive-step) has one conda command that installs all of these tools. The helper scripts are written for a CloudOS Linux session, not an unmodified macOS shell.

## 4. Launch a workflow on CloudOS

These steps apply to every Nextflow folder in this repository.

### 4.1 Create a deployment branch

**First, fork this repository** on GitHub and clone your fork: you need to push branches, and you may need to edit code. Commit any edits before the next step.

CloudOS needs `main.nf` and `nextflow.config` at the **root** of the branch it imports, while here each workflow has its own folder. A *deployment branch* is a copy of the repository with one workflow's two files also placed at the root. Create it with:

```bash
bash tools/make_deploy_branch.sh gwas/01_shared_qc deploy/gwas-shared-qc
```

The script works on your last commit, does not touch your current branch, never pushes, and prints the push command. Edit code only in the workflow's folder on `main`, never on the deployment branch.

| Workflow folder | Suggested branch |
|---|---|
| `gwas/01_shared_qc` | `deploy/gwas-shared-qc` |
| `gwas/02_ld_pruning` | `deploy/gwas-ld-pruning` |
| `gwas/04_regenie_step1` | `deploy/gwas-regenie-step1` |
| `gwas/05_regenie_step2` | `deploy/gwas-regenie-step2` |
| `rvat/01_vep_annotation` | `deploy/rvat-vep-annotation` |
| `rvat/03_association/coding` | `deploy/rvat-coding` |
| `rvat/03_association/ccre` | `deploy/rvat-ccre` |
| `rvat/03_association/ncrna` | `deploy/rvat-ncrna` |
| `prs` | `deploy/prs` |

### 4.2 Import and run

1. **Import the pipeline.** *Pipelines & Tools → New → Nextflow*: enter **your fork's** URL **without** `/tree/...`. Under *Advanced*, set **Main file** = `main.nf` and **Version** = the deployment branch.
2. **Set the launch options.** Nextflow `24.04.4`, Profile empty, Parameter setup *Custom*.
3. **Add the parameters.** The guides list them as `--name value`; in the form, enter the name **without** `--`. Pick inputs as **data items** (catalog data, or files in your project). Type plain text only for values such as `outdir`. Replace every `/PATH/...` placeholder.
4. **Choose the project and run.** On the Monitor page, check that **Revision** shows the commit you expect, and record the analysis ID.
5. **If a task fails,** open *View log*: the message names the failed task and its exit status. Clone the analysis to rerun with changed parameters.

**Files or folders?** Some parameters take one file, others a folder that holds one file (or sub-folder) per chromosome:

| Folder parameter | Must directly contain |
|---|---|
| `pgen_root` | `chrom-1/` … `chrom-22/` (the AggV3 catalog folder, which can be picked as it is) |
| `variant_list_dir`, `gnomad_exclude_dir` | one list per chromosome |
| `hq_pgen_root` | `chr1/` … `chr22/` from shared QC |
| `mask_dir` | see the [RVAT guide](RVAT.md#24-mask-files-and-where-to-point-mask_dir) |

A *virtual folder* made in the CloudOS interface cannot be picked, because it only groups files on screen. **What worked for us:** create or copy the files in an interactive session, save them, then choose **that session's results folder** as the input. Check that the folder you pick directly contains the files in the table.

### 4.3 Good practice

- Use a different `outdir` for each step and each run.
- Paths under `/home/vscode/session_data/...` exist only inside an interactive session. Move interactive outputs into CloudOS storage before using them as batch inputs, and do not invent bucket paths.
- CloudOS supplies the executor, queue and work directory. The VEP configuration also sets `awsbatch`, `eu-west-2` and `workDir = 'work'` itself; check that CloudOS applies the right workspace settings.
- `-resume` works only while the earlier cache and work directory still exist ([Nextflow: caching and resuming](https://www.nextflow.io/docs/latest/cache-and-resume.html)). Save failed-task logs before cleaning up.

### 4.4 Outside CloudOS

With your own Nextflow setup:

```bash
nextflow run <workflow_folder>/main.nf -c <workflow_folder>/nextflow.config --parameter value
```

Most workflows have a `docker` profile for local use; there is no `cloudos` profile, because CloudOS supplies its own settings. Do not use `-C`, which discards other configuration. See the Nextflow pages on [configuration](https://www.nextflow.io/docs/latest/config.html) and the [command line](https://www.nextflow.io/docs/latest/cli.html).

## 5. Run an interactive step

Steps marked *interactive* are scripts you run yourself in a CloudOS session.

1. Request a **VS Code** interactive session in CloudOS and mount the inputs. Then install the tools once per session:

   ```bash
   conda create -y -n gel_tools --override-channels -c conda-forge -c bioconda regenie=4.1.2 plink2 bedtools ucsc-bigwigtobedgraph "python>=3.10" numpy pandas pyarrow r-base r-data.table r-optparse
   ```

   ```bash
   conda activate gel_tools
   ```

   We used a conda environment in a VS Code session too. This exact package list has been checked to resolve for Linux, but has not been run on CloudOS. Its PLINK2 version can differ from the batch container's, so record `plink2 --version`.
2. Clone your fork and run commands **from its root folder**.
3. Compare the script's path block with your mounts. **Several scripts have fixed paths:** they take no path arguments, so mount the inputs where the script expects them, or edit the paths in your own copy. Most scripts look for mounted data under `/home/vscode/session_data/filesystems/`.
4. **Between two interactive steps,** a script often writes to `/home/vscode/session_data/<folder>` while the next one reads `/home/vscode/session_data/filesystems/<folder>`. Save the folder to storage and mount it again, or edit the path.
5. Save the outputs to CloudOS storage before the session ends.
