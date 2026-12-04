report_tex := "report/report.tex"
build_dir := "report/build"

# Compile the report to PDF (alias: `just b`)
build:
    mkdir -p {{build_dir}}
    latexmk -pdf -interaction=nonstopmode -halt-on-error -output-directory={{build_dir}} {{report_tex}}
    cp {{build_dir}}/report.pdf report/report.pdf

alias b := build

# Remove all generated build artifacts
clean:
    latexmk -C -output-directory={{build_dir}} {{report_tex}}
    rm -f report/report.pdf

default: build
