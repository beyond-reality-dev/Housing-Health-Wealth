# =============================================================================
# 12_replicate_results.R
# Author: Scott Pawley
# -----------------------------------------------------------------------------
# Reproduces every table, figure and in-text number reported in the paper and
# writes them to output/replication/. README.md ("Reproducing the Paper") maps
# each paper item to its output file and row.
#
# Run from the repository root in a fresh R session:
#     Rscript --no-init-file scripts/12_replicate_results.R
# (see "Reproducing the Paper" in README.md for packages, keys and the data cache).
#
# Stages
#   1. Pipeline: scripts/01-10 are sourced in order, each in its own R process
#      (a clean environment), with scripts/ as the working directory as they
#      expect. Network reads are cached in data/raw/replication_cache/ so a rerun
#      does not depend on live downloads. 11_visualize_data.R is not run: no
#      reported number or figure depends on it (it draws the web maps).
#      Set HHW_SKIP_PIPELINE=1 to reuse an existing data/clean.
#   2. Analysis: the treatment, the HSI and its specification check without
#      foreclosure notices, the difference-in-differences estimates, the
#      validation statistics and the PCA loadings. Each section names the part
#      of the paper it reproduces.
#   3. Outputs: Table 2 (table2_validation.csv), Table 3 (table3_estimates.csv),
#      the Table A1 sources (table_a1_sources.csv), Figure 1 (figure1.pdf/.png,
#      figure1_data.csv) and every number cited in the text (in_text_numbers.csv).
# Scripts 01-10 are not modified. Every dCDH (DIDmultiplegtDYN) fit runs in its
# own R process, because polars does not release memory between fits.
# Randomness: only the bootstrap is random; the seed is 20261203 in every process.
# =============================================================================

args <- commandArgs(trailingOnly = TRUE)
self <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
root <- Sys.getenv("HHW_ROOT", normalizePath(file.path(dirname(self), "..")))
cache_dir <- Sys.getenv("HHW_CACHE_DIR", file.path(root, "data", "raw", "replication_cache"))
out_dir <- file.path(root, "output", "replication")
fit_dir <- file.path(out_dir, "fits")
rscript <- file.path(R.home("bin"), "Rscript")

# -----------------------------------------------------------------------------
# Network cache: wraps the functions that read from the web so each response is
# saved on first use and read from disk afterwards. Only calls whose first
# argument is a URL are cached for read_csv, st_read, fromJSON and
# download.file; Census and TIGER calls are always cached.
# -----------------------------------------------------------------------------
install_net_cache <- function(cache_dir) {
  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  is_url <- function(x) is.character(x) && length(x) == 1 && grepl("^https?://", x)
  replace_fun <- function(pkg, fun, new) {
    ns <- asNamespace(pkg)
    unlockBinding(fun, ns); assign(fun, new, envir = ns); lockBinding(fun, ns)
    pe <- paste0("package:", pkg)
    if (pe %in% search()) { e <- as.environment(pe); unlockBinding(fun, e); assign(fun, new, envir = e); lockBinding(fun, e) }
  }
  wrap <- function(pkg, fun, url_only) {
    if (!requireNamespace(pkg, quietly = TRUE)) return(invisible())
    orig <- get(fun, envir = asNamespace(pkg))
    new <- function(...) {
      a <- list(...)
      if (url_only && !(length(a) > 0 && is_url(a[[1]]))) return(orig(...))
      f <- file.path(cache_dir, paste0(pkg, "_", fun, "_", digest::digest(list(pkg, fun, a)), ".rds"))
      if (file.exists(f)) return(readRDS(f))
      message("[net] ", pkg, "::", fun, if (url_only) paste0(" ", a[[1]]) else "")
      res <- orig(...); saveRDS(res, f); res
    }
    replace_fun(pkg, fun, new)
  }
  wrap("tidycensus", "get_acs", FALSE); wrap("tidycensus", "get_decennial", FALSE)
  wrap("tigris", "tracts", FALSE)
  wrap("readr", "read_csv", TRUE); wrap("sf", "st_read", TRUE); wrap("jsonlite", "fromJSON", TRUE)
  wrap("httr", "GET", TRUE)
  orig_dl <- utils::download.file
  replace_fun("utils", "download.file", function(url, destfile, ...) {
    f <- file.path(cache_dir, paste0("download_", digest::digest(url), "_", basename(destfile)))
    if (!file.exists(f)) { message("[net] download ", url); orig_dl(url, f, mode = "wb", ...) }
    file.copy(f, destfile, overwrite = TRUE); invisible(0L)
  })
}

# =============================================================================
# Child mode 1: one pipeline script in a clean R process
# =============================================================================
if (length(args) == 2 && args[1] == "--pipeline") {
  install_net_cache(cache_dir)
  setwd(file.path(root, "scripts"))
  set.seed(20261203)
  source(args[2], local = new.env(parent = globalenv()), echo = FALSE)
  quit(save = "no", status = 0)
}

# =============================================================================
# Child mode 2: one dCDH fit in a clean R process
# =============================================================================
if (length(args) == 2 && args[1] == "--fit") {
  suppressPackageStartupMessages({ library(dplyr); library(tibble); library(stringr); library(DIDmultiplegtDYN); library(polars) })
  s <- readRDS(file.path(fit_dir, "specs.rds")) |> filter(id == args[2])
  df <- readRDS(s$panel)
  if (!is.na(s$filter_expr)) df <- df |> filter(eval(parse(text = s$filter_expr)))
  tr <- if (is.na(s$trends)) NULL else s$trends
  if (!is.null(tr)) df <- df |> filter(!is.na(.data[[tr]]))
  df <- df |> select(GEOID, year, treatment_dose, all_of(c(s$outcome, tr, if (s$cluster != "GEOID") s$cluster)))
  res <- tryCatch({
    m <- did_multiplegt_dyn(df = as.data.frame(df), outcome = s$outcome, group = "GEOID", time = "year",
                            treatment = "treatment_dose", effects = s$effects, placebo = s$placebo,
                            cluster = s$cluster, normalized = TRUE, controls = NULL,
                            only_never_switchers = TRUE, trends_nonparam = tr, graph_off = TRUE)
    g <- function(x) if (is.null(x)) NULL else as.data.frame(x) |> rownames_to_column("term") |>
      transmute(term = str_trim(term), estimate = Estimate, se = SE, n = N, switchers = Switchers)
    list(tidy = bind_rows(g(m$results$Effects), g(m$results$ATE), g(m$results$Placebos)),
         pje = m$results$p_jointeffects %||% NA_real_, pjp = m$results$p_jointplacebo %||% NA_real_,
         periods = m$results$delta_D_avg_total %||% NA_real_)
  }, error = function(e) list(error = conditionMessage(e)))
  saveRDS(res, file.path(fit_dir, paste0("fit_", s$id, ".rds")))
  quit(save = "no", status = 0)
}

# =============================================================================
# Orchestrator
# =============================================================================
stopifnot(file.exists(file.path(root, "scripts", "01_acs_pull.R")))
setwd(root)
dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
set.seed(20261203)
Sys.setenv(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep), HHW_ROOT = root, HHW_CACHE_DIR = cache_dir)
for (d in c("data/clean", "data/raw", out_dir)) dir.create(d, recursive = TRUE, showWarnings = FALSE)
# A child that exits abnormally (e.g. an out-of-memory crash in polars) is retried once;
# a second failure stops the run. Retrying does not change any input or setting.
run_child <- function(...) {
  for (attempt in 1:2) {
    st <- system2(rscript, c("--no-init-file", shQuote(self), ...))
    if (st == 0) return(invisible(TRUE))
    message("Child process exited with status ", st, " (attempt ", attempt, "): ", paste(..., collapse = " "))
  }
  stop("Child process failed: ", paste(..., collapse = " "))
}

# -----------------------------------------------------------------------------
# Stage 1. Pipeline 01-10
# -----------------------------------------------------------------------------
pipeline <- c("01_acs_pull.R", "02_noi_pull.R", "03_vacancy_pull.R", "04_subsidized_pull.R",
              "05_mobility_pull.R", "06_health_pull.R", "07_lending_pull.R", "08_property_pull.R",
              "09_merge_data.R", "10_calculate_index.R")
