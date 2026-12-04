"""Count annotated protein-coding genes using only the Python standard library.

Usage: python count_annotation_genes.py [--data-dir PATH] [--out-dir PATH]
Defaults to inputs beside this script and output in annotation_gene_summary.
--gff3, --swissprot, --eggnog and --kofam override single input paths
(the Snakemake workflow passes all four).
"""

import argparse
import csv
from pathlib import Path
from urllib.parse import unquote


def data_rows(path):
    with path.open(encoding="utf-8-sig") as handle:
        for number, line in enumerate(handle, 1):
            if line.strip() and not line.startswith("#"):
                yield number, line.rstrip("\r\n").split("\t")


def gene_mapping(path):
    mapping, cds_parents = {}, set()
    for number, fields in data_rows(path):
        if len(fields) != 9:
            raise ValueError(f"{path}:{number}: expected 9 GFF3 columns")
        attrs = dict(item.split("=", 1) for item in fields[8].split(";") if "=" in item)
        parents = {unquote(p) for p in attrs.get("Parent", "").split(",") if p}
        if fields[2] in {"mRNA", "transcript"} and "ID" in attrs and parents:
            transcript = unquote(attrs["ID"])
            if transcript in mapping and mapping[transcript] != parents:
                raise ValueError(f"Conflicting parents for {transcript}")
            mapping[transcript] = parents
        elif fields[2] == "CDS":
            if not parents:
                raise ValueError(f"{path}:{number}: CDS without Parent")
            cds_parents.update(parents)
    missing = cds_parents - mapping.keys()
    if missing:
        raise ValueError(f"CDS parents missing transcript mapping: {sorted(missing)[:10]}")
    genes = set().union(*(mapping[tx] for tx in cds_parents))
    if not genes:
        raise ValueError("No protein-coding genes found")
    return mapping, cds_parents, genes


def swissprot_ids(path):
    ids = set()
    for number, fields in data_rows(path):
        if len(fields) != 12:
            raise ValueError(f"{path}:{number}: expected 12 Swiss-Prot columns")
        ids.add(fields[0])
    return ids


def eggnog_ids(path):
    ids, header = set(), None
    with path.open(encoding="utf-8-sig") as handle:
        for number, line in enumerate(handle, 1):
            if line.startswith("#query\t"):
                header = line.rstrip("\r\n").lstrip("#").split("\t")
                query_index = header.index("query")
                seed_index = header.index("seed_ortholog")
                continue
            if not line.strip() or line.startswith("#"):
                continue
            if header is None:
                raise ValueError(f"{path}:{number}: eggNOG header missing")
            fields = line.rstrip("\r\n").split("\t")
            if len(fields) != len(header):
                raise ValueError(f"{path}:{number}: unexpected eggNOG column count")
            if fields[seed_index].strip() not in {"", "-"}:
                ids.add(fields[query_index])
    if header is None:
        raise ValueError(f"{path}: eggNOG header missing")
    return ids


def kofam_ids(path):
    ids = set()
    for number, fields in data_rows(path):
        if len(fields) < 6 or fields[0].strip() not in {"", "*"}:
            raise ValueError(f"{path}:{number}: expected KOfam detail-tsv format")
        if fields[0].strip() == "*":
            ids.add(fields[1])
    return ids


def write_ids(path, ids):
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        for identifier in sorted(ids):
            handle.write(identifier + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--out-dir", type=Path)
    parser.add_argument("--gff3", type=Path, help="default: DATA_DIR/galba.gff3")
    parser.add_argument("--swissprot", type=Path,
                        help="default: DATA_DIR/swissprot_results.tsv")
    parser.add_argument("--eggnog", type=Path,
                        help="default: DATA_DIR/eggnog/galba.emapper.annotations")
    parser.add_argument("--kofam", type=Path, help="default: DATA_DIR/kofam_results.tsv")
    parser.add_argument("--allow-missing-kofam", action="store_true",
                        help="Explicitly allow an overall union of SwissProt and eggNOG only")
    args = parser.parse_args()
    root = args.data_dir.resolve()
    out = args.out_dir or root / "annotation_gene_summary"
    mapping, coding_transcripts, coding_genes = gene_mapping(args.gff3 or root / "galba.gff3")
    sources = {
        "SwissProt": swissprot_ids(args.swissprot or root / "swissprot_results.tsv"),
        "eggNOG": eggnog_ids(args.eggnog or root / "eggnog" / "galba.emapper.annotations"),
    }
    kofam_path = args.kofam or root / "kofam_results.tsv"
    if kofam_path.exists():
        sources["KOfam"] = kofam_ids(kofam_path)
    elif not args.allow_missing_kofam:
        raise FileNotFoundError(f"{kofam_path}; use --allow-missing-kofam for a two-source union")
    else:
        print("KOfam input missing: overall includes SwissProt and eggNOG only.")
    gene_sets = {}
    for name, proteins in sources.items():
        missing = proteins - coding_transcripts
        if missing:
            raise ValueError(f"{name}: unmapped/noncoding queries: {sorted(missing)[:10]}")
        gene_sets[name] = set().union(*(mapping[tx] for tx in proteins))
    overall = set().union(*gene_sets.values())
    unannotated = coding_genes - overall
    assert overall <= coding_genes
    assert len(overall) + len(unannotated) == len(coding_genes)
    out.mkdir(parents=True, exist_ok=True)
    write_ids(out / "all_protein_coding_gene_ids.txt", coding_genes)
    summary = []
    for name, genes in gene_sets.items():
        write_ids(out / f"{name}.unique_protein_ids.txt", sources[name])
        write_ids(out / f"{name}.unique_gene_ids.txt", genes)
        summary.append([name, len(sources[name]), len(genes), len(coding_genes),
                        round(100 * len(genes) / len(coding_genes), 4)])
    for name, ids in [("Overall", overall), ("Unannotated", unannotated)]:
        write_ids(out / f"{name.lower()}.unique_gene_ids.txt", ids)
        summary.append([name, "", len(ids), len(coding_genes),
                        round(100 * len(ids) / len(coding_genes), 4)])
    with (out / "summary.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["Source", "UniqueProteins", "UniqueGenes", "TotalCodingGenes", "PercentGenes"])
        writer.writerows(summary)
    with (out / "gene_source_membership.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["GeneID", *sources, "Overall"])
        for gene in sorted(coding_genes):
            writer.writerow([gene, *(int(gene in gene_sets[name]) for name in sources),
                             int(gene in overall)])
    (out / "criteria.txt").write_text(
        "Mapping: transcript ID -> Parent in galba.gff3.\n"
        "Denominator: unique genes with at least one CDS-bearing transcript.\n"
        "SwissProt: all query IDs with hits in supplied TSV; no additional filter.\n"
        "eggNOG: nonempty, non-dash seed_ortholog; includes unknown functions.\n"
        "KOfam: detail-tsv rows marked * in the first column only.\n"
        "Overall: union of unique gene IDs across available selected sources.\n"
        "Unmapped/noncoding selected queries cause an error.\n"
        + "Included sources: " + ", ".join(sources) + "\n", encoding="utf-8")
    for name, _, count, total, percent in summary:
        print(f"{name}: {count:,}/{total:,} genes ({percent:.2f}%)")
    print(f"Outputs: {out}")


if __name__ == "__main__":
    main()
