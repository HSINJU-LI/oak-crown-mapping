rm(list = ls())
gc()

library(sf)
library(spatstat.geom)
library(spatstat.explore)

# -----------------------------
# 1. file paths
# -----------------------------
# make each predicted crown species separate shapefiles. Convert crown objects into points in QGIS
f_quag <- "/Users/hsinjuli/Documents/GIS_data/xgbpred_pts/xgbpred_QUAG.shp"
f_qudo <- "/Users/hsinjuli/Documents/GIS_data/xgbpred_pts/xgbpred_QUDO.shp"
f_qulo <- "/Users/hsinjuli/Documents/GIS_data/xgbpred_pts/xgbpred_QULO.shp"

target_crs <- 32610   # match env rasters

# -----------------------------
# 2. read layer, ensure points, reproject
# -----------------------------
read_as_points <- function(shp_path, target_crs) {
  x <- st_read(shp_path, quiet = TRUE)
  
  geom_type <- unique(as.character(st_geometry_type(x)))
  if (any(grepl("POLYGON", geom_type))) {
    message("Converting polygon to centroid for: ", shp_path)
    x <- st_centroid(x)
  }
  
  if (is.na(st_crs(x))) {
    stop("CRS is missing for: ", shp_path)
  }
  
  if (st_is_longlat(x)) {
    stop("Data are in longitude/latitude. Reproject to a projected CRS in meters first.")
  }
  
  # reproject to match rasters
  x <- st_transform(x, target_crs)
  
  x
}

quag <- read_as_points(f_quag, target_crs)
qudo <- read_as_points(f_qudo, target_crs)
qulo <- read_as_points(f_qulo, target_crs)

# env factors
library(terra)

# -----------------------------
# 3. Read rasters
# -----------------------------
dem  <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/dem_all_32610_mosaic.tif")
slope <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/slope_deg.tif")
aspect <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/aspect_deg.tif")
twi <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/twi_manual.tif")
global_irr <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/Global_irradiation.tif")
aet <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/BCMv8_1991_2020_aves/aet1991_2020_ave_32610.tif")
pet <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/BCMv8_1991_2020_aves/pet1991_2020_ave_32610.tif")
cwd <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/BCMv8_1991_2020_aves/cwd1991_2020_ave_32610.tif")
str <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/BCMv8_1991_2020_aves/str1991_2020_ave_32610.tif")
bio1  <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/CA_bioclim/CA_BIO1_annual_mean_temp.tif")
bio4  <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/CA_bioclim/CA_BIO4_temp_seasonality.tif")
bio15 <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/3DEP_all/env_factors/CA_bioclim/CA_BIO15_ppt_seasonality.tif")
soil_sand <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/SHIFT/soil/sand.tif")
soil_clay <- rast("/Volumes/landatm/ext0/imagery/workspace/hsinju/SHIFT/soil/clay.tif")

# set negative values as na
set_neg_to_na <- function(r) {
  r[r < -1000] <- NA
  r
}
aet <- set_neg_to_na(aet)
pet <- set_neg_to_na(pet)
cwd <- set_neg_to_na(cwd)
str <- set_neg_to_na(str)
bio1 <- set_neg_to_na(bio1)
bio4 <- set_neg_to_na(bio4)
bio15 <- set_neg_to_na(bio15)

# -----------------------------
# 4. make env list
# -----------------------------
if (crs(soil_sand) != "EPSG:32610") {
  soil_sand <- project(soil_sand, "EPSG:32610")
}
if (crs(soil_clay) != "EPSG:32610") {
  soil_clay <- project(soil_clay, "EPSG:32610")
}

target_crs <- "EPSG:32610"
template_270m <- rast( #use dem as a template
  ext = ext(dem),
  resolution = 270,
  crs = target_crs
)
aspect_rad <- aspect * pi / 180 # since aspect is circular
aspect_sin <- sin(aspect_rad)
aspect_cos <- cos(aspect_rad)

env_cont <- list( # make a new list with new aspects
  dem = dem,
  slope = slope,
  twi = twi,
  global_irr = global_irr,
  aet = aet,
  pet = pet,
  cwd = cwd,
  str = str,
  bio1 = bio1,
  bio4 = bio4,
  bio15 = bio15,
  aspect_sin = aspect_sin,
  aspect_cos = aspect_cos,
  soil_sand = soil_sand,
  soil_clay = soil_clay
)

