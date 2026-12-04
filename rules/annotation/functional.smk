"""Functional annotation stages for GALBA protein predictions."""


rule annotation_diamond_nr:
    """Search GALBA proteins against the NCBI NR DIAMOND database."""

    input:
        protein=ANNOTATION_GALBA_PROTEIN,
        database=lambda wildcards: ANNOTATION_NR_DB or [],
    output:
        ANNOTATION_ROOT / "{assembly}" / "functional" / "diamond.nr.tsv",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        output_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "functional"
        ),
        evalue=ANNOTATION_FUNCTIONAL_CONFIG.get("evalue", "1e-5"),
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.diamond.nr.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.output_dir:q}
        diamond blastp --query {input.protein:q} --db {input.database:q} \
            --out {output:q} --outfmt 6 --evalue {params.evalue:q} \
            --threads {threads} > {log:q} 2>&1
        test -f {output:q}
        """


rule annotation_diamond_swissprot:
    """Search GALBA proteins against the SwissProt DIAMOND database."""

    input:
        protein=ANNOTATION_GALBA_PROTEIN,
        database=lambda wildcards: ANNOTATION_SWISSPROT_DB or [],
    output:
        ANNOTATION_ROOT / "{assembly}" / "functional" / "diamond.swissprot.tsv",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        output_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "functional"
        ),
        evalue=ANNOTATION_FUNCTIONAL_CONFIG.get("evalue", "1e-5"),
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.diamond.swissprot.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.output_dir:q}
        diamond blastp --query {input.protein:q} --db {input.database:q} \
            --out {output:q} --outfmt 6 --evalue {params.evalue:q} \
            --threads {threads} > {log:q} 2>&1
        test -f {output:q}
        """


rule annotation_eggnog:
    """Assign orthology and functional annotations with EggNOG-mapper."""

    input:
        protein=ANNOTATION_GALBA_PROTEIN,
        database=lambda wildcards: ANNOTATION_EGGNOG_DB or [],
    output:
        ANNOTATION_ROOT
        / "{assembly}"
        / "functional"
        / "eggnog.emapper.annotations",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        output_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "functional" / "eggnog"
        ),
        prefix=lambda wildcards: f"{SAMPLE}.{wildcards.assembly}",
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.eggnog.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.output_dir:q}
        emapper.py -i {input.protein:q} --itype proteins \
            -o {params.prefix:q} --output_dir {params.output_dir:q} \
            --cpu {threads} --override --data_dir {input.database:q} \
            --excel --report_orthologs \
            > {log:q} 2>&1
        mv {params.output_dir:q}/{params.prefix:q}.emapper.annotations \
            {output:q}
        test -s {output:q}
        """


rule annotation_kofam:
    """Assign KEGG Orthology identifiers with KofamScan."""

    input:
        protein=ANNOTATION_GALBA_PROTEIN,
        config=lambda wildcards: ANNOTATION_KOFAM_CONFIG or [],
    output:
        ANNOTATION_ROOT / "{assembly}" / "functional" / "kofam.detail.tsv",
    wildcard_constraints:
        assembly="purged|scaffolds",
    threads:
        THREADS
    params:
        output_dir=lambda wildcards: str(
            ANNOTATION_ROOT / wildcards.assembly / "functional"
        ),
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.kofam.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        mkdir -p {params.output_dir:q}
        work_dir=$(mktemp -d {params.output_dir:q}/.kofam.XXXXXX)
        trap 'rm -rf -- "$work_dir"' EXIT
        exec_annotation --tmp-dir "$work_dir" -c {input.config:q} -f detail-tsv \
            --cpu {threads} -o {output:q} {input.protein:q} \
            > {log:q} 2>&1
        test -s {output:q}
        """


rule annotation_gene_summary:
    """Count protein-coding genes annotated by Swiss-Prot, eggNOG and KOfam."""

    input:
        gff3=ANNOTATION_GALBA_GFF3,
        swissprot=rules.annotation_diamond_swissprot.output,
        eggnog=rules.annotation_eggnog.output,
        kofam=rules.annotation_kofam.output,
    output:
        summary=ANNOTATION_GENE_SUMMARY,
    wildcard_constraints:
        assembly="purged|scaffolds",
    params:
        script=str(Path(workflow.basedir) / "scripts" / "count_annotation_genes.py"),
        output_dir=lambda wildcards, output: str(Path(output.summary).parent),
    log:
        str(LOG_DIR / f"{SAMPLE}.annotation.gene_summary.{{assembly}}.log")
    conda:
        "../../envs/annotation.yaml"
    shell:
        """
        set -euo pipefail
        python {params.script:q} --data-dir {params.output_dir:q} \
            --out-dir {params.output_dir:q} --gff3 {input.gff3:q} \
            --swissprot {input.swissprot:q} --eggnog {input.eggnog:q} \
            --kofam {input.kofam:q} > {log:q} 2>&1
        test -s {output.summary:q}
        """
