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
--            and the bulbs' colors, in turn. effects (optional): one per color, on while all
--            lights have it, and [0] for all off: kind (Effects.lua: embers, aurora, stars,
--            blizzard, night), tex, big (every fourth bit), bits (the first ones), colors in
--            turn, add = true to glow
--   figure   a small character (128x128, feet at the bottom) standing on the top right
--            corner of Quick Buff and the welcome window. A texture name stands still. A
--            table of parts moves (Figure.lua) and needs all of them: body, scarf and pile
--            (what is left when it falls apart), 128x128 each; arm, head and hat =
--            { file, size, x, y } where x, y is the point it turns around, the middle of its
--            own texture, in pixels of the 128x128 picture; face = { awake, sleep, dizzy, scared },
--            same size as the head; star, zzz, ball and splat = a list, one is
--            picked for each throw (small ones, any size); gold = { ball, splat }, the rare one.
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
               colors = { { .95, .22, .20 }, { .25, .80, .36 }, { 1, .78, .25 }, { .36, .66, 1 } },   -- red, green, gold, blue
               effects = {
                   [0] = { kind = "night", tex = "WinterGlow", bits = { "NightDark", "NightMoon", "NightEyes" }, colors = { { 1, 1, 1 } } },
                   { kind = "embers", tex = "WinterGlow", add = true, colors = { { 1, .45, .12 }, { 1, .25, .10 }, { 1, .70, .25 } } },
                   { kind = "aurora", tex = "WinterAurora", add = true, colors = { { .20, 1, .50 }, { .15, .85, .75 }, { .45, 1, .35 } } },
                   { kind = "stars", tex = "SnowmanStar", colors = { { 1, 1, 1 }, { 1, .95, .75 } } },
                   { kind = "blizzard", tex = "WinterGlow", big = "WinterFlake", colors = { { 1, 1, 1 }, { .80, .92, 1 } } },
               } },
    figure = {
        body = "SnowmanBody", scarf = "SnowmanScarf", pile = "SnowmanPile",
        hat = { file = "SnowmanHat", size = 72, x = 65, y = 20 },
        face = { awake = "SnowmanFace", sleep = "SnowmanFaceSleep", dizzy = "SnowmanFaceDizzy", scared = "SnowmanFaceScared" },
        star = "SnowmanStar", zzz = "SnowmanZzz", ball = "SnowmanBall",
        splat = { "SnowmanSplat", "SnowmanSplat2", "SnowmanSplat3", "SnowmanSplat4", "SnowmanSplat5", "SnowmanSplat6" },
        gold = { ball = "SnowmanBallGold", splat = "SnowmanSplatGold" },
        arm = { file = "SnowmanArm", size = 68, x = 88, y = 74 },
        head = { file = "SnowmanHead", size = 56, x = 64, y = 50, r = 22, fall = { 46, 44 }, roll = 170, hatDrop = 30 },
    },
    falling = { small = "WinterGlow", big = "WinterFlake" },
})
