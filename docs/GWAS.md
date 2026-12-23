# Track A: GWAS with REGENIE

[← Back to the main README](../README.md) · Before you start: [Setup](SETUP.md)

A single-variant GWAS on AggV3 WGS data in five steps. The worked example is cutaneous melanoma (`CM`, binary).

<p align="center">
  <img src="figures/gwas.svg" width="100%" alt="GWAS in two parts. Part one models the polygenic background with common, independent SNPs: shared QC, LD pruning, Step 1 genotypes, then REGENIE Step 1, which gives LOCO predictions. Part two, REGENIE Step 2, uses those predictions to test every variant that passed site QC and has a minor allele count of at least 20, one task per chromosome.">
</p>

**Why two genotype sets?** REGENIE Step 1 fits a whole-genome model of the trait from a modest set of roughly independent common SNPs. Step 2 then tests every variant, using the Step 1 predictions to account for polygenic background and relatedness. LOCO (leave one chromosome out) predictions omit the chromosome being tested, so a variant's own signal is not adjusted away.

> **Important:** the common-SNP filter and LD pruning are only for Step 1. Step 2, and all of [Track B](RVAT.md), use the **original** AggV3 genotypes and site-QC lists.

| Step | Folder | Runs as | Main output |
|---|---|---|---|
| [1. Shared QC](#step-1-shared-qc) | [`gwas/01_shared_qc/`](../gwas/01_shared_qc/) | Nextflow | High-quality common SNPs per chromosome |
| [2. LD pruning](#step-2-ld-pruning) | [`gwas/02_ld_pruning/`](../gwas/02_ld_pruning/) | Nextflow | Pruned marker lists |
| [3. Step 1 genotypes](#step-3-step-1-genotypes) | [`gwas/03_step1_genotypes/`](../gwas/03_step1_genotypes/) | Interactive | One genome-wide genotype set |
| [4. REGENIE Step 1](#step-4-regenie-step-1) | [`gwas/04_regenie_step1/`](../gwas/04_regenie_step1/) | Nextflow | `GEL_CM_REGENIE_step1_1.loco` |
| [5. REGENIE Step 2](#step-5-regenie-step-2) | [`gwas/05_regenie_step2/`](../gwas/05_regenie_step2/) | Nextflow | `chrN.GEL_CM_REGENIE_step2_CM.regenie.gz` |

Input formats are in [Setup, section 2](SETUP.md#2-input-files-and-formats). Launch every Nextflow step as in [Setup, section 4](SETUP.md#4-launch-a-workflow-on-cloudos).

---

## Step 1. Shared QC

**Purpose.** Keep high-quality common SNPs in the analysis cohort, as raw material for the Step 1 marker set.

**Run** `gwas/01_shared_qc`:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--keep_file /PATH/GEL_CM_REGENIE.keep.txt
--outdir /PATH/run01/shared_QC
```

| Parameter | Default | Meaning |
|---|---|---|
| `pgen_root`, `variant_list_dir`, `keep_file` | required | See [input formats](SETUP.md#2-input-files-and-formats) |
| `maf` | `0.01` | Minimum minor allele frequency |
| `geno` | `0.01` | Maximum variant missingness |
| `hwe` | `1e-15` | HWE threshold, passed as `--hwe <value> 0` |
| `outdir` | `results` | Output folder |

Only A/C/G/T SNPs are kept (`--snps-only just-acgt`). One task per autosome, 4 CPUs and 16 GB each.

**Outputs** in `<outdir>/chrN/`: `chrN.HQ_common.{pgen,pvar,psam,snplist,summary.tsv,log}`

**Check before Step 2**
- All 22 chromosomes finished, each with a log and a summary.
- Sample counts equal your cohort size.
- In every summary, some variants were removed and many remain; no chromosome is out of line for its size.

More detail: [`gwas/01_shared_qc/README.md`](../gwas/01_shared_qc/README.md).

---

## Step 2. LD pruning

**Purpose.** Reduce the common SNPs to a roughly independent marker set. It is separate from Step 1 so that you can try other pruning settings without repeating the QC.

**Run** `gwas/02_ld_pruning`:

```text
--hq_pgen_root /PATH/run01/shared_QC
--window 500kb
--r2 0.2
--outdir /PATH/run01/LD_pruning
```

| Parameter | Default | Meaning |
|---|---|---|
| `hq_pgen_root` | required | Step 1 output; must directly contain `chr1/` to `chr22/` |
| `window` | `500kb` | Pruning window |
| `r2` | `0.2` | Pairwise r² threshold |
| `outdir` | `results` | Output folder |

PLINK2 runs `--indep-pairwise 500kb 0.2`. Each chromosome task uses 4 CPUs and 16 GB; the combine task uses 1 CPU and 2 GB.

**Outputs** in `<outdir>/chrN/`: `chrN.LD_pruned.{prune.in,prune.out,summary.tsv,log}`. The `.prune.in` files list the retained variants.

A final task joins the chromosomes into `REGENIE_step1.LD_pruned.variant_ids.txt` and writes two summary tables, `LD_pruning.all_chr.summary.tsv` and `LD_pruning.genomewide.summary.tsv`.

**Check before Step 3**
- All 22 chromosome tasks and the combine task finished.
- In every summary, retained + removed = input variants.
- `LD_pruning.genomewide.summary.tsv`: the retained total is below 1 million, above which REGENIE Step 1 stops unless forced (`--force-step1`, not recommended by its authors).

More detail: [`gwas/02_ld_pruning/README.md`](../gwas/02_ld_pruning/README.md).

---

## Step 3. Step 1 genotypes

**Purpose.** Pruning gives *lists* of variants, but REGENIE Step 1 needs *genotypes*. Extract the pruned variants per chromosome, then merge them into one genome-wide set.

**Run** in an [interactive session](SETUP.md#5-run-an-interactive-step), in this order. Replace the `/PATH/...` folders with your mounts:

```bash
INPUT_DIR=/PATH/shared_QC PRUNE_DIR=/PATH/LD_pruning OUTPUT_DIR=/PATH/step1_by_chr bash gwas/03_step1_genotypes/01_extract_pruned_variants.sh
```

```bash
INPUT_DIR=/PATH/step1_by_chr OUTPUT_DIR=/PATH/step1_merged bash gwas/03_step1_genotypes/02_merge_chromosomes.sh
```

| Script | Reads | Writes |
|---|---|---|
| Extract | `INPUT_DIR/chrN/chrN.HQ_common.*` (Step 1) and `PRUNE_DIR/chrN/chrN.LD_pruned.prune.in` (Step 2) | `OUTPUT_DIR/chrN/chrN.HQ_pruned.*` |
| Merge | `INPUT_DIR/chrN/chrN.HQ_pruned.*` | `OUTPUT_DIR/REGENIE.Step1.HQ_pruned.*` |

Without these variables, the scripts use our own session paths, listed at the top of each script.

Extraction uses 4 threads; merging uses 8, with chromosome 1 as the base and `--pmerge-list` for chromosomes 2–22.

**Check before Step 4**
- Merged variant count = sum of the per-chromosome counts.
- The sample count is unchanged.
- The merged `.pgen`, `.pvar` and `.psam` share one file name and are saved to CloudOS storage.

---

## Step 4. REGENIE Step 1

**Purpose.** Fit the whole-genome model and write the LOCO predictions used by Step 5 and by [Track B](RVAT.md).

**Run** `gwas/04_regenie_step1`:

```text
--pgen /PATH/REGENIE.Step1.HQ_pruned.pgen
--pvar /PATH/REGENIE.Step1.HQ_pruned.pvar
--psam /PATH/REGENIE.Step1.HQ_pruned.psam
--phenotype /PATH/GEL_CM_REGENIE.phenotype.tsv
--covariates /PATH/GEL_CM_REGENIE.covariates.tsv
--outdir /PATH/run01/REGENIE.Step1.results
--bsize 1000
```

The five input files are required. Defaults: `bsize = 1000`, `outdir = REGENIE.Step1.results`.

> **Parameter names differ between steps:** `phenotype` and `covariates` here, `pheno_file` and `covar_file` in Step 5.

The command uses `--step 1 --bt --lowmem` with phenotype `CM`. The configuration requests 16 CPUs, **30 GB** and 7 days. `main.nf` itself says 100 GB, but the configuration takes priority; check the final CloudOS allocation. These are starting values, not a guarantee that every dataset fits.

**Outputs** in `<outdir>/`: files beginning `GEL_CM_REGENIE_step1`, including `GEL_CM_REGENIE_step1_1.loco` and a prediction list.

**Check before Step 5**
- The log shows the expected samples, cases and variants.
- Carry forward **`GEL_CM_REGENIE_step1_1.loco`**, not `*_pred.list`: the list can contain paths to a temporary folder that no longer exists. The next workflows write their own list (`CM GEL_CM_REGENIE_step1_1.loco`).

---

## Step 5. REGENIE Step 2

**Purpose.** Test each variant for association with the trait, one task per chromosome.

**Run** `gwas/05_regenie_step2`:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--pheno_file /PATH/GEL_CM_REGENIE.phenotype.tsv
--covar_file /PATH/GEL_CM_REGENIE.covariates.tsv
--step1_loco /PATH/run01/REGENIE.Step1.results/GEL_CM_REGENIE_step1_1.loco
--outdir /PATH/run01/regenie.step2.GWAS
--bsize 400
```

The five inputs are required. Defaults: `bsize = 400`, `outdir = regenie.step2.GWAS`. All 22 autosomes always run; there is no `chromosomes` parameter. Each task uses 16 CPUs, 40 GB and 7 days.

**Scientific settings** (fixed in `main.nf`):

| Option | Meaning |
|---|---|
| `--bt` | Binary trait: logistic model |
| `--minMAC 20` | Skip variants with minor allele count below 20 |
| `--firth --approx` | Approximate Firth correction, which reduces bias for rare variants and unbalanced case-control numbers |
| `--pThresh 0.01` | Apply the correction when the uncorrected P < 0.01 |
| `--firth-se` | Compute the standard error from the Firth effect and its P value |

**Outputs**

```text
<outdir>/chrN/chrN.GEL_CM_REGENIE_step2_CM.regenie.gz
<outdir>/chrN/chrN.GEL_CM_REGENIE_step2.log
```

**Check when finished**
- 22 result files, none empty.
- Logs show the expected sample and case counts, and no unexpected convergence messages.
- Failed tasks are retried up to three times, whatever the cause. If a task keeps failing, read its log instead of relaunching.

<details>
<summary>Alternative: run Step 5 in an interactive session</summary>

[`gwas/05_regenie_step2/interactive/`](../gwas/05_regenie_step2/interactive/) has a one-chromosome script. Adapt its fixed paths first. The working folder must already exist and hold a one-line prediction list with the full LOCO path:

```bash
W=/home/vscode/session_data/REGENIE.GWAS/GWAS.pipeline/REGENIE.Step2.GWAS; mkdir -p "$W" && echo "CM /PATH/GEL_CM_REGENIE_step1_1.loco" > "$W/GEL_CM_REGENIE_step1_pred.list"
```

Then, for chromosome 21 (16 threads):

```bash
bash gwas/05_regenie_step2/interactive/run_REGENIE_step2_chr.sh 21
```

`generate_chr_scripts.sh` writes one launcher per chromosome under `commands/`. Run it from inside the `interactive/` folder. It only writes the launchers; it does not start them. Do not start all chromosomes together unless your session has the resources.

</details>

---

**Next:** [Track B: rare-variant tests](RVAT.md) reuses the Step 4 LOCO file. Problems? See [Troubleshooting](TROUBLESHOOTING.md#gwas).
