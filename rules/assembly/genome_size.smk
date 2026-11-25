"""Genome size estimation with Jellyfish and GenomeScope."""


rule jellyfish_count:
    """Count k-mers in the paired Illumina reads."""

    input:
        reads=list(SHORT_READS.values())
    output:
        jellyfish=GENOME_SIZE_JF
    threads:
        THREADS
    params:
        output_dir=str(JELLYFISH_COUNT_OUTPUT_DIR),
        k=GENOME_SIZE_K,
        jellyfish_size=GENOME_SIZE_TABLE,
    log:
        str(LOG_DIR / f"{SAMPLE}.jellyfish_count.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        jellyfish count -C -m {params.k} -s {params.jellyfish_size} \
            -t {threads} {input.reads:q} -o {output.jellyfish:q} \
            > {log:q} 2>&1
        test -s {output.jellyfish:q}
        """


rule jellyfish_histo:
    """Generate the k-mer histogram."""

    input:
        jellyfish=rules.jellyfish_count.output.jellyfish
    output:
        histo=GENOME_SIZE_HISTO
    threads:
        THREADS
    params:
        output_dir=str(JELLYFISH_HISTO_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.jellyfish_histo.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        jellyfish histo -t {threads} {input.jellyfish:q} \
            > {output.histo:q} 2> {log:q}
        test -s {output.histo:q}
        """


rule genomescope:
    """Estimate genome characteristics from the k-mer histogram."""

    input:
        histo=rules.jellyfish_histo.output.histo
    output:
        summary=GENOMESCOPE_SUMMARY
    params:
        output_dir=str(GENOMESCOPE_OUTPUT_DIR),
        k=GENOME_SIZE_K,
    log:
        str(LOG_DIR / f"{SAMPLE}.genomescope.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        genomescope2 -i {input.histo:q} -o {params.output_dir:q} \
            -k {params.k} > {log:q} 2>&1
        test -s {output.summary:q}
        """
