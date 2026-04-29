#!/bin/bash

# Define the output shapefile
OUTPUT_SHAPEFILE="/filepath/05.2_building_merge/merged_buildings.shp" # change to your filepath

# Find all the shapefiles and store their paths in an array
SHAPEFILES=($(find /filepath/05.1_building -type f -name "*_*.shp")) # change to your filepath

# Check if there are any shapefiles found
if [ ${#SHAPEFILES[@]} -eq 0 ]; then
    echo "No shapefiles found."
    exit 1
fi

# Initialize the merged shapefile with the first shapefile
ogr2ogr -f "ESRI Shapefile" "$OUTPUT_SHAPEFILE" "${SHAPEFILES[0]}"

# Loop through the remaining shapefiles and merge them into the output shapefile
for ((i=1; i<${#SHAPEFILES[@]}; i++)); do
    ogr2ogr -f "ESRI Shapefile" -update -append "$OUTPUT_SHAPEFILE" "${SHAPEFILES[i]}" -nln merged_buildings
    echo "Processed $((i+1)) out of $TOTAL files"
done

echo "Merging completed. Output shapefile: $OUTPUT_SHAPEFILE"
