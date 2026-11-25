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
        galba_sif=ANNOTATION_GALBA_SIF,
        augustus_bind=lambda wildcards: (
            f"-B {ANNOTATION_AUGUSTUS_CONFIG}:/augustus_config"
            if ANNOTATION_AUGUSTUS_CONFIG
            else ""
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
        singularity exec \
            -B {params.working_dir:q}:{params.working_dir:q} \
            {params.augustus_bind} \
            {params.galba_sif:q} galba.pl \
            --genome={input.genome:q} \
            --prot_seq={input.protein:q} \
            --species={params.species:q} \
            --workingdir={params.working_dir:q} \
            --threads {threads} \
            --gff3 \
            {params.augustus_arg} \
            > {log:q} 2>&1
        test -s {output.gff3:q}
        cp {params.working_dir:q}/galba.aa {output.protein:q}
        test -s {output.protein:q}
        """
