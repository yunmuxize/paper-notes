---
name: pdf-translate
description: Translate academic PDFs to bilingual dual-column layout + extract figures for notes. Use when the user asks to translate a paper/PDF to Chinese, says "翻译论文", "translate paper", "双栏翻译", "帮我翻译", "提取图片", "论文笔记", "整理论文", or gives a PDF path for translation/analysis.
argument-hint: "[pdf-path] [page-range] [--notes]"
allowed-tools: Bash(*), Read, Write
---

# PDF Translation + Figure Extraction + Notes

Translate: $ARGUMENTS

## Role

Academic PDF toolkit with three capabilities:
1. **翻译** — bilingual dual-column PDF (pdf2zh-next + DeepSeek-V4-Flash + JSON mode)
2. **图片提取** — extract all figures from PDF with page/bbox metadata (MinerU + PyMuPDF fallback)
3. **笔记生成** — generate illustrated study notes skeleton with embedded paper figures

## Constants

- **PDF2ZH_NEXT** — `~/.local/bin/pdf2zh_next` (installed via `uv tool install --python 3.12 pdf2zh-next`, requires `bitstring<5` pin)
- **MINERU** — `~/.mineru/bin/mineru` (v4.x, CLI 已重构为子命令模式；installed via `uv venv ~/.mineru --python 3.12 && VIRTUAL_ENV=~/.mineru uv pip install "mineru[all]"`, set `MINERU_MODEL_SOURCE=modelscope` for domestic download)
- **VENV** — `~/.local/share/uv/tools/babeldoc` (for pymupdf quality verification + fallback image extraction)
- **GATEWAY** — `https://llmapi.pcl.ac.cn/v1` (PCL, 国内直连，**勿走代理**)
- **MODEL** — `DeepSeek-V4.1-Flash-1017` (3s/段，无 reasoning；GLM-5.2 慢 5 倍因强制 reasoning 不可关闭)
- **API_KEY** — `$PCL_YRZ_API_KEY` environment variable
- **JSON_MODE** — `--openai-enable-json-mode` 强制结构化输出，避免解析错误
- **BIG_DOWNLOADS** — torch/模型等大文件走 mihomo「良心云」订阅（控制 API `127.0.0.1:9097`），完成后切回 PPVPN
- **WRAPPER** — `~/Paper/babeldoc-translate.sh`（翻译封装脚本）
- **NOTES_SCRIPT** — `~/Paper/paper-notes.sh`（图片提取+笔记生成脚本）

## Setup Check

Before first use each session, verify:
```bash
command -v pdf2zh_next >/dev/null && echo "pdf2zh OK" || echo "MISSING: uv tool install --python 3.12 pdf2zh-next"
[ -x ~/.mineru/bin/mineru ] && echo "mineru OK" || echo "mineru 未装（可选：提图默认走 Step 6 Option B 的 PyMuPDF，不要为此默认下载数 GB 模型）"
[ -n "$PCL_YRZ_API_KEY" ] && echo "KEY OK" || echo "MISSING: PCL_YRZ_API_KEY"
[ -d ~/unlimited-ocr2/env ] && [ -f ~/unlimited-ocr2/model/config.json ] && echo "OCR2 OK" || echo "OCR2 MISSING (仅扫描件 lane 需要)"
```

If `bitstring` import fails (cannot import name 'BitStream'), pin it:
```bash
VIRTUAL_ENV=~/.local/share/uv/tools/pdf2zh-next uv pip install 'bitstring<5'
```

## MinerU v4 Installation (optional — only for precise layout figures)

> **MinerU 是可选项**：翻译主链路（Step 3）完全不需要它；提图默认用 Step 6 Option B 的 PyMuPDF（零下载）。
> 只有需要精确 bbox 版面块时才装，且 **torch 必须 cu128**（`--index-url https://download.pytorch.org/whl/cu128`；PyPI 默认 cu130 在驱动 12080 上不可用）。
> 大文件下载（torch/模型）走 mihomo「良心云」订阅，下完把 `🚀 节点选择` 切回 PPVPN。

> **MinerU v4 CLI 已重构**（2026-10 实测验证）：旧版 `-p/-o/-b` 全局参数已废弃，改为 `parse`/`read`/`list`/`show`/`server` 子命令。首次使用必须 `mineru server start`。

