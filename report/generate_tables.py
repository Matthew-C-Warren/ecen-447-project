#!/usr/bin/env python3
"""Regenerate the per-metric LaTeX result tables in report/tables/ directly
from images/figures/wiener_benchmark_results.csv. Run this (from the repo
root) any time the benchmark CSV changes, then rebuild the report:

    python3 report/generate_tables.py
    nix develop --command just build
"""

import csv
import math
import os

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSV_PATH = os.path.join(REPO_ROOT, "images", "figures", "wiener_benchmark_results.csv")
OUT_DIR = os.path.join(REPO_ROOT, "report", "tables")

IMAGES = ["cameraman", "crowd", "original_pattern"]
NOISES = ["gaussian", "rayleigh", "exponential", "uniform"]
SNRS = [5, 10, 20]

# (Method value in CSV, column header, DaubechiesOrder or None)
METHOD_COLS = [
    ("classical", "classical", None),
    ("fourier", "fourier", None),
    ("haar", "haar", None),
    ("daubechies", "db2", 2),
    ("daubechies", "db4", 4),
    ("daubechies", "db8", 8),
    ("meyer", "meyer", None),
    ("shearlet", "shearlet", None),
]

# metric_key -> (extractor(row) -> float, format string, table title fragment, caption unit)
METRICS = [
    ("psnr", lambda r: float(r["PSNR_dB"]), "{:.2f}", "PSNR (dB)"),
    ("ssim", lambda r: float(r["SSIM"]), "{:.3f}", "SSIM"),
    ("rmse", lambda r: math.sqrt(float(r["OutputMSE"])), "{:.4f}", "RMSE"),
    ("snr_improvement", lambda r: float(r["SNR_Improvement_dB"]), "{:.2f}", "SNR Improvement (dB)"),
]


def load_rows():
    with open(CSV_PATH, newline="") as f:
        return list(csv.DictReader(f))


def find_row(rows, image, noise, snr, method, order):
    for r in rows:
        if (
            r["ImageName"] == image
            and r["NoiseType"] == noise
            and int(float(r["TargetSNR_dB"])) == snr
            and r["Method"] == method
            and (order is None or r["DaubechiesOrder"] == str(order))
        ):
            return r
    return None


def escape(s):
    return s.replace("_", r"\_")


def build_table(rows, image, extractor, fmt, table_num, title_fragment):
    lines = []
    lines.append(r"\begin{table}[H]")
    lines.append(r"\centering")
    lines.append(r"\footnotesize")
    lines.append(r"\setlength{\tabcolsep}{4pt}")
    lines.append(r"\begin{tabular}{ll" + "r" * len(METHOD_COLS) + "}")
    lines.append(r"\hline")
    header = ["Noise", "SNR (dB)"] + [label for _, label, _ in METHOD_COLS]
    lines.append(" & ".join(header) + r" \\")
    lines.append(r"\hline")
    for noise in NOISES:
        for snr in SNRS:
            vals = []
            for method, _, order in METHOD_COLS:
                row = find_row(rows, image, noise, snr, method, order)
                vals.append(fmt.format(extractor(row)) if row is not None else "--")
            lines.append(f"{noise.capitalize()} & {snr} & " + " & ".join(vals) + r" \\")
    lines.append(r"\hline")
    lines.append(r"\end{tabular}")
    lines.append(
        r"\caption*{Table %d: \texttt{%s} -- %s by noise type, SNR, and filter method.}"
        % (table_num, escape(image), title_fragment)
    )
    lines.append(r"\end{table}")
    return "\n".join(lines)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    rows = load_rows()
    table_num = 1
    for metric_key, extractor, fmt, title_fragment in METRICS:
        blocks = []
        for image in IMAGES:
            blocks.append(build_table(rows, image, extractor, fmt, table_num, title_fragment))
            table_num += 1
        out_path = os.path.join(OUT_DIR, f"{metric_key}_tables.tex")
        with open(out_path, "w") as f:
            f.write("\n\n".join(blocks) + "\n")
        print(f"wrote {out_path}")


if __name__ == "__main__":
    main()
