# Track B: Rare-variant association tests (RVAT) on GEL CloudOS

[← Back to the main README](../README.md)

This guide builds rare-variant masks and runs REGENIE gene/region-based tests (burden, SKAT-O, ACAT) for three classes of regions. It needs the Step 1 LOCO file from [Track A](GWAS.md).

```mermaid
flowchart LR
  V[VEP annotation<br/>per subshard] --> M[Merge by chromosome]
  M --> PC[Protein-coding masks]
  M --> CC[Melanocyte cCRE masks]
  M --> NC[ncRNA / pseudogene masks]
  PC --> T[REGENIE Step 2<br/>set-based tests]
  CC --> T
  NC --> T
  L[Step 1 LOCO] --> T
```

| Branch | Mask builder | Association entry script | Masks |
|---|---|---|---|
| Protein-coding | `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/02_build_GEL_regenie_rare_coding_masks_chr16fix.py` | `WGS-RV-pipeline/RV-protein-coding/RV-protein-coding.main.nf` | `pLoF_only`, `pLoF_Dmis`, `Missense`, `Synonymous` |
| Melanocyte cCRE | `WGS-RV-pipeline/RV-cCRE/masks/` | `WGS-RV-pipeline/RV-cCRE/RV-cCRE.main.nf` | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` |
| ncRNA / pseudogene exons | `WGS-RV-pipeline/RV-ncRNA/masks/` | `WGS-RV-pipeline/RV-ncRNA/main.nf` | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` |

**Recommended order:** build masks → run a one-task **pilot** (chr21, one mask, one AAF) → inspect → full run.

## Part 1. Annotation and masks

These preparation steps run separately from association. You may start with already validated masks in the required layouts. CADD-based cCRE/ncRNA preparation uses the chromosome-level VEP tables, so VEP extraction is shared preparation when those tables are not already available.

### 1.1 Extract VEP annotations and merge by chromosome

Use the VEP workflow/config pair in the repository map. Supply a CSV `manifest` with these exact column names:

```csv
chr,start,end,region,shard,subshard,func_anno_vcf,func_anno_vcf_index
21,10000001,11000000,chr21_10000001_11000000,1,1,/PATH/subshard.vcf.gz,/PATH/subshard.vcf.gz.tbi
```

The row is a schema illustration, not a real GEL shard. Use the actual GEL manifest, including its region naming and complete shard coverage; downstream merging relies on the extracted filenames. VCFs must contain the expected VEP CSQ annotations.

```text
--manifest /PATH/functional_annotation_shards.csv
--outdir /PATH/run01/VEP_extraction
```

`manifest` is required; `outdir` defaults to `results`. One task per subshard requests 4 CPUs, 8 GB, and 48 hours. The summary task requests 1 CPU, 2 GB, and 1 hour. Outputs are:

```text
<outdir>/VEP_annotation/GEL.VEP.shard<shard>.subshard<subshard>.<region>.tsv
<outdir>/VEP_annotation/VEP_annotation_summary.tsv
```

The workflow stages `extract_v8.py` using a default path relative to `projectDir` that includes the full repository subdirectory. Preserve that tree when deploying the entrypoint at root. If running the entrypoint directly from its nested directory, explicitly set `--extract_script` to the accessible `extract_v8.py` file; otherwise the default may resolve to a duplicated, nonexistent subdirectory.

Mount the extraction output and run the chromosome merger in an interactive session:

```bash
bash WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/merge_VEP_subshards_by_chromosome.sh
```

Its fixed input is `/home/vscode/session_data/filesystems/VEP_annotation`, and its output is `/home/vscode/session_data/chromosome_level_VEP`. It creates `GEL.VEP.chrN.tsv`, `chromosome_level_VEP.merge_summary.tsv`, and logs. It expects all 22 chromosomes, checks shard/header consistency, and refuses to overwrite existing chromosome outputs. `MAX_PARALLEL` is an environment override (default 4); input/output directory variables are fixed in the script. Inspect logs and summary before using the merged tables.

### 1.2 Protein-coding masks

Supply chromosome-level VEP TSVs and the Ensembl 114 GRCh38 gene-coordinate TSV used by this example. The coordinate file requires `ensembl_gene_id`, `hgnc_symbol`, `chromosome_name`, `start_position`, and `end_position`.

