-- MageKit themes: the list. To add one, copy a Register block and put its
-- textures in Media/. It then shows up in the theme picker and as
-- /magekit theme <key>. Leave out any part the theme doesn't need.
--
--   key      saved name and slash command word, lowercase, not "default"
--   name     what the picker shows
--   logo     the logo (128x128)
--   colors   any of Glass.colors (Glass.lua): normal, hover, set, combat = { top, bottom };
--            under, outlineSet, shadow = one color
--   top      strip along the top edge: tile (256x64, repeats sideways, 48 x 12 units) and
--            cap (64x64, the left end, mirrored for the right). The box's edge runs
--            6 units (32 pixels) from the texture's top
--   lights   wire (128x64, one swag, repeats), bulb (64x64, white), glow (64x64, white)
--            and the bulbs' colors, in turn
--   hang     tile (256x64, 48 x 12 units, repeats): icicles or the like under the box
--   corner   frost or the like (128x128) in the top right corner
--   figure   a small character (128x128, feet at the bottom) at the right side of
--            Quick Buff and on top of the welcome window
--   falling  small and big (64x64, white), color to tint them (white if left out)
--
-- docs/media/magekit_themes.py draws the textures; start from it for new ones.
local _, ns = ...
local Theme = ns.Theme

local function C(r, g, b, a) return { r / 255, g / 255, b / 255, a } end

Theme.Register({
    key = "christmas", name = "Christmas",
    logo = "ChristmasLogo",
    colors = {
        normal = { C(46, 74, 104, .78), C(15, 27, 46, .80) },
        hover  = { C(74, 108, 142, .80), C(28, 46, 72, .80) },
        under  = C(15, 27, 46, .80),
        outlineSet = { .62, .76, .90, .75 },
    },
    top = { tile = "WinterSnow", cap = "WinterSnowEnd" },
    lights = { wire = "WinterWire", bulb = "WinterBulb", glow = "WinterGlow",
               colors = { { .95, .22, .20 }, { .25, .80, .36 }, { 1, .78, .25 }, { .36, .66, 1 } } },   -- red, green, gold, blue
    figure = "ChristmasSnowman",
    falling = { small = "WinterGlow", big = "WinterFlake" },
})

Theme.Register({
    key = "frozen", name = "Frozen",
    logo = "FrozenLogo",
    colors = {
        normal = { C(82, 130, 166, .78), C(28, 58, 88, .82) },
        hover  = { C(116, 166, 200, .80), C(48, 84, 118, .82) },
        under  = C(22, 46, 72, .82),
        outlineSet = { .75, .89, .98, .85 },
    },
    top = { tile = "FrozenRim", cap = "FrozenRimEnd" },
    hang = { tile = "FrozenIcicles" },
    corner = "FrozenFrost",
})
