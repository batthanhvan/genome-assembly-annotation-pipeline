# Genome assembly pipeline

This Snakemake workflow assembles long reads with hifiasm, polishes the
primary contigs with POLCA, removes duplicated regions with purge_dups, and
optionally scaffolds the purged assembly with RagTag.

It also provides:

- FastQC for Illumina reads and NanoPlot for long reads.
- Jellyfish/GenomeScope genome-size estimation.
- QUAST, BUSCO, and Merqury quality control.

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

## Output layout

Each processing step writes to a directory derived from its input directory:

```text
output_dir/
├── logs/
├── assembly/
│   ├── fastqc/
│   ├── nanoplot/
│   ├── jellyfish/
│   │   └── genomescope/
│   ├── hifiasm/
│   │   ├── <sample>.bp.p_ctg.gfa
│   │   ├── <sample>.bp.p_ctg.fa
│   │   ├── quast/quast.done
│   │   ├── busco/busco.done
│   │   ├── merqury/merqury.done
│   │   └── polca/
│   │       ├── quast/quast.done
│   │       ├── busco/busco.done
│   │       ├── merqury/merqury.done
│   │       └── purge_dups/
│   │           ├── quast/quast.done
│   │           ├── busco/busco.done
│   │           ├── merqury/merqury.done
│   │           └── ragtag/
│   │               ├── quast/quast.done
│   │               ├── busco/busco.done
│   │               └── merqury/merqury.done
│   └── merqury/
│       └── meryl/
```

The main assembly files are placed as follows:

```text
assembly/hifiasm/<sample>.bp.p_ctg.gfa
assembly/hifiasm/<sample>.bp.p_ctg.fa
assembly/hifiasm/polca/<sample>.bp.p_ctg.polca.fa
assembly/hifiasm/polca/purge_dups/<sample>.bp.p_ctg.polca.purged.fa
assembly/hifiasm/polca/purge_dups/ragtag/ragtag.scaffold.fasta
```

The `quast`, `busco`, and `merqury` outputs and their completion markers are
created together under the directory of the corresponding assembly input.


## Usage

Copy the example configuration and edit the input paths, sample name, and
output directory:

```bash
cp config.yaml.example config.local.yaml
```

### Conda/Mamba

Create the environment:

```bash
mamba env create -n genome-assembly -f environment.yaml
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
snakemake --configfile config.local.yaml \
  --cores 1 --dry-run --printshellcmds
```

Run the workflow:

```bash
snakemake --configfile config.local.yaml \
  --cores 36 --printshellcmds
```

For the small repository test:

```bash
snakemake --configfile tests/config.tonkinomys_small.yaml \
  --cores 1 --dry-run --printshellcmds
```

The `all` rule requires raw-read QC, genome-size estimation, the purged
assembly, optional RagTag output, and enabled assembly QC outputs.

## SLURM profile

Run the workflow on SLURM with:

```bash
snakemake --profile profiles/slurm \
  --configfile config.local.yaml
```

Edit [profiles/slurm/config.yaml](profiles/slurm/config.yaml) for the
cluster's account, partition, job limit, memory, and runtime defaults.
The profile requires Snakemake's SLURM executor plugin.

## Container

The container follows the repository's `environment.yaml` and installs the
same assembly tools in a reproducible micromamba environment:

```bash
bash dockerfiles/build_assembly-tools.sh
```

Build without pushing:

```bash
PUSH=0 bash dockerfiles/build_assembly-tools.sh
```

Run with the SIF when available, or fall back to the Conda/Mamba
environment:

```bash
bash run.sh config.local.yaml
```

For the local test:

```bash
CORES=16 bash run.sh tests/config.tonkinomys_small.yaml
```

The script uses `genome-assembly-tools.sif` by default. Override it with
`SIF=/path/to/image.sif`. If no image is found, it uses the
`genome-assembly` environment; create that environment with:

```bash
mamba env create -n genome-assembly -f environment.yaml
```
