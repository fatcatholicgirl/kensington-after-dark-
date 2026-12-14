"""Compare boards: sheet crop | ortho front render | 3/4 render, one row per asset."""
import os
from PIL import Image, ImageDraw
ST = 'reference/sheet_env_street.jpg'; UG = 'reference/sheet_env_underground.jpg'; RH = 'reference/sheet_env_rowhouses.jpg'
B = {
 'street_buildings': [('bld_rowhouse', ST, (10, 45, 200, 250)), ('bld_shop', ST, (215, 45, 425, 250)), ('bld_warehouse', ST, (455, 40, 750, 250)), ('el_section', ST, (895, 15, 1370, 265))],
 'street_props': [('prop_phone_booth', ST, (36, 280, 112, 422)), ('prop_mailbox', ST, (144, 315, 209, 427)), ('prop_news_box', ST, (236, 310, 308, 421)), ('prop_trash_can', ST, (320, 332, 377, 416)),
                  ('prop_trash_bags', ST, (378, 350, 473, 411)), ('prop_pallet', ST, (484, 325, 593, 407)), ('prop_barrel', ST, (602, 310, 661, 407)), ('prop_dumpster_green', ST, (678, 298, 808, 398)), ('prop_dumpster_red', ST, (820, 298, 962, 400))],
 'street_details': [('fence_chainlink', ST, (997, 284, 1179, 413)), ('fence_gate', ST, (1187, 290, 1304, 413)), ('barrier_jersey_yellow', ST, (1308, 318, 1402, 406)), ('barrier_concrete', ST, (1403, 318, 1488, 403)),
                    ('det_elec_box', ST, (997, 446, 1132, 569)), ('det_meter_boxes', ST, (1165, 459, 1310, 572)), ('det_ac_unit', ST, (1344, 454, 1476, 547))],
 'street_vehicles': [('veh_van', ST, (17, 450, 271, 574)), ('veh_suv', ST, (284, 450, 504, 564)), ('veh_sedan', ST, (513, 464, 725, 558)), ('veh_police', ST, (736, 448, 942, 564))],
 'street_terrain': [('rubble_concrete', ST, (20, 600, 303, 700)), ('rubble_wood', ST, (307, 600, 531, 700)), ('grass_tufts', ST, (549, 600, 811, 700))],
 'rh_buildings': [('rh_row3', RH, (18, 100, 320, 310)), ('rh_narrow', RH, (360, 100, 450, 310)), ('rh_abandoned', RH, (485, 100, 602, 310)), ('rh_corner', RH, (624, 98, 852, 310)), ('rh_rear_wall', RH, (1330, 108, 1488, 288))],
 'rh_modules': [('rh_stoop', RH, (910, 150, 1060, 288)), ('rh_cellar_door', RH, (1075, 188, 1196, 290)), ('rh_bay_window', RH, (1195, 120, 1315, 255)), ('rh_parapet_bracket', RH, (718, 384, 866, 452)),
                ('rh_parapet_stepped', RH, (1024, 372, 1174, 450)), ('rh_awning_1', RH, (10, 510, 136, 570)), ('rh_fire_escape', RH, (345, 498, 515, 596))],
 'rh_doors_windows': [('rh_door_1', RH, (30, 370, 84, 468)), ('rh_door_4', RH, (236, 370, 292, 468)), ('rh_window_3', RH, (477, 372, 533, 466)), ('rh_window_4', RH, (547, 372, 604, 466)),
                      ('rh_railing_2', RH, (1300, 372, 1408, 466)), ('rh_fence_wood', RH, (678, 502, 782, 592))],
 'rh_street_props': [('rh_utility_pole', RH, (20, 620, 330, 756)), ('rh_street_lamp', RH, (334, 622, 425, 752)), ('rh_street_signs', RH, (1365, 505, 1476, 592)), ('rh_mailbox_usps', RH, (1245, 508, 1312, 592)),
                     ('rh_sedan', RH, (404, 650, 633, 738)), ('rh_dumpster', RH, (640, 636, 746, 740)), ('rh_recycle_bin', RH, (748, 660, 818, 738)), ('rh_pallets', RH, (928, 644, 1050, 735)),
                     ('rh_barrier_jersey', RH, (1228, 640, 1350, 738)), ('rh_traffic_cone', RH, (1434, 658, 1488, 722))],
 'ug_walls': [('ug_wall_plain', UG, (30, 83, 265, 295)), ('ug_wall_door', UG, (292, 83, 505, 295)), ('ug_wall_tunnel', UG, (530, 83, 757, 295)), ('ug_wall_vent', UG, (785, 83, 940, 295)), ('ug_wall_panels', UG, (965, 83, 1120, 295)), ('ug_pillar', UG, (1305, 83, 1478, 305))],
 'ug_structures': [('ug_staircase', UG, (18, 334, 278, 530)), ('ug_catwalk', UG, (308, 334, 583, 513)), ('ug_fence_gate', UG, (820, 334, 1043, 516)), ('ug_barrier_hazard', UG, (1179, 363, 1285, 466)), ('ug_crates', UG, (1307, 349, 1483, 498))],
 'ug_props': [('ug_pipe_l', UG, (15, 545, 173, 689)), ('ug_tank', UG, (362, 549, 583, 689)), ('ug_lockers', UG, (612, 552, 759, 689)), ('ug_shelving', UG, (795, 549, 962, 692)), ('ug_barrels', UG, (996, 576, 1140, 692)), ('ug_dumpster', UG, (1179, 568, 1360, 681)), ('ug_chair', UG, (1380, 564, 1469, 686))],
 'ug_lights': [('ug_light_fluorescent', UG, (37, 737, 261, 798)), ('ug_light_wall', UG, (305, 740, 359, 810)), ('ug_light_pendant', UG, (447, 721, 524, 801)), ('ug_exit_sign', UG, (601, 743, 686, 798)), ('ug_security_camera', UG, (759, 728, 857, 810)), ('ug_vent_fan', UG, (1106, 728, 1198, 813))],
 'rh_decals': [('rh_decal_kensington', RH, (760, 784, 855, 832)), ('rh_poster_missing', RH, (852, 776, 912, 858)), ('rh_poster_eviction', RH, (914, 778, 979, 858)), ('rh_manhole', RH, (378, 796, 448, 846)), ('rh_grass', RH, (520, 774, 604, 848))],
}
CW, CH = 300, 225
sheets = {}
os.makedirs('/workspace/uploads/ute_v2_assets', exist_ok=True)
for board, rows in B.items():
    img = Image.new('RGB', (CW * 3 + 40, 34 + len(rows) * (CH + 10)), (24, 25, 28)); d = ImageDraw.Draw(img)
    d.text((10, 8), f'{board}:  SHEET CROP  |  GODOT ORTHO FRONT  |  GODOT 3/4   (Compatibility renderer, 640x480 internal)', fill=(230, 220, 190))
    for i, (n, sh, box) in enumerate(rows):
        if sh not in sheets: sheets[sh] = Image.open(sh).convert('RGB')
        y = 34 + i * (CH + 10)
        tiles = [sheets[sh].crop(box)]
        for suf in ('front', '34'):
            p = f'shots/env_{n}_{suf}.png'
            tiles.append(Image.open(p).convert('RGB') if os.path.exists(p) else Image.new('RGB', (4, 3), (60, 0, 0)))
        for j, t in enumerate(tiles):
            t = t.copy(); t.thumbnail((CW, CH), Image.LANCZOS if j == 0 else Image.NEAREST)
            img.paste(t, (10 + j * (CW + 10) + (CW - t.width) // 2, y + (CH - t.height) // 2))
        d.text((14, y + 4), n, fill=(255, 240, 120))
    img.save(f'shots/env_compare_{board}.png'); print(board, img.size)
