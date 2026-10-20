# make_figs.R -- the figures of the paper for ONE run (one GPU), from the tidy CSVs of analysis/tidy.py.
# Usage: Rscript analysis/make_figs.R <tidy_dir> <fig_dir> <run_id>
# Same conventions as the paper: Okabe-Ito palette, legend on top, gains on a log axis, medians of REPS repetitions.
suppressMessages({library(ggplot2); library(dplyr); library(tidyr); library(readr); library(scales)})
args <- commandArgs(trailingOnly = TRUE); D <- args[1]; FIG <- args[2]; RUN <- args[3]; dir.create(FIG, showWarnings = FALSE, recursive = TRUE)
OI <- c(orange = "#E69F00", sky = "#56B4E9", green = "#009E73", blue = "#0072B2", verm = "#D55E00", purple = "#CC79A7", grey = "#999999")
theme_paper <- function(base_size = 7) theme_bw(base_size = base_size) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        panel.grid.major.y = element_line(color = "#DDDDDD", linewidth = 0.3, linetype = "dashed"),
        legend.position = "top", legend.title = element_blank(), legend.key.size = unit(0.35, "cm"), legend.margin = margin(0, 0, 0, 0),
        axis.text = element_text(color = "black"), plot.background = element_rect(fill = "white", colour = NA))
save_fig <- function(p, name, w, h) { ggsave(file.path(FIG, paste0(name, ".pdf")), p, width = w, height = h); ggsave(file.path(FIG, paste0(name, ".png")), p, width = w, height = h, dpi = 200, bg = "white"); cat("  wrote", name, "\n") }
fx <- function(g) ifelse(g >= 10, sprintf("%.0f×", g), sprintf("%.1f×", g))
rd <- function(n) { p <- file.path(D, n); if (file.exists(p)) read_csv(p, show_col_types = FALSE) else NULL }

# ---- Fig. 1: hash table sweep (gain over the 16384-entry table), one line per chunk size
hs <- rd("htsweep.csv")
if (!is.null(hs) && nrow(hs) > 0) {
  hs <- hs %>% group_by(chunk) %>% mutate(gain = comp / comp[ht == max(ht)], kb = ht * 2 / 1024, chunk_lab = paste0(chunk / 1024, " KiB chunks")) %>% ungroup()
  p <- ggplot(hs, aes(kb, gain, colour = chunk_lab)) + geom_line(linewidth = 0.6) + geom_point(size = 1.4) +
    geom_vline(xintercept = 16, linetype = "dashed", colour = "grey55", linewidth = 0.35) +
    scale_x_continuous(trans = scales::compose_trans("log10", "reverse"), breaks = sort(unique(hs$kb)), labels = function(x) ifelse(x >= 1, sprintf("%g", x), sprintf("%.3g", x))) +
    scale_colour_manual(values = c(OI[["blue"]], OI[["verm"]])) +
    labs(x = "hash table per wavefront (KiB)", y = "gain over the default table size", title = RUN) + theme_paper()
  save_fig(p, "fig1_hashtable", 3.5, 2.2)
}
# ---- Figs. 2 and 3: lineage tracks (one bar: each segment is one version applied to the previous one)
ln <- rd("lineage.csv")
track <- function(kernel, name, xbreaks) {
  d <- ln %>% filter(kernel == !!kernel)
  if (nrow(d) == 0) return(invisible(NULL))
  d <- d %>% mutate(from = lag(gain), to = gain, piece = ifelse(grepl("^[SC][1-9]$", step), step, "other changes"), y = 1) %>% filter(!is.na(from))
  d$piece <- factor(d$piece, levels = c(unique(d$piece[d$piece != "other changes"]), "other changes"))
  named <- setdiff(levels(d$piece), "other changes"); cols <- c(setNames(c(OI[["orange"]], OI[["sky"]], OI[["green"]], OI[["blue"]], OI[["purple"]])[seq_along(named)], named), "other changes" = "#BDBDBD")
  p <- ggplot() + geom_segment(data = d %>% filter(to >= from), aes(x = from, xend = to, y = y, yend = y, colour = piece), linewidth = 6, lineend = "butt") +
    geom_segment(data = d %>% filter(to < from, from / to > 1.02), aes(x = from, xend = to, y = y - 0.25, yend = y - 0.25, colour = piece), linewidth = 0.6, arrow = arrow(length = unit(0.08, "cm"), type = "closed"), show.legend = FALSE) +
    geom_point(aes(x = 1, y = 1), shape = 21, fill = "white", colour = "grey30", size = 2) +
    geom_text(aes(x = max(d$to), y = 1, label = fx(max(d$to))), hjust = -0.3, size = 2.8, fontface = "bold") +
    scale_x_log10(breaks = xbreaks, labels = paste0(xbreaks, "×"), limits = c(min(0.95, min(d$to)), max(d$to) * 1.6), oob = scales::oob_keep) +
    scale_y_continuous(limits = c(0.5, 1.5), breaks = NULL) + scale_colour_manual(values = cols) +
    labs(x = paste(name, "compression gain over the baseline (log)"), y = NULL, title = RUN) + theme_paper() +
    theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(color = "#DDDDDD", linewidth = 0.3, linetype = "dashed")) +
    guides(colour = guide_legend(nrow = 2, byrow = TRUE, override.aes = list(linewidth = 3)))
  p
}
if (!is.null(ln)) { p <- track("lz4", "LZ4", c(1, 2, 5, 10, 20, 50)); if (!is.null(p)) save_fig(p, "fig2_lz4_versions", 3.5, 1.7)
                    p <- track("cascaded", "Cascaded", c(1, 1.5, 2, 3, 4, 6)); if (!is.null(p)) save_fig(p, "fig3_cascaded_versions", 3.5, 1.7) }
# ---- Fig. 4: baseline vs optimized on the fields, LZ4 and Cascaded
fl <- rd("fields.csv")
if (!is.null(fl) && nrow(fl) > 0) {
  b <- fl %>% filter(codec %in% c("lz4", "cascaded")) %>% mutate(codec = factor(c(lz4 = "LZ4", cascaded = "Cascaded")[codec], levels = c("LZ4", "Cascaded")), version = factor(version, levels = c("baseline", "optimized")))
  g <- b %>% select(codec, dataset, version, comp) %>% pivot_wider(names_from = version, values_from = comp) %>% filter(!is.na(baseline), !is.na(optimized)) %>% mutate(gain = optimized / baseline, y = optimized * 2)
  p <- ggplot(b, aes(dataset, comp, fill = version)) + geom_col(position = position_dodge(0.75), width = 0.7) +
    geom_text(aes(label = ifelse(comp >= 10, sprintf("%.0f", comp), sprintf("%.1f", comp)), group = version), position = position_dodge(0.75), vjust = -0.3, size = 2) +
    geom_text(data = g, aes(x = dataset, y = y, label = fx(gain)), inherit.aes = FALSE, size = 2.2, fontface = "bold") +
    facet_wrap(~codec, scales = "free_y") + scale_fill_manual(values = c(baseline = "#34495E", optimized = "#1ABC9C")) +
    scale_y_log10(expand = expansion(mult = c(0, 0.3))) + labs(x = NULL, y = "compression (GB/s, log)", title = RUN) + theme_paper() + theme(axis.text.x = element_text(angle = 30, hjust = 1))
  save_fig(p, "fig4_fields", 7, 2.8)
}
cat("done\n")