env_270m <- lapply(env_cont, function(r) { # resample env factors to 270m
  resample(r, template_270m, method = "bilinear")
})

plot(env_270m$soil_clay)
plot(env_270m$dem) #they have the same extent
plot(env_270m$bio4)
plot(env_270m$bio1)
plot(env_270m$bio4)
plot(env_270m$bio15)
plot(env_270m$str)
plot(env_270m$cwd)
plot(env_270m$aet)



# check cor
# combine rasters
r_stack <- c(env_270m$soil_sand,
             env_270m$soil_clay,
             env_270m$str)

# extract all pixel values
df_cor <- as.data.frame(r_stack, na.rm = TRUE)

# check correlation
cor(df_cor)

# -----------------------------
# 5. convert raster to im
# -----------------------------
library(terra)
library(spatstat.geom)
library(spatstat.model)
#env factors
terra_to_im <- function(r) {
  stopifnot(inherits(r, "SpatRaster"))
  stopifnot(nlyr(r) == 1)
  
  # x coordinates of column centers, y coordinates of row centers
  xcol <- xFromCol(r, 1:ncol(r))
  yrow <- yFromRow(r, 1:nrow(r))
  
  # matrix of values
  m <- as.matrix(r, wide = TRUE)
  
  # terra matrix starts at top row; im() expects yrow matched to matrix rows
  # so reverse the row order and y coordinates together
  m <- m[nrow(m):1, , drop = FALSE]
  yrow <- rev(yrow)
  
  spatstat.geom::im(m, xcol = xcol, yrow = yrow)
}

cov_im_270 <- lapply(env_270m, terra_to_im)

# -----------------------------
# 6. make observation window from raster extent
# -----------------------------
# only consider valid data
dem_mask <- env_270m$dem #run section 10 & 11 first
dem_mask[!is.na(dem_mask)] <- 1
plot(dem_mask)
dem_mask_im <- terra_to_im(dem_mask)
W2 <- as.owin(dem_mask_im)

plot(env_270m$bio4) #check other env factors' domain
# -----------------------------
# 7. convert sf points to spatstat ppp
# -----------------------------
sf_to_ppp <- function(x, W) {
  coords <- st_coordinates(x)
  ppp(
    x = coords[, 1],
    y = coords[, 2],
    window = W,
    checkdup = FALSE
  )
}

# all points
pp_quag_all <- sf_to_ppp(quag, W2) #only include existing pts
pp_qudo_all <- sf_to_ppp(qudo, W2)
pp_qulo_all <- sf_to_ppp(qulo, W2)

# all points quadrature method
library(spatstat.geom)
library(spatstat.model)

Q_quag_270 <- pixelquad( #include pts, Dummy points, area weight for ppm
  X = pp_quag_all,
  W = W2
)
Q_qudo_270 <- pixelquad(
  X = pp_qudo_all,
  W = W2
)
Q_qulo_270 <- pixelquad(
  X = pp_qulo_all,
  W = W2
)
# -----------------------------
# 8. choose distances for Ripley's K
# -----------------------------
# evaluate from 0 to 6500 m by 100 m
r_vals <- seq(0, 6500, by = 100)

# -----------------------------
# 9. run Ripley's K and L
# -----------------------------
L_quag <- Lest(pp_quag_all, r = r_vals, correction = "border") # all points
L_qudo <- Lest(pp_qudo_all, r = r_vals, correction = "border")
L_qulo <- Lest(pp_qulo_all, r = r_vals, correction = "border")

# -----------------------------
# 10. plot L(r) - r together
#    easier to interpret:
#    > 0 clustered, ~0 random, < 0 regular
# -----------------------------
plot(L_quag$r, L_quag$border - L_quag$r,
     type = "l", lwd = 2,
     xlab = "Distance (m)", ylab = "L(r) - r",
     main = "Ripley's L(r) - r for three oak species", ylim = c(-4500, 2500), col = 'green' )
abline(h = 0, lty = 2, col = "grey40")

lines(L_qudo$r, L_qudo$border - L_qudo$r, lwd = 2, col = 'blue')
lines(L_qulo$r, L_qulo$border - L_qulo$r, lwd = 2, col = 'brown')

