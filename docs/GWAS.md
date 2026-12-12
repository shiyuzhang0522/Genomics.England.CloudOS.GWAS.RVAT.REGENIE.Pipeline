# Track A: GWAS on GEL CloudOS (REGENIE)

[← Back to the main README](../README.md)

This guide runs a single-variant GWAS on AggV3 WGS data in five steps. The worked example is cutaneous melanoma (`CM`, binary).

```mermaid
flowchart LR
  A[AggV3 chromosome PGENs] --> B[1. Shared QC]
  B --> C[2. LD pruning]
  C --> D[3. Extract + merge<br/>interactive]
  D --> E[4. REGENIE Step 1<br/>LOCO predictions]
  A --> F[5. REGENIE Step 2<br/>GWAS per chromosome]
  E --> F
```

| Step | How it runs | Entry script | Main output |
|---|---|---|---|
| 1. Shared QC | Nextflow | `01_shared_QC/main.nf` | HQ common-SNP PGENs per chromosome |
| 2. LD pruning | Nextflow | `02_LD_pruning/main.nf` | Pruned marker lists |
| 3. Extract + merge | Interactive bash | `02_LD_pruning/01_*.sh`, `02_*.sh` | Genome-wide Step 1 PGEN |
| 4. REGENIE Step 1 | Nextflow | `Step.1.REGENIE/main.nf` | `GEL_CM_REGENIE_step1_1.loco` |
| 5. REGENIE Step 2 | Nextflow | `Step.2.GWAS/main.nf` | `chrN.GEL_CM_REGENIE_step2_CM.regenie.gz` |

> **Important:** the common-SNP filter is only for the Step 1 backbone. Step 2 (and RVAT) use the **original** AggV3 genotypes and site-QC lists.

## Input formats

### Genotypes, lists, phenotype, and covariates

`pgen_root` must point to the directory immediately above `chrom-1` through `chrom-22`:

```text
<pgen_root>/chrom-N/postproc-pgen/dragen.pgen
<pgen_root>/chrom-N/postproc-pgen/dragen.pvar
<pgen_root>/chrom-N/postproc-pgen/dragen.psam
<variant_list_dir>/chrN.PASS_or_LowMLSQ.variant_ids.txt
<gnomad_exclude_dir>/chrN.variant.list               # rare analyses only
```

Replace `N` with the chromosome number. PGEN/PVAR/PSAM must describe the same dataset. The workflows expect `.pvar`, not `.pvar.zst`.

Site-QC and exclusion lists have **one exact PVAR variant ID per line, without a header**. The site-QC list represents `FILTER=PASS` or `LowMLSQ`. For rare analyses, do not pre-filter it to common variants. The supplied rare-analysis design excludes variants with gnomAD joint NFE AF >0.01, using the same exclusion lists at every tested AAF threshold. An exclusion file may be empty, but it must exist for each selected chromosome.

Example IDs below are illustrative; actual IDs must match your PVAR, including chromosome prefix and alleles. Do not add a `DRAGEN:` prefix or rewrite IDs independently in masks and lists.

```text
chr21:10000001:A:G
chr21:10000002:C:T
```

The PLINK2 keep file contains FID/IID pairs, for example:

```text
sample001 sample001
sample002 sample002
```

The phenotype file has exactly these columns for the implemented example:

```text
FID IID CM
sample001 sample001 0
sample002 sample002 1
sample003 sample003 NA
```

Use whitespace-delimited files (TSV is recommended), with `0=control`, `1=case`, and `NA=missing`. Identifiers here are synthetic. Match FID/IID to the genotype sample identifiers and use a consistent cohort across Step 1 and Step 2.

The covariate header contains **25 columns**: `FID`, `IID`, `genetic_sex`, `study_source`, `year_of_birth`, and `PC1` through `PC20`. Supply one corresponding data row per sample. `genetic_sex` and `study_source` are categorical (`--maxCatLevels 30`); year of birth and PCs are quantitative. All covariate columns are used. The rare workflows validate this exact header composition; they do not perform comprehensive covariate/cohort QC for you.

Step 2 requires the actual **`GEL_CM_REGENIE_step1_1.loco`** file from Step 1. The Nextflow Step 2 workflows create this prediction-list entry inside each task:

```text
CM GEL_CM_REGENIE_step1_1.loco
```

Do not supply the old `*_pred.list` in place of the LOCO file: its paths may refer to a previous task's temporary directory.

## Step-by-step

### Step 1. Shared QC

Submit `01_shared_QC/main.nf` with its companion config:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--keep_file /PATH/GEL_CM_REGENIE.keep.txt
--outdir /PATH/run01/shared_QC
```

| Parameter | Required/default | Meaning |
| --- | --- | --- |
| `pgen_root`, `variant_list_dir`, `keep_file` | Required | Inputs described above |
| `maf` | `0.01` | Minimum minor allele frequency |
| `geno` | `0.01` | Maximum variant missingness |
| `hwe` | `1e-15` | HWE threshold; command uses `--hwe <value> 0` |
| `outdir` | `results` | Published output root |

The workflow always processes autosomes 1–22. It applies the sample keep list and site-QC list, retains A/C/G/T SNPs (`--snps-only just-acgt`), applies the thresholds above, and writes PGEN files plus a SNP list. Configured resources are 4 CPUs and 16 GB per chromosome.

Outputs under `<outdir>/chrN/` are `chrN.HQ_common.{pgen,pvar,psam,snplist,summary.tsv,log}`. Check sample counts, retained variant counts, and logs before pruning. See the [shared-QC guide](../01_shared_QC/README_01_shared_QC.md).

### Step 2. LD pruning

Submit `02_LD_pruning/main.nf` with its companion config:

```text
--hq_pgen_root /PATH/run01/shared_QC
--window 500kb
--r2 0.2
--outdir /PATH/run01/LD_pruning
```

`hq_pgen_root` is required and must directly contain `chr1/` through `chr22/`. `window=500kb`, `r2=0.2`, and `outdir=results` are defaults. PLINK2 runs `--indep-pairwise 500kb 0.2`. Each of the 22 chromosome tasks requests 4 CPUs and 16 GB; the combine task requests 1 CPU and 2 GB.

Outputs under `<outdir>/chrN/` are `chrN.LD_pruned.prune.in`, `.prune.out`, `.summary.tsv`, and `.log`. The intended combined outputs are `REGENIE_step1.LD_pruned.variant_ids.txt`, `LD_pruning.all_chr.summary.tsv`, and `LD_pruning.genomewide.summary.tsv`.

**Known combine-step issue:** `COMBINE_PRUNED_LISTS` is invoked unconditionally, and its `find ... -type f` check can miss Nextflow-staged symlinks. The existing [LD-pruning guide](../02_LD_pruning/README_02_LD_pruning.md) reports this failure after all 22 chromosome jobs succeeded. There is no runtime switch to disable the combine process. Verify all chromosome tasks and their outputs before recovering manually.

For example, in Bash in an interactive session with the published results mounted:

```bash
set -euo pipefail
prune_root=/PATH/mounted/LD_pruning
combined=/PATH/writable/REGENIE_step1.LD_pruned.variant_ids.txt
for chr in {1..22}; do
    test -s "$prune_root/chr${chr}/chr${chr}.LD_pruned.prune.in"
    test -s "$prune_root/chr${chr}/chr${chr}.LD_pruned.summary.tsv"
done
for chr in {1..22}; do
    cat "$prune_root/chr${chr}/chr${chr}.LD_pruned.prune.in"
