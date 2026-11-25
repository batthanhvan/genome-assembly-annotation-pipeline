/home/btv/miniforge3/envs/snakemake_env/bin/snakemake \
  --configfile tests/config.tonkinomys_small.yaml \
  --cores 16 \
  --dry-run \
  --printshellcmds \
  &> commands.dryrun