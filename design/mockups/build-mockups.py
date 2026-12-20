# Builds the direction A mockups (Design canvas .dc.html files) from design/tokens.json. Image urls are canvas asset blobs.
import json
T = json.load(open("/home/user/family-meal-planner/design/tokens.json"))
C = {k: v["light"] for k, v in T["color"].items()}
B = "/_blob/"
IMG = {"b1": B+"2e5e0009b6a400806f58a6b52e5edc0d", "l1": B+"0fe09dd02a70d095b6b01c9a6cd8f35e", "d1": B+"be61a7a05cbca7482a434d49da5aad36", "d2": B+"17be695c711c803426791b17182bd229"}
ids = "3cb3afe72abc8b53bf35f30e56b21b1b eefef39f4afe71a770dad1ad3de8d00a c193270787043ce1813925afbcabb688 6d6192c8cb985951464180b18ce2a78f 31e52a98da17f0c956adda51af6e8eb1 071242813fffd5c496099d9cc48eb035 65c45dc960fc91318c082b5c1a600103 eedae342dba8d60ac2f85fc94f64fa77 280f9b8536ee9e24f4bb6396df283445 d85a91018339ef268fab879b594f0c35 61011dd975655ed1d2b3f2f7e8186d7a 95848e438f2b047c1a439d6a1d02c6db 52f256af14a44bd247e34bfac70257d1 11ef4aa963d491e063bd90bba006c800 7c640dc30d92f7141cf029c0b6e19be2 3a38e093bb072d9d10091233a5acfa14 bf2f788b7c4b62bcd95dea26e62c03e2".split()
P = dict(zip("app ban brd but car ched chk egg mlk mnc oat oni pep pot spg tom yog".split(), [B+i for i in ids]))
PEOPLE = {"S": ("Sam", C["person1"], C["onPersonLight"]), "A": ("Alex", C["person2"], C["onPersonDark"]), "M": ("Mia", C["person3"], C["onPersonLight"]), "L": ("Leo", C["person4"], C["onPersonDark"])}
SANS = "Inter, -apple-system, system-ui, sans-serif"
FONTS = "https://fonts.googleapis.com/css2?family=Rubik:wght@500;600&amp;family=Inter:wght@400;500;600&amp;display=swap"

def chips(ks, ring, size=26):
    s = "".join(f'<span title="{PEOPLE[k][0]}" style="width: {size}px; height: {size}px; margin-left: {0 if i == 0 else -6}px; border-radius: 50%; background: {PEOPLE[k][1]}; color: {PEOPLE[k][2]}; box-shadow: 0 0 0 2px {ring}; display: flex; align-items: center; justify-content: center; font: 600 {round(size*0.46)}px/1 Rubik, sans-serif">{k}</span>' for i, k in enumerate(ks))
    return f'<span role="img" aria-label="Eating: {", ".join(PEOPLE[k][0] for k in ks)}" style="display: flex; align-items: center; flex-shrink: 0">{s}</span>'

