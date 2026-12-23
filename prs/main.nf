#!/usr/bin/env nextflow

nextflow.enable.dsl = 2

/*
===============================================================================
GEL CloudOS | Polygenic risk score (PRS) scoring for cutaneous melanoma (CM)
Author: Shelley

Purpose
-------
Compute three PRS for every sample of the GEL CM GWAS cohort, one per COJO
weight file (P cut-offs 5e-8, 5e-7, 5e-6), from AggV3 WGS genotypes. Export the
genotypes of all weighted variants for carrier-level analyses.

Design
------
PREP (1 task)      Validate the weight files, build the sample keep list from
                   the GWAS phenotype file, write one plink2 score file per
                   cut-off, and split the union of weighted variant IDs by
                   chromosome.
EXTRACT (1 / chr)  Read each AggV3 chromosome once and keep only the cohort
                   samples and the weighted variants (plink2 --make-pgen).
                   Chromosomes run in parallel.
SCORE (1 task)     Merge the small per-chromosome filesets, then
                   - score each cut-off separately (plink2 --score),
                   - export additive genotypes of all weighted variants,
                     counting the EFFECT_ALLELE (plink2 --export A),
                   - report allele frequencies and missingness in GEL.

Scientific settings
-------------------
Score = sum over variants of WEIGHT x dosage of EFFECT_ALLELE (the _SUM column,
not plink2's per-allele average). Missing genotypes use plink2's default mean
imputation; missingness is reported. No allele-frequency split of the scores.

Inputs (CloudOS parameters, see nextflow.config)
------------------------------------------------
pgen_root    <root>/chrom-N/postproc-pgen/dragen.{pgen,pvar,psam}
pheno_file   GEL_CM_REGENIE.phenotype.tsv (columns FID IID CM)
weights      either one file parameter per cut-off, named weights_p<cut-off>
             without '-' (weights_p5e8, weights_p5e7, weights_p5e6), or
             weights_dir = a directory holding all PRS_weights_p<cut-off>.tsv.
             Each file's name must be PRS_weights_p<cut-off>.tsv, so a file
             given under the wrong cut-off parameter stops the run.

Checks (each stops the run on failure)
--------------------------------------
Weight-file header, row counts, ID/position/allele consistency, numeric
weights, no duplicated IDs, one EFFECT_ALLELE per variant across files; sample
count; variants extracted per chromosome; merged variant and sample counts;
variants used by each score; counted allele of every exported genotype column.

Outputs (<outdir>/)
-------------------
scores/     PRS_scores.tsv (one row per sample) and the raw plink2 .sscore files
genotypes/  PRS_variants_GT.raw and the merged 440-variant PGEN fileset
qc/         variant_qc.tsv, run_summary.tsv, plink2 .afreq/.vmiss/.smiss, logs
prep/       score files, union variant table, keep list, weight checksums
Per-sample files are individual-level data: keep them inside CloudOS.

Documentation
-------------
https://www.cog-genomics.org/plink/2.0/score
https://www.cog-genomics.org/plink/2.0/data#export
https://www.nextflow.io/docs/latest/process.html
===============================================================================
*/


// ============================================================================
// Step 1. Parameter helpers
// ============================================================================

def csvValues(value) {
    def items = value instanceof Collection ? value : value.toString().split(',').toList()
    items.collect { it.toString().trim() }.findAll { it }
}


def chromosomeValues(value) {
    def result = []
    csvValues(value).each { token ->
        if (!(token ==~ /[0-9]+(-[0-9]+)?/)) {
            error "Invalid chromosome selection '${token}'; use 1-22 or 21,22."
        }
        def bounds = token.split('-').collect { it.toInteger() }
        def lo = bounds[0]
        def hi = bounds.size() == 2 ? bounds[1] : lo
        if (lo < 1 || hi > 22 || lo > hi) {
            error "Chromosome selection must be within 1-22: '${token}'."
        }
        result.addAll((lo..hi).toList())
    }
    if (result.size() != result.unique(false).size()) {
        error 'Chromosome selection contains duplicates or overlapping ranges.'
    }
    result.sort()
}


