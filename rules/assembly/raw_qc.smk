"""Raw sequencing data quality-control rules."""


rule raw_fastqc:
    """Run FastQC on the paired Illumina reads."""

    input:
        reads=list(SHORT_READS.values())
    output:
        reports=RAW_FASTQC_OUTPUTS
    threads:
        THREADS
    params:
        output_dir=str(RAW_FASTQC_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.fastqc.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        fastqc -t {threads} {input.reads:q} -o {params.output_dir:q} \
            > {log:q} 2>&1
        for report in {output.reports:q}; do
            test -s "$report"
        done
        """


rule raw_nanoplot:
    """Run NanoPlot on the PacBio long reads."""

    input:
        reads=LONG_READS
    output:
        done=RAW_NANOPLOT_DONE
    threads:
        THREADS
    params:
        output_dir=str(RAW_NANOPLOT_OUTPUT_DIR),
    log:
        str(LOG_DIR / f"{SAMPLE}.nanoplot.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        NanoPlot --fastq {input.reads:q} -o {params.output_dir:q} \
            -t {threads} --plots kde dot --legacy hex --format pdf png \
            --loglength --percentqual --N50 --dpi 300 \
            > {log:q} 2>&1
        test -s {params.output_dir:q}/NanoStats.txt
        touch {output.done:q}
        """