```bash
uv venv ~/.mineru --python 3.12
VIRTUAL_ENV=~/.mineru uv pip install -U "mineru[all]"
# 国内模型下载加速：
export MINERU_MODEL_SOURCE=modelscope
# 验证安装：
~/.mineru/bin/mineru --version
~/.mineru/bin/mineru server start  # 启动本地服务（必须）
# flash 档位开箱即用（本地文本解析 + 版面分析）
# standard 档位需下载模型：
~/.mineru/bin/mineru-kit models download --tier standard
```

## Workflow

### Step 1: Parse Arguments

From `$ARGUMENTS`, extract:
- **PDF path** (required) — absolute or relative path to the PDF file
- **Page range** (optional) — e.g. "1-10" to translate only pages 1-10 (skip references)
- If user says "参考文献也要翻" or "全文", translate all pages (no --pages flag)
- If user says "只翻正文" or "不要翻参考文献", find where References start and use `--pages 1-N`

### Step 2: Verify Input

```bash
[ -f "$PDF" ] || { echo "ERROR: 文件不存在: $PDF"; exit 1; }
```

Check page count and find References page if needed:
```bash
~/.local/share/uv/tools/babeldoc/bin/python -c "
import pymupdf
d=pymupdf.open('$PDF')
print('pages:', d.page_count)
for i,page in enumerate(d):
    if 'References' in page.get_text() or 'REFERENCES' in page.get_text():
        print(f'References start at page {i+1}'); break
"
```

**检测扫描件（无文本层 PDF）**：若平均每页文本 < 100 字符，本 PDF 无文本层，pdf2zh 无法工作，转 Step 3b（OCR2 扫描件 lane）：
```bash
~/.local/share/uv/tools/babeldoc/bin/python -c "
import pymupdf
d=pymupdf.open('$PDF')
avg=sum(len(p.get_text()) for p in d)/max(d.page_count,1)
print(f'avg_chars_per_page={avg:.0f}')
print('SCANNED — use OCR2 lane (Step 3b)' if avg<100 else 'TEXT_LAYER OK — pdf2zh lane')
"
```

### Step 3: Translate

**Critical: unset all proxy env vars (PCL gateway is domestic, proxy causes timeout).**

```bash
unset ALL_PROXY HTTPS_PROXY HTTP_PROXY all_proxy https_proxy http_proxy
OUTDIR="$(dirname "$PDF")/babeldoc-output-$(basename "$PDF" .pdf)"
mkdir -p "$OUTDIR"

pdf2zh_next "$PDF" \
  --lang-in en --lang-out zh-CN \
  --openai \
  --openai-model "DeepSeek-V4.1-Flash-1017" \
  --openai-base-url "https://llmapi.pcl.ac.cn/v1" \
  --openai-api-key "$PCL_YRZ_API_KEY" \
  --openai-enable-json-mode \
  --qps 8 \
  --output "$OUTDIR" \
  $PAGES_ARG \
  2>&1 | tee "$OUTDIR/translate.log"
```

- Use `--pages "1-N"` only if user wants to skip references
- Use `--ignore-cache` only if user asks to re-translate
- Default `--qps 8` for speed (DeepSeek-Flash handles it fine)
- For incremental translation (e.g. first did p1-10, now want full), omit `--ignore-cache` to reuse cached pages

### Step 3b: Scanned PDF lane（Unlimited-OCR-2，无文本层时使用）

> 扫描件无文本层，pdf2zh 不适用。走 OCR → markdown → 翻译，**产出双语 markdown（非双栏 PDF）**。born-digital PDF 一律走 Step 3，不要用本 lane。

环境（H200，已部署）：`~/unlimited-ocr2/`（venv `env/`，transformers **必须 4.52.1**，权重 `model/`，来源 ModelScope `PaddlePaddle/Unlimited-OCR-2`）。

```bash
O2=~/unlimited-ocr2
PDF="$PDF" bash -s <<'EOF'
set -e
O2=~/unlimited-ocr2
# 1. 栅格化（150DPI，去文本层差异）—— 翻页范围同 Step 1 的 $PAGES_ARG，默认前 10 页
$O2/env/bin/python $O2/rasterize.py "$PDF" "$O2/scan_$(basename "$PDF" .pdf)" 1 10
# 2. OCR 多页 one-shot（跨页段落自动接续；~43s/页 on H200）
cd $O2 && env/bin/python run_ocr.py multi scan_*/page_*.png
# 3. 双语 markdown（每行 <BLOCK>…<FORK>原文，下一行 > 中文译文）
unset ALL_PROXY HTTPS_PROXY HTTP_PROXY all_proxy https_proxy http_proxy
export PCL_YRZ_API_KEY=$(grep -oP '(?<=^export PCL_YRZ_API_KEY=")[^"]+' ~/.bashrc)
env/bin/python $O2/translate_md.py $O2/ocr_out/multi_result.md "$(dirname "$PDF")/ocr2-bilingual.md"
echo "输出: $(dirname "$PDF")/ocr2-bilingual.md"
EOF
```