// "5e-8:148,5e-7:217,5e-6:440" -> [ '5e-8': 148, ... ]
def expectedCounts(value) {
    def counts = [:]
    csvValues(value).each { token ->
        def parts = token.split(':')
        if (parts.size() != 2 || !(parts[1] ==~ /[0-9]+/)) {
            error "Invalid --expected_variants entry '${token}'; use cut-off:count."
        }
        counts[parts[0].trim()] = parts[1].toInteger()
    }
    counts
}


// ============================================================================
// Step 2. PREP: validate weights, build keep list and score files
// ============================================================================

process PREP {

    tag 'weights'

    publishDir "${params.outdir}/prep", mode: 'copy', overwrite: true, failOnError: true

    input:

    path weight_files
    path phenotype, name: 'phenotype.tsv'
    val cutoffs
    val expected_variants
    val chromosomes

    output:

    path 'ids.chr*.txt', emit: ids
    path 'keep.txt', emit: keep
    path 'score.p*.tsv', emit: score_files
    path 'export_allele.txt', emit: export_allele
    path 'union_variants.tsv', emit: union_table
    path 'expected_counts.tsv', emit: expected
    path 'weights.sha256', emit: checksums
    path 'prep.console.log'

    script:

    def cutoff_list = cutoffs.join(' ')
    def expected_list = cutoffs.collect { expected_variants[it] }.join(' ')
    def chromosome_list = chromosomes.join(' ')

    """
    main() {

    echo "============================================================"
    echo "PREP | cut-offs: ${cutoff_list} | expected: ${expected_list}"
    echo "Selected chromosomes: ${chromosome_list}"
    echo "Expected samples: ${params.expected_samples}"
    date -u

    EXPECTED_HEADER='CHR BP SNP GEL_ID REF ALT EFFECT_ALLELE OTHER_ALLELE WEIGHT bJ_se pJ freq freq_geno FREQ_RATIO MAF_CLASS b se p n'

    # ------------------------------------------------------------------
    # 1. Checksums of the weight files as received
    # ------------------------------------------------------------------
    sha256sum PRS_weights_p*.tsv | sort -k2,2 > weights.sha256
    cat weights.sha256

    # ------------------------------------------------------------------
    # 2. Validate each weight file and write one score file per cut-off
    #    Score file columns: ID, effect allele, weight (plink2 --score 1 2 3)
    # ------------------------------------------------------------------
    set -- ${expected_list}
    for CUT in ${cutoff_list}; do
        EXPECTED_N=\$1; shift
        WF="PRS_weights_p\${CUT}.tsv"
        [[ -s "\${WF}" ]] || { echo "[ERROR] Missing weight file \${WF}" >&2; exit 1; }

        HEADER=\$(head -n 1 "\${WF}" | tr '\\t' ' ' | tr -d '\\r')
        [[ "\${HEADER}" == "\${EXPECTED_HEADER}" ]] || {
            echo "[ERROR] Unexpected header in \${WF}: \${HEADER}" >&2; exit 1; }

        awk -F'\\t' -v OFS='\\t' -v wf="\${WF}" -v expected="\${EXPECTED_N}" '
            NR == 1 { print "ID", "A1", "WEIGHT"; next }
            {
                if (NF != 19) { print "[ERROR] " wf " line " NR ": " NF " fields" > "/dev/stderr"; bad = 1; exit 1 }
                if (\$1 !~ /^[0-9]+\$/ || \$1 < 1 || \$1 > 22) { print "[ERROR] " wf " line " NR ": CHR " \$1 > "/dev/stderr"; bad = 1; exit 1 }
                id = "chr" \$1 ":" \$2 ":" \$5 ":" \$6
                if (\$4 != id) { print "[ERROR] " wf " line " NR ": GEL_ID " \$4 " != " id > "/dev/stderr"; bad = 1; exit 1 }
                if (\$3 != "DRAGEN:" id) { print "[ERROR] " wf " line " NR ": SNP " \$3 > "/dev/stderr"; bad = 1; exit 1 }
                if (!((\$7 == \$5 && \$8 == \$6) || (\$7 == \$6 && \$8 == \$5))) { print "[ERROR] " wf " line " NR ": alleles" > "/dev/stderr"; bad = 1; exit 1 }
                if (\$9 !~ /^-?[0-9]*[.]?[0-9]+([eE][-+]?[0-9]+)?\$/) { print "[ERROR] " wf " line " NR ": WEIGHT " \$9 > "/dev/stderr"; bad = 1; exit 1 }
                if (seen[\$4]++) { print "[ERROR] " wf ": duplicated GEL_ID " \$4 > "/dev/stderr"; bad = 1; exit 1 }
                n++
                print \$4, \$7, \$9
            }
            END {
                if (bad) exit 1
                if (n != expected) { print "[ERROR] " wf ": " n " variants, expected " expected > "/dev/stderr"; exit 1 }
            }' "\${WF}" > "score.p\${CUT}.all.tsv"
        echo "[PASS] \${WF}: \${EXPECTED_N} variants, header and row checks passed"
    done

    # ------------------------------------------------------------------
    # 3. Union of weighted variants: one EFFECT_ALLELE per variant
    # ------------------------------------------------------------------
    awk -F'\\t' -v OFS='\\t' -v cutoffs="${cutoff_list}" '
        BEGIN {
            nc = split(cutoffs, cut, " ")
            for (i = 1; i <= nc; i++) col[ "PRS_weights_p" cut[i] ".tsv" ] = i
        }
        FNR == 1 { k = col[FILENAME]; next }
        {
            id = \$4
            if (id in ea) {
                if (ea[id] != \$7) { print "[ERROR] EFFECT_ALLELE differs across files for " id > "/dev/stderr"; bad = 1; exit 1 }
            } else {
                order[++n] = id; ea[id] = \$7; oa[id] = \$8; chr[id] = \$1; bp[id] = \$2
                ref[id] = \$5; alt[id] = \$6; cls[id] = \$15; fq[id] = \$12; fg[id] = \$13
            }
            inset[id, k] = 1
        }
        END {
            if (bad) exit 1
            printf "ID\\tCHR\\tBP\\tREF\\tALT\\tEFFECT_ALLELE\\tOTHER_ALLELE\\tMAF_CLASS\\tfreq\\tfreq_geno"
            for (i = 1; i <= nc; i++) printf "\\tin_p%s", cut[i]
            printf "\\n"
            for (j = 1; j <= n; j++) {
                id = order[j]
                printf "%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s", id, chr[id], bp[id], ref[id], alt[id], ea[id], oa[id], cls[id], fq[id], fg[id]
                for (i = 1; i <= nc; i++) printf "\\t%d", ((id, i) in inset) ? 1 : 0
                printf "\\n"
            }
        }' \$(for CUT in ${cutoff_list}; do echo "PRS_weights_p\${CUT}.tsv"; done) > union_variants.all.tsv
    echo "[PASS] Union: \$(( \$(wc -l < union_variants.all.tsv) - 1 )) variants, one EFFECT_ALLELE each"

    # ------------------------------------------------------------------
    # 4. Restrict to the selected chromosomes; split IDs by chromosome
    # ------------------------------------------------------------------
    awk -F'\\t' -v OFS='\\t' -v chroms="${chromosome_list}" '
        BEGIN { n = split(chroms, c, " "); for (i = 1; i <= n; i++) keep[c[i]] = 1 }
        NR == 1 || (\$2 in keep)' union_variants.all.tsv > union_variants.tsv

    awk -F'\\t' 'NR > 1 { print \$1 > ("ids.chr" \$2 ".txt") }' union_variants.tsv
    awk -F'\\t' -v OFS='\\t' 'NR > 1 { print \$1, \$6 }' union_variants.tsv > export_allele.txt

    {
        printf "key\\tvalue\\n"
        printf "union_selected\\t%d\\n" "\$(( \$(wc -l < union_variants.tsv) - 1 ))"
        for CUT in ${cutoff_list}; do
            awk -F'\\t' -v OFS='\\t' 'NR == FNR { if (FNR > 1) sel[\$1] = 1; next }
                                    FNR == 1 || (\$1 in sel)' union_variants.tsv "score.p\${CUT}.all.tsv" > "score.p\${CUT}.tsv"
            printf "cutoff_%s\\t%d\\n" "\${CUT}" "\$(( \$(wc -l < "score.p\${CUT}.tsv") - 1 ))"
        done
        for C in ${chromosome_list}; do
            [[ -s "ids.chr\${C}.txt" ]] && printf "chr_%s\\t%d\\n" "\${C}" "\$(wc -l < "ids.chr\${C}.txt")"
        done
    } > expected_counts.tsv
    rm -f score.p*.all.tsv union_variants.all.tsv
    cat expected_counts.tsv

    # ------------------------------------------------------------------
    # 5. Keep list (#FID IID) from the GWAS phenotype file
    # ------------------------------------------------------------------
    awk -F'\\t' -v OFS='\\t' -v expected="${params.expected_samples}" '
        NR == 1 {
            for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); col[h] = i }
            if (!col["FID"] || !col["IID"]) { print "[ERROR] phenotype file needs FID and IID columns" > "/dev/stderr"; bad = 1; exit 1 }
            print "#FID", "IID"; next
        }
        {
            iid = \$(col["IID"])
            if (iid == "" || dup[iid]++) { print "[ERROR] empty or duplicated IID at line " NR > "/dev/stderr"; bad = 1; exit 1 }
            print \$(col["FID"]), iid; n++
        }
        END {
            if (bad) exit 1
            if (n != expected) { print "[ERROR] keep list has " n " samples, expected " expected > "/dev/stderr"; exit 1 }
        }' phenotype.tsv > keep.txt
    echo "[PASS] Keep list: ${params.expected_samples} samples"

    echo "[PASS] PREP finished"
    date -u
    }

    main 2>&1 | tee prep.console.log
    """
}