def label(t): return f'<span style="font: 600 12px/1 {SANS}; letter-spacing: 0.06em; text-transform: uppercase; color: {C["accentText"]}">{t}</span>'
SHADOW = "0 1px 2px rgba(35,32,30,0.06), 0 8px 24px rgba(35,32,30,0.07)"
ICON = {
 "Week": '<rect x="3.5" y="5" width="17" height="15" rx="3"/><path d="M3.5 9.5h17M8 3v4M16 3v4"/>',
 "Shop": '<path d="M4 6h2l2 10h10l2-7H7.2"/><circle cx="9.5" cy="19.5" r="1.2"/><circle cx="16.5" cy="19.5" r="1.2"/>',
 "Recipes": '<path d="M5 4.5h10.5a3 3 0 0 1 3 3V20H8a3 3 0 0 1-3-3z"/><path d="M5 17a3 3 0 0 1 3-3h10.5M9 8.5h6"/>',
 "Family": '<circle cx="9" cy="8.5" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0"/><circle cx="17" cy="9.5" r="2.4"/><path d="M15.5 14.2a4.5 4.5 0 0 1 5 4.8"/>',
 "Prices": '<path d="M12 3.5 20.5 12 12 20.5 3.5 12z"/><path d="M10 13.5c.3 1 1.1 1.5 2.1 1.5 1.2 0 2-.6 2-1.5 0-2-4-1-4-3 0-.9.8-1.5 1.9-1.5 1 0 1.7.5 2 1.3M12 7.5v1.3M12 15v1.3"/>',
 "back": '<path d="M14.5 5.5 8 12l6.5 6.5"/>', "check": '<path d="m6.5 12.5 3.5 3.5 7.5-8"/>', "photo": '<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><circle cx="9" cy="10.5" r="1.6"/><path d="m4.5 17 5-4.5 3.5 3 2.5-2 4 3.5"/>',
}
def svg(name, size=24, w=1.7): return f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{ICON[name]}</svg>'

def tabbar(active):
    items = "".join(f'<a href="#"{" aria-current=\"page\"" if n == active else ""} style="flex: 1; height: 50px; border-radius: 25px; {"background: " + C["soft"] + ";" if n == active else ""} color: {C["brand"] if n == active else C["mute"]}; text-decoration: none; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; font: {"600" if n == active else "500"} 11px/1 {SANS}">{svg(n)}{n}</a>' for n in ["Week", "Shop", "Recipes", "Family"])
    return f'<nav aria-label="Tabs" style="position: absolute; left: 16px; right: 16px; bottom: 26px; height: 62px; padding: 6px; box-sizing: border-box; border-radius: 31px; background: rgba(255,252,247,0.72); backdrop-filter: blur(24px) saturate(1.6); -webkit-backdrop-filter: blur(24px) saturate(1.6); border: 1px solid rgba(35,32,30,0.08); box-shadow: 0 10px 30px rgba(0,0,0,0.12); display: flex; gap: 4px">{items}</nav>'

def sidebar(active):
    items = "".join(f'<a href="#"{" aria-current=\"page\"" if n == active else ""} style="height: 44px; padding: 0 12px; border-radius: 12px; {"background: " + C["brand"] + "; color: " + C["onBrand"] + ";" if n == active else "color: " + C["ink"] + ";"} text-decoration: none; display: flex; align-items: center; gap: 12px; font: {"600" if n == active else "500"} 15px/1 {SANS}">{svg(n, 22)}{n}</a>' for n in ["Week", "Shop", "Family", "Recipes", "Prices"])
    return f'''<nav aria-label="Sections" style="width: 240px; flex-shrink: 0; box-sizing: border-box; margin: 12px 0 12px 12px; padding: 20px 12px; border-radius: 26px; background: rgba(255,252,247,0.72); backdrop-filter: blur(24px); -webkit-backdrop-filter: blur(24px); border: 1px solid rgba(35,32,30,0.08); display: flex; flex-direction: column; gap: 4px">
<div style="display: flex; align-items: center; gap: 10px; padding: 0 8px 18px"><svg width="30" height="30" viewBox="0 0 32 32" aria-hidden="true"><rect width="32" height="32" rx="8" fill="{C["brand"]}"/><path d="M6 15h20a10 10 0 0 1-20 0z" fill="{C["terracotta"]}"/><path d="M12 6.5c-1.4 1.6 1.4 2.9 0 4.6M16.5 6.5c-1.4 1.6 1.4 2.9 0 4.6M21 6.5c-1.4 1.6 1.4 2.9 0 4.6" stroke="#F4EFE6" stroke-width="1.7" fill="none" stroke-linecap="round"/></svg><span style="font: 600 17px/1.1 Rubik, sans-serif; color: {C["ink"]}">Family meals</span></div>
{items}
<div style="margin-top: auto; padding: 12px 8px 0; display: flex; align-items: center; gap: 10px">{chips(["S","A","M","L"], "#F7F3EC", 28)}<span style="font: 500 13px/1.3 {SANS}; color: {C["mute"]}">Our family</span></div>
</nav>'''

