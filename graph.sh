#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${1:-tests/config.tonkinomys_small.yaml}"
OUT_DIR="${2:-.}"

mkdir -p "$OUT_DIR"

add_step_numbers() {
    python3 -c '
import sys, re
from collections import defaultdict, deque

dot_text = sys.stdin.read()

# 1. Tìm tất cả các node và cạnh (edges)
nodes = re.findall(r"^\s*(\d+)\s*\[", dot_text, re.M)
edges = re.findall(r"(\d+)\s*->\s*(\d+)", dot_text)

# 2. Thuật toán Kahn (Topological Sort) để đánh số đúng thứ tự chạy
in_degree = {n: 0 for n in nodes}
adj = defaultdict(list)

for u, v in edges:
    if u in in_degree and v in in_degree:
        adj[u].append(v)
        in_degree[v] += 1

queue = deque([n for n in nodes if in_degree[n] == 0])
order = {}
step = 1

while queue:
    u = queue.popleft()
    order[u] = step
    step += 1
    for v in adj[u]:
        in_degree[v] -= 1
        if in_degree[v] == 0:
            queue.append(v)

for n in nodes:
    if n not in order:
        order[n] = step
        step += 1

# 3A. Xử lý label chuỗi thường (--dag và --rulegraph)
def replace_quoted_label(match):
    node_id = match.group(1)
    label_content = match.group(2)
    s = order.get(node_id, "?")
    return f"{node_id}[label = \"[Step {s}]\\n{label_content}\""

new_dot = re.sub(r"(\d+)\s*\[label\s*=\s*\"([^\"]+)\"", replace_quoted_label, dot_text)

# 3B. Xử lý label HTML table (--filegraph)
# Chèn trực tiếp "[Step X] " ngay trước tên rule trong thẻ <font point-size="18">
def replace_html_label(match):
    node_id = match.group(1)
    prefix = match.group(2)
    s = order.get(node_id, "?")
    return f"{node_id}{prefix}[Step {s}] "

new_dot = re.sub(
    r"^(\d+)(\s*\[\s*shape=none.*?<b><font point-size=\"18\">)",
    replace_html_label,
    new_dot,
    flags=re.DOTALL | re.MULTILINE
)

print(new_dot)
'
}

echo "Đang tạo các biểu đồ từ config: $CONFIG_FILE ..."

echo "-> Đang tạo dag.png..."
snakemake --configfile "$CONFIG_FILE" --dag | add_step_numbers | dot -Tpng > "$OUT_DIR/dag.png"

echo "-> Đang tạo rulegraph.png..."
snakemake --configfile "$CONFIG_FILE" --rulegraph | add_step_numbers | dot -Tpng > "$OUT_DIR/rulegraph.png"

echo "-> Đang tạo filegraph.png..."
snakemake --configfile "$CONFIG_FILE" --filegraph | add_step_numbers | dot -Tpng > "$OUT_DIR/filegraph.png"

echo "Hoàn tất! Các file đã được lưu tại thư mục: $OUT_DIR"