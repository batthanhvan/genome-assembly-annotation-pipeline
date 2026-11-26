"""POLCA polishing rule."""


rule polca:
    """Polish hifiasm contigs with Illumina paired-end reads."""

    input:
        assembly=rules.hifiasm.output.fasta,
        r1=SHORT_READS["r1"],
        r2=SHORT_READS["r2"],
    output:
        fasta=POLISHED_FASTA
    threads:
        THREADS
    params:
        output_dir=str(POLCA_OUTPUT_DIR),
        reads=lambda wildcards, input: " ".join(
            str(Path(read).resolve()) for read in (input.r1, input.r2)
        ),
    log:
        str(LOG_DIR / f"{SAMPLE}.polca.log")
    conda:
        "../../envs/assembly.yaml"
    shell:
        """
        mkdir -p {LOG_DIR:q} {params.output_dir:q}
        # POLCA reuses completion markers without checking its inputs or output.
        work_dir=$(mktemp -d {params.output_dir:q}/.polca.XXXXXX)
        trap 'rm -rf -- "$work_dir"' EXIT

        assembly=$(realpath {input.assembly:q})
        assembly_name=$(basename "$assembly")
        ln -s -- "$assembly" "$work_dir/$assembly_name"
        (
            cd "$work_dir"
            run_polca() {{
                polca.sh -a "$assembly_name" -r {params.reads:q} -t {threads}
            }}
            if ! run_polca; then
                # Some POLCA versions stop merging header-only FreeBayes batches.
                test -s "$assembly_name.batches"
                test ! -e "$assembly_name.vcf"
                batches=$(awk '{{print $1}}' "$assembly_name.batches" | sort -nu)
                for batch in $batches; do
                    vcf="$assembly_name.vc/$batch.vcf"
                    test -f "$assembly_name.vc/$batch.vc.success"
                    awk '/^##fileformat=VCF/ {{fmt=1}} /^#CHROM\t/ {{hdr=1}}
                         !/^#/ {{variants=1}} END {{exit !(fmt && hdr && !variants)}}' "$vcf"
                done
                cp -- "$assembly_name.vc/1.vcf" "$assembly_name.vcf"
                touch "$assembly_name.vc.success"
                run_polca
            fi
            if [ ! -s "$assembly_name.PolcaCorrected.fa" ]; then
                echo "POLCA did not produce a non-empty corrected FASTA." >&2
                exit 1
            fi
        ) > {log:q} 2>&1

        mv -- "$work_dir/$assembly_name.report" "$work_dir/$assembly_name.vcf" {params.output_dir:q}
        mv -- "$work_dir/$assembly_name.PolcaCorrected.fa" {output.fasta:q}
        """
