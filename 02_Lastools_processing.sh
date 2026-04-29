### Steps for processing LiDAR points using LasTools
# Author: Hsin-Ju Li
# Time: 2026-Feb-25th
# Note: command lines were run in terminal on a cloud server with Linux system
#       This document shows the steps from batch downloading raw laz files to extracting crown structural metrics


### Outline
# batch download laz files from the LiDAR website: see 03_0_batch_download_laz.sh
# make file_list.txt for batch run
#   example:
            cd /filepath/01_raw_tiles
            find /filepath/01_raw_tiles -name '*.laz' | sort > filelist_all.txt   

# 1. lasindex
# 2. lastile (divide raw tiles into 4 parts, convert into 500m*500m each)
# 3. classify point (includes 3 steps: lasground, lasheight and lasclassify)
# 4. preparing files (CHM, DSM and DEM) for pycrown
#  4.1. CHM: lasheight (normolized the points, use lasground output) and lascanopy (use lasheight output)
#  4.2. DSM: las2dem (use the lasclassify output)
#  4.3. DEM: las2dem (use the lasclassify output)
# 5. Convert tif and tfw pairs to Geotiff
# 6. convert laz to las: laszip (for running pycrown)
# 7. run PyCrown on docker
# 8. merge all shapefiles into a single shapefile
# 9. filter out small and overlapping polygons 
# 10. lascanopy to extract tree structure



