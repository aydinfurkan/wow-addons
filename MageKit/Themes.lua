-- MageKit themes: the list. To add one, copy a Register block and put its
-- textures in Media/. It then shows up in the theme picker and as
-- /magekit theme <key>. Leave out any part the theme doesn't need.
--
--   key      saved name and slash command word, lowercase, not "default"
--   name     what the picker shows
--   logo     the logo (128x128)
--   colors   any of Glass.colors (Glass.lua): normal, hover, set, combat = { top, bottom };
--            under, outlineSet, shadow, sheen (light along the top) = one color
--   top      strip along the top edge: tile (256x64, repeats sideways, 48 x 12 units) and
--            cap (64x64, the left end, mirrored for the right). The box's edge runs
--            6 units (32 pixels) from the texture's top
--   lights   wire (128x64, one swag, repeats), bulb (64x64, white), glow (64x64, white)
--            and the bulbs' colors, in turn
--   figure   a small character (128x128, feet at the bottom) standing on the top right
--            corner of Quick Buff and the welcome window. A texture name stands still. In
--            parts it waves on hover and rolls its head on click: body, scarf and hat
--            (128x128 each), arm and head = { file, size, x, y } where x, y is the point it
--            turns around, the middle of its own texture, in pixels of the 128x128 picture.
--            head also has r (its radius), fall (how far left and down to the snow), roll
--            (how far left it rolls) and hatDrop (how far the hat falls)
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
    figure = {
        body = "SnowmanBody", scarf = "SnowmanScarf", hat = "SnowmanHat",
        arm = { file = "SnowmanArm", size = 68, x = 88, y = 74 },
        head = { file = "SnowmanHead", size = 56, x = 64, y = 50, r = 22, fall = { 46, 44 }, roll = 170, hatDrop = 30 },
    },
    falling = { small = "WinterGlow", big = "WinterFlake" },
})