if (Sys.getenv("HHW_SKIP_PIPELINE") != "1") {
  for (f in pipeline) { message("== Pipeline: ", f); run_child("--pipeline", f) }
} else message("HHW_SKIP_PIPELINE=1: using existing data/clean")

suppressPackageStartupMessages({ library(tidyverse); library(readxl); library(sf); library(lubridate) })
install_net_cache(cache_dir)   # TIGER boundaries used below come from the same cache
R <- list()                    # reproduced values, keyed as in in_text_numbers.csv
rm_ <- function(m) { o <- rowMeans(m, na.rm = TRUE); o[is.nan(o)] <- NA_real_; o }
zst <- function(x) (x - mean(x, na.rm = TRUE)) / sd(x, na.rm = TRUE)
pan_file <- function(id) file.path(out_dir, paste0("panel_", id, ".rds"))

hsi <- read_csv("data/clean/hsi_data.csv", show_col_types = FALSE, col_types = cols(GEOID = "c"))
acs <- read_csv("data/clean/acs_data.csv", show_col_types = FALSE, col_types = cols(GEOID = "c"))

# -----------------------------------------------------------------------------
# Stage 2a. Treatment (Section 4.1): NHPD properties located in 2020 tracts.
# A property's start year is its earliest subsidy Start Date and its units are
# the largest Assisted Units count across its subsidies.
# -----------------------------------------------------------------------------
md_tracts <- tigris::tracts(state = "MD", year = 2020, cb = TRUE, progress_bar = FALSE) |> st_transform(crs = 4326)
nhpd_raw <- suppressWarnings(read_excel("data/raw/subsidized/nhpd_subsidies.xlsx")) |> filter(State == "MD")
nhpd_properties <- nhpd_raw |>
  group_by(`NHPD Property ID`) |>
  summarize(first_start_year = if (all(is.na(`Start Date`))) NA_real_ else year(min(`Start Date`, na.rm = TRUE)),
            units = if (all(is.na(`Assisted Units`))) NA_real_ else max(`Assisted Units`, na.rm = TRUE),
            Latitude = first(na.omit(Latitude)), Longitude = first(na.omit(Longitude)), .groups = "drop")
property_tract <- nhpd_properties |>
  filter(!is.na(Latitude), !is.na(Longitude)) |>
  st_as_sf(coords = c("Longitude", "Latitude"), crs = 4326) |>
  st_join(md_tracts |> select(GEOID), join = st_intersects) |>
  st_drop_geometry() |> filter(!is.na(GEOID))

# LIHTC timing check (Section 4.1): NHPD first start year vs HUD placed-in-service year
lihtc_key <- function(x) paste0(substr(x, 1, 7), "_", suppressWarnings(as.integer(substr(x, 8, nchar(x)))))
lihtc <- read_csv("data/raw/lihtc/lihtc_md_hud_arcgis.csv", show_col_types = FALSE) |>
  mutate(HUD_ID = lihtc_key(HUD_ID), YR_PIS = if_else(YR_PIS >= 1987 & YR_PIS <= 2030, YR_PIS, NA_real_))
nhpd_lihtc <- nhpd_raw |> filter(`Subsidy Name` == "LIHTC") |>
  transmute(`NHPD Property ID`, HUD_ID = lihtc_key(`HUD Subsidy ID`)) |>
  left_join(nhpd_properties |> select(`NHPD Property ID`, first_start_year), by = "NHPD Property ID") |>
  left_join(lihtc |> select(HUD_ID, YR_PIS), by = "HUD_ID")
m18 <- nhpd_lihtc |> filter(first_start_year >= 2018, !is.na(YR_PIS))
R$lihtc_pis_share_2018 <- mean(m18$first_start_year == m18$YR_PIS)

# -----------------------------------------------------------------------------
# Stage 2b. The HSI, and the specification check without foreclosure notices
# (Sections 4.1-4.3, Table 3)
# Main result: the HSI from 10_calculate_index.R (hsi_score; market distress =
#   mean(z_vacancy, z_noi), NA if 3+ of 7 inputs missing), used as it is.
# Specification check, built here from the same z-scored inputs: the HSI without
#   notices (market distress = z_vacancy, NA if 3+ of 6 inputs missing).
# Common sample: tract-years where both exist; each re-standardised within year on it.
# -----------------------------------------------------------------------------
six <- c("z_cost_burden", "z_sev_cost_burden", "z_tenure", "z_vacancy", "z_overcrowded", "z_sev_overcrowded")
hsi_without_notices <- function(h) {
  m6 <- rowSums(is.na(as.matrix(h[, six])))
  strain <- rm_(as.matrix(h[, six[1:3]])); crowd <- rm_(as.matrix(h[, six[5:6]]))
  if_else(m6 >= 3, NA_real_, rm_(cbind(strain, crowd, h$z_vacancy)))
}
H <- hsi |> select(GEOID, year, all_of(six), z_noi, raw_with = hsi_score)
H$raw_without <- hsi_without_notices(H)
# The validation checks of Section 2.4 use the HSI without notices (the 2022 HSI
# "computed without foreclosure notices"; notices are also the predicted outcome and
# are unavailable before 2022), z-scored within year over all tracts as in the pipeline.
H <- H |> group_by(year) |> mutate(hsi_wo_z = zst(raw_without)) |> ungroup()
build_window <- function(st, end = 2024) {
  units <- property_tract |> filter(!is.na(first_start_year), first_start_year >= st, first_start_year <= end) |>
    group_by(GEOID, year = first_start_year) |> summarize(new_assisted_units = sum(units, na.rm = TRUE), .groups = "drop")
  base <- acs |> filter(year == st) |> transmute(GEOID, base_hh = if_else(total_households > 0, total_households, NA_real_))
  H |> filter(year >= st, year <= end) |>
    group_by(year) |>
    mutate(common = !is.na(raw_without) & !is.na(raw_with),
           hsi_without = zst(if_else(common, raw_without, NA_real_)),
           hsi_with    = zst(if_else(common, raw_with, NA_real_))) |> ungroup() |>
    left_join(units, by = c("GEOID", "year")) |> left_join(base, by = "GEOID") |>
    mutate(new_assisted_units = replace_na(new_assisted_units, 0),
           treatment_dose = new_assisted_units / base_hh * 1000)
}
p20 <- build_window(2020); p15 <- build_window(2015)
saveRDS(p20 |> select(GEOID, year, treatment_dose, hsi_with, hsi_without, common), pan_file("w2020"))
saveRDS(p15 |> select(GEOID, year, treatment_dose, hsi_with, hsi_without, common), pan_file("w2015"))

# Dose and tract counts (Section 4.1): treated tracts are first treated after the
# window's first year (their first dose gives the mean and SD); comparison tracts
# are never treated in the window; both must have the outcome observed.
dose_counts <- function(p, outcome = "hsi_with") {
  t0 <- min(p$year)
  first <- p |> filter(treatment_dose > 0) |> group_by(GEOID) |> slice_min(year, n = 1, with_ties = FALSE) |> ungroup()
  sw <- first |> filter(year > t0)
  obs <- p |> filter(!is.na(.data[[outcome]])) |> distinct(GEOID) |> pull(GEOID)
  list(n_treated = sum(sw$GEOID %in% obs),
       n_control = sum(!(unique(p$GEOID) %in% first$GEOID) & unique(p$GEOID) %in% obs),
       mean_dose = mean(sw$treatment_dose), sd_dose = sd(sw$treatment_dose))
}
dc <- dose_counts(p20)
R[c("n_treated", "n_control", "mean_dose", "sd_dose")] <- dc[c("n_treated", "n_control", "mean_dose", "sd_dose")]
R$n_tracts_sample <- dc$n_treated + dc$n_control
R$new_tenant_pct <- dc$mean_dose / 10

