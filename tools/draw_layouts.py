"""t92u: top-down floor plans of all 10 raid houses from data/raid_layouts.json -> one PNG."""
import json, sys, os, math
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
L = json.load(open(os.path.join(ROOT, "data", "raid_layouts.json")))["layouts"]
ORDER = ["K-004", "K-020", "K-014", "K-022", "K-039", "K-043", "K-033", "K-045", "K-063", "K-068"]
S = 21.0
F = lambda sz, b=False: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if b else ""), sz)
TYPE_COL = {"living": (232, 222, 200), "dining": (236, 214, 210), "kitchen": (214, 228, 232), "bed": (226, 214, 236), "bath": (206, 232, 226),
            "hall": (228, 232, 210), "shop": (238, 230, 196), "stock": (218, 210, 196), "count": (240, 206, 196), "office": (232, 200, 214),
            "annex": (205, 200, 196), "base": (200, 200, 205), "lab": (196, 222, 200)}
FLN = {-1: "BASEMENT", 0: "GROUND", 1: "FLOOR 2", 2: "FLOOR 3"}
PW = 260; PH = 470          # panel size per floor
SC = 25.0
def xmax(h): return max(r[1] for n, r in h["rooms"].items() if n in h["room_f"])
def pw(h): return (xmax(h) + 2.7 + 0.8) * SC + 24
def house_size(h): return int(len(h["floors"]) * pw(h) + 30), int((max(L[k]["D"] for k in ORDER) + 3.6) * SC + 110)

def draw_house(h):
    w, hh = house_size(h)
    im = Image.new("RGB", (w, hh), (250, 249, 245)); d = ImageDraw.Draw(im)
    T = h["tier"]; n_g = len(h["guards"])
    d.text((12, 8), "%s   T%d   %s" % (h["id"], T, h["name"]), fill=(20, 20, 20), font=F(17, True))
    d.text((12, 32), "%s  |  %d guards  |  %.1f x %.1f m%s" % ("ORIGINAL AF-5 LAYOUT" if h.get("orig") else "new layout", n_g, h["W"], h["D"],
            "  |  stash: %s  HVT: %s" % (h["stash_room"], h["hvt_room"])), fill=(70, 70, 70), font=F(11))
    rf = h["room_f"]; rooms = h["rooms"]; plan = h["plan"]; ann = plan.get("annex")
    for k, f in enumerate(h["floors"]):
        ox = 15 + k * pw(h); oy = 70
        d.text((ox, oy - 16), FLN[f], fill=(90, 90, 90), font=F(11, True))
        sc = SC; XM = xmax(h) + 0.3
        def P(x, z): return (ox + (x + 2.7) * sc, oy + 14 + (-z) * sc)
        # street edge + front door arrow
        if f == 0:
            d.line([P(-2.7, 0.35), P(XM, 0.35)], fill=(170, 170, 170), width=1)
            a = P(-1.6, 1.2); b = P(-1.6, 0.25)
            d.line([a, b], fill=(200, 30, 30), width=3); d.polygon([b, (b[0] - 5, b[1] - 7), (b[0] + 5, b[1] - 7)], fill=(200, 30, 30))
            d.text((a[0] - 14, a[1] - 14), "BREACH", fill=(200, 30, 30), font=F(8, True))
        for n, r in rooms.items():
            if rf.get(n, 9) != f: continue
            col = TYPE_COL.get(h.get("room_t", {}).get(n, ""), (226, 224, 218))
            d.rectangle([P(r[0], r[3]), P(r[1], r[2])], fill=col, outline=(40, 40, 40), width=3)
        for p in plan.get("props", []):
            if p[6] != f or p[1] in ("in_lamp", "in_trash", "in_mattress"): continue
            colp = (120, 150, 110) if p[1] == "in_stash_table" else ((150, 115, 80) if p[1] in ("barricade", "sandbags") else (165, 160, 150))
            d.rectangle([P(p[2], p[5]), P(p[3], p[4])], fill=colp)
        for o in plan["opens"]:
            kind, ax, c, a, b, of = o
            if of != f: continue
            if ax == "x": p0, p1 = P(a, c), P(b, c)
            else: p0, p1 = P(c, b), P(c, a)
            if kind in ("arch", "door", "hole", "front", "back", "fire", "annexdoor"):
                d.line([p0, p1], fill=col if False else (250, 249, 245), width=4)
                if kind in ("door", "front", "back", "fire"):
                    d.line([p0, p1], fill=(150, 95, 40), width=1)
                if kind == "hole":
                    d.line([p0, p1], fill=(130, 120, 110), width=1)
            elif kind == "board":
                d.line([p0, p1], fill=(150, 95, 40), width=5)
            elif kind == "sill":
                d.line([p0, p1], fill=(160, 200, 230), width=4)
        for st in plan["stairs"]:
            ax, c, a0, a1, lo, hi = st
            if f not in (lo, hi): continue
            if ax == "z": r = [P(c - 0.6, max(a0, a1)), P(c + 0.6, min(a0, a1))]; fa = P(c, a0); ta = P(c, a1)
            else: r = [P(min(a0, a1), c + 0.6), P(max(a0, a1), c - 0.6)]; fa = P(a0, c); ta = P(a1, c)
            d.rectangle(r, fill=(255, 255, 255), outline=(60, 60, 140), width=1)
            x0, y0 = r[0]; x1, y1 = r[1]
            if ax == "z":
                yy = y0
                while yy < y1: d.line([(x0, yy), (x1, yy)], fill=(150, 150, 200)); yy += 4
            else:
                xx = x0
                while xx < x1: d.line([(xx, y0), (xx, y1)], fill=(150, 150, 200)); xx += 4
            d.line([fa, ta], fill=(40, 40, 160), width=2)
            d.polygon([ta, (ta[0] + (fa[1] - ta[1]) * 0.0 - 4 + (0 if ax == "z" else 0), ta[1]), ta], fill=(40, 40, 160))
            d.ellipse([ta[0] - 3, ta[1] - 3, ta[0] + 3, ta[1] + 3], fill=(40, 40, 160))
            lab = ("UP %d" % (hi + 1 if hi >= 0 else 0)) if f == lo else "DN"
            if hi == 0 and f == 0: lab = "DN B"
            if lo == -1 and f == -1: lab = "UP G"
            if lo >= 0 and f == hi: lab = "DN"
            mid = ((fa[0] + ta[0]) / 2, (fa[1] + ta[1]) / 2)
            d.text((mid[0] + 7, mid[1] - 6), lab, fill=(40, 40, 160), font=F(9, True))
        fi = plan.get("fire")
        if fi and fi[3] == 3.0 * f and f > 0:
            d.rectangle([P(fi[0] - 0.8, -h["D"] - 0.12), P(fi[0] + 0.8, -h["D"] - 1.38)], outline=(90, 90, 90), width=2)
            d.line([P(fi[1], -h["D"] - 0.75), P(fi[2], -h["D"] - 0.75)], fill=(90, 90, 90), width=2)
            d.text(P(fi[0] - 0.8, -h["D"] - 1.5), "fire escape", fill=(90, 90, 90), font=F(8))
        if f == 0:
            d.rectangle([P(-2.6, -h["D"]), P(XM, -h["D"] - h.get("alley", 2.5))], outline=(190, 190, 190))
            d.text(P(-2.4, -h["D"] - 0.4), "back alley", fill=(150, 150, 150), font=F(8))
        for n, r in rooms.items():
            if rf.get(n, 9) != f: continue
            c = P((r[0] + r[1]) / 2, (r[2] + r[3]) / 2)
            d.text((c[0] - len(n) * 2.6, c[1] - 6), n, fill=(70, 70, 70), font=F(10))
        for g in h["guards"]:
            gi, room, arch, x, y, z = g[:6]; hvt = g[7]
            gf = rf.get(room, 0)
            if room == "backalley": gf = 0
            if gf != f: continue
            c = P(x, z)
            if hvt:
                pts = []
                for i in range(10):
                    rad = 9 if i % 2 == 0 else 4; a = -math.pi / 2 + i * math.pi / 5
                    pts.append((c[0] + math.cos(a) * rad, c[1] + math.sin(a) * rad))
                d.polygon(pts, fill=(235, 175, 20), outline=(80, 50, 0))
                d.text((c[0] + 9, c[1] - 7), "HVT", fill=(150, 90, 0), font=F(9, True))
            else:
                d.ellipse([c[0] - 5, c[1] - 5, c[0] + 5, c[1] + 5], fill=(215, 35, 30), outline=(90, 0, 0))
                if len(g) > 7 and g[9]:
                    d.text((c[0] + 6, c[1] - 6), "patrol", fill=(200, 40, 40), font=F(8))
        sx, sy, sz = h["stash"]
        if (sy < -1.4 and f == -1) or (-1.4 <= sy < 1.5 and f == 0) or (1.5 <= sy < 4.5 and f == 1) or (sy >= 4.5 and f == 2):
            c = P(sx, sz)
            d.rectangle([c[0] - 6, c[1] - 6, c[0] + 6, c[1] + 6], fill=(30, 150, 60), outline=(0, 60, 20))
            d.text((c[0] - 3, c[1] - 6), "S", fill=(255, 255, 255), font=F(10, True))
    return im