def meter(spent=86, total=110, lbl="Week's food"):
    pct = round(spent / total * 100)
    return f'''<div style="display: flex; flex-direction: column; gap: 8px">
<div style="display: flex; justify-content: space-between; align-items: baseline; gap: 12px"><span style="font: 500 13px/1 {SANS}; color: {C["mute"]}">{lbl}</span><span style="font: 500 13px/1 {SANS}; color: {C["mute"]}"><b style="font: 600 17px/1 Rubik, sans-serif; color: {C["ink"]}; font-variant-numeric: tabular-nums">£{spent}</b> of £{total}</span></div>
<div role="meter" aria-label="Budget" aria-valuenow="{spent}" aria-valuemin="0" aria-valuemax="{total}" style="height: 8px; border-radius: 4px; background: {C["track"]}; overflow: hidden"><div style="width: {pct}%; height: 100%; border-radius: 4px; background: {C["brand"]}"></div></div>
</div>'''

DAYS = [("Mon", "21"), ("Tue", "22"), ("Wed", "23"), ("Thu", "24"), ("Fri", "25"), ("Sat", "26"), ("Sun", "27")]
def strip():
    return '<div style="display: flex; gap: 6px">' + "".join(f'<button type="button"{" aria-current=\"date\"" if i == 0 else ""} aria-label="{d} {n} December" style="flex: 1; height: 58px; border: 0; padding: 0; border-radius: 14px; background: {C["brand"] if i == 0 else C["card"]}; color: {C["onBrand"] if i == 0 else C["ink"]}; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px; font: inherit"><span style="font: 500 11px/1 {SANS}; color: {C["onBrand"] if i == 0 else C["mute"]}">{d}</span><span style="font: 600 18px/1 Rubik, sans-serif">{n}</span></button>' for i, (d, n) in enumerate(DAYS)) + "</div>"

def page(title, w, h, body):
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="{FONTS}" rel="stylesheet">
<style>
body{{margin:0}}
a{{color:{C["brand"]}}}a:hover{{color:{C["ink"]}}}
</style>
</helmet>
<div style="width: {w}px; height: {h}px; position: relative; overflow: hidden; background: {C["background"]}; font-family: {SANS}; color: {C["ink"]}">
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''

# ---------- iPhone Week ----------
def tile(key, slot, name, ids):
    return f'''<article style="flex: 1; min-width: 0; background: {C["card"]}; border-radius: 20px; overflow: hidden; box-shadow: {SHADOW}; display: flex; flex-direction: column">
<img src="{IMG[key]}" alt="{name}" style="width: 100%; height: 104px; object-fit: cover; display: block">
<div style="padding: 10px 12px 12px; display: flex; flex-direction: column; gap: 6px">{label(slot)}<h3 style="margin: 0; font: 500 15px/1.25 Rubik, sans-serif">{name}</h3>{chips(ids, C["card"], 22)}</div>
</article>'''
iphone_week = page("iPhone, Week", 393, 852, f'''<div style="position: absolute; inset: 0; padding: 58px 16px 0; display: flex; flex-direction: column; gap: 12px">
<header style="display: flex; justify-content: space-between; align-items: flex-end">
<div style="display: flex; flex-direction: column; gap: 4px"><span style="font: 500 13px/1 {SANS}; color: {C["mute"]}">Monday 21 December</span><h1 style="margin: 0; font: 600 32px/1.05 Rubik, sans-serif; letter-spacing: -0.01em">This week</h1></div>
{chips(["S","A","M","L"], C["background"], 30)}
</header>
{strip()}
{meter()}
<p style="margin: 0; padding: 10px 12px; border-radius: 12px; background: {C["soft"]}; font: 500 13px/1.35 {SANS}">Leo is nut-free. Everything today is safe for him.</p>
<div style="display: flex; gap: 12px">{tile("b1", "Breakfast", "Porridge with banana", ["S","A","M","L"])}{tile("l1", "Lunch", "Cheese sandwich and an apple", ["M","L"])}</div>
<article style="background: {C["card"]}; border-radius: 24px; overflow: hidden; box-shadow: {SHADOW}">
<img src="{IMG["d2"]}" alt="Chicken and veg traybake" style="width: 100%; height: 132px; object-fit: cover; display: block">
<div style="padding: 10px 14px 12px; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px">
<div style="display: flex; flex-direction: column; gap: 6px">{label("Dinner")}<h3 style="margin: 0; font: 500 19px/1.2 Rubik, sans-serif">Chicken and veg traybake</h3><span style="font: 400 13px/1.3 {SANS}; color: {C["mute"]}">Makes enough for Tuesday's lunch.</span></div>
{chips(["S","A","M","L"], C["card"], 26)}
</div>
</article>
</div>
{tabbar("Week")}''')

