"""Genome size estimation with Jellyfish and GenomeScope."""


rule jellyfish_count:
    """Count canonical k-mers in the paired short reads."""

    input:
        reads=list(SHORT_READS.values())
    output:
        jellyfish=temp(GENOME_SIZE_JF)
    threads:
        THREADS
    params:
        output_dir=lambda wildcards, output: str(Path(output.jellyfish).parent),
        jellyfish_size=GENOME_SIZE_TABLE,
    log:
        str(LOG_DIR / f"{SAMPLE}.jellyfish_count.k{{k}}.log")
    conda:
        "../../envs/qc.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {LOG_DIR:q} {params.output_dir:q}
        # Jellyfish cannot read gzip input; stream plain or compressed reads.
        zcat -f {input.reads:q} \
            | jellyfish count -C -m {wildcards.k} -s {params.jellyfish_size} \
                -t {threads} -o {output.jellyfish:q} /dev/stdin \
            > {log:q} 2>&1
        test -s {output.jellyfish:q}
        """


rule jellyfish_histo:
    """Generate the k-mer frequency histogram."""

    input:
        jellyfish=GENOME_SIZE_JF
    output:
        histo=GENOME_SIZE_HISTO
    threads:
        THREADS
    log:
        str(LOG_DIR / f"{SAMPLE}.jellyfish_histo.k{{k}}.log")
    conda:
        "../../envs/qc.yaml"
    shell:
        """
        set -euo pipefail
        jellyfish histo -t {threads} {input.jellyfish:q} \
            > {output.histo:q} 2> {log:q}
        test -s {output.histo:q}
        """


rule genomescope:
    """Estimate genome size, heterozygosity and repeat content from the histogram."""

    input:
        histo=GENOME_SIZE_HISTO
    output:
        summary=GENOMESCOPE_SUMMARY
    params:
        output_dir=lambda wildcards, output: str(Path(output.summary).parent),
        ploidy=GENOME_SIZE_PLOIDY,
    log:
        str(LOG_DIR / f"{SAMPLE}.genomescope.k{{k}}.log")
    conda:
        "../../envs/qc.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.output_dir:q}
        genomescope2 -i {input.histo:q} -o {params.output_dir:q} \
            -k {wildcards.k} -p {params.ploidy} \
            > {log:q} 2>&1
        test -s {output.summary:q}
        """
