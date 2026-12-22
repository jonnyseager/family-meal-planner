"""Builds the welcome screens' pictures from the four approved recipe photos.

Run: python3 build-pictures.py <folder with the original photos> <output folder>
Needs numpy and Pillow, and macOS `sips` to write HEIC.
"""
import pathlib
import subprocess
import sys

import numpy as np
from PIL import Image

# Photo, then the plate's centre and radius in a 1200 x 900 copy, then the size to ship in pixels.
DISHES = {
    "traybake": ("fe649f012d14136c", 599.5, 450.5, 334, 1280),
    "bolognese": ("5752bf77a4a6ecf4", 600, 452, 316, 960),
    "sandwich": ("8ed45cc880341895", 600, 450, 305, 720),
    "porridge": ("40553ae73fe6df68", 599.5, 452, 252, 640),
}
DISH_QUALITY = 60
CLOTH_QUALITY = 45
# How strongly the light weave shows. Stronger, and its darkest threads make text on it too faint.
CLOTH_WEAVE = 0.9
LIMIT = 2_000_000


def photo(folder, name):
    return Image.open(folder / f"Gemini_Generated_Image_{DISHES[name][0]}.jpeg").convert("RGB")


def heic(image, path, quality):
    png = path.with_suffix(".png")
    image.save(png)
    subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", str(quality), str(png), "--out", str(path)],
                   check=True, capture_output=True)
    png.unlink()


def broad_light(a, r):
    """The slow change of light across a strip: a box blur three times over, with mirrored edges."""
    x = a.copy()
    for _ in range(3):
        for ax in (0, 1):
            k = min(r, x.shape[ax] - 1)
            q = np.pad(x, [(k, k) if i == ax else (0, 0) for i in range(3)], mode="reflect")
            cs = np.cumsum(q, axis=ax, dtype="float64")
            cs = np.concatenate([np.zeros_like(np.take(cs, [0], ax)), cs], ax)
            n, w = x.shape[ax], 2 * k + 1
            x = (np.take(cs, range(w, w + n), ax) - np.take(cs, range(0, n), ax)) / w
    return x


def weave(folder):
    """The cloth's texture alone: the clear edges of three photos, joined with soft overlaps."""
    p, s, o = (np.asarray(photo(folder, n)).astype("float32") for n in ("porridge", "sandwich", "bolognese"))
    k = p.shape[1] / 1200
    cut = lambda a, x0, x1: a[:, round(x0 * k):round(x1 * k)]
    strips = [cut(p, 0, 300), cut(s, 950, 1200), cut(o, 0, 245), cut(s, 0, 255), cut(o, 960, 1200), cut(p, 900, 1200)]
    overlap = round(70 * k)
    fine = [a - broad_light(a, round(60 * k)) for a in strips]
    spread = np.mean([a.std() for a in fine])
    fine = [a * (spread / a.std()) for a in fine]
    width = sum(a.shape[1] for a in fine) - overlap * (len(fine) - 1)
    out = np.zeros((p.shape[0], width, 3))
    ramp = np.sin(np.linspace(0, np.pi / 2, overlap))
    x = 0
    for i, a in enumerate(fine):
        w = np.ones(a.shape[1])
        if i:
            w[:overlap] = ramp
        if i < len(fine) - 1:
            w[-overlap:] = ramp[::-1]
        out[:, x:x + a.shape[1]] += a * w[None, :, None]
        x += a.shape[1] - overlap
    return out, k


def patch(a, k):
    """Covers a round mark on the fold with clean cloth from further along it."""
    # Measured in pixels of a 1200-wide copy of a photo, as DISHES is: about a point each on screen.
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]] / k
    d = np.sqrt(((xx - 328) / 72) ** 2 + ((yy - 430) / 34) ** 2)

    def mask(solid, gone):
        m = np.clip((gone - d) / (gone - solid), 0, 1)
        return (m * m * (3 - 2 * m))[..., None]

    clean = np.roll(a, (round(-4 * k), round(-429 * k)), axis=(0, 1))
    light, clean_light = broad_light(a, round(6 * k)), broad_light(clean, round(6 * k))
    # The light blends over a wide band. The weave changes over a narrow one: two weaves
    # averaged over a wide band blur into a smudge.
    wide, narrow = mask(0.85, 1.9), mask(1.05, 1.2)
    return light * (1 - wide) + clean_light * wide + (a - light) * (1 - narrow) + (clean - clean_light) * narrow


def cloth(texture, k, base, amount, low, high):
    h, w, _ = texture.shape
    yy, xx = np.linspace(-1, 1, h)[:, None, None], np.linspace(-1, 1, w)[None, :, None]
    lit = np.clip(np.array(base)[None, None] * (1 - 0.035 * xx - 0.02 * yy) + texture * amount, low, high)
    return Image.fromarray(np.clip(patch(lit, k), 0, 255).astype("uint8"))


def luminance(a):
    c = np.asarray(a, float) / 255
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return c @ np.array([0.2126, 0.7152, 0.0722])


def contrast(ink, image, quantile):
    a = luminance(ink)
    b = np.quantile(luminance(np.asarray(image)), quantile)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def main(folder, out):
    out.mkdir(parents=True, exist_ok=True)
    for name, (_, cx, cy, r, size) in DISHES.items():
        image = photo(folder, name)
        k = image.width / 1200
        box = [round(v * k) for v in (cx - r, cy - r, cx + r, cy + r)]
        heic(image.crop(box).resize((size, size), Image.LANCZOS), out / f"{name}.heic", DISH_QUALITY)
    texture, k = weave(folder)
    light = cloth(texture, k, [222, 215, 205.0], CLOTH_WEAVE, 0, 255)
    grey = np.repeat(texture.mean(-1, keepdims=True), 3, -1) * np.array([1, 0.92, 0.82])
    dark = cloth(grey, k, [50, 43, 35.0], 0.42, 6, 130)
    heic(light, out / "cloth-light.heic", CLOTH_QUALITY)
    heic(dark, out / "cloth-dark.heic", CLOTH_QUALITY)
    # Main text laid straight on the cloth, against all but the most extreme 0.1% of it.
    worst = {"light": contrast((0x23, 0x20, 0x1E), light, 0.001), "dark": contrast((0xF1, 0xEC, 0xE3), dark, 0.999)}
    sizes = {f.name: f.stat().st_size for f in sorted(out.glob("*.heic"))}
    print(light.size, sizes, "total", sum(sizes.values()), {k: round(v, 2) for k, v in worst.items()})
    if sum(sizes.values()) > LIMIT or min(worst.values()) < 4.8:
        sys.exit("Too big, or text on the cloth is too faint")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
