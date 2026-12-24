# Load necessary libraries
library(tidyverse)
library(readxl)
library(sf)
library(tigris)

# 1. Load the raw NHPD subsidies dataset
nhpd_subsidies <- read_excel("../data/raw/subsidized/nhpd_subsidies.xlsx") |>
  rename(assisted_units = `Assisted Units`) |>
  mutate(
    start_year = suppressWarnings(as.integer(year(`Start Date`))),
    end_year = suppressWarnings(as.integer(year(`End Date`)))
  )

# 2. Fetch 2020 Maryland census tract shapefiles
md_tracts <- tracts(state = "MD", year = 2020, cb = TRUE, class = "sf") |>
  st_transform(4326) |>
  select(GEOID)

# 3. Generate the Annual Panel (2010-2024)
target_years <- 2010:2024

nhpd_annual_panel <- map_dfr(target_years, function(current_year) {

  # A. Temporal Filter
  active_this_year <- nhpd_subsidies |>
    filter(
      start_year <= current_year,
      (is.na(end_year) | end_year >= current_year)
    )
  
  # B. Deduplicate Subsidies (Maximum Overlap Assumption)
  property_level_assisted <- active_this_year |>
    group_by(`NHPD Property ID`, `Known Total Units`, Latitude, Longitude) |>
    summarize(
      max_subsidy_units = suppressWarnings(max(assisted_units, na.rm = TRUE)),
      .groups = "drop"
    ) |>
    mutate(
      estimated_assisted_units = case_when(
        is.infinite(max_subsidy_units) ~ 0,
        !is.na(`Known Total Units`) & max_subsidy_units > `Known Total Units` ~ as.numeric(`Known Total Units`),
        TRUE ~ as.numeric(max_subsidy_units)
      )
    )

  # C. Convert to spatial points
  property_spatial <- property_level_assisted |>
    filter(!is.na(Latitude) & !is.na(Longitude)) |>
    st_as_sf(coords = c("Longitude", "Latitude"), crs = 4326)
  
  # D. Spatial join and Tract Summarization
  st_join(property_spatial, md_tracts, join = st_intersects) |>
    st_drop_geometry() |>
    filter(!is.na(GEOID) & str_starts(GEOID, "24")) |>
    group_by(GEOID) |>
    summarize(
      total_subsidized_units = sum(estimated_assisted_units, na.rm = TRUE),
      .groups = "drop"
    ) |>
    mutate(year = current_year)
    
}) 

# 4. Calculate subsidized unit shares from ACS data
acs_data <- read_csv("../data/clean/acs_data.csv", col_types = cols(GEOID = "c")) |>
  select(GEOID, year, total_households) |>
  filter(str_starts(GEOID, "24"))

nhpd_annual_panel <- nhpd_annual_panel |>
  left_join(acs_data, by = c("GEOID", "year")) |>
  mutate(
    pct_subsidized_units = if_else(
      total_households > 0,
      (total_subsidized_units / total_households) * 100,
      NA_real_
    )
  ) |>
  select(GEOID, year, total_subsidized_units, pct_subsidized_units)

# 2. Load the Maryland Tract Relationship Data and identify stable pre-2020 tracts
url <- "https://www2.census.gov/geo/docs/maps-data/data/rel2020/tract/tab20_tract20_tract10_st24.txt"
dest <- "../data/raw/md_tract_relationship.txt"
if (!file.exists(dest)) download.file(url, dest)
rel <- read_delim(dest, delim = "|", col_types = cols(.default = "c"))

rel <- rel %>%
  mutate(across(starts_with("AREALAND"), as.numeric),
         # Share of the 2020 tract's area that came from this 2010 tract
         pct_of_2020 = AREALAND_PART / AREALAND_TRACT_20,
         # Share of the 2010 tract's area that went into this 2020 tract
         pct_of_2010 = AREALAND_PART / AREALAND_TRACT_10)

n_sources <- rel %>% count(GEOID_TRACT_20, name = "n_2010_sources")
n_targets <- rel %>% count(GEOID_TRACT_10, name = "n_2020_targets")

rel <- rel %>%
  left_join(n_sources, by = "GEOID_TRACT_20") %>%
  left_join(n_targets, by = "GEOID_TRACT_10")

stable_tracts <- rel %>%
  filter(n_2010_sources == 1,
         pct_of_2020 >= 0.99,
         pct_of_2010 >= 0.99) %>%
  distinct(GEOID_TRACT_20)

all_tracts_classified <- rel %>%
  group_by(GEOID_TRACT_20) %>%
  mutate(n_records = n()) %>%
  ungroup() %>%
  mutate(
    stability_class = case_when(
      GEOID_TRACT_20 %in% stable_tracts$GEOID_TRACT_20 ~ "Stable",
      n_records == 1 & pct_of_2020 >= 0.99 & pct_of_2010 >= 0.99 ~ "Minor boundary change",
      n_records > 1  & n_2010_sources > 1 & n_2020_targets == 1  ~ "Merge (many-to-one)",
      n_records > 1  & n_2010_sources == 1 & n_2020_targets > 1  ~ "Split (one-to-many)",
      TRUE                                                        ~ "Complex change"
    )
  ) %>%
  distinct(GEOID_TRACT_20, stability_class)

  # Identify switcher tracts: those whose subsidized unit count changed from the prior year, within the case study panel (2018-2022)
switchers <- nhpd_annual_panel |>
  filter(year %in% 2017:2022) |>  # include 2017 to compute the 2018 delta
  arrange(GEOID, year) |>
  group_by(GEOID) |>
  mutate(dose_change = total_subsidized_units - lag(total_subsidized_units)) |>
  ungroup() |>
  filter(year %in% 2018:2022, dose_change != 0) |>
  distinct(GEOID) |>
  pull(GEOID)

# Join against your tract stability classification
switcher_stability <- all_tracts_classified |>
  mutate(is_switcher = GEOID_TRACT_20 %in% switchers) |>
  count(is_switcher, stability_class) |>
  group_by(is_switcher) |>
  mutate(pct = n / sum(n) * 100)

print(switcher_stability)

switcher_stability_wide <- switcher_stability |>
  select(is_switcher, stability_class, n) |>
  pivot_wider(names_from = stability_class, values_from = n, values_fill = 0)

contingency_table <- as.matrix(switcher_stability_wide[,-1])
rownames(contingency_table) <- switcher_stability_wide$is_switcher

print(contingency_table)
chisq.test(contingency_table)

# 5. Save the resulting panel dataset
output_file <- "../data/clean/subsidized_data.csv"
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)
if (file.exists(output_file)) {
  file.remove(output_file)
}
write_csv(nhpd_annual_panel, output_file)
