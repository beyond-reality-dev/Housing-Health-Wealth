# Load necessary libraries
library(tidyverse)
library(tidycensus)
library(dplyr)
library(sf)
library(tigris)
library(rmapshaper)
library(leaflet)
library(leaflet.extras)
library(htmltools)
library(htmlwidgets)
library(mapview)
library(webshot2)
library(magick)
source("about_panel.R")

# 1. Read the HSI data with GEOIDs and years
hsi_data <- read_csv("../data/clean/hsi_data.csv") |>
  mutate(GEOID = as.character(GEOID))

# 2. Pull county names for display purposes
data("fips_codes")
fips_lookup <- fips_codes |>
  mutate(county_fips = paste0(state_code, county_code)) %>%
  select(county_fips, county)
hsi_data <- hsi_data |>
  mutate(county_fips = substr(GEOID, 1, 5)) |>
  left_join(fips_lookup, by = "county_fips") |>
  mutate(county = ifelse(county == "Baltimore city", "Baltimore City", county))

# 3. Filter for your target map year (e.g., 2024) and join the geometry
md_tracts <- tracts(state = "MD", year = 2020, cb = TRUE, class = "sf") |> select(GEOID)
mapped_data <- md_tracts |>
  left_join(
    hsi_data |> mutate(GEOID = as.character(GEOID)), 
    by = "GEOID"
  )

# 4. Define unique color palettes for each index
pal_hsi    <- colorNumeric(palette = "inferno", domain = c(0, 100), na.color = "grey")
pal_health <- colorNumeric(palette = "viridis", domain = c(0, 100), na.color = "grey")
pal_wealth <- colorNumeric(palette = "plasma", domain = c(0, 100), na.color = "grey")
pal_other  <- colorNumeric(palette = "cividis", domain = c(0, 100), na.color = "grey", reverse = TRUE)

# 5. Initialize separate base maps
hsi_map    <- leaflet() |> addProviderTiles(providers$CartoDB.Positron)
health_map <- leaflet() |> addProviderTiles(providers$CartoDB.Positron)
wealth_map <- leaflet() |> addProviderTiles(providers$CartoDB.Positron)

# 6. Loop through each year and add polygons to both maps
target_years <- 2020:2024
for (current_year in target_years) {
  year_data <- mapped_data |> filter(year == current_year)
  
  # Populate HSI Map
  hsi_map <- hsi_map |>
    addPolygons(
      data = year_data,
      layerId = ~paste0(GEOID, "_", current_year),
      fillColor = ~pal_hsi(idx_hsi_score),
      weight = 0.3,
      color = "white",
      fillOpacity = 0.85,
      group = as.character(current_year),
      popup = ~paste0(
        "<strong>Tract: </strong>", GEOID, "<br>",
        "<strong>County: </strong>", county, "<br>",
        "<strong>HSI Score: </strong>", round(idx_hsi_score, 1), "<br>",
        "<strong>HSI Z-Score: </strong>", round(hsi_score, 2), "<br>",
        "<strong>HSI Percentile: </strong>", round(hsi_percentile, 1), "<br>",
        "<strong>Displacement Risk: </strong>", displacement_category, "<br>",
        "<em>Note: Displacement risk is based on changes in minority population, educational attainment, and school withdrawal rates and should be evaluated contextually.</em>"
      )
    )

  # Populate Health Outcomes Map
  health_map <- health_map |>
    addPolygons(
      data = year_data,
      layerId = ~paste0(GEOID, "_", current_year),
      fillColor = ~pal_health(health_outcomes_index),
      weight = 0.3,
      color = "white",
      fillOpacity = 0.85,
      group = as.character(current_year),
      popup = ~paste0(
        "<strong>Tract: </strong>", GEOID, "<br>",
        "<strong>County: </strong>", county, "<br>",
        "<strong>Health Outcomes Index: </strong>", round(health_outcomes_index, 1), "<br>",
        "<strong>Percentile Rank: </strong>", round(hoi_score, 1), "<br>",
        "<em>Note: The Health Outcomes Index is based on uninsurance rates, pre-1980 housing (as a proxy for lead paint risk), low birth weight, asthma, and myocardial infarction rates.</em>"
      )
    )

    # Populate Wealth Accumulation Map
    wealth_map <- wealth_map |>
      addPolygons(
        data = year_data,
        layerId = ~paste0(GEOID, "_", current_year),
        fillColor = ~pal_wealth(idx_wealth_score),
        weight = 0.3,
        color = "white",
        fillOpacity = 0.85,
        group = as.character(current_year),
        popup = ~paste0(
          "<strong>Tract: </strong>", GEOID, "<br>",
          "<strong>County: </strong>", county, "<br>",
          "<strong>Wealth Accumulation Index: </strong>", round(idx_wealth_score, 1), "<br>",
          "<strong>Percentile Rank: </strong>", round(wealth_percentile, 1), "<br>",
          "<em>Note: The Wealth Accumulation Index is based on homeownership rates, median household income, poverty rates, unemployment rates, median home prices, appreciation rates, and small business loan access.</em>"
        )
      )
}

