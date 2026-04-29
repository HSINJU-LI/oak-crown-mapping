"""
PyCrown - Fast raster-based individual tree segmentation for LiDAR data
-----------------------------------------------------------------------
Copyright: 2018, Jan Zörner
Licence: GNU GPLv3
Zörner, J., Dymond, J.R., Shepherd, J.D., Wiser, S.K., Bunting, P., Jolly, B. (2018) Lidar-based regional inventory of tall trees - Wellington, New Zealand. Forests 9, 702-71. https://doi.org/10.3390/f9110702
PyCrown code was downloaded from https://github.com/manaakiwhenua/pycrown
Modified by Hsin-Ju Li
"""

from datetime import datetime
import os
import glob
from pycrown import PyCrown
import shapely.geometry as sg

# def process_files(chm_file, dtm_file, dsm_file, las_file, outpath):
#     PC = PyCrown(chm_file, dtm_file, dsm_file, las_file, outpath=outpath)
# 
#     # Cut off edges
#     # PC.clip_data_to_bbox((1802200, 1802400, 5467250, 5467450))
# 
#     # Smooth CHM with 5m median filter
#     PC.filter_chm(5, ws_in_pixels=True) ## ws=5 (int): window size of smoothing filter in metre
# 
#     # Tree Detection with local maximum filter
#     PC.tree_detection(PC.chm, ws=5, ws_in_pixels=True, hmin=3.) #  hmin (float): Minimum height of a tree.
#     
#     # Clip trees to bounding box
#     # PC.clip_trees_to_bbox(inbuf=11)  # inward buffer of 11 metre Clip tree tops and crowns to bounding box or tile extent. Tree dataframe is updated with subset of trees.
# 
#     # Crown Delineation
#     PC.crown_delineation(algorithm='dalponteCIRC_numba',loc='top_cor' ,th_tree=3., th_seed=0.7, th_crown=0.55, max_crown=15.)
# 
#     # Correct tree tops on steep terrain
#     PC.correct_tree_tops()
# 
#     # Calculate tree height and elevation
#     # PC.get_tree_height_elevation(loc='top')
#     PC.get_tree_height_elevation(loc='top_cor')
# 
#     # Screen small trees
#     PC.screen_small_trees(hmin=3., loc='top_cor') #Remove small trees from index based on minimum threshold. Tree dataframe and crowns raster is updated.
# 
#     # Convert raster crowns to polygons
#     PC.crowns_to_polys_raster()
#     PC.crowns_to_polys_smooth(store_las=False)
# 
#     # Check that all geometries are valid
#     PC.quality_control()
# 
#     # Export results
#     # PC.export_raster(PC.chm, PC.outpath / 'chm.tif', 'CHM')
#     #PC.export_tree_locations(loc='top')
#     PC.export_tree_locations(loc='top_cor')
#     PC.export_tree_crowns(crowntype='crown_poly_raster')
#     
#     # dealing with bugs in crown_poly_smooth
#     import shapely.geometry as sg
#     non_polygon_indices = []
# 
# 	# Iterate through the Series and check each object
#     for idx, obj in enumerate(PC.trees.crown_poly_smooth):
#     	if not isinstance(obj, sg.Polygon):
#         # If the object is not a polygon, add its index to the list
#     	    non_polygon_indices.append(idx)
#       
#     print(f"number of crown_poly_smooth is not polygon: {len(non_polygon_indices)}")
#     PC.trees = PC.trees.drop(PC.trees.index[[non_polygon_indices]]) 
#     PC.export_tree_crowns(crowntype='crown_poly_smooth')
#     
# 
#     print(f"Number of trees detected: {len(PC.trees)}")