// ============================================================================
// Step 3. EXTRACT: cohort samples x weighted variants, one task per chromosome
// ============================================================================

process EXTRACT {

    tag "chr${chr}"

    publishDir "${params.outdir}/qc/extract_logs", mode: 'copy', overwrite: true,
        failOnError: true, pattern: '*.{log,console.log}'

    input:

    tuple val(chr),
          path(ids, name: 'ids.txt'),
          path(pgen, name: 'dragen.pgen'),
          path(pvar, name: 'dragen.pvar'),
          path(psam, name: 'dragen.psam')
    path keep, name: 'keep.txt'

    output:

    path "chr${chr}.prs.{pgen,pvar,psam}", emit: pfiles
    path "chr${chr}.prs.log"
    path "chr${chr}.extract.console.log"

    script:

    // Leave headroom below the task allocation for plink2 workspace.
    def mem_mb = Math.max(1000, (task.memory.toMega() * 0.85) as int)

    """
    main() {

    echo "============================================================"
    echo "EXTRACT | chr${chr} | CPUs: ${task.cpus} | plink2 memory: ${mem_mb} MB"
    plink2 --version
    date -u

    EXPECTED_VARIANTS=\$(( \$(wc -l < ids.txt) ))

    plink2 \\
        --pfile dragen \\
        --keep keep.txt \\
        --extract ids.txt \\
        --make-pgen \\
        --threads ${task.cpus} \\
        --memory ${mem_mb} \\
        --out chr${chr}.prs

    N_VARIANTS=\$(grep -vc '^#' chr${chr}.prs.pvar || true)
    N_SAMPLES=\$(grep -vc '^#' chr${chr}.prs.psam || true)

    [[ "\${N_VARIANTS}" -eq "\${EXPECTED_VARIANTS}" ]] || {
        echo "[ERROR] chr${chr}: extracted \${N_VARIANTS} variants, expected \${EXPECTED_VARIANTS}" >&2; exit 1; }
    [[ "\${N_SAMPLES}" -eq ${params.expected_samples} ]] || {
        echo "[ERROR] chr${chr}: \${N_SAMPLES} samples, expected ${params.expected_samples}" >&2; exit 1; }

    echo "[PASS] chr${chr}: \${N_VARIANTS} variants x \${N_SAMPLES} samples"
    date -u
    }

    main 2>&1 | tee chr${chr}.extract.console.log
    """
}


