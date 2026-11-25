"""
Generates the shop icons (game passes and developer products) uploaded to Roblox.

Each icon is 512x512: a radial gradient in the item's colour, a thick navy ring,
a big emoji and a short caption. Run from anywhere:

    python tools/make_shop_icons.py

Output: assets/icons/<key>.png
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 512
OUTLINE = (27, 27, 58)
EMOJI_FONT = "C:/Windows/Fonts/seguiemj.ttf"
CAPTION_FONT = "C:/Windows/Fonts/segoeuib.ttf"
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "icons"

# key: (emoji, caption, rgb colour) - mirrors src/shared/Config/Products.luau
ICONS = {
    "DoubleMoney": ("💰", "2X", (70, 200, 60)),
    "VIP": ("👑", "VIP", (255, 190, 30)),
    "Lucky": ("🍀", "LUCKY", (60, 210, 120)),
    "SuperLucky": ("🌟", "SUPER", (150, 90, 255)),
    "SpinX2": ("🧬", "2X SPIN", (255, 90, 200)),
    "SpinX3": ("🎰", "3X SPIN", (255, 60, 120)),
    "AutoCollect": ("🧲", "AUTO", (40, 200, 160)),
    "Speed": ("👟", "SPEED", (70, 170, 255)),
    "StarterPack": ("🎁", "STARTER", (255, 80, 170)),
    "SkipIncubator": ("⚡", "INSTANT", (255, 200, 40)),
    "CrateMythic": ("🔥", "MYTHIC", (255, 46, 99)),
    "CrateLegendary": ("👑", "LEGEND", (255, 196, 0)),
    "CrateEpic": ("💜", "EPIC", (155, 77, 255)),
    "CrateRare": ("💙", "RARE", (30, 144, 255)),
    "MoneyHuge": ("🏰", "24H", (255, 190, 30)),
    "MoneyLarge": ("🏦", "6H", (40, 200, 120)),
    "MoneyMedium": ("💰", "2H", (60, 190, 80)),
    "MoneySmall": ("💵", "30M", (90, 200, 90)),
    "FusionSlot2": ("🧪", "SLOT 2", (60, 200, 255)),
    "FusionSlot3": ("🧪", "SLOT 3", (255, 190, 40)),
    "CrystalMine": ("⛏", "MINE", (70, 120, 255)),
    "CrystalsMega": ("💎", "6500", (150, 90, 255)),
    "CrystalsHuge": ("💎", "3000", (110, 110, 255)),
    "CrystalsLarge": ("💎", "1200", (60, 150, 255)),
    "CrystalsMedium": ("💎", "550", (40, 190, 240)),
    "CrystalsSmall": ("💎", "250", (60, 220, 230)),
}


def lighten(color, amount):
    return tuple(int(c + (255 - c) * amount) for c in color)


def darken(color, amount):
    return tuple(int(c * (1 - amount)) for c in color)


def radial_background(color):
    inner, outer = lighten(color, 0.45), darken(color, 0.25)
    background = Image.new("RGB", (SIZE, SIZE), outer)
    draw = ImageDraw.Draw(background)
    steps = 120
    for step in range(steps):
        t = step / steps
        radius = int(SIZE * 0.75 * (1 - t))
        blend = tuple(int(outer[i] + (inner[i] - outer[i]) * t) for i in range(3))
        center = SIZE // 2
        draw.ellipse((center - radius, center - radius - 30, center + radius, center + radius - 30), fill=blend)
    return background


def make_icon(emoji, caption, color):
    icon = radial_background(color).convert("RGBA")

    # Soft light rays behind the emoji.
    rays = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    rays_draw = ImageDraw.Draw(rays)
    for index in range(12):
        start = index * 30
        rays_draw.pieslice((-SIZE // 2, -SIZE // 2 - 40, SIZE * 1.5, SIZE * 1.5 - 40), start, start + 12, fill=(255, 255, 255, 38))
    icon = Image.alpha_composite(icon, rays)

    # Emoji with a drop shadow.
    emoji_font = ImageFont.truetype(EMOJI_FONT, 230)
    emoji_layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(emoji_layer).text((SIZE // 2, SIZE // 2 - 40), emoji, font=emoji_font, anchor="mm", embedded_color=True)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 110), mask=emoji_layer.split()[3])
    shadow = shadow.filter(ImageFilter.GaussianBlur(8)).transform((SIZE, SIZE), Image.AFFINE, (1, 0, -6, 0, 1, -10))
    icon = Image.alpha_composite(icon, shadow)
    icon = Image.alpha_composite(icon, emoji_layer)

    # Caption with a thick outline.
    draw = ImageDraw.Draw(icon)
    caption_font = ImageFont.truetype(CAPTION_FONT, 96 if len(caption) <= 5 else 78)
    draw.text((SIZE // 2, SIZE - 92), caption, font=caption_font, anchor="mm", fill=(255, 255, 255), stroke_width=12, stroke_fill=OUTLINE)

    # Rounded corners and a navy ring.
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SIZE - 1, SIZE - 1), radius=96, fill=255)
    ImageDraw.Draw(icon).rounded_rectangle((8, 8, SIZE - 9, SIZE - 9), radius=90, outline=OUTLINE, width=16)
    icon.putalpha(mask)
    return icon


def main():
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for key, (emoji, caption, color) in ICONS.items():
        make_icon(emoji, caption, color).save(OUTPUT_DIR / f"{key}.png")
        print(f"wrote {key}.png")


if __name__ == "__main__":
    main()
