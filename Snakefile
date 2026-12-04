"""Step-by-step genome assembly and annotation workflow."""

import re
from pathlib import Path


configfile: "config.yaml"

required_config = ("sample", "long_reads", "short_reads", "output_dir", "threads")
missing_config = [key for key in required_config if key not in config]
if missing_config:
    raise ValueError(
        "Missing required config keys: " + ", ".join(missing_config)
    )

SAMPLE = str(config["sample"])
LONG_READS = config["long_reads"]
OUTPUT_DIR = Path(config["output_dir"]).expanduser()
LOG_DIR = OUTPUT_DIR / "logs"
ASSEMBLY_OUTPUT_DIR = OUTPUT_DIR / "assembly"
HIFIASM_OUTPUT_DIR = ASSEMBLY_OUTPUT_DIR / "hifiasm"
POLCA_OUTPUT_DIR = HIFIASM_OUTPUT_DIR / "polca"
PURGE_OUTPUT_DIR = POLCA_OUTPUT_DIR / "purge_dups"
THREADS = int(config["threads"])

# Genome size estimation from short-read k-mer spectra (Jellyfish + GenomeScope).
# "k" accepts one value or a list, e.g. [21, 31], to compare k-mer sizes.
GENOME_SIZE_CONFIG = config.get("genome_size_estimate") or {}
GENOME_SIZE_ENABLED = bool(GENOME_SIZE_CONFIG.get("enabled", False))
GENOME_SIZE_KS = GENOME_SIZE_CONFIG.get("k", 21)
if not isinstance(GENOME_SIZE_KS, list):
    GENOME_SIZE_KS = [GENOME_SIZE_KS]
GENOME_SIZE_KS = [int(k) for k in GENOME_SIZE_KS]
GENOME_SIZE_TABLE = int(GENOME_SIZE_CONFIG.get("jellyfish_size", 1000000000))
GENOME_SIZE_PLOIDY = int(GENOME_SIZE_CONFIG.get("ploidy", 2))
GENOME_SIZE_OUTPUT_DIR = ASSEMBLY_OUTPUT_DIR / "genome_size" / "k_{k}"
GENOME_SIZE_JF = GENOME_SIZE_OUTPUT_DIR / f"{SAMPLE}.k{{k}}.jf"
GENOME_SIZE_HISTO = GENOME_SIZE_OUTPUT_DIR / f"{SAMPLE}.k{{k}}.histo"
GENOMESCOPE_SUMMARY = GENOME_SIZE_OUTPUT_DIR / "genomescope" / "summary.txt"
GENOME_SIZE_OUTPUTS = expand(GENOMESCOPE_SUMMARY, k=GENOME_SIZE_KS)

if not isinstance(LONG_READS, list) or not LONG_READS:
    raise ValueError("'long_reads' must be a non-empty list in config.yaml")
if not isinstance(config["short_reads"], dict):
    raise ValueError("'short_reads' must contain 'r1' and 'r2'")
if THREADS < 1:
    raise ValueError("'threads' must be greater than zero")
if not GENOME_SIZE_KS or any(k < 1 for k in GENOME_SIZE_KS):
    raise ValueError("'genome_size_estimate.k' must contain positive integers")
if GENOME_SIZE_TABLE < 1:
    raise ValueError(
        "'genome_size_estimate.jellyfish_size' must be greater than zero"
    )

LONG_READS = [str(Path(read).expanduser()) for read in LONG_READS]
SHORT_READS = {
    mate: str(Path(config["short_reads"][mate]).expanduser())
    for mate in ("r1", "r2")
    if mate in config["short_reads"]
}
if set(SHORT_READS) != {"r1", "r2"}:
    raise ValueError("'short_reads' must contain both 'r1' and 'r2'")