# ---------- Shop data ----------
AISLES = [
 ("Fruit and veg", [("ban", "Bananas", "Tesco Small Bananas, 6", "£0.75", True), ("app", "Apples", "Braeburn Apples, 6", "£1.59", True), ("pot", "Potatoes", "British White Potatoes, 2kg", "£1.32", False), ("pep", "Peppers", "3 Mixed Peppers", "£1.75", False), ("oni", "Onions", "British Brown Onions, 1kg", "£0.95", False), ("car", "Carrots", "British Carrots, 1kg", "£0.75", False)]),
 ("Dairy and eggs", [("mlk", "Milk", "Semi Skimmed, 2 pints x 2", "£2.60", True), ("ched", "Cheddar", "Grated Mature Cheddar, 250g", "£1.99", False), ("but", "Butter", "Anchor Salted, 200g", "£1.60", False), ("egg", "Eggs", "Free Range, 6", "£0.99", False)]),
 ("Meat", [("chk", "Chicken thighs", "Thigh Fillets, 900g", "£5.39", False), ("mnc", "Beef mince", "Beef Mince, 500g", "£3.09", False)]),
 ("Cupboard and bakery", [("oat", "Porridge oats", "Porridge Oats, 1kg", "£0.85", True), ("brd", "Bread", "Soft White Medium, 800g", "£0.80", False), ("spg", "Spaghetti", "Spaghetti, 500g", "£0.75", False), ("tom", "Chopped tomatoes", "Chopped Tomatoes, 400g x 2", "£0.86", False)]),
]
def shop_row(k, ing, prod, price, done, sel=False):
    box = f'<span role="checkbox" aria-checked="{"true" if done else "false"}" aria-label="{ing}" style="width: 26px; height: 26px; flex-shrink: 0; border-radius: 50%; box-sizing: border-box; {"background: " + C["brand"] + "; color: #FFFFFF;" if done else "border: 2px solid " + C["line"] + "; color: transparent;"} display: flex; align-items: center; justify-content: center">{svg("check", 18, 2.4)}</span>'
    op = "opacity: 0.55;" if done else ""
    bg = f"background: {C['soft']}; border-radius: 14px;" if sel else ""
    return f'''<li style="display: flex; align-items: center; gap: 12px; padding: 8px; {bg}">
{box}
<img src="{P[k]}" alt="" style="width: 48px; height: 48px; border-radius: 12px; object-fit: contain; background: #FFFFFF; border: 1px solid {C["line"]}; flex-shrink: 0; {op}">
<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; {op}"><span style="font: 600 15px/1.2 {SANS}; {"text-decoration: line-through;" if done else ""}">{ing}</span><span style="font: 400 13px/1.25 {SANS}; color: {C["mute"]}; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{prod}</span></div>
<span style="font: 600 15px/1 Rubik, sans-serif; font-variant-numeric: tabular-nums; {op}">{price}</span>
</li>'''
def aisle(name, rows, sel=None):
    return f'<section style="display: flex; flex-direction: column; gap: 2px"><h2 style="margin: 0 0 4px 8px; font: 600 13px/1 {SANS}; letter-spacing: 0.06em; text-transform: uppercase; color: {C["accentText"]}">{name}</h2><ul style="margin: 0; padding: 4px; list-style: none; background: {C["card"]}; border-radius: 20px; box-shadow: {SHADOW}; display: flex; flex-direction: column">' + "".join(shop_row(*r, sel=(r[0] == sel)) for r in rows) + "</ul></section>"

