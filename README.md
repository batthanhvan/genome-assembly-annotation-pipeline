# Genome assembly pipeline

This Snakemake workflow assembles long reads with hifiasm, polishes the
primary contigs with POLCA, removes duplicated regions with purge_dups, and
optionally scaffolds the purged assembly with RagTag.

It also provides:

- FastQC for Illumina reads and NanoPlot for long reads.
- QUAST and BUSCO quality control.
- Optional RepeatMasker soft- and hard-masking for purged and RagTag
  scaffolded assemblies.

Jellyfish, GenomeScope, Meryl, and Merqury are temporarily disabled.

## Configuration

Copy [config.yaml.example](config.yaml.example) and edit the input paths:

```bash
cp config.yaml.example config.local.yaml
```

The required inputs are:

- `long_reads`: one or more PacBio HiFi.
- `short_reads.r1` and `short_reads.r2`: paired Illumina FASTQ files.
- `output_dir`: root directory for all generated files.
- `threads`: number of CPU threads.

Set `validate_inputs: false` only for DAG or syntax checks with placeholder
paths. Keep it enabled for real runs.

To enable the initial annotation masking stages, provide a RepeatModeler
library (or another RepeatMasker-compatible library):

```yaml
annotation:
  enabled: true
  repeat_library: /absolute/path/to/sample-families.fa
```

The purged assembly is always processed. The RagTag scaffolded assembly is
also processed when `ragtag.enabled` is true. Each input produces independent
soft-masked and hard-masked FASTA files under `output_dir/annotation/`.

GALBA uses the soft-masked FASTA and protein sequence evidence:

```yaml
annotation:
  enabled: true
  repeat_library: /absolute/path/to/sample-families.fa
  protein_fasta: /absolute/path/to/proteins.fa
  galba_sif: /absolute/path/to/galba.sif
  augustus_config: /absolute/path/to/augustus_config
```

GALBA writes `galba.gff3` and `<sample>.<assembly>.proteins.faa` under
`output_dir/annotation/<assembly>/galba/`.

### Functional annotation

Set `annotation.functional.enabled` to `true` to annotate the GALBA protein
sequences with four independent databases:

- **NR** and **SwissProt**: DIAMOND `blastp` searches; provide `.dmnd`
  database paths.
- **EggNOG**: EggNOG-mapper orthology and functional assignment; provide the
  EggNOG-mapper `data/` directory downloaded with
  `download_eggnog_data.py`.
- **Kofam**: KEGG Orthology assignment with KofamScan; provide its
  `config.yml`, whose `profile` and `ko_list` entries point to the downloaded
  Kofam files.

Example:

```yaml
annotation:
  functional:
    enabled: true
    nr_db: /absolute/path/to/nr.dmnd
    swissprot_db: /absolute/path/to/swissprot.dmnd
    eggnog_db: /absolute/path/to/eggnog_data
    kofam_config: /absolute/path/to/kofam/config.yml
    evalue: 1e-5
```

Results are written under `output_dir/annotation/<assembly>/functional/`:
`diamond.nr.tsv`, `diamond.swissprot.tsv`, `eggnog.emapper.annotations`,
and `kofam.detail.tsv`. The TSV outputs preserve the tabular formats needed
for downstream gene-function summaries.

## Output layout

Each processing step writes to a directory derived from its input directory:

```text
output_dir/
├── logs/
└── assembly/
    ├── fastqc/
    ├── nanoplot/NanoStats.txt
    └── hifiasm/
        ├── <sample>.bp.p_ctg.gfa
        ├── <sample>.bp.p_ctg.fa
        ├── quast/report.html
        ├── busco/<sample>_hifiasm/run_<lineage>/short_summary.txt
        └── polca/
            ├── quast/report.html
            ├── busco/<sample>_polca/run_<lineage>/short_summary.txt
            └── purge_dups/
                ├── quast/report.html
                ├── busco/<sample>_purge_dups/run_<lineage>/short_summary.txt
                └── ragtag/
                    ├── quast/report.html
                    └── busco/<sample>_ragtag/run_<lineage>/short_summary.txt
```

The main assembly files are placed as follows:

```text
assembly/hifiasm/<sample>.bp.p_ctg.gfa
assembly/hifiasm/<sample>.bp.p_ctg.fa
assembly/hifiasm/polca/<sample>.bp.p_ctg.polca.fa
assembly/hifiasm/polca/purge_dups/<sample>.bp.p_ctg.polca.purged.fa
assembly/hifiasm/polca/purge_dups/ragtag/ragtag.scaffold.fasta
```

