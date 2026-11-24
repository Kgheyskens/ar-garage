"""Maakt de uitdagingen (seed.json → challenges) met haalbare doeltijden uit de simulator,
en zoekt per auto de beste build (onderdelen met de snelste totale tijd over alle circuits).
Gebruik: python tools/race/challenges.py"""
import json, itertools, math, os, sys
from functools import lru_cache
sys.path.insert(0, os.path.dirname(__file__))
from lapsim import load_track, race_time

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
SEED = os.path.join(ROOT, 'firebase/seed/seed.json')
seed = json.load(open(SEED, encoding='utf-8'))
cars, tracks, parts = seed['carModels'], seed['tracks'], seed['parts']
SLACK = 1.4   # doeltijd = ideale tijd × 1,4 (een gsm-rijder is geen ideale rijder)

def base(car):
    b = cars[car]['baseStats']; return (b['grip'], b['topSpeed'], b['acceleration'])

TR = {t: load_track(t) for t in tracks}

# (id, auto, circuit, titel, beloning)
LIST = [
    ('busje_monza', 'car_sprinter', 'monza', 'Bestelwagen op Monza', 1500),
    ('elfer_spa', 'car_porsche', 'spa', 'Eau Rouge in een 911', 2000),
    ('camaro_zandvoort', 'car_camaro', 'zandvoort', 'Muscle car in de duinen', 2000),
    ('boxster_imola', 'car_boxster', 'imola', 'Open dak in Imola', 2500),
    ('elfer_hungaroring', 'car_porsche', 'hungaroring', 'Bochtenwerk in Boedapest', 3000),
    ('camaro_interlagos', 'car_camaro', 'interlagos', 'Samba in São Paulo', 3000),
    ('boxster_marinabay', 'car_boxster', 'marinabay', 'Nachtrace in Singapore', 3500),
    ('exorcist_monza', 'car_exorcist', 'monza', 'Tempel van de snelheid', 3500),
    ('exorcist_jeddah', 'car_exorcist', 'jeddah', '1000 pk langs de Corniche', 4500),
    ('elfer_monaco', 'car_porsche', 'monaco', 'Tussen de vangrails van Monaco', 5000),
    ('boxster_monaco', 'car_boxster', 'monaco', 'Monaco zonder dak', 5000),
    ('busje_monaco', 'car_sprinter', 'monaco', 'Busje door Monaco (echt waar)', 6000),
]

# seizoensuitdagingen: enkel speelbaar tijdens dat thema; beloning = credits + limited-edition laks/onderdelen
# (id, seizoen, auto, circuit, titel, credits, onderdelen, laks)
SEASONAL = [
    ('xmas_sneeuwrit', 'christmas', 'car_porsche', 'spa', 'Sneeuwrit door Spa', 2000, [], ['xmas_snowpearl']),
    ('xmas_cadeau', 'christmas', 'car_sprinter', 'hungaroring', 'Cadeautjes rondbrengen', 3000, ['roof_xmas_tree'], ['xmas_red_glitter']),
    ('xmas_zuurstok', 'christmas', 'car_exorcist', 'monaco', 'Kerstrace in Monaco', 5000, ['spoiler_candycane'], []),
    ('hw_pompoen', 'halloween', 'car_camaro', 'zandvoort', 'Pompoenrace in de duinen', 2000, [], ['hw_pumpkin']),
    ('hw_spookrit', 'halloween', 'car_boxster', 'marinabay', 'Spookrit door Singapore', 3000, ['roof_pumpkin'], ['hw_witch_glitter']),
    ('hw_vleermuis', 'halloween', 'car_exorcist', 'jeddah', 'Vleermuizen boven Jeddah', 5000, ['spoiler_batwing'], []),
    ('easter_eierzoek', 'easter', 'car_boxster', 'imola', 'Eieren zoeken in Imola', 2000, [], ['easter_pink']),
    ('easter_mand', 'easter', 'car_sprinter', 'interlagos', 'Paasmand naar São Paulo', 3000, ['roof_egg_basket'], ['easter_mint']),
    ('easter_haas', 'easter', 'car_porsche', 'monaco', 'Haasje-over in Monaco', 5000, ['spoiler_easter'], []),
]
SEASON_NL = {'christmas': 'Kerst', 'halloween': 'Halloween', 'easter': 'Pasen'}

