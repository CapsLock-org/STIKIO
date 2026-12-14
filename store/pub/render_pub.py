"""Pub Stikio : 17,5 s, 1080x1920, 30 i/s, sans voix off.

Le sticker est le petit chien qui chante (modèle fond vert, sources/chien-fond-vert.mp4),
détouré image par image et synchronisé avec sa phrase chantée.

  python render_pub.py --sheet 1,3,4.5 planche.png   planche de contrôle
  python render_pub.py --png 4.5 image.png           une image
  python render_pub.py --video sortie.mp4            vidéo muette
  python render_pub.py --audio sortie.wav            piste son
"""
import collections
import functools
import math
import os
import subprocess
import sys
import wave

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = 'C:/Users/paisible/Work/Android/CAPSLOCK/stikio'
PUB = ROOT + '/store/pub'
APP_FONTS = ROOT + '/assets/google_fonts'
POPPINS = PUB + '/fonts'
DOG_PATH = PUB + '/sources/chien-fond-vert.mp4'
MARK_PATH = ROOT + '/assets/brand/splash.png'
CAPS_PATH = ('C:/Users/paisible/Downloads/Capslock-Dossier-complet/'
             'Capslock-Dossier-complet/02-Fichiers-de-marque/01-logos/png/'
             'capslock-horizontal-blanc-512px.png')

W, H, FPS = 1080, 1920, 30
LZ = Image.Resampling.LANCZOS
BC = Image.Resampling.BICUBIC