done > "$combined"
wc -l "$combined"
sort "$combined" | uniq -d | wc -l
```

The duplicate count should be zero. Check each summary's retained + removed count against its input count. This recovery produces the combined marker list, not replacement combined summary tables. The extraction script below uses the individual chromosome lists.

### Step 3. Extract and merge the Step 1 genotypes

Pruning produces **lists**, not the merged genotype dataset required by Step 1. Run the two PLINK2 helper scripts in order inside a Linux interactive session, after arranging their inputs:

```bash
bash 02_LD_pruning/01_extract_LD_pruned_variants.sh
bash 02_LD_pruning/02_merge_HQ_pruned_variants.sh
```

These commands assume the repository is your current directory. Both scripts contain fixed paths; they do not accept path arguments or honour arbitrary environment overrides. Either mount inputs at the expected locations or adapt paths in your own working copies before running them.

| Helper | Existing input location | Existing output location |
| --- | --- | --- |
| Extract | `/home/vscode/session_data/filesystems/results/chrN/chrN.HQ_common.*` and `/home/vscode/session_data/filesystems/chrN/chrN.LD_pruned.prune.in` | `/home/vscode/session_data/REGENIE.GWAS/GWAS.pipeline/Extracted.HQ.Pruned.Var.GT.Step.1/chrN/chrN.HQ_pruned.*` |
| Merge | The extraction output above | `/home/vscode/session_data/REGENIE.GWAS/GWAS.pipeline/REGENIE.Step1.Genotype/REGENIE.Step1.HQ_pruned.*` |

Extraction uses `--extract`, `--make-pgen`, and 4 threads. Merging uses chromosome 1 as the base plus a `--pmerge-list` for chromosomes 2–22, with 8 threads. Verify variant/sample counts and matching genotype file prefixes. Publish the merged `.pgen`, `.pvar`, and `.psam` to CloudOS storage for Step 1. A merged list of IDs alone is insufficient.

### Step 4. REGENIE Step 1

Submit `Step.1.REGENIE/main.nf` with its companion config:

```text
--pgen /PATH/REGENIE.Step1.HQ_pruned.pgen
--pvar /PATH/REGENIE.Step1.HQ_pruned.pvar
--psam /PATH/REGENIE.Step1.HQ_pruned.psam
--phenotype /PATH/GEL_CM_REGENIE.phenotype.tsv
--covariates /PATH/GEL_CM_REGENIE.covariates.tsv
--outdir /PATH/run01/REGENIE.Step1.results
--bsize 1000
```

All five input parameters are required; the three genotype basenames must match. Note the names **`phenotype`/`covariates` here**, versus **`pheno_file`/`covar_file` in Step 2**. Defaults are `bsize=1000` and `outdir=REGENIE.Step1.results`.

The command uses `--step 1 --bt --lowmem`, phenotype `CM`, and the covariates described above. It publishes files beginning `GEL_CM_REGENIE_step1`, including the LOCO prediction file and prediction list. Carry `GEL_CM_REGENIE_step1_1.loco` forward.

The process body declares 100 GB, but the companion config's `withName: REGENIE_STEP1` selector specifies **30 GB**, with 16 CPUs and 7 days. With that config applied, the selector overrides the process-body resource declaration; check the final CloudOS allocation. These settings are starting allocations, not a guarantee that every dataset fits.

### Step 5. Single-variant GWAS (REGENIE Step 2)

Submit `Step.2.GWAS/main.nf` with its companion config:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--pheno_file /PATH/GEL_CM_REGENIE.phenotype.tsv
--covar_file /PATH/GEL_CM_REGENIE.covariates.tsv
--step1_loco /PATH/run01/REGENIE.Step1.results/GEL_CM_REGENIE_step1_1.loco
--outdir /PATH/run01/regenie.step2.GWAS
--bsize 400
```

The five inputs are required. Defaults are `bsize=400` and `outdir=regenie.step2.GWAS`. This workflow always runs all 22 autosomes; it has no `chromosomes` parameter. Each task requests 16 CPUs, 40 GB, and 7 days.

Scientific settings are `--bt --minMAC 20 --firth --approx --firth-se --pThresh 0.01`, with LOCO adjustment and site-QC extraction. Results are compressed:

```text
<outdir>/chrN/chrN.GEL_CM_REGENIE_step2_CM.regenie.gz
<outdir>/chrN/chrN.GEL_CM_REGENIE_step2.log
```

The config retries failures up to three times; this overrides the narrower retry rule in the process body. Its `executor.exitReadTimeout` is 10 minutes. Repeated failures still require investigation rather than additional blind retries.

**Interactive alternative:** after adapting its hard-coded paths and providing a prediction list with a LOCO path accessible from the result directory, run `bash Step.2.GWAS/run_REGENIE_step2_chr.sh 21` for chromosome 21. It uses 16 threads. `generate_chr_scripts.sh` writes launchers for all 22 chromosomes under `commands/`; run it from a working directory containing `run_REGENIE_step2_chr.sh`. Generating launchers does not submit or execute them. Avoid launching all chromosomes concurrently unless your session has sufficient resources.