Use the `chr16fix` builder for this repository's documented analysis:

```bash
python WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/02_build_GEL_regenie_rare_coding_masks_chr16fix.py \
  --chrom 21 \
  --vep /PATH/chromosome_level_VEP/GEL.VEP.chr21.tsv \
  --gene-coordinates /PATH/Ensembl114_GRCh38_gene_coordinates.tsv \
  --outdir /PATH/Rare-Coding-Masks
```

Repeat for chromosomes 1–22, updating `--chrom` and `--vep`. Optional `--chunksize` defaults to 1,000,000; retained rows are still accumulated, so chunking does not cap total memory. The original builder remains available, but the `chr16fix` variant additionally excludes **ENSG00000310590 on chromosome 16**, because that gene is absent from the shared coordinate reference. This is an analysis-specific exclusion, not a general requirement for all studies.

The builder selects protein-coding transcript rows using MANE_SELECT or the documented row-specific CANONICAL fallback and creates:

| Mask | Definition in this example |
| --- | --- |
| `pLoF_only` | High-confidence LOFTEE (`LoF=HC`) class |
| `pLoF_Dmis` | pLoF plus damaging class: eligible missense consequences with REVEL >=0.773 or CADD_PHRED >=28.1, or SpliceAI DSmax >=0.20, or `LoF=LC` |
| `Missense` | Broad retained missense/protein-altering consequences |
| `Synonymous` | Synonymous final hierarchical annotation class |

Masks can overlap. The builder preserves original variant IDs and applies no cohort AF, gnomAD AF, or VCF FILTER restriction. Consult its source for transcript and annotation-priority rules. Outputs include an audit Parquet, summary TSV, and these three files per mask, directly under `--outdir`:

```text
chr21.pLoF_only.annotation.txt
chr21.pLoF_only.setlist.txt
chr21.pLoF_only.maskdef.txt
```

### 1.3 Melanocyte cCRE scores and masks

Required references are `ENCODE4.Epidermal.Melanocyte.cCREs.chr1-22.bed`, the GRCh38 GERP bigWig, `jarvis.bw`, chromosome PVARs, and `GEL.VEP.chrN.tsv`. Arrange the mounted inputs according to each script's path block before running. Commands from repository root for chromosome 21 are:

```bash
bash WGS-RV-pipeline/RV-cCRE/masks/01_retrieve_melanocyte_cCRE_variant_GERP.GEL.sh 21
bash WGS-RV-pipeline/RV-cCRE/masks/02_retrieve_melanocyte_cCRE_variant_CADD.GEL.sh 21
bash WGS-RV-pipeline/RV-cCRE/masks/03_retrieve_melanocyte_cCRE_variant_JARVIS.GEL.sh 21
```

The extractors write under `/home/vscode/session_data/{GERP,CADD,JARVIS}_raw/Melanocyte.cCRE.{GERP,CADD,JARVIS}.scores`, respectively. The R builder expects those directory trees **under `/home/vscode/session_data/filesystems/`**. Persist/remount the score outputs at those expected input paths, or adapt the fixed paths in a separate working copy. Then run:

```bash
Rscript WGS-RV-pipeline/RV-cCRE/masks/04_build_REGENIE_cCRE_masks.GEL.R --chr 21
```

This builder exposes `--chr` only and writes `/home/vscode/session_data/REGENIE_cCRE_masks/chr21/<MASK>/`. Repeat extraction and construction for each chromosome needed by association. Check that all three score tables represent the same variant–cCRE pairs, including missing-score rows.

### 1.4 ncRNA/pseudogene exonic scores and masks

Use `Ensembl116.GRCh38.autosomal.ncRNA_pseudogene.gene_union_exons.merged.tsv`, chromosome PVARs, chromosome VEP tables, and the GERP/JARVIS bigWigs. Preserve the exon-table schema and coordinate conventions expected by the extractors; this reference is distinct from the Ensembl 114 coding-gene table.

```bash
bash WGS-RV-pipeline/RV-ncRNA/masks/01_retrieve_ncRNA_pseudogene_exonic_variant_GERP.GEL.sh 21
bash WGS-RV-pipeline/RV-ncRNA/masks/02_retrieve_ncRNA_pseudogene_exonic_variant_CADD.GEL.sh 21
bash WGS-RV-pipeline/RV-ncRNA/03_retrieve_ncRNA_pseudogene_exonic_variant_JARVIS.GEL.sh 21
```

