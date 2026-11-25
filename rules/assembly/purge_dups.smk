"""Purge duplicated regions from the polished assembly."""


rule purge_dups:
    """Calculate read depth, identify duplicated regions, and extract contigs."""

    input:
        assembly=rules.polca.output.fasta,
        reads=LONG_READS,
    output:
        pafs=PURGE_READ_PAFS,
        base_cov=PURGE_BASE_COV,
        stat=PURGE_STAT,
        cutoffs=PURGE_CUTOFFS,
        split_fasta=PURGE_SPLIT_FASTA,
        self_paf=PURGE_SELF_PAF,
        dups_bed=PURGE_DUPS_BED,
        purged=PURGED_FASTA,
        hap=PURGED_HAP_FASTA,
    threads:
        THREADS
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
        preset=config.get("purge_dups", {}).get("minimap2_preset", "map-hifi"),
    log:
        read_alignment=LOG_DIR / f"{SAMPLE}.purge_dups.read_alignment.log",
        coverage=LOG_DIR / f"{SAMPLE}.purge_dups.coverage.log",
        self_alignment=LOG_DIR / f"{SAMPLE}.purge_dups.self_alignment.log",
        duplicates=LOG_DIR / f"{SAMPLE}.purge_dups.log",
        get_seqs=LOG_DIR / f"{SAMPLE}.purge_dups.get_seqs.log",
    conda:
        "../../envs/assembly.yaml"
    shell:
        """
        mkdir -p {LOG_DIR:q} {params.output_dir:q}
        work_dir=$(mktemp -d {params.output_dir:q}/.purge_dups.XXXXXX)
        trap 'rm -rf -- "$work_dir"' EXIT

        pafs=({output.pafs:q})
        i=0
        for read in {input.reads:q}; do
            minimap2 -t {threads} -x {params.preset:q} {input.assembly:q} "$read" \
                | gzip -c > "${{pafs[i]}}"
            test -s "${{pafs[i]}}"
            i=$((i + 1))
        done > {log.read_alignment:q} 2>&1

        pbcstat -O "$work_dir" {output.pafs:q} > {log.coverage:q} 2>&1
        mv "$work_dir/PB.base.cov" {output.base_cov:q}
        mv "$work_dir/PB.stat" {output.stat:q}
        test -s {output.base_cov:q}
        test -s {output.stat:q}
        calcuts {output.stat:q} > {output.cutoffs:q} 2>> {log.coverage:q}
        test -s {output.cutoffs:q}

        split_fa {input.assembly:q} > {output.split_fasta:q} 2> {log.self_alignment:q}
        test -s {output.split_fasta:q}
        minimap2 -t {threads} -x asm5 -DP {output.split_fasta:q} \
            {output.split_fasta:q} 2>> {log.self_alignment:q} \
            | gzip -c > {output.self_paf:q} 2>> {log.self_alignment:q}
        test -s {output.self_paf:q}

        purge_dups -2 -T {output.cutoffs:q} -c {output.base_cov:q} \
            {output.self_paf:q} > {output.dups_bed:q} 2> {log.duplicates:q}

        get_seqs -e -p "$work_dir/assembly" {output.dups_bed:q} \
            {input.assembly:q} > {log.get_seqs:q} 2>&1
        test -s "$work_dir/assembly.purged.fa"
        mv "$work_dir/assembly.purged.fa" {output.purged:q}
        mv "$work_dir/assembly.hap.fa" {output.hap:q}
        """
