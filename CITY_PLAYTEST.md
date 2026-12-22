# Kensington · Streets playtest

## Play

Run the Windows executable for the main menu, or use one of the location shortcuts in the playtest ZIP. F3 shows the average frame rate and frame time over the last half second. M opens the map. The Windows Streets build uses its own Godot user directory to keep earlier playtest saves separate. Both co-op clients need this version.

To launch from source with Godot 4.7.2, run the following command from the project root.

```
godot res://game.tscn -- --mode=open --windowed --meter --savedir=city
```

## Graphics

Press **Esc**, **P** or controller **Start** and select **Graphics**. From the title screen, use **Settings → Graphics**. Select a row with W/S or the D-pad, then adjust it with A/D, left/right, the mouse wheel or the on-screen arrows. Esc or B returns to the previous screen. The game stays paused in single player while you adjust the settings. Co-op keeps running.

F4 cycles through five presets. Auto adjusts the 3D resolution from 360p to 720p as frame times change. HD uses 720p and Full uses 480p. Balanced uses 480p with lighter street lighting, rain and distant scenery. Fast uses 360p and the lightest world detail. To customize a preset, set render resolution and world detail separately. Fixed resolutions go up to 1080p. The HUD stays at 480p or higher.

Display mode, MSAA, V-Sync, the frame limit and the FPS counter are independent of the presets. F3 toggles the counter. Auto accounts for lower frame limits and synchronized display rates. V-Sync support depends on the driver. Changes apply immediately and save in the graphics section of `user://settings.cfg`. **Restore Defaults** resets graphics without touching volume levels or campaign progress.

## Kensington Avenue shops and street traffic

Run **Kensington Avenue Shops.bat** to start by Remy Mini Market in daylight. This shortcut uses its own test save. The normal Open World start keeps the night setting. To compare frame rates, add `--notraffic` after `--mode=open` to disable civilian drivers.

46 shopfronts use trading names or shortened business names from Philadelphia's L&I business license records. Of these, 18 are on Kensington Avenue. The matching step projects the licensed site onto its named street, matches the side and facing of the frontage, and allows a maximum 12 m shift along the road. It only uses regular exterior panels. Real shops don't replace raid entrances. Sign colors, layouts, grilles, displays and product labels are original illustrations. The records do not establish which businesses are open today or exactly what their signs look like.

Civilian drivers follow 25 paths covering 18 streets. Route lengths add up to 12.9 km including opposing lanes. The generator uses OSM direction tags and checks a van's footprint against parked cars, mapped curbs and static obstacles every half metre. It trims obstructed ends. Drivers follow their streets through the intersections, slow for actors and stop for crossing traffic. Routes recycle at their ends. These cars are local street scenery, separate from courier and pursuit missions. They are not player vehicles. Co-op does not replicate the ambient traffic simulation.

## Map

The 72 playable blocks follow Philadelphia's mapped curb outlines in the game's meter-scale coordinate frame. The sidewalk mesh, curb ramps, territory map and parcel clipping use the same outlines. This replaces 11 blocks that had invented mid-block street cuts. It also removes or realigns parked cars along the altered curbs. The Russell Street cover test and mission vehicles keep their existing anchors.

The build uses 3,239 of 3,295 building outlines. More recent vacancy records cover most of 25 footprints. Another 31 lose too much usable area to street, doorway or gameplay clearances. The game preserves 234 playable exterior shells at existing activity locations. An additional 2,265 footprints beyond the boundary contribute to the distant skyline only. Adjacent background roofs of similar height are merged.

Approximate heights come from L&I, with story-based estimates for gaps. OPA descriptions guide facade selection, supplemented by 95 city land-use matches. The generator assigns one of three roof shades from median brightness within each footprint in the city's 2025 aerial imagery. These estimates can include tree cover, shadows and neighboring roofs. The illustrated materials, windows, trim, porches, doors, murals and remaining fictional shop signs are artistic interpretations. Current street photography has not been verified facade by facade.

The game marks usable portions of 201 vacant parcels supported by both Water Department parcel boundaries and property assessments. It uses 309 inventoried tree positions after clearance checks. Harrowgate Park follows the municipal boundary with approximate paths. Platforms, canopies and signs at Allegheny and Tioga follow the existing El alignment. The generator clears 29 column positions at side streets, including their collision boxes.

