import geopandas as gpd
from shapely.geometry import Polygon
from rtree import index
import tqdm

# Read the merged shapefile
gdf = gpd.read_file("/filepath/pyCode/pycrown-master/example_v3_202405/merge_treeCrown_filter_area.shp") #change to your filepath

# Ensure the geometries are valid
gdf = gdf[gdf.is_valid]

# Function to check if one polygon overlaps another by 80% or more
def is_significant_overlap(poly1, poly2, threshold=0.8):
    intersection_area = poly1.intersection(poly2).area
    return intersection_area / poly1.area >= threshold or intersection_area / poly2.area >= threshold

# Function to preserve the largest polygon in overlapping areas
def preserve_largest_polygons(gdf):
    # Create an empty list to store the final result
    final_gdf_list = []
    
    # Build spatial index
    spatial_index = index.Index()
    for idx, geometry in enumerate(gdf.geometry):
        spatial_index.insert(idx, geometry.bounds)
    
    processed = set()
    
    for idx, row in tqdm.tqdm(gdf.iterrows(), total=gdf.shape[0], desc="Processing polygons"):
        if idx in processed:
            continue
        
        # Find possible overlaps using spatial index
        largest_polygon = row.geometry
        possible_matches_index = list(spatial_index.intersection(largest_polygon.bounds))
        possible_matches = gdf.iloc[possible_matches_index]
        
        overlapping_group = [row]
        
        for idx2, row2 in possible_matches.iterrows():
            if idx2 != idx and is_significant_overlap(largest_polygon, row2.geometry):
                overlapping_group.append(row2)
                processed.add(idx2)
        
        # Find the largest polygon in the overlapping group
        largest_in_group = max(overlapping_group, key=lambda x: x.geometry.area)
        
        final_gdf_list.append(largest_in_group)
        
        # Mark all polygons in the group as processed
        for row3 in overlapping_group:
            processed.add(row3.name)
    
    # Convert the list to a GeoDataFrame
    final_gdf = gpd.GeoDataFrame(final_gdf_list, columns=gdf.columns, crs=gdf.crs)
    return final_gdf

# Apply the function to preserve the largest polygons
final_gdf = preserve_largest_polygons(gdf)

# Save the result to a new shapefile
final_gdf.to_file("/filepath/pyCode/pycrown-master/example_v3_202405/test/merge_treeCrown_filter_area_overlap_v2.shp") #change to your filepath