Default outputs are `/home/vscode/session_data/GERP_ncRNA`, `CADD_ncRNA`, and `JARVIS_ncRNA`, with filenames `chrN.ncRNA_pseudogene.exonic_variants.<SCORE>.tsv`. The JARVIS script supports environment overrides `PVAR`, `NCRNA_EXONS`, `JARVIS_BW`, and `OUT_DIR`; do not assume the other extractors expose those overrides.

Unlike the cCRE builder, the ncRNA builder accepts explicit input/output roots. For freshly produced scores in the current session:

```bash
Rscript WGS-RV-pipeline/RV-ncRNA/masks/05_build_REGENIE_ncRNA_pseudogene_exonic_masks.GEL.R \
  --chr 21 \
  --input-root /home/vscode/session_data \
  --exon-file /PATH/Ensembl116.GRCh38.autosomal.ncRNA_pseudogene.gene_union_exons.merged.tsv \
  --out-root /PATH/REGENIE_ncRNA_masks \
  --threads 2
```

`--input-root` must directly contain `CADD_ncRNA/`, `GERP_ncRNA/`, and `JARVIS_ncRNA/`. Its default is `/home/vscode/session_data/filesystems`; `--out-root` defaults to `/home/vscode/session_data/REGENIE_ncRNA_masks`. The builder requires concordant variant–gene pairs and consistent metadata across score tables, rejects empty masks, and preserves existing chromosome outputs by failing if they already exist. Use a new output root for reruns.

Both cCRE and ncRNA builders create `CADD` (PHRED >=20), `GERP` (>=2), `JARVIS` (>=0.99), `FUNC_ALL` (union of those score masks), and `ALL` (all eligible pairs irrespective of scores). Missing scores do not qualify for their score-specific masks. Mask construction does not apply the association AAF thresholds.

### 1.5 Mask formats and directory handoff

Files are headerless and whitespace-delimited. Synthetic ncRNA example for mask `CADD`:

```text
# annotation.txt: variant_ID set_ID annotation_label
chr21:10000001:A:G ENSG00000999999 CADD

# setlist.txt: set_ID chromosome position comma_separated_variant_IDs
ENSG00000999999 21 10000001 chr21:10000001:A:G

# mask definition: mask_name annotation_label
CADD CADD
```

The explanatory `#` lines above are **not** part of the files. cCRE masks use cCRE identifiers instead of gene IDs; coding files use their coding-mask label. These runners expect each selected mask definition to contain one row with matching mask/annotation labels. Retain the builders' set coordinates and variant-to-set mappings.

| Association branch | Set `mask_dir` to | Expected paths below it |
| --- | --- | --- |
| Coding | The coding builder's output directory | `chrN.MASK.annotation.txt`, `chrN.MASK.setlist.txt`, `chrN.MASK.maskdef.txt` |
| cCRE | `REGENIE_cCRE_masks` | `chrN/MASK/chrN.MASK.annotation.txt`, `chrN/MASK/chrN.MASK.setlist.txt`, `chrN/MASK/MASK.mask.def` |
| ncRNA | **`REGENIE_ncRNA_masks/REGENIE_inputs`** | Same nested filenames as cCRE |

Persist these outputs to a CloudOS-accessible location before submitting association. In particular, pointing ncRNA `mask_dir` one level above `REGENIE_inputs` will fail.

## Part 2. Association testing

### 2.1 Required parameters and scientific settings

All three rare workflows require seven input locations:

| Parameter | Meaning |
| --- | --- |
| `pgen_root` | Original AggV3 chromosome PGEN root |
| `variant_list_dir` | PASS-or-LowMLSQ lists; no common-variant filter |
| `gnomad_exclude_dir` | `chrN.variant.list` files, including empty files when appropriate |
| `pheno_file` | `FID IID CM` phenotype |
| `covar_file` | FID/IID plus the 23 agreed covariates |
| `step1_loco` | Actual Step 1 LOCO file |
| `mask_dir` | Branch-specific root from the table above |