legend("topright",
       legend = c("QUAG", "QUDO", "QULO"),
       col = c('green', 'blue', 'brown'),
       lty = 1,
       lwd = 2,
       bty = "n")

# -----------------------------
# 9.1. Monte Carlo envelopes for L(r) - r
# -----------------------------

set.seed(123)

nsim <- 199   # 199 simulations gives an approximate 95% pointwise envelope

env_quag <- envelope(
  pp_quag_all,
  fun = Lest,
  r = r_vals,
  correction = "border",
  nsim = nsim,
  simulate = expression(
    runifpoint(npoints(pp_quag_all), win = Window(pp_quag_all))
  ),
  transform = expression(.-r),
  savefuns = TRUE,
  verbose = TRUE
)

env_qudo <- envelope(
  pp_qudo_all,
  fun = Lest,
  r = r_vals,
  correction = "border",
  nsim = nsim,
  simulate = expression(
    runifpoint(npoints(pp_qudo_all), win = Window(pp_qudo_all))
  ),
  transform = expression(.-r),
  savefuns = TRUE,
  verbose = TRUE
)

env_qulo <- envelope(
  pp_qulo_all,
  fun = Lest,
  r = r_vals,
  correction = "border",
  nsim = nsim,
  simulate = expression(
    runifpoint(npoints(pp_qulo_all), win = Window(pp_qulo_all))
  ),
  transform = expression(.-r),
  savefuns = TRUE,
  verbose = TRUE
)

# -----------------------------
# 10.1. Plot L(r) - r with MC envelopes
# -----------------------------

ylim_all <- range(
  env_quag$lo, env_quag$hi, env_quag$obs,
  env_qudo$lo, env_qudo$hi, env_qudo$obs,
  env_qulo$lo, env_qulo$hi, env_qulo$obs,
  na.rm = TRUE
)

plot(
  env_quag$r,
  env_quag$obs,
  type = "n",
  xlab = "Distance (m)",
  ylab = "L(r) - r",
  main = "Ripley's L(r) - r with CSR simulation envelopes",
  ylim = ylim_all
)

abline(h = 0, lty = 2, col = "grey40")

# Monte Carlo envelopes
polygon(
  c(env_quag$r, rev(env_quag$r)),
  c(env_quag$lo, rev(env_quag$hi)),
  col = adjustcolor("green", alpha.f = 0.12),
  border = NA
)

polygon(
  c(env_qudo$r, rev(env_qudo$r)),
  c(env_qudo$lo, rev(env_qudo$hi)),
  col = adjustcolor("blue", alpha.f = 0.12),
  border = NA
)

polygon(
  c(env_qulo$r, rev(env_qulo$r)),
  c(env_qulo$lo, rev(env_qulo$hi)),
  col = adjustcolor("brown", alpha.f = 0.12),
  border = NA
)

# Optional envelope boundaries
lines(env_quag$r, env_quag$lo, col = "green", lty = 3)
lines(env_quag$r, env_quag$hi, col = "green", lty = 3)

lines(env_qudo$r, env_qudo$lo, col = "blue", lty = 3)
lines(env_qudo$r, env_qudo$hi, col = "blue", lty = 3)

lines(env_qulo$r, env_qulo$lo, col = "brown", lty = 3)
lines(env_qulo$r, env_qulo$hi, col = "brown", lty = 3)

# Observed L(r) - r curves
lines(env_quag$r, env_quag$obs, lwd = 2, col = "green")
lines(env_qudo$r, env_qudo$obs, lwd = 2, col = "blue")
lines(env_qulo$r, env_qulo$obs, lwd = 2, col = "brown")

legend(
  "topright",
  legend = c(
    "QUAG observed",
    "QUDO observed",
    "QULO observed",
    "CSR simulation envelope"
  ),
  col = c("green", "blue", "brown", "grey50"),
  lty = c(1, 1, 1, 3),
  lwd = c(2, 2, 2, 1),
  bty = "n"
)

# -----------------------------
# 11. This is Fig 11.
# -----------------------------
# save to png
png("/Users/hsinjuli/Documents/result/Ch1/RipleysL_oaks.png",
    width = 2400, height = 2000, res = 600)

par(mar = c(4, 4, 3, 1),cex.lab = 1.3, cex.axis = 1.2, cex.main = 1.4)