注意：
- 长文档可一次传几十页（SR-SWA 支持百页级 one-shot，跨页表格不断裂）；密集页 token 上限约 800/页，按需分批
- 翻译 key 是 `$PCL_YRZ_API_KEY`（bashrc），不要用旧名 `XGR_ALL_API_KEY` / `PCL_API_KEY`
- 输出含 `<BLOCK>类型[bbox]<FORK>` 元数据，可按 bbox 回 PDF 裁图

### Step 4: Verify Quality

```bash
~/.local/share/uv/tools/babeldoc/bin/python -c "
import pymupdf, re, os
mono=[f for f in os.listdir('$OUTDIR') if f.endswith('.mono.pdf')][0]
d=pymupdf.open(os.path.join('$OUTDIR',mono))
total_cjk=0; body_untrans=0
for page in d:
    txt=page.get_text()
    total_cjk+=len(re.findall(r'[\u4e00-\u9fff]',txt))
    for run in re.findall(r'(?:[A-Za-z][A-Za-z ,\.\-:/\(\)]{60,})',txt):
        if re.search(r'[\u4e00-\u9fff]',run): continue
        low=run.lower()
        if re.search(r'\bet al\b|\bproc\.|\bvol\.|\"[^\"]+\"|,\s*\d{4}\b', low): continue
        if re.search(r'\b(the|is|are|we|this|that|with|for)\b', low): body_untrans+=1
print(f'中文={total_cjk}  正文未翻={body_untrans}')
print('✅ 翻译完整' if body_untrans==0 else f'⚠️ {body_untrans} 段未翻')
"
```

### Step 5: Report Results

Report to user:
- Total time consumed
- Pages translated
- Quality check result (中文字符数 / 未翻段数)
- Output file paths:
  - `*.zh-CN.dual.pdf` — bilingual dual-column (primary deliverable)
  - `*.zh-CN.mono.pdf` — Chinese-only version

### Step 6: Figure Extraction (when user asks for notes/笔记/图片)

If user says "提取图片", "论文笔记", "写笔记", "整理归档", or wants illustrated notes:

> **⚠️ MinerU v4 CLI 已重构（2026-10 实测）**：旧版 `mineru -p PDF -o DIR -b hybrid-engine` 已废弃，必须用 `mineru parse` 子命令。先 `mineru server start`，否则报 "本地 mineru 服务未运行"。`-o` 指向目录会报 `Is a directory` 错误（仅用于 markdown 导出且需文件名结尾）。

**Option A: MinerU v4 flash 档位（推荐 — 本地可用，版面分析精确）**

