"""Assembly quality-control rules."""


rule merqury_meryl_count:
    """Build a Meryl database for each Illumina read."""

    input:
        read=lambda wildcards: next(
            read
            for read in SHORT_READS.values()
            if fastqc_stem(read) == wildcards.read_name
        )
    output:
        db=directory(str(MERQURY_MERYL_ROOT / "read_{read_name}.meryl"))
    params:
        meryl_root=str(MERQURY_MERYL_ROOT),
        k=MERQURY_CONFIG.get("k", 31)
    log:
        LOG_DIR / "merqury_meryl_count_{read_name}.log"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.meryl_root:q}
        meryl k={params.k} count output {output.db:q} {input.read:q} \
            > {log:q} 2>&1
        test -d {output.db:q}
        """


rule merqury_meryl_union:
    """Merge per-read Meryl databases into one database."""

    input:
        dbs=MERQURY_READ_DBS
    output:
        db=directory(str(MERQURY_MERGED_DB))
    params:
        meryl_root=str(MERQURY_MERYL_ROOT),
    log:
        str(LOG_DIR / f"{SAMPLE}.merqury_meryl_union.log")
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.meryl_root:q}
        meryl union-sum output {output.db:q} {input.dbs:q} \
            > {log:q} 2>&1
        test -d {output.db:q}
        """


rule assembly_quast:
    """Run QUAST for one assembly output."""

    wildcard_constraints:
        assembly="|".join(QC_ASSEMBLIES)
    input:
        assembly=lambda wildcards: QC_ASSEMBLIES[wildcards.assembly]
    output:
        done=QC_ROOT / "{assembly}" / "quast" / "quast.done"
    threads:
        THREADS
    params:
        quast_dir=lambda wildcards: str(
            QC_ASSEMBLY_DIRS[wildcards.assembly] / "quast"
        ),
        est_ref_size=int(QC_CONFIG.get("est_ref_size", 0)),
    log:
        LOG_DIR / "{assembly}.quast.log"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.quast_dir:q}
        if [ "{params.est_ref_size}" -gt 0 ]; then
            quast.py -t {threads} -o {params.quast_dir:q} \
                --est-ref-size {params.est_ref_size} {input.assembly:q} \
                > {log:q} 2>&1
        else
            quast.py -t {threads} -o {params.quast_dir:q} \
                {input.assembly:q} > {log:q} 2>&1
        fi
        test -s {params.quast_dir:q}/report.html
        touch {output.done:q}
        """


rule assembly_busco:
    """Run BUSCO for one assembly output."""

    wildcard_constraints:
        assembly="|".join(QC_ASSEMBLIES)
    input:
        assembly=lambda wildcards: QC_ASSEMBLIES[wildcards.assembly]
    output:
        done=QC_ROOT / "{assembly}" / "busco" / "busco.done"
    threads:
        THREADS
    params:
        busco_dir=lambda wildcards: str(
            QC_ASSEMBLY_DIRS[wildcards.assembly] / "busco"
        ),
        busco_name=lambda wildcards: f"{SAMPLE}_{wildcards.assembly}",
        busco_lineage=QC_CONFIG.get("busco_lineage"),
        busco_mode=QC_CONFIG.get("busco_mode", "genome"),
        busco_sif=QC_CONFIG.get("busco_sif") or "",
    log:
        LOG_DIR / "{assembly}.busco.log"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.busco_dir:q}
        if [ -n "{params.busco_sif}" ]; then
            singularity exec {params.busco_sif:q} busco \
                -i {input.assembly:q} -l {params.busco_lineage:q} \
                -o {params.busco_name:q} -m {params.busco_mode:q} \
                --offline -f --cpu {threads} \
                --out_path {params.busco_dir:q} > {log:q} 2>&1
        else
            busco -i {input.assembly:q} -l {params.busco_lineage:q} \
                -o {params.busco_name:q} -m {params.busco_mode:q} \
                --offline -f --cpu {threads} \
                --out_path {params.busco_dir:q} > {log:q} 2>&1
        fi
        test -d {params.busco_dir:q}
        touch {output.done:q}
        """


rule assembly_merqury:
    """Run Merqury for one assembly output."""

    wildcard_constraints:
        assembly="|".join(QC_ASSEMBLIES)
    input:
        assembly=lambda wildcards: QC_ASSEMBLIES[wildcards.assembly],
        meryl_db=MERQURY_DB
    output:
        done=QC_ROOT / "{assembly}" / "merqury" / "merqury.done"
    params:
        merqury_dir=lambda wildcards: str(
            QC_ASSEMBLY_DIRS[wildcards.assembly] / "merqury"
        ),
        merqury_prefix=lambda wildcards: str(
            QC_ASSEMBLY_DIRS[wildcards.assembly]
            / "merqury"
            / wildcards.assembly
        ),
    threads:
        THREADS
    log:
        LOG_DIR / "{assembly}.merqury.log"
    shell:
        """
        mkdir -p {LOG_DIR:q}
        mkdir -p {params.merqury_dir:q}
        merqury.sh {input.meryl_db:q} {input.assembly:q} \
            {params.merqury_prefix:q} > {log:q} 2>&1
        test -e {params.merqury_prefix:q}.completeness.stats
        touch {output.done:q}
        """