# -----------------------------------------------------------------------------
# Stage 2c. Foreclosure-shift panel (Section 4.3): shift = hsi_with - hsi_without
# on the common sample, 2020-2024
# -----------------------------------------------------------------------------
gp <- p20 |> arrange(GEOID, year) |> group_by(GEOID) |>
  mutate(shift = hsi_with - hsi_without, d0 = coalesce(treatment_dose, 0),
         dose_cum = cumsum(d0), treated_now = as.numeric(dose_cum > 0), dose_total = sum(d0),
         first_year = if (any(d0 > 0)) min(year[d0 > 0]) else NA_real_) |> ungroup()
saveRDS(gp, pan_file("shift"))

# -----------------------------------------------------------------------------
# Stage 2d. Alternative weights and component drops on the primary common sample
# (Section 4.3): equal weights over the seven metrics, weights from the first
# principal component of 2022, omitting vacancy, and omitting the cost-burden and
# tenure metrics. hier() rebuilds the HSI from its components, so hsi_p0 must
# equal the HSI from 10_calculate_index.R (checked below).
# -----------------------------------------------------------------------------
comp <- c("z_cost_burden", "z_sev_cost_burden", "z_tenure", "z_overcrowded", "z_sev_overcrowded", "z_vacancy", "z_noi")
subs <- list(strain = comp[1:3], crowd = comp[4:5], distress = comp[6:7])
row_wmean <- function(m, w) { W <- matrix(w, nrow(m), ncol(m), byrow = TRUE); W[is.na(m)] <- 0
  o <- rowSums(m * W, na.rm = TRUE) / rowSums(W); o[!is.finite(o)] <- NA_real_; o }
hier <- function(h, drop = character()) {
  ss <- map(subs, \(v) setdiff(v, drop)) |> keep(\(v) length(v) > 0)
  raw <- rm_(do.call(cbind, map(ss, \(v) rm_(as.matrix(h[, v, drop = FALSE])))))
  miss <- rowSums(is.na(as.matrix(h[, setdiff(comp, drop), drop = FALSE])))
  if_else(miss >= 3, NA_real_, raw)
}
Hw <- hsi |> filter(year >= 2020, year <= 2024) |> select(GEOID, year, all_of(comp))
d22 <- Hw |> filter(year == 2022) |> drop_na(all_of(comp))
pca <- prcomp(d22[, comp], center = TRUE, scale. = TRUE)
pc1 <- pca$rotation[, "PC1"]; if (sum(pc1) < 0) pc1 <- -pc1
w_pc1 <- pc1 / sum(pc1)
M7 <- as.matrix(Hw[, comp]); miss7 <- rowSums(is.na(M7))
Hw <- Hw |> mutate(hsi_p0_raw = hier(Hw), hsi_d3_raw = hier(Hw, comp[1:3]), hsi_loo6_raw = hier(Hw, "z_vacancy"),
                   hsi_flat_raw = if_else(miss7 >= 3, NA_real_, row_wmean(M7, rep(1/7, 7))),
                   hsi_pc1_raw = if_else(miss7 >= 3, NA_real_, row_wmean(M7, w_pc1[comp])))
wv <- c("hsi_p0", "hsi_d3", "hsi_loo6", "hsi_flat", "hsi_pc1")
pv <- p20 |> filter(common) |> select(GEOID, year, treatment_dose, hsi_with) |>
  left_join(Hw |> select(GEOID, year, all_of(paste0(wv, "_raw"))), by = c("GEOID", "year")) |>
  group_by(year) |> mutate(across(all_of(paste0(wv, "_raw")), zst, .names = "{str_remove(.col, '_raw$')}")) |> ungroup() |>
  mutate(county = substr(GEOID, 1, 5)) |>
  left_join(acs |> filter(year == 2020) |> select(GEOID, pct_poverty) |>
              filter(GEOID %in% p20$GEOID[p20$common]) |> mutate(pov_tercile_2020 = ntile(pct_poverty, 3)) |>
              select(GEOID, pov_tercile_2020), by = "GEOID")
stopifnot(max(abs(pv$hsi_p0 - pv$hsi_with), na.rm = TRUE) < 1e-10)
saveRDS(pv, pan_file("weights"))

# -----------------------------------------------------------------------------
# Stage 2e. Comparison tracts adjacent to treated tracts dropped (Section 4.3;
# queen contiguity on 2020 TIGER/Line tracts)
# -----------------------------------------------------------------------------
tl <- tigris::tracts(state = "MD", year = 2020, cb = FALSE, progress_bar = FALSE) |> select(GEOID)
treated <- unique(na.omit(p20$GEOID[p20$treatment_dose > 0]))
adjacent <- tl$GEOID[lengths(st_touches(tl, tl[tl$GEOID %in% treated, ])) > 0]
drop_adj <- setdiff(intersect(adjacent, unique(p20$GEOID)), treated)
saveRDS(p20 |> filter(common, !GEOID %in% drop_adj) |> select(GEOID, year, treatment_dose, hsi_with), pan_file("adj"))

# -----------------------------------------------------------------------------
# Stage 2f. Displacement outcomes (Section 4.3), window 2021-2024: the
# Displacement Risk Score, each of its three flags, the two demographic flags
# together, and the continuous school-withdrawal measure (change_in_churn).
# Treatment: properties first subsidised from 2018, dose per 1,000 2018
# households; tracts treated in 2018-2020 are dropped. Outcomes are z-scored
# within year over 2018-2024.
# -----------------------------------------------------------------------------
mpd <- read_csv("data/clean/merged_panel_data.csv", show_col_types = FALSE) |> mutate(GEOID = as.character(GEOID))
drs <- hsi |> filter(year >= 2018, year <= 2024)
base18 <- drs |> filter(year == 2018) |>
  left_join(mpd |> select(GEOID, year, base_hh = total_households), by = c("GEOID", "year")) |> distinct(GEOID, base_hh)
units18 <- nhpd_properties |>
  filter(!is.na(first_start_year), first_start_year >= 2018, !is.na(Latitude), !is.na(Longitude)) |>
  st_as_sf(coords = c("Longitude", "Latitude"), crs = 4326) |> st_join(md_tracts, join = st_intersects) |>
  st_drop_geometry() |> filter(!is.na(GEOID)) |>
  group_by(GEOID, start_year = as.integer(first_start_year)) |> summarize(new_assisted_units = sum(units, na.rm = TRUE), .groups = "drop")
drs <- drs |> left_join(base18, by = "GEOID") |> left_join(units18, by = c("GEOID", "year" = "start_year")) |>
  mutate(new_assisted_units = replace_na(new_assisted_units, 0), base_hh = if_else(base_hh == 0, NA_real_, base_hh),
         treatment_dose = new_assisted_units / base_hh * 1000) |>
  group_by(year) |> mutate(displacement_score_z = zst(displacement_score),
                           change_in_churn_z = zst(change_in_churn)) |> ungroup() |>
  mutate(flag_minority = coalesce(as.integer(zscore_change_minority < -0.5), 0L),
         flag_education = coalesce(as.integer(zscore_change_education > 0.5), 0L),
         flag_churn = coalesce(as.integer(zscore_change_churn > 1), 0L),
         two_flag = flag_minority + flag_education)
stopifnot(all(drs$flag_minority + drs$flag_education + drs$flag_churn == drs$displacement_score))
early <- drs |> filter(year >= 2018, year < 2021, treatment_dose > 0) |> distinct(GEOID)
saveRDS(drs |> filter(year >= 2021, year <= 2024) |> anti_join(early, by = "GEOID") |>
          select(GEOID, year, treatment_dose, displacement_score_z, change_in_churn_z, starts_with("flag_")), pan_file("drs2021"))
saveRDS(p20 |> filter(common) |> select(GEOID, year, treatment_dose) |>
          left_join(drs |> select(GEOID, year, two_flag), by = c("GEOID", "year")) |>
          group_by(year) |> mutate(two_flag_z = zst(two_flag)) |> ungroup(), pan_file("twoflag"))

