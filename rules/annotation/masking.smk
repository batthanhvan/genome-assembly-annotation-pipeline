"""Repeat masking stages for genome annotation."""


# The optional TETools image can use a matching host RepeatMasker Libraries tree.
def repeatmasker_command(wildcards, input, output):
    image = ANNOTATION_CONFIG.get("repeatmasker_sif")
    if not image:
        return ["RepeatMasker"]
    command = ["singularity", "exec"]
    for directory in sorted({Path(path).resolve().parent for path in input}):
        command.extend(["-B", str(directory)])
    command.extend(["-B", str(Path(output.masked).resolve().parent)])
    libraries = ANNOTATION_CONFIG.get("repeatmasker_libraries")
    if libraries:
        command.extend(["-B", f"{Path(libraries).resolve()}:/opt/RepeatMasker/Libraries:ro"])
    return command + [str(image), "RepeatMasker"]


rule annotation_softmask:
    """Soft-mask repeats in an assembly before gene prediction."""

    input:
        assembly=lambda wildcards: ANNOTATION_ASSEMBLIES[wildcards.assembly],
        repeat_library=lambda wildcards: ANNOTATION_REPEAT_LIBRARY or [],
    output:
        masked=ANNOTATION_ROOT
        / "{assembly}"
        / f"{SAMPLE}.{{assembly}}.softmasked.fa",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        command=repeatmasker_command,
        mask_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "repeatmasker_soft"
        ),
        input_name=lambda wildcards: Path(
            ANNOTATION_ASSEMBLIES[wildcards.assembly]
        ).name,
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.softmask.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.mask_dir:q}
        {params.command:q} -lib {input.repeat_library:q} -xsmall \
            -pa {threads} -dir {params.mask_dir:q} {input.assembly:q} \
            > {log:q} 2>&1
        mv {params.mask_dir:q}/{params.input_name:q}.masked {output.masked:q}
        test -s {output.masked:q}
        """


rule annotation_hardmask:
    """Hard-mask repeats in an assembly before gene prediction."""

    input:
        assembly=lambda wildcards: ANNOTATION_ASSEMBLIES[wildcards.assembly],
        repeat_library=lambda wildcards: ANNOTATION_REPEAT_LIBRARY or [],
    output:
        masked=ANNOTATION_ROOT
        / "{assembly}"
        / f"{SAMPLE}.{{assembly}}.hardmasked.fa",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        command=repeatmasker_command,
        mask_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "repeatmasker_hard"
        ),
        input_name=lambda wildcards: Path(
            ANNOTATION_ASSEMBLIES[wildcards.assembly]
        ).name,
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.hardmask.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.mask_dir:q}
        {params.command:q} -lib {input.repeat_library:q} \
            -pa {threads} -dir {params.mask_dir:q} {input.assembly:q} \
            > {log:q} 2>&1
        mv {params.mask_dir:q}/{params.input_name:q}.masked {output.masked:q}
        test -s {output.masked:q}
        """