RAW_QC_OUTPUT_DIR = ASSEMBLY_OUTPUT_DIR
RAW_FASTQC_OUTPUT_DIR = RAW_QC_OUTPUT_DIR / "fastqc"
RAW_NANOPLOT_OUTPUT_DIR = RAW_QC_OUTPUT_DIR / "nanoplot"
RAW_NANOPLOT_STATS = RAW_NANOPLOT_OUTPUT_DIR / "NanoStats.txt"


def fastqc_stem(read):
    name = Path(read).name
    for suffix in (".gz", ".fastq", ".fq"):
        if name.endswith(suffix):
            name = name[: -len(suffix)]
    return name


RAW_FASTQC_OUTPUTS = [
    RAW_FASTQC_OUTPUT_DIR / f"{fastqc_stem(read)}_fastqc.{extension}"
    for read in SHORT_READS.values()
    for extension in ("html", "zip")
]

validate_inputs = config.get("validate_inputs", True)
if isinstance(validate_inputs, str):
    validate_inputs = validate_inputs.lower() not in {"false", "0", "no"}

if validate_inputs:
    input_reads = LONG_READS + list(SHORT_READS.values())
    missing_reads = [read for read in input_reads if not Path(read).is_file()]
    if missing_reads:
        raise ValueError("Read file(s) not found: " + ", ".join(missing_reads))

GFA = HIFIASM_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.gfa"
CONTIGS_FASTA = HIFIASM_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.fa"
POLISHED_FASTA = POLCA_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.polca.fa"
PURGE_READ_PAFS = [
    PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.read{i}.paf.gz"
    for i in range(len(LONG_READS))
]
PURGE_BASE_COV = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.base.cov"
PURGE_STAT = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.stat"
PURGE_CUTOFFS = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.cutoffs"
PURGE_SPLIT_FASTA = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.split.fa"
PURGE_SELF_PAF = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.self.paf.gz"
PURGE_DUPS_BED = PURGE_OUTPUT_DIR / f"{SAMPLE}.purge_dups.dups.bed"
PURGED_FASTA = PURGE_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.polca.purged.fa"
PURGED_HAP_FASTA = PURGE_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.polca.purged.hap.fa"
RAGTAG_CONFIG = config.get("ragtag", {})
RAGTAG_ENABLED = bool(RAGTAG_CONFIG.get("enabled", False))
if RAGTAG_ENABLED and not RAGTAG_CONFIG.get("reference_fasta"):
    raise ValueError(
        "'ragtag.reference_fasta' is required when ragtag.enabled is true"
    )
RAGTAG_REFERENCE = (
    str(Path(RAGTAG_CONFIG["reference_fasta"]).expanduser())
    if RAGTAG_CONFIG.get("reference_fasta")
    else None
)
if validate_inputs and RAGTAG_ENABLED and not Path(RAGTAG_REFERENCE).is_file():
    raise ValueError(f"RagTag reference assembly not found: {RAGTAG_REFERENCE}")
RAGTAG_OUTPUT_DIR = PURGE_OUTPUT_DIR / "ragtag"
RAGTAG_SCAFFOLDED_FASTA = RAGTAG_OUTPUT_DIR / "ragtag.scaffold.fasta"
QC_CONFIG = config.get("qc", {})
QC_ENABLED = bool(QC_CONFIG.get("enabled", False))
QC_ROOT = ASSEMBLY_OUTPUT_DIR
QC_ASSEMBLIES = {
    "hifiasm": CONTIGS_FASTA,
    "polca": POLISHED_FASTA,
    "purge_dups": PURGED_FASTA,
}
if RAGTAG_ENABLED:
    QC_ASSEMBLIES["ragtag"] = RAGTAG_SCAFFOLDED_FASTA
QC_BUSCO_LINEAGE = QC_CONFIG.get("busco_lineage") or ""
if QC_ENABLED and not QC_BUSCO_LINEAGE:
    raise ValueError("'qc.busco_lineage' is required when qc.enabled is true")
