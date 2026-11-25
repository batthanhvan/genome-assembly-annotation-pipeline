"""Genome assembly rule."""


rule hifiasm:
    """Assemble long reads into primary contigs in GFA and FASTA formats."""

    input:
        reads=LONG_READS
    output:
        gfa=GFA,
        fasta=CONTIGS_FASTA,
    threads:
        THREADS
    params:
        prefix=str(HIFIASM_OUTPUT_DIR / SAMPLE),
        output_dir=str(HIFIASM_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.hifiasm.log")
    conda:
        "../../envs/assembly.yaml"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        hifiasm -o {params.prefix:q} -t {threads} {input.reads:q} \
            > {log:q} 2>&1
        test -s {output.gfa:q}
        awk '$1 == "S" {{print ">"$2; print $3}}' {output.gfa:q} \
            > {output.fasta:q} 2>> {log:q}
        test -s {output.fasta:q}
        """