basket = f'<span style="display: flex; align-items: center; gap: 6px; height: 34px; padding: 0 12px; border-radius: 17px; background: {C["brand"]}; color: {C["onBrand"]}; font: 600 14px/1 {SANS}">{svg("Shop", 18, 2)}4 of 16</span>'
iphone_shop = page("iPhone, Shop", 393, 852, f'''<div style="position: absolute; inset: 0; padding: 58px 16px 0; display: flex; flex-direction: column; gap: 14px">
<header style="display: flex; justify-content: space-between; align-items: flex-end"><div style="display: flex; flex-direction: column; gap: 4px"><span style="font: 500 13px/1 {SANS}; color: {C["mute"]}">For 21 to 27 December</span><h1 style="margin: 0; font: 600 32px/1.05 Rubik, sans-serif">Shop</h1></div>{basket}</header>
{meter(86, 110, "List total")}
{aisle(*AISLES[0])}
{aisle(AISLES[1][0], AISLES[1][1][:3])}
</div>
{tabbar("Shop")}''')

# ---------- Recipe ----------
ING6 = [("Chicken thighs", "900g"), ("Potatoes", "1.2kg"), ("Peppers", "3"), ("Onions", "2 medium"), ("Oil", "4 tbsp")]
STEPS = ["Heat the oven to 200C. Chop the potatoes, peppers and onions.", "Toss everything with the chicken and oil on a large tray.", "Roast for 35 to 40 minutes, until the chicken is cooked through."]
def ing_list(gap=0):
    return f'<ul style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column">' + "".join(f'<li style="display: flex; justify-content: space-between; gap: 12px; padding: 11px 0; border-bottom: 1px solid {C["line"]}; font: 400 16px/1.3 {SANS}"><span>{a}</span><span style="font-weight: 600; font-variant-numeric: tabular-nums">{b}</span></li>' for a, b in ING6) + "</ul>"
def steps():
    return '<ol style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 14px">' + "".join(f'<li style="display: flex; gap: 12px; font: 400 16px/1.45 {SANS}"><span style="width: 28px; height: 28px; flex-shrink: 0; border-radius: 50%; background: {C["soft"]}; color: {C["brand"]}; display: flex; align-items: center; justify-content: center; font: 600 14px/1 Rubik, sans-serif">{i+1}</span><span>{s}</span></li>' for i, s in enumerate(STEPS)) + "</ol>"
def stepper():
    b = f"width: 36px; height: 36px; border: 0; border-radius: 18px; background: {C['soft']}; color: {C['ink']}; font: 600 20px/1 Rubik, sans-serif"
    return f'<div style="display: flex; align-items: center; gap: 10px"><button type="button" aria-label="Fewer portions" style="{b}">−</button><span style="font: 600 17px/1 Rubik, sans-serif; min-width: 18px; text-align: center">6</span><button type="button" aria-label="More portions" style="{b}">+</button></div>'