if "/" in QC_BUSCO_LINEAGE:
    QC_BUSCO_LINEAGE = str(Path(QC_BUSCO_LINEAGE).expanduser().absolute())
    if validate_inputs and QC_ENABLED and not Path(QC_BUSCO_LINEAGE).is_dir():
        raise ValueError(f"BUSCO lineage directory not found: {QC_BUSCO_LINEAGE}")
QC_BUSCO_SIF = QC_CONFIG.get("busco_sif")
if validate_inputs and QC_ENABLED and QC_BUSCO_SIF and not Path(QC_BUSCO_SIF).expanduser().is_file():
    raise ValueError(f"BUSCO SIF not found: {QC_BUSCO_SIF}")

QC_ASSEMBLIES_BY_DIR = {
    str(assembly.parent.relative_to(QC_ROOT)): assembly
    for assembly in QC_ASSEMBLIES.values()
}
QC_BUSCO_RUNS = {
    str(assembly.parent.relative_to(QC_ROOT) / "busco" / f"{SAMPLE}_{name}"): assembly
    for name, assembly in QC_ASSEMBLIES.items()
}
QC_QUAST_REPORT = QC_ROOT / "{assembly_dir}" / "quast" / "report.tsv"
QC_BUSCO_SUMMARY = (
    QC_ROOT / "{busco_run}" / f"run_{Path(QC_BUSCO_LINEAGE).name}" / "short_summary.txt"
)
QC_OUTPUTS = (
    expand(QC_QUAST_REPORT, assembly_dir=list(QC_ASSEMBLIES_BY_DIR))
    + expand(QC_BUSCO_SUMMARY, busco_run=list(QC_BUSCO_RUNS))
)

# Merqury and Meryl are temporarily disabled.
# MERQURY_CONFIG = QC_CONFIG.get("merqury", {})
# MERQURY_ROOT = QC_ROOT / "merqury"
# MERQURY_MERYL_ROOT = MERQURY_ROOT / "meryl"
# MERQURY_READ_DBS = [
#     MERQURY_MERYL_ROOT / f"read_{fastqc_stem(read)}.meryl"
#     for read in SHORT_READS.values()
# ]
# MERQURY_MERGED_DB = MERQURY_MERYL_ROOT / f"{SAMPLE}.meryl"
# MERQURY_DB = (
#     str(Path(MERQURY_CONFIG["meryl_db"]).expanduser())
#     if MERQURY_CONFIG.get("meryl_db")
#     else str(MERQURY_MERGED_DB)
# )
# if QC_ENABLED and MERQURY_CONFIG.get("meryl_db"):
#     if validate_inputs and not Path(MERQURY_DB).is_dir():
#         raise ValueError(f"Merqury Meryl database not found: {MERQURY_DB}")
# QC_MERQURY_RUNS = {
#     str(assembly.parent.relative_to(QC_ROOT) / "merqury" / name): assembly
#     for name, assembly in QC_ASSEMBLIES.items()
# }
# QC_MERQURY_STATS = QC_ROOT / "{merqury_run}.completeness.stats"
# QC_MERQURY_OUTPUTS = expand(QC_MERQURY_STATS, merqury_run=list(QC_MERQURY_RUNS))

ANNOTATION_CONFIG = config.get("annotation", {})
ANNOTATION_ENABLED = bool(ANNOTATION_CONFIG.get("enabled", False))
ANNOTATION_ROOT = OUTPUT_DIR / "annotation"
ANNOTATION_REPEAT_LIBRARY = (
    str(Path(ANNOTATION_CONFIG["repeat_library"]).expanduser())
    if ANNOTATION_CONFIG.get("repeat_library")
    else None
)
ANNOTATION_PROTEIN_FASTA = (
    str(Path(ANNOTATION_CONFIG["protein_fasta"]).expanduser())
    if ANNOTATION_CONFIG.get("protein_fasta")
    else None
)
ANNOTATION_GALBA_SIF = (
    str(Path(ANNOTATION_CONFIG["galba_sif"]).expanduser())
    if ANNOTATION_CONFIG.get("galba_sif")
    else None
)
ANNOTATION_AUGUSTUS_CONFIG = (
    str(Path(ANNOTATION_CONFIG["augustus_config"]).expanduser())
    if ANNOTATION_CONFIG.get("augustus_config")
    else None
)
ANNOTATION_FUNCTIONAL_CONFIG = ANNOTATION_CONFIG.get("functional", {})
ANNOTATION_FUNCTIONAL_ENABLED = bool(
    ANNOTATION_FUNCTIONAL_CONFIG.get("enabled", False)
)
# NCBI NR is optional; the default functional sources are Swiss-Prot, eggNOG and KOfam.
ANNOTATION_NR_ENABLED = bool(
    ANNOTATION_FUNCTIONAL_CONFIG.get("diamond_nr_enabled", False)
)
ANNOTATION_NR_DB = (
    str(Path(ANNOTATION_FUNCTIONAL_CONFIG["nr_db"]).expanduser())
    if ANNOTATION_FUNCTIONAL_CONFIG.get("nr_db")
    else None
)
ANNOTATION_SWISSPROT_DB = (
    str(Path(ANNOTATION_FUNCTIONAL_CONFIG["swissprot_db"]).expanduser())
    if ANNOTATION_FUNCTIONAL_CONFIG.get("swissprot_db")
    else None
)
ANNOTATION_EGGNOG_DB = (
    str(Path(ANNOTATION_FUNCTIONAL_CONFIG["eggnog_db"]).expanduser())
    if ANNOTATION_FUNCTIONAL_CONFIG.get("eggnog_db")
    else None
)
ANNOTATION_KOFAM_CONFIG = (
    str(Path(ANNOTATION_FUNCTIONAL_CONFIG["kofam_config"]).expanduser())
    if ANNOTATION_FUNCTIONAL_CONFIG.get("kofam_config")
    else None
)
if ANNOTATION_ENABLED and not ANNOTATION_REPEAT_LIBRARY:
    raise ValueError(
        "'annotation.repeat_library' is required when annotation.enabled is true"
    )
if ANNOTATION_ENABLED and not ANNOTATION_PROTEIN_FASTA:
    raise ValueError(
        "'annotation.protein_fasta' is required when annotation.enabled is true"
    )
if ANNOTATION_ENABLED and not ANNOTATION_GALBA_SIF:
    raise ValueError(
        "'annotation.galba_sif' is required when annotation.enabled is true"
    )
if ANNOTATION_FUNCTIONAL_ENABLED and not ANNOTATION_ENABLED:
    raise ValueError(
        "'annotation.enabled' must be true when annotation.functional.enabled is true"
    )
functional_databases = {
    "swissprot_db": ANNOTATION_SWISSPROT_DB,
    "eggnog_db": ANNOTATION_EGGNOG_DB,
    "kofam_config": ANNOTATION_KOFAM_CONFIG,
}
if ANNOTATION_NR_ENABLED:
    functional_databases["nr_db"] = ANNOTATION_NR_DB
for name, value in functional_databases.items():
    if ANNOTATION_FUNCTIONAL_ENABLED and not value:
        raise ValueError(
            f"'annotation.functional.{name}' is required when "
            "annotation.functional.enabled is true"
        )
if (
    validate_inputs
    and ANNOTATION_ENABLED
    and not Path(ANNOTATION_REPEAT_LIBRARY).is_file()
):
    raise ValueError(
        f"Annotation repeat library not found: {ANNOTATION_REPEAT_LIBRARY}"
    )
if (
    validate_inputs
    and ANNOTATION_ENABLED
    and not Path(ANNOTATION_PROTEIN_FASTA).is_file()
):
    raise ValueError(
        f"Annotation protein evidence not found: {ANNOTATION_PROTEIN_FASTA}"
    )
if (
    validate_inputs
    and ANNOTATION_ENABLED
    and not Path(ANNOTATION_GALBA_SIF).is_file()
):
    raise ValueError(f"GALBA SIF not found: {ANNOTATION_GALBA_SIF}")
