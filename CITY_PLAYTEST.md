# Kensington · Philadelphia exterior playtest

## Play

Run the Windows executable for the main menu, or use one of the location shortcuts in the playtest ZIP. F3 shows the average frame rate and frame time over the last half second. M opens the map. The City Playtest uses its own Godot user directory. Both co-op clients need this version.

To launch from source with Godot 4.7.2, run the following command from the project root.

```
godot res://game.tscn -- --mode=open --windowed --meter --savedir=city
```

## Map

The game uses a baked layer over the existing street network. Its 72 blocks use 3,219 of 3,295 building outlines. The generator drops 25 where more recent vacancy records cover most of a footprint. Another 51 are cut away by streets, access paths and gameplay clearances or are too small after clipping. It preserves 234 playable exterior shells at existing activity locations. These counts describe input records and game pieces. Some buildings have several parts.

Openings, ground level and corner clearances are adjusted for the player. Approximate heights come from L&I, with story-based estimates for gaps. OPA use and construction descriptions guide facade selection. The illustrated materials, colors, windows, porches, signs, door positions, original mural designs and fictional shops are artistic interpretations. Current street photography has not been verified facade by facade.

The game marks usable portions of 201 vacant parcels supported by both Water Department parcel boundaries and property assessments. It uses 257 inventoried tree positions after sidewalk, entrance and path clearance checks. Harrowgate Park follows the municipal boundary with approximate paths. A few gameplay entrances remain at the perimeter. Existing street alignments, vehicles, electrical poles and transit models are retained. Added platforms, canopies and signs at Allegheny and Tioga use the existing El alignment. The generator clears 29 column positions at side streets, including their collision boxes. Station geometry, remaining supports, street furniture and landscaping are estimates.

## Rebuild

The compressed reference in `tools/philadelphia_geometry.json.gz` contains only geometry and selected classifications. The building records store the block ID, rings, approximate height in meters, property category, construction class, street and story count. The map frame uses meters east and south of the game's origin. The existing `world_layout.json` supplies authored entrances, streets and props. Preserve it as input and fallback.

Run `python3 tools/build_city.py` with Shapely 2.2 to regenerate `data/philadelphia.world` offline. It is gzip JSON prefixed with its little-endian uncompressed length. Run `python3 tools/city_paint.py` with Pillow to regenerate the original murals. Include the data, assets and shaders folders alongside the exported Windows executable and pack. The game should log "CITY Philadelphia exterior layer" when entering the open world.

## Data credits

City of Philadelphia open data is supplied as is and can lag changes on the ground. The building layer began with 2015 imagery and receives updates. The park paths use 2025 aerial imagery as a reference. The build contains no aerial imagery.

- [L&I building footprints and approximate heights](https://opendataphilly.org/datasets/building-footprints/)
- [Office of Property Assessment records](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/OPA_PROPERTIES_PUBLIC/FeatureServer/0)
- [Water Department parcel boundaries](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/PWD_PARCELS/FeatureServer/0)
- [Parks & Recreation property boundaries](https://opendataphilly.org/datasets/ppr-properties/)
- [Parks & Recreation tree inventory](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/ppr_tree_inventory_2026/FeatureServer/0)
- [Philadelphia 2025 aerial photographs](https://www.arcgis.com/home/item.html?id=d8bd8046bf0e445ab071698aa05217bf)
- [City terms and disclaimers](https://metadata.phila.gov/#help/help-faqs/what-are-the-terms-of-use/)
- Street network © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Street database and street-derived database components are available under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/).

## Checks

Run these from the project root with Godot 4.7.2. The location test checks the player capsule, nearby floor and F3 at launch. The doorway test walks both directions through every mission and raid entrance.

```
godot --headless --fixed-fps 60 -s tools/check_city.gd -- --mode=open --savedir=city_check --god
godot --headless --fixed-fps 60 -s tools/check_doorways.gd -- --mode=open --savedir=doors --god
godot --headless --fixed-fps 60 -s tools/check_parked_curbs.gd -- --mode=open --savedir=curb_checks
godot --headless --fixed-fps 60 -s tools/check_auto_cover.gd -- --mode=open --savedir=auto_cover --god
godot --headless --fixed-fps 60 -s tools/check_cover_peek.gd -- --mode=open --savedir=cover_peek
```