```bash
unset ALL_PROXY HTTPS_PROXY HTTP_PROXY all_proxy https_proxy http_proxy
export MINERU_MODEL_SOURCE=modelscope
MINERU=~/.mineru/bin/mineru

# 1. 确保 server 运行（首次或重启后）
$MINERU server start 2>/dev/null || true

# 2. 解析（flash 档位本地即可；standard 需下载模型见下文）
#    -o 只接受文件路径用于 markdown 导出，不能是目录
$MINERU parse "$PDF" -p "1-N" --tier flash --force --verbose 2>&1 | tail -10
# 状态查看：$MINERU list parses  （找状态为 done 的最新任务）
# 文档ID查看：$MINERU list docs

# 3. 导出解析的 markdown（可选，用于笔记参考）
DOC_ID=$($MINERU list docs | grep -oP '│ \K[a-f0-9]{6}' | head -1)
$MINERU read "doc:$DOC_ID/tier:flash" --limit 100000 -o "$(dirname "$PDF")/mineru-parse.md"

# 4. 从版面分析 JSON 提取精确图块（MinerU 不直接输出图片文件）
#    JSON 位于 ~/.mineru/doclib/parsed/ab/<sha256前2位>/<完整sha256>/flash/<pages>_<ts>.json
#    block.type 为 image/table/figure/chart 的块含归一化 bbox [x0,y0,x1,y1] (0-1)
~/.local/share/uv/tools/babeldoc/bin/python - "$PDF" "$(dirname "$PDF")/mineru-figures" <<'PYEOF'
import pymupdf, json, os, glob, sys
pdf_path, out_dir = sys.argv[1], sys.argv[2]
os.makedirs(out_dir, exist_ok=True)
# 找最新 flash JSON
import hashlib
sha = hashlib.sha256(open(pdf_path,'rb').read()).hexdigest()
base = os.path.expanduser(f"~/.mineru/doclib/parsed/ab/{sha[:2]}/{sha}/flash/")
jsons = sorted(glob.glob(base + "*.json"), key=os.path.getmtime)
if not jsons: print("ERROR: no MinerU JSON found"); sys.exit(1)
data = json.load(open(jsons[-1]))
doc = pymupdf.open(pdf_path)
extracted = []
for pi, page in enumerate(data['pages']):
    for bi, block in enumerate(page.get('blocks', [])):
        bt = block.get('type', '')
        if bt not in ('image', 'figure', 'table', 'chart'): continue
        bbox = block.get('bbox')
        if not bbox or len(bbox) != 4: continue
        rect = doc[pi].rect
        clip = pymupdf.Rect(bbox[0]*rect.width, bbox[1]*rect.height, bbox[2]*rect.width, bbox[3]*rect.height)
        pix = doc[pi].get_pixmap(matrix=pymupdf.Matrix(3, 3), clip=clip)  # 216 DPI
        fname = f"fig_p{pi+1:02d}_{bt}_{bi}.png"
        pix.save(os.path.join(out_dir, fname))
        extracted.append({'file': fname, 'page': pi+1, 'type': bt, 'bbox': bbox, 'px': [pix.width, pix.height]})
        pix = None
doc.close()
json.dump(extracted, open(os.path.join(out_dir, 'figures_meta.json'), 'w'), ensure_ascii=False, indent=2)
print(f"Extracted {len(extracted)} figure/table regions")
for e in extracted: print(f"  {e['file']}: p{e['page']} {e['type']} {e['px'][0]}x{e['px'][1]}")
PYEOF
```

MinerU flash 优势（vs PyMuPDF 整页渲染）：
- 精确 bbox 裁剪图/表区域（不是整页截图，无空白边距）
- 识别 block 类型（image/table/figure/chart/equation/code）
- 正确处理双栏阅读顺序
- **局限**：flash 是纯文本解析模式，伪代码块（如 Algorithm 伪代码）可能不被识别为 image 块，需 PyMuPDF 整页渲染补充

**MinerU standard 档位（更强版面分析，需下载模型）：**

```bash
# standard 档位需要下载模型（几个 GB）
~/.mineru/bin/mineru-kit models download --tier standard
# 启用本地 standard 解析
~/.mineru/bin/mineru config set parse_server.local.mode managed
~/.mineru/bin/mineru server restart
# 之后用 --tier standard 替代 --tier flash
```

**Option B: PyMuPDF fallback（快速，无需模型，但只有整页渲染 + 嵌入光栅图）**

```bash
~/.local/share/uv/tools/babeldoc/bin/python - "$PDF" "$IMGDIR" <<'PYEOF'
import pymupdf, os, json, sys
pdf, imgdir = sys.argv[1], sys.argv[2]
doc = pymupdf.open(pdf)
os.makedirs(imgdir, exist_ok=True)
img_info = []
for page_num in range(len(doc)):
    page = doc[page_num]
    # Extract embedded images (raster only)
    for img_idx, img in enumerate(page.get_images(full=True)):
        xref = img[0]
        pix = pymupdf.Pixmap(doc, xref)
        if pix.n - pix.alpha > 3: pix = pymupdf.Pixmap(pymupdf.csRGB, pix)
        if pix.width > 300 and pix.height > 200:
            fname = f"p{page_num+1:02d}_img{img_idx+1}.png"
            pix.save(os.path.join(imgdir, fname))
            img_info.append({"file": fname, "page": page_num+1, "w": pix.width, "h": pix.height})
        pix = None
    # Also render full page (captures vector figures)
    mat = pymupdf.Matrix(3, 3)  # 216 DPI
    pix = page.get_pixmap(matrix=mat)
    pix.save(os.path.join(imgdir, f"page_{page_num+1:02d}_full.png"))
json.dump(img_info, open(os.path.join(imgdir, "images_meta.json"), "w"), ensure_ascii=False, indent=2)
print(f"Extracted {len(img_info)} embedded images + {len(doc)} full-page renders")
PYEOF
```

**Step 6b: Generate notes skeleton with embedded figures**