if (
    validate_inputs
    and ANNOTATION_ENABLED
    and ANNOTATION_AUGUSTUS_CONFIG
    and not Path(ANNOTATION_AUGUSTUS_CONFIG).is_dir()
):
    raise ValueError(
        f"Augustus config directory not found: {ANNOTATION_AUGUSTUS_CONFIG}"
    )
for name, value in functional_databases.items():
    if (
        validate_inputs
        and ANNOTATION_FUNCTIONAL_ENABLED
        and value
        and not Path(value).exists()
    ):
        raise ValueError(f"Functional annotation database/config not found: {value}")

ANNOTATION_ASSEMBLIES = {"purged": PURGED_FASTA}
if RAGTAG_ENABLED:
    ANNOTATION_ASSEMBLIES["scaffolds"] = RAGTAG_SCAFFOLDED_FASTA
ANNOTATION_MASKED_FASTAS = [
    ANNOTATION_ROOT / assembly / f"{SAMPLE}.{assembly}.{mask}masked.fa"
    for assembly in ANNOTATION_ASSEMBLIES
    # Gene prediction uses the soft-masked FASTA; hard-masking is opt-in.
    for mask in (("soft", "hard") if ANNOTATION_CONFIG.get("hardmask_enabled", False) else ("soft",))
]
ANNOTATION_GALBA_GFF3 = ANNOTATION_ROOT / "{assembly}" / "galba" / "galba.gff3"
ANNOTATION_GALBA_PROTEIN = (
    ANNOTATION_ROOT / "{assembly}" / "galba" / f"{SAMPLE}.{{assembly}}.proteins.faa"
)
ANNOTATION_GALBA_OUTPUTS = expand(
    [ANNOTATION_GALBA_GFF3, ANNOTATION_GALBA_PROTEIN],
    assembly=list(ANNOTATION_ASSEMBLIES),
)
ANNOTATION_GENE_SUMMARY = (
    ANNOTATION_ROOT / "{assembly}" / "functional" / "annotation_gene_summary" / "summary.csv"
)
ANNOTATION_FUNCTIONAL_OUTPUTS = [
    ANNOTATION_ROOT / assembly / "functional" / filename
    for assembly in ANNOTATION_ASSEMBLIES
    for filename in (
        *(["diamond.nr.tsv"] if ANNOTATION_NR_ENABLED else []),
        "diamond.swissprot.tsv",
        "eggnog.emapper.annotations",
        "kofam.detail.tsv",
        "annotation_gene_summary/summary.csv",
    )
]


rule all:
    input:
        RAW_FASTQC_OUTPUTS
        + [RAW_NANOPLOT_STATS, PURGED_FASTA]
        + (GENOME_SIZE_OUTPUTS if GENOME_SIZE_ENABLED else [])
        + ([RAGTAG_SCAFFOLDED_FASTA] if RAGTAG_ENABLED else [])
        + (QC_OUTPUTS if QC_ENABLED else [])
        # + (QC_MERQURY_OUTPUTS if QC_ENABLED else [])
        + (ANNOTATION_MASKED_FASTAS if ANNOTATION_ENABLED else [])
        + (ANNOTATION_GALBA_OUTPUTS if ANNOTATION_ENABLED else [])
        + (
            ANNOTATION_FUNCTIONAL_OUTPUTS
            if ANNOTATION_FUNCTIONAL_ENABLED
            else []
        )


wildcard_constraints:
    k=r"\d+",


# Keep assembly stages separated by tool and processing phase.
include: "rules/assembly/raw_qc.smk"
include: "rules/assembly/genome_size.smk"
include: "rules/assembly/hifiasm.smk"
include: "rules/assembly/polca.smk"
include: "rules/assembly/purge_dups.smk"
include: "rules/assembly/ragtag.smk"
include: "rules/assembly/qc.smk"
include: "rules/annotation/masking.smk"
include: "rules/annotation/galba.smk"
include: "rules/annotation/functional.smk"
