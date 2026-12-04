# Quy trình lắp ráp hệ gen

Workflow Snakemake phục vụ luận văn tại `uet-master-thesis-2026`, áp dụng cho
dữ liệu *Laonastes aenigmamus* và *Tonkinomys daovantieni*. Quy trình chính:
PacBio HiFi và Illumina → hifiasm → POLCA → purge_dups; RagTag, QC và chú giải
hệ gen có thể bật trong cấu hình. Ước lượng kích thước hệ gen bằng Jellyfish
và GenomeScope 2 (`genome_size_estimate.enabled`, hỗ trợ nhiều giá trị `k`)
cũng là nhánh tùy chọn. Hard-mask và tìm kiếm DIAMOND NR mặc định tắt.
Khi bật chú giải chức năng, workflow đếm số gen có chú giải từ Swiss-Prot,
eggNOG và KOfam bằng [count_annotation_genes.py](scripts/count_annotation_genes.py)
(`functional/annotation_gene_summary/summary.csv`).

## Chạy workflow

Sao chép [config.yaml.example](config.yaml.example), cập nhật đường dẫn dữ liệu
và thư mục kết quả, rồi chạy từ thư mục gốc repo:

```bash
cp config.yaml.example config.local.yaml
# chỉnh config.local.yaml
bash run.sh --setup-envs  # chạy một lần để chuẩn bị môi trường
CORES=16 bash run.sh config.local.yaml
```

Sau khi sửa `environment.yaml` hoặc `envs/*.yaml`, xóa môi trường cũ và cài lại
bằng [reinstall_envs.sh](reinstall_envs.sh). Mặc định script xóa các môi trường
rule không còn khớp với `envs/*.yaml` cùng môi trường `snakemake-core`, rồi gọi
`run.sh --setup-envs`:

```bash
bash reinstall_envs.sh --dry-run  # xem trước những gì sẽ bị xóa
bash reinstall_envs.sh            # xóa và cài lại (hỏi xác nhận)
bash reinstall_envs.sh --all      # cài lại toàn bộ môi trường rule
```

Thêm `--keep-core` để giữ `snakemake-core`, `--yes` để bỏ bước xác nhận.

## Chạy trên cụm Slurm

Cần Snakemake 8+ và `snakemake-executor-plugin-slurm` (đã có trong
[environment.yaml](environment.yaml)). Sửa `slurm_account`, `slurm_partition`
và tài nguyên từng rule trong [profiles/slurm/config.yaml](profiles/slurm/config.yaml),
rồi chạy:

```bash
snakemake --profile profiles/slurm --configfile config.local.yaml
```

Mỗi rule là một tác vụ Slurm, chạy trong môi trường Conda của rule đó; tác vụ
lỗi được thử lại tối đa hai lần và đầu ra dở dang được chạy lại khi khởi động lại.

## Graph

Các graph được tạo từ cấu hình test nhỏ [config.tonkinomys_small.yaml](tests/config.tonkinomys_small.yaml):
[DAG](dag.png), [rule graph](rulegraph.png), [file graph](filegraph.png).
Tạo lại bằng:

```bash
bash graph.sh tests/config.tonkinomys_small.yaml .
```
