"""Builds the Google Play and App Store listing images from the app icon and the raw emulator screenshots.

Usage: python make.py [--status-bar PX] [--nav-bar PX]
Reads assets/app_icon.png and tools/store-screenshots/out/raw (English) and raw-de (German),
writes to tools/store-listing/out/.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ICON = ROOT / "assets" / "app_icon.png"
FONTS = ROOT / "assets" / "fonts"
SHOTS = ROOT / "tools" / "store-screenshots" / "out"
OUT = HERE / "out"

# Dark tokens from lib/ui/core/theme/schuly_theme.dart, and the icon's blue (pubspec's background_color_ios).
BACKGROUND = (0x0A, 0x0A, 0x0A)
FOREGROUND = (0xFA, 0xFA, 0xFA)
MUTED = (0xA1, 0xA1, 0xA1)
BLUE = (0x21, 0x98, 0xFE)

# The store order: what a student opens the app for first.
PAGES = ["home-dark", "agenda-dark", "grades-dark", "absences-dark", "account-dark"]
LANGS = {"en": "raw", "de": "raw-de"}
TAGLINE = {
    "en": ("Grades, absences and timetable", "for Swiss students, in one app."),
    "de": ("Noten, Absenzen und Stundenplan", "für Lernende in der Schweiz, in einer App."),
}

# One headline per page in PAGES, two lines each.
HEADLINES = {
    "en": ["Your school day\nat a glance", "Your timetable,\nrooms and teachers", "Every grade and\nevery average",
           "Report and track\nyour absences", "All your schools\nin one app"],
    "de": ["Dein Schultag\nauf einen Blick", "Dein Stundenplan\nmit allen Räumen", "Alle Noten und\njeder Schnitt",
           "Absenzen melden\nund im Blick behalten", "Alle Schulen\nin einer App"],
}

PLAY_SIZE =(1200, 2400)  # Play allows at most 2:1, the raw 1080x2400 is 2.22:1
APPLE_SIZE = (1320, 2868)  # iPhone 6.9"
APPLE_63_SIZE = (1206, 2622)  # "iPhone mit Dynamic Island (mittleres Display)", the slot App Store Connect asks for first
HEADER_SIZE = (3840, 1646)  # App Store product page header ("Kopfzeile")


def font(weight, size):
    return ImageFont.truetype(str(FONTS / f"Geist-{weight}.ttf"), size)


def opaque_icon(size):
    """The icon as a full square: its transparent rounded corners are filled with the icon's own edge colours."""
    icon = Image.open(ICON).convert("RGBA")
    side = max(icon.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(icon, ((side - icon.width) // 2, (side - icon.height) // 2))
    # Only the fully opaque inside, about 12 px in from the anti-aliased rim and its shading.
    inside = square.getchannel("A").point(lambda a: 255 if a == 255 else 0)
    for _ in range(3):
        inside = inside.filter(ImageFilter.MinFilter(9))
    # The inside's colours, blurred and divided by the blurred coverage, give the gradient behind the corners.
    rgb = np.asarray(square.convert("RGB"), dtype=np.float32) * (np.asarray(inside, dtype=np.float32)[..., None] / 255)
    blur = lambda a: np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(side // 8)), dtype=np.float32)
    cover = blur(np.asarray(inside))
    fill = np.stack([blur(rgb[..., c].astype(np.uint8)) for c in range(3)], -1) / np.maximum(cover, 1)[..., None] * 255
    out = Image.fromarray(np.clip(fill, 0, 255).astype(np.uint8))
    out.paste(square.convert("RGB"), (0, 0), inside.filter(ImageFilter.GaussianBlur(6)))
    return out.resize((size, size), Image.LANCZOS)


def play_icon():
    out = OUT / "play" / "icon-512.png"
    opaque_icon(512).save(out, optimize=True)
    print(out)


FEATURE = {
    "en": dict(tagline="Grades, absences, timetable.", sub="For students in Switzerland.", subject="Maths", grade="5.5",
               lessons=[("08:00", "German", "2.14", (0x60, 0xA5, 0xFA)), ("09:00", "English", "3.02", (0xF4, 0x72, 0xB6))], absence="Absence excused"),
    "de": dict(tagline="Noten, Absenzen, Stundenplan.", sub="Für Lernende in der Schweiz.", subject="Mathematik", grade="5.5",
               lessons=[("08:00", "Deutsch", "2.14", (0x60, 0xA5, 0xFA)), ("09:00", "Englisch", "3.02", (0xF4, 0x72, 0xB6))], absence="Absenz entschuldigt"),
}
GOOD = (0x16, 0xA3, 0x4A)
INK = (0x17, 0x1B, 0x26)
SOFT = (0x6B, 0x72, 0x80)


def _card(w, h, s):
    """A white rounded card, s times the final size."""
    card = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle((0, 0, w * s - 1, h * s - 1), radius=22 * s, fill=(255, 255, 255, 255))
    return card


def _place(img, card, x, y, angle, s):
    """Pastes a card rotated by angle with a soft shadow; x, y is its centre at final scale."""
    card = card.rotate(angle, resample=Image.BICUBIC, expand=True)
    pad = 60 * s  # room for the blur, so the shadow fades out instead of ending at the card's box
    alpha = Image.new("L", (card.width + 2 * pad, card.height + 2 * pad), 0)
    alpha.paste(card.getchannel("A").point(lambda a: int(a * 0.32)), (pad, pad))
    shadow = Image.new("RGBA", alpha.size, (4, 24, 70, 0))
    shadow.putalpha(alpha.filter(ImageFilter.GaussianBlur(16 * s)))
    cx, cy = x * s - card.width // 2, y * s - card.height // 2
    img.alpha_composite(shadow, (cx - pad, cy - pad + 12 * s))
    img.alpha_composite(card, (cx, cy))


def _backdrop(w, h, s, glow_box, dot=28):
    """The brand background, s times the final size: a diagonal gradient from the icon's light blue to a deep blue, a soft
    light in glow_box and a faint dot grid as on schuly.dev."""
    yy, xx = np.mgrid[0:h * s, 0:w * s].astype(np.float32)
    k = np.clip((xx / (w * s)) * 0.6 + (yy / (h * s)) * 0.4, 0, 1)[..., None]
    top, bottom = np.array([0x3B, 0xAE, 0xFF], np.float32), np.array([0x0A, 0x4F, 0xD0], np.float32)
    img = Image.fromarray((top * (1 - k) + bottom * k).astype(np.uint8)).convert("RGBA")
    glow = Image.new("L", img.size, 0)
    ImageDraw.Draw(glow).ellipse([v * s for v in glow_box], fill=90)
    img.alpha_composite(Image.merge("RGBA", (*[Image.new("L", img.size, 255)] * 3, glow.filter(ImageFilter.GaussianBlur(90 * s)))))
    dots = Image.new("RGBA", img.size, (0, 0, 0, 0))
    dd = ImageDraw.Draw(dots)
    # Off the outer columns and rows: the App Store header repeats those to its full width.
    for gx in range(dot // 2 * s, (w - dot // 2) * s, dot * s):
        for gy in range(dot // 2 * s, (h - dot // 2) * s, dot * s):
            dd.ellipse((gx, gy, gx + dot * 3 // 28 * s, gy + dot * 3 // 28 * s), fill=(255, 255, 255, 26))
    img.alpha_composite(dots)
    return img


def feature_graphic(lang):
    """Play's feature graphic: bright brand blue (Play's own backgrounds are black and white), the name and a few words, and
    three of the app's own cards as the teaser. Everything stays between x 150 and 874, since the store grid crops the sides."""
    t = FEATURE[lang]
    s = 2  # drawn at twice the size, then scaled down for clean edges
    w, h = 1024, 500
    img = _backdrop(w, h, s, (560, 40, 1020, 500))
    d = ImageDraw.Draw(img)
    # Name with the icon, then the tagline.
    icon = Image.open(ICON).convert("RGBA").resize((96 * s, 96 * s), Image.LANCZOS)
    img.alpha_composite(icon, (150 * s, 120 * s))
    d.text((266 * s, 112 * s), "Schuly", font=font("Bold", 92 * s), fill=(255, 255, 255))
    d.text((152 * s, 262 * s), t["tagline"], font=font("SemiBold", 28 * s), fill=(255, 255, 255))
    d.text((152 * s, 306 * s), t["sub"], font=font("Medium", 24 * s), fill=(0xDB, 0xEC, 0xFF))

    # Card 1, a grade: the subject, its grades on the 1 to 6 line, and the Zeugnis grade.
    c = _card(236, 112, s)
    cd = ImageDraw.Draw(c)
    cd.text((22 * s, 22 * s), t["subject"], font=font("SemiBold", 21 * s), fill=INK)
    # As the app's dot line: a faint mark at 4, a dot per grade and the average as a tick in the accent.
    gx = lambda g: 22 + (g - 1) / 5 * 124
    grades = [4.5, 6.0]  # average 5.25, the Zeugnis 5.5
    cd.line((22 * s, 78 * s, 146 * s, 78 * s), fill=(0xE5, 0xE7, 0xEB), width=3 * s)
    cd.line((gx(4) * s, 71 * s, gx(4) * s, 85 * s), fill=(0xC4, 0xC8, 0xCF), width=s)
    for g in grades:
        cd.ellipse(((gx(g) - 7) * s, 71 * s, (gx(g) + 7) * s, 85 * s), fill=GOOD if g >= 5 else (0xF5, 0x9E, 0x0B), outline=(255, 255, 255), width=2 * s)
    a = gx(sum(grades) / len(grades))
    cd.rounded_rectangle(((a - 3) * s, 67 * s, (a + 3) * s, 89 * s), radius=2 * s, fill=(0x1D, 0x6F, 0xF2), outline=(255, 255, 255), width=s)
    cd.rounded_rectangle((160 * s, 28 * s, 216 * s, 84 * s), radius=14 * s, fill=(0xDC, 0xFC, 0xE7))
    cd.text((188 * s, 56 * s), t["grade"], font=font("Bold", 26 * s), fill=GOOD, anchor="mm")

    # Card 2, two lessons.
    c2 = _card(236, 128, s)
    cd2 = ImageDraw.Draw(c2)
    for i, (time, subject, room, colour) in enumerate(t["lessons"]):
        y = 20 + i * 54
        cd2.rounded_rectangle((20 * s, y * s, 26 * s, (y + 40) * s), radius=3 * s, fill=colour)
        cd2.text((38 * s, y * s), subject, font=font("SemiBold", 21 * s), fill=INK)
        cd2.text((38 * s, (y + 24) * s), f"{time} · {room}", font=font("Medium", 16 * s), fill=SOFT)

    # Card 3, an excused absence.
    label = font("SemiBold", 19 * s)
    c3 = _card(round(62 + label.getlength(t["absence"]) / s + 20), 60, s)
    cd3 = ImageDraw.Draw(c3)
    cd3.ellipse((18 * s, 14 * s, 50 * s, 46 * s), fill=GOOD)
    cd3.line(((26 * s, 31 * s), (32 * s, 37 * s), (43 * s, 23 * s)), fill=(255, 255, 255), width=4 * s, joint="curve")
    cd3.text((62 * s, 30 * s), t["absence"], font=label, fill=INK, anchor="lm")

    _place(img, c2, 748, 132, -4, s)
    _place(img, c, 750, 262, 4, s)
    _place(img, c3, 742, 376, -3, s)

    out = OUT / "play" / f"feature-graphic-{lang}.png"
    img.convert("RGB").resize((w, h), Image.LANCZOS).save(out, optimize=True)
    print(out)


def pad_edges(img, size, top_share=0.5):
    """Puts img in the middle of size, filling the margins by repeating its edge pixels, so the page background carries on."""
    w, h = size
    left, top = (w - img.width) // 2, round((h - img.height) * top_share)
    out = Image.new("RGB", size)
    out.paste(img, (left, top))
    if left:
        out.paste(img.crop((0, 0, 1, img.height)).resize((left, img.height)), (0, top))
        right = w - left - img.width
        out.paste(img.crop((img.width - 1, 0, img.width, img.height)).resize((right, img.height)), (left + img.width, top))
    if top:
        out.paste(out.crop((0, top, w, top + 1)).resize((w, top)), (0, 0))
    bottom = h - top - img.height
    if bottom:
        out.paste(out.crop((0, top + img.height - 1, w, top + img.height)).resize((w, bottom)), (0, top + img.height))
    return out


def screenshots(lang, status_bar, nav_bar):
    src = SHOTS / LANGS[lang]
    play_dir, apple_dir = OUT / "play" / lang, OUT / "apple" / lang
    play_dir.mkdir(parents=True, exist_ok=True)
    apple_dir.mkdir(parents=True, exist_ok=True)
    for i, page in enumerate(PAGES, 1):
        shot = Image.open(src / f"{page}.png").convert("RGB")
        # Without the Android status and navigation bars, so the same image fits both stores.
        shot = shot.crop((0, status_bar, shot.width, shot.height - nav_bar))
        name = f"{i:02d}-{page.removesuffix('-dark')}.png"
        headline = HEADLINES[lang][i - 1]
        promo(shot, headline, PLAY_SIZE).save(play_dir / name, optimize=True)
        promo(shot, headline, APPLE_SIZE).save(apple_dir / name, optimize=True)
        print(play_dir / name, apple_dir / name)


def promo(shot, headline, size):
    """A store screenshot: the banner's blue, a two-line headline, and the app screen as a rounded card with a shadow."""
    w, h = size
    img = _backdrop(w, h, 1, (-w * 0.2, h * 0.25, w * 1.2, h * 1.1), dot=40)
    # At most 80 % of the width, and room for the headline in the top fifth.
    sw = round(min(w * 0.8, (h * 0.8 - w * 0.06) * shot.width / shot.height))
    sh = round(shot.height * sw / shot.width)
    top = h - sh - round(w * 0.06)
    radius = round(sw * 0.07)
    screen = shot.resize((sw, sh), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (sw * 2, sh * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw * 2 - 1, sh * 2 - 1), radius * 2, fill=255)
    screen.putalpha(mask.resize((sw, sh), Image.LANCZOS))
    # A thin light rim, so the dark screen stands off the blue.
    rim = Image.new("RGBA", (sw + 8, sh + 8), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle((0, 0, sw + 7, sh + 7), radius + 4, fill=(255, 255, 255, 70))
    pad = 80
    alpha = Image.new("L", (sw + 2 * pad, sh + 2 * pad), 0)
    alpha.paste(screen.getchannel("A").point(lambda a: int(a * 0.45)), (pad, pad))
    shadow = Image.new("RGBA", alpha.size, (4, 24, 70, 0))
    shadow.putalpha(alpha.filter(ImageFilter.GaussianBlur(32)))
    x = (w - sw) // 2
    img.alpha_composite(shadow, (x - pad, top - pad + 24))
    img.alpha_composite(rim, (x - 4, top - 4))
    img.alpha_composite(screen, (x, top))
    # The headline, centred in the space above the screen.
    d = ImageDraw.Draw(img)
    f = font("Bold", round(w * 0.07))
    lines = headline.split("\n")
    lh = round(w * 0.085)
    y = (top - lh * len(lines)) // 2
    for j, line in enumerate(lines):
        d.text((w // 2, y + j * lh + lh // 2), line, font=f, fill=(255, 255, 255), anchor="mm")
    return img.convert("RGB")


def apple_63(lang):
    """The 6.3" iPhone screenshots: the 6.9" ones scaled down (both are 9:19.5, so nothing is cut or padded)."""
    src, dst = OUT / "apple" / lang, OUT / "apple-6.3" / lang
    dst.mkdir(parents=True, exist_ok=True)
    for f in sorted(src.glob("*.png")):
        Image.open(f).convert("RGB").resize(APPLE_63_SIZE, Image.LANCZOS).save(dst / f.name, optimize=True)
        print(dst / f.name)


def header(lang):
    """The App Store header banner: the feature graphic scaled to the banner height, its edges carried on to the full width."""
    graphic = Image.open(OUT / "play" / f"feature-graphic-{lang}.png").convert("RGB")
    h = HEADER_SIZE[1]
    graphic = graphic.resize((round(graphic.width * h / graphic.height), h), Image.LANCZOS)
    out = OUT / "apple" / f"header-{lang}.png"
    pad_edges(graphic, HEADER_SIZE).save(out, optimize=True)
    print(out)


def images_only():
    (OUT / "play").mkdir(parents=True, exist_ok=True)
    play_icon()
    for lang in LANGS:
        feature_graphic(lang)
        header(lang)
        if (OUT / "apple" / lang).exists():
            apple_63(lang)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    # The Pixel 8 AVD's bars in px. dumpsys window gives a 74 px statusBars inset, but the clock's glyphs reach row 82,
    # so the cut is a little lower; the app's own content starts below row 180. The gesture bar is the bottom 63 px.
    ap.add_argument("--status-bar", type=int, default=96)
    ap.add_argument("--nav-bar", type=int, default=63)
    args = ap.parse_args()
    (OUT / "play").mkdir(parents=True, exist_ok=True)
    play_icon()
    for lang in LANGS:
        feature_graphic(lang)
        screenshots(lang, args.status_bar, args.nav_bar)
        apple_63(lang)
        header(lang)
