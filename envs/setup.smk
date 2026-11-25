"""Declare all rule environments for installation without a sample config."""


rule all:
    input:
        expand(".snakemake/env-setup/{env}", env=["assembly", "qc", "annotation"])


rule setup_environment:
    output:
        ".snakemake/env-setup/{env}"
    conda:
        "{env}.yaml"
    shell:
        "touch {output:q}"
