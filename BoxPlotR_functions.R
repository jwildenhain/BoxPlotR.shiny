# Specifies the arrangement of data points (normal or jittered).
# point_type: 0 = normal, 2 = jittered
# point_transparency: 0 = fully opaque, 99 = 99% transparent (matches ggplot2 and beeswarm).
jittered_points <- function(data_matrix, my_horizontal = FALSE, point_type,
                            point_colors, point_transparency, point_size) {
  n_cols <- ncol(data_matrix)
  if (is.null(point_colors) || length(point_colors) == 0) {
    point_colors <- "black"
  }
  point_colors <- rep(point_colors, length.out = n_cols)
  opacity <- max(0, min(1, 1 - (as.numeric(point_transparency) / 100)))
  alpha_val <- 255 * opacity

  for (i in seq_len(n_cols)) {
    col_rgb <- rgb(
      t(col2rgb(point_colors[i])),
      maxColorValue = 255,
      alpha = alpha_val
    )
    pos <- rep(i, nrow(data_matrix))
    if (point_type != 0) {
      pos <- jitter(pos, amount = 0.25)
    }
    if (my_horizontal) {
      points(
        data_matrix[, i],
        pos,
        col = col_rgb,
        pch = 16,
        cex = point_size
      )
    } else {
      points(
        pos,
        data_matrix[, i],
        col = col_rgb,
        pch = 16,
        cex = point_size
      )
    }
  }
}
