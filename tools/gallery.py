# CurseForge gallery images (1280x720) and the GitHub social preview (1280x640) from the owner's
# in-game screenshots (English addon texts), in the gallery style of the Forever series.
# Usage: python3 tools/gallery.py <work dir>/   (needs Pillow and the Inter fonts; not in the zip)
# The work dir holds images/<name>.png (or .jpg) and the icon as icon.png; the results go to <work dir>/out/.
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont
BASE = sys.argv[1].rstrip("/") + "/" if len(sys.argv) > 1 else "./"
W, H = 1280, 720
FONTS = "/usr/share/fonts/opentype/inter/"
HEAD, SUBF, NAME = FONTS + "InterDisplay-Bold.otf", FONTS + "Inter-Medium.otf", FONTS + "Inter-SemiBold.otf"
TOP, BOTTOM = (0x0D, 0x10, 0x18), (0x14, 0x1B, 0x2B)
ACCENT, WHITE, SUB = (0x9B, 0x5C, 0xFF), (246, 244, 252), (0xA9, 0xB6, 0xD3)

def background(h, glow_box):
    bg = Image.new("RGB", (W, h))
    d = ImageDraw.Draw(bg)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (W, y)], fill=tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)))
    # a glow in the addon's colour behind the main shot
    g = Image.new("L", (W, h), 0)
    x0, y0, x1, y1 = glow_box
    ImageDraw.Draw(g).ellipse((x0 - 60, y0 - 40, x1 + 60, y1 + 40), fill=95)
    g = g.filter(ImageFilter.GaussianBlur(90))
    return Image.composite(Image.new("RGB", (W, h), ACCENT), bg, g)

def shot(name, box, scale, blur=()):
    path = BASE + "images/%s." % name
    im = Image.open(path + "png" if os.path.exists(path + "png") else path + "jpg").convert("RGB")
    for b in blur: # names of real characters
        im.paste(im.crop(b).filter(ImageFilter.GaussianBlur(7)), b[:2])
    im = im.crop(box)
    return im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)