# -----------------------------------------------------------------------------
# Stage 2g. dCDH fits, one process each. Fit ids:
#   T3_*            Table 3 (window, HSI with or without notices)
#   W1, W2          equal and first-PC weights;  L6 omits vacancy;
#   D3              omits cost-burden and tenure metrics
#   T1, T3_poverty  county and baseline-poverty-tercile trends
#   A1              adjacent comparison tracts dropped
#   I3, I4          continuous school-withdrawal measure; Displacement Risk Score
#   I4_flag_*       each DRS flag;  DRS_two_flag  minority and education flags
#   SH_c*           foreclosure-shift fits for one treatment cohort at a time
# -----------------------------------------------------------------------------
specs <- tribble(~id, ~panel, ~outcome, ~effects, ~placebo, ~cluster, ~trends, ~filter_expr,
  "T3_2020_with",    "w2020",   "hsi_with",             4, 3, "GEOID", NA, NA,
  "T3_2020_without", "w2020",   "hsi_without",          4, 3, "GEOID", NA, NA,
  "T3_2015_with",    "w2015",   "hsi_with",             5, 3, "GEOID", NA, NA,
  "T3_2015_without", "w2015",   "hsi_without",          5, 3, "GEOID", NA, NA,
  "W1_flat",         "weights", "hsi_flat",             4, 3, "GEOID", NA, NA,
  "W2_pc1",          "weights", "hsi_pc1",              4, 3, "GEOID", NA, NA,
  "L6_no_vacancy",   "weights", "hsi_loo6",             4, 3, "GEOID", NA, NA,
  "D3_no_strain",    "weights", "hsi_d3",               4, 3, "GEOID", NA, NA,
  "T1_county",       "weights", "hsi_with",             4, 3, "GEOID", "county", NA,
  "T3_poverty",      "weights", "hsi_with",             4, 3, "GEOID", "pov_tercile_2020", NA,
  "A1_adjacent",     "adj",     "hsi_with",             4, 3, "GEOID", NA, NA,
  "I3_churn",        "drs2021", "change_in_churn_z",    3, 2, "GEOID", NA, NA,
  "I4_drs",          "drs2021", "displacement_score_z", 3, 2, "GEOID", NA, NA,
  "I4_flag_minority",  "drs2021", "flag_minority",      3, 2, "GEOID", NA, NA,
  "I4_flag_education", "drs2021", "flag_education",     3, 2, "GEOID", NA, NA,
  "I4_flag_churn",     "drs2021", "flag_churn",         3, 2, "GEOID", NA, NA,
  "DRS_two_flag",    "twoflag", "two_flag_z",           4, 3, "GEOID", NA, NA) |>
  bind_rows(crossing(cohort = 2021:2024, outcome = c("hsi_with", "hsi_without")) |>
              transmute(id = paste0("SH_c", cohort, "_", outcome), panel = "shift", outcome,
                        effects = 2024 - cohort + 1, placebo = pmin(3, cohort - 1 - 2020), cluster = "GEOID",
                        trends = NA, filter_expr = paste0("is.na(first_year) | first_year == ", cohort))) |>
  mutate(panel = pan_file(panel), trends = as.character(trends), filter_expr = as.character(filter_expr))
saveRDS(specs, file.path(fit_dir, "specs.rds"))
fit_path <- function(id) file.path(fit_dir, paste0("fit_", id, ".rds"))
for (id in specs$id) { unlink(fit_path(id)); message("== Fit: ", id); run_child("--fit", id) }
fits <- map(set_names(specs$id), \(id) readRDS(fit_path(id)))
errs <- keep(fits, \(f) !is.null(f$error))
if (length(errs)) stop("dCDH fit errors: ", paste(names(errs), map_chr(errs, "error"), sep = ": ", collapse = "; "))
ate <- function(id) { t <- fits[[id]]$tidy; a <- t[t$term == "Av_tot_eff", ]; list(est = a$estimate, se = a$se, z = a$estimate / a$se) }

# Primary and Table 3
pr <- ate("T3_2020_with"); fpr <- fits$T3_2020_with
md <- dc$mean_dose; k <- fpr$periods
R$primary_est <- pr$est; R$primary_z <- pr$z; R$primary_p <- 2 * pnorm(-abs(pr$z))
R$primary_pjp <- fpr$pjp; R$primary_pje <- fpr$pje; R$avg_periods <- k
R$primary_gap_per_year <- pr$est * md / k
R$primary_gap_ci_low <- (pr$est - 1.96 * pr$se) * md / k
R$primary_gap_ci_high <- (pr$est + 1.96 * pr$se) * md / k
R$primary_mde_per_year <- 2.8 * pr$se * md / k
R$n_placebos <- sum(str_starts(fpr$tidy$term, "Placebo_")); R$n_effects <- sum(str_starts(fpr$tidy$term, "Effect_"))
for (j in 1:4) R[[paste0("sw_effect_", j)]] <- fpr$tidy$switchers[fpr$tidy$term == paste0("Effect_", j)]
sw <- sapply(1:4, \(j) R[[paste0("sw_effect_", j)]])
R$smoothing_factor <- sum(sw * (1:4) / 5) / sum(sw)
for (id in c("T3_2020_without", "T3_2015_with", "T3_2015_without")) {
  a <- ate(id); key <- tolower(str_replace(id, "^T3_", "t3_"))
  R[[paste0(key, "_est")]] <- a$est; R[[paste0(key, "_z")]] <- a$z
}
a15w <- ate("T3_2015_with"); a15o <- ate("T3_2015_without"); a20o <- ate("T3_2020_without")
# Change in the estimate when notices are dropped, in standard errors of the with-notices estimate
R$with_without_diff_se_2020 <- abs(pr$est - a20o$est) / pr$se
R$with_without_diff_se_2015 <- abs(a15w$est - a15o$est) / a15w$se

# Weighting and sensitivity
per_year <- function(id) { a <- ate(id); a$est * md / fits[[id]]$periods }
R$w1_gap_per_year <- per_year("W1_flat"); R$w2_gap_per_year <- per_year("W2_pc1")
R$w1_z <- ate("W1_flat")$z; R$w2_z <- ate("W2_pc1")$z
R$l6_z <- ate("L6_no_vacancy")$z; R$d3_z <- ate("D3_no_strain")$z
R$t1_z <- ate("T1_county")$z; R$t3pov_z <- ate("T3_poverty")$z; R$a1_z <- ate("A1_adjacent")$z

# Displacement
R$i4_z <- ate("I4_drs")$z; R$two_flag_z <- ate("DRS_two_flag")$z
fl <- map_dbl(c(minority = "I4_flag_minority", education = "I4_flag_education", churn = "I4_flag_churn"), \(id) ate(id)$est)
R$drs_churn_share <- unname(fl["churn"] / sum(fl))   # share of the summed flag estimates
# Pre-trend test of the continuous school-withdrawal measure (fit I3). dCDH gives
# no joint placebo test when only one placebo is estimable; that placebo's own
# p-value is used instead.
pretrend_p <- function(id) { f <- fits[[id]]; pl <- f$tidy[str_detect(f$tidy$term, "^Placebo"), ]
  if (!is.na(f$pjp)) f$pjp else if (nrow(pl) == 1) 2 * pnorm(-abs(pl$estimate / pl$se)) else NA_real_ }
R$churn_pretrend_p <- pretrend_p("I3_churn")

