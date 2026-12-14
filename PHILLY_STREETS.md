# Philly / Kensington street + block architecture (AF-7 Phase 1A.2 research)

Goal: the open world must read as real Philadelphia rowhouse streets. Scale doesn't need to be exactly 1:1; the targets below are scaled about 0.85-1.0x.

## Findings (with sources)
| Element | Real-world figure | Source |
|---|---|---|
| Rowhouse lot frontage | 12-16 ft typical (3.7-4.9 m), 14-20 ft in some plans; 14 ft x 72 ft lot example | AIA Philadelphia "Philadelphia Freedom" (lots 12-16 ft); RowHome Magazine "The Gridded Row Home Plan" (14-20 ft wide, 75-100 ft deep); phila.gov 3836 Mt Vernon St nomination (14 ft x 72 ft lot, 3 ft rear alley) |
| Rowhouse body | 2-3 stories, about 16 ft wide x 40 ft deep x 35 ft tall; 2-story main block about 30 ft deep + rear ell; facade rises straight from the sidewalk | is-architects "RE: Rowhouse"; Mt Vernon St nomination |
| Rows | built in rows of 6-20 identical houses per block face, shared party walls, stoop to door, rear yard about 20 ft | RowHome Magazine |
| Rear alleys | 3 ft to 3 ft 8 in pedestrian alleys behind rows (wider driveways in later blocks, about 10-12 ft) | Mt Vernon St nomination; Urban Morphology "The flexible urban grid" (quaternary pedestrian alleys) |
| Block subdivision | big blocks subdivided by secondary/tertiary "little" streets; North Philly example block 530 ft long with 65 ft and 48 ft deep parcel families, all houses facing the N-S streets (E-W streets see the end walls) | Urban Morphology 2023 (doi 10.51347/um27.0001) |
| Small streets | small streets about 6-20 ft wide with 4-9 ft sidewalks; main residential thoroughfares have cartways about 26 ft wide with 9-16 ft sidewalks | Washington Square West historic district nomination (Preservation Alliance) |
| Parking | narrow one-way streets with curbside parking leave a single moving lane; "parking on one side only" streets are common | AHF "Narrow streets" guide; r/philadelphia threads |
| Sidewalk zones | building zone min 1.5 ft (stoops/awnings intrude); furnishing zone at the curb holds trees, lights, hydrants and poles (1.5 ft from curb face); low-density min 10 ft total, shared-narrow min 5 ft | Philadelphia Complete Streets Design Handbook 2024 (4.3, 4.4) |
| Curbs | granite curb 6 in wide x 18 in deep (about 6-7 in exposed face) | Philadelphia Right-of-Way Improvement Standards; PSES 2025 |
| Corner curb radius | existing radii commonly 10-12 ft or less | Complete Streets Handbook |
| Crosswalks | 10 ft wide outside Center City (15 ft in Center City) | Complete Streets Handbook |
| Kensington Ave | about 70 ft property line to property line at K&A; 2-lane two-way with parking/loading, bike lanes and sidewalks both sides; the El rides on double-column steel bents (column pairs at the curb/parking lane); 5-leg intersections where the diagonal avenue cuts the grid | DVRPC "G Street and Kensington Avenue Road Safety Audits" (2013); Philly & Stuff "Frankford El... K and A" (Sanborn 70 ft); PhillyVoice gusset-plate art 2026 |
| Stoops | marble steps, from a single slab to about 4 risers, sometimes with iron/brass rails; the social space of the block | Solo Realty "Philly's Marble Stoops"; 14th Street Magazine "Step Into the Past" |
| Kensington porches | caged porches / iron gates ("cobertizos", rejas) fencing about 3 ft of sidewalk in front of the door; aluminum/fiberglass awnings are common later additions | Hidden City "The Cobertizos of Kensington"; Inquirer 2018; phila.gov Rowhouse Manual |

## Numbers used in the generator (tools/build_layout.py, "PHILLY" constants)
| Item | Game value | Real |
|---|---|---|
| Residential one-way street, curb to curb | 8.0 m (parking one side) | 26 ft about 7.9 m |
| Little street (block splits) | 5.2 m, no parking | 6-20 ft |
| Major cross streets (wide in the trace) | kept wider, up to 13 m | |
| Kensington Ave curb to curb | 15.0 m, parking both sides, columns 0.5 m off each curb | about 70 ft ROW minus 2 x 10 ft sidewalks = 50 ft about 15 m |
| Sidewalk | 2.3 m residential, 3.0 m on Kensington Ave | 9-16 ft main, 4-9 ft small |
| Curb | 0.15 m step, granite-grey face; collision is a 27 deg ramp so the player steps up | 6-7 in |
| Corner curb radius | 3.0 m | 10-12 ft |
| Crosswalk | 3.0 m wide ladder bars, faded; stop bar | 10 ft |
| Rowhouse frontage | 4.4-5.0 m, 2-story (7.6 m) mostly, some 3-story (10.4 m) | 14-16 ft, 2-3 stories |
| Rowhouse depth | 11-12 m main block | 30-40 ft |
| Rear alley | 3.2 m | 3-12 ft |
| Rear yard | 2-5 m behind each row, 1.9 m yard walls on the alley | about 20 ft |
| Stoop | 3 marble risers, 0.18 m each (0.54 m), 1.4 wide, 0.9 deep | 1-4 risers |
| Porch awning | 40% of houses, aluminum striped, 2.6 m up | Kensington |
| Corner stores | at about 35% of residential block corners, on the end house | Kensington |
| Utility poles | one side of each street, about every 30 m, wired | |
| Hydrants | about 1 per block corner, in the furnishing zone | |
| Street trees | sparse tree pits (Kensington is thin on trees) | |
