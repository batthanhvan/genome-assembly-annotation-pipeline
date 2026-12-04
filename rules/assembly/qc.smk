"""Assembly quality-control rules."""


# rule merqury_meryl_count:
#     """Build a Meryl database for each Illumina read."""

#     input:
#         read=lambda wildcards: next(
#             read
#             for read in SHORT_READS.values()
#             if fastqc_stem(read) == wildcards.read_name
#         )
#     output:
#         db=directory(str(MERQURY_MERYL_ROOT / "read_{read_name}.meryl"))
#     params:
#         meryl_root=str(MERQURY_MERYL_ROOT),
#         k=MERQURY_CONFIG.get("k", 31)
#     log:
#         LOG_DIR / "merqury_meryl_count_{read_name}.log"
#     shell:
#         """
#         mkdir -p {LOG_DIR:q}
#         mkdir -p {params.meryl_root:q}
#         meryl k={params.k} count output {output.db:q} {input.read:q} \
#             > {log:q} 2>&1
#         test -d {output.db:q}
#         """


# rule merqury_meryl_union:
#     """Merge per-read Meryl databases into one database."""

#     input:
#         dbs=MERQURY_READ_DBS
#     output:
#         db=directory(str(MERQURY_MERGED_DB))
#     params:
#         meryl_root=str(MERQURY_MERYL_ROOT),
#     log:
#         str(LOG_DIR / f"{SAMPLE}.merqury_meryl_union.log")
#     shell:
#         """
#         mkdir -p {LOG_DIR:q}
#         mkdir -p {params.meryl_root:q}
#         meryl union-sum output {output.db:q} {input.dbs:q} \
#             > {log:q} 2>&1
#         test -d {output.db:q}
#         """


rule assembly_quast:
    """Run QUAST for one assembly output."""

    wildcard_constraints:
        assembly_dir="|".join(map(re.escape, QC_ASSEMBLIES_BY_DIR))
    input:
        assembly=lambda wildcards: QC_ASSEMBLIES_BY_DIR[wildcards.assembly_dir]
    output:
        report=QC_QUAST_REPORT
    threads:
        THREADS
    params:
        quast_dir=lambda wildcards, output: str(Path(output.report).parent),
        est_ref_size=int(QC_CONFIG.get("est_ref_size", 0)),
    log:
        LOG_DIR / "{assembly_dir}" / "quast.log"
    conda:
        "../../envs/qc.yaml"
    shell:
        """
        mkdir -p "$(dirname {log:q})"
        mkdir -p {params.quast_dir:q}
        if [ "{params.est_ref_size}" -gt 0 ]; then
            quast.py -t {threads} -o {params.quast_dir:q} \
                --est-ref-size {params.est_ref_size} {input.assembly:q} \
                > {log:q} 2>&1
        else
            quast.py -t {threads} -o {params.quast_dir:q} \
                {input.assembly:q} > {log:q} 2>&1
        fi
        test -s {output.report:q}
        """


rule assembly_busco:
    """Run BUSCO for one assembly output."""

    wildcard_constraints:
        busco_run="|".join(map(re.escape, QC_BUSCO_RUNS))
    input:
        assembly=lambda wildcards: QC_BUSCO_RUNS[wildcards.busco_run]
    output:
        summary=QC_BUSCO_SUMMARY
    threads:
        THREADS
    params:
        busco_dir=lambda wildcards: str(QC_ROOT / Path(wildcards.busco_run).parent),
        busco_name=lambda wildcards: Path(wildcards.busco_run).name,
        busco_lineage=QC_BUSCO_LINEAGE,
        lineage_bind=(
            ["--bind", f"{QC_BUSCO_LINEAGE}:{QC_BUSCO_LINEAGE}:ro"]
            if Path(QC_BUSCO_LINEAGE).is_absolute()
            else []
        ),
        busco_mode=QC_CONFIG.get("busco_mode", "genome"),
        # Gene predictor for eukaryote genome mode, as in the original
        # quast_busco_cmd.sh (default miniprot); set null to use BUSCO's default.
        pipeline_arg=(
            f"--{QC_CONFIG.get('busco_pipeline', 'miniprot')}"
            if QC_CONFIG.get("busco_mode", "genome") == "genome"
            and QC_CONFIG.get("busco_pipeline", "miniprot")
            else ""
        ),
        # The container only sees bound paths: bind the assembly and output dirs.
        data_bind=lambda wildcards, input: [
            arg
            for directory in sorted(
                {
                    str(Path(input.assembly).resolve().parent),
                    str((QC_ROOT / Path(wildcards.busco_run).parent).resolve()),
                }
            )
            for arg in ("--bind", f"{directory}:{directory}")
        ],
        busco_sif=QC_CONFIG.get("busco_sif") or "",
    log:
        LOG_DIR / "{busco_run}.log"
    conda:
        None if QC_CONFIG.get("busco_sif") else "../../envs/qc.yaml"
    shell:
        """
        mkdir -p "$(dirname {log:q})"
        mkdir -p {params.busco_dir:q}
        if [ -n "{params.busco_sif}" ]; then
            singularity exec {params.lineage_bind:q} {params.data_bind:q} \
                {params.busco_sif:q} busco \
                -i {input.assembly:q} -l {params.busco_lineage:q} \
                -o {params.busco_name:q} -m {params.busco_mode:q} \
                {params.pipeline_arg} --offline -f --cpu {threads} \
                --out_path {params.busco_dir:q} > {log:q} 2>&1
        else
            busco -i {input.assembly:q} -l {params.busco_lineage:q} \
                -o {params.busco_name:q} -m {params.busco_mode:q} \
                {params.pipeline_arg} --offline -f --cpu {threads} \
                --out_path {params.busco_dir:q} > {log:q} 2>&1
        fi
        test -s {output.summary:q}
        """


# rule assembly_merqury:
#     """Run Merqury for one assembly output."""

#     wildcard_constraints:
#         merqury_run="|".join(map(re.escape, QC_MERQURY_RUNS))
#     input:
#         assembly=lambda wildcards: QC_MERQURY_RUNS[wildcards.merqury_run],
#         meryl_db=MERQURY_DB
#     output:
#         stats=QC_MERQURY_STATS
#     params:
#         merqury_prefix=lambda wildcards: str(QC_ROOT / wildcards.merqury_run),
#     threads:
#         THREADS
#     log:
#         LOG_DIR / "{merqury_run}.log"
#     shell:
#         """
#         mkdir -p "$(dirname {log:q})" "$(dirname {output.stats:q})"
#         merqury.sh {input.meryl_db:q} {input.assembly:q} \
#             {params.merqury_prefix:q} > {log:q} 2>&1
#         test -s {output.stats:q}
#         """