// ============================================================================
// Step 4. SCORE: merge, score each cut-off, export genotypes, QC
// ============================================================================

process SCORE {

    tag 'score'

    publishDir "${params.outdir}", mode: 'copy', overwrite: true, failOnError: true,
        saveAs: { name ->
            if (name.startsWith('PRS_scores') || name.endsWith('.sscore') || name.endsWith('.sscore.vars')) return "scores/${name}"
            if (name ==~ /PRS_variants(_qc|_missing)?[.](afreq|vmiss|smiss|log)/) return "qc/${name}"
            if (name.startsWith('PRS_variants')) return "genotypes/${name}"
            return "qc/${name}"
        }

    input:

    path pfiles
    path score_files
    path export_allele, name: 'export_allele.txt'
    path union_table, name: 'union_variants.tsv'
    path expected, name: 'expected_counts.tsv'
    path checksums, name: 'weights.sha256'
    val cutoffs
    val complete_run

    output:

    path 'PRS_scores.tsv', emit: scores
    path 'score.p*.sscore'
    path 'score.p*.sscore.vars'
    path 'PRS_variants_GT.raw', emit: genotypes
    path 'PRS_variants.{pgen,pvar,psam}'
    path 'PRS_variants_qc.afreq'
    path 'PRS_variants_missing.{vmiss,smiss}'
    path 'variant_qc.tsv'
    path 'run_summary.tsv', emit: summary
    path '*.log'

    script:

    def cutoff_list = cutoffs.join(' ')
    def mem_mb = Math.max(1000, (task.memory.toMega() * 0.85) as int)
    def plink = "--threads ${task.cpus} --memory ${mem_mb}"

    """
    main() {

    echo "============================================================"
    echo "SCORE | cut-offs: ${cutoff_list} | complete run: ${complete_run}"
    plink2 --version
    date -u

    expected() { awk -F'\\t' -v k="\$1" '\$1 == k { print \$2; f = 1 } END { if (!f) exit 1 }' expected_counts.tsv; }
    UNION_N=\$(expected union_selected)

    # ------------------------------------------------------------------
    # 1. Merge the per-chromosome filesets in chromosome order
    # ------------------------------------------------------------------
    ls chr*.prs.pgen | sed 's/[.]pgen\$//' | sort -V > merge_list.txt
    echo "Filesets to merge: \$(wc -l < merge_list.txt)"

    if [[ \$(wc -l < merge_list.txt) -eq 1 ]]; then
        plink2 --pfile "\$(cat merge_list.txt)" --make-pgen ${plink} --out PRS_variants
    else
        plink2 --pmerge-list merge_list.txt pfile --make-pgen --delete-pmerge-result ${plink} --out PRS_variants
    fi

    N_VARIANTS=\$(grep -vc '^#' PRS_variants.pvar || true)
    N_SAMPLES=\$(grep -vc '^#' PRS_variants.psam || true)
    [[ "\${N_VARIANTS}" -eq "\${UNION_N}" ]] || {
        echo "[ERROR] merged fileset has \${N_VARIANTS} variants, expected \${UNION_N}" >&2; exit 1; }
    [[ "\${N_SAMPLES}" -eq ${params.expected_samples} ]] || {
        echo "[ERROR] merged fileset has \${N_SAMPLES} samples, expected ${params.expected_samples}" >&2; exit 1; }
    echo "[PASS] Merged: \${N_VARIANTS} variants x \${N_SAMPLES} samples"

    # ------------------------------------------------------------------
    # 2. One score per cut-off: sum of WEIGHT x EFFECT_ALLELE dosage
    #    Default mean imputation of missing genotypes is kept.
    # ------------------------------------------------------------------
    for CUT in ${cutoff_list}; do
        plink2 --pfile PRS_variants \\
            --score "score.p\${CUT}.tsv" 1 2 3 header cols=+scoresums list-variants \\
            ${plink} --out "score.p\${CUT}"

        USED=\$(grep -c '^chr' "score.p\${CUT}.sscore.vars" || true)
        WANT=\$(expected "cutoff_\${CUT}")
        [[ "\${USED}" -eq "\${WANT}" ]] || {
            echo "[ERROR] score p\${CUT}: \${USED} variants used, expected \${WANT}" >&2; exit 1; }
        echo "[PASS] score p\${CUT}: \${USED} variants used"
    done

    # ------------------------------------------------------------------
    # 3. One table: IID, then the summed score and allele count per cut-off
    # ------------------------------------------------------------------
    awk -F'\\t' -v OFS='\\t' -v cutoffs="${cutoff_list}" -v expected="${params.expected_samples}" '
        BEGIN { nc = split(cutoffs, cut, " "); for (i = 1; i <= nc; i++) fi_of["score.p" cut[i] ".sscore"] = i }
        FNR == 1 {
            k = fi_of[FILENAME]; delete col
            for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); col[h] = i }
            if (!col["IID"] || !col["SCORE1_SUM"] || !col["ALLELE_CT"]) {
                print "[ERROR] " FILENAME ": missing IID, ALLELE_CT or SCORE1_SUM column" > "/dev/stderr"; bad = 1; exit 1 }
            next
        }
        {
            iid = \$(col["IID"])
            if (k == 1) { order[++n] = iid } else if (!((iid, 1) in sum)) {
                print "[ERROR] " FILENAME ": sample " NR " not in the first score file" > "/dev/stderr"; bad = 1; exit 1 }
            if ((iid, k) in sum) { print "[ERROR] duplicated IID in " FILENAME > "/dev/stderr"; bad = 1; exit 1 }
            sum[iid, k] = \$(col["SCORE1_SUM"]); act[iid, k] = \$(col["ALLELE_CT"]); cnt[k]++
        }
        END {
            if (bad) exit 1
            for (i = 1; i <= nc; i++) if (cnt[i] != expected) {
                print "[ERROR] score p" cut[i] ": " cnt[i] " samples, expected " expected > "/dev/stderr"; exit 1 }
            printf "IID"
            for (i = 1; i <= nc; i++) printf "\\tPRS_p%s", cut[i]
            for (i = 1; i <= nc; i++) printf "\\tALLELE_CT_p%s", cut[i]
            printf "\\n"
            for (j = 1; j <= n; j++) {
                iid = order[j]; printf "%s", iid
                for (i = 1; i <= nc; i++) printf "\\t%s", sum[iid, i]
                for (i = 1; i <= nc; i++) printf "\\t%s", act[iid, i]
                printf "\\n"
            }
        }' \$(for CUT in ${cutoff_list}; do echo "score.p\${CUT}.sscore"; done) > PRS_scores.tsv
    echo "[PASS] PRS_scores.tsv: \$(( \$(wc -l < PRS_scores.tsv) - 1 )) samples"

    # ------------------------------------------------------------------
    # 4. Additive genotypes of all weighted variants, counting EFFECT_ALLELE
    # ------------------------------------------------------------------
    plink2 --pfile PRS_variants --export A include-alt \\
        --export-allele export_allele.txt ${plink} --out PRS_variants_GT

    # Header columns 7.. are "<ID>_<counted allele>(/<other allele>)".
    head -n 1 PRS_variants_GT.raw | tr '\\t' '\\n' | awk -v union="\${UNION_N}" '
        NR == FNR { ea[\$1] = \$2; next }
        FNR <= 6 { next }
        {
            name = \$0; sub(/[(].*\$/, "", name)
            u = index(name, "_"); id = substr(name, 1, u - 1); counted = substr(name, u + 1)
            n++
            if (!(id in ea) || ea[id] != counted) { print "[ERROR] genotype column " \$0 ": counted allele is not the EFFECT_ALLELE" > "/dev/stderr"; bad = 1; exit 1 }
        }
        END {
            if (bad) exit 1
            if (n != union) { print "[ERROR] genotype export has " n " variant columns, expected " union > "/dev/stderr"; exit 1 }
        }' export_allele.txt -
    echo "[PASS] PRS_variants_GT.raw: \${UNION_N} variant columns, all counting the EFFECT_ALLELE"

    # ------------------------------------------------------------------
    # 5. Allele frequency and missingness in GEL
    # ------------------------------------------------------------------
    plink2 --pfile PRS_variants --freq ${plink} --out PRS_variants_qc
    plink2 --pfile PRS_variants --missing ${plink} --out PRS_variants_missing

    # Variant table: meta/ref-panel frequencies next to the GEL EAF.
    awk -F'\\t' -v OFS='\\t' '
        FILENAME == "PRS_variants_qc.afreq" {
            if (FNR == 1) { for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); a[h] = i }
                            af = a["ALT_FREQS"] ? a["ALT_FREQS"] : a["ALT1_FREQ"]
                            if (!a["ID"] || !a["ALT"] || !af) { print "[ERROR] unexpected .afreq header" > "/dev/stderr"; bad = 1; exit 1 }
                            next }
            altf[\$(a["ID"])] = \$(af); altallele[\$(a["ID"])] = \$(a["ALT"]); next
        }
        FILENAME == "PRS_variants_missing.vmiss" {
            if (FNR == 1) { for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); m[h] = i }
                            if (!m["ID"] || !m["F_MISS"]) { print "[ERROR] unexpected .vmiss header" > "/dev/stderr"; bad = 1; exit 1 }
                            next }
            fmiss[\$(m["ID"])] = \$(m["F_MISS"]); next
        }
        FNR == 1 { print \$1, \$2, \$3, \$6, \$7, \$8, "freq_meta", "freq_geno", "GEL_EAF", "GEL_F_MISS"; next }
        {
            id = \$1
            if (!(id in altf) || !(id in fmiss)) { print "[ERROR] " id " missing from .afreq or .vmiss" > "/dev/stderr"; bad = 1; exit 1 }
            eaf = (\$6 == altallele[id]) ? altf[id] : 1 - altf[id]
            print id, \$2, \$3, \$6, \$7, \$8, \$9, \$10, eaf, fmiss[id]
        }
        END { if (bad) exit 1 }' PRS_variants_qc.afreq PRS_variants_missing.vmiss union_variants.tsv > variant_qc.tsv

    # ------------------------------------------------------------------
    # 6. Run summary (aggregate values only)
    # ------------------------------------------------------------------
    {
        printf "key\\tvalue\\n"
        printf "plink2_version\\t%s\\n" "\$(plink2 --version | head -n 1)"
        printf "container\\t%s\\n" "${params.plink2_image}"
        printf "complete_run_all_22_chromosomes\\t%s\\n" "${complete_run}"
        printf "samples\\t%s\\n" "\${N_SAMPLES}"
        printf "variants_union\\t%s\\n" "\${N_VARIANTS}"
        for CUT in ${cutoff_list}; do
            printf "variants_used_p%s\\t%s\\n" "\${CUT}" "\$(grep -c '^chr' "score.p\${CUT}.sscore.vars")"
        done
        awk -F'\\t' 'NR == 1 { for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); c[h] = i }; next }
                     { f = \$(c["F_MISS"]) + 0; if (f > mx) mx = f; if (f > 0) nz++ }
                     END { printf "variants_with_missing_GT\\t%d\\nmax_variant_F_MISS\\t%g\\n", nz, mx }' PRS_variants_missing.vmiss
        awk -F'\\t' 'NR == 1 { for (i = 1; i <= NF; i++) { h = \$i; sub(/^#/, "", h); c[h] = i }; next }
                     { f = \$(c["F_MISS"]) + 0; if (f > mx) mx = f; if (f > 0) nz++ }
                     END { printf "samples_with_missing_GT\\t%d\\nmax_sample_F_MISS\\t%g\\n", nz, mx }' PRS_variants_missing.smiss
        awk '{ printf "sha256_%s\\t%s\\n", \$2, \$1 }' weights.sha256
        printf "finished_utc\\t%s\\n" "\$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > run_summary.tsv
    cat run_summary.tsv

    echo "[PASS] SCORE finished"
    }

    main 2>&1 | tee score.console.log
    """
}