plot(L_quag$r, L_quag$border - L_quag$r,
     type = "l", lwd = 2,
     xlab = "Distance (m)", ylab = "L(r) - r",
     main = "",
     ylim = c(-4500, 2500),
     col = "green")

abline(h = 0, lty = 2, col = "grey40")

lines(L_qudo$r, L_qudo$border - L_qudo$r, lwd = 2, col = "blue")
lines(L_qulo$r, L_qulo$border - L_qulo$r, lwd = 2, col = "brown")

legend("bottomleft",
       legend = c("QUAG", "QUDO", "QULO"),
       col = c("green", "blue", "brown"),
       lty = 1,
       lwd = 2,
       bty = "n",
       cex = 1.2)

dev.off()

### v2 with CSR
png(
  "/Users/hsinjuli/Documents/result/Ch1/RipleysL_oaks_CSR.png",
  width = 2400,
  height = 2000,
  res = 600
)

par(
  mar = c(4, 4, 1, 1),
  cex.lab = 1.3,
  cex.axis = 1.2,
  tck = -0.02      # ticks inside the plotting region
)


plot(
  env_quag$r,
  env_quag$obs,
  type = "n",
  xlab = "Distance (m)",
  ylab = "L(r) - r",
  ylim = c(-4500, 2500)
)

# CSR envelopes
polygon(
  c(env_quag$r, rev(env_quag$r)),
  c(env_quag$lo, rev(env_quag$hi)),
  col = adjustcolor("green", alpha.f = 0.15),
  border = NA
)

polygon(
  c(env_qudo$r, rev(env_qudo$r)),
  c(env_qudo$lo, rev(env_qudo$hi)),
  col = adjustcolor("blue", alpha.f = 0.15),
  border = NA
)

polygon(
  c(env_qulo$r, rev(env_qulo$r)),
  c(env_qulo$lo, rev(env_qulo$hi)),
  col = adjustcolor("brown", alpha.f = 0.15),
  border = NA
)

# CSR expectation
abline(h = 0,
       lty = 2,
       lwd = 0.8,
       col = "grey40")


# Observed curves
lines(env_quag$r, env_quag$obs,
      lwd = 1.4, col = "green")

lines(env_qudo$r, env_qudo$obs,
      lwd = 1.4, col = "blue")

lines(env_qulo$r, env_qulo$obs,
      lwd = 1.4, col = "brown")

box(lwd = 0.8)

legend(
  "bottomleft",
  legend = c("QUAG", "QUDO", "QULO", "CSR envelope"),
  col = c("green", "blue", "brown", "grey60"),
  lty = c(1, 1, 1, NA),
  lwd = c(1.4, 1.4, 1.4, NA),
  pch = c(NA, NA, NA, 15),
  pt.cex = 1.3,
  bty = "n",
  cex = 1.15
)


dev.off()


###

# -----------------------------
# 12. check vif again after adding soil
# -----------------------------
r_stack <- c(
  env_270m$dem,
  env_270m$slope,
  env_270m$twi,
  env_270m$global_irr,
  env_270m$aet,
  env_270m$pet,
  env_270m$cwd,
  env_270m$str,
  env_270m$bio1,
  env_270m$bio4,
  env_270m$bio15,
  env_270m$aspect_sin,
  env_270m$aspect_cos,
  env_270m$soil_sand,
  env_270m$soil_clay
)
names(r_stack) <- c(
  "dem","slope","twi","global_irr",
  "aet","pet","cwd","str",
  "bio1","bio4","bio15",
  "aspect_sin","aspect_cos",
  "soil_sand","soil_clay"
)
df <- as.data.frame(r_stack, na.rm = FALSE)
df_complete <- df[complete.cases(df), ]
library(usdm)
vif(df_complete)

# VIF result (Table A.3)
#Variables       VIF
#1         dem  8.787347
#2       slope 14.729897
#3         twi  3.325696
#4  global_irr  8.492922
#5         aet  2.393598
#6         pet  2.996235
#7         cwd  2.231826
#8         str  1.724294
#9        bio1  6.813773
#10       bio4 12.071878
#11      bio15  1.857729
#12 aspect_sin  1.043968
#13 aspect_cos  1.267914
#14  soil_sand  1.788004
#15  soil_clay  1.533088