META = f'<span style="font: 500 14px/1.3 {SANS}; color: {C["mute"]}">45 min · Nut-free · Dinner, Mon</span>'
LEFT = f'<p style="margin: 0; padding: 10px 12px; border-radius: 12px; background: {C["soft"]}; font: 500 14px/1.35 {SANS}">6 portions: 4 tonight, 2 for Tuesday\'s lunch.</p>'
glassbtn = f'<a href="#" aria-label="Back to week" style="position: absolute; top: 54px; left: 16px; width: 44px; height: 44px; border-radius: 22px; background: rgba(255,252,247,0.72); backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px); border: 1px solid rgba(35,32,30,0.08); color: {C["ink"]}; display: flex; align-items: center; justify-content: center">{svg("back", 22, 2)}</a>'
iphone_recipe = page("iPhone, Recipe", 393, 852, f'''<img src="{IMG["d2"]}" alt="Chicken and veg traybake" style="position: absolute; top: 0; left: 0; width: 393px; height: 300px; object-fit: cover; display: block">
{glassbtn}
<div style="position: absolute; top: 272px; left: 0; right: 0; bottom: 0; background: {C["background"]}; border-radius: 28px 28px 0 0; padding: 22px 20px 0; display: flex; flex-direction: column; gap: 14px">
<div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px"><div style="display: flex; flex-direction: column; gap: 6px"><h1 style="margin: 0; font: 600 26px/1.15 Rubik, sans-serif">Chicken and veg traybake</h1>{META}</div>{chips(["S","A","M","L"], C["background"], 26)}</div>
{LEFT}
<div style="display: flex; justify-content: space-between; align-items: center"><h2 style="margin: 0; font: 600 19px/1 Rubik, sans-serif">Ingredients</h2>{stepper()}</div>
{ing_list()}
<h2 style="margin: 6px 0 0; font: 600 19px/1 Rubik, sans-serif">Method</h2>
{steps()}
</div>''')

# ---------- iPad Week ----------
WEEK = [
 ("Mon", "21", [("b1", "Porridge with banana", "SAML"), ("l1", "Cheese sandwich and an apple", "ML"), ("d2", "Chicken and veg traybake", "SAML")]),
 ("Tue", "22", [(None, "Toast and jam", "SAML"), ("d2", "Traybake leftovers", "ML"), ("d1", "Spaghetti bolognese", "SAML")]),
 ("Wed", "23", [("b1", "Porridge with banana", "SAML"), (None, "Ham and cucumber sandwich", "ML"), (None, "Sausages, mash and peas", "SAML")]),
 ("Thu", "24", [(None, "Yoghurt, berries and oats", "SAML"), ("d1", "Bolognese leftovers", "ML"), (None, "Veggie chilli and rice", "SAML")]),
 ("Fri", "25", [(None, "Scrambled eggs on toast", "SAML"), (None, "Beans on toast", "SAML"), (None, "Wrap pizzas", "SAML")]),
 ("Sat", "26", [(None, "Crumpets and butter", "SAML"), (None, "Jacket potato, beans and cheese", "SAML"), (None, "Cottage pie", "SAML")]),
 ("Sun", "27", [("b1", "Porridge with banana", "SAML"), (None, "Lentil and carrot soup", "SAML"), (None, "Chicken curry and rice", "SAML")]),
]
def mini(key, name, who):
    pic = f'<img src="{IMG[key]}" alt="{name}" style="width: 100%; height: 76px; object-fit: cover; display: block">' if key else f'<div data-picture-slot style="width: 100%; height: 76px; background: {C["soft"]}; color: {C["mute"]}; display: flex; align-items: center; justify-content: center">{svg("photo", 22, 1.5)}</div>'
    return f'<article style="background: {C["card"]}; border-radius: 16px; overflow: hidden; box-shadow: {SHADOW}; display: flex; flex-direction: column">{pic}<div style="flex: 1; padding: 8px 9px 9px; display: flex; flex-direction: column; gap: 6px"><h3 style="margin: 0; font: 500 13px/1.25 Rubik, sans-serif; flex: 1">{name}</h3>{chips(list(who), C["card"], 18)}</div></article>'