// ============================================================================
// Step 5. Workflow
// ============================================================================

workflow {

    if (params.help) {
        log.info '''
GEL CM PRS scoring pipeline
Required: --pgen_root --pheno_file
          --expected_samples <number of samples in pheno_file>
          and either
          --weights_p5e8 --weights_p5e7 --weights_p5e6 (one file per cut-off)
          or --weights_dir (directory with PRS_weights_p<cut-off>.tsv)
Default:  --cutoffs 5e-8,5e-7,5e-6
          --expected_variants 5e-8:148,5e-7:217,5e-6:440
          --chromosomes 1-22
Output:   --outdir PRS-Scoring/Results
Pilot:    --chromosomes 22 (scores then cover chr22 variants only)
CloudOS supplies the execution backend and work directory.
'''
        return
    }

    ['pgen_root', 'pheno_file', 'expected_samples'].each { name ->
        if (!params[name]?.toString()?.trim()) error "Missing required parameter --${name}"
    }
    if (!params.outdir?.toString()?.trim()) error '--outdir must not be empty.'
    if (!(params.expected_samples.toString() ==~ /[1-9][0-9]*/)) error '--expected_samples must be a positive integer.'

    def chromosomes = chromosomeValues(params.chromosomes)
    def cutoffs = csvValues(params.cutoffs)
    def expected_variants = expectedCounts(params.expected_variants)
    if (!cutoffs || cutoffs.unique(false).size() != cutoffs.size()) error '--cutoffs must be unique and non-empty.'
    cutoffs.each { cut ->
        if (!(cut ==~ /[0-9]+e-[0-9]+/)) error "Invalid cut-off '${cut}'; use e.g. 5e-8."
        if (!expected_variants.containsKey(cut)) error "No expected variant count for cut-off ${cut}."
    }
    def complete_run = (chromosomes == (1..22).toList())

    log.info "Cut-offs: ${cutoffs.join(',')} | Chromosomes: ${chromosomes.join(',')} | Complete run: ${complete_run}"
    log.info "Container: ${params.plink2_image} | Results: ${params.outdir}"

    // Weight files: one parameter per cut-off (weights_p5e8, ...) or weights_dir.
    // Exactly one of the two modes; each file must be named PRS_weights_p<cut>.tsv.
    def per_file_params = cutoffs.collect { cut -> 'weights_p' + cut.replace('-', '') }
    def given_files = per_file_params.findAll { name -> params[name]?.toString()?.trim() }
    def has_dir = params.weights_dir?.toString()?.trim() as boolean
    if (has_dir && given_files) error "Give either --weights_dir or the per-cut-off files (${per_file_params.join(', ')}), not both."
    if (!has_dir && given_files.size() != per_file_params.size()) {
        def missing = per_file_params - given_files
        error "Missing weight files: --${missing.join(', --')} (or give --weights_dir)."
    }
    def weight_files = cutoffs.collect { cut ->
        def f = has_dir
            ? file("${params.weights_dir}/PRS_weights_p${cut}.tsv", checkIfExists: true)
            : file(params['weights_p' + cut.replace('-', '')].toString(), checkIfExists: true)
        if (f.name != "PRS_weights_p${cut}.tsv")
            error "Weight file for cut-off ${cut} is named '${f.name}'; expected 'PRS_weights_p${cut}.tsv'."
        log.info "Weights ${cut}: ${f}"
        f
    }
    weights_ch = channel.value(weight_files)
    pheno_ch = channel.value(file(params.pheno_file, checkIfExists: true))

    PREP(weights_ch, pheno_ch, cutoffs, expected_variants, chromosomes)

    // ids.chrN.txt -> [N, file]; only chromosomes carrying weighted variants
    ids_ch = PREP.out.ids.flatten().map { f ->
        tuple((f.name =~ /^ids[.]chr([0-9]+)[.]txt$/)[0][1].toInteger(), f)
    }

    genotype_ch = channel.fromList(chromosomes).map { chr ->
        def root = "${params.pgen_root}/chrom-${chr}/postproc-pgen"
        tuple(chr,
            file("${root}/dragen.pgen", checkIfExists: true),
            file("${root}/dragen.pvar", checkIfExists: true),
            file("${root}/dragen.psam", checkIfExists: true))
    }

    extract_in = ids_ch.join(genotype_ch).map { chr, ids, pgen, pvar, psam ->
        tuple(chr, ids, pgen, pvar, psam)
    }

    // PREP has only value inputs, so its outputs are value channels and are
    // reused by every EXTRACT task.
    EXTRACT(extract_in, PREP.out.keep)

    SCORE(EXTRACT.out.pfiles.collect(),
          PREP.out.score_files,
          PREP.out.export_allele,
          PREP.out.union_table,
          PREP.out.expected,
          PREP.out.checksums,
          cutoffs,
          complete_run)
}