QUAST and BUSCO write their reports next to the corresponding assembly input.
Their logs mirror the assembly subdirectories under `output_dir/logs/`.


## Usage

### Mamba

With Mamba and Conda available from Miniforge, install `snakemake-core`
and all rule environments in one command.

```bash
bash run.sh --setup-envs
```

This setup needs no sample configuration or input data. Mamba installs the
packages. Snakemake uses Conda to locate and activate the rule environments.
The cache is under `${XDG_CACHE_HOME:-$HOME/.cache}/snakemake/genome-assembly`.
Set `SNAKEMAKE_CONDA_PREFIX` to use a different location on a Linux filesystem.
Pass an existing configuration to `--setup-envs` to install only the
environments it uses.

After a failed installation, clean up incomplete rule environments and retry.

```bash
bash run.sh --clean-envs && bash run.sh --setup-envs
```

Completed environments and the shared Mamba package cache are preserved.
Use the same `SNAKEMAKE_CONDA_PREFIX` for cleanup and installation if you
set a custom cache path. Wait for other workflows using that cache to finish.

Snakemake uses [assembly](envs/assembly.yaml) for assembly, polishing,
duplicate removal, and scaffolding. [qc](envs/qc.yaml) supplies FastQC,
NanoPlot, QUAST, and BUSCO. When `qc.busco_sif` is set, the BUSCO rule uses
that image. [annotation](envs/annotation.yaml) supplies repeat masking and
functional annotation tools. GALBA uses the configured SIF.

Before running the workflow, copy the example configuration and edit the
input paths, sample name, and output directory.

```bash
cp config.yaml.example config.local.yaml
```

Run the complete workflow locally. `run.sh` uses 16 cores by default and
executes one Snakemake job at a time:

```bash
CORES=16 bash run.sh config.local.yaml
```

Use a dry-run to inspect the planned jobs:

```bash
CORES=16 bash run.sh config.local.yaml --dry-run --printshellcmds
```

### Docker

Build the image:

```bash
bash dockerfiles/build_assembly-tools.sh
```

Run the workflow with the image:

```bash
docker run --rm \
  -v "$PWD:/workspace" \
  -w /workspace \
  genome-assembly-tools:latest \
  --configfile config.local.yaml \
  --cores 16 \
  --jobs 1 \
  --printshellcmds
```

For Docker, make sure `output_dir` is writable by the container user:

```bash
mkdir -p output_dir
chmod -R ugo+rwX output_dir
```

### Dry-run and small test

Validate the workflow without executing tools:

```bash
CORES=1 bash run.sh config.local.yaml --dry-run
```

Run the workflow:

```bash
CORES=36 bash run.sh config.local.yaml
```

For the small repository test:

```bash
CORES=1 bash run.sh tests/config.tonkinomys_small.yaml --dry-run
```

The `all` rule requires raw-read QC, the purged assembly, optional RagTag
output, and enabled assembly QC outputs.

## SLURM profile

Run the workflow on SLURM with:

```bash
SNAKEMAKE_CONDA_PREFIX="${SNAKEMAKE_CONDA_PREFIX:-${XDG_CACHE_HOME:-$HOME/.cache}/snakemake/genome-assembly}" \
  snakemake --sdm conda --profile profiles/slurm \
  --configfile config.local.yaml
```

Edit [profiles/slurm/config.yaml](profiles/slurm/config.yaml) for the
cluster's account, partition, job limit, memory, and runtime defaults.
The profile requires Snakemake's SLURM executor plugin.

## Container

The container packages the dependencies from `environment.yaml` and the
three rule-environment files together in its micromamba environment:

```bash
bash dockerfiles/build_assembly-tools.sh
```

Build without pushing:

```bash
PUSH=0 bash dockerfiles/build_assembly-tools.sh
```

Run with the SIF when available, or use the local Mamba installation:

```bash
bash run.sh config.local.yaml
```

For the local test:

```bash
CORES=16 bash run.sh tests/config.tonkinomys_small.yaml
```

The script uses `genome-assembly-tools.sif` by default. Override it with
`SIF=/path/to/image.sif`. If no image is found, it starts Snakemake in
`snakemake-core` with per-rule Conda deployment enabled.