| Optional parameter | Default/allowed values |
| --- | --- |
| `chromosomes` | `1-22`; accepts ranges or comma-separated autosomes, without duplicates/overlaps |
| `masks` | Coding: `pLoF_only,pLoF_Dmis,Missense,Synonymous`; cCRE/ncRNA: `CADD,GERP,JARVIS,FUNC_ALL,ALL` |
| `aaf_thresholds` | `0.01,0.001,0.0001`; select any unique subset |
| `task_cpus`, `task_memory`, `task_time` | `16`, `40 GB`, `7d` per task |
| `regenie_image` | `ghcr.io/shiyuzhang0522/regenie:4.1.2` |
| `outdir` | Coding: `Rare-Coding/Results`; cCRE: `Rare-cCRE/Results`; ncRNA: `Rare-ncRNA/Results` |
| `help` | `false`; `--help` prints a usage summary |

Each task analyses one whole chromosome, one mask, and one AAF threshold. AAF values are proportions: 0.01=1%, 0.001=0.1%, and 0.0001=0.01%. The scripts set both `--aaf-bins` and `--vc-maxAAF` to that task's threshold and use `--vc-tests skato,acato-full --vc-MACthr 10`. Other fixed settings are `--bt --firth --firth-se --approx --pThresh 0.05 --bsize 400 --write-mask-snplist --check-burden-files`.

`--minMAC` and `--build-mask` are left at REGENIE defaults, and standard singleton-mask behaviour is retained. GWAS's explicit `--minMAC 20` and `--pThresh 0.01` are not the rare-analysis settings. Refer to the [REGENIE options documentation](https://rgcgithub.github.io/regenie/options/) when interpreting these tests.

### 2.2 Pilot, inspect, then expand

For a **coding pilot**, select the coding workflow/config and supply:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--gnomad_exclude_dir /PATH/gnomAD_exclusions
--pheno_file /PATH/GEL_CM_REGENIE.phenotype.tsv
--covar_file /PATH/GEL_CM_REGENIE.covariates.tsv
--step1_loco /PATH/GEL_CM_REGENIE_step1_1.loco
--mask_dir /PATH/Rare-Coding-Masks
--chromosomes 21
--masks pLoF_only
--aaf_thresholds 0.01
--outdir /PATH/run01/pilot_coding
```

For a **cCRE pilot**, select the cCRE workflow/config, retain the same six non-mask input parameters, and use:

```text
--mask_dir /PATH/REGENIE_cCRE_masks
--chromosomes 21
--masks CADD
--aaf_thresholds 0.01
--outdir /PATH/run01/pilot_cCRE
```

For an **ncRNA pilot**, select `WGS-RV-pipeline/RV-ncRNA/main.nf` and its companion `WGS-RV-pipeline/RV-ncRNA/nextflow.config`, retain those six inputs, and use:

```text
--mask_dir /PATH/REGENIE_ncRNA_masks/REGENIE_inputs
--chromosomes 21
--masks CADD
--aaf_thresholds 0.01
--outdir /PATH/run01/pilot_ncRNA
```

Each pilot creates one association task and requires nonempty mask inputs for that selection. After reviewing outputs, start a separate full run with `chromosomes=1-22`, all branch-specific masks, `aaf_thresholds=0.01,0.001,0.0001`, and a new output directory. This gives **264 coding tasks** or **330 tasks for each of cCRE and ncRNA**. There is no workflow-level concurrency cap; CloudOS/AWS Batch scheduling controls how many run together. Check capacity before expanding.

### 2.3 Published rare-analysis outputs

All branches publish to `<outdir>/<MASK>/AAF_<AAF>/`. Example prefixes are:

```text
Coding: chr21.pLoF_only.AAF_0.01
cCRE:   chr21.Melanocyte_cCRE.CADD.AAF_0.01
ncRNA:  chr21.ncRNA_pseudogene_exonic.CADD.AAF_0.01
```

For each prefix, that directory contains `<prefix>_CM.regenie` and `<prefix>_masks.snplist`, both **uncompressed**. Its `logs/` subdirectory holds the REGENIE `.log`, `.console.log`, resolved `.command.sh`, local `.pred.list`, `.qc.tsv`, and optional `_masks_report.txt`. A burden report may be absent when REGENIE has nothing to report.

`<outdir>/pipeline_info/` contains timestamped Nextflow trace TSV, report HTML, and timeline HTML. Rare-task publishing uses overwrite mode: choose separate output roots to preserve earlier runs even though workflow report filenames are timestamped.