Municipal pole and intersection records guide placement of 395 wooden poles, 312 attached lamps, 116 under-track lights and 54 additional signal poles. The generator skips obstructed fixtures, moves some onto the nearest curb and hangs signs at 90 street junctions. At night, light from the attached fixtures falls on the road using instanced patches. Freestanding lamps use the existing pool of dynamic spotlights. Signals are static scenery. Station models, wires, remaining supports, fences, road markings and cars are approximations. Some streets end at the existing gameplay barriers.

## Rebuild

The compressed reference in `tools/philadelphia_geometry.json.gz` contains only geometry and selected classifications. The building records store the block ID, rings, approximate height in meters, property category, construction class, street and story count. The map frame uses meters east and south of the game's origin. The existing `world_layout.json` supplies authored entrances, streets and props. Preserve it as input and fallback.

The companion `tools/philadelphia_streets.json.gz` contains local curb rings in block order, use codes and roof classes in building order, larger land-use polygons, pole and control points and simplified background footprints. Keep both references together. These files store derived geometry and classes without any aerial tiles or property owner information.

Run `python3 tools/build_city.py` with Shapely 2.2 to regenerate `data/philadelphia.world` offline. It is gzip JSON prefixed with its little-endian uncompressed length. Run `python3 tools/city_paint.py` with Pillow to regenerate the original murals. Include the data, assets and shaders folders alongside the exported Windows executable and pack. The game should log "CITY Philadelphia exterior layer" when entering the open world.

After generating the city, run these commands in order. They use the existing local street and footprint data, the selected public business names and map points in `tools/kensington_shops.json`, Shapely 2.2, Pillow, NumPy and the Liberation font family. They require no network requests. Keep the sign atlas and the ordered shop list together when updating Windows builds.

```
python3 tools/build_corridor.py
python3 tools/paint_corridor.py
```

Ship `data/corridor.json`, `assets/kad/corridor.jpg` and `shaders/kad_house.gdshader` beside the normal content at their relative paths. The shop and route layer uses the same map projection as `tools/build_world_osm.py`. The OSM-derived route database in `data/corridor.json` is available under ODbL 1.0.

## Data credits

The source for the shop list is the [Philadelphia business licenses table](https://phl.carto.com/api/v2/sql?q=SELECT%20address,business_name,licensetype%20FROM%20business_licenses%20LIMIT%201). The selection uses active or issued records inside the playable district with retail, food service or repair activity. The game data excludes personal contact details.

City of Philadelphia open data is supplied as is and can lag changes on the ground. The building layer began with 2015 imagery and receives updates. The park paths use 2025 aerial imagery as a reference. The build contains no aerial imagery.

- [L&I building footprints and approximate heights](https://opendataphilly.org/datasets/building-footprints/)
- [Office of Property Assessment records](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/OPA_PROPERTIES_PUBLIC/FeatureServer/0)
- [Water Department parcel boundaries](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/PWD_PARCELS/FeatureServer/0)
- [Parks & Recreation property boundaries](https://opendataphilly.org/datasets/ppr-properties/)
- [Parks & Recreation tree inventory](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/ppr_tree_inventory_2026/FeatureServer/0)
- [Curb outlines](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/Curbs_No_Cartways/FeatureServer/0)
- [Street poles](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/Street_Poles/FeatureServer/0)
- [Intersection controls](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/Intersection_Controls/FeatureServer/0)
- [Land use](https://services.arcgis.com/fLeGjb7u4uXqeF9q/arcgis/rest/services/Land_Use/FeatureServer/0)
- [Philadelphia 2025 aerial photographs](https://www.arcgis.com/home/item.html?id=d8bd8046bf0e445ab071698aa05217bf)
- [City terms and disclaimers](https://metadata.phila.gov/#help/help-faqs/what-are-the-terms-of-use/)
- Street network © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Street database and street-derived database components are available under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/).

## Checks

Run these from the project root with Godot 4.7.2. The location test checks the player capsule, nearby floor and F3 at launch. The doorway test walks both directions through every mission and raid entrance.

```
godot --headless --fixed-fps 60 -s tools/check_corridor.gd -- --mode=open --savedir=traffic_check --god
godot --headless --fixed-fps 60 -s tools/check_city.gd -- --mode=open --savedir=city_check --god
godot --headless --fixed-fps 60 -s tools/check_doorways.gd -- --mode=open --savedir=doors --god
godot --headless --fixed-fps 60 -s tools/check_parked_curbs.gd -- --mode=open --savedir=curb_checks
godot --headless --fixed-fps 60 -s tools/check_auto_cover.gd -- --mode=open --savedir=auto_cover --god
godot --headless --fixed-fps 60 -s tools/check_cover_peek.gd -- --mode=open --savedir=cover_peek
```