def framed(bg, im, x, y):
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, im.width - 1, im.height - 1), 18, fill=255)
    sh = Image.new("RGBA", (im.width + 60, im.height + 60), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((30, 38, im.width + 30, im.height + 38), 18, fill=(0, 0, 0, 170))
    sh = sh.filter(ImageFilter.GaussianBlur(14))
    bg.paste(sh, (x - 30, y - 30), sh)
    bg.paste(im, (x, y), mask)
    ImageDraw.Draw(bg).rounded_rectangle((x - 1, y - 1, x + im.width, y + im.height), 19, outline=ACCENT, width=3)

def brand(bg, h):
    icon = Image.open(BASE + "icon.png").convert("RGBA").resize((36, 36), Image.LANCZOS)
    bg.paste(icon, (40, h - 56), icon)
    ImageDraw.Draw(bg).text((86, h - 48), "Last Breath Forever", font=ImageFont.truetype(NAME, 18), fill=WHITE)

def make(out, title, subtitle, im, feature=False):
    size = 84 if feature else 58
    head_h = 40 + size + (44 if subtitle else 18)
    x, y = (W - im.width) // 2, head_h + (H - 70 - head_h - im.height) // 2
    bg = background(H, (x, y, x + im.width, y + im.height))
    d = ImageDraw.Draw(bg)
    d.text((56, 34), title, font=ImageFont.truetype(HEAD, size), fill=WHITE)
    if subtitle:
        d.text((58, 40 + size + 6), subtitle, font=ImageFont.truetype(SUBF, 26), fill=SUB)
    framed(bg, im, x, y)
    brand(bg, H)
    bg.save(BASE + "out/" + out, optimize=True)

def social(im):
    h = 640
    bg = background(h, (80, 40, 1200, 600))
    d = ImageDraw.Draw(bg)
    av = Image.open(BASE + "icon.png").convert("RGBA").resize((200, 200), Image.LANCZOS)
    bg.paste(av, (64, 48), av)
    d.text((300, 62), "Last Breath Forever", font=ImageFont.truetype(HEAD, 72), fill=WHITE)
    d.text((304, 160), "About how many seconds each enemy has left", font=ImageFont.truetype(SUBF, 30), fill=SUB)
    d.text((304, 202), "Target, focus and nameplates  ·  WoW: Forever", font=ImageFont.truetype(SUBF, 30), fill=SUB)
    framed(bg, im, (W - im.width) // 2, 300)
    bg.save(BASE + "out/social-preview.png", optimize=True)

# 19 Nov, Razorfen Kraul (priest 34). Crops keep the enemies, the frames and the seconds; party
# names below the crops are cut off, the top of the one left at the bottom edge is blurred
pull = shot("172220", (800, 175, 1300, 330), 2.4, [(930, 306, 973, 320)])
make("01_nameplates.png", "Which mob dies first?", None, pull, feature=True)
# 18 Nov, the Violet Hold: five enemies of one pull with their seconds (nameplates then with the
# icon); an error text of the game above the target is blurred
pack = shot("200744", (650, 146, 1300, 392), 1.85, [(1205, 318, 1290, 336), (650, 146, 993, 166), (993, 146, 1045, 159)])
make("02_boss_and_adds.png", "Switch targets, keep the seconds",
     "Every enemy of the pull is counted, also while it is not your target.", pack)
tgt = shot("171701", (1050, 200, 1290, 330), 2.6, [(1205, 315, 1290, 335)])
make("03_time_to_die.png", "Know when your target dies",
     "About how many seconds it has left, right next to its frame.", tgt)
# 30 Nov, Gnomeregan (0.2.6): a boss at 2 % in red on the target frame, its nameplate and the
# focus frame; players' names (target of target, totems) blurred
both = shot("171037", (905, 205, 1560, 345), 1.75, [(1205, 317, 1290, 338), (1462, 343, 1540, 362), (900, 306, 1045, 330), (870, 255, 960, 278)])
make("04_last_seconds_focus.png", "Save the cooldown for the end",
     "The last seconds turn red. A second frame for your focus: healers keep the boss there.", both)
# 20 Nov, 0.2.2: the settings window with the new time labels (focus and nameplates with their own rows)
opts = shot("162751", (386, 116, 1504, 778), 0.78)  # 11 Dec, 1.1.0: yellow and execute per column, Show: solo / party / raid
make("05_settings.png", "Target, focus, nameplates: your way", None, opts)
# 1 Dec, Scarlet Monastery (0.2.7): the three colours, three shots of the target frame side by side
from PIL import Image as _I
# a name behind the lower right of the target frame in the third shot is blurred
_parts = [shot(n, (1058, 213, 1270, 306), 1.55, [(1140, 295, 1202, 305), (1256, 293, 1268, 305)] if n == "181927" else ())
          for n in ("181332", "181224", "181927")]
_im = _I.new("RGB", (sum(p.width for p in _parts) + 52, max(p.height for p in _parts) + 44), (16, 19, 28))
_x, _f = 0, ImageFont.truetype(SUBF, 24)
for _p, _t, _c in zip(_parts, ("30 s left: white", "12 s: yellow", "3 s: red and bigger"),
                      ((240, 240, 240), (255, 176, 40), (255, 90, 100))):
    _im.paste(_p, (_x, 0))
    _d = ImageDraw.Draw(_im)
    _d.text((_x + (_p.width - _d.textlength(_t, font=_f)) / 2, _p.height + 8), _t, font=_f, fill=_c)
    _x += _p.width + 26
make("06_white_yellow_red.png", "White, yellow, red",
     "The seconds turn yellow before the end and red, bigger, in the last seconds.", _im)
# 1 Dec: a boss as target and focus and its nameplate, one number; a pet owner's and two
# target-of-target names blurred
one = shot("181638", (722, 160, 1560, 385), 1.42, [(700, 204, 780, 224), (1205, 308, 1285, 330), (1460, 334, 1540, 356)])
make("07_one_enemy_one_number.png", "One boss, one number",
     "Target frame, focus frame and its nameplate show the same seconds.", one)
social(shot("172220", (760, 172, 1300, 335), 1.2, [(930, 306, 973, 320)]))