## 1. lasindex 
# spatially index the tiles with lasindex for faster access to the points from neighbouring tiles.
wine64 lasindex -i /filepath/01_raw_tiles/01_tiles/*.laz -cores 16

# 2. lastile 
# make sure that each tile has only around 15 million points or so. And also make sure your tiles have buffers.
wine64 lastile -i /filepath/test/01_raw/*.laz -tile_size 500 -buffer 25 -flag_as_withheld -odir /filepath/test/01_1_temp_tiles -olaz -cores 16

# 3. classify point (We created filelist before running each step)
#   3.1. finds the ground points (run for 7 hours)
wine64 lasground -lof /filepath/02_lastile3/filelist_lasground.txt -step 5 -remain_buffered -odir /filepath/03_ground -olaz -cores 12
#   3.2. computes the height of each point (run for 7 hours)
#        By default the resulting heights are scaled with a factor of 10.0, quantized & clamped into an unsigned char between 0 and 255
wine64 lasheight -lof /filepath/03_ground/filelist_lasheight.txt -remain_buffered -odir /filepath/04_height -olaz -cores 12
#   3.3. classifies buildings and high vegetation
wine64 lasclassify -lof /filepath/04_height/filelist_lasclassify.txt -step 2 -remain_buffered -odir /filepath/05_classify -olaz -cores 12

# 4. preparing files (CHM, DSM and DEM) for pycrown
#   4.1.CHM (normalized tree height)
#     4.1.1 generate normalized tree height    
wine64 lasheight -lof /filepath/03_ground/filelist_lasheight.txt -replace_z -remain_buffered -odir /filepath/06_nor -olaz -cores 12
#     4.1.2 generate CHM tif (with buffer, run for 10 hours)
wine64 lascanopy -lof /filepath/06_nor/filelist_lascanopy.txt -avg -step 1 -odir /filepath/07_CHM_buffer -otif -no_kml -cores 12
#   4.2.DSM
wine64 las2dem -lof /filepath/05_classify/filelist_DSM_DEM.txt -spike_free 0.66 -step 1 -odir /filepath/07_DSM_buffer -otif -no_kml -cores 12
#   4.3.DEM
wine64 las2dem -lof /filepath/05_classify/filelist_DSM_DEM.txt -keep_class 2 -spike_free 0.66 -step 1 -odir /filepath/07_DEM_buffer -otif -no_kml -cores 12

#5. Convert tif and tfw pairs to Geotiff (GDAL)
for file in /filepath/07_CHM/*.tif; do
    filename=$(basename "$file")
    output="/filepath/08_CHM_Geotiff/${filename%.*}.tif"
    gdal_translate -a_srs EPSG:6350 -of GTiff "$file" "$output"
done

#6. laz to las
# make a filelist first for all laz in the folder
wine64  laszip -lof /filepath/02_lastile/filelist_to_las.txt -odir /filepath/02_lastile_las -olas

#7. run PyCrown on docker using the above generated CHM, DEM and DSM and las
# see 03_1_batch_pycrown.py

#8. merge all shapefiles into a single shapefile
# the output of PyCrown were multiple shapefiles. Each shp has some overlapping areas with their adjacent ones.
# see 03_2_merge_shapefiles.sh

#9. filter out small and overlapping polygons 
#   9.1 using using $area function in QGIS for preserving crown objects area within 25-900m2
#   9.2 if polygons overlap 80%, only preserve the largest one: see 03_3_preserve_largest_polygons.py
#   9.3 filter housing by house boundary generated from lasboundary. 
        ./lasboundary64 -lof /filepath/05_classify/filelist_mergerV.txt -keep_class 6 -concavity 1.5 -disjoint -odir /filepath/05.1_building -oshp
#   9.4 filter elongated polygons by add a aspect_rat filed in QGIS and apply field calculator with the following code 
        [ max(x_max(@geometry) - x_min(@geometry), y_max(@geometry) - y_min(@geometry)) / min(x_max(@geometry) - x_min(@geometry), y_max(@geometry) - y_min(@geometry)) ]
        #threshold setting filter out aspect_rat > 2 (the threshold is by visually inspection only, still include several real crown and ignore several elongated polygons)
#   9.5 create tree ID (in QGIS, new a field called “TreeDN” and in expression: @row_numer.)

#10. lascanopy to extract tree structure
# input the normalized laz and computed structrual metrics by TreeDNs in the filtered polygons from step 9
# the output were csv files
./lascanopy64 -i /filepath/06_nor/*.laz -files_are_plots -names -lop /filepath/crowns.shp TreeDN -avg -std -dns -ske -max -step 5 -odir /filepath/09_stats/structure -ocsv -cores 33
./lascanopy64 -i /filepath/3DEP_all/06_nor/*.laz -files_are_plots -names -lop /filepath/crowns.shp TreeDN -d 0 1 2 3 4 5 6 7 8 9 10 12 14 16 18 20 -height_cutoff 0 -cover_cutoff 0 -step 5 -odir /filepath/09_stats/d -ocsv -cores 33
# preserve polygons with average height >5m 
./lascanopy64 -lof /filepath/06_nor/filelist_lascanopy_p95.txt -files_are_plots -names -lop /filepath/crowns.shp TreeDN -p 95 -step 5 -odir /filepath/09_stats/P95_all -ocsv -cores 16 > /filepath/09_stats/output_p95all.log 2>&1   
    
    # combine csv files into a single file
    # Get the header from the first file and write it to the combined file
    cd /filepath/09_stats/structure
    head -n 1 "$(find . -name '*.csv' | head -n 1)" > /filepath/09_stats/combine_structure.csv
    # Loop through each file and append its content, skipping the header
    find . -name '*.csv' | while read -r f; do
        tail -n +2 "$f" >> /filepath/09_stats/combine_structure.csv
    done

    #cat *.csv > combine_density.csv
    cd /filepath/09_stats/d
    head -n 1 "$(find . -name '*.csv' | head -n 1)" > /filepath/09_stats/combine_density.csv
    # Loop through each file and append its content, skipping the header
    find . -name '*.csv' | while read -r f; do
        tail -n +2 "$f" >> /filepath/09_stats/combine_density.csv
    done

    cd /filepath/09_stats/P95_all
    head -n 1 "$(find . -name '*.csv' | head -n 1)" > /filepath/09_stats/combine_p95.csv
    # Loop through each file and append its content, skipping the header
    find . -name '*.csv' | while read -r f; do
        tail -n +2 "$f" >> /filepath/09_stats/combine_p95.csv
    done