# 7. Add controls and legends to their respective maps
search_js <- "
function(el, x) {
  var map = this;

  // Build a simple search box and inject it into the map
  var SearchControl = L.Control.extend({
    options: { position: 'topleft' },
    onAdd: function(map) {
      var container = L.DomUtil.create('div', 'leaflet-bar');
      container.style.background = 'white';
      container.style.padding = '4px';

      var input = L.DomUtil.create('input', '', container);
      input.type = 'text';
      input.placeholder = 'Search address...';
      input.style.width = '220px';
      input.style.padding = '4px';

      var results = L.DomUtil.create('div', '', container);
      results.style.background = 'white';
      results.style.maxHeight = '200px';
      results.style.overflowY = 'auto';

      L.DomEvent.disableClickPropagation(container);
      L.DomEvent.disableScrollPropagation(container);

      var timeout = null;
      L.DomEvent.on(input, 'input', function() {
        clearTimeout(timeout);
        var q = input.value;
        results.innerHTML = '';
        if (q.length < 3) return;

        timeout = setTimeout(function() {
          fetch('https://nominatim.openstreetmap.org/search?format=json&q=' + encodeURIComponent(q))
            .then(function(res) { return res.json(); })
            .then(function(data) {
              results.innerHTML = '';
              data.forEach(function(item) {
                var row = L.DomUtil.create('div', '', results);
                row.textContent = item.display_name;
                row.style.padding = '4px';
                row.style.cursor = 'pointer';
                row.style.borderTop = '1px solid #eee';
                L.DomEvent.on(row, 'click', function() {
                  input.value = item.display_name;
                  results.innerHTML = '';
                  locateTract(parseFloat(item.lat), parseFloat(item.lon));
                });
              });
            });
        }, 400); // debounce so we don't hammer Nominatim on every keystroke
      });

      return container;
    }
  });

  map.addControl(new SearchControl());

  function locateTract(lat, lon) {
    var pt = turf.point([lon, lat]);
    var found = null;

    map.eachLayer(function(layer) {
      if (found) return;
      if (!map.hasLayer(layer)) return;   // skip inactive/hidden base groups
      if (layer.feature || (layer.toGeoJSON && layer.getLatLngs)) {
        try {
          var gj = layer.toGeoJSON();
          if (gj.geometry && (gj.geometry.type === 'Polygon' || gj.geometry.type === 'MultiPolygon')) {
            if (turf.booleanPointInPolygon(pt, gj)) {
              found = layer;
            }
          }
        } catch (err) {}
      }
    });

    var latlng = L.latLng(lat, lon);
    if (found) {
      map.setView(latlng, 12);
      found.openPopup(latlng);
    } else {
      alert('No tract found at that address — it may be outside the mapped area.');
    }
  }
}
"