Use `~/Paper/paper-notes.sh --notes` or manually create a Markdown file with `![](mineru-figures/xxx.png)` references at relevant sections. When writing notes, embed the extracted figures alongside the corresponding paper sections (e.g., Figure 2 framework diagram in the "Method Overview" section).

## Performance Reference

| Pages | Time | Notes |
|-------|------|-------|
| 10 pp | ~8 min | Body only (no references) |
| 31 pp | ~22 min | Full paper with references |

### Step 7: Sync to GitHub（翻译或笔记完成后必须执行）

> **不管是翻译还是创作论文笔记，完成后都把整个论文文件夹同步到用户的 GitHub 仓库**，方便用户定期在线查阅原始双语 PDF 和笔记。整个文件夹一起同步，这样浏览器里看 PDF 和看 Markdown 笔记都方便。

```bash
# 论文文件夹通常为 ~/Paper/<PAPER_DIR>/，内含原文 PDF、双语翻译、图片、笔记
PAPER_DIR="$(dirname "$PDF")"
REPO_ROOT="$HOME/Paper"  # GitHub 仓库根目录（按实际调整）
cd "$REPO_ROOT"

# 确认是 git 仓库
git rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR: $REPO_ROOT 不是 git 仓库，需先 git init 并添加 remote"; }

# 添加整个论文文件夹（含 PDF、翻译、图片、笔记）
git add "$PAPER_DIR/"
git commit -m "paper: 同步 $(basename "$PAPER_DIR") — 翻译 + 笔记 + 图片 ($(date +%Y-%m-%d))"
git push 2>&1 | tail -5
```

注意：
- 大 PDF 文件（>50MB）确认 `.gitattributes` 有 `*.pdf filter=lfs` 或仓库允许大文件；否则用 Git LFS
- 若仓库尚未初始化，先 `git init && git remote add origin <URL>` 并告知用户仓库地址
- 同步完成后告知用户 GitHub 上的访问路径

## Common Issues

| Issue | Fix |
|-------|-----|
| `bitstring BitStream ImportError` | `VIRTUAL_ENV=~/.local/share/uv/tools/pdf2zh-next uv pip install 'bitstring<5'` |
| Connection timeout to PCL | Ensure proxy env vars are unset (PCL is domestic) |
| `OpenAI API key is required` | Pass `--openai-api-key "$PCL_YRZ_API_KEY"` explicitly |
| Slow (15s/段) | Wrong model — must use `DeepSeek-V4.1-Flash-1017`, NOT `GLM-5.2` (has forced reasoning) |
| JSON parse errors | Ensure `--openai-enable-json-mode` is set |
| Stuck at 10/13 for hours | Using raw `babeldoc` CLI instead of `pdf2zh_next` — switch to pdf2zh_next |
| MinerU `No such option: -p` | MinerU v4 CLI 已重构，用 `mineru parse "$PDF" -p "1-N"` 子命令，不是 `mineru -p "$PDF"` |
| MinerU `本地 mineru 服务未运行` | 先 `mineru server start` |
| MinerU `Local parse-server is disabled` | flash 档位本地可用；standard 需 `mineru-kit models download --tier standard` + `mineru config set parse_server.local.mode managed` + `mineru server restart` |
| MinerU `Is a directory` | `-o` 只接受文件路径（需文件名结尾），不能是目录；markdown 导出用 `-o file.md` |
| MinerU 解析结果找不到 | 结果存在 `~/.mineru/doclib/parsed/`，用 `mineru list parses` / `mineru list docs` 查看，`mineru read "doc:ID/tier:flash"` 读取 |
| OCR2 报 transformers 不兼容 | `~/unlimited-ocr2/env` 里 transformers 必须是 4.52.1（5.x 与 custom code 冲突），勿升级 |
| OCR2 输出为空或鬼打墙重复 | 正常现象需防：`run_ocr.py` 已设 per-page 上限；单页 gundam 模式（`single`）可作对照 |

## Do NOT

- Do NOT use raw `babeldoc` CLI (tenacity retry gets stuck on failed paragraphs)
- Do NOT use `GLM-5.2` (forced reasoning, 5x slower, `thinking:disabled` ignored by PCL gateway)
- Do NOT use `DeepSeek-V4-Pro` (unstable JSON on long text, also gets stuck)
- Do NOT set proxy env vars (`llmapi.pcl.ac.cn` is domestic; proxy causes timeout)
- Do NOT manually patch translations with pymupdf — fix the tool config instead