out = {}
for i, (cid, car, tr, title, reward) in enumerate(LIST):
    laps = tracks[tr]['laps']
    ideal = race_time(base(car), TR[tr], laps)
    target = math.ceil(ideal * SLACK * 2) / 2      # naar boven, op 0,5 s
    out[cid] = {'title': title, 'carId': car, 'trackId': tr, 'laps': laps, 'targetMs': int(target * 1000),
                'reward': reward, 'order': i,
                'description': f"Rij {laps} rondes {tracks[tr]['name']} met de {cars[car]['brand']} {cars[car]['model']} in minder dan {int(target // 60)}:{target % 60:04.1f}."}
    print(f'{cid:20s} ideaal {ideal:6.1f} s  doel {target:6.1f} s  +{reward}')
for i, (cid, season, car, tr, title, reward, rparts, rcols) in enumerate(SEASONAL):
    laps = tracks[tr]['laps']
    ideal = race_time(base(car), TR[tr], laps)
    target = math.ceil(ideal * SLACK * 2) / 2
    items = [parts[p]['name'] for p in rparts] + [seed['colors'][c]['name'] for c in rcols]
    out[cid] = {'title': title, 'carId': car, 'trackId': tr, 'laps': laps, 'targetMs': int(target * 1000),
                'reward': reward, 'order': 100 + i, 'season': season, 'rewardParts': rparts, 'rewardColors': rcols,
                'description': f"{SEASON_NL[season]}-uitdaging: rij {laps} rondes {tracks[tr]['name']} met de {cars[car]['brand']} {cars[car]['model']} "
                               f"in minder dan {int(target // 60)}:{target % 60:04.1f}. Limited edition: {', '.join(items)}."}
    print(f'{cid:20s} ideaal {ideal:6.1f} s  doel {target:6.1f} s  +{reward} {items}')
seed['challenges'] = out
json.dump(seed, open(SEED, 'w', encoding='utf-8'), indent=1, ensure_ascii=False)

# ---------------------------------------------------------------- beste build per auto
by_slot = {}
for k, p in parts.items():
    if p.get('limited'): continue   # limited edition telt niet mee voor de "beste build" (die is te koop)
    m = p['statModifiers']
    if not any(m.values()): continue
    by_slot.setdefault(p['slot'], []).append((k, (m.get('grip', 0), m.get('topSpeed', 0), m.get('acceleration', 0))))
slots = sorted(by_slot)
options = [[(None, (0, 0, 0))] + by_slot[s] for s in slots]

@lru_cache(None)
def score(st):
    # totale tijd van 1 vliegende ronde op elk circuit
    return sum(race_time(st, TR[t], 1, True) for t in tracks)

def clamp(v): return max(0, min(100, v))
best = {}
for car in cars:
    b = base(car)
    # alle combinaties → unieke stat-sommen (de tijd hangt enkel van de stats af)
    combos = {}
    opts = [[o for o in slot_opts if o[0] is None or car in parts[o[0]].get('compatibleModelIds', [car])] for slot_opts in options]
    for combo in itertools.product(*opts):
        st = tuple(clamp(b[i] + sum(c[1][i] for c in combo)) for i in range(3))
        price = sum(parts[c[0]]['price'] for c in combo if c[0])
        if st not in combos or price < combos[st][0]: combos[st] = (price, combo)
    # snoeien: enkel stat-sets die door geen enkele andere gedomineerd worden
    keys = sorted(combos, key=lambda s: -sum(s))
    front = []
    for s in keys:
        if not any(all(f[i] >= s[i] for i in range(3)) and f != s for f in front): front.append(s)
    st = min(front, key=lambda s: (round(score(s), 2), combos[s][0]))
    price, combo = combos[st]
    best[car] = {'stats': st, 'time': round(score(st), 1), 'base': round(score(tuple(map(clamp, b))), 1),
                 'parts': {slots[i]: c[0] for i, c in enumerate(combo) if c[0]}, 'price': price}
    print(car, best[car])
json.dump(best, open(os.path.join(os.path.dirname(__file__), 'best_builds.json'), 'w'), indent=1)
