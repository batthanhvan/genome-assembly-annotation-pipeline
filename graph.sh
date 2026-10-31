snakemake --configfile tests/config.tonkinomys_small.yaml --dag | dot -Tpng > dag.png
snakemake --configfile tests/config.tonkinomys_small.yaml --rulegraph | dot -Tpng > rulegraph.png
snakemake --configfile tests/config.tonkinomys_small.yaml --filegraph | dot -Tpng > filegraph.png