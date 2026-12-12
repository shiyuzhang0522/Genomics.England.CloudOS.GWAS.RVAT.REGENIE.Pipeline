# Reference: software, CloudOS submission details and troubleshooting

[← Back to the main README](../README.md)

## Repository map: entry scripts and companion configs

| Stage | Workflow entry script | Companion configuration |
| --- | --- | --- |
| Shared genotype QC | [`01_shared_QC/main.nf`](../01_shared_QC/main.nf) | `01_shared_QC/nextflow.config` |
| LD pruning | [`02_LD_pruning/main.nf`](../02_LD_pruning/main.nf) | `02_LD_pruning/nextflow.config` |
| REGENIE Step 1 | [`Step.1.REGENIE/main.nf`](../Step.1.REGENIE/main.nf) | `Step.1.REGENIE/nextflow.config` |
| Single-variant GWAS | [`Step.2.GWAS/main.nf`](../Step.2.GWAS/main.nf) | `Step.2.GWAS/nextflow.config` |
| VEP annotation extraction | [`WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/main.nf`](../WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/main.nf) | `nextflow.config` in that same directory |
| Rare protein-coding association | [`WGS-RV-pipeline/RV-protein-coding/RV-protein-coding.main.nf`](../WGS-RV-pipeline/RV-protein-coding/RV-protein-coding.main.nf) | `RV-protein-coding-nextflow.config` in that same directory |
| Rare melanocyte cCRE association | [`WGS-RV-pipeline/RV-cCRE/RV-cCRE.main.nf`](../WGS-RV-pipeline/RV-cCRE/RV-cCRE.main.nf) | `RV-cCRE-nextflow.config` in that same directory |
| Rare ncRNA/pseudogene exonic association | [`WGS-RV-pipeline/RV-ncRNA/main.nf`](../WGS-RV-pipeline/RV-ncRNA/main.nf) | [`WGS-RV-pipeline/RV-ncRNA/nextflow.config`](../WGS-RV-pipeline/RV-ncRNA/nextflow.config) |

Supporting files:

- `02_LD_pruning/01_extract_LD_pruned_variants.sh` and `02_merge_HQ_pruned_variants.sh`: interactive extraction and merging of the Step 1 genotypes.
- `Step.2.GWAS/run_REGENIE_step2_chr.sh` and `generate_chr_scripts.sh`: an alternative interactive GWAS route.
- `WGS-RV-pipeline/RV-protein-coding/Extract.VEP.Annotations/scripts/`: VEP extraction, chromosome merging, and coding-mask builders.
- `WGS-RV-pipeline/RV-cCRE/masks/`: cCRE score extraction and mask construction.
- `WGS-RV-pipeline/RV-ncRNA/masks/`: ncRNA GERP/CADD extraction and mask construction. The ncRNA JARVIS extractor is one directory above `masks/`.
- `containers/`: Dockerfiles for PLINK2, REGENIE, and the VEP/annotation utilities.
- `WGS-RV-pipeline/Inputs.md` and `Step.2.GWAS/REGENIE.Step.2.interactive.session` are currently empty; they are not input specifications or executable instructions.

```text
AggV3 chromosome PGENs + site-QC lists + analysis sample list
  -> shared QC -> HQ common-SNP PGENs
  -> LD pruning -> chromosome-specific retained marker lists
  -> interactive extraction -> chromosome-specific pruned PGENs
  -> interactive merge -> genome-wide Step 1 PGEN/PVAR/PSAM
  -> REGENIE Step 1 + phenotype/covariates -> LOCO predictions

Original AggV3 PGENs + site-QC lists + phenotype/covariates + LOCO
  -> REGENIE Step 2 GWAS
  OR
  + prepared masks + gnomAD exclusions -> rare-variant Step 2
       |- protein-coding genes
       |- melanocyte cis-regulatory elements (cCREs)
       `- ncRNA/pseudogene exons
