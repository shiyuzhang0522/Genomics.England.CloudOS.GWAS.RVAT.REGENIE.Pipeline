# Troubleshooting

[← Back to the main README](../README.md)

Problems we met on GEL CloudOS, and checks for common failures. A finished Nextflow task does not prove that every association converged or gave a usable P value, so check each step's outputs before starting the next.

[CloudOS and launching](#cloudos-and-launching) · [GWAS](#gwas) · [RVAT](#rvat) · [PRS](#prs)

## CloudOS and launching

| Symptom | Cause | What to do |
|---|---|---|
| *"We could not fetch the repository configuration data"* on import | The branch has no `main.nf` / `nextflow.config` at its root | Import a [deployment branch](SETUP.md#41-create-a-deployment-branch), and set *Main file* and *Version* under *Advanced* |
| The wrong analysis starts | Another workflow's deployment branch was chosen | Check *Version*, and that *Revision* is the commit you expect |
| A folder cannot be picked as a data item | CloudOS "virtual folders" only group files in the interface | For PRS, pick each weight file under its own parameter. For folder parameters, choose the results folder of the interactive session that made the files: see [Files or folders?](SETUP.md#42-import-and-run) |
| A batch task cannot find an input | `/home/vscode/session_data/...` exists only inside an interactive session; or the folder level, chromosome naming or file suffix is wrong | Use data items or files saved to the project; compare with the [expected layout](SETUP.md#2-input-files-and-formats) |
| A per-chromosome loop takes hours in an interactive session | Reading AggV3 files is limited by input/output speed | Run chromosomes in parallel: Nextflow, or several jobs at once |
| `-resume` repeats finished tasks | The earlier cache or work directory is gone | Resume only while they still exist, or use CloudOS's own resume option |

## GWAS

| Symptom | Cause | What to do |
|---|---|---|
| QC or pruning looks incomplete | | Check all 22 logs and summaries, sample counts and retained markers; for pruning, retained + removed = input variants. Do not expect another cohort's sample counts |
| LD-pruning combine task fails although all 22 chromosomes succeeded | In code from before December 2026, the file check missed Nextflow's symbolic links | Use the current code. The chromosome results of the failed run are valid, and Step 3 needs only those |
| REGENIE Step 1: genotype-prefix error | `.pgen`, `.pvar` and `.psam` have different base names | Use the three files written by the merge in [Step 3](GWAS.md#step-3-step-1-genotypes) |
| REGENIE Step 2: LOCO or prediction-file error | The `*_pred.list` was given instead of the LOCO file, or its path is no longer valid | Give Nextflow the `.loco` file. In an interactive run, make sure the path inside the list is valid from the result folder |
| Results missing or empty | Input, sample-matching, convergence or filtering problem | Read the REGENIE and task logs. GWAS results end in `.regenie.gz` |

## RVAT

| Symptom | Cause | What to do |
|---|---|---|
| VEP extractor script not found | `extract_vep.py` is neither beside `main.nf` nor at `rvat/01_vep_annotation/` | Keep the repository folders in the deployment branch, or set `--extract_script` |
| A mask builder cannot find its input | The scores were not moved to the builder's input path; or the reference has another version or columns | Check the paths in [Stage 2](RVAT.md#stage-2-masks). Fixed script variables are not command-line options |
| Coding masks: chromosome 16 coordinate error | `ENSG00000310590` is missing from the shared coordinate reference | Use `rvat/02_masks/coding/build_masks.py`, which excludes it, with the matching reference. Do not silently drop other genes |
| ncRNA association cannot find the masks | `mask_dir` points one level too high | Use `REGENIE_ncRNA_masks/REGENIE_inputs` |
| Input validation fails | | Check phenotype coding, the 25-column covariate header, the mask label, the four-column set list, the chromosome, and that no input is empty. IDs must match the PVAR exactly |
| Exit status 137 or 143 | Killed: often out of memory, or an interrupted machine | These are retried up to twice, **without** more memory. If it repeats, raise `task_memory`. Other errors stop the run at once |
| `missing_log10p` above zero in `.qc.tsv` | Some tests gave no P value | Look by test, together with the burden report and REGENIE log |
| Results missing or empty | Input, sample-matching, convergence or filtering problem | Read the REGENIE and task logs. RVAT results end in `.regenie` |

## PRS

| Symptom | Cause | What to do |
|---|---|---|
| `EXTRACT (chr2)` fails with `Error: Out of memory`, exit status 2 | PLINK2 loads the whole chromosome's variant list before extracting; the original default, `extract_memory = 8 GB`, was too small. Exit 2 is not retried automatically | Set `extract_memory = 128 GB`, now the default (the older `deploy/prs-scoring` branch still has 8 GB). Our rerun with it finished all 24 tasks with no failures or retries |
| `weights_dir` cannot be picked | CloudOS virtual folders are not real storage folders | Use `weights_p5e8`, `weights_p5e7` and `weights_p5e6` |
| The run stops on a weight-file name | A file was picked under the wrong parameter, e.g. the 5e-7 file for `weights_p5e8` | Each file must be named `PRS_weights_p<cut-off>.tsv` for its own parameter |
| *"phenotype file needs FID and IID columns"* although they are there | The file is separated by spaces, not tabs | Save it as tab-separated |
| *"extracted N variants, expected M"* | Some weighted variants are not in AggV3 | Remove and record them, then update `expected_variants`: see [PRS Step 1](PRS.md#step-1-prepare-the-weight-files) |
