"""Purge_dups rules."""


rule purge_dups_read_alignment:
    """Align HiFi reads to the polished assembly for coverage estimation."""

    input:
        assembly=rules.polca.output.fasta,
        reads=LONG_READS,
    output:
        pafs=PURGE_READ_PAFS
    threads:
        THREADS
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
        prefix=SAMPLE,
        preset=config.get("purge_dups", {}).get("minimap2_preset", "map-hifi"),
    log:
        str(LOG_DIR / f"{SAMPLE}.purge_dups.read_alignment.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        i=0
        for read in {input.reads:q}; do
            minimap2 -t {threads} -x {params.preset:q} {input.assembly:q} "$read" \
                | gzip -c - > "{params.output_dir:q}/{params.prefix}.purge_dups.read${{i}}.paf.gz"
            i=$((i + 1))
        done > {log:q} 2>&1
        test -s {output.pafs[0]:q}
        """


rule purge_dups_coverage:
    """Calculate base-level coverage and depth cutoffs for purge_dups."""

    input:
        pafs=rules.purge_dups_read_alignment.output.pafs
    output:
        base_cov=PURGE_BASE_COV,
        stat=PURGE_STAT,
        cutoffs=PURGE_CUTOFFS
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.purge_dups.coverage.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        cd {params.output_dir:q}
        pbcstat {input.pafs:q} > {log:q} 2>&1
        calcuts {output.stat:q} > {output.cutoffs:q} 2>> {log:q}
        mv PB.base.cov {output.base_cov:q}
        mv PB.stat {output.stat:q}
        test -s {output.base_cov:q}
        test -s {output.stat:q}
        test -s {output.cutoffs:q}
        """


rule purge_dups_self_alignment:
    """Split the polished assembly and align it to itself."""

    input:
        assembly=rules.polca.output.fasta
    output:
        split_fasta=PURGE_SPLIT_FASTA,
        self_paf=PURGE_SELF_PAF
    threads:
        THREADS
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.purge_dups.self_alignment.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        split_fa {input.assembly:q} > {output.split_fasta:q} 2> {log:q}
        minimap2 -t {threads} -x asm5 -DP {output.split_fasta:q} \
            {output.split_fasta:q} | gzip -c - > {output.self_paf:q} \
            2> {log:q}
        test -s {output.split_fasta:q}
        test -s {output.self_paf:q}
        """


rule purge_dups:
    """Identify duplicated regions in the polished primary assembly."""

    input:
        self_paf=rules.purge_dups_self_alignment.output.self_paf,
        cutoffs=rules.purge_dups_coverage.output.cutoffs,
        base_cov=rules.purge_dups_coverage.output.base_cov
    output:
        dups_bed=PURGE_DUPS_BED
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.purge_dups.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        purge_dups -2 -T {input.cutoffs:q} -c {input.base_cov:q} \
            {input.self_paf:q} > {output.dups_bed:q} 2> {log:q}
        test -s {output.dups_bed:q}
        """


rule purge_dups_get_seqs:
    """Extract the purged primary assembly and haplotigs."""

    input:
        assembly=rules.polca.output.fasta,
        dups_bed=rules.purge_dups.output.dups_bed
    output:
        purged=PURGED_FASTA,
        hap=PURGED_HAP_FASTA
    params:
        output_dir=str(PURGE_OUTPUT_DIR),
        assembly_prefix=str(PURGE_PREFIX),
    log:
        str(LOG_DIR / f"{SAMPLE}.purge_dups.get_seqs.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        get_seqs -e {input.dups_bed:q} {input.assembly:q} > {log:q} 2>&1
        mv {params.assembly_prefix:q}.purged.fa {output.purged:q}
        mv {params.assembly_prefix:q}.hap.fa {output.hap:q}
        test -s {output.purged:q}
        test -s {output.hap:q}
        """
