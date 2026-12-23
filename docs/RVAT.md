# Track B: rare-variant association tests (RVAT)

[← Back to the main README](../README.md) · Before you start: [Setup](SETUP.md)

**Starting here?** Stage 3 needs the LOCO file from [GWAS Step 4](GWAS.md#step-4-regenie-step-1), so run GWAS steps 1–4 first. Stages 1 and 2 can run in the meantime.

Rare variants are usually too rare to test one at a time. This track groups them by gene or region and tests each group, with REGENIE burden, SKAT-O and ACAT tests, for three classes of region.

**A mask** is the rule that says which variants in a gene or region are tested together, for example "high-confidence loss-of-function variants only".

<p align="center">
  <img src="figures/rvat.svg" width="100%" alt="RVAT in three stages. 01: extract VEP annotations per shard, then merge them by chromosome. 02: build masks for one region class: protein-coding genes, melanocyte cCREs, or ncRNA and pseudogene exons. 03: set-based tests (burden, ACAT, SKAT-O) at three allele-frequency limits, using the LOCO predictions from GWAS step 04.">
</p>

| Stage | Folder | Runs as | Main output |
|---|---|---|---|
| [1. VEP annotation](#stage-1-vep-annotation) | [`rvat/01_vep_annotation/`](../rvat/01_vep_annotation/) | Nextflow, then interactive | `GEL.VEP.chrN.tsv` |
| [2. Masks](#stage-2-masks) | [`rvat/02_masks/`](../rvat/02_masks/) | Interactive | Annotation, set-list and mask files |
| [3. Association](#stage-3-association) | [`rvat/03_association/`](../rvat/03_association/) | Nextflow | `*_CM.regenie` per chromosome, mask and AAF |

**Choose your region class.** The rest of the guide follows this table:

| Region class | Mask folder | Association folder | Masks |
|---|---|---|---|
| Protein-coding genes | `rvat/02_masks/coding/` | `rvat/03_association/coding/` | `pLoF_only`, `pLoF_Dmis`, `Missense`, `Synonymous` |
| Melanocyte cCREs (candidate cis-regulatory elements) | `rvat/02_masks/ccre/` | `rvat/03_association/ccre/` | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` |
| ncRNA / pseudogene exons | `rvat/02_masks/ncrna/` | `rvat/03_association/ncrna/` | `CADD`, `GERP`, `JARVIS`, `FUNC_ALL`, `ALL` |

Already have validated masks in the [required layout](#24-mask-files-and-where-to-point-mask_dir)? Go straight to [Stage 3](#stage-3-association).

---

## Stage 1. VEP annotation

**Purpose.** Extract the VEP annotations from the GEL functional-annotation VCFs into plain tables. All three region classes use them, so this is done once.

### 1.1 Extract, one task per subshard

**Input:** a CSV `manifest` with exactly these columns. The row is an illustration, not a real GEL shard:

```csv
chr,start,end,region,shard,subshard,func_anno_vcf,func_anno_vcf_index
21,10000001,11000000,chr21:10000001-11000000,1,1,/PATH/subshard.vcf.gz,/PATH/subshard.vcf.gz.tbi
```

Use the actual GEL manifest, with its own region names and every shard: the merge step reads the shard and region from the file names, and accepts only regions written `chrN:START-END`. The VCFs must contain the VEP CSQ annotations.

**Run** `rvat/01_vep_annotation` ([how to launch](SETUP.md#4-launch-a-workflow-on-cloudos)):

```text
--manifest /PATH/functional_annotation_shards.csv
--outdir /PATH/run01/VEP_extraction
```

`outdir` defaults to `results`. Each subshard task uses 4 CPUs, 8 GB and 48 hours; the summary task uses 1 CPU, 2 GB and 1 hour. The extractor script is found automatically; set `--extract_script` only to use a different one.

**Outputs**

```text
<outdir>/VEP_annotation/GEL.VEP.shard<shard>.subshard<subshard>.<region>.tsv
<outdir>/VEP_annotation/VEP_annotation_summary.tsv
```

### 1.2 Merge by chromosome

**Run** in an [interactive session](SETUP.md#5-run-an-interactive-step) with the extraction output mounted:

```bash
bash rvat/01_vep_annotation/merge_vep_by_chromosome.sh
```

| | Fixed path |
|---|---|
| Reads | `/home/vscode/session_data/filesystems/VEP_annotation` |
| Writes | `/home/vscode/session_data/chromosome_level_VEP` |

It expects all 22 chromosomes, checks shards and headers, and refuses to overwrite existing files. Four chromosomes run at a time; set `MAX_PARALLEL` to change this.

**Outputs:** `GEL.VEP.chrN.tsv`, `chromosome_level_VEP.merge_summary.tsv` and logs.

**Check before Stage 2:** 22 tables, and no errors in the logs or merge summary.

**Then move the tables.** The cCRE and ncRNA CADD scripts read them from `/home/vscode/session_data/filesystems/chromosome_level_VEP`, not from where the merge wrote them: save the folder to storage and mount it there.

---

## Stage 2. Masks

Follow the section for your region class, for every chromosome you will test. The examples use chromosome 21. For all chromosomes, run several at once, as many as your session's CPUs and memory allow. For example, four at a time:

```bash
mkdir -p logs && seq 1 22 | xargs -P 4 -I{} sh -c 'bash rvat/02_masks/ccre/01_extract_gerp.sh {} > logs/gerp.chr{}.log 2>&1 || echo "chr{} FAILED"'
```

Finish one script for all chromosomes, check that 22 outputs exist, then start the next. None of the builders applies the association AAF thresholds; that happens in Stage 3.

### 2.1 Protein-coding

**Inputs**
- `GEL.VEP.chrN.tsv` from Stage 1.
- The Ensembl 114 GRCh38 gene-coordinate TSV, with columns `ensembl_gene_id`, `hgnc_symbol`, `chromosome_name`, `start_position`, `end_position`.

**Run**

```bash
python rvat/02_masks/coding/build_masks.py \
  --chrom 21 \
  --vep /PATH/chromosome_level_VEP/GEL.VEP.chr21.tsv \
  --gene-coordinates /PATH/Ensembl114_GRCh38_gene_coordinates.tsv \
  --outdir /PATH/Rare-Coding-Masks
```

`--chunksize` (default 1,000,000) controls reading only: retained rows still accumulate, so it does not cap total memory.

**Masks** (they can overlap)

| Mask | Definition in this example |
|---|---|
| `pLoF_only` | High-confidence LOFTEE loss-of-function (`LoF=HC`) |
| `pLoF_Dmis` | pLoF plus the damaging class: eligible missense consequences with REVEL >= 0.773 or CADD_PHRED >= 28.1, or SpliceAI DSmax >= 0.20, or `LoF=LC` |
| `Missense` | Broad retained missense / protein-altering consequences |
| `Synonymous` | Final hierarchical annotation class is synonymous |

Transcripts are protein-coding, chosen by MANE_SELECT or the documented row-specific CANONICAL fallback; see the script for the full transcript and annotation-priority rules. Variant IDs are unchanged, and no cohort AF, gnomAD AF or VCF FILTER restriction is applied here.

> **Chromosome 16:** the builder excludes `ENSG00000310590`, which is missing from the shared coordinate reference. This is specific to our analysis, not a general requirement. **Any other gene missing from your coordinate table stops the builder** and is listed in `chrN.missing_gene_coordinates.tsv.gz`: use a table that matches the VEP annotation's Ensembl release.

**Outputs** in `--outdir`: an audit Parquet, a summary TSV, and three files per mask, for example `chr21.pLoF_only.{annotation,setlist,maskdef}.txt`.

### 2.2 Melanocyte cCRE

**Inputs:** `ENCODE4.Epidermal.Melanocyte.cCREs.chr1-22.bed`, the GRCh38 GERP bigWig, `jarvis.bw`, the chromosome PVARs and `GEL.VEP.chrN.tsv`. Place them as in each script's path block.

The BED has six tab-separated columns: chromosome (`chr1`), start, end (0-based, half-open), cCRE ID, `agnostic_class`, `DNase_Z`.

**Step A. Score every variant in a cCRE**

```bash
bash rvat/02_masks/ccre/01_extract_gerp.sh 21
```

```bash
bash rvat/02_masks/ccre/02_extract_cadd.sh 21
```

```bash
bash rvat/02_masks/ccre/03_extract_jarvis.sh 21
```

**Step B. Move the scores to where the builder reads them**

| | Path |
|---|---|
| Extractors write | `/home/vscode/session_data/{GERP,CADD,JARVIS}_raw/Melanocyte.cCRE.{GERP,CADD,JARVIS}.scores` |
| Builder reads | The same folder trees, under `/home/vscode/session_data/filesystems/` |

Save the scores and remount them there, or edit the paths in your own copy.

**Step C. Build the masks**

```bash
Rscript rvat/02_masks/ccre/04_build_masks.R --chr 21
```

`--chr` is its only option. **Output:** `/home/vscode/session_data/REGENIE_cCRE_masks/chr21/<MASK>/`.

**Check:** the three score tables contain the same variant–cCRE pairs, including rows with a missing score.

### 2.3 ncRNA / pseudogene exons

**Inputs:** `Ensembl116.GRCh38.autosomal.ncRNA_pseudogene.gene_union_exons.merged.tsv`, the chromosome PVARs, the VEP tables, and the GERP and JARVIS bigWigs. This is a different reference from the Ensembl 114 coding-gene table.

The exon table has seven tab-separated columns: `ensembl_gene_id`, `external_gene_name`, `gene_biotype`, `chromosome_name` (`1`, not `chr1`), `exon_start`, `exon_end` (1-based, inclusive), `strand`. Overlapping exons of a gene are merged across its transcripts.

**Step A. Score every variant in an exon**

```bash
bash rvat/02_masks/ncrna/01_extract_gerp.sh 21
```

```bash
bash rvat/02_masks/ncrna/02_extract_cadd.sh 21
```

```bash
bash rvat/02_masks/ncrna/03_extract_jarvis.sh 21
```

These write `chrN.ncRNA_pseudogene.exonic_variants.<SCORE>.tsv` to `/home/vscode/session_data/GERP_ncRNA`, `CADD_ncRNA` and `JARVIS_ncRNA`. Only the JARVIS script accepts path overrides, through `PVAR`, `NCRNA_EXONS`, `JARVIS_BW` and `OUT_DIR`.

**Step B. Build the masks.** Unlike the cCRE builder, this one accepts paths:

```bash
Rscript rvat/02_masks/ncrna/04_build_masks.R \
  --chr 21 \
  --input-root /home/vscode/session_data \
  --exon-file /PATH/Ensembl116.GRCh38.autosomal.ncRNA_pseudogene.gene_union_exons.merged.tsv \
  --out-root /PATH/REGENIE_ncRNA_masks \
  --threads 2
```

`--input-root` must directly contain `CADD_ncRNA/`, `GERP_ncRNA/` and `JARVIS_ncRNA/`. Defaults: `--input-root /home/vscode/session_data/filesystems`, `--out-root /home/vscode/session_data/REGENIE_ncRNA_masks`.

The builder stops if the score tables disagree on variant–gene pairs or metadata, if a mask is empty, or if output for that chromosome exists. Use a new `--out-root` to rerun.

**Masks for cCRE and ncRNA**

| Mask | Variants included |
|---|---|
| `CADD` | CADD PHRED >= 20 |
| `GERP` | GERP >= 2 |
| `JARVIS` | JARVIS >= 0.99 |
| `FUNC_ALL` | In any of the three masks above |
| `ALL` | All eligible variants, whatever the score |

A variant with a missing score does not enter that score's mask.

### 2.4 Mask files and where to point `mask_dir`

All files are whitespace-delimited, without a header. Example with **made-up data** (ncRNA, mask `CADD`); the `#` lines are explanations, **not** part of the files:

```text
# annotation: variant_ID  set_ID  annotation_label
chr21:10000001:A:G ENSG00000999999 CADD

# set list: set_ID  chromosome  position  comma_separated_variant_IDs
ENSG00000999999 21 10000001 chr21:10000001:A:G

# mask definition: mask_name  annotation_label
CADD CADD
```

cCRE files use cCRE identifiers as the set ID; coding files use their mask name as the label. Each mask definition must have one row with matching mask and label. Do not change the builders' set coordinates or variant-to-set assignments.

| Region class | Set `mask_dir` to | Files expected below it |
|---|---|---|
| Coding | the builder's `--outdir` | `chrN.MASK.annotation.txt`, `chrN.MASK.setlist.txt`, `chrN.MASK.maskdef.txt` |
| cCRE | `REGENIE_cCRE_masks` | `chrN/MASK/chrN.MASK.annotation.txt`, `chrN/MASK/chrN.MASK.setlist.txt`, `chrN/MASK/MASK.mask.def` |
| ncRNA | **`REGENIE_ncRNA_masks/REGENIE_inputs`** | same as cCRE |

For ncRNA, pointing `mask_dir` one level above `REGENIE_inputs` will fail.

**Check before Stage 3:** the masks for every chromosome you will test are saved in CloudOS storage.

---

## Stage 3. Association

**Purpose.** Test every gene or region. Each task covers one chromosome, one mask and one AAF (alternative allele frequency) threshold.

### 3.1 Run a one-task pilot first

**Run** the association folder for your region class. Six inputs are the same for all three:

```text
--pgen_root /PATH/chrom-msvcf
--variant_list_dir /PATH/site_QC_lists
--gnomad_exclude_dir /PATH/gnomAD_exclusions
--pheno_file /PATH/GEL_CM_REGENIE.phenotype.tsv
--covar_file /PATH/GEL_CM_REGENIE.covariates.tsv
--step1_loco /PATH/GEL_CM_REGENIE_step1_1.loco
```

Then add:

| Parameter | Coding | cCRE | ncRNA |
|---|---|---|---|
| `mask_dir` | `/PATH/Rare-Coding-Masks` | `/PATH/REGENIE_cCRE_masks` | `/PATH/REGENIE_ncRNA_masks/REGENIE_inputs` |
| `chromosomes` | `21` | `21` | `21` |
| `masks` | `pLoF_only` | `CADD` | `CADD` |
| `aaf_thresholds` | `0.01` | `0.01` | `0.01` |
| `outdir` | `/PATH/run01/pilot_coding` | `/PATH/run01/pilot_cCRE` | `/PATH/run01/pilot_ncRNA` |

**Check the pilot**
- The result file is not empty, and the log shows the expected samples and cases.
- In `.qc.tsv`, look at `missing_log10p` for each test, not only the row counts.
- Review the variants actually used in the masks, convergence messages, and unexpectedly small or empty sets.

### 3.2 Full run

Start a **new** run with a new `outdir` and:

```text
--chromosomes 1-22
--aaf_thresholds 0.01,0.001,0.0001
```

Leave `masks` out to run them all. This gives **264 tasks** for coding (22 × 4 × 3) and **330 tasks** each for cCRE and ncRNA (22 × 5 × 3). The workflow does not limit how many run at once; CloudOS / AWS Batch decides. Check your capacity first.

### 3.3 All parameters

| Parameter | Default | Meaning |
|---|---|---|
| `pgen_root` | required | Original AggV3 genotypes |
| `variant_list_dir` | required | PASS-or-LowMLSQ lists, with no common-variant filter |
| `gnomad_exclude_dir` | required | `chrN.variant.list` files; may be empty, must exist |
| `pheno_file`, `covar_file` | required | See [input formats](SETUP.md#2-input-files-and-formats) |
| `step1_loco` | required | LOCO file from [GWAS Step 4](GWAS.md#step-4-regenie-step-1) |
| `mask_dir` | required | See [2.4](#24-mask-files-and-where-to-point-mask_dir) |
| `chromosomes` | `1-22` | Ranges or comma-separated autosomes, without repeats or overlaps |
| `masks` | all for the region class | Comma-separated subset |
| `aaf_thresholds` | `0.01,0.001,0.0001` | Any unique subset; proportions, so `0.01` = 1% |
| `task_cpus`, `task_memory`, `task_time` | `16`, `40 GB`, `7d` | Per task |
| `regenie_image` | `ghcr.io/shiyuzhang0522/regenie:4.1.2` | Container |
| `outdir` | `Rare-Coding/Results`, `Rare-cCRE/Results` or `Rare-ncRNA/Results` | Output folder |
| `help` | `false` | `--help` prints a usage summary |

### 3.4 Scientific settings (fixed in `main.nf`)

| Setting | Options |
|---|---|
| AAF threshold of the task | `--aaf-bins` and `--vc-maxAAF`, both set to it |
| Gene-based tests | `--vc-tests skato,acato-full --vc-MACthr 10` |
| Binary trait with Firth correction | `--bt --firth --firth-se --approx --pThresh 0.05` |
| Computation and records | `--bsize 400 --write-mask-snplist --check-burden-files` |

`--minMAC`, `--build-mask` and the singleton-mask behaviour stay at REGENIE defaults. In v4.1.2 these are `--minMAC 5`, which for these tests applies to the mask as a whole, and `--build-mask max`: a person's burden genotype is their highest alternative-allele count at any variant in the mask ([source](https://github.com/rgcgithub/regenie/blob/v4.1.2/src/Regenie.hpp#L311)). The GWAS settings (`--minMAC 20`, `--pThresh 0.01`) do not apply here. See the [REGENIE options](https://rgcgithub.github.io/regenie/options/) to interpret the tests.

### 3.5 Outputs

Results are in `<outdir>/<MASK>/AAF_<AAF>/`, named by a prefix:

```text
Coding: chr21.pLoF_only.AAF_0.01
cCRE:   chr21.Melanocyte_cCRE.CADD.AAF_0.01
ncRNA:  chr21.ncRNA_pseudogene_exonic.CADD.AAF_0.01
```

| File | Content |
|---|---|
| `<prefix>_CM.regenie` | Association results (not compressed) |
| `<prefix>_masks.snplist` | Variants used in each mask (not compressed) |
| `logs/<prefix>.qc.tsv` | Result rows, genes or cCREs, and missing `LOG10P`, by test |
| `logs/<prefix>.log`, `.console.log`, `.command.sh`, `.pred.list` | REGENIE log, console output, exact command, prediction list |
| `logs/<prefix>_masks_report.txt` | Burden-file report; absent if REGENIE has nothing to report |

`<outdir>/pipeline_info/` has the Nextflow trace, report and timeline. A rerun into the same `outdir` **overwrites** results, so use a new one to keep earlier runs.

Multiple-testing correction, plots and interpretation are outside these workflows.

---

Problems? See [Troubleshooting](TROUBLESHOOTING.md#rvat).
