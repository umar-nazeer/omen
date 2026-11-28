"""Cut the stage images from the brand reference Preview/omen-neutron.png.

  Preview/buehne/logo.webp   atom and lettering together: the still image shown at once and the fallback
                             without a 3D renderer.
  Preview/buehne/men.webp    the same crop with the atom faded out, so only the lettering remains next to
                             the live object.

The reference stays untouched. Its black background is replaced by the graphite of the stage (the light is
added on top, like a "screen" blend), so the pages need no blend modes. Needs Pillow (pip install pillow).
The results are committed, so this only runs when the reference changes.

The numbers in LOCKUP must match OmenBuehne.LOCKUP in Preview/buehne/omen-buehne.js, GRAPHITE must match
--graphit in Preview/buehne/omen.css.
"""
from pathlib import Path
import json
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'Preview/omen-neutron.png'
OUT = ROOT / 'Preview/buehne'

# Crop box in source pixels and the measured geometry of the atom inside the source image.
BOX = (180, 812, 1640, 1588)
NUCLEUS = (582, 1194)      # centre of the atom
RING_RADIUS = 185          # outer edge of the dark ring around the nucleus
LETTERS_LEFT = 777         # left edge of the M
CAPS = (1075, 1325)        # top and bottom of the capital letters
GRAPHITE = (10, 11, 13)    # #0a0b0d


def on_graphite(image, mask):
    """The image as light on the graphite stage. The mask fades parts out before mixing."""
    image = Image.composite(image, Image.new('RGB', image.size, (0, 0, 0)), mask)
    return ImageChops.screen(Image.new('RGB', image.size, GRAPHITE), image)


def main():
    image = Image.open(SOURCE).convert('RGB')
    if image.size != (1792, 2400):
        raise SystemExit('omen-neutron.png has a new size: measure BOX, NUCLEUS, RING_RADIUS and LETTERS_LEFT again')
    crop = image.crop(BOX)
    OUT.mkdir(parents=True, exist_ok=True)
    width, height = crop.size
    # Fade the outer edge to pure graphite, so the image box never shows against the stage.
    edge = Image.new('L', crop.size, 0)
    ImageDraw.Draw(edge).rectangle((26, 22, width - 27, height - 23), fill=255)
    edge = edge.filter(ImageFilter.GaussianBlur(12))
    # Lettering only: everything right of the M stays, and the left stem of the M at the height of the letters.
    # Soft edges, so no cut line shows where the glow of the atom ends.
    left = LETTERS_LEFT - BOX[0]
    wide = Image.new('L', crop.size, 0)
    ImageDraw.Draw(wide).rectangle((left + 96, 0, width, height), fill=255)
    wide = wide.filter(ImageFilter.GaussianBlur(34))
    stem = Image.new('L', crop.size, 0)
    ImageDraw.Draw(stem).rectangle((left + 9, CAPS[0] - BOX[1] - 2, width, CAPS[1] - BOX[1] + 2), fill=255)
    stem = stem.filter(ImageFilter.GaussianBlur(4))
    letters = ImageChops.multiply(ImageChops.lighter(wide, stem), edge)
    on_graphite(crop, edge).save(OUT / 'logo.webp', 'WEBP', quality=86, method=6)
    on_graphite(crop, letters).save(OUT / 'men.webp', 'WEBP', quality=86, method=6)
    lockup = {
        'aspect': round(width / height, 4),
        'centreX': round((NUCLEUS[0] - BOX[0]) / width, 4),
        'centreY': round((NUCLEUS[1] - BOX[1]) / height, 4),
        'ring': round(RING_RADIUS / width, 4),
        'letters': round(left / width, 4),
    }
    for name in ('logo.webp', 'men.webp'):
        corner = Image.open(OUT / name).convert('RGB').getpixel((3, 3))
        print(name, crop.size, f'{(OUT / name).stat().st_size / 1000:.0f} kB', 'corner', corner)
    print('LOCKUP =', json.dumps(lockup))


if __name__ == '__main__':
    main()
