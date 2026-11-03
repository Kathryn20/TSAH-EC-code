# Select one nearest historical score per reference within the caliper.
# Repeated matches are kept for audit; the EC pool uses each historical row once.
.matching_ec_indices <- function(reference, historical, ids, radius, stage = "matching") {
  if (!is.numeric(reference) || !is.null(dim(reference)) || !length(reference) ||
      !is.numeric(historical) || !is.null(dim(historical)) ||
      any(!is.finite(c(reference, historical))) ||
      !is.numeric(radius) || length(radius) != 1L || !is.finite(radius) || radius < 0) {
    stop_prototype_numerical(stage, "unavailable_matching_screening")
  }
  if (!is.character(ids) || !is.null(dim(ids)) || length(ids) != length(historical) ||
      anyNA(ids) || any(!nzchar(ids)) || anyDuplicated(ids)) {
    stop("Matching requires one unique nonempty ID per historical score.", call. = FALSE)
  }

  matched <- rep(NA_integer_, length(reference))
  if (length(historical)) {
    id_order <- order(ids, method = "radix")
    ordered_scores <- historical[id_order]
    matched <- vapply(reference, function(score) {
      distances <- abs(score - ordered_scores)
      closest <- which.min(distances)
      if (distances[closest] <= radius) id_order[closest] else NA_integer_
    }, integer(1), USE.NAMES = FALSE)
  }
  list(index = sort(unique(matched[!is.na(matched)])),
       matches = data.frame(reference_index = seq_along(reference),
         reference_score = unname(reference), historical_id = unname(ids[matched]),
         distance = unname(abs(reference - historical[matched])),
         stringsAsFactors = FALSE))
}
