# Render selected figures into a chosen folder, for iterating on design:
#   Rscript paper/assets/figs/run_one.R <out_dir> fig02_area [fig03_dag ...]
args <- commandArgs(TRUE)
OUT_OVERRIDE <- args[1]
ONLY <- args[-1]
source("paper/assets/figures.R")
