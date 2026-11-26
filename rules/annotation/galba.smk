"""GALBA gene prediction stage."""


rule annotation_galba:
    """Predict genes from a soft-masked assembly and protein evidence."""

    input:
        genome=ANNOTATION_ROOT
        / "{assembly}"
        / f"{SAMPLE}.{{assembly}}.softmasked.fa",
        protein=lambda wildcards: ANNOTATION_PROTEIN_FASTA or [],
    output:
        protein=ANNOTATION_GALBA_PROTEIN,
        gff3=ANNOTATION_GALBA_GFF3,
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        working_dir=lambda wildcards: str(
            (ANNOTATION_ROOT / wildcards.assembly / "galba").resolve()
        ),
        species=lambda wildcards: f"{SAMPLE}_{wildcards.assembly}",
        optimize_arg="--skipOptimize" if ANNOTATION_CONFIG.get("skip_optimize", False) else "",
        galba_sif=ANNOTATION_GALBA_SIF,
        input_dirs=lambda wildcards, input: sorted({str(Path(path).resolve().parent) for path in input}),
        augustus_bind=lambda wildcards: (
            ["-B", f"{Path(ANNOTATION_AUGUSTUS_CONFIG).resolve()}:/augustus_config"]
            if ANNOTATION_AUGUSTUS_CONFIG
            else []
        ),
        augustus_arg=lambda wildcards: (
            "--AUGUSTUS_CONFIG_PATH=/augustus_config"
            if ANNOTATION_AUGUSTUS_CONFIG
            else ""
        ),
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.galba.{{assembly}}.log")
    shell:
        """
        set -euo pipefail
        mkdir -p {LOG_DIR:q} {params.working_dir:q}
        binds=()
        for directory in {params.input_dirs:q}; do binds+=(-B "$directory"); done
        singularity exec "${{binds[@]}}" \
            -B {params.working_dir:q}:{params.working_dir:q} \
            {params.augustus_bind:q} \
            {params.galba_sif:q} galba.pl \
            --genome={input.genome:q} \
            --prot_seq={input.protein:q} \
            --species={params.species:q} \
            --workingdir={params.working_dir:q} \
            --threads {threads} \
            {params.optimize_arg} --gff3 \
            {params.augustus_arg} \
            > {log:q} 2>&1
        test -s {output.gff3:q}
        cp {params.working_dir:q}/galba.aa {output.protein:q}
        test -s {output.protein:q}
        """