def hexc(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


VIOLET = hexc('6C3BFF')
VIOLET_D = hexc('3D1DB0')
SOLEIL = hexc('FFC933')
ENCRE = hexc('1B1033')
ENCRE_D = hexc('5B4F7D')
PAPIER = hexc('FBF8FF')
LAVANDE = hexc('E9E2FF')
WHITE = (255, 255, 255, 255)
ROSE = hexc('FF4F7B')
VERT = hexc('3CCB7F')

# Une seule famille, simple : Poppins.
P_REG = 'Poppins-Regular'
P_MED = 'Poppins-Medium'
P_SEMI = 'Poppins-SemiBold'
P_BOLD = 'Poppins-Bold'
P_XB = 'Poppins-ExtraBold'
P_BLACK = 'Poppins-Black'
# Polices de l'appli, montrées seulement dans le choix de police du studio.
APP_TILE_FONTS = [('Bangers-Regular', 48), ('BricolageGrotesque-ExtraBold', 42),
                  ('Pacifico-Regular', 36), ('LuckiestGuy-Regular', 40)]

# Textes par langue : PUB_LANG=fr (par défaut) ou PUB_LANG=en.
LANG = os.environ.get('PUB_LANG', 'fr')
TXT = {
    'fr': {
        'hook': ('Et si', 'tes stickers', 's’exprimaient ?'),
        'cap1': ('Une photo', 'Le fond s’enlève tout seul'),
        'cap2': ('Ajoute du son', 'Ta voix, une musique, un bruitage'),
        'cap3': ('Envoie sur WhatsApp', 'Avec le son'),
        'add': 'Ajouter',
        'chips': ('Détourer', 'Gomme', 'Fond', 'Recadrer', 'Ombre'),
        'tools': ('Image', 'Texte', 'Son', 'Emoji', 'Dessin'),
        'cutting': 'Détourage',
        'cut_done': 'Fond enlevé',
        'group': ('LC', 'Les copains', 'Léa, Sam, toi'),
        'msg1': ('Léa', 'On fête ça ce soir ?', '21:02'),
        'msg3': ('Sam', 'MDR, y a le son !', '21:03'),
        'message': 'Message',
        'lol': 'MDR',
        'yes': 'OUI !',
        'benefit': (('Crée tes', False), ('stickers', False), ('sonores !', True)),
        'tagline': 'Tes stickers, avec du son.',
        'free_on': 'Gratuit sur',
        'by': 'par',
    },
    'en': {
        'hook': ('What if', 'your stickers', 'made some noise?'),
        'cap1': ('Pick a photo', 'The background disappears automatically'),
        'cap2': ('Add sound', 'Your voice, music, sound effects'),
        'cap3': ('Send it on WhatsApp', 'Sound included'),
        'add': 'Add',
        'chips': ('Cut out', 'Eraser', 'Background', 'Crop', 'Shadow'),
        'tools': ('Image', 'Text', 'Sound', 'Emoji', 'Draw'),
        'cutting': 'Cutting out',
        'cut_done': 'Background removed',
        'group': ('TC', 'The crew', 'Emma, Sam, you'),
        'msg1': ('Emma', 'Party tonight?', '9:02 PM'),
        'msg3': ('Sam', 'LOL, it has sound!', '9:03 PM'),
        'message': 'Message',
        'lol': 'LOL',
        'yes': 'YES!',
        'benefit': (('Make your', False), ('own sound', True), ('stickers!', False)),
        'tagline': 'Your stickers, with sound.',
        'free_on': 'Free on',
        'by': 'by',
    },
}[LANG]
# ---------------------------------------------------------------- timing
# Passages chantés du modèle (secondes dans la source), coupés sur des silences de la piste.
HOOK_SRC, HOOK_D = 0.00, 3.55              # le début du mème, jusqu'au premier silence
SONG_SRC, SONG_D = 4.10, 6.20              # le son du sticker, joué d'un seul tenant
HOOK_LINE_T = (-0.12, 0.30, 0.75)          # Et si / tes stickers / s'exprimaient ?
T_DOG_HOOK = -0.25                         # le chien est là dès la première image
DOG_HOOK = (0.00, HOOK_D, 'hook')          # (début, durée, passage) : le chien chante
T_HOOK_OUT = HOOK_D
T_PHONE = T_HOOK_OUT + 0.10
T_CAP1 = T_PHONE + 0.20
T_SCAN, SCAN_D = T_PHONE + 0.65, 1.00
T_CAP1_OUT = T_PHONE + 2.90
T_CAP2 = T_PHONE + 3.03
T_TAP_SON = T_PHONE + 3.15
T_TAP_PLAY = T_PHONE + 3.57                # on ajoute le son...
SONG_A = T_PHONE + 3.65                    # ...et il chante sans coupure jusque dans WhatsApp
SONG_B = SONG_A + SONG_D
SONG = (SONG_A, SONG_D, 'song')
T_BADGE = SONG_A + 0.55
T_TAP_TEXT = SONG_A + 0.95
T_WOW = SONG_A + 1.15
T_TAP_ADD = SONG_A + 1.85
T_CAP2_OUT = SONG_A + 1.92
T_SLIDE = SONG_A + 2.02
T_CAP3 = SONG_A + 2.05
T_SEND = SONG_A + 2.50
PLAY_A, PLAY_B = T_SEND, SONG_B            # lecture dans la discussion
T_MSG3 = SONG_A + 4.60
T_WIPE1 = SONG_B + 0.05
BEN_T = (T_WIPE1 + 0.25, T_WIPE1 + 0.39, T_WIPE1 + 0.53)   # Crée tes / stickers / sonores !
FLOAT_T = (T_WIPE1 + 0.30, T_WIPE1 + 0.40, T_WIPE1 + 0.55)
T_DOG_BEN = T_WIPE1 + 0.45
T_WIPE2 = T_WIPE1 + 2.35
T_MARK = T_WIPE2 + 0.12
T_WORDMARK = T_WIPE2 + 0.45
T_CTA = T_WIPE2 + 0.80
BEAT0 = T_PHONE                            # la musique démarre avec le téléphone
T_SHINE = BEAT0 + 14.5                     # accord final (sur le temps), reflet sur les boutons
DUR = round(T_SHINE + 1.5, 2)
N_FRAMES = int(FPS * DUR)
DOG_PLAYS = ((DOG_HOOK, HOOK_SRC), (SONG, SONG_SRC))


# ---------------------------------------------------------------- utils
def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def prog(t, s, d):
    return clamp((t - s) / d)


def e_out(x):
    return 1 - (1 - x) ** 3


def e_in(x):
    return x ** 3


def e_io(x):
    return 4 * x ** 3 if x < 0.5 else 1 - (-2 * x + 2) ** 3 / 2


def e_back(x, s=2.0):
    if x <= 0:
        return 0.0
    if x >= 1:
        return 1.0
    x -= 1
    return 1 + (s + 1) * x ** 3 + s * x ** 2


def lerp(a, b, x):
    return a + (b - a) * x


@functools.lru_cache(None)
def font(name, size):
    folder = POPPINS if name.startswith('Poppins') else APP_FONTS
    return ImageFont.truetype(f'{folder}/{name}.ttf', size)


@functools.lru_cache(None)
def txt(s, fname, size, fill, stroke=0, sfill=None, pad=None):
    """Texte sur une boîte de hauteur fixe (ligne de base commune)."""
    f = font(fname, size)
    asc, desc = f.getmetrics()
    p = (stroke + 6) if pad is None else pad
    w = int(math.ceil(f.getlength(s))) + 2 * p
    h = asc + desc + 2 * p
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((p, p + asc), s, font=f, fill=fill, anchor='ls',
                            stroke_width=stroke, stroke_fill=sfill)
    return im


def tight(im):
    return im.crop(im.getbbox())


def fit(text, fname, size, maxw):
    while font(fname, size).getlength(text) > maxw and size > 10:
        size -= 2
    return size


SS = 4


@functools.lru_cache(None)
def rrect(w, h, r, fill, outline=None, ow=0):
    big = Image.new('RGBA', (w * SS, h * SS), (0, 0, 0, 0))
    ImageDraw.Draw(big).rounded_rectangle(
        [0, 0, w * SS - 1, h * SS - 1], radius=r * SS, fill=fill,
        outline=outline, width=ow * SS)
    return big.resize((w, h), LZ)


@functools.lru_cache(None)
def disc(d, fill, outline=None, ow=0):
    big = Image.new('RGBA', (d * SS, d * SS), (0, 0, 0, 0))
    ImageDraw.Draw(big).ellipse([0, 0, d * SS - 1, d * SS - 1], fill=fill,
                                outline=outline, width=ow * SS)
    return big.resize((d, d), LZ)


@functools.lru_cache(None)
def _lut(a):
    return [int(round(v * a)) for v in range(256)]


def with_alpha(im, a):
    if a >= 0.999:
        return im
    im = im.copy()
    im.putalpha(im.getchannel('A').point(_lut(round(a, 3))))
    return im


_SCALED = collections.OrderedDict()


def scaled(im, scale):
    w = max(1, int(round(im.width * scale)))
    h = max(1, int(round(im.height * scale)))
    key = (id(im), w, h)
    hit = _SCALED.get(key)
    if hit is not None:
        _SCALED.move_to_end(key)
        return hit
    out = im.resize((w, h), BC if scale > 0.5 else LZ)
    _SCALED[key] = out
    if len(_SCALED) > 200:
        _SCALED.popitem(last=False)
    return out


def blit(dst, im, x0, y0):
    sx0, sy0 = max(0, -x0), max(0, -y0)
    sx1 = min(im.width, dst.width - x0)
    sy1 = min(im.height, dst.height - y0)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    if (sx0, sy0, sx1, sy1) != (0, 0, im.width, im.height):
        im = im.crop((sx0, sy0, sx1, sy1))
    dst.alpha_composite(im, (x0 + sx0, y0 + sy0))


def put(dst, im, x, y, scale=1.0, rot=0.0, alpha=1.0, anchor='c'):
    if im is None or alpha <= 0.004 or scale <= 0.01:
        return
    if abs(scale - 1) > 1e-3:
        im = scaled(im, scale)
    if abs(rot) > 0.05:
        im = im.rotate(rot, resample=BC, expand=True)
    im = with_alpha(im, alpha)
    if anchor == 'c':
        blit(dst, im, int(round(x - im.width / 2)), int(round(y - im.height / 2)))
    elif anchor == 'l':
        blit(dst, im, int(round(x)), int(round(y - im.height / 2)))
    elif anchor == 'r':
        blit(dst, im, int(round(x - im.width)), int(round(y - im.height / 2)))
    else:
        blit(dst, im, int(round(x)), int(round(y)))


def ring_np(r, w, color, alpha, a0=None, a1=None):
    if alpha <= 0.01 or r <= 1:
        return None
    R = int(r + w + 2)
    yy, xx = np.ogrid[-R:R, -R:R]
    d = np.sqrt((xx * xx + yy * yy).astype(np.float32))
    a = np.clip(w / 2 - np.abs(d - r) + 0.5, 0, 1)
    if a0 is not None:
        ang = np.degrees(np.arctan2(yy, xx))
        a = a * ((ang >= a0) & (ang <= a1))
    im = np.zeros((2 * R, 2 * R, 4), np.uint8)
    im[..., 0:3] = color[:3]
    im[..., 3] = (a * 255 * alpha).astype(np.uint8)
    return Image.fromarray(im, 'RGBA')


def P(*v):
    return [int(round(x)) for x in v]


# ---------------------------------------------------------------- icons
@functools.lru_cache(None)
def icon(name, color, size=44):
    S = size * SS
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = color
    lw = int(S * 0.095)
    if name == 'image':
        d.rounded_rectangle(P(S * .1, S * .16, S * .9, S * .84), radius=int(S * .14), outline=c, width=lw)
        d.ellipse(P(S * .58, S * .3, S * .72, S * .44), fill=c)
        d.polygon([(S * .2, S * .74), (S * .42, S * .46), (S * .64, S * .74)], fill=c)
    elif name == 'texte':
        d.rounded_rectangle(P(S * .16, S * .14, S * .84, S * .3), radius=int(S * .04), fill=c)
        d.rounded_rectangle(P(S * .42, S * .14, S * .58, S * .88), radius=int(S * .04), fill=c)
    elif name == 'son':
        hs = [0.36, 0.64, 0.88, 0.5]
        bw, gap = S * 0.13, S * 0.08
        x0 = (S - (4 * bw + 3 * gap)) / 2
        for i, h in enumerate(hs):
            x = x0 + i * (bw + gap)
            d.rounded_rectangle(P(x, (S - S * h) / 2, x + bw, (S + S * h) / 2), radius=int(bw / 2), fill=c)
    elif name == 'emoji':
        d.ellipse(P(S * .1, S * .1, S * .9, S * .9), outline=c, width=lw)
        d.ellipse(P(S * .33, S * .33, S * .43, S * .46), fill=c)
        d.ellipse(P(S * .57, S * .33, S * .67, S * .46), fill=c)
        d.arc(P(S * .3, S * .36, S * .7, S * .72), 25, 155, fill=c, width=lw)
    elif name == 'dessin':
        d.line(P(S * .3, S * .7, S * .8, S * .2), fill=c, width=int(S * .2))
        d.polygon([(S * .12, S * .88), (S * .2, S * .58), (S * .42, S * .8)], fill=c)
    elif name == 'close':
        d.line(P(S * .2, S * .2, S * .8, S * .8), fill=c, width=lw)
        d.line(P(S * .8, S * .2, S * .2, S * .8), fill=c, width=lw)
    elif name == 'back':
        d.line(P(S * .2, S * .5, S * .82, S * .5), fill=c, width=lw)
        d.line(P(S * .2, S * .5, S * .48, S * .22), fill=c, width=lw)
        d.line(P(S * .2, S * .5, S * .48, S * .78), fill=c, width=lw)
    elif name == 'play':
        d.polygon([(S * .3, S * .18), (S * .3, S * .82), (S * .84, S * .5)], fill=c)
    elif name == 'plus':
        d.rounded_rectangle(P(S * .42, S * .14, S * .58, S * .86), radius=int(S * .06), fill=c)
        d.rounded_rectangle(P(S * .14, S * .42, S * .86, S * .58), radius=int(S * .06), fill=c)
    elif name == 'pause':
        d.rounded_rectangle(P(S * .24, S * .18, S * .42, S * .82), radius=int(S * .05), fill=c)
        d.rounded_rectangle(P(S * .58, S * .18, S * .76, S * .82), radius=int(S * .05), fill=c)
    elif name == 'mic':
        d.rounded_rectangle(P(S * .36, S * .08, S * .64, S * .58), radius=int(S * .14), fill=c)
        d.arc(P(S * .2, S * .24, S * .8, S * .72), 0, 180, fill=c, width=int(lw * .8))
        d.line(P(S * .5, S * .72, S * .5, S * .9), fill=c, width=int(lw * .8))
    elif name == 'sparkle':
        cx = cy = S / 2
        pts = []
        for k in range(8):
            r = S * 0.48 if k % 2 == 0 else S * 0.13
            a = math.pi / 4 * k - math.pi / 2
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        d.polygon(pts, fill=c)
    return im.resize((size, size), LZ)


def stickerize(im, border=14, shadow=True):
    pad = border * 3
    big = Image.new('RGBA', (im.width + 2 * pad, im.height + 2 * pad), (0, 0, 0, 0))
    big.alpha_composite(im, (pad, pad))
    sigma = border / 1.75
    m = big.getchannel('A').filter(ImageFilter.GaussianBlur(sigma))
    m = m.point(lambda v: 255 if v > 10 else 0).filter(ImageFilter.GaussianBlur(1.0))
    out = Image.new('RGBA', big.size, (0, 0, 0, 0))
    if shadow:
        sh = m.filter(ImageFilter.GaussianBlur(border * 0.9)).point(lambda v: int(v * 0.32))
        shim = Image.new('RGBA', big.size, ENCRE[:3] + (0,))
        shim.putalpha(sh)
        out.alpha_composite(shim, (0, int(border * 0.7)))
    white = Image.new('RGBA', big.size, (255, 255, 255, 0))
    white.putalpha(m)
    out.alpha_composite(white)
    out.alpha_composite(big)
    return out


# ---------------------------------------------------------------- dog
DOG_CROP = (20, 110, 700, 1265)
DOG_BASE_H = 760


def _key(rgb):
    """Fond vert -> transparence, sans liseré vert."""
    f = rgb.astype(np.float32)
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    spill = g - np.maximum(r, b)
    a = 1 - np.clip((spill - 18) / 60, 0, 1)
    f[..., 1] = np.minimum(g, np.where(spill > 0, np.maximum(r, b) + 0.15 * spill * a, g))
    al = Image.fromarray((a * 255).astype(np.uint8), 'L')
    al = al.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    im = Image.fromarray(np.clip(f, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')
    im.putalpha(al)
    return im


def _bust_mask(w, h):
    """Bas arrondi, pour une découpe en buste façon sticker."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cy, cx, rx, ry = h * 0.71, w / 2, w * 0.485, h * 0.29
    inside = (yy <= cy) | (((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 <= 1)
    m = Image.fromarray((inside * 255).astype(np.uint8), 'L')
    return m.filter(ImageFilter.GaussianBlur(2))


def load_dog():
    """Images détourées des deux passages, et la première image entière pour la photo."""
    ranges = {'hook': (HOOK_SRC, HOOK_D), 'song': (SONG_SRC, SONG_D)}
    spans = {k: (int(round(s * FPS)), int(round((s + d) * FPS))) for k, (s, d) in ranges.items()}
    last = max(b for _, b in spans.values())
    g = imageio_ffmpeg.read_frames(DOG_PATH)
    meta = next(g)
    w, h = meta['size']
    bust = _bust_mask(DOG_CROP[2] - DOG_CROP[0], DOG_CROP[3] - DOG_CROP[1])
    full = None
    frames = {k: [] for k in ranges}
    for i, b in enumerate(g):
        if i > last:
            break
        keys = [k for k, (a, z) in spans.items() if a <= i <= z]
        if not keys:
            continue
        im = _key(np.frombuffer(b, np.uint8).reshape(h, w, 3)).crop(DOG_CROP)
        size = (round(im.width * DOG_BASE_H / im.height), DOG_BASE_H)
        if full is None and 'song' in keys:
            full = im.resize(size, LZ)
        im.putalpha(ImageChops.multiply(im.getchannel('A'), bust))
        stk = stickerize(im.resize(size, LZ), border=14)
        for k in keys:
            frames[k].append(stk)
    g.close()
    return full, frames


print('chien...', flush=True)
DOG_FULL, DOG = load_dog()
DOG_POSE = DOG['song'][54]                 # pose de l'écran jaune (yeux grands ouverts)


def dog_frame(t, play):
    """Image du sticker : il chante pendant play=(début, durée, passage), sinon pose de départ."""
    t0, d, key = play
    frames = DOG[key]
    if t0 <= t < t0 + d:
        return frames[min(len(frames) - 1, int((t - t0) * FPS))]
    return frames[0] if t < t0 else frames[-1]


def singing(t, play):
    return play[0] <= t < play[0] + play[1]


# ---------------------------------------------------------------- assets
def radial(cx, cy, c_in, c_out, rad):
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.clip(np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / rad, 0, 1) ** 1.25
    ci = np.array(c_in[:3], np.float32)
    co = np.array(c_out[:3], np.float32)
    img = ci * (1 - d[..., None]) + co * d[..., None]
    img += np.random.default_rng(1).uniform(-1.2, 1.2, img.shape)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')


print('décors...', flush=True)
BG_V = radial(540, 820, hexc('8456FF'), hexc('3E1AB6'), 1500)


def make_bokeh(d):
    pad = 60
    im = Image.new('RGBA', (d + 2 * pad, d + 2 * pad), (255, 255, 255, 0))
    a = Image.new('L', im.size, 0)
    ImageDraw.Draw(a).ellipse([pad, pad, pad + d, pad + d], fill=26)
    im.putalpha(a.filter(ImageFilter.GaussianBlur(22)))
    return im


BOKEH = [(make_bokeh(d), x, y, ph) for d, x, y, ph in (
    (330, 150, 280, 0.3), (420, 930, 620, 1.1), (360, 200, 1560, 2.0),
    (280, 990, 1680, 2.7), (220, 620, 1140, 3.6), (200, 70, 900, 4.4))]


def violet_bg(t):
    F = BG_V.copy()
    for im, x, y, ph in BOKEH:
        put(F, im, x + 26 * math.sin(t * 0.7 + ph), y - 16 * t + 10 * math.cos(t * 0.5 + ph))
    return F


_yy, _xx = np.mgrid[0:H, 0:W].astype(np.float32)
SUN_ANG = np.arctan2(_yy - 940, _xx - 540)
SUN_RAD = np.sqrt((_yy - 940) ** 2 + (_xx - 540) ** 2)
SUN_GLOW = np.clip(1 - SUN_RAD / 1100, 0, 1) ** 1.6
WIPE2_DIST = np.sqrt((_yy - 960) ** 2 + (_xx - 540) ** 2)


def soleil_bg(t):
    k = 9
    tri = np.abs(((SUN_ANG + t * 0.18) * k / np.pi) % 2 - 1)
    m = np.clip((tri - 0.5) * 6 + 0.5, 0, 1)
    c1 = np.array(hexc('FFC42A')[:3], np.float32)
    c2 = np.array(hexc('FFD25A')[:3], np.float32)
    img = c1 + (c2 - c1) * m[..., None]
    img = img + (np.array([255, 245, 215], np.float32) - img) * (SUN_GLOW[..., None] * 0.55)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')


def wipe(A, B, dist, R):
    m = np.clip(R - dist + 0.5, 0, 1)
    return Image.composite(B, A, Image.fromarray((m * 255).astype(np.uint8), 'L'))


def sticker_word(s, fill, size, rot):
    im = tight(txt(s, P_BLACK, size, fill, stroke=8, sfill=ENCRE, pad=20))
    return stickerize(im.rotate(rot, resample=BC, expand=True), border=12)


WOW_STK = sticker_word('WOW', SOLEIL, 120, 8)
MDR_STK = sticker_word(TXT['lol'], VIOLET, 130, -6)
OUI_STK = sticker_word(TXT['yes'], ROSE, 110, 4)
SPARK_Y = icon('sparkle', SOLEIL, 64)
SPARK_W = icon('sparkle', WHITE, 64)


def make_badge():
    im = Image.new('RGBA', (96, 96), (0, 0, 0, 0))
    im.alpha_composite(disc(96, WHITE), (0, 0))
    im.alpha_composite(disc(84, VIOLET), (6, 6))
    put(im, icon('son', WHITE, 50), 48, 48)
    return im


BADGE = make_badge()

# Textes alignés à gauche sur une même marge.
MARGIN = 90


def chip_sprite(n):
    im = disc(84, SOLEIL).copy()
    put(im, tight(txt(str(n), P_BOLD, 46, ENCRE)), 42, 43)
    return im


def caption_sprites(n, title, sub):
    ts = fit(title, P_BOLD, 76, 900)
    ss = fit(sub, P_MED, 40, 900)
    return [(chip_sprite(n), 240, 'chip'), (txt(title, P_BOLD, ts, WHITE), 335, 'txt'),
            (txt(sub, P_MED, ss, LAVANDE), 412, 'txt')]


CAP1 = caption_sprites(1, *TXT['cap1'])
CAP2 = caption_sprites(2, *TXT['cap2'])
CAP3 = caption_sprites(3, *TXT['cap3'])


def caption(F, t, sprites, t_in, t_out):
    for k, (im, y, kind) in enumerate(sprites):
        pin = e_out(prog(t, t_in + k * 0.06, 0.32))
        pout = e_in(prog(t, t_out + k * 0.04, 0.22)) if t_out else 0.0
        if pin <= 0 or pout >= 1:
            continue
        dx = (1 - pin) * 70 - pout * 70
        x = MARGIN + dx + (0 if kind == 'chip' else -6)
        put(F, im, x, y, alpha=pin * (1 - pout), anchor='l')


# ---------------------------------------------------------------- phone
PW, PH = 620, 1260
PX, PY = (W - PW) // 2, 490
INSET = 16
SW, SH = PW - 2 * INSET, PH - 2 * INSET
CV_X, CV_Y, CV_W, CV_H = 24, 146, 540, 600
CHIP_Y = 770
PANEL_Y, PANEL_H = 852, 232
TB_Y = 1100
TOOLS = list(zip(('image', 'texte', 'son', 'emoji', 'dessin'), TXT['tools']))
TOOL_X = [24 + 540 * (i + 0.5) / 5 for i in range(5)]


def make_phone():
    im = rrect(PW, PH, 84, ENCRE).copy()
    im.alpha_composite(rrect(PW - 8, PH - 8, 80, None, hexc('4A3A75'), 2), (4, 4))
    return im


PHONE = make_phone()
PHONE_SIDE = rrect(10, 130, 5, hexc('2B1D4D'))
SCREEN_MASK = rrect(SW, SH, 66, WHITE).getchannel('A')


def make_shadow():
    pad = 90
    a = Image.new('L', (PW + 2 * pad, PH + 2 * pad), 0)
    ImageDraw.Draw(a).rounded_rectangle([pad, pad, pad + PW, pad + PH], radius=84, fill=120)
    im = Image.new('RGBA', a.size, hexc('1A0A4A')[:3] + (0,))
    im.putalpha(a.filter(ImageFilter.GaussianBlur(34)))
    return im


PHONE_SHADOW = make_shadow()


def status_bar(dst):
    put(dst, tight(txt('9:41', P_SEMI, 21, ENCRE)), 40, 27, anchor='l')
    put(dst, disc(22, ENCRE), SW / 2, 26)
    for i in range(4):
        h = 6 + i * 4
        put(dst, rrect(5, h, 2, ENCRE), 466 + i * 8, 33 - h / 2)
    dst.alpha_composite(rrect(34, 18, 5, None, ENCRE, 2), (510, 17))
    dst.alpha_composite(rrect(24, 10, 3, ENCRE), (515, 21))
    dst.alpha_composite(rrect(3, 8, 1, ENCRE), (545, 22))


def ajouter_pill(pressed):
    im = rrect(168, 60, 30, VIOLET_D if pressed else VIOLET).copy()
    put(im, tight(txt(TXT['add'], P_SEMI, 23, WHITE)), 84, 31)
    return im


AJ = {False: ajouter_pill(False), True: ajouter_pill(True)}


def make_studio_base():
    S = Image.new('RGBA', (SW, SH), PAPIER)
    status_bar(S)
    put(S, icon('close', ENCRE, 36), 48, 96)
    x = 24
    for i, lab in enumerate(TXT['chips']):
        t_im = tight(txt(lab, P_MED, 22, WHITE if i == 0 else ENCRE))
        w = t_im.width + 40
        chip = rrect(w, 58, 29, VIOLET) if i == 0 else rrect(w, 58, 29, WHITE, LAVANDE, 2)
        chip = chip.copy()
        put(chip, t_im, w / 2, 30)
        put(S, chip, x, CHIP_Y + 29, anchor='l')
        x += w + 12
    S.alpha_composite(rrect(540, PANEL_H, 28, WHITE, LAVANDE, 2), (24, PANEL_Y))
    S.alpha_composite(rrect(SW, 2, 0, LAVANDE), (0, TB_Y))
    return S


STUDIO_BASE = make_studio_base()


@functools.lru_cache(None)
def toolbar(active):
    im = Image.new('RGBA', (SW, SH - TB_Y - 2), (0, 0, 0, 0))
    for i, (ic, lab) in enumerate(TOOLS):
        on = i == active
        col = VIOLET if on else ENCRE_D
        if on:
            put(im, rrect(84, 52, 26, LAVANDE), TOOL_X[i], 44)
        put(im, icon(ic, col, 38), TOOL_X[i], 44)
        put(im, tight(txt(lab, P_SEMI if on else P_MED, 19, col)), TOOL_X[i], 96)
    return im


# Le chien dans le canevas du studio (même place sur la photo et sur le sticker).
ED_SCALE = 0.724
ED_CX = CV_W / 2
ED_CY = CV_H - DOG_BASE_H * ED_SCALE / 2


def make_photo():
    sky = np.zeros((CV_H, CV_W, 3), np.float32)
    top, bot = np.array([132, 200, 255], np.float32), np.array([226, 244, 255], np.float32)
    u = np.linspace(0, 1, CV_H, dtype=np.float32)[:, None, None]
    sky[:] = top * (1 - u) + bot * u
    im = Image.fromarray(sky.astype(np.uint8), 'RGB').convert('RGBA')
    glow = Image.new('RGBA', (300, 300), SOLEIL[:3] + (0,))
    ga = Image.new('L', (300, 300), 0)
    ImageDraw.Draw(ga).ellipse([70, 70, 230, 230], fill=120)
    glow.putalpha(ga.filter(ImageFilter.GaussianBlur(30)))
    put(im, glow, 450, 100)
    put(im, disc(110, SOLEIL), 450, 100)
    cloud = Image.new('RGBA', (240, 110), (0, 0, 0, 0))
    for (x, y, d) in ((10, 40, 70), (60, 10, 100), (130, 30, 80)):
        cloud.alpha_composite(disc(d, WHITE), (x, y))
    cloud.alpha_composite(disc(160, WHITE), (40, 50))
    put(im, cloud, 110, 140, alpha=0.95)
    hill = Image.new('RGBA', (CV_W, CV_H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hill)
    hd.ellipse([-260, 400, 420, 900], fill=hexc('8BD474'))
    hd.ellipse([160, 430, 860, 960], fill=hexc('6CC05B'))
    hd.rectangle([0, 560, CV_W, CV_H], fill=hexc('5FB352'))
    im.alpha_composite(hill.filter(ImageFilter.GaussianBlur(1.2)))
    put(im, DOG_FULL, ED_CX, ED_CY, scale=ED_SCALE)
    return im


PHOTO = make_photo()


def make_checker():
    im = Image.new('RGBA', (CV_W, CV_H), WHITE)
    d = ImageDraw.Draw(im)
    s = 30
    for y in range(0, CV_H, s):
        for x in range(0, CV_W, s):
            if (x // s + y // s) % 2:
                d.rectangle([x, y, x + s - 1, y + s - 1], fill=hexc('F0EBFF'))
    return im


CHECKER = make_checker()
CANVAS_MASK = rrect(CV_W, CV_H, 34, WHITE).getchannel('A')


def make_scan():
    im = np.zeros((70, CV_W, 4), np.uint8)
    y = np.abs(np.arange(70) - 35)[:, None].astype(np.float32)
    a = np.exp(-(y / 12) ** 2) * 0.55 + (y < 2.5) * 0.45
    im[..., 0:3] = VIOLET[:3]
    im[..., 3] = (np.clip(a, 0, 1) * 255).astype(np.uint8).repeat(CV_W, 1)
    return Image.fromarray(im, 'RGBA')


SCAN = make_scan()
TAP_DOT = disc(60, ENCRE[:3] + (80,), WHITE, 3)
SPARKLES_ED = [(110, 140, 0.0), (440, 170, 0.06), (80, 420, 0.12), (470, 430, 0.18), (300, 70, 0.1)]
WOW_ED = (ED_CX + 20, CV_H - 70)


def studio_canvas(t):
    ps = e_io(prog(t, T_SCAN, SCAN_D))
    ys = int(ps * CV_H)
    if ys <= 0:
        C = PHOTO.copy()
    else:
        A = CHECKER.copy()
        lift = prog(t, T_SCAN + SCAN_D, 0.4)
        s = ED_SCALE * (1 + 0.06 * math.sin(math.pi * lift))
        put(A, dog_frame(t, SONG), ED_CX, ED_CY, scale=s)
        if singing(t, SONG):
            for k in range(3):
                q = ((t - SONG_A) * 0.9 + k / 3) % 1
                put(A, ring_np(150 + q * 60, 7, VIOLET, min(1, (1 - q) * 2.5), -35, 35), ED_CX, ED_CY - 120)
        pw = prog(t, T_WOW, 0.25)
        if pw > 0:
            put(A, WOW_STK, WOW_ED[0], WOW_ED[1], scale=2.2 - 1.2 * e_back(pw), alpha=clamp(pw * 3))
        pb = prog(t, T_BADGE, 0.32)
        if pb > 0:
            put(A, BADGE, 470, 90, scale=e_back(pb), rot=10 * math.sin((t - T_BADGE) * 5) * math.exp(-(t - T_BADGE) * 2))
        if ys < CV_H:
            C = PHOTO.copy()
            C.paste(A.crop((0, 0, CV_W, ys)), (0, 0))
            put(C, SCAN, CV_W / 2, ys)
        else:
            C = A
        for x, y, dl in SPARKLES_ED:
            p = prog(t, T_SCAN + SCAN_D - 0.05 + dl, 0.45)
            if 0 < p < 1:
                put(C, SPARK_Y, x, y, scale=0.3 + 0.9 * math.sin(math.pi * p), rot=p * 90)
    C.putalpha(CANVAS_MASK)
    return C


WAVE_H = [14 + 66 * abs(math.sin(i * 1.7) * math.cos(i * 0.55)) + 8 * ((i * 7) % 3) for i in range(22)]
COLOR_DOTS = [SOLEIL, WHITE, ENCRE, VIOLET, ROSE, VERT]


@functools.lru_cache(None)
def text_panel():
    im = Image.new('RGBA', (540, PANEL_H), (0, 0, 0, 0))
    for i, (fn, sz) in enumerate(APP_TILE_FONTS):
        tile = (rrect(112, 104, 22, WHITE, VIOLET, 4) if i == 0 else rrect(112, 104, 22, WHITE, LAVANDE, 2)).copy()
        put(tile, tight(txt('Aa', fn, sz, ENCRE)), 56, 52)
        im.alpha_composite(tile, (18 + i * 128, 22))
    for i, c in enumerate(COLOR_DOTS):
        cx = 44 + i * 70
        if i == 0:
            put(im, disc(54, None, VIOLET, 3), cx, 178)
        put(im, disc(40, c, LAVANDE if c == WHITE else None, 2 if c == WHITE else 0), cx, 178)
    return im


def panel(S, t):
    ox, oy = 24, PANEL_Y
    if t < T_TAP_SON + 0.05:
        pp = prog(t, T_SCAN, SCAN_D)
        put(S, disc(84, VIOLET), ox + 70, oy + PANEL_H / 2)
        put(S, icon('sparkle', WHITE, 44), ox + 70, oy + PANEL_H / 2, rot=pp * 180)
        lab = TXT['cut_done'] if pp >= 1 else TXT['cutting']
        put(S, tight(txt(lab, P_SEMI, 27, ENCRE)), ox + 132, oy + 92, anchor='l')
        S.alpha_composite(rrect(370, 16, 8, LAVANDE), (ox + 132, oy + 130))
        fw = int(max(16, 370 * e_io(pp)))
        S.alpha_composite(rrect(fw, 16, 8, VIOLET), (ox + 132, oy + 130))
        return
    if t >= T_TAP_TEXT + 0.05:
        a = e_out(prog(t, T_TAP_TEXT + 0.05, 0.18))
        put(S, text_panel(), ox, oy + (1 - a) * 20, alpha=a, anchor='tl')
        return
    # Ajout du son : bouton +, puis lecture (pause) avec la forme d'onde qui avance.
    a = e_out(prog(t, T_TAP_SON + 0.05, 0.18))
    sub = Image.new('RGBA', (540, PANEL_H), (0, 0, 0, 0))
    playing = singing(t, SONG)
    if playing:
        q = ((t - SONG_A) * 1.0) % 1
        put(sub, ring_np(56 + q * 26, 6, VIOLET, 0.6 * (1 - q)), 82, 116)
    put(sub, disc(108, VIOLET), 82, 116)
    put(sub, icon('pause' if playing else 'plus', WHITE, 44), 82, 116)
    rp = prog(t, SONG_A, SONG_D)
    for i, h in enumerate(WAVE_H):
        x = 162 + i * 16
        on = i / len(WAVE_H) < rp
        hh = int(h * (0.85 + 0.15 * math.sin(t * 8 + i))) if playing else int(h)
        put(sub, rrect(9, max(9, hh), 4, VIOLET if on else LAVANDE), x + 4.5, 96)
    secs = min(int(SONG_D), int(rp * SONG_D)) if t >= SONG_A else 0
    put(sub, tight(txt(f'0:0{secs}  /  0:0{int(SONG_D)}', P_SEMI, 23, ENCRE)), 162, 182, anchor='l')
    put(S, sub, ox, oy + (1 - a) * 20, alpha=a, anchor='tl')


def tap(S, t, tp, x, y):
    if not (tp - 0.3 <= t <= tp + 0.45):
        return
    if t < tp:
        a, s = prog(t, tp - 0.3, 0.2), 1.0
    else:
        a, s = 1 - prog(t, tp + 0.18, 0.25), (0.82 if t < tp + 0.12 else 1.0)
    put(S, TAP_DOT, x, y, scale=s, alpha=a)
    if t >= tp:
        q = prog(t, tp, 0.4)
        put(S, ring_np(30 + q * 46, 5, VIOLET, 0.8 * (1 - q)), x, y)


def studio(t):
    S = STUDIO_BASE.copy()
    pressed = T_TAP_ADD <= t < T_TAP_ADD + 0.14
    S.alpha_composite(AJ[pressed], (396, 66))
    sx = sy = 0
    if T_WOW + 0.12 <= t < T_WOW + 0.4:
        k = math.exp(-(t - T_WOW - 0.12) * 12)
        sx, sy = int(9 * math.sin(t * 95) * k), int(6 * math.cos(t * 80) * k)
    S.alpha_composite(studio_canvas(t), (CV_X + sx, CV_Y + sy))
    panel(S, t)
    active = 0 if t < T_TAP_SON else (2 if t < T_TAP_TEXT else 1)
    S.alpha_composite(toolbar(active), (0, TB_Y + 2))
    tap(S, t, T_TAP_SON, TOOL_X[2], TB_Y + 46)
    tap(S, t, T_TAP_PLAY, 24 + 82, PANEL_Y + 116)
    tap(S, t, T_TAP_TEXT, TOOL_X[1], TB_Y + 46)
    tap(S, t, T_TAP_ADD, 480, 96)
    return S


# ---------------------------------------------------------------- chat
CHAT_BG_C = hexc('F2EDFF')


def bubble(name, name_col, text, time):
    n_im = txt(name, P_SEMI, 21, name_col, pad=2)
    t_im = txt(text, P_MED, 26, ENCRE, pad=2)
    h_im = txt(time, P_REG, 17, ENCRE_D, pad=2)
    w = max(n_im.width, t_im.width + 14 + h_im.width) + 36
    h = 12 + n_im.height + t_im.height + 8
    im = Image.new('RGBA', (w + 8, h + 8), (0, 0, 0, 0))
    im.alpha_composite(rrect(w, h, 24, ENCRE[:3] + (28,)), (4, 6))
    im.alpha_composite(rrect(w, h, 24, WHITE), (0, 0))
    im.alpha_composite(n_im, (18, 10))
    im.alpha_composite(t_im, (18, 10 + n_im.height - 4))
    im.alpha_composite(h_im, (w - 18 - h_im.width, 10 + n_im.height + t_im.height - h_im.height - 8))
    return im


MSG1 = bubble(TXT['msg1'][0], VIOLET, *TXT['msg1'][1:])
MSG3 = bubble(TXT['msg3'][0], ROSE, *TXT['msg3'][1:])


def make_chat_base():
    S = Image.new('RGBA', (SW, SH), CHAT_BG_C)
    rng = np.random.default_rng(3)
    d = ImageDraw.Draw(S)
    doodle = hexc('E6DDFF')
    for _ in range(70):
        x, y = rng.uniform(0, SW), rng.uniform(150, 1120)
        k = rng.integers(0, 3)
        r = rng.uniform(6, 13)
        if k == 0:
            d.ellipse([x - r, y - r, x + r, y + r], outline=doodle, width=3)
        elif k == 1:
            d.line([(x - r, y), (x + r, y)], fill=doodle, width=3)
            d.line([(x, y - r), (x, y + r)], fill=doodle, width=3)
        else:
            d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=doodle)
    S.alpha_composite(Image.new('RGBA', (SW, 150), WHITE), (0, 0))
    status_bar(S)
    S.alpha_composite(rrect(SW, 2, 0, LAVANDE), (0, 150))
    put(S, icon('back', ENCRE, 34), 36, 100)
    av = disc(64, SOLEIL).copy()
    put(av, tight(txt(TXT['group'][0], P_BOLD, 24, ENCRE)), 32, 33)
    put(S, av, 104, 100)
    put(S, tight(txt(TXT['group'][1], P_SEMI, 28, ENCRE)), 150, 86, anchor='l')
    put(S, tight(txt(TXT['group'][2], P_REG, 19, ENCRE_D)), 150, 120, anchor='l')
    S.alpha_composite(MSG1, (24, 182))
    S.alpha_composite(rrect(446, 64, 32, WHITE), (24, 1140))
    put(S, tight(txt(TXT['message'], P_REG, 24, ENCRE_D)), 56, 1172, anchor='l')
    put(S, disc(64, VIOLET), 532, 1172)
    put(S, icon('mic', WHITE, 32), 532, 1172)
    return S


CHAT_BASE = make_chat_base()
CHAT_SCALE = 0.50
STK_X, STK_Y = 400, 520
WOW_CHAT = (STK_X + 30, STK_Y + 150)
PILL_X, PILL_Y = 304, 728
MSG3_Y = 812
WIPE1_C = (PX + INSET + STK_X, PY + INSET + STK_Y)
WIPE1_DIST = np.sqrt((_yy - WIPE1_C[1]) ** 2 + (_xx - WIPE1_C[0]) ** 2)
del _yy, _xx
PILL_BARS = [10, 18, 26, 14, 30, 22, 12, 24, 30, 16, 20, 12]


def sound_pill(t):
    im = Image.new('RGBA', (260, 64), (0, 0, 0, 0))
    im.alpha_composite(rrect(260, 60, 30, ENCRE[:3] + (28,)), (0, 4))
    im.alpha_composite(rrect(260, 60, 30, WHITE), (0, 0))
    playing = PLAY_A <= t < PLAY_B
    put(im, disc(42, VIOLET), 34, 30)
    put(im, icon('pause' if playing else 'play', WHITE, 22), 35 if playing else 37, 30)
    pr = prog(t, PLAY_A, PLAY_B - PLAY_A) if PLAY_A <= t < PLAY_B else 0
    for i, h in enumerate(PILL_BARS):
        on = i / len(PILL_BARS) < pr
        hh = h * (0.75 + 0.25 * abs(math.sin(t * 7 + i))) if (playing and on) else h
        put(im, rrect(6, max(6, int(hh)), 3, VIOLET if on else hexc('CFC4F5')), 68 + i * 10, 30)
    put(im, tight(txt(f'0:0{int(SONG_D)}', P_MED, 19, ENCRE_D)), 240, 31, anchor='r')
    return im


def chat(t):
    S = CHAT_BASE.copy()
    pin = prog(t, T_SEND, 0.42)
    if pin > 0:
        y = lerp(1170, STK_Y, e_out(pin))
        s = lerp(0.3, 1.0, e_back(pin))
        rot = 0.0
        if singing(t, SONG):
            rot = 1.5 * math.sin((t - PLAY_A) * 2.5)
            for k in range(3):
                q = ((t - PLAY_A) * 0.9 + k / 3) % 1
                for a0, a1 in ((-40, 40), (140, 220)):
                    put(S, ring_np(190 + q * 70, 8, VIOLET, min(1, (1 - q) * 2.5), a0, a1), STK_X, STK_Y - 40)
        put(S, dog_frame(t, SONG), STK_X, y, scale=CHAT_SCALE * s, rot=rot)
        put(S, WOW_STK, WOW_CHAT[0], y + (WOW_CHAT[1] - STK_Y) * s, scale=0.62 * s, rot=rot)
    pp = prog(t, T_SEND + 0.25, 0.25)
    if pp > 0:
        put(S, sound_pill(t), PILL_X, PILL_Y, alpha=pp, anchor='tl')
    pm = prog(t, T_MSG3, 0.32)
    if pm > 0:
        put(S, MSG3, 24 + MSG3.width / 2, MSG3_Y + MSG3.height / 2, scale=0.6 + 0.4 * e_back(pm), alpha=clamp(pm * 3))
    return S


def screen(t):
    if t < T_SLIDE:
        return studio(t)
    if t >= T_SLIDE + 0.38:
        return chat(t)
    p = e_io(prog(t, T_SLIDE, 0.38))
    S = Image.new('RGBA', (SW, SH), PAPIER)
    S.paste(studio(t), (int(-p * SW), 0))
    S.paste(chat(t), (int((1 - p) * SW), 0))
    return S


def draw_phone_scene(F, t):
    pin = e_out(prog(t, T_PHONE, 0.55))
    oy = (1 - pin) * 1500
    caption(F, t, CAP1, T_CAP1, T_CAP1_OUT)
    caption(F, t, CAP2, T_CAP2, T_CAP2_OUT)
    caption(F, t, CAP3, T_CAP3, None)
    if PLAY_A + 0.3 <= t < PLAY_B + 0.9:
        cx, cy = WIPE1_C[0], WIPE1_C[1] + oy
        n = int((PLAY_B - PLAY_A - 0.3) / 0.45) + 1
        for k in range(n):
            t0 = PLAY_A + 0.3 + k * 0.45
            q = prog(t, t0, 1.2)
            if 0 < q < 1 and t0 < PLAY_B:
                put(F, ring_np(200 + q * 560, 4 + 14 * (1 - q), SOLEIL, min(1, (1 - q) * 2.5)), cx, cy)
    put(F, PHONE_SHADOW, W / 2, PY + PH / 2 + oy + 36)
    blit(F, PHONE_SIDE, PX + PW - 4, int(PY + 270 + oy))
    blit(F, PHONE_SIDE, PX - 6, int(PY + 230 + oy))
    body = PHONE.copy()
    body.paste(screen(t), (INSET, INSET), SCREEN_MASK)
    blit(F, body, PX, int(PY + oy))


# ---------------------------------------------------------------- hook
HOOK_SIZE = min(fit(s, P_BOLD, 132, 900) for s in TXT['hook'])
HOOK_STEP = int(HOOK_SIZE * 1.18)
HOOK_Y0 = 430


def make_hook_lines():
    l1, l2, l3 = TXT['hook']
    a = txt(l1, P_BOLD, HOOK_SIZE, WHITE)
    b = txt(l2, P_BOLD, HOOK_SIZE, WHITE)
    c1 = txt(l3, P_BOLD, HOOK_SIZE, SOLEIL)
    c0 = txt(l3, P_BOLD, HOOK_SIZE, VIOLET_D)
    c = Image.new('RGBA', (c1.width + 4, c1.height + 10), (0, 0, 0, 0))
    c.alpha_composite(c0, (4, 10))
    c.alpha_composite(c1, (0, 0))
    return [a, b, c]


HOOK_LINES = make_hook_lines()
DOG_HOOK_POS = (600, 1300)


def draw_hook(F, t):
    ex = e_in(prog(t, T_HOOK_OUT, 0.3))
    dy = -ex * 300
    fade = 1 - ex
    if singing(t, DOG_HOOK):
        for k in range(8):
            t0 = 0.85 + k * 0.45
            q = prog(t, t0, 1.1)
            if 0 < q < 1:
                put(F, ring_np(250 + q * 420, 4 + 12 * (1 - q), SOLEIL, min(1, (1 - q) * 2.5) * fade),
                    DOG_HOOK_POS[0], DOG_HOOK_POS[1] - 120 + dy)
    for i, im in enumerate(HOOK_LINES):
        p = prog(t, HOOK_LINE_T[i], 0.35)
        if p <= 0:
            continue
        y = HOOK_Y0 + i * HOOK_STEP + dy
        if i < 2:
            put(F, im, MARGIN - 6 - (1 - e_out(p)) * 80, y, alpha=e_out(p) * fade, anchor='l')
        else:
            s = 1.45 - 0.45 * e_back(p)
            shake = 0.0
            if t > HOOK_LINE_T[2] + 0.35:
                k = t - HOOK_LINE_T[2] - 0.35
                shake = 6 * math.sin(k * 40) * math.exp(-k * 7)
            put(F, im, MARGIN - 6 + shake, y, scale=s * (1 - 0.08 * ex), alpha=clamp(p * 4) * fade, anchor='l')
    p = prog(t, T_DOG_HOOK, 0.4)
    if p > 0:
        rot = -2 + 2 * math.sin(t * 1.6)
        put(F, dog_frame(t, DOG_HOOK), DOG_HOOK_POS[0], DOG_HOOK_POS[1] + dy, scale=e_back(p), rot=rot, alpha=fade)


# ---------------------------------------------------------------- benefit
BEN_LINES = [(s, VIOLET if hi else ENCRE) for s, hi in TXT['benefit']]
BEN_SIZE = min(fit(s, P_BOLD, 160, 860) for s, _ in BEN_LINES)
BEN_IMS = [txt(s, P_BOLD, BEN_SIZE, c) for s, c in BEN_LINES]
BEN_STEP = int(BEN_SIZE * 1.12)
BEN_Y0 = 720
FLOATERS = [
    (MDR_STK, 250, 420, -10, FLOAT_T[0], -500, -300, 0.0, 1.0),
    (WOW_STK, 850, 450, 12, FLOAT_T[1], 500, -300, 1.3, 1.15),
    (OUI_STK, 240, 1470, -6, FLOAT_T[2], -500, 400, 2.1, 1.0),
]
DOG_BEN_POS = (760, 1430)


def draw_benefit(F, t):
    for im, x, y, rot, t0, fx, fy, ph, sc in FLOATERS:
        p = prog(t, t0, 0.5)
        if p <= 0:
            continue
        e = e_out(p)
        bx = x + fx * (1 - e)
        by = y + fy * (1 - e) + 12 * math.sin(2 * math.pi * 0.7 * (t - 11) + ph)
        put(F, im, bx, by, scale=sc * (0.5 + 0.5 * e_back(p)), rot=rot + 4 * math.sin(2 * math.pi * 0.5 * (t - 11) + ph))
    p = prog(t, T_DOG_BEN, 0.5)
    if p > 0:
        cx = DOG_BEN_POS[0] + 400 * (1 - e_out(p))
        cy = DOG_BEN_POS[1] + 300 * (1 - e_out(p)) + 10 * math.sin((t - 11) * 4)
        put(F, DOG_POSE, cx, cy, scale=0.62 * (0.5 + 0.5 * e_back(p)), rot=5 + 3 * math.sin((t - 11) * 3))
    for i, im in enumerate(BEN_IMS):
        p = prog(t, BEN_T[i], 0.35)
        if p > 0:
            put(F, im, MARGIN - 6 - (1 - e_out(p)) * 80, BEN_Y0 + i * BEN_STEP, alpha=e_out(p), anchor='l')


# ---------------------------------------------------------------- end
def _mark():
    im = Image.open(MARK_PATH).convert('RGBA')
    im = im.crop(im.getbbox())
    return im.resize((300, 300), LZ)


MARK = _mark()
WORDMARK = tight(txt('stikio', P_BOLD, 176, WHITE))
TAGLINE = tight(txt(TXT['tagline'], P_MED, 46, LAVANDE))
STORE_W, STORE_H = 420, 120


def white_text(s, fname, size):
    """Texte blanc avec une ombre violette, pour rester lisible sur le jaune."""
    a = txt(s, fname, size, WHITE)
    b = txt(s, fname, size, VIOLET_D)
    im = Image.new('RGBA', (a.width + 3, a.height + 3), (0, 0, 0, 0))
    im.alpha_composite(b, (2, 3))
    im.alpha_composite(a, (0, 0))
    return tight(im)


def store_pill(name):
    small = white_text(TXT['free_on'], P_SEMI, 23)
    big = white_text(name, P_BOLD, 42)
    im = Image.new('RGBA', (STORE_W, STORE_H + 10), (0, 0, 0, 0))
    im.alpha_composite(rrect(STORE_W, STORE_H, 36, VIOLET_D), (0, 10))
    im.alpha_composite(rrect(STORE_W, STORE_H, 36, SOLEIL), (0, 0))
    put(im, small, STORE_W / 2, 38)
    put(im, big, STORE_W / 2, 78)
    return im


STORES = [(store_pill('Google Play'), 540 - STORE_W / 2 - 15, 0.0),
          (store_pill('App Store'), 540 + STORE_W / 2 + 15, 0.1)]
STORE_MASK = np.asarray(rrect(STORE_W, STORE_H, 36, WHITE).getchannel('A'), np.float32) / 255


def shine(im, q):
    """Reflet qui traverse le bouton (q de 0 à 1)."""
    if q <= 0 or q >= 1:
        return im
    arr = np.asarray(im, np.float32).copy()
    yy, xx = np.mgrid[0:STORE_H, 0:STORE_W].astype(np.float32)
    pos = -150 + q * (STORE_W + 300)
    band = np.clip(1 - np.abs((xx + yy * 0.6) - pos) / 55, 0, 1) * 0.55 * STORE_MASK
    arr[:STORE_H, :, :3] += (255 - arr[:STORE_H, :, :3]) * band[..., None]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA')


def make_signature():
    par = tight(txt(TXT['by'], P_MED, 32, LAVANDE))
    logo = Image.open(CAPS_PATH).convert('RGBA')
    logo = logo.crop(logo.getbbox())
    lw = 230
    logo = logo.resize((lw, int(logo.height * lw / logo.width)), LZ)
    h = max(par.height, logo.height)
    im = Image.new('RGBA', (par.width + 18 + logo.width, h), (0, 0, 0, 0))
    im.alpha_composite(par, (0, (h - par.height) // 2 + 2))
    im.alpha_composite(logo, (par.width + 18, (h - logo.height) // 2))
    return im


SIGNATURE = make_signature()
END_SPARKS = [(math.radians(a), s) for a, s in ((-80, 1), (-35, .8), (0, 1), (35, .7), (80, 1), (125, .8), (180, 1), (225, .7), (260, .9))]


def draw_end(F, t):
    for t0, r0 in ((T_MARK + 0.15, 170), (T_SHINE, 150)):
        q = prog(t, t0, 0.6)
        if not 0 < q < 1:
            continue
        for a, s in END_SPARKS:
            r = r0 + 190 * e_out(q)
            put(F, SPARK_Y if s > 0.8 else SPARK_W, 540 + r * math.cos(a), 720 + r * math.sin(a),
                scale=s * (1 - q) * 1.1, rot=q * 120)
    pm = prog(t, T_MARK, 0.45)
    if pm > 0:
        bump = 1 + 0.06 * math.sin(math.pi * prog(t, T_SHINE - 0.05, 0.32))
        put(F, MARK, 540, 720, scale=e_back(pm) * bump, rot=(1 - e_out(pm)) * -25)
    pw = e_out(prog(t, T_WORDMARK, 0.35))
    put(F, WORDMARK, 540, 975 + (1 - pw) * 60, alpha=pw)
    pt = e_out(prog(t, T_WORDMARK + 0.15, 0.35))
    put(F, TAGLINE, 540, 1112 + (1 - pt) * 40, alpha=pt)
    for im, x, dl in STORES:
        pc = prog(t, T_CTA + dl, 0.4)
        if pc > 0:
            pulse = 1 + 0.05 * math.sin(math.pi * prog(t, T_SHINE - 0.05 + dl, 0.4))
            put(F, shine(im, prog(t, T_SHINE + dl * 2, 0.5)), x, 1320, scale=e_back(pc) * pulse)
    pl = e_out(prog(t, T_CTA + 0.3, 0.4))
    put(F, SIGNATURE, 540, 1560 + (1 - pl) * 20, alpha=pl)


# ---------------------------------------------------------------- frame
def render(t):
    if t < T_WIPE1:
        F = violet_bg(t)
        if t < T_HOOK_OUT + 0.32:
            draw_hook(F, t)
        if t >= T_PHONE:
            draw_phone_scene(F, t)
        return F
    if t < T_WIPE1 + 0.45:
        A = violet_bg(t)
        draw_phone_scene(A, t)
        B = soleil_bg(t)
        draw_benefit(B, t)
        return wipe(A, B, WIPE1_DIST, e_io(prog(t, T_WIPE1, 0.45)) * 1300)
    if t < T_WIPE2:
        B = soleil_bg(t)
        draw_benefit(B, t)
        return B
    if t < T_WIPE2 + 0.4:
        B = soleil_bg(t)
        draw_benefit(B, t)
        C = violet_bg(t)
        draw_end(C, t)
        return wipe(B, C, WIPE2_DIST, e_io(prog(t, T_WIPE2, 0.4)) * 1150)
    C = violet_bg(t)
    draw_end(C, t)
    return C


# ---------------------------------------------------------------- audio
SR = 48000
rng = np.random.default_rng(7)


def noise(n):
    return rng.uniform(-1, 1, n)


def lowpass(x, fc, taps=129):
    k = np.arange(taps) - (taps - 1) / 2
    h = np.sinc(2 * fc / SR * k) * np.hamming(taps)
    return np.convolve(x, h / h.sum(), mode='same')


def highpass(x, fc, taps=129):
    return x - lowpass(x, fc, taps)


def tt_(dur):
    return np.arange(int(dur * SR)) / SR


def s_kick():
    t = tt_(0.35)
    f = 48 + 115 * np.exp(-t / 0.035)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.17)
    s += noise(len(t)) * np.exp(-t / 0.003) * 0.25
    return np.tanh(1.6 * s)


def s_hat():
    t = tt_(0.06)
    return highpass(noise(len(t)), 7000) * np.exp(-t / 0.012)


def s_clap():
    t = tt_(0.25)
    e = 0.6 * np.exp(-t / 0.06)
    for dl in (0, 0.011, 0.022):
        e += (t >= dl) * np.exp(-np.clip(t - dl, 0, None) / 0.007)
    return lowpass(highpass(noise(len(t)), 900), 4000) * e


def s_pluck(freqs, tau=0.1, dur=0.3):
    t = tt_(dur)
    s = np.zeros(len(t))
    for f in freqs:
        for k, a in ((1, 1), (2, 0.35), (3, 0.14)):
            s += a * np.sin(2 * np.pi * f * k * t) * np.exp(-t / (tau / k ** 0.5))
    return s * np.minimum(1, t / 0.003) / len(freqs)


def s_bass(f, dur=0.45):
    t = tt_(dur)
    s = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t)
    return np.tanh(1.4 * s * np.minimum(1, t / 0.006) * np.exp(-t / 0.2))


def s_pop(f0=950, f1=330, dur=0.1):
    t = tt_(dur)
    f = f1 + (f0 - f1) * np.exp(-t / 0.02)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.032) * np.minimum(1, t / 0.002)


def s_whoosh(dur=0.45, rise=True):
    t = tt_(dur)
    u = t / dur
    x = noise(len(t))
    lo, hi = lowpass(x, 700), highpass(x, 1800)
    mid = x - lo - hi
    w = u if rise else 1 - u
    s = lo * (1 - w) ** 2 + mid * 2 * w * (1 - w) + hi * w ** 2
    env = np.sin(np.pi * u) ** 2 * (0.4 + 0.6 * u if rise else 1)
    return s * env * 1.6


def s_click():
    t = tt_(0.03)
    return (np.sin(2 * np.pi * 2300 * t) * np.exp(-t / 0.005)
            + 0.5 * highpass(noise(len(t)), 3000) * np.exp(-t / 0.002))


def s_thump():
    t = tt_(0.35)
    f = 52 + 90 * np.exp(-t / 0.04)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.13)
    s += lowpass(noise(len(t)), 1500) * np.exp(-t / 0.03) * 0.8
    return np.tanh(1.5 * s)


def s_chime(f=1046.5, dur=1.7):
    t = tt_(dur)
    s = np.zeros(len(t))
    for r, a, tau in ((1, 1, 0.9), (2, 0.4, 0.5), (3, 0.2, 0.3), (4.2, 0.1, 0.18), (1.5, 0.45, 0.7)):
        s += a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / tau)
    return s * np.minimum(1, t / 0.002) / 2


def s_sparkle(dur=0.5, n=7, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros(int(dur * SR))
    seg = tt_(0.15)
    for _ in range(n):
        f = r.uniform(2600, 5400)
        st = int(r.uniform(0, dur - 0.16) * SR)
        out[st:st + len(seg)] += np.sin(2 * np.pi * f * seg) * np.exp(-seg / 0.04) / 2
    return out


def s_blip():
    out = np.zeros(int(0.16 * SR))
    for st, f in ((0, 880), (0.08, 1320)):
        t = tt_(0.07)
        i = int(st * SR)
        out[i:i + len(t)] += np.sin(2 * np.pi * f * t) * np.sin(np.pi * t / 0.07)
    return out


def s_sweep(dur=1.0):
    t = tt_(dur)
    u = t / dur
    f = 320 + 1300 * u ** 1.4
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * (0.6 + 0.4 * np.sin(2 * np.pi * 16 * t))
    s += 0.3 * highpass(noise(len(t)), 3000)
    return s * np.sin(np.pi * u) ** 0.6


def s_riser(dur=1.0):
    t = tt_(dur)
    u = t / dur
    x = noise(len(t))
    s = lowpass(x, 900) * (1 - u) + highpass(x, 2500) * u
    return s * u ** 2


def dog_song():
    """Piste du modèle, en mono 48 kHz."""
    raw = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), '-v', 'error', '-i', DOG_PATH, '-vn', '-ac', '1',
                          '-ar', str(SR), '-f', 's16le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.int16).astype(np.float64) / 32768.0


def dog_clip(song, src, dur):
    """Passage chanté, calé image par image sur dog_frame()."""
    a = int(src * SR)
    x = song[a:a + int(dur * SR)].copy()
    fi, fo = int(0.012 * SR), int(min(0.15, dur / 4) * SR)
    x[:fi] *= np.linspace(0, 1, fi)
    x[-fo:] *= np.linspace(1, 0, fo)
    return x


def smooth_env(x, attack, release, rate=1000):
    step = SR // rate
    v = x[: len(x) // step * step].reshape(-1, step).max(axis=1)
    a, r = math.exp(-1 / (attack * rate)), math.exp(-1 / (release * rate))
    out = np.empty_like(v)
    e = 0.0
    for i, s in enumerate(v):
        e = a * e + (1 - a) * s if s > e else r * e + (1 - r) * s
        out[i] = e
    full = np.repeat(out, step)
    return np.pad(full, (0, len(x) - len(full)), mode='edge')


def make_audio(path):
    n_tot = int(DUR * SR)
    music = np.zeros(n_tot)
    sfx = np.zeros(n_tot)
    dog = np.zeros(n_tot)
    buf = music

    def add(sig, t, g, dst=None):
        dst = buf if dst is None else dst
        i = int(t * SR)
        if i < 0:
            sig, i = sig[-i:], 0
        if i >= len(dst):
            return
        j = min(len(dst), i + len(sig))
        dst[i:j] += g * sig[:j - i]

    C, AM, FM, G = (261.63, 329.63, 392.0), (220.0, 261.63, 329.63), (174.61, 220.0, 261.63), (196.0, 246.94, 293.66)
    roots = [130.81, 110.0, 87.31, 98.0, 130.81, 110.0, 87.31, 98.0]
    chords = [C, AM, FM, G, C, AM, FM, G]
    n_beats = int(round((T_SHINE - BEAT0) / 0.5))
    for j in range(n_beats):
        tb = BEAT0 + 0.5 * j
        b = j // 4
        if SONG_A - 0.45 <= tb < SONG_B - 0.05:
            continue  # la musique se tait : on n'entend que le chien
        add(s_kick(), tb, 0.5)
        add(s_bass(roots[b]), tb, 0.2)
        if j % 2 == 1:
            add(s_clap(), tb, 0.16)
        add(s_hat(), tb + 0.25, 0.07)
        add(s_pluck(chords[b], tau=0.07, dur=0.2), tb + 0.25, 0.06)
    add(s_riser(0.75), T_SHINE - 0.75, 0.07)
    t = tt_(DUR - T_SHINE)
    pad = sum(np.sin(2 * np.pi * f * t) + 0.3 * np.sin(4 * np.pi * f * t) for f in (130.81, 261.63, 329.63, 392.0, 523.25))
    add(pad * np.minimum(1, t / 0.01) * np.exp(-t / 0.9) / 5, T_SHINE, 0.3)
    add(s_kick(), T_SHINE, 0.55)
    add(s_bass(65.41, 1.2), T_SHINE, 0.25)
    add(s_clap(), T_SHINE, 0.12)

    buf = sfx
    for i in range(3):
        add(s_pop(800 + i * 150, 320 + i * 40, 0.08), HOOK_LINE_T[i] + 0.05, 0.22)
    add(s_thump(), HOOK_LINE_T[2] + 0.17, 0.45)
    add(s_pop(700, 260, 0.12), T_DOG_HOOK + 0.06, 0.3)
    add(s_whoosh(0.5, True), T_HOOK_OUT - 0.08, 0.3)
    add(s_sweep(SCAN_D), T_SCAN, 0.08)
    add(s_sparkle(0.5, seed=1), T_SCAN + SCAN_D - 0.05, 0.16)
    for tc in (T_CAP1_OUT + 0.07, T_CAP2_OUT):
        add(s_whoosh(0.3, False), tc, 0.12)
    for tp in (T_TAP_SON, T_TAP_PLAY, T_TAP_TEXT, T_TAP_ADD):
        add(s_click(), tp, 0.16)
    add(s_pop(1100, 500, 0.09), T_BADGE + 0.05, 0.22)
    add(s_thump(), T_WOW + 0.13, 0.3)
    add(s_pop(1400, 500, 0.08), T_WOW + 0.13, 0.15)
    add(s_whoosh(0.38, True), T_SLIDE, 0.16)
    add(s_pop(500, 1300, 0.14), T_SEND + 0.1, 0.22)
    add(s_pop(900, 400, 0.09), T_MSG3 + 0.04, 0.22)
    add(s_whoosh(0.55, True), T_WIPE1 - 0.15, 0.32)
    add(s_thump(), T_WIPE1 + 0.25, 0.3)
    for i in range(3):
        add(s_pop(700 + i * 150, 300, 0.08), BEN_T[i] + 0.05, 0.18)
    for f in FLOATERS:
        add(s_pop(1200, 600, 0.07), f[4] + 0.1, 0.12)
    add(s_pop(700, 260, 0.12), T_DOG_BEN + 0.1, 0.2)
    add(s_whoosh(0.45, True), T_WIPE2 - 0.1, 0.28)
    add(s_pop(800, 300, 0.12), T_MARK + 0.12, 0.3)
    add(s_chime(), T_MARK + 0.15, 0.32)
    add(s_pop(1000, 450, 0.1), T_CTA + 0.12, 0.2)
    add(s_pop(1150, 500, 0.1), T_CTA + 0.22, 0.18)
    add(s_sparkle(0.6, seed=4), T_SHINE, 0.14)

    bed_peak = np.max(np.abs(music + sfx))
    music /= bed_peak
    sfx /= bed_peak
    song = dog_song()
    for (t0, d, _), src in DOG_PLAYS:
        add(dog_clip(song, src, d), t0, 1.0, dog)
    act = np.abs(dog) > 0.02
    dog *= 10 ** (-12 / 20) / np.sqrt(np.mean(dog[act] ** 2))
    env = smooth_env(np.abs(dog), 0.01, 0.15)
    active = np.clip((20 * np.log10(env + 1e-9) + 32) / 10, 0, 1)
    music *= 1 - 0.9 * active
    sfx *= 1 - 0.6 * active
    x = 0.95 * (music + sfx) + dog
    x = x / np.percentile(np.abs(x), 99.95) * 0.85
    x = np.tanh(1.25 * x) / np.tanh(1.25)
    x = x / np.max(np.abs(x)) * 0.93
    fade = int(0.5 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    st = np.stack([pcm, pcm], axis=1)
    with wave.open(path, 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(st.tobytes())


# ---------------------------------------------------------------- main
def main():
    mode = sys.argv[1]
    if mode == '--sheet':
        ts = [float(x) for x in sys.argv[2].split(',')]
        cols = 4
        tw, th = 360, 640
        rows = math.ceil(len(ts) / cols)
        sheet = Image.new('RGB', (cols * tw, rows * th), (30, 30, 30))
        for i, t in enumerate(ts):
            f = render(t).convert('RGB').resize((tw, th), LZ)
            sheet.paste(f, ((i % cols) * tw, (i // cols) * th))
        sheet.save(sys.argv[3])
    elif mode == '--png':
        render(float(sys.argv[2])).convert('RGB').save(sys.argv[3])
    elif mode == '--audio':
        make_audio(sys.argv[2])
    elif mode == '--video':
        import time
        w = imageio_ffmpeg.write_frames(
            sys.argv[2], (W, H), fps=FPS, codec='libx264', quality=None,
            macro_block_size=8, pix_fmt_out='yuv420p',
            output_params=['-crf', '17', '-preset', 'slow', '-movflags', '+faststart',
                           '-profile:v', 'high', '-level', '4.2'])
        w.send(None)
        t0 = time.time()
        for i in range(N_FRAMES):
            w.send(render(i / FPS).convert('RGB').tobytes())
            if i % 30 == 0:
                print(f'{i}/{N_FRAMES} {time.time() - t0:.0f}s', flush=True)
        w.close()


if __name__ == '__main__':
    main()