# -----------------------------------------------------------------------------
# Stage 2h. Foreclosure-shift diagnostics on 2020-2024 (Section 4.3): regressions
# of the shift on treatment with tract-clustered SEs, and cohort-specific fits
# -----------------------------------------------------------------------------
demean2 <- function(v, g, t) { for (i in 1:50) { v <- v - ave(v, g); v <- v - ave(v, t) }; v }
reg <- function(d, x, tract_fe) {
  d <- d |> filter(!is.na(shift), !is.na(.data[[x]]))
  if (tract_fe) { y <- demean2(d$shift, d$GEOID, d$year); X <- cbind(demean2(d[[x]], d$GEOID, d$year)); K <- 1 + n_distinct(d$GEOID) + n_distinct(d$year) - 1 }
  else { y <- d$shift; X <- cbind(d[[x]], 1, model.matrix(~ factor(year), d)[, -1, drop = FALSE]); K <- ncol(X) }
  XtXi <- solve(crossprod(X)); b <- XtXi %*% crossprod(X, y); u <- as.vector(y - X %*% b)
  S <- rowsum(X * u, d$GEOID); G <- nrow(S); N <- nrow(X)
  V <- XtXi %*% crossprod(S) %*% XtXi * (G / (G - 1)) * ((N - 1) / (N - K))
  tibble(coef = b[1], se = sqrt(V[1, 1]), z = b[1] / sqrt(V[1, 1]), n_tract_years = N, n_tracts = G)
}
pd <- gp |> mutate(ever_treated = as.numeric(!is.na(first_year))) |> filter(is.na(first_year) | first_year > 2020)
shift_reg <- bind_rows(
  reg(pd |> filter(year >= 2022), "ever_treated", FALSE) |> mutate(model = "shift ~ ever treated 2021-2024 + year FE, 2022-2024"),
  reg(pd |> filter(year >= 2022), "dose_total", FALSE) |> mutate(model = "shift ~ total 2021-2024 dose + year FE, 2022-2024"),
  reg(pd, "treated_now", TRUE) |> mutate(model = "shift ~ treated now + tract FE + year FE, 2020-2024"),
  reg(pd, "dose_cum", TRUE) |> mutate(model = "shift ~ cumulative dose + tract FE + year FE, 2020-2024"),
  reg(pd |> filter(year >= 2022), "treated_now", TRUE) |> mutate(model = "shift ~ treated now + tract FE + year FE, 2022-2024"))
write_csv(shift_reg, file.path(out_dir, "shift_regressions.csv"))
R$shift_max_abs_z <- max(abs(shift_reg$z))
coh <- map_dfr(2021:2024, \(c) tibble(cohort = c,
  with = ate(paste0("SH_c", c, "_hsi_with"))$est, without = ate(paste0("SH_c", c, "_hsi_without"))$est,
  switchers = fits[[paste0("SH_c", c, "_hsi_with")]]$tidy$switchers[fits[[paste0("SH_c", c, "_hsi_with")]]$tidy$term == "Effect_1"])) |>
  mutate(diff = with - without)
write_csv(coh, file.path(out_dir, "shift_cohorts.csv"))
R$cohort2021_switchers <- coh$switchers[coh$cohort == 2021]
R$cohort2021_share <- abs(coh$diff[coh$cohort == 2021]) / sum(abs(coh$diff))

# -----------------------------------------------------------------------------
# Stage 2i. Validation (Section 2.4, Table 2): correlations with the CDC SVI and
# the Opportunity Atlas; the partial correlation with later notices within
# counties; stability between non-overlapping releases; change against change;
# and the HSI against poverty and income alone (bootstrap)
# -----------------------------------------------------------------------------
vdir <- "data/raw/validation"
svi <- read_csv(file.path(vdir, "svi", "svi_2022_maryland_tract.csv"), show_col_types = FALSE) |>
  transmute(GEOID = as.character(FIPS), svi_overall = if_else(RPL_THEMES < 0, NA_real_, RPL_THEMES),
            svi_theme1 = if_else(RPL_THEME1 < 0, NA_real_, RPL_THEME1))
xw <- read_csv("data/clean/tract_crosswalk_2010_2020_hh.csv", show_col_types = FALSE, col_types = cols(.default = "c", w = "d"))
oa <- read_csv(file.path(vdir, "opportunity_atlas", "tract_outcomes_simple.csv"), show_col_types = FALSE) |>
  filter(state == 24) |>
  transmute(GEOID10 = sprintf("%02d%03d%06d", state, county, tract), kfr = kfr_pooled_pooled_p25, kids = pooled_pooled_count) |>
  inner_join(xw, by = c("GEOID10" = "GEOID_TRACT_10"), relationship = "one-to-many") |>
  group_by(GEOID = GEOID_TRACT_20) |>
  summarize(kfr = { wt <- w * kids; ok <- !is.na(kfr) & !is.na(wt) & wt > 0
                    if (any(ok)) sum(kfr[ok] * wt[ok]) / sum(wt[ok]) else NA_real_ }, .groups = "drop")
noi <- read_csv("data/clean/noi_data.csv", show_col_types = FALSE, col_types = cols(GEOID = "c")) |>
  select(GEOID, year, noi_rate = noi_per_1000_owners)
base22 <- hsi |> filter(year == 2022) |> select(GEOID, WAI = wealth_score) |>
  left_join(H |> filter(year == 2022) |> select(GEOID, HSI_with = raw_with, hsi_z = hsi_wo_z), by = "GEOID") |>
  left_join(hsi |> filter(year == 2024) |> select(GEOID, HOI = health_outcomes_index), by = "GEOID") |>
  left_join(svi, by = "GEOID") |> left_join(oa, by = "GEOID")
pc <- function(x, y) { ok <- !is.na(x) & !is.na(y); cor(x[ok], y[ok]) }
R$cor_svi_hsi <- pc(base22$HSI_with, base22$svi_overall); R$cor_oa_hsi <- pc(base22$HSI_with, base22$kfr)
R$cor_svi_hoi <- pc(base22$HOI, base22$svi_overall);      R$cor_oa_hoi <- pc(base22$HOI, base22$kfr)
R$cor_svi_wai <- pc(base22$WAI, base22$svi_overall);      R$cor_oa_wai <- pc(base22$WAI, base22$kfr)
pred <- base22 |> left_join(noi |> filter(year %in% 2023:2024) |> group_by(GEOID) |>
                              summarize(y = if (all(is.na(noi_rate))) NA_real_ else mean(noi_rate, na.rm = TRUE), .groups = "drop"),
                            by = "GEOID") |> mutate(county = substr(GEOID, 1, 5)) |> filter(!is.na(y), !is.na(hsi_z))
m_fe <- lm(y ~ hsi_z + factor(county), data = pred); tt <- summary(m_fe)$coefficients["hsi_z", "t value"]
R$partial_r_noi <- sign(tt) * sqrt(tt^2 / (tt^2 + m_fe$df.residual))
chg <- H |> filter(year %in% c(2022, 2024)) |> select(GEOID, year, hsi_z = hsi_wo_z) |> left_join(noi, by = c("GEOID", "year")) |>
  pivot_wider(names_from = year, values_from = c(hsi_z, noi_rate))
R$cor_change <- pc(chg$hsi_z_2024 - chg$hsi_z_2022, chg$noi_rate_2024 - chg$noi_rate_2022)
nv <- H |> filter(year %in% c(2019, 2024)) |> select(GEOID, year, hsi_z = hsi_wo_z) |>
  pivot_wider(names_from = year, values_from = hsi_z, names_prefix = "y")
R$cor_nonoverlap <- pc(nv$y2019, nv$y2024)
# Poverty and income alone vs the HSI: partial r with later notices within counties,
# on tracts where every comparison measure is observed
bd <- hsi |> filter(year == 2022) |> select(GEOID, WAI = wealth_score) |>
  left_join(H |> filter(year == 2022) |> select(GEOID, HSI = raw_without), by = "GEOID") |>
  left_join(hsi |> filter(year == 2024) |> select(GEOID, HOI = health_outcomes_index), by = "GEOID") |>
  left_join(svi, by = "GEOID") |> left_join(oa, by = "GEOID") |>
  left_join(pred |> select(GEOID, y), by = "GEOID") |>
  left_join(acs |> filter(year == 2022) |> select(GEOID, poverty = pct_poverty, income = median_hh_income), by = "GEOID") |>
  mutate(county = substr(GEOID, 1, 5)) |> drop_na(y, HSI, WAI, HOI, svi_overall, svi_theme1, kfr, poverty, income)
