"""POLCA polishing rule."""


rule polca:
    """Polish hifiasm contigs with Illumina paired-end reads."""

    input:
        assembly=rules.extract_contigs.output.fasta,
        r1=SHORT_READS["r1"],
        r2=SHORT_READS["r2"],
    output:
        fasta=POLISHED_FASTA
    threads:
        THREADS
    params:
        output_dir=str(POLCA_OUTPUT_DIR),
        reads=lambda wildcards, input: f"{input.r1} {input.r2}",
    log:
        str(LOG_DIR / f"{SAMPLE}.polca.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        cd {params.output_dir:q}
        polca.sh -a {input.assembly:q} -r {params.reads:q} -t {threads} \
            > {log:q} 2>&1
        test -s {input.assembly:q}.PolcaCorrected.fa
        mv {input.assembly:q}.PolcaCorrected.fa {output.fasta:q}
        """