#check the points and env factors overlap
plot(cov_im_270$soil_sand)
plot(pp_quag_all, add = TRUE, cols = "red", pch = 16, cex = 0.3)
plot(pp_qudo_all, add = TRUE, cols = "blue", pch = 16, cex = 0.3)
plot(pp_qulo_all, add = TRUE, cols = "brown", pch = 16, cex = 0.3)

# -----------------------------
# 13. point process model: all points, 270m
# -----------------------------

ppm_quag_soil_all_270 <- ppm(
  Q_quag_270 ~ dem + slope + twi + global_irr +
    aet + pet + cwd + str +
    bio1 + bio4 + bio15 +
    aspect_sin + aspect_cos +
    soil_sand + soil_clay,
  data = cov_im_270
)
ppm_qudo_soil_all_270 <- ppm(
  Q_qudo_270 ~ dem + slope + twi + global_irr +
    aet + pet + cwd + str +
    bio1 + bio4 + bio15 +
    aspect_sin + aspect_cos +
    soil_sand + soil_clay,
  data = cov_im_270
)
ppm_qulo_soil_all_270 <- ppm(
  Q_qulo_270 ~ dem + slope + twi + global_irr +
    aet + pet + cwd + str +
    bio1 + bio4 + bio15 +
    aspect_sin + aspect_cos +
    soil_sand + soil_clay,
  data = cov_im_270
)

# -----------------------------
# 14. This is Table 4.
# -----------------------------
summary(ppm_quag_soil_all_270)
summary(ppm_qudo_soil_all_270)
summary(ppm_qulo_soil_all_270)

# -----------------------------
# 15. predict lambda for Linhom: all points, 270m
# -----------------------------
lam_quag_soil_all_270 <- predict(ppm_quag_soil_all_270, type = "trend")
lam_qudo_soil_all_270  <- predict(ppm_qudo_soil_all_270, type = "trend")
lam_qulo_soil_all_270  <- predict(ppm_qulo_soil_all_270, type = "trend")

plot(lam_quag_soil_all_270)
plot(lam_qudo_soil_all_270)
plot(lam_qulo_soil_all_270)
summary(lam_quag_soil_all_270)
summary(lam_qudo_soil_all_270)
summary(lam_qulo_soil_all_270)

# -----------------------------
# 16. Linhom: all points, 270m
# -----------------------------
r_vals <- seq(0, 6500, by = 50)
L_quag_soil_all_270 <- Linhom(pp_quag_all, lambda = lam_quag_soil_all_270, r = r_vals)
L_qudo_soil_all_270  <- Linhom(pp_qudo_all, lambda = lam_qudo_soil_all_270, r = r_vals)
L_qulo_soil_all_270  <- Linhom(pp_qulo_all, lambda = lam_qulo_soil_all_270, r = r_vals)

plot(L_quag_soil_all_270, . - theo ~ r)
plot(L_qudo_soil_all_270, . - theo ~ r)
plot(L_qulo_soil_all_270, . - theo ~ r)

# -----------------------------
# 17. This is Fig 12.
# -----------------------------
png("/Users/hsinjuli/Documents/result/Ch1/Linhom_270_soi_v2.png", width = 7200, height = 2400, res = 600)

par(
  mfrow = c(1, 3),
  mar = c(6, 6, 3.5, 1),
  oma = c(0, 0, 0, 0),
  cex.lab = 2,    # axis labels
  cex.axis = 2,   # tick labels
  cex.main = 1.8    # panel titles
)

yl <- expression(L[inhom](r) - L[pois](r))
plot(
  L_quag_soil_all_270,
  . - theo ~ r,
  xlab = "r (m)",
  ylab = yl,
  main = "QUAG",
  legend = FALSE
)

plot(
  L_qudo_soil_all_270,
  . - theo ~ r,
  xlab = "r (m)",
  ylab = "",
  main = "QUDO",
  legendargs = list(
    x = "bottomright",   # or "topleft", "topright", etc.
    cex = 1.8,
    bty = "n"
  )
)

plot(
  L_qulo_soil_all_270,
  . - theo ~ r,
  xlab = "r (m)",
  ylab = "",
  main = "QULO",
  legend = FALSE
)

par(mfrow = c(1, 1))  # reset
dev.off()
