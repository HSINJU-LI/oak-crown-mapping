### Steps for generating DEM, slope, aspect and TWI for the entire study area
# Author: Hsin-Ju Li
# Time: 2026-Feb-25th
# Note: run the code in terminal without specific venv. Update the file path as needed.

### Outline
#1. DEM
#2. Slope
#3. Aspect
#4. TWI


#1. DEM
#   cd to folder that stored DEM tiles
cd /filepath/08_DEM_buffer_Geotiff 
#   step 1 build vrt. takes ~1-2 mins
g1dalbuildvrt /filepath/dem_all.vrt /filepath/08_DEM_buffer_Geotiff/*.tif
#   step2 reproject
gdalwarp -t_srs EPSG:32610 -r bilinear -multi -wo NUM_THREADS=ALL_CPUS -co COMPRESS=LZW /filepath/dem_all.vrt /filepath/dem_all_32610.vrt
#   → -multi enables multi-threading
#   → -co COMPRESS=LZW compresses the output
#   → -wo NUM_THREADS=ALL_CPUS tells GDAL to use all cores

#2. Slope
#   in degrees. Takes about 3 mins
gdaldem slope /filepath/dem_all_32610.vrt \
  /filepath/slope_deg.tif \
  -compute_edges
#   generate slope and aspect using 5m dem, which was resample in QGIS
gdaldem slope /filepath/env_factors/dem_all_32610_mosaic_5m.tif \
  /filepath/slope_deg_5m.tif \
  -compute_edges

#3. Aspect
#   (0–360°, 0 = North, 90 = East...)
gdaldem aspect /filepath/dem_all_32610.vrt \
  /filepath/aspect_deg.tif \
  -compute_edges
#   Use -compute_edges (GDAL) or accept NaNs on borders; this avoids artifacts right at tile edges.
#   generate slope and aspect using 5m dem, which was resample in QGIS
gdaldem aspect /filepath/env_factors/dem_all_32610_mosaic_5m.tif \
  /filepath/aspect_deg_5m.tif \
  -compute_edges

#4. TWI
#   downloaded a linux version of WhiteboxTools from https://www.whiteboxgeo.com/download-direct/ and unzipped and stored it
export PATH="/home/hsinjuli/WhiteboxTools_linux_amd64/WBT:$PATH" #save it to path
whitebox_tools --version #check version
#   whitebox only works for tif but vrt
gdal_translate \
  /filepath/dem_all_32610.vrt \
  /filepath/dem_all_32610_mosaic.tif \
  -co TILED=YES -co COMPRESS=LZW -co BIGTIFF=YES
#   Non-zero values mean cells lie in depressions (need conditioning)
#   step 1: check depth
whitebox_tools -r="DepthInSink" \
  -i="/filepath/dem_all_32610_mosaic.tif" \
  -o="/filepath/depression_depth.tif"
#   step 2: fill the depression if needed - option 2: BreachDepressionsLeastCost: better for terrain, I chose this method to fill the depression
whitebox_tools -r="BreachDepressionsLeastCost" \
  -i="/filepath/dem_all_32610_mosaic.tif" \
  -o="/filepath/dem_breached.tif" \
  --dist="30" \
  --max_cost="100"
#   --dist limits how far to look,
#   --max_cost limits how much vertical change is acceptable.
#   step 3:  check the depth again. The depression parts get lesser.
whitebox_tools -r="DepthInSink" \
  -i="/filepath/dem_breached.tif" \
  -o="/filepath/depression_depth_after_breach.tif"
#   create another slope file to prevent px with value = 0, add 0.1 deg to the 0
gdal_calc.py \
  -A /filepath/slope_deg.tif \
  --calc="maximum(A, 0.1)" \
  --outfile=/filepath/slope_deg_min01.tif \
  --type=Float32 --NoDataValue=-9999 \
  --co=COMPRESS=LZW --co=BIGTIFF=YES
#   step 4: generate DInfFlowAccumulation
whitebox_tools -r="DInfFlowAccumulation" \
  -i="/filepath/dem_breached.tif" \
  -o="/filepath/flowacc_dinf.tif" \
  --out_type="specific contributing area"
#   step 5: calculate TWI: see 05_Classification.ipynb section "5.4.5 compute and extract pixels' TWI"