pr_fe <- function(dd, p) cor(dd[[p]] - ave(dd[[p]], dd$county), dd$y - ave(dd$y, dd$county))
set.seed(20261203)
boot <- replicate(2000, { b <- bd[sample.int(nrow(bd), replace = TRUE), ]; c(abs(pr_fe(b, "HSI")), abs(pr_fe(b, "poverty")), abs(pr_fe(b, "income"))) })
ci <- function(dif) quantile(dif, c(0.025, 0.975))
bench <- tibble(benchmark = c("poverty", "income"), partial_r = c(pr_fe(bd, "poverty"), pr_fe(bd, "income")),
                hsi_partial_r = pr_fe(bd, "HSI"),
                ci_low = c(ci(boot[1, ] - boot[2, ])[1], ci(boot[1, ] - boot[3, ])[1]),
                ci_high = c(ci(boot[1, ] - boot[2, ])[2], ci(boot[1, ] - boot[3, ])[2]), n = nrow(bd))
write_csv(bench, file.path(out_dir, "prediction_benchmark.csv"))
R$hsi_minus_poverty_ci_low <- bench$ci_low[1]; R$hsi_minus_poverty_ci_high <- bench$ci_high[1]
R$hsi_minus_income_ci_low <- bench$ci_low[2];  R$hsi_minus_income_ci_high <- bench$ci_high[2]

# Pipeline parameters stated in Section 2.1 (read from the pipeline code)
s10 <- paste(readLines("scripts/10_calculate_index.R", warn = FALSE), collapse = "\n")
s01 <- paste(readLines("scripts/01_acs_pull.R", warn = FALSE), collapse = "\n")
num_after <- function(txt, pattern) as.numeric(str_match(txt, pattern)[, 2])
R$param_winsor_lower <- num_after(s10, "lower_quantile = ([0-9.]+)")
R$param_winsor_upper <- num_after(s10, "upper_quantile = ([0-9.]+)")
R$param_missing <- num_after(s10, "missing_count >= ([0-9]+)")
R$param_low_hh <- num_after(s01, "total_households < ([0-9]+)")

# -----------------------------------------------------------------------------
# Stage 2j. Figure 1: effects and placebos of the primary fit at the mean dose
# -----------------------------------------------------------------------------
es <- fpr$tidy |> filter(str_detect(term, "^(Effect|Placebo)_")) |>
  mutate(k = as.integer(str_extract(term, "[0-9]+")), event_time = if_else(str_starts(term, "Effect"), k, -k),
         type = if_else(str_starts(term, "Effect"), "Effect", "Placebo"),
         est = estimate * md, lo = (estimate - 1.96 * se) * md, hi = (estimate + 1.96 * se) * md) |>
  bind_rows(tibble(event_time = 0L, type = "Reference year (omitted)", est = 0, lo = 0, hi = 0)) |>
  mutate(type = factor(type, levels = c("Placebo", "Reference year (omitted)", "Effect"))) |> arrange(event_time)
write_csv(es |> select(event_time, type, term, estimate, se, est, lo, hi, switchers), file.path(out_dir, "figure1_data.csv"))
fig1 <- ggplot(es, aes(event_time, est)) +
  geom_hline(yintercept = 0, linetype = "dashed", linewidth = 0.3) +
  geom_linerange(data = filter(es, type != "Reference year (omitted)"), aes(ymin = lo, ymax = hi), linewidth = 0.45) +
  geom_point(aes(shape = type, fill = type), size = 9 * 0.22, stroke = 0.5) +
  scale_shape_manual(values = c(24, 22, 21), name = NULL) +
  scale_fill_manual(values = c("white", "white", "black"), name = NULL) +
  scale_x_continuous(breaks = sort(unique(es$event_time))) +
  labs(x = "Year relative to first new property (1 = opening year)", y = "Change in HSI (SD) at the mean dose") +
  theme_classic(base_size = 9) +
  theme(legend.position = "bottom", legend.margin = margin(0, 0, 0, 0), legend.box.spacing = unit(2, "pt"),
        legend.key.width = unit(9, "pt"), axis.text = element_text(colour = "black"),
        axis.line = element_line(linewidth = 0.3), axis.ticks = element_line(linewidth = 0.3),
        panel.grid.major.y = element_line(colour = "grey88", linewidth = 0.25), plot.margin = margin(4, 6, 4, 4))
ggsave(file.path(out_dir, "figure1.pdf"), fig1, width = 180 / 25.4, height = 3.6, device = cairo_pdf)
ggsave(file.path(out_dir, "figure1.png"), fig1, width = 180 / 25.4, height = 3.6, dpi = 600, bg = "white")

# -----------------------------------------------------------------------------
# Stage 2k. PCA loadings within each index (Section 2.1; report only: no metric is
# dropped or regrouped on the result). Same PCA as STEP D of 10_calculate_index.R
# (2022 complete cases, centred and scaled), applied to the metrics each index
# retains in the paper (the HSI with foreclosure notices) and, for the WAI, with
# the dropped candidates named in sections 2.1 and 3.3 (mortgage and refinance
# denial rates). PC1 is signed so that its loadings sum to a positive number.
# The HOI is a 2024 snapshot (its health metrics exist only for 2024), so its
# loadings are computed on 2024; every other index uses 2022.
# -----------------------------------------------------------------------------
winsorize <- function(x, lower_quantile = 0.01, upper_quantile = 0.99) {   # from 10_calculate_index.R
  lower_bound <- quantile(x, lower_quantile, na.rm = TRUE); upper_bound <- quantile(x, upper_quantile, na.rm = TRUE)
  x[x < lower_bound] <- lower_bound; x[x > upper_bound] <- upper_bound; x }
z_score <- function(x, direction = "positive") {                            # from 10_calculate_index.R
  mean_x <- mean(x, na.rm = TRUE); sd_x <- sd(x, na.rm = TRUE)
  if (!is.na(sd_x) && sd_x == 0) { x[!is.na(x)] <- 0; return(x) }
  if (direction == "negative") (mean_x - x) / sd_x else (x - mean_x) / sd_x }
wai22 <- mpd |> filter(year == 2022) |>
  mutate(across(c(pct_homeowners, median_hh_income, pct_poverty, pct_unemployed, mortgage_denial_rate, refinance_denial_rate,
                  small_business_loan_rate, small_business_loan_amount_per_household, median_sale_price, appreciation_rate), winsorize)) |>
  mutate(z_pct_homeownership = z_score(pct_homeowners, "positive"), z_median_income = z_score(median_hh_income, "positive"),
         z_percent_poverty = z_score(pct_poverty, "negative"), z_percent_unemployed = z_score(pct_unemployed, "negative"),
         z_mortgage_denial_rate = z_score(mortgage_denial_rate, "negative"),
         z_refinance_denial_rate = z_score(refinance_denial_rate, "negative"),
         z_small_business_loan_rate = z_score(small_business_loan_rate, "positive"),
         z_small_business_loan_amount_per_household = z_score(small_business_loan_amount_per_household, "positive"),
         z_median_home_price = z_score(median_sale_price, "positive"), z_appreciation_rate = z_score(appreciation_rate, "positive"))
hsi22 <- hsi |> filter(year == 2022)
hoi24 <- hsi |> filter(year == 2024)
pc1_loadings <- function(d, vars, index, set) {
  d <- d |> drop_na(all_of(vars))
  yr <- unique(d$year); stopifnot(length(yr) == 1)
  p <- prcomp(d[, vars], center = TRUE, scale. = TRUE)
  l <- p$rotation[, 1]; if (sum(l) < 0) l <- -l
  tibble(index, set, pca_year = yr, metric = vars, pc1_loading = unname(l), n_tracts = nrow(d),
         pc1_variance_share = summary(p)$importance[2, 1])
}
wai_retained <- c("z_pct_homeownership", "z_median_income", "z_percent_poverty", "z_percent_unemployed",
                  "z_small_business_loan_rate", "z_small_business_loan_amount_per_household",
                  "z_median_home_price", "z_appreciation_rate")
