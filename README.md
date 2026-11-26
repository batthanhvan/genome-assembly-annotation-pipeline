# Quy trình lắp ráp hệ gen

Workflow Snakemake phục vụ luận văn tại `uet-master-thesis-2026`, áp dụng cho
dữ liệu *Laonastes aenigmamus* và *Tonkinomys daovantieni*. Quy trình chính:
PacBio HiFi và Illumina → hifiasm → POLCA → purge_dups; RagTag, QC và chú giải
hệ gen có thể bật trong cấu hình. Hiện hard-mask và tìm kiếm DIAMOND NR đang
tắt.

## Chạy workflow

Sao chép [config.yaml.example](config.yaml.example), cập nhật đường dẫn dữ liệu
và thư mục kết quả, rồi chạy từ thư mục gốc repo:

```bash
cp config.yaml.example config.local.yaml
# chỉnh config.local.yaml
bash run.sh --setup-envs  # chạy một lần để chuẩn bị môi trường
CORES=16 bash run.sh config.local.yaml
```

## Graph

Các graph được tạo từ cấu hình test nhỏ [config.tonkinomys_small.yaml](tests/config.tonkinomys_small.yaml):
[DAG](dag.png), [rule graph](rulegraph.png), [file graph](filegraph.png).
Tạo lại bằng:

```bash
bash graph.sh tests/config.tonkinomys_small.yaml .
```
