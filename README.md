# Housing, Health, and Wealth Analyzer <!-- omit in toc -->

This repository contains code and documentation for the Housing, Health, and Wealth Analyzer project. The project aims to analyze the relationships between Housing Stability, Health Outcomes, and Wealth Accumulation across Maryland census tracts.

## Table of Contents <!-- omit in toc -->
- [Project Overview](#project-overview)
- [Project Structure](#project-structure)
- [Data Sources](#data-sources)
  - [Data Source Summary Table](#data-source-summary-table)
  - [ACS Data](#acs-data)
  - [NOI Data](#noi-data)
  - [Vacancy Data](#vacancy-data)
  - [Subsidized Housing Data](#subsidized-housing-data)
  - [School Enrollment Data](#school-enrollment-data)
  - [Health Data](#health-data)
  - [HMDA Data](#hmda-data)
  - [CRA Data](#cra-data)
- [Usage](#usage)
  - [Requirements](#requirements)
  - [Running the Scripts](#running-the-scripts)
  - [Outputs](#outputs)
    - [Known Harmless Warnings](#known-harmless-warnings)
  - [Reproducing the Paper](#reproducing-the-paper)
- [Methodological Notes](#methodological-notes)
  - [American Community Survey (ACS) Data](#american-community-survey-acs-data)
  - [Notice of Intent to Foreclose (NOI) Data](#notice-of-intent-to-foreclose-noi-data)
  - [Vacancy Data](#vacancy-data-1)
  - [Subsidized Housing Data](#subsidized-housing-data-1)
  - [School Mobility Data](#school-mobility-data)
  - [Maryland Health Data](#maryland-health-data)
  - [Lending Data](#lending-data)
  - [Index Construction](#index-construction)
- [Contact](#contact)
- [Bibliography](#bibliography)

## Project Overview
The Housing, Health, and Wealth Analyzer project is designed to operationalize the Maryland Department of Housing and Community Development's (DHCD) Housing, Health, and Wealth (HHW) framework. The framework aims to forward DHCD's mission of providing every Marylander “the opportunity to live and prosper in affordable, lovable and just communities” across three domains: Housing Stability, Health Outcomes, and Wealth Accumulation.

The primary intended users are DHCD analysts and policymakers who need to identify areas of need, track progress over time, and evaluate whether improvements in housing, health, and wealth outcomes reflect genuine gains for incumbent residents rather than displacement. Each domain index, as well as the Displacement Risk Assessment, is a composite of metrics relevant to that outcome. For example, Housing Stability includes factors like the foreclosure rate, cost burden rate, and overcrowding rates. Health Outcomes includes low birth weight rates, preventable hospitalizations, and the lead exposure rate, all of which are associated with chronic stressors from poor housing conditions. Similarly, Wealth Accumulation  measures rates of homeownership, the home appreciation rate, and the mortgage denial rate.

The Displacement Risk Assessment includes factors such as changes in minority population and education levels, which can indicate potential displacement of existing residents. The Displacement Risk Assessment is intended to identify areas at risk of gentrification and displacement, and to allow for the evaluation of whether improvements in the other indices are genuine gains for incumbent residents.

## Project Structure
The project is organized into the following directories:
- `data/`: Contains raw and processed data files used in the analysis.
- `output/`: Contains generated outputs such as tables, figures, and reports (see [Running the Scripts](#running-the-scripts) for details on what is produced).
- `renv/`: Contains the R environment and dependencies for the project.
- `scripts/`: Contains R scripts for data processing, analysis, and visualization.

## Data Sources
Note: All data sources are at the 2020 census tract level, which is the smallest geographic unit for which the HHW framework can be operationalized given data availability constraints. All data not reported at the 2020 census tract level is crosswalked to the current tract boundaries using either a household-weighted crosswalk built from the IPUMS NHGIS 2010 block group → 2020 tract crosswalk (in the case of ACS and lending data) or the USPS tract crosswalk from the HUD website (in the case of vacancy data). For this reason, data prior to 2020 may not be directly comparable to the current tract boundaries, and caution should be exercised when interpreting results from earlier years.

### Data Source Summary Table
| Source | Years Available | Geographic Unit | Access |
|--------|----------------|-----------------|--------|
| American Community Survey (ACS) 5-Year Estimates | 2010–2024 (health and wealth variables: 2015–2024) | Census tract | Public ([Census API](https://api.census.gov/data/key_signup.html); key required) |
| Notice of Intent to Foreclose (NOI) | 2022–2025 | Census tract | Public ([Maryland Open Data](https://opendata.maryland.gov/Housing/Maryland-Notices-of-Intent-to-Foreclose-by-Census-/nme2-wik5/about_data)) |
| USPS/HUD Vacancy | 2015–2025 | Census tract | Restricted — governmental and nonprofit use only ([HUD](https://www.huduser.gov/portal/datasets/usps.html)); registration required |
| Subsidized Housing (NHPD) | 2010–2025 | Property (geocoded to tract) | Public ([NHPD](https://preservationdatabase.org)) |
| School Enrollment/Mobility (MSDE) | 2009–2025 | School attendance zone (crosswalked to tract) | Public ([MSDE](https://reportcard.msde.maryland.gov/Graphs/#/DataDownloads/datadownload)) |
| Health Outcomes (MDE EnviroScreen) | 2024 only | Census tract | Public ([Maryland iMap](https://mdgeodata.md.gov/imap/rest/services/Environment/MD_EnviroScreen/MapServer)) |
| Home Mortgage Disclosure Act (HMDA) | 2018–2024 | Census tract | Public ([FFIEC](https://www.ffiec.gov/hmda/hmdaproducts.htm)) |
| Community Reinvestment Act (CRA) | 2018–2024 | Census tract | Public ([FFIEC](https://www.ffiec.gov/cra/flat-files.htm)) |
| SDAT Property Sales | 2018–2025 | Property (geocoded to tract) | Public ([Maryland SDAT](https://sdat.dat.maryland.gov/RealProperty/Pages/default.aspx)) |
| HUD Low-Income Housing Tax Credit (LIHTC) database | Through 2024 | Property | Public ([HUD](https://www.huduser.gov/portal/datasets/lihtc.html)); used only to reproduce the paper |
| CDC/ATSDR Social Vulnerability Index (SVI) | 2022 | Census tract | Public ([CDC/ATSDR](https://www.atsdr.cdc.gov/place-health/php/svi/svi-data-documentation-download.html)); used only to reproduce the paper |
| Opportunity Atlas tract outcomes | 1978–1983 birth cohorts | 2010 census tract (crosswalked to 2020) | Public ([Opportunity Insights](https://opportunityinsights.org/data/)); used only to reproduce the paper |

### ACS Data
*Years of availability:* 2010-2024 (health and wealth data only available for 2015-2024)

*Description:* The American Community Survey (ACS) is a key data source for this project, providing detailed demographic, social, economic, and housing data. Because the HHW framework relies on census tract-level data, we utilize the ACS 5-year estimates, which offer more reliable data for smaller geographic areas.

### NOI Data
*Years of availability:* 2022-2025

*Description:* The Notice of Intent to Foreclose (NOI) data is sourced from the Maryland Department of Labor. This administrative dataset provides information on foreclosure activity at the census tract level. However, due to privacy concerns, some NOI counts are suppressed in the data, which requires imputation methods to estimate the missing values for a comprehensive analysis. 

### Vacancy Data
*Years of availability:* 2015-2025

*Description:* The vacancy data is sourced from a partnership between the United States Postal Service (USPS) and the Department of Housing and Urban Development (HUD). This dataset provides information on residential vacancies at the census tract level, which is a critical component of the Housing Stability Index. The data is updated quarterly; the pipeline uses one file per year. Prior to 2023, data was reported according to 2010 census tract boundaries, requiring a crosswalk to align with current tract boundaries for analysis.

### Subsidized Housing Data
*Years of availability:* 2010-2025

*Description:* The subsidized housing data is sourced from the National Housing Preservation Database (NHPD) which draws from a variety of administrative datasets, including the HUD Picture of Subsidized Households. This dataset provides information on the number of subsidized housing units at the census tract level.

### School Enrollment Data
*Years of availability:* 2009-2025
*Description:* The school enrollment data is sourced from the Maryland State Department of Education (MSDE) and provides information on the number of students who annually enter and withdraw from public schools at the census tract level. Since school attendance boundaries do not align with census tract boundaries, the data is crosswalked to the 2020 census tract level using a weighted average based on the proportion of area inside each school boundary that is contained by each census tract.

### Health Data
*Years of availability:* 2024
*Description:* The health data is sourced from the Maryland Department of the Environment and provides information on low birth weight, asthma, and myocardial infarction rates at the census tract level. This data is used to construct a snapshot of the Health Outcomes Index, which in the future will be expanded to multiple years of data as it becomes available.

### HMDA Data
*Years of availability:* 2018-2024
*Description:* The Home Mortgage Disclosure Act (HMDA) data is sourced from the Federal Financial Institutions Examination Council (FFIEC) and provides information on mortgage origination and denial rates at the census tract level. Prior to 2022, HMDA data is reported according to 2010 census tract boundaries, requiring a crosswalk to align with current tract boundaries for analysis.

### CRA Data
*Years of availability:* 2018-2024
*Description:* The Community Reinvestment Act (CRA) data is sourced from the Federal Financial Institutions Examination Council (FFIEC) and provides information on small business lending activity at the census tract level. Prior to 2022, CRA data is reported according to 2010 census tract boundaries, requiring a crosswalk to align with current tract boundaries for analysis.

## Usage

### Requirements
To run the scripts in this repository, you will need the following software, packages, and data:
- R (version 4.0 or higher; developed and tested on R 4.6.0)
- All packages listed in the `renv.lock` file (use `renv::restore()` to install them)
  - **Note:** The `sf` package requires system-level geospatial libraries (GDAL, GEOS, PROJ). On Ubuntu/Debian, install these first with `sudo apt-get install libgdal-dev libgeos-dev libproj-dev`. On macOS, use `brew install gdal`. On Windows, the CRAN binary for `sf` typically bundles these dependencies.
- A key for the Census API to access ACS data (register at [Census Bureau's website](https://api.census.gov/data/key_signup.html)), pasted into a file named `census.key` in the root directory of the project or set as the `CENSUS_API_KEY` environment variable.
- A token for the Socrata API to access SDAT data (register at [Socrata's website](https://support.socrata.com/hc/en-us/articles/210138558-Generating-App-Tokens-and-API-Keys)), pasted into a file named `socrata.key` in the root directory of the project.
- USPS/HUD vacancy data:
  - Available to registered users at [HUD's website](https://www.huduser.gov/portal/datasets/usps.html) for governmental and nonprofit use.
  - Must be named according to the format `usps_vac_YYYY.dbf` and placed in the `data/raw/vacancy/` directory.
- Rural-Urban Commuting Area (RUCA) codes:
  - Download the latest RUCA codes from the [USDA's website](https://www.ers.usda.gov/data-products/rural-urban-commuting-area-codes/) and save the file as `ruca_codes.csv` in the `data/raw/vacancy` directory.
- USPS tract crosswalks:
  - Download the "2010-2020" USPS tract crosswalks for 2015–2019 from the [HUD website](https://www.huduser.gov/portal/datasets/census_tract_crosswalk.html) and save each as `tract_crosswalk_YYYY.xlsx` in the `data/raw/vacancy` directory (the 2019 file is also used for 2020–2022).
- NHGIS block group crosswalk:
  - Download the IPUMS NHGIS 2010 block group → 2020 tract crosswalk for Maryland from [NHGIS](https://www.nhgis.org/geographic-crosswalks) and save it as `nhgis_bg2010_tr2020_24.csv` in the `data/raw/` directory.
- National Housing Preservation Database (NHPD) subsidized housing data:
  - Download the latest NHPD data from the [NHPD website](https://preservationdatabase.org) ("All Subsidies") and save the file as `nhpd_subsidies.xlsx` in the `data/raw/subsidized/` directory.
- Maryland State Department of Education (MSDE) school enrollment data:
  - Download the student mobility data from the [MSDE website](https://reportcard.msde.maryland.gov/Graphs/#/DataDownloads/datadownload) for each year and save the files as `Student_Mobility_YYYY.csv` in the `data/raw/msde/` directory.
- Community Reinvestment Act (CRA) data:
  - Download the CRA data from the [FFIEC website](https://www.ffiec.gov/cra/flat-files.htm) for each year and save the files as `cra_data_YYYY.zip` in the `data/raw/lending/` directory.
- Only to reproduce the paper (see [Reproducing the Paper](#reproducing-the-paper)):
  - CDC/ATSDR SVI 2022 for Maryland census tracts (CSV) from the [CDC/ATSDR website](https://www.atsdr.cdc.gov/place-health/php/svi/svi-data-documentation-download.html), saved as `data/raw/validation/svi/svi_2022_maryland_tract.csv`.
  - The Opportunity Atlas "All Outcomes by Census Tract, Race, Gender and Parental Income Percentile" simple file from [Opportunity Insights](https://opportunityinsights.org/data/), saved as `data/raw/validation/opportunity_atlas/tract_outcomes_simple.csv`.
  - The HUD LIHTC database for Maryland from [HUD](https://www.huduser.gov/portal/datasets/lihtc.html), saved as `data/raw/lihtc/lihtc_md_hud_arcgis.csv`.

### Running the Scripts

1. Clone the repository to your local machine.
2. Ensure that you have acquired a Census API key and all required data files are downloaded and placed in the appropriate directories as specified above.
3. Open the R project file (`housing_health_wealth.Rproj`) in RStudio or your preferred R environment.
4. Run the scripts in the following order:
   - `scripts/01_acs_pull.R`: Pulls and processes ACS data for the relevant years.
   - `scripts/02_noi_pull.R`: Pulls and processes NOI data, including imputation for suppressed values.
   - `scripts/03_vacancy_pull.R`: Pulls and processes USPS/HUD vacancy data, including crosswalking to current census tract boundaries.
   - `scripts/04_subsidized_pull.R`: Pulls and processes NHPD subsidized housing data, including crosswalking to current census tract boundaries.
   - `scripts/05_mobility_pull.R`: Pulls and processes MSDE student mobility data, including crosswalking to current census tract boundaries.
   - `scripts/06_health_pull.R`: Pulls and processes health outcome data, including low birth weight, asthma, and myocardial infarction rates.
   - `scripts/07_lending_pull.R`: Pulls and processes lending data, including mortgage origination rates and small business loan activity, and crosswalks pre-2022 data to current census tract boundaries.
   - `scripts/08_property_pull.R`: Pulls and processes property sales data from the Maryland Department of Assessments and Taxation (SDAT), including geocoding to current census tract boundaries.
   - `scripts/09_merge_data.R`: Merges all processed datasets into a single analytical dataset for further analysis and index construction, and marks designated Just Communities.
   - `scripts/10_calculate_index.R`: Calculates the Housing Stability Index (HSI), Health Outcomes Index (HOI), Wealth Accumulation Index (WAI), and Displacement Risk Assessment.
   - `scripts/11_visualize_data.R`: Creates visualizations of the HSI over time and across census tracts.
   - `scripts/12_replicate_results.R`: Runs scripts 01 to 10 and reproduces the tables, figure and in-text numbers of the accompanying paper (see [Reproducing the Paper](#reproducing-the-paper)).
5. These may be run together (excluding `scripts/08_property_pull.R`) from the `scripts/run_all.R` script, which will execute all the above scripts in order. Note that this may take some time (approximately 10 minutes) to run, and may need to be repeated if you lose internet connection.
6. Note that `scripts/08_property_pull.R` is not included in the `run_all.R` script because it takes substantially longer to run (approximately 20 minutes) due to processing nearly 2.5 million property records. It is recommended to run this script first to cache the property data, and then run the other scripts in order. If you have already run `scripts/08_property_pull.R` and cached the property data, you can skip this step and run the other scripts in order.

### Outputs

After running the scripts, processed data will be saved in `data/clean/` and the following outputs will be saved in `output/`:
* `output/housing_dashboard.html`: An interactive HTML dashboard visualizing the Housing Stability Index (HSI), Health Outcome Index (HOI), and Wealth Accumulation Index (WAI) across Maryland census tracts, with warning flags based on the Displacement Risk Assessment.

#### Known Harmless Warnings
 
The following warnings are expected and can be safely ignored:
 
| Script | Warning | Cause |
|--------|---------|-------|
| `01_acs_pull.R` | `incomplete final line found on '../census.key'` | Missing newline at end of key file |
| `02_noi_pull.R` | `There were 50 or more warnings` | NOI data unavailable prior to 2022 |
| `05_mobility_pull.R` | `attribute variables are assumed to be spatially constant` / `There were 2 warnings in 'mutate()'` | State and county-wide data is ignored during tract crosswalk |
| `07_lending_pull.R` | `One or more parsing issues` / `There were 14 warnings in 'mutate()'` / `Detected an unexpected many-to-many relationship` / `There were 6412 warnings in 'mutate()'`| Related to issues with the CRA data file formatting |
| `10_calculate_index.R` | `There were 34 warnings in 'mutate()'` | Missing values in NOI data |
| `11_visualize_data.R` | `sf layer has inconsistent datum` | Slight CRS mismatch between Maryland boundary and tract shapefiles; does not affect outputs |
 
If you encounter errors beyond these, check that all required data files are present and correctly named, and that your Census and Socrata API keys are valid.

### Reproducing the Paper

`scripts/12_replicate_results.R` reproduces every table, figure and in-text number in the accompanying paper. It writes them to `output/replication/`.

#### Running the replication <!-- omit in toc -->

Run the script from the repository root:

```
Rscript --no-init-file scripts/12_replicate_results.R
```

- **Software.** R 4.6.0 with the packages in `renv.lock`, installed in the library you run with. `--no-init-file` keeps the project `.Rprofile` from activating a different library.
- **Data.** The inputs listed under [Requirements](#requirements), and the keys in `census.key` and `socrata.key`.
- **Run time.** The pipeline takes about 40 minutes on the first run because of the downloads; the estimates take about 30 minutes.
- **Randomness.** Only the bootstrap (2,000 resamples) is random. The seed is set to 20261203 in every process.

The script runs in three stages:

1. **Pipeline.** Scripts `01` to `10` run in order, each in its own clean R process. `11_visualize_data.R` is not run, because no reported number depends on it. Set `HHW_SKIP_PIPELINE=1` to skip this stage and use the existing `data/clean/` files.
2. **Analysis.** This stage builds:
   - the treatment: new NHPD properties per 1,000 base-year households
   - the HSI from `10_calculate_index.R` and, as a specification check, the same index without foreclosure notices
   - the difference-in-differences estimates (`DIDmultiplegtDYN`), each fitted in its own R process
   - the validation statistics
   - the PCA loadings
3. **Outputs.** This stage writes the files listed in the table below.

#### Network access and caching <!-- omit in toc -->

The first run downloads the following data:

| Data | Script |
|---|---|
| ACS and 2010 decennial data from the Census API | 01, 05 |
| NOI data from Maryland Open Data | 02 |
| TIGER/Line tract boundaries | 04, 08, 12 |
| ENOUGH Act school zones and EnviroScreen data from Maryland ArcGIS services | 05, 06 |
| HMDA data for 2018–2024 from the FFIEC | 07 |
| SDAT property data | 08 |
| Housing designated areas | 09 |

Every response is cached in `data/raw/replication_cache/`, or in the folder named by `HHW_CACHE_DIR`. A rerun needs no network access, although `08_property_pull.R` still requires `socrata.key` to be present.

#### Data availability <!-- omit in toc -->

The repository does not include the following inputs, which must be obtained from their providers:

- **NHPD:** registration is required, and the terms of use prohibit redistribution.
- **HUD/USPS vacancy files:** licensed to registered governmental and nonprofit users only.
- **IPUMS NHGIS crosswalk:** IPUMS terms ask users not to redistribute it.
- **SVI and Opportunity Atlas files:** public, but third-party, so they are not included either.

All other sources are public, and the pipeline rebuilds them.

#### Results and output files <!-- omit in toc -->

All files are in `output/replication/`.

- **Tables.** Each table file has a `row` column, numbered in the paper's order.
- **In-text numbers.** Each row of `in_text_numbers.csv` carries its `id` and the paper section. It gives the value at full precision (`value_full`) and at the paper's rounding (`value_rounded`; `digits` is the number of decimal places, negative for tens and hundreds).
- **Statements without a number.** Where the paper states a result in words (for example "about as well as poverty or income alone"), the row reports the statistic behind the statement.

| Paper item | Description | Output file | Row |
|---|---|---|---|
| Table 1 | Structure of the indices (reports no numbers; its metrics are the rows of Table A1) | `table_a1_sources.csv` | rows 1–25 |
| Table 2 | Correlation with the CDC Social Vulnerability Index: HSI, HOI, WAI | `table2_validation.csv` | rows 1–3 |
| Table 2 | Correlation with Opportunity Atlas income mobility: HSI, HOI, WAI | `table2_validation.csv` | rows 4–6 |
| Table 2 | 2022 HSI and 2023–24 foreclosure notices (partial r, within counties) | `table2_validation.csv` | row 7 |
| Table 2 | HSI correlation between non-overlapping releases | `table2_validation.csv` | row 8 |
| Table 2 | Change in HSI and change in foreclosure notices | `table2_validation.csv` | row 9 |
| Table 3 | HSI with foreclosure notices (primary), 2020–2024 | `table3_estimates.csv` | row 1 |
| Table 3 | HSI without foreclosure notices, 2020–2024 | `table3_estimates.csv` | row 2 |
| Table 3 | HSI with foreclosure notices, 2015–2024 | `table3_estimates.csv` | row 3 |
| Table 3 | HSI without foreclosure notices, 2015–2024 | `table3_estimates.csv` | row 4 |
| Table A1 | Metric definitions and sources: the paper's source beside the pipeline variable and the sources the code uses | `table_a1_sources.csv` | rows 1–25 |
| Figure 1 | Dynamic effects and placebos at the mean dose, with 95% CIs | `figure1.pdf`, `figure1.png`; data in `figure1_data.csv` | one row per event time (−2 to 4) |
| Figure 1 note | Treated tracts at years 1–4 | `figure1_data.csv` | `switchers`, event times 1–4 |
| Figure 1 note | Mean dose; joint placebo and joint effects tests | `in_text_numbers.csv` | `N19`, `N31`, `N32` |
| Abstract | Average post-treatment gap at the mean dose (SD) | `in_text_numbers.csv` | `N01` |
| Section 2.1 | Census tracts in the estimation sample (paper: roughly 1,400) | `in_text_numbers.csv` | `N02` |
| Section 2.1 | Winsorising: lower quantile | `in_text_numbers.csv` | `N03a` |
| Section 2.1 | Winsorising: upper quantile | `in_text_numbers.csv` | `N03b` |
| Section 2.1 | Lowest first-component PCA loading among retained metrics (paper: threshold 0.3; all loadings in pca_loadings.csv) | `in_text_numbers.csv` | `N04` |
| Section 2.1 | Tract-years dropped with this many or more missing metrics | `in_text_numbers.csv` | `N05` |
| Section 2.1 | Tract-years dropped with fewer than this many households | `in_text_numbers.csv` | `N06` |
| Section 2.4 | HSI correlation between non-overlapping releases (2019 vs 2024) | `in_text_numbers.csv` | `N14` |
| Section 2.4 | Correlation of change in HSI and change in notices, 2022-2024 | `in_text_numbers.csv` | `N15` |
| Section 2.4 | HSI minus poverty, |partial r| with notices: bootstrap 95% CI, lower (paper: about as well as poverty) | `in_text_numbers.csv` | `N16a` |
| Section 2.4 | HSI minus poverty, |partial r| with notices: bootstrap 95% CI, upper | `in_text_numbers.csv` | `N16b` |
| Section 2.4 | HSI minus income, |partial r| with notices: bootstrap 95% CI, lower (paper: about as well as income) | `in_text_numbers.csv` | `N16c` |
| Section 2.4 | HSI minus income, |partial r| with notices: bootstrap 95% CI, upper | `in_text_numbers.csv` | `N16d` |
| Section 3.2 | Measured effects as a share of true effects (horizon-weighted l/5) | `in_text_numbers.csv` | `N17` |
| Section 4.1 | Share of LIHTC properties first subsidised from 2018 whose NHPD start year equals the placed-in-service year | `in_text_numbers.csv` | `N18` |
| Section 4.1 | Mean dose among treated tracts (units per 1,000 households) | `in_text_numbers.csv` | `N19` |
| Section 4.1 | Standard deviation of the dose | `in_text_numbers.csv` | `N20` |
| Section 4.1 | Treated tracts | `in_text_numbers.csv` | `N21` |
| Section 4.1 | Comparison tracts | `in_text_numbers.csv` | `N22` |
| Section 4.1 | New tenants as a share of households at the mean dose (percent) | `in_text_numbers.csv` | `N23` |
| Section 4.2 | Primary estimate per unit | `in_text_numbers.csv` | `N24` |
| Section 4.2 | Primary z | `in_text_numbers.csv` | `N25` |
| Section 4.2 | Primary p | `in_text_numbers.csv` | `N26` |
| Section 4.2 | Average post-treatment gap at the mean dose (SD) | `in_text_numbers.csv` | `N27` |
| Section 4.2 | 95% CI of the gap: lower | `in_text_numbers.csv` | `N28` |
| Section 4.2 | 95% CI of the gap: upper | `in_text_numbers.csv` | `N29` |
| Section 4.2 | Average post-treatment years accumulated | `in_text_numbers.csv` | `N30` |
| Section 4.2 | Joint placebo test p | `in_text_numbers.csv` | `N31` |
| Section 4.2 | Joint effects test p | `in_text_numbers.csv` | `N32` |
| Section 4.2 | Number of placebo estimates | `in_text_numbers.csv` | `N33` |
| Section 4.2 | Number of post-treatment effects | `in_text_numbers.csv` | `N34` |
| Section 4.2 | Minimum detectable gap at the mean dose (SD) | `in_text_numbers.csv` | `N35` |
| Section 4.3 | HSI without notices, 2020-2024: estimate | `in_text_numbers.csv` | `N51` |
| Section 4.3 | HSI without notices, 2020-2024: z | `in_text_numbers.csv` | `N52` |
| Section 4.3 | Largest |z| of the foreclosure-shift regressions (paper: below 0.8) | `in_text_numbers.csv` | `N53` |
| Section 4.3 | Tracts first treated in 2021 | `in_text_numbers.csv` | `N54` |
| Section 4.3 | Share of the summed |with - without| cohort differences from the 2021 cohort (paper: almost entirely) | `in_text_numbers.csv` | `N55` |
| Section 4.3 | Equal weights: average gap per year at the mean dose (SD) | `in_text_numbers.csv` | `N56` |
| Section 4.3 | First-PC weights: average gap per year at the mean dose (SD) | `in_text_numbers.csv` | `N57` |
| Section 4.3 | Equal weights: z (paper: approximately 1.2) | `in_text_numbers.csv` | `N58` |
| Section 4.3 | First-PC weights: z (paper: approximately 1.2) | `in_text_numbers.csv` | `N59` |
| Section 4.3 | Omitting vacancy: z | `in_text_numbers.csv` | `N60` |
| Section 4.3 | County-specific trends: z | `in_text_numbers.csv` | `N61` |
| Section 4.3 | Longer window (2015-2024), without notices: z | `in_text_numbers.csv` | `N62` |
| Section 4.3 | Longer window (2015-2024), with notices: z | `in_text_numbers.csv` | `N63` |
| Section 4.3 | Dropping cost-burden and tenure metrics: z | `in_text_numbers.csv` | `N64` |
| Section 4.3 | Trends by baseline (2020) poverty tercile: z | `in_text_numbers.csv` | `N65` |
| Section 4.3 | Excluding comparison tracts adjacent to treated tracts: z | `in_text_numbers.csv` | `N66` |
| Section 4.3 | Displacement Risk Score: z | `in_text_numbers.csv` | `N67` |
| Section 4.3 | School-withdrawal flag's share of the summed DRS flag estimates (paper: mainly through school withdrawals) | `in_text_numbers.csv` | `N68` |
| Section 4.3 | School withdrawals, continuous measure: pre-trend (placebo) test p, 2021-2024 | `in_text_numbers.csv` | `N69` |
| Section 4.3 | Demographic indicators (minority and education flags): z | `in_text_numbers.csv` | `N70` |
| Section 5 | Detectable average gap (SD) | `in_text_numbers.csv` | `N71` |
| Section 5 | |With - without notices| estimate, 2020-2024, in SEs (paper: less than one SE) | `in_text_numbers.csv` | `N72a` |
| Section 5 | |With - without notices| estimate, 2015-2024, in SEs (paper: less than one SE) | `in_text_numbers.csv` | `N72b` |

Supporting files, also in `output/replication/`:

| File | Contents |
|---|---|
| `estimates.csv` | Every model fit (estimate, SE, z, p, joint tests, average post-treatment periods) |
| `pca_loadings.csv` | First-component PCA loadings by index (supports `N04`) |
| `prediction_benchmark.csv` | Poverty and income bootstrap (supports `N16a`–`N16d`) |
| `shift_regressions.csv`, `shift_cohorts.csv` | Foreclosure-shift diagnostics (supports `N53`–`N55`) |
| `panel_*.rds`, `fits/` | Analysis panels and saved fits |

## Methodological Notes
This section provides additional context and explanations for the methods used in the analysis, including data processing, index construction, and visualization techniques. It is intended to help users understand the rationale behind the choices made in the analysis and to facilitate reproducibility of the results.

### American Community Survey (ACS) Data

#### Geographic Harmonization (2010 → 2020 Census Tracts) <!-- omit in toc -->
Since tract boundaries changed between 2010 and 2020, pre-2020 ACS data is mapped to 2020 geographies with household weights. The IPUMS NHGIS crosswalk gives, for each 2010 block group, the share of its households in each 2020 tract; weighting those shares by the block groups' 2010 Census households (SF1 H003002) gives the share of each 2010 tract's households that falls in each 2020 tract. Splits, merges, and boundary slivers are all handled the same way, and every 2020 tract receives pre-2020 data. The script writes `data/clean/tract_crosswalk_2010_2020_hh.csv` (the weights, reused for lending data) and `data/clean/acs_crosswalk_quality.csv` (for each 2020 tract, the number of 2010 source tracts and the share of households supplied by the largest one).

#### Allocating Counts and Medians <!-- omit in toc -->
Count variables are allocated to 2020 tracts with the household weights and summed. Medians (median tenure year and median household income) are household-weighted means of the source tracts' medians. Building-age bins are allocated as counts before the median year built is computed.

#### Building Age Estimation <!-- omit in toc -->
The ACS reports year-built as binned counts, not a continuous variable, and the bin definitions changed across survey years (2010–2014 use one schema, 2015+ use another). A linear interpolation function estimates the median year built from whichever bin schema applies. The resulting median is then converted to an age by subtracting from the survey year.

#### Data Suppression and Reliability Filters <!-- omit in toc -->
Several filters guard against unreliable estimates. Tracts with fewer than 50 households, or where households are missing entirely, have all rate and median variables set to NA. Tracts where more than half of units are group quarters housing (dorms, prisons, barracks, etc.) are similarly suppressed, since standard housing metrics aren't meaningful there. Tracts with more than a third of vacant units classified as seasonal are flagged. Median tenure values outside a plausible range (below 1900 or above the survey year) are treated as suppressed Census codes and set to NA.

#### Derived Variables <!-- omit in toc -->
Cost burden rates are calculated separately for renters, mortgaged owners, and non-mortgaged owners, excluding households that didn't compute housing costs. Owner counts come from table B25081 (mortgage status): `total_owners` (B25081_001, all owner-occupied units), `total_owners_m` (B25081_002, units with a mortgage), and `total_owners_no_mortgage` (the difference). Overcrowding is split into moderate (1.01–1.50 persons per room) and severe (above 1.50). Demographic change variables—shifts in minority share and bachelor's degree attainment—are computed as five-year percentage point changes, and are only available from 2015 onward given the need for a lagged value.

### Notice of Intent to Foreclose (NOI) Data

#### Imputation of Suppressed Values <!-- omit in toc -->
Because Maryland suppresses tract-level counts of 1–9 to protect privacy, many tracts have missing values. To address this, a proportional allocation method was used: the difference between the statewide NOI total (sourced from the Maryland Department of Labor Foreclosure Data Tracker) and the sum of all observed tract counts was computed for each year, yielding a "missing" statewide count. This remainder was then redistributed to suppressed tracts in proportion to each tract's ACS mortgaged-homeowner count (B25081_002). Because suppressed values by definition fall between 1 and 9, all imputed values were capped at 9. The resulting rate, `noi_per_1000_owners`, is NOIs per 1,000 owner-occupied units with a mortgage.

### Vacancy Data

#### Geographic Harmonization (2010 → 2020 Census Tracts) <!-- omit in toc -->
Since USPS files span 2015–2025 across different Census tract vintages, each year's data is crosswalked to 2020 tract boundaries using residential ratio weights. Years 2019–2022 share the 2019 crosswalk; 2015–2018 each have their own, and the script stops if a pre-2023 year has no crosswalk. Data from 2023 onward passes through unchanged, as it already aligns with 2020 boundaries.

#### Years Without ACS Data <!-- omit in toc -->
The vacancy rate requires same-year ACS estimates (urban tracts are calibrated to ACS; other tracts use the ACS rate), so USPS years without an ACS release (currently 2025) are dropped from the clean output.

#### Urban/Non-Urban Calibration <!-- omit in toc -->
Urban tracts (RUCA code 1) show strong USPS-ACS correlation (r = 0.767) and use calibrated USPS rates, preserving annual frequency. Non-urban tracts show poor agreement (r < 0.45), so they fall back to ACS vacancy estimates instead.

For urban tracts, USPS rates are linearly calibrated to ACS rates year-by-year via OLS (regressing ACS rate on USPS rate). This corrects for USPS's systematic undercounting relative to ACS. The calibration was validated with leave-one-year-out cross-validation, achieving a 27% RMSE improvement with stable slope estimates (CV = 13.4%).

#### Exclusion of Highly Seasonal Tracts <!-- omit in toc -->
Tracts with more than 33% of vacant units classified as seasonal are excluded from the analysis, as seasonal occupancy patterns make vacancy rates uninterpretable in those areas.

### Subsidized Housing Data

#### Panel Construction <!-- omit in toc -->
Subsidized housing data comes from the National Housing Preservation Database (NHPD). An annual panel spanning 2010–2024 is constructed by filtering properties to those with an active subsidy in each given year—meaning their recorded start date falls on or before that year and their end date, if known, has not yet passed. Properties with no end date are assumed to remain active.

Because a single property can carry multiple overlapping subsidies, counts are deduplicated at the property level by taking the maximum assisted-unit figure across all active subsidies (the maximum overlap assumption). To handle data quality issues, any deduplicated figure that exceeds a property's known total unit count is capped at that total, and properties with no valid unit count are assigned zero.

#### Spatial Crosswalk to Census Tracts <!-- omit in toc -->

Properties are then geocoded to 2020 Maryland census tracts using a point-in-polygon spatial join, and assisted units are summed to the tract level for each year. Finally, tract-level subsidized unit counts are divided by total household counts drawn from the American Community Survey (ACS) to produce an annual share of subsidized units per tract.

#### Treatment Definition for Impact Estimates <!-- omit in toc -->
The difference-in-differences estimates in `scripts/12_replicate_results.R` use new subsidized properties as the treatment. Each NHPD property counts once: its start year is the earliest Start Date across its subsidies, and its units are the maximum assisted units across them. A property is new if its first subsidy starts in or after the first year of the estimation window. That year is 2020 for the main estimates and 2015 for the longer window. The displacement outcomes use 2018, with a 2021–2024 window from which tracts treated in 2018–2020 are dropped. A tract's treatment dose in a year is the new properties' units starting that year per 1,000 households in the tract in the window's first year (ACS); the dose is zero in other years.

### School Mobility Data

#### Spatial Crosswalk to Census Tracts <!-- omit in toc -->
Since census block groups (which make up census tracts) and school attendance zones overlap arbitrarily, the script intersects the two layers and computes an area ratio for each block group–zone pair. This ratio is used to apportion block group population into each school's attendance zone, assuming uniform population density within block groups. Then, for each year, the rate of students withdrawing from each school is aggregated to the census tract level by summing across all attendance zones that intersect a given tract, weighted by the area ratio.

#### Handling of Suppressed Values <!-- omit in toc -->
The raw MSDE enrollment data suppresses small values using symbols (`<= 5.0`, `*`) and flags extremes (`> 95.0`). The script applies a conservative substitution of 5% for suppressed low values and 95% for extreme high values, rather than dropping or imputing those records.

### Maryland Health Data

#### Limitations <!-- omit in toc -->
Currently, data on low birth weight, asthma, and myocardial infarction is only available for 2024. As additional years of data become available, the Health Outcomes Index will be expanded to include multiple years of data, but for now the index functions as a snapshot and proof of concept for the HHW framework.

### Lending Data

#### Geographic Harmonization (2010 → 2020 Census Tracts) <!-- omit in toc -->
HMDA and CRA records are on 2010 tracts before 2022. Each such record is split across 2020 tracts using the household-weighted crosswalk written by `01_acs_pull.R`, so counts and amounts are weighted sums and the median loan-to-value ratio is a weighted median. Records from 2022 onward are already on 2020 tracts.

#### Data Cleaning and Filtering <!-- omit in toc -->
HMDA records are pulled year-by-year from the CFPB's data browser API, filtered to Maryland, with census tract codes zero-padded to 11 digits. CRA aggregate small-business lending data (table A11) are read from fixed-width `.dat` files extracted from yearly zip archives, with positions mapped to fields like loan type, tract, and loan counts/amounts by size category. All rate denominators come from ACS total household counts joined by tract and year; tracts/years with missing or zero household counts are coded as missing rather than zero to avoid spurious rates, while missing loan counts (no HMDA/CRA records for a tract-year) are treated as zero loans.

### Index Construction

#### Housing Stability Index (HSI) <!-- omit in toc -->
The HSI is a composite index (higher = more stable) built from three sub-domains, which were selected based on a Principal Component Analysis (PCA) of the input metrics:

* Household Strain — averages cost burden rate, severe cost burden rate, and median tenure
* Overcrowding — averages overcrowding and severe overcrowding rates
* Market Distress — averages the vacancy rate and the rate of Notices of Intent to Foreclose (NOI) per 1,000 mortgaged owners

First, every metric is winsorized at the 1st and 99th percentiles within year to reduce the influence of extreme outliers. Each input is then converted to a z-score within year, with directionally negative indicators (e.g. cost burden) inverted so that higher always means better. The HSI uses hierarchical equal weighting: each sub-domain is the mean of its inputs, and the HSI (`hsi_score`) is the mean of the three sub-domains. Tracts missing 3 or more of the 7 inputs are excluded (score set to NA). NOI data begin in 2022, so before then Market Distress rests on the vacancy rate alone. The HSI is then expressed as a within-year z-score (`hsi_z`), a percentile rank, and a 0–100 min-max score (`idx_hsi_score`).

#### Wealth Accumulation Index (WAI) <!-- omit in toc -->
The WAI is a composite index (higher = more wealth) built from three sub-domains, which were selected based on a Principal Component Analysis (PCA) of the input metrics:

* Economic Stability — averages the homeownership rate, median income, the poverty rate, and the unemployment rate
* Housing Assets — averages the median home sale price and appreciation rate
* Capital Access — averages the small business loan rate and loan amount per household

First, every metric is winsorized at the 1st and 99th percentiles within year to reduce the influence of extreme outliers. Each input is then converted to a z-score within year, with directionally negative indicators (e.g. poverty) inverted so that higher always means better. The WAI uses hierarchical equal weighting: each sub-domain is the mean of its available inputs, and the WAI (`wealth_score`) is the mean of the available sub-domains (1/3 each, reweighted when one is missing). At least two of the three sub-domains must be present; otherwise the score is NA. The WAI is then expressed as a within-year z-score (`wealth_z`), a percentile rank, and a 0–100 min-max score (`idx_wealth_score`).

#### Health Outcomes Index (HOI) <!-- omit in toc -->
The HOI is a composite index that averages the percentile ranks of five indicators:

* Uninsured rate
* Pre-1980 housing stock (a proxy for lead exposure)
* Low birth weight
* Asthma
* Myocardial infarction

The composite is inverted (subtracted from 100) so that higher scores reflect better health outcomes. Tracts missing 3 or more of the five metrics are excluded. A final percentile rank across all tracts produces the HOI score.

#### Displacement Risk Assessment <!-- omit in toc -->
Each tract receives a score of 0–3 based on three demographic shift signals, computed as within-year z-scores:
Signal                              | Threshold      | Score
---                                 | ---            | ---
Minority population change          | z-score < -0.5 | 1
Bachelor's degree attainment change | z-score > 0.5  | 1
School withdrawal rate change       | z-score > 1    | 1

Scores map to risk categories: 0 → Stable, 1 → Low, 2 → Moderate, 3 → Severe. Missing values in the demographic change variables are treated as non-qualifying (coalesced to 0) rather than propagated as NA.

## Contact

This project is maintained by the Division of Just Communities at the Maryland Department of Housing and Community Development. For questions about the methodology, data access, or to report issues, contact Scott Pawley at his [LinkedIn profile](https://www.linkedin.com/in/scott-pawley/), the team at the Just Communities [website](https://dhcd.maryland.gov/Just-Communities/Pages/default.aspx), or open an issue in this repository.

## Bibliography

Federal Financial Institutions Examination Council. (2026). *Home Mortgage Disclosure Act (HMDA) Data* [Data set]. https://www.ffiec.gov/hmda

Federal Financial Institutions Examination Council. (2026). *Community Reinvestment Act (CRA) Data* [Data set]. https://www.ffiec.gov/cra/flat-files.htm

Maryland Department of the Environment. (2026). *MD EnviroScreen* [Data set]. https://mdgeodata.md.gov/imap/rest/services/Environment/MD_EnviroScreen/MapServer

Maryland Department of Labor. (2026). *Maryland Notices of Intent to Foreclose by Census Tract* [Data set]. https://opendata.maryland.gov/Housing/Maryland-Notices-of-Intent-to-Foreclose-by-Census-/nme2-wik5/about_data

Maryland State Department of Education. (2026). *Student Mobility Data* [Data set]. https://reportcard.msde.maryland.gov/Graphs/#/DataDownloads/datadownload

Maryland State Department of Assessments and Taxation. (2026). *Real Property Data* [Data set]. https://sdat.dat.maryland.gov/RealProperty/Pages/default.aspx

Public and Affordable Housing Research Corporation & National Low Income Housing Coalition. (2026). *National Housing Preservation Database* [Data set]. https://preservationdatabase.org

Centers for Disease Control and Prevention / Agency for Toxic Substances and Disease Registry. (2024). *CDC/ATSDR Social Vulnerability Index 2022* [Data set]. https://www.atsdr.cdc.gov/place-health/php/svi/svi-data-documentation-download.html

Chetty, R., Friedman, J. N., Hendren, N., Jones, M. R., & Porter, S. R. (2018). *The Opportunity Atlas: Mapping the Childhood Roots of Social Mobility* (NBER Working Paper No. 25147). National Bureau of Economic Research. https://doi.org/10.3386/w25147

Schroeder, J., Van Riper, D., Manson, S., Knowles, K., Kugler, T., Roberts, F., & Ruggles, S. (2025). *IPUMS National Historical Geographic Information System: Version 20.0* [Data set]. http://doi.org/10.18128/D050.V20.0 

U.S. Census Bureau. (2010–2024). *American Community Survey 5-Year Estimates* [Data set]. U.S. Department of Commerce. https://www.data.census.gov

U.S. Department of Agriculture, Economic Research Service. (2026). *Rural-Urban Commuting Area Codes* [Data set]. https://www.ers.usda.gov/data-products/rural-urban-commuting-area-codes/

U.S. Department of Housing and Urban Development. (2026). *HUD Aggregated USPS administrative data on address vacancies (2008–2025)* [Data set]. Office of Policy Development and Research. https://www.huduser.gov/portal/datasets/usps.html

U.S. Department of Housing and Urban Development. (2026). *Low-Income Housing Tax Credit (LIHTC) Database* [Data set]. Office of Policy Development and Research. https://www.huduser.gov/portal/datasets/lihtc.html

U.S. Department of Housing and Urban Development. (2019). *2010-2020 HUD USPS Tract Crosswalk* [Data set]. Office of Policy Development and Research. https://www.huduser.gov/portal/datasets/census_tract_crosswalk.html