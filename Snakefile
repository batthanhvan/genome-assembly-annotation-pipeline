"""Step-by-step genome assembly and annotation workflow."""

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
EXTRACT_CONTIGS_OUTPUT_DIR = HIFIASM_OUTPUT_DIR
POLCA_OUTPUT_DIR = EXTRACT_CONTIGS_OUTPUT_DIR / "polca"
PURGE_OUTPUT_DIR = POLCA_OUTPUT_DIR / "purge_dups"
THREADS = int(config["threads"])
GENOME_SIZE_CONFIG = config.get("genome_size_estimate", {})
GENOME_SIZE_K = int(GENOME_SIZE_CONFIG.get("k", 21))
GENOME_SIZE_TABLE = int(GENOME_SIZE_CONFIG.get("jellyfish_size", 1000000000))
GENOME_SIZE_OUTPUT_DIR = ASSEMBLY_OUTPUT_DIR
JELLYFISH_OUTPUT_DIR = GENOME_SIZE_OUTPUT_DIR / "jellyfish"
JELLYFISH_COUNT_OUTPUT_DIR = JELLYFISH_OUTPUT_DIR
JELLYFISH_HISTO_OUTPUT_DIR = JELLYFISH_OUTPUT_DIR
GENOMESCOPE_OUTPUT_DIR = JELLYFISH_HISTO_OUTPUT_DIR / "genomescope"
GENOME_SIZE_JF = JELLYFISH_COUNT_OUTPUT_DIR / f"{SAMPLE}.k{GENOME_SIZE_K}.jf"
GENOME_SIZE_HISTO = JELLYFISH_HISTO_OUTPUT_DIR / f"{SAMPLE}.k{GENOME_SIZE_K}.histo"
GENOME_SIZE_DONE = GENOMESCOPE_OUTPUT_DIR / "genomescope.done"

if not isinstance(LONG_READS, list) or not LONG_READS:
    raise ValueError("'long_reads' must be a non-empty list in config.yaml")
if not isinstance(config["short_reads"], dict):
    raise ValueError("'short_reads' must contain 'r1' and 'r2'")
if THREADS < 1:
    raise ValueError("'threads' must be greater than zero")
if GENOME_SIZE_K < 1:
    raise ValueError("'genome_size_estimate.k' must be greater than zero")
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
RAW_NANOPLOT_DONE = RAW_NANOPLOT_OUTPUT_DIR / "nanoplot.done"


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
CONTIGS_FASTA = EXTRACT_CONTIGS_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.fa"
POLISHED_FASTA = POLCA_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.polca.fa"
PURGE_PREFIX = PURGE_OUTPUT_DIR / f"{SAMPLE}.bp.p_ctg.polca"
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
QC_ASSEMBLY_DIRS = {
    name: assembly.parent for name, assembly in QC_ASSEMBLIES.items()
}
QC_DONE = [
    QC_ROOT / name / tool / f"{tool}.done"
    for name in QC_ASSEMBLIES
    for tool in ("quast", "busco", "merqury")
]
MERQURY_CONFIG = QC_CONFIG.get("merqury", {})
MERQURY_ROOT = QC_ROOT / "merqury"
MERQURY_MERYL_ROOT = MERQURY_ROOT / "meryl"
MERQURY_READ_DBS = [
    MERQURY_MERYL_ROOT / f"read_{fastqc_stem(read)}.meryl"
    for read in SHORT_READS.values()
]
MERQURY_MERGED_DB = MERQURY_MERYL_ROOT / f"{SAMPLE}.meryl"
MERQURY_DB = (
    str(Path(MERQURY_CONFIG["meryl_db"]).expanduser())
    if MERQURY_CONFIG.get("meryl_db")
    else str(MERQURY_MERGED_DB)
)
if QC_ENABLED and not QC_CONFIG.get("busco_lineage"):
    raise ValueError("'qc.busco_lineage' is required when qc.enabled is true")
if QC_ENABLED and MERQURY_CONFIG.get("meryl_db"):
    if validate_inputs and not Path(MERQURY_DB).is_dir():
        raise ValueError(f"Merqury Meryl database not found: {MERQURY_DB}")


rule all:
    input:
        RAW_FASTQC_OUTPUTS
        + [RAW_NANOPLOT_DONE, GENOME_SIZE_DONE, PURGED_FASTA]
        + ([RAGTAG_SCAFFOLDED_FASTA] if RAGTAG_ENABLED else [])
        + (QC_DONE if QC_ENABLED else [])


# Keep assembly stages separated by tool and processing phase.
include: "rules/assembly/raw_qc.smk"
include: "rules/assembly/genome_size.smk"
include: "rules/assembly/hifiasm.smk"
include: "rules/assembly/polca.smk"
include: "rules/assembly/purge_dups.smk"
include: "rules/assembly/ragtag.smk"
include: "rules/assembly/qc.smk"
