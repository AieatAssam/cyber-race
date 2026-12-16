"""Fetch the pinned Poly Haven (CC0) scans that the nature builds read. Stdlib only.
    python3 tools/polyhaven.py                 download everything in ASSETS into nature/polyhaven/ (cached, md5-checked)
    python3 tools/polyhaven.py search models fern     list library assets whose id, tags or categories contain the term
    python3 tools/polyhaven.py info rock_07           metadata for one asset
The cache is raw download and is not committed; tools/flora.py and tools/preserve_kit.py turn it into game assets.
Credits live in nature/CREDITS.md."""
import hashlib, json, os, socket, sys, urllib.request

API = 'https://api.polyhaven.com'
CACHE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'nature', 'polyhaven')
UA = {'User-Agent': 'asset-fetch/1.0'}

# (id, type, resolution, format[, maps]). Textures fetch the listed maps; models fetch the glTF and everything it includes.
TEX_MAPS = ('Diffuse', 'nor_gl', 'Rough', 'AO', 'Displacement')
ASSETS = [
    # --- flora.py --------------------------------------------------------------
    ('fir_sapling', 'model', '2k', 'gltf'),
    ('pine_sapling_small', 'model', '2k', 'gltf'),
    ('fir_sapling_medium', 'model', '2k', 'gltf'),
    ('pine_sapling_medium', 'model', '2k', 'gltf'),
    ('island_tree_02', 'model', '2k', 'gltf'),
    ('fern_02', 'model', '2k', 'gltf'),
    ('grass_medium_01', 'model', '2k', 'gltf'),
    ('grass_medium_02', 'model', '2k', 'gltf'),
    ('dandelion_01', 'model', '2k', 'gltf'),
    ('celandine_01', 'model', '2k', 'gltf'),
    ('periwinkle_plant', 'model', '2k', 'gltf'),
    ('rock_moss_set_01', 'model', '2k', 'gltf'),
    ('rock_moss_set_02', 'model', '2k', 'gltf'),
    ('namaqualand_boulder_04', 'model', '2k', 'gltf'),
    ('namaqualand_boulder_03', 'model', '2k', 'gltf'),
    ('fern_02', 'alpha', '2k', 'jpg', ('Alpha',)),
    ('island_tree_02', 'alpha', '2k', 'jpg', ('leaves_alpha',)),
    ('grass_medium_01', 'alpha', '2k', 'jpg', ('Alpha',)),
    ('grass_medium_02', 'alpha', '2k', 'jpg', ('Alpha',)),
    ('dandelion_01', 'alpha', '2k', 'jpg', ('Alpha',)),
    ('celandine_01', 'alpha', '2k', 'jpg', ('Alpha',)),
    ('metasequoia_bark', 'texture', '2k', 'jpg'),
    ('pine_bark', 'texture', '2k', 'jpg'),
    ('jolcham_oak_bark_01', 'texture', '2k', 'jpg'),
    ('bark_willow', 'texture', '2k', 'jpg'),
    ('japanese_sycamore', 'texture', '2k', 'jpg'),
    ('bark_brown_02', 'texture', '2k', 'jpg'),
    ('forest_leaves_04', 'texture', '2k', 'jpg'),
    ('forest_leaves_02', 'texture', '2k', 'jpg'),
    ('forrest_ground_01', 'texture', '2k', 'jpg'),
    ('sparse_grass', 'texture', '2k', 'jpg'),
    ('mossy_rock', 'texture', '2k', 'jpg'),
    ('cliff_side', 'texture', '2k', 'jpg'),
    ('marble_cliff_01', 'texture', '2k', 'jpg'),
    ('marble_cliff_04', 'texture', '2k', 'jpg'),
    ('ganges_river_pebbles', 'texture', '2k', 'jpg'),
    ('river_small_rocks', 'texture', '2k', 'jpg'),
    ('brown_mud_03', 'texture', '2k', 'jpg'),
    # --- preserve_kit.py -------------------------------------------------------
    ('oak_veneer_01', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough')),
    ('wood_planks_grey', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    ('rust_coarse_01', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    ('concrete_layers_02', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    ('forest_leaves_03', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    ('rustic_stone_wall_02', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    ('grey_roof_tiles_02', 'texture', '1k', 'jpg', ('Diffuse', 'nor_gl', 'Rough', 'AO')),
    # --- moon_kit.py -----------------------------------------------------------
    ('moon_rock_01', 'model', '2k', 'gltf'),
    ('moon_rock_02', 'model', '2k', 'gltf'),
    ('moon_rock_03', 'model', '2k', 'gltf'),
    ('moon_rock_04', 'model', '2k', 'gltf'),
    ('moon_rock_05', 'model', '2k', 'gltf'),
    ('moon_rock_06', 'model', '2k', 'gltf'),
    ('moon_rock_07', 'model', '2k', 'gltf'),
    ('moon_meteor_02', 'texture', '2k', 'jpg'),
    ('moon_01', 'texture', '2k', 'jpg'),
    ('moon_04', 'texture', '2k', 'jpg'),
    ('moon_track_01', 'texture', '2k', 'jpg'),
    ('moon_dusted_03', 'texture', '2k', 'jpg'),
    ('rock_boulder_dry', 'texture', '2k', 'jpg'),
]

# Networks with a dead IPv6 route stall urllib for a minute per request (it has no happy-eyeballs): use IPv4.
_gai = socket.getaddrinfo
socket.getaddrinfo = lambda host, port, family=0, *a, **k: _gai(host, port, socket.AF_INET, *a, **k)

def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r: return r.read()

def api(path): return json.loads(get(API + path))

def fetch(url, dest, md5=None):
    if os.path.exists(dest) and os.path.getsize(dest): return False
    data = get(url)
    if md5 and hashlib.md5(data).hexdigest() != md5: raise IOError('md5 mismatch for ' + url)
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest + '.part', 'wb') as f: f.write(data)
    os.replace(dest + '.part', dest); return True

def safe(root, rel):
    """Include paths come from the server: keep them inside the asset's own folder."""
    p = os.path.normpath(os.path.join(root, rel))
    if not p.startswith(root + os.sep): raise IOError('unsafe path ' + rel)
    return p

def download(aid, kind, res, fmt, maps=TEX_MAPS):
    root = os.path.join(CACHE, aid); done = os.path.join(root, f'.done_{kind}_{res}_{fmt}')
    if os.path.exists(done): return
    files = api('/files/' + aid); n = 0
    if kind == 'model':
        g = files['gltf'][res]['gltf']
        n += fetch(g['url'], safe(root, os.path.basename(g['url'])), g.get('md5'))
        for rel, inc in g.get('include', {}).items(): n += fetch(inc['url'], safe(root, rel), inc.get('md5'))
    else:
        for m in maps:
            if m not in files: continue                     # not every set has AO or displacement
            e = files[m][res].get(fmt) or files[m][res]['png' if fmt == 'jpg' else 'jpg']
            n += fetch(e['url'], safe(root, os.path.basename(e['url'])), e.get('md5'))
    open(done, 'w').close(); print(f'{aid:28s} {kind:7s} {res} {n} files')

def find(aid, kind=''):
    """Path of a cached file: the .gltf for a model, or the first map whose name contains _kind (diff, nor_gl, rough, ao, disp, alpha, leaves_diff ...)."""
    root = os.path.join(CACHE, aid)
    for d in (root, os.path.join(root, 'textures')):
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            if f[0] != '.' and ((not kind and f.endswith('.gltf')) or (kind and ('_' + kind) in f.lower())): return os.path.join(d, f)
    raise FileNotFoundError(f'{aid} {kind or "gltf"} is not in {CACHE}: run python3 tools/polyhaven.py')

if __name__ == '__main__':
    a = sys.argv[1:]
    if a[:1] == ['search']:
        for k, v in sorted(api('/assets?t=' + a[1]).items()):
            if any(a[2] in s for s in [k] + v.get('tags', []) + v.get('categories', [])):
                print(f"{k:34s} {v.get('polycount', '')!s:9s} {'x'.join(str(round(d / 1000, 2)) for d in v.get('dimensions', []))} m  {','.join(v['categories'])}")
    elif a[:1] == ['info']: print(json.dumps(api('/info/' + a[1]), indent=1))
    else:
        for e in ASSETS: download(*e)