```

The common-SNP/MAF filter belongs to the **Step 1 backbone**. Do not substitute the HQ-common or LD-pruned genotypes/lists for the original genotypes and site-QC lists in rare-variant testing.

## Software and containers

You need a GEL CloudOS account, access to the relevant AggV3 data and your study inputs, and a workspace capable of running Nextflow jobs. GEL describes access and platform support in its [CloudOS guide](https://re-docs.genomicsengland.co.uk/cloudos/); detailed CloudOS application documentation is available through the support route linked there.

The workflows use Nextflow DSL2. Existing QC/pruning documentation reports runs with Nextflow `24.04.4`; the rare-variant configurations declare `>=22.10.0`. Record the actual version used by your CloudOS submission rather than assuming every release has been tested.

| Purpose | Configured container image | Interactive requirements |
| --- | --- | --- |
| QC, pruning, extraction, merge | `ghcr.io/shiyuzhang0522/gel-gwas-regenie-plink2:alpha7-20260808` | PLINK2; Linux/Bash utilities |
| REGENIE Steps 1 and 2 | `ghcr.io/shiyuzhang0522/regenie:4.1.2` | REGENIE 4.1.2 for the interactive alternative |
| VEP extraction | `ghcr.io/shiyuzhang0522/gel-vep-extractor:v1.1.0` | Python, bcftools; annotation helpers also use bedtools and `bigWigToBedGraph` |
| Coding masks | No dedicated mask-builder container configured | Python >=3.10, numpy, pandas, **pyarrow** |
| cCRE/ncRNA masks | No dedicated mask-builder container configured | R with `data.table` and `optparse` |

The VEP Dockerfile includes several annotation utilities but does **not** install pyarrow or the R mask-builder dependencies. Check the active interactive environment before starting. The VEP chromosome merger requires Bash >=4.3 and Linux/GNU utilities; these helpers are intended for a CloudOS Linux session, not an unmodified macOS shell.

### Inputs prepared outside this repository

Supply the analysis cohort/keep list, phenotype and covariates, per-chromosome PASS-or-LowMLSQ variant lists, and access to the chromosome genotypes. Cohort definition, ancestry/relatedness decisions, phenotype derivation, and creation of those site-QC lists are not automated here.

Rare analyses additionally require gnomAD exclusion lists and reference resources. The repository does not generate the gnomAD lists, Ensembl gene/exon reference tables, melanocyte cCRE BED, or GERP/JARVIS bigWigs. VEP extraction requires a pre-existing functional-annotation shard manifest and VCF/index files.

## CloudOS submission (detailed notes)

1. Choose a stage from the repository map and record the source commit/tag. Make the required input files and directories available through your CloudOS workspace.
2. Import your chosen GitHub workflow revision using your workspace's supported import procedure. Confirm **both** the entry script and its matching configuration; the repository root has no default entry script or configuration.
3. The existing LD-pruning guide documents an import interface that expects root-level `main.nf` and `nextflow.config`. For that interface, prepare a **separate deployment copy or branch in your own fork**, placing the chosen stage's script/config at those root names and preserving supporting directories. For coding/cCRE workflows, this also means renaming their differently named entry/config files in that deployment copy. Keep the canonical source files in their original locations. If your workspace supports explicit script/config selection, use the pair in the table instead.
4. Enter the stage's parameter names and values below. Choose file/directory inputs accessible to batch tasks; an interactive session's `/home/vscode/session_data/...` path is not automatically accessible in AWS Batch. Use workspace-resolved locations rather than inventing bucket paths.
5. Confirm the execution backend, queue, work directory, container access, and resource allocation provided by CloudOS. The repository does not supply a complete standalone AWS account/queue setup. The VEP config explicitly sets `awsbatch`, `eu-west-2`, and `workDir='work'`; ensure CloudOS applies the correct workspace work directory and settings.
6. Submit, inspect task logs and published outputs, and use a distinct output directory for each stage/run. Transfer interactive preparation outputs into CloudOS-managed storage before using them as batch inputs.

The blocks below show **workflow parameters**, corresponding to Nextflow `--parameter value` arguments. In a form with separate name/value fields, enter the name without `--`. Replace every `/PATH/...` placeholder. They are not standalone shell commands and do not configure AWS execution.

For a separately configured command-line Nextflow environment, the equivalent invocation is `nextflow run <entry-script> -c <matching-config> --parameter value ...`. Run from an isolated stage deployment directory and inspect the resolved configuration to confirm it matches the selected stage. Do not use `-C` to discard CloudOS-generated configuration. See [Nextflow configuration](https://www.nextflow.io/docs/latest/config.html) and [command-line options](https://www.nextflow.io/docs/latest/cli.html).

Most workflows expose a `docker` profile for a separately provisioned local Docker environment. There is no general `cloudos` profile defined here; CloudOS supplies its execution settings.

## Troubleshooting table

Validate every handoff before starting the next stage. A file-presence check or completed Nextflow task does not certify that every association converged or produced a usable P value.

| Check or symptom | What to inspect/do |
| --- | --- |
| Wrong analysis starts | Confirm the chosen entrypoint/config pair. The repository root has no default workflow; select a stage from the repository map. |
| Missing input files | Verify directory level, chromosome naming, exact suffixes, and batch-accessible locations. Interactive paths do not automatically carry into batch tasks. |
| QC/pruning completion | Check all 22 logs and summaries, sample counts, retained markers, and retained + removed = input variants. Do not use historical sample counts as expectations for a new cohort. |
| LD combine fails but chromosome jobs succeeded | Inspect the known `find -type f`/symlink issue, validate all chromosome outputs, then combine lists manually as above. |
| Step 1 genotype-prefix error | Supply `.pgen`, `.pvar`, and `.psam` with the same basename from the completed merge. |
| LOCO/prediction-file error | Pass the LOCO file to Nextflow Step 2. For interactive GWAS, ensure the manually prepared prediction-list path is valid from the task's result directory. |
| VEP extractor not found | Check `projectDir` and `extract_script`; preserve the supporting repository tree or explicitly supply the script path. |
| Mask-builder missing input | Check score-table output-to-mount handoff, reference version/schema, and exact directory names. Fixed script variables are not CLI parameters. |
| Coding chr16 coordinate error | Check whether the documented `chr16fix` builder and matching reference were used; do not silently discard additional genes. |
| Rare input-validation failure | Check phenotype coding, 25-column covariate header, mask label, four-column set list, chromosome, and nonempty inputs. Ensure IDs match PVAR exactly. |
| Exit 137/143 in rare workflows | These statuses trigger up to two retries. Investigate memory limits or interruption; retries do not automatically increase memory. Other errors terminate immediately. |
| Missing/empty association output | Read REGENIE and task logs for input, sample-matching, convergence, or filtering problems. GWAS results are `.regenie.gz`; rare results are `.regenie`. |
| Rare QC TSV shows missing P values | Inspect `missing_log10p` by test together with burden reports and REGENIE logs. Row/set counts alone are insufficient. |

Rare QC summaries count result rows, represented genes/cCREs, and missing `LOG10P` values by test. Review masks actually used, exclusions, sample counts, convergence messages, and unexpected empty/small sets. Downstream multiple-testing decisions, plots, and interpretation are separate from these workflows.

Use Nextflow `-resume` only when the relevant cache and work directory remain available, or use the corresponding supported CloudOS resume mechanism. Resubmitting with an empty/new work directory does not recover cached tasks. Preserve failed-task diagnostics before cleanup. See [Nextflow caching and resuming](https://www.nextflow.io/docs/latest/cache-and-resume.html).

## Adapting the example and provenance

To analyse a different phenotype/cohort, review cohort construction, binary versus quantitative trait handling, phenotype column names, categorical covariates, and sample matching. `CM`, output names, validation checks, and several scientific flags are hard-coded: changing a filename or inventing a `--phenoCol` workflow parameter will not update them. Adapt the relevant scripts in your own fork, then validate the resulting workflow. The current workflows cover autosomes only.

For different regulatory regions or gene annotations, reconsider the cCRE/exon reference, coordinate conventions, transcript-selection rules, score thresholds, and chromosome 16 exclusion. Do not assume that an analysis-specific reference exception transfers to a new study.

Record the source/deployment commits, Nextflow version, container tags (and resolved digests where available), input dataset/reference versions, submitted parameters, final resource configuration, cohort definition, mask-builder logs/audits, and Step 1 model used for each Step 2 run. Keep controlled-data identifiers in the authorised environment; task logs and mask lists may contain them.

This README describes the checked-in implementation and existing stage documentation. It does not assert that a new CloudOS run has been executed or validated. Software is distributed under the repository's [MIT license](../LICENSE); access to GEL datasets is separate.
