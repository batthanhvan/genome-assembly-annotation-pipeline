"""Assembly and contig extraction rules."""


rule hifiasm:
    """Assemble long reads into primary contigs in GFA format."""

    input:
        reads=LONG_READS
    output:
        gfa=GFA
    threads:
        THREADS
    params:
        prefix=str(HIFIASM_OUTPUT_DIR / SAMPLE),
        output_dir=str(HIFIASM_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.hifiasm.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        hifiasm -o {params.prefix:q} -t {threads} {input.reads:q} \
            > {log:q} 2>&1
        test -s {output.gfa:q}
        """


rule extract_contigs:
    """Extract primary contig sequences from hifiasm GFA."""

    input:
        gfa=rules.hifiasm.output.gfa
    output:
        fasta=CONTIGS_FASTA
    params:
        output_dir=str(EXTRACT_CONTIGS_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.extract_contigs.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        awk '/^S/{{print ">"$2; print $3}}' {input.gfa:q} \
            > {output.fasta:q} 2> {log:q}
        test -s {output.fasta:q}
        """
