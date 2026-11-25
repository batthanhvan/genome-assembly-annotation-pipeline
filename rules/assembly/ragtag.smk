"""RagTag scaffolding rule."""


rule ragtag:
    """Scaffold the purged assembly against a reference assembly."""

    input:
        reference=lambda wildcards: RAGTAG_REFERENCE,
        query=PURGED_FASTA,
    output:
        scaffolded=RAGTAG_SCAFFOLDED_FASTA
    threads:
        THREADS
    params:
        output_dir=str(RAGTAG_OUTPUT_DIR),
        preset=config.get("ragtag", {}).get("minimap2_preset", "asm20"),
    log:
        str(LOG_DIR / f"{SAMPLE}.ragtag.log")
    conda:
        "../../envs/assembly.yaml"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.output_dir:q}
        ragtag.py scaffold {input.reference:q} {input.query:q} \
            -o {params.output_dir:q} -t {threads} -u \
            --mm2-params '-x {params.preset:q}' > {log:q} 2>&1
        test -s {output.scaffolded:q}
        """