pca_tbl <- bind_rows(
  pc1_loadings(hsi22, c(six, "z_noi"), "HSI", "retained (with foreclosure notices; 10_calculate_index.R specification)"),
  pc1_loadings(hsi22, six, "HSI", "without notices (comparison)"),
  pc1_loadings(hoi24, c("idx_uninsurance", "idx_pre_1980_housing", "idx_low_birth_weight", "idx_asthma",
                        "idx_myocardial_infarction"), "HOI", "retained"),
  pc1_loadings(wai22, wai_retained, "WAI", "retained (10_calculate_index.R specification)"),
  pc1_loadings(wai22, c(wai_retained, "z_mortgage_denial_rate", "z_refinance_denial_rate"), "WAI",
               "retained plus dropped candidates (mortgage and refinance denial rates)"))
write_csv(pca_tbl, file.path(out_dir, "pca_loadings.csv"))
print(pca_tbl |> mutate(across(where(is.numeric), \(x) round(x, 3))), n = Inf, width = Inf)
ret <- pca_tbl |> filter(str_starts(set, "retained"), !str_detect(set, "candidates"))
R$pca_retained_min_loading <- min(ret$pc1_loading)

# =============================================================================
# Stage 3. Outputs: every table, figure and in-text number of the paper
# =============================================================================
fmt <- function(x, d) if (is.na(d)) as.character(x) else formatC(round(x, d), format = "f", digits = max(d, 0), big.mark = "")

# All dCDH fits (supporting output)
est_tbl <- map_dfr(specs$id, \(id) { a <- ate(id); f <- fits[[id]]
  tibble(id, estimate = a$est, se = a$se, z = a$z, p = 2 * pnorm(-abs(a$z)), p_joint_effects = f$pje,
         p_joint_placebos = f$pjp, avg_periods = f$periods,
         switchers_effect_1 = f$tidy$switchers[f$tidy$term == "Effect_1"]) })
write_csv(est_tbl, file.path(out_dir, "estimates.csv"))

# Table 2: validation checks
nn <- function(x, y) sum(!is.na(x) & !is.na(y))
table2 <- tribble(
  ~row, ~check, ~index, ~value, ~n_tracts,
  1, "Correlation with CDC Social Vulnerability Index", "HSI", R$cor_svi_hsi, nn(base22$HSI_with, base22$svi_overall),
  2, "Correlation with CDC Social Vulnerability Index", "HOI", R$cor_svi_hoi, nn(base22$HOI, base22$svi_overall),
  3, "Correlation with CDC Social Vulnerability Index", "WAI", R$cor_svi_wai, nn(base22$WAI, base22$svi_overall),
  4, "Correlation with Opportunity Atlas income mobility", "HSI", R$cor_oa_hsi, nn(base22$HSI_with, base22$kfr),
  5, "Correlation with Opportunity Atlas income mobility", "HOI", R$cor_oa_hoi, nn(base22$HOI, base22$kfr),
  6, "Correlation with Opportunity Atlas income mobility", "WAI", R$cor_oa_wai, nn(base22$WAI, base22$kfr),
  7, "2022 HSI and 2023-24 foreclosure notices (partial r, within counties)", "HSI without notices", R$partial_r_noi, nrow(pred),
  8, "HSI correlation between non-overlapping releases (2015-19, 2020-24)", "HSI without notices", R$cor_nonoverlap, nn(nv$y2019, nv$y2024),
  9, "Change in HSI and change in foreclosure notices (2022-2024)", "HSI without notices", R$cor_change,
     nn(chg$hsi_z_2024 - chg$hsi_z_2022, chg$noi_rate_2024 - chg$noi_rate_2022)) |>
  mutate(value_rounded = fmt(value, 2),
         note = c(rep("HSI with notices 2022; HOI 2024 (its only year); WAI 2022; SVI 2022 overall percentile", 3),
                  rep("kfr_pooled_pooled_p25 moved to 2020 tracts with the NHGIS household crosswalk, child-count weighted", 3),
                  "county fixed effects; outcome mean 2023-24 notices per 1,000 mortgaged owners",
                  "within-year z-scores, 2019 and 2024 releases", "within-year z-scores"))
write_csv(table2, file.path(out_dir, "table2_validation.csv"))

# Table 3: estimates by specification
table3 <- tibble(row = 1:4,
                 index = c("HSI with foreclosure notices (primary)", "HSI without foreclosure notices",
                           "HSI with foreclosure notices", "HSI without foreclosure notices"),
                 window = c("2020-2024", "2020-2024", "2015-2024", "2015-2024"),
                 fit_id = c("T3_2020_with", "T3_2020_without", "T3_2015_with", "T3_2015_without")) |>
  left_join(est_tbl, by = c("fit_id" = "id")) |>
  mutate(estimate_rounded = fmt(estimate, 5), z_rounded = map_chr(z, fmt, 2))
write_csv(table3, file.path(out_dir, "table3_estimates.csv"))

# Table A1: metric sources, as reported in the paper and as used by the pipeline.
# code_tables are confirmed against the pipeline scripts' code.
src <- map(set_names(c("01", "02", "03", "05", "06", "07", "08")), \(n)
  paste(readLines(list.files("scripts", paste0("^", n, "_.*\\.R$"), full.names = TRUE), warn = FALSE), collapse = "\n"))
table_a1 <- tribble(
  ~row, ~index, ~metric, ~paper_source, ~pipeline_variable, ~script, ~code_tables,
  1, "HSI", "Cost burden rate (-)", "ACS B25070, B25091", "pct_moderate_cost_burden", "01", "B25070;B25091",
  2, "HSI", "Severe cost burden rate (-)", "ACS B25070, B25091", "pct_severe_cost_burden", "01", "B25070;B25091",
  3, "HSI", "Median residential tenure", "ACS B25039", "med_tenure", "01", "B25039",
  4, "HSI", "Overcrowding rate (-)", "ACS B25014", "pct_overcrowded", "01", "B25014",
  5, "HSI", "Severe overcrowding rate (-)", "ACS B25014", "pct_severely_overcrowded", "01", "B25014",
  6, "HSI", "Foreclosure notice rate (-)", "Maryland Department of Labor open data", "noi_per_1000_owners", "02", "nme2-wik5;total_owners_m",
  7, "HSI", "Vacancy rate (-)", "HUD-USPS data calibrated to ACS (urban); ACS B25004 (other)", "vacancy_rate", "03", "tot_vac;ruca_codes;acs_vacancy_rate",
  8, "HOI", "Premature mortality rate (-)", "Maryland vital statistics (agreement required)", NA, NA, NA,
  9, "HOI", "Low birth weight rate (-)", "Maryland vital statistics (agreement required)", "percentile_low_birth_weight (MD EnviroScreen)", "06", "EnviroScreen",
  10, "HOI", "Preventable hospitalisation rate (-)", "HSCRC public use data (aggregate counts)", NA, NA, NA,
  11, "HOI", "Mental health emergency visit rate (-)", "HSCRC; CRISP (agreement required)", NA, NA, NA,
  12, "HOI", "Uninsured rate (-)", "ACS B27010", "pct_uninsured", "01", "B27010",
  13, "HOI", "Childhood lead poisoning rate (-)", "Maryland childhood blood lead surveillance", "pct_built_pre1980 (proxy: pre-1980 housing, ACS B25034)", "01", "B25034",
  14, "HOI", "Asthma hospitalisation rate (-)", "HSCRC; CRISP (agreement required)", "percentile_asthma (MD EnviroScreen)", "06", "EnviroScreen",
  15, "WAI", "Homeownership rate", "ACS B25091", "pct_homeowners", "01", "B25091;B25070",
  16, "WAI", "Median household income", "ACS B19013", "median_hh_income", "01", "B19013",
  17, "WAI", "Poverty rate (-)", "ACS B17001", "pct_poverty", "01", "B17001",
  18, "WAI", "Unemployment rate (-)", "ACS B23025", "pct_unemployed", "01", "B23025",
  19, "WAI", "Median sale price", "SDAT transfer records", "median_sale_price", "08", "ed4q-f8tm",
  20, "WAI", "Home value appreciation", "SDAT transfer records", "appreciation_rate", "08", "ed4q-f8tm",
  21, "WAI", "Small business loans per household", "CRA data (FFIEC)", "small_business_loan_rate", "07", "cra",
  22, "WAI", "Small business loan amount per household", "CRA data (FFIEC)", "small_business_loan_amount_per_household", "07", "cra",
  23, "DRS", "Racial/ethnic composition change", "ACS B02001", "pct_pt_change_minority (1 - non-Hispanic White share)", "01", "B03002",
  24, "DRS", "Educational attainment change", "ACS B15002", "pct_pt_change_education", "01", "B15002",
  25, "DRS", "School withdrawal change", "Maryland State Department of Education", "change_in_churn", "05", "Student_Mobility") |>
  mutate(code_tables_found = map2_lgl(script, code_tables, \(sc, tb)
           if (is.na(sc)) NA else all(map_lgl(str_split_1(tb, ";"), \(t) str_detect(src[[sc]], fixed(t, ignore_case = TRUE))))),
         computed_in_pipeline = !is.na(pipeline_variable))