def process_files(chm_file, dtm_file, dsm_file, las_file, outpath):
    try:
        PC = PyCrown(chm_file, dtm_file, dsm_file, las_file, outpath=outpath)
        # Cut off edges
        # PC.clip_data_to_bbox((1802200, 1802400, 5467250, 5467450))
        
        # Smooth CHM with 5m median filter
        PC.filter_chm(5, ws_in_pixels=True)  # ws=5 (int): window size of smoothing filter in metre

        # Tree Detection with local maximum filter
        PC.tree_detection(PC.chm, ws=5, ws_in_pixels=True, hmin=3.)  # hmin (float): Minimum height of a tree

        # Crown Delineation
        PC.crown_delineation(algorithm='dalponteCIRC_numba', th_tree=3., th_seed=0.7, th_crown=0.55, max_crown=15.)  # change
 
        PC.correct_tree_tops()

        # Calculate tree height and elevation
        #PC.get_tree_height_elevation(loc='top')
        PC.get_tree_height_elevation(loc='top_cor')

        # Screen small trees
        PC.screen_small_trees(hmin=3., loc='top_cor')  # Remove small trees from index based on minimum threshold. Tree dataframe and crowns raster is updated.
        # hmin :    float
        #          minimum height of tree top

        # Convert raster crowns to polygons
        PC.crowns_to_polys_raster()
        PC.crowns_to_polys_smooth(store_las=False)

        # Check that all geometries are valid
        PC.quality_control()

        # Export results
        PC.export_tree_locations(loc='top_cor')
        PC.export_tree_crowns(crowntype='crown_poly_raster')
        
            # dealing with bugs in crown_poly_smooth
        import shapely.geometry as sg
        non_polygon_indices = []

	# Iterate through the Series and check each object
        for idx, obj in enumerate(PC.trees.crown_poly_smooth):
        	if not isinstance(obj, sg.Polygon):
        		non_polygon_indices.append(idx)       # If the object is not a polygon, add its index to the list
        		
        print(f"number of crown_poly_smooth is not polygon: {len(non_polygon_indices)}")
        PC.trees = PC.trees.drop(PC.trees.index[[non_polygon_indices]]) 
        PC.export_tree_crowns(crowntype='crown_poly_smooth')

        print(f"Number of trees detected: {len(PC.trees)}")
        
    except Exception as e:
        print(f"Error processing files:\nCHM: {chm_file}\nDTM: {dtm_file}\nDSM: {dsm_file}\nLAS: {las_file}")
        print(e)

if __name__ == '__main__':

    TSTART = datetime.now()

    CHM_DIR = 'data/CHM'
    DTM_DIR = 'data/DTM'
    DSM_DIR = 'data/DSM'
    LAS_DIR = 'data/LAS'
    OUT_DIR = 'result'

    chm_files = sorted(glob.glob(os.path.join(CHM_DIR, '*.tif')))
    dtm_files = sorted(glob.glob(os.path.join(DTM_DIR, '*.tif')))
    dsm_files = sorted(glob.glob(os.path.join(DSM_DIR, '*.tif')))
    las_files = sorted(glob.glob(os.path.join(LAS_DIR, '*.las')))

    # Specify the starting index
    start_index = 0 #start from 0, 273

    for chm_file, dtm_file, dsm_file, las_file in zip(chm_files[start_index:], dtm_files[start_index:], dsm_files[start_index:], las_files[start_index:]):
        
    #for chm_file, dtm_file, dsm_file, las_file in zip(chm_files, dtm_files, dsm_files, las_files):
        loop_start = datetime.now()
        
        print(f"Processing files:\nCHM: {chm_file}\nDTM: {dtm_file}\nDSM: {dsm_file}\nLAS: {las_file}")
        outpath = os.path.join(OUT_DIR, os.path.splitext(os.path.basename(chm_file))[0])
        os.makedirs(outpath, exist_ok=True)
        
        process_files(chm_file, dtm_file, dsm_file, las_file, outpath)        

        
        loop_end = datetime.now()
        print(f'Processing time for current batch: {loop_end-loop_start} [HH:MM:SS]')
        
    TEND = datetime.now()
    print(f'Processing time: {TEND-TSTART} [HH:MM:SS]')
