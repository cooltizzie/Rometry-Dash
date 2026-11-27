--------------------------------------------------------------------------------
-- LEVEL DATA
-- colors{background,ground}: the level's start colours, 9-digit RGB numbers (e.g. 255255255)
-- objects{...}: one object per record, records separated by ";" (whitespace is ignored):
--   id,x,y,rotation[,extra values]
-- x / y are cells (y 0 = ground, 1 cell = 30 units); rotation is degrees clockwise
-- (hitboxes snap to quarter turns, so 180 = upside down). Extra values depend on the id.
--
--    1 spike        2 spike_small     3 thorns
--    4 block        5 slab
--    grid blocks (outline sides shown at rotation 0, rotate 90 to turn them clockwise):
--      6 no outline (pattern only, no hitbox)   7 top   8 top+left   9 top+bottom
--      10 top+left+bottom   11 all four
--   12 pad_yellow  13 orb_yellow
--   14 portal_gravity_up   15 portal_gravity_down   17 portal_cube
--   16 portal_ship [zoneFloor]: optional ship zone floor in cells (default: 2 below the portal)
--   20 color_trigger: color,opacity,target[,duration]
--        color    = RGB as one 9-digit number, e.g. 255255255
--        opacity  = 0-1, how far the colour replaces the level's start colour (see colors{})
--        target   = 1 background, 2 ground
--        duration = fade time in seconds (default 0.5)
--   30-36 deco: thorns_large thorns_large2 thorns_small thorns_small2 chain post_tall post_short
--------------------------------------------------------------------------------
return [[
colors{030100210,110150190}
objects{
8,20,1,0;7,21,1,0;7,22,1,0;7,23,1,0;7,24,1,0;7,25,1,0;7,26,1,0;7,27,1,0;7,28,1,0;7,29,1,0;7,30,1,0;8,31,1,90;
7,20,0,270;6,21,0,0;6,22,0,0;6,23,0,0;6,24,0,0;6,25,0,0;6,26,0,0;6,27,0,0;6,28,0,0;6,29,0,0;6,30,0,0;7,31,0,90
}
]]