hdr = '<div></div>' + "".join(f'<div style="height: 50px; border-radius: 14px; background: {C["brand"] if i == 0 else C["card"]}; color: {C["onBrand"] if i == 0 else C["ink"]}; display: flex; align-items: center; justify-content: center; gap: 6px"><span style="font: 500 13px/1 {SANS}; opacity: 0.85">{d}</span><span style="font: 600 18px/1 Rubik, sans-serif">{n}</span></div>' for i, (d, n, _) in enumerate(WEEK))
cols = hdr + "".join(f'<div style="align-self: center">{label(slot)}</div>' + "".join(mini(*WEEK[d][2][r]) for d in range(7)) for r, slot in enumerate(["Breakfast", "Lunch", "Dinner"]))
seg = f'<div role="group" aria-label="View" style="display: flex; padding: 3px; border-radius: 12px; background: {C["soft"]}"><button type="button" aria-pressed="true" style="height: 34px; padding: 0 14px; border: 0; border-radius: 10px; background: {C["card"]}; font: 600 14px/1 {SANS}; color: {C["ink"]}">Everyone</button><button type="button" aria-pressed="false" style="height: 34px; padding: 0 14px; border: 0; border-radius: 10px; background: transparent; font: 500 14px/1 {SANS}; color: {C["mute"]}">By person</button></div>'
ipad_week = page("iPad, Week", 1180, 820, f'''<div style="position: absolute; inset: 0; display: flex">
{sidebar("Week")}
<main style="flex: 1; min-width: 0; padding: 32px 28px 24px; display: flex; flex-direction: column; gap: 18px">
<header style="display: flex; justify-content: space-between; align-items: flex-end; gap: 24px"><div style="display: flex; flex-direction: column; gap: 4px"><span style="font: 500 14px/1 {SANS}; color: {C["mute"]}">21 to 27 December</span><h1 style="margin: 0; font: 600 34px/1.05 Rubik, sans-serif">This week</h1></div><div style="display: flex; align-items: center; gap: 20px">{seg}<div style="width: 260px">{meter()}</div></div></header>
<p style="margin: 0; padding: 10px 14px; border-radius: 12px; background: {C["soft"]}; font: 500 14px/1.35 {SANS}">Leo is nut-free. Every meal this week is safe for him. Leftovers cover two lunches.</p>
<div style="display: grid; grid-template-columns: 76px repeat(7, minmax(0, 1fr)); gap: 10px">{cols}</div>
</main>
</div>''')

