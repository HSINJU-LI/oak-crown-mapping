# Create a script to download each date folder
for date in 20220224 20220228 20220308 20220316 20220318 20220322 20220405 20220408 20220412 20220420 20220429 20220503 20220511 20220512 20220517 20220529 20220914 20220915; do
    # First create the directory structure
    mkdir -p "$date/L2a"
    
    # Then download the contents
    wget -r -np -nH --cut-dirs=5 --reject "index.html*" -P "$date/L2a/" "https://popo.jpl.nasa.gov/pub/SHIFT/v2/$date/L2a/"
done