hsi_map <- hsi_map |>
  addLayersControl(baseGroups = c("2024", setdiff(as.character(target_years), "2024")), 
                    options = layersControlOptions(collapsed = FALSE), position = "topright") |>
  addLegend(pal = pal_hsi, values = c(0, 100), title = "Housing Stability Index", position = "bottomright") |>
  onRender(search_js)
health_map <- health_map |>
  addLayersControl(baseGroups = c("2024", setdiff(as.character(target_years), "2024")), options = layersControlOptions(collapsed = FALSE), position = "topright") |>
  addLegend(pal = pal_health, values = c(0, 100), title = "Health Outcomes Index", position = "bottomright") |>
  onRender(search_js)
wealth_map <- wealth_map |>
  addLayersControl(baseGroups = c("2024", setdiff(as.character(target_years), "2024")), options = layersControlOptions(collapsed = FALSE), position = "topright") |>
  addLegend(pal = pal_wealth, values = c(0, 100), title = "Wealth Accumulation Index", position = "bottomright") |>
  onRender(search_js)
about_panel <- build_about_panel()

# 8. Construct a Bootstrap layout with custom JS to fix tab-switching rendering bugs
# Make the default tag 2024 instead of 2020 for each map
dashboard_html <- tags$html(
  tags$head(
    tags$link(rel = "stylesheet", href = "https://stackpath.bootstrapcdn.com/bootstrap/4.5.2/css/bootstrap.min.css"),
    tags$script(src = "https://code.jquery.com/jquery-3.5.1.slim.min.js"),
    tags$script(src = "https://cdn.jsdelivr.net/npm/bootstrap@4.5.2/dist/js/bootstrap.bundle.min.js"),
    tags$script(src = "https://unpkg.com/@turf/turf@6/turf.min.js"),
    tags$style(HTML("
      body, html { height: 100%; margin: 0; padding: 0; }
      .tab-content, .tab-pane { height: calc(100vh - 50px); width: 100%; }
      .leaflet-container { height: 100% !important; width: 100% !important; }
      #about-panel { height: calc(100vh - 50px); overflow-y: auto; }
      .search-tooltip { z-index: 10000 !important; background: white !important; }
      .leaflet-control-search { z-index: 10000 !important; }
    ")),
    tags$script(HTML("
      $(document).ready(function(){
        $('a[data-toggle=\"tab\"]').on('shown.bs.tab', function (e) {
          window.dispatchEvent(new Event('resize'));
        });
      });
    "))
  ),
  tags$body(
    tags$ul(class = "nav nav-tabs", id = "indexTabs", role = "tablist", style = "height: 50px; background-color: #f8f9fa;",
      tags$li(class = "nav-item",
        tags$a(class = "nav-link active", id = "hsi-tab", `data-toggle` = "tab", href = "#hsi-panel", role = "tab", "Housing Stability Index (HSI)")
      ),
      tags$li(class = "nav-item",
        tags$a(class = "nav-link", id = "health-tab", `data-toggle` = "tab", href = "#health-panel", role = "tab", "Health Outcomes Index (HOI)")
      ),
      tags$li(class = "nav-item",
        tags$a(class = "nav-link", id = "wealth-tab", `data-toggle` = "tab", href = "#wealth-panel", role = "tab", "Wealth Accumulation Index (WAI)")
      ),
      tags$li(class = "nav-item",
        tags$a(class = "nav-link", id = "about-tab", `data-toggle` = "tab", href = "#about-panel", role = "tab", "About")
      )
    ),
    tags$div(class = "tab-content", id = "indexTabsContent",
      tags$div(class = "tab-pane fade show active", id = "hsi-panel", role = "tabpanel", hsi_map),
      tags$div(class = "tab-pane fade", id = "health-panel", role = "tabpanel", health_map),
      tags$div(class = "tab-pane fade", id = "wealth-panel", role = "tabpanel", wealth_map),
      about_panel
    )
  )
)

# 9. Render images of Maryland and Baltimore City from each index for 2024
maryland_2024 <- mapped_data |> 
  filter(year == 2024)
baltimore_2024 <- mapped_data |> 
  filter(county == "Baltimore City", year == 2024)

# Create a helper function to build the static-friendly leaflet maps
build_static_map <- function(data, value_col, pal, title, target) {
  leaflet(data, options = leafletOptions(zoomSnap = 0.01)) |> 
    addProviderTiles(providers$CartoDB.Positron) |> 
    addPolygons(
      fillColor = ~pal(value_col),
      weight = 0.5,
      color = "white",
      fillOpacity = 0.85
    ) |> 
    addLegend(pal = pal, values = c(0, 100), title = title, position = "bottomright") |>
    setView(
      lng = ifelse(target == "maryland", -76.6413, -76.6122),
      lat = ifelse(target == "maryland", 39.0458, 39.2904),
      zoom = ifelse(target == "maryland", 7.75, 12)
    )
}

# Generate the three maps for Maryland
hsi_map_md    <- build_static_map(maryland_2024, maryland_2024$idx_hsi_score, pal_hsi, "Housing Stability Index", "maryland")
health_map_md <- build_static_map(maryland_2024, maryland_2024$health_outcomes_index, pal_health, "Health Outcomes Index", "maryland")
wealth_map_md <- build_static_map(maryland_2024, maryland_2024$idx_wealth_score, pal_wealth, "Wealth Accumulation Index", "maryland")

# Generate the four maps for Baltimore City
hsi_img_map    <- build_static_map(baltimore_2024, baltimore_2024$idx_hsi_score, pal_hsi, "Housing Stability Index", "baltimore")
health_img_map <- build_static_map(baltimore_2024, baltimore_2024$health_outcomes_index, pal_health, "Health Outcomes Index", "baltimore")
wealth_img_map <- build_static_map(baltimore_2024, baltimore_2024$idx_wealth_score, pal_wealth, "Wealth Accumulation Index", "baltimore")
black_img_map  <- build_static_map(baltimore_2024, baltimore_2024$pct_black, pal_other, "Black Population Percentage", "baltimore")

# Save the outputs as static PNG files
dir.create("../output/images", recursive = TRUE, showWarnings = FALSE)
dir.create("../output/images/maryland", recursive = TRUE, showWarnings = FALSE)
dir.create("../output/images/baltimore_city", recursive = TRUE, showWarnings = FALSE)
mapshot2(hsi_img_map, file = "../output/images/baltimore_city/baltimore_hsi_2024.png", selfcontained = FALSE)
mapshot2(health_img_map, file = "../output/images/baltimore_city/baltimore_health_2024.png", selfcontained = FALSE)
mapshot2(wealth_img_map, file = "../output/images/baltimore_city/baltimore_wealth_2024.png", selfcontained = FALSE)
mapshot2(black_img_map, file = "../output/images/baltimore_city/baltimore_black_pct_2024.png", selfcontained = FALSE)
mapshot2(hsi_map_md, file = "../output/images/maryland/maryland_hsi_2024.png", selfcontained = FALSE)
mapshot2(health_map_md, file = "../output/images/maryland/maryland_health_2024.png", selfcontained = FALSE)
mapshot2(wealth_map_md, file = "../output/images/maryland/maryland_wealth_2024.png", selfcontained = FALSE)
top_row <- image_append(c(image_read("../output/images/baltimore_city/baltimore_hsi_2024.png"), image_read("../output/images/baltimore_city/baltimore_health_2024.png")))
bottom_row <- image_append(c(image_read("../output/images/baltimore_city/baltimore_wealth_2024.png"), image_read("../output/images/baltimore_city/baltimore_black_pct_2024.png")))
combined_image <- image_append(c(top_row, bottom_row), stack = TRUE)
image_write(combined_image, path = "../output/images/baltimore_city/baltimore_combined_2024.png", format = "png")

# 10. Save output
output_html <- "../output/housing_dashboard/index.html"
dir.create(dirname(output_html), recursive = TRUE, showWarnings = FALSE)
if (file.exists(output_html)) {
  file.remove(output_html)
}

htmltools::save_html(dashboard_html, file = output_html)