# ---------- iPad Shop ----------
COMPARE = [("Aldi", "Thigh Fillets, 900g", "£5.39", "£5.99/kg", "Cheapest for 900g", True), ("Morrisons", "Thigh Fillets, 600g x 2", "£9.40", "£7.83/kg", "", False), ("Asda", "Thigh Fillets, 600g x 2", "£9.48", "£7.90/kg", "", False), ("Tesco", "Thigh Fillets, 600g x 2", "£9.00", "£7.50/kg", "Clubcard price", False)]
cmp = "".join(f'<li style="display: flex; align-items: center; gap: 12px; padding: 12px 14px; border-radius: 14px; {"background: " + C["soft"] + ";" if on else ""}"><div style="flex: 1; display: flex; flex-direction: column; gap: 3px"><span style="font: 600 15px/1.2 {SANS}">{r}</span><span style="font: 400 13px/1.2 {SANS}; color: {C["mute"]}">{p}{" · " + note if note else ""}</span></div><div style="display: flex; flex-direction: column; align-items: flex-end; gap: 3px"><span style="font: 600 16px/1 Rubik, sans-serif; font-variant-numeric: tabular-nums">{pr}</span><span style="font: 400 12px/1 {SANS}; color: {C["mute"]}">{u}</span></div></li>' for r, p, pr, u, note, on in COMPARE)
ipad_shop = page("iPad, Shop", 1180, 820, f'''<div style="position: absolute; inset: 0; display: flex">
{sidebar("Shop")}
<main style="flex: 1; min-width: 0; padding: 32px 28px 0; display: flex; gap: 24px">
<div style="width: 430px; flex-shrink: 0; display: flex; flex-direction: column; gap: 14px">
<header style="display: flex; justify-content: space-between; align-items: flex-end"><div style="display: flex; flex-direction: column; gap: 4px"><span style="font: 500 14px/1 {SANS}; color: {C["mute"]}">For 21 to 27 December</span><h1 style="margin: 0; font: 600 34px/1.05 Rubik, sans-serif">Shop</h1></div>{basket}</header>
{meter(86, 110, "List total")}
{aisle(AISLES[2][0], AISLES[2][1], sel="chk")}
{aisle(AISLES[1][0], AISLES[1][1])}
</div>
<section aria-label="Chicken thighs" style="flex: 1; min-width: 0; align-self: flex-start; background: {C["card"]}; border-radius: 24px; box-shadow: {SHADOW}; padding: 24px; display: flex; flex-direction: column; gap: 16px">
<div style="display: flex; gap: 20px; align-items: center"><img src="{P["chk"]}" alt="Aldi Chicken Thigh Fillets, 900g" style="width: 150px; height: 150px; object-fit: contain; border-radius: 18px; border: 1px solid {C["line"]}; background: #FFFFFF"><div style="display: flex; flex-direction: column; gap: 6px">{label("Meat")}<h2 style="margin: 0; font: 600 24px/1.15 Rubik, sans-serif">Chicken thighs</h2><span style="font: 400 15px/1.35 {SANS}; color: {C["mute"]}">You need 900g, for Monday's traybake and Tuesday's lunch.</span></div></div>
<h3 style="margin: 4px 0 0; font: 600 15px/1 {SANS}">Your shops</h3>
<ul style="margin: 0; padding: 0; list-style: none; display: flex; flex-direction: column; gap: 2px">{cmp}</ul>
<p style="margin: 0; font: 400 13px/1.4 {SANS}; color: {C["mute"]}">Prices checked this morning.</p>
</section>
</main>
</div>''')

# ---------- iPad Recipe ----------
ipad_recipe = page("iPad, Recipe", 1180, 820, f'''<div style="position: absolute; inset: 0; display: flex">
{sidebar("Week")}
<main style="flex: 1; min-width: 0; padding: 24px 28px; display: flex; gap: 28px">
<div style="width: 440px; flex-shrink: 0; display: flex; flex-direction: column; gap: 16px">
<div style="position: relative"><img src="{IMG["d2"]}" alt="Chicken and veg traybake" style="width: 440px; height: 440px; object-fit: cover; border-radius: 28px; display: block"><a href="#" aria-label="Back to week" style="position: absolute; top: 14px; left: 14px; width: 44px; height: 44px; border-radius: 22px; background: rgba(255,252,247,0.72); backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px); color: {C["ink"]}; display: flex; align-items: center; justify-content: center">{svg("back", 22, 2)}</a></div>
<div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px"><div style="display: flex; flex-direction: column; gap: 8px"><h1 style="margin: 0; font: 600 30px/1.1 Rubik, sans-serif">Chicken and veg traybake</h1>{META}</div>{chips(["S","A","M","L"], C["background"], 28)}</div>
{LEFT}
</div>
<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 16px; padding-top: 8px">
<div style="display: flex; justify-content: space-between; align-items: center"><h2 style="margin: 0; font: 600 22px/1 Rubik, sans-serif">Ingredients</h2>{stepper()}</div>
{ing_list()}
<h2 style="margin: 12px 0 0; font: 600 22px/1 Rubik, sans-serif">Method</h2>
{steps()}
</div>
</main>
</div>''')

FILES = {"iphone-week.dc.html": iphone_week, "iphone-shop.dc.html": iphone_shop, "iphone-recipe.dc.html": iphone_recipe, "ipad-week.dc.html": ipad_week, "ipad-shop.dc.html": ipad_shop, "ipad-recipe.dc.html": ipad_recipe}
for k, v in FILES.items():
    open(f"project/{k}", "w").write(v); print(k, len(v))
