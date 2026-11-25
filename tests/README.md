# Chuẩn bị dữ liệu test cho Snakemake

Các lệnh chuẩn bị bộ dữ liệu *E. coli* dưới đây được đối chiếu từ lịch sử Bash và cấu hình [config.tonkinomys_.yaml](config.tonkinomys_.yaml). Dù tên file và trường `sample` vẫn dùng `tonkinomys`, cấu hình này đọc dữ liệu *E. coli* và ghi vào `tests/results/e_coli`.

## 1. Chuẩn bị công cụ

Cần `fasterq-dump` (SRA Toolkit), `datasets` (NCBI Datasets CLI), `unzip` và `md5sum`. Nếu đã có môi trường `ncbi` như trong lịch sử, chạy `mamba activate ncbi`. Trên máy mới, dùng Mamba để tạo môi trường. [Hướng dẫn cài NCBI Datasets](https://www.ncbi.nlm.nih.gov/datasets/docs/v2/command-line-tools/download-and-install/)

```bash
mamba create -n ncbi -c conda-forge -c bioconda sra-tools ncbi-datasets-cli
mamba activate ncbi
```

Ba tệp FASTQ hiện có chiếm tổng cộng khoảng 3,4 GiB. `fasterq-dump` còn cần dung lượng tạm, có thể tới khoảng 10 lần kích thước tệp đang xuất. Kiểm tra dung lượng trống bằng `df -h tests/data` từ thư mục gốc repo. [Tài liệu SRA Toolkit](https://github.com/ncbi/sra-tools/wiki/HowTo:-fasterq-dump#fasterq-dump)

## 2. Tải và giải nén dữ liệu *E. coli*

Từ thư mục gốc repo (nơi có `Snakefile`), chạy các bước tương ứng với dữ liệu còn thiếu. Nếu đã có `ncbi_dataset.zip`, dùng lại ZIP đó và chạy bước giải nén. Tùy chọn `-n` giữ các tệp đã giải nén trên đĩa.

```bash
cd tests/data

# PacBio HiFi
fasterq-dump SRR10971019 --threads 16 --progress

# Bộ gen tham chiếu RefSeq cho RagTag
if [[ ! -e ncbi_dataset.zip ]]; then
    datasets download genome accession GCF_000005845.2 --include genome
fi
unzip -n ncbi_dataset.zip

# Reads ngắn paired-end
fasterq-dump SRR1770413 --split-files --threads 16 --progress
```


## 3. Kiểm tra đầu vào

Chạy trong `tests/data`. `md5sum -c` kiểm tra ba tệp thuộc gói NCBI, gồm FASTA tham chiếu *E. coli* K-12 MG1655 ở `ncbi_dataset/data/GCF_000005845.2/GCF_000005845.2_ASM584v2_genomic.fna`. Với FASTQ, mỗi read chiếm bốn dòng.

```bash
unzip -tq ncbi_dataset.zip
md5sum -c md5sum.txt
wc -l SRR10971019.fastq SRR1770413_1.fastq SRR1770413_2.fastq
```

| Tệp | Số dòng | Số reads |
| --- | ---: | ---: |
| `SRR10971019.fastq` | 382056 | 95514 |
| `SRR1770413_1.fastq` | 2573012 | 643253 |
| `SRR1770413_2.fastq` | 2573012 | 643253 |

## 4. Chạy Snakemake

Quay về thư mục gốc repo và chạy dry-run. Cách thiết lập môi trường workflow có trong [README của dự án](../README.md).

```bash
cd ../..
CORES=16 bash run.sh tests/config.tonkinomys_.yaml --dry-run
```

Trước khi chạy thật trên máy khác, cập nhật `qc.busco_sif` và `qc.busco_lineage` theo đường dẫn trên máy đó. Cấu hình hiện dùng Singularity và lineage BUSCO `enterobacterales_odb10` có sẵn trên đĩa vì rule chạy ở chế độ `--offline`.

```bash
CORES=16 bash run.sh tests/config.tonkinomys_.yaml
```

## Bộ test nhỏ và CI

[config.tonkinomys_small.yaml](config.tonkinomys_small.yaml) dùng các tệp có sẵn trong [`data/tonkinomys_small/`](data/tonkinomys_small), gồm ba FASTQ nén với 100 reads mỗi tệp và một FASTA tham chiếu 100 kb. Lịch sử Bash có các lệnh dry-run và tạo DAG cho cấu hình này. Chưa tìm thấy lệnh tạo các tệp rút gọn trong phần lịch sử đã lưu.

```bash
CORES=1 bash run.sh tests/config.tonkinomys_small.yaml --dry-run
```

[config.ci.yaml](config.ci.yaml) dùng ba tệp FASTQ mẫu có sẵn trong `tests/data`.