write_csv(table_a1, file.path(out_dir, "table_a1_sources.csv"))

# In-text numbers: one row per number cited in the text, at full precision and at
# the paper's rounding (digits; negative = rounded to tens, hundreds, ...)
in_text <- tribble(
  ~id, ~section, ~description, ~key, ~digits,
  "N01", "Abstract", "Average post-treatment gap at the mean dose (SD)", "primary_gap_per_year", 2,
  "N02", "2.1", "Census tracts in the estimation sample (paper: roughly 1,400)", "n_tracts_sample", -2,
  "N03a", "2.1", "Winsorising: lower quantile", "param_winsor_lower", 2,
  "N03b", "2.1", "Winsorising: upper quantile", "param_winsor_upper", 2,
  "N04", "2.1", "Lowest first-component PCA loading among retained metrics (paper: threshold 0.3; all loadings in pca_loadings.csv)", "pca_retained_min_loading", 2,
  "N05", "2.1", "Tract-years dropped with this many or more missing metrics", "param_missing", 0,
  "N06", "2.1", "Tract-years dropped with fewer than this many households", "param_low_hh", 0,
  "N14", "2.4", "HSI correlation between non-overlapping releases (2019 vs 2024)", "cor_nonoverlap", 2,
  "N15", "2.4", "Correlation of change in HSI and change in notices, 2022-2024", "cor_change", 2,
  "N16a", "2.4", "HSI minus poverty, |partial r| with notices: bootstrap 95% CI, lower (paper: about as well as poverty)", "hsi_minus_poverty_ci_low", 2,
  "N16b", "2.4", "HSI minus poverty, |partial r| with notices: bootstrap 95% CI, upper", "hsi_minus_poverty_ci_high", 2,
  "N16c", "2.4", "HSI minus income, |partial r| with notices: bootstrap 95% CI, lower (paper: about as well as income)", "hsi_minus_income_ci_low", 2,
  "N16d", "2.4", "HSI minus income, |partial r| with notices: bootstrap 95% CI, upper", "hsi_minus_income_ci_high", 2,
  "N17", "3.2", "Measured effects as a share of true effects (horizon-weighted l/5)", "smoothing_factor", 1,
  "N18", "4.1", "Share of LIHTC properties first subsidised from 2018 whose NHPD start year equals the placed-in-service year", "lihtc_pis_share_2018", 2,
  "N19", "4.1", "Mean dose among treated tracts (units per 1,000 households)", "mean_dose", 1,
  "N20", "4.1", "Standard deviation of the dose", "sd_dose", 1,
  "N21", "4.1", "Treated tracts", "n_treated", 0,
  "N22", "4.1", "Comparison tracts", "n_control", 0,
  "N23", "4.1", "New tenants as a share of households at the mean dose (percent)", "new_tenant_pct", 0,
  "N24", "4.2", "Primary estimate per unit", "primary_est", 5,
  "N25", "4.2", "Primary z", "primary_z", 2,
  "N26", "4.2", "Primary p", "primary_p", 2,
  "N27", "4.2", "Average post-treatment gap at the mean dose (SD)", "primary_gap_per_year", 2,
  "N28", "4.2", "95% CI of the gap: lower", "primary_gap_ci_low", 3,
  "N29", "4.2", "95% CI of the gap: upper", "primary_gap_ci_high", 2,
  "N30", "4.2", "Average post-treatment years accumulated", "avg_periods", 1,
  "N31", "4.2", "Joint placebo test p", "primary_pjp", 2,
  "N32", "4.2", "Joint effects test p", "primary_pje", 2,
  "N33", "4.2", "Number of placebo estimates", "n_placebos", 0,
  "N34", "4.2", "Number of post-treatment effects", "n_effects", 0,
  "N35", "4.2", "Minimum detectable gap at the mean dose (SD)", "primary_mde_per_year", 2,
  "N51", "4.3", "HSI without notices, 2020-2024: estimate", "t3_2020_without_est", 5,
  "N52", "4.3", "HSI without notices, 2020-2024: z", "t3_2020_without_z", 2,
  "N53", "4.3", "Largest |z| of the foreclosure-shift regressions (paper: below 0.8)", "shift_max_abs_z", 2,
  "N54", "4.3", "Tracts first treated in 2021", "cohort2021_switchers", 0,
  "N55", "4.3", "Share of the summed |with - without| cohort differences from the 2021 cohort (paper: almost entirely)", "cohort2021_share", 2,
  "N56", "4.3", "Equal weights: average gap per year at the mean dose (SD)", "w1_gap_per_year", 2,
  "N57", "4.3", "First-PC weights: average gap per year at the mean dose (SD)", "w2_gap_per_year", 2,
  "N58", "4.3", "Equal weights: z (paper: approximately 1.2)", "w1_z", 1,
  "N59", "4.3", "First-PC weights: z (paper: approximately 1.2)", "w2_z", 1,
  "N60", "4.3", "Omitting vacancy: z", "l6_z", 2,
  "N61", "4.3", "County-specific trends: z", "t1_z", 2,
  "N62", "4.3", "Longer window (2015-2024), without notices: z", "t3_2015_without_z", 2,
  "N63", "4.3", "Longer window (2015-2024), with notices: z", "t3_2015_with_z", 2,
  "N64", "4.3", "Dropping cost-burden and tenure metrics: z", "d3_z", 2,
  "N65", "4.3", "Trends by baseline (2020) poverty tercile: z", "t3pov_z", 2,
  "N66", "4.3", "Excluding comparison tracts adjacent to treated tracts: z", "a1_z", 2,
  "N67", "4.3", "Displacement Risk Score: z", "i4_z", 2,
  "N68", "4.3", "School-withdrawal flag's share of the summed DRS flag estimates (paper: mainly through school withdrawals)", "drs_churn_share", 2,
  "N69", "4.3", "School withdrawals, continuous measure: pre-trend (placebo) test p, 2021-2024", "churn_pretrend_p", 2,
  "N70", "4.3", "Demographic indicators (minority and education flags): z", "two_flag_z", 2,
  "N71", "5", "Detectable average gap (SD)", "primary_mde_per_year", 2,
  "N72a", "5", "|With - without notices| estimate, 2020-2024, in SEs (paper: less than one SE)", "with_without_diff_se_2020", 2,
  "N72b", "5", "|With - without notices| estimate, 2015-2024, in SEs (paper: less than one SE)", "with_without_diff_se_2015", 2)
stopifnot(all(in_text$key %in% names(R)))
in_text <- in_text |>
  mutate(value = map_dbl(key, \(k) as.numeric(R[[k]])),
         value_full = map_chr(value, \(v) format(v, digits = 15)),
         value_rounded = map2_chr(value, digits, fmt)) |>
  select(id, section, description, value_full, digits, value_rounded, key)
write_csv(in_text, file.path(out_dir, "in_text_numbers.csv"))

message("Outputs written to ", out_dir, ": table2_validation.csv, table3_estimates.csv, table_a1_sources.csv, ",
        "figure1.pdf/.png/_data.csv, in_text_numbers.csv (and supporting files).")
