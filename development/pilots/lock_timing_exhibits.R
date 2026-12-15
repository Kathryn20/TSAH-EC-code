# Generic plotting and tabular output for the paired pilot.
# Called by report_lock_timing.R. No system fonts or graphics packages needed.
lt_figure <- function(a, path) {
  pdf(path, width = 7.3, height = 3.45, family = "Helvetica", pointsize = 10,
      useDingbats = FALSE, title = "TSAH-EC | Consequences of the external-control lock")
  on.exit(dev.off())
  par(mfrow = c(1, 2), mar = c(3.3, 3.5, 2.1, 1), oma = c(.3, 0, 2.1, .1),
      mgp = c(2.2, .6, 0), tcl = -.23, family = "Helvetica")
  colors <- c("#5A6679", "#148276", "#225DA8", "#BA4F1B")
  symbols <- c(1, 17, 16, 15)
  types <- c(3, 2, 1, 4)
  shifts <- c(0, .4, 1, 2)
  for (j in 1:2) {
    key <- c("P_I_below_M", "P_CC_gt_E")[j]
    ticks <- if (j == 1L) pretty(c(0, max(25, 100 * max(a[[key]]))), 5) else seq(0, 100, 20)
    plot(0, 0, type = "n", xlim = c(.26, .74), ylim = c(-.035, 1.04) * max(ticks),
      bty = "n", axes = FALSE, xaxs = "i", yaxs = "i", xlab = "", ylab = "")
    abline(h = ticks, col = "#D6DDE2", lwd = .8)
    axis(1, at = c(.3,.5,.7), labels = c("30%", "50%", "70%"),
         col = NA, col.axis = "#38495D", cex.axis = .94)
    axis(2, at = ticks, labels = paste0(ticks, "%"), las = 1, col = NA,
         col.axis = "#38495D", cex.axis = .94)
    mtext(c("A    Final proxy below target", "B    CC majority after lock")[j], side = 3,
          adj = 0, line = .6, font = 2, cex = .98, col = "#142F47")
    mtext("Lock threshold in each arm", 1, line = 2, cex = .91, col = "#38495D")
    for (q in 4:1) {
      w <- a[a$shift_SD == shifts[q], ]
      w <- w[order(w$kappa), ]
      lines(w$kappa, 100 * w[[key]], col = colors[q], lwd = 1.9, lty = types[q])
      points(w$kappa, 100 * w[[key]], col = colors[q], pch = symbols[q], cex = 1.03)
    }
  }
  par(fig = c(0, 1, 0, 1), new = TRUE, mar = rep(0, 4), oma = rep(0, 4))
  plot.new()
  legend("top", legend = c("No shift", "0.4 SD", "1 SD", "2 SD"), col = colors,
         lty = types, lwd = 1.8, pch = symbols, horiz = TRUE, bty = "n",
         cex = .96, text.col = "#26394D", x.intersp = .65)
}

# Table only: no surrounding float or document-specific labels. Requires booktabs.
lt_table <- function(a, path) {
  stopifnot(nrow(a) == 12L, all(a$n_with_remaining > 0L))
  a <- a[order(a$shift_SD, a$kappa), ]
  lines <- c(
    "\\begin{tabular*}{\\linewidth}{@{\\extracolsep{\\fill}}lrrrrrrr@{}}",
    "\\toprule",
    "Shift & $\\kappa$ & Final CCs & $\\bar f_C$ & $f_C>1/2$ & $f_C>2/3$ & $I_X<M$ & Mean gap \\\\",
    "(SD) & & (mean) & (\\%) & (\\%) & (\\%) & (\\%) & (units)\\\\",
    "\\midrule")
  for (i in seq_len(nrow(a))) {
    v <- a[i, ]
    if (v$kappa == .3 && i > 1L) lines <- c(lines, "\\addlinespace[.32em]")
    lines <- c(lines, sprintf("%s & %.2f & %.1f & %.1f & %.2f & %.2f & %.2f & %.3f \\\\",
      if (v$kappa == .3) as.character(v$shift_SD) else "", v$kappa, v$final_CC,
      100 * v$post_CC_fraction, 100 * v$P_CC_gt_E, 100 * v$P_CC_gt_2E,
      100 * v$P_I_below_M, v$mean_shortfall))
  }
  writeLines(c(lines, "\\bottomrule", "\\end{tabular*}"), path)
}