def main():
    tiles = [draw_house(L[k]) for k in ORDER]
    cw = max(t.size[0] for t in tiles); ch = max(t.size[1] for t in tiles)
    cols = 2; rows = 5
    W = cols * cw + 30; H = rows * ch + 120
    im = Image.new("RGB", (W, H), (236, 234, 228)); d = ImageDraw.Draw(im)
    d.text((20, 14), "KENSINGTON: AFTER DARK  -  Hong Shing row-house raids: 10 unique floor plans (front / street at the top)", fill=(15, 15, 15), font=F(22, True))
    lx = 20; ly = 52
    items = [("guard", (215, 35, 30)), ("HVT (boss)", (235, 175, 20)), ("stash", (30, 150, 60)), ("cover / furniture", (165, 160, 150)),
             ("barricade", (150, 115, 80)), ("stairs (arrow = up)", (40, 40, 160)), ("boarded door", (150, 95, 40)), ("half-wall pass-through", (160, 200, 230))]
    for name, col in items:
        d.rectangle([lx, ly, lx + 14, ly + 14], fill=col); d.text((lx + 20, ly), name, fill=(40, 40, 40), font=F(13)); lx += 40 + len(name) * 8
    d.text((20, 76), "Gaps in walls = open doorways / arches;  thin brown = door;  red arrow = the breach door (same street + front door for every house)", fill=(80, 80, 80), font=F(12))
    for i, t in enumerate(tiles):
        x = 15 + (i % cols) * cw; y = 104 + (i // cols) * ch
        im.paste(t, (x, y))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "shots", "raid_floorplans.png")
    im.save(out); print(out, im.size)

if __name__ == "__main__":
    main()
