# doc-extract-backend-libreoffice

Convert-then-delegate backend for [`doc-extract-protocol`](https://github.com/egao1980/doc-extract-protocol). Legacy office documents (`doc` / `odt` / `rtf` / …) run through headless LibreOffice (`soffice --convert-to`) inside an [A9 `compute-protocol`](https://github.com/egao1980/compute-protocol) sandbox, then the converted `pdf` or `html` is handed to `find-extractor` (or a supplied delegate).

There is **no FFI into LibreOffice**. Isolation is process-only. Production should inject `compute-backend-podman` (not a default dependency — CI uses a mock compute backend).

```lisp
(asdf:load-system "doc-extract-backend-libreoffice")

(let* ((delegate (make-instance 'doc-extract-protocol:default-doc-extract-backend))
       (b (stack-doc-extract-lo:make-libreoffice-backend
           :compute-backend (stack-compute:make-native-process-backend)
           :delegate delegate)))
  (stack-doc-extract:extract-document b #p"/tmp/memo.rtf" :format :rtf))
```

Primary GF: `extract-document` → `extracted-document`. Also `extract-sections`, `extract-text`, `extract-metadata`.

## Sandbox spec

Each `extract-*` builds a `compute-protocol:sandbox-spec`:

| Field | Value |
|-------|--------|
| `runtime` | image with `soffice` (`docker.io/linuxserver/libreoffice:latest`, overridable) |
| `command` | `soffice --headless --convert-to pdf\|html --outdir <tmp> <input>` |
| `mounts` | input directory + tmp out-dir (podman backend treats mounts as RO) |
| `network` | `:none` |
| `wall-clock` | 120 seconds |

`--convert-to html` is used for text-first formats (`rtf`, `txt`, `csv`, `html`, `fodt`, …). Everything else becomes `pdf`.

## Registry priorities

`register-extractor` higher number wins. This backend self-registers at **20**, below the planned C3c HTTP backends:

| Backend | Priority |
|---------|----------|
| `doc-extract-backend-docling` | **50** (`+docling-priority+`) |
| `doc-extract-backend-unstructured` | **40** (`+unstructured-priority+`) |
| **this backend** | **20** (`+libreoffice-priority+`) |
| colocated HTML / DOCX-zip (`doc-extract-protocol`) | **10** |

Profile factories override these with `register-extractor :priority` — no second mechanism.

Formats registered: `doc` `docx` `odt` `rtf` `ppt` `pptx` `odp` `xls` `xlsx` `ods` and StarOffice / template cousins (`sxw`, `dotx`, …). See `+office-formats+`.

## Conditions

`conversion-failed` (`doc-extract-error`) carries `:stderr` (and `:source`). Restart **`use-alternate-backend`** runs the original source on a supplied extractor (skip conversion).

## Mock soffice (default CI)

Default `asdf:test-system` never needs podman or a real LibreOffice.

1. `tests/fixtures/soffice` is a POSIX stub (Windows: `soffice.cmd` via `cmd /c`) that parses `--convert-to` / `--outdir` / input and writes a tiny `DIR/<basename>.<ext>` file. A shebang script is not a Win32 image — CreateProcess cannot run it.
2. Tests inject A9 `native-process-backend` (trusted) with `:soffice` bound to that stub argv, **or** a fake `compute-backend` (`recording-compute` / `failing-compute`).
3. A `mock-extractor` returns a canned `extracted-document` / section list so the convert-then-delegate path is asserted without pdfium or HTML backends.

Live convert is skipped unless `COMPUTE_BACKEND`, `COMPUTE_IMAGE`, `COMPUTE_PODMAN`, or `DOC_EXTRACT_LIBREOFFICE_LIVE` is set **and** a host `soffice` / `libreoffice` exists. Podman is not pulled into default CI.

## License

MIT — see [LICENSE](LICENSE).
