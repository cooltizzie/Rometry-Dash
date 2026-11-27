-- game.lua: gameplay. Object definitions, level loading, collision, camera, respawn and
-- the 240 TPS simulation step. Receives the shared table G from main.lua (after ui.lua ran).
local G = ...

local state, V = G.state, G.V
local gray, decodeColor, toLocalY, playerScreenX = G.gray, G.decodeColor, G.toLocalY, G.playerScreenX
local newState, hideParticles, burstParticles = G.newState, G.hideParticles, G.burstParticles

local DT, BLOCK, HALF, SPEED = G.DT, G.BLOCK, G.HALF, G.SPEED
local CUBE, SHIP, PAD_VELOCITY, ORB = G.CUBE, G.SHIP, G.PAD_VELOCITY, G.ORB
local SMALL_HITBOX, SMALL_HALF, SMALL_INSET, STEP_TOLERANCE = G.SMALL_HITBOX, G.SMALL_HALF, G.SMALL_INSET, G.STEP_TOLERANCE
local ZONE, CAMERA, VIEW_HEIGHT, GROUND_HEIGHT = G.ZONE, G.CAMERA, G.VIEW_HEIGHT, G.GROUND_HEIGHT
local RESPAWN_DELAY, LEVEL_END_PADDING = G.RESPAWN_DELAY, G.LEVEL_END_PADDING
local bgStart, groundStart, OBJECT_DATA, EMPTY, columns = G.bgStart, G.groundStart, G.OBJECT_DATA, G.EMPTY, G.columns

local makeRoot, buildCluster = G.makeRoot, G.buildCluster
local buildBlock, buildGridBlock, buildSpike, buildSmallSpike, buildThorns =
	G.buildBlock, G.buildGridBlock, G.buildSpike, G.buildSmallSpike, G.buildThorns
local buildPad, buildOrb, buildPortal, buildChain, buildPost =
	G.buildPad, G.buildOrb, G.buildPortal, G.buildChain, G.buildPost

--------------------------------------------------------------------------------
-- COLOUR FADING
--------------------------------------------------------------------------------
local function steadyFade(color)
	return { from = color, to = color, t0 = 0, duration = 0 }
end

local colorFade = { bg = steadyFade(bgStart), ground = steadyFade(groundStart) }

local function fadeValue(fade, time)
	if fade.duration <= 0 then
		return fade.to
	end
	return fade.from:Lerp(fade.to, math.clamp((time - fade.t0) / fade.duration, 0, 1))
end

local function startFade(target, color, duration)
	colorFade[target] = {
		from = fadeValue(colorFade[target], state.time),
		to = color,
		t0 = state.time,
		duration = duration,
	}
end

local function resetColors()
	colorFade.bg = steadyFade(bgStart)
	colorFade.ground = steadyFade(groundStart)
end

--------------------------------------------------------------------------------
-- OBJECT ACTIONS
--------------------------------------------------------------------------------
-- gravity flip only mirrors the physics; the zone stays where it is (free mode)
local function setFlip(value)
	if state.flip == value then
		return
	end
	state.flip = value
	state.velocity = -state.velocity -- world velocity is kept, local sign flips
end

local function useOrb(object)
	object.used = true
	state.orbReady = false
	state.clickBuffer = 0
	state.velocity = state.mode == "cube" and ORB.cubeVelocity or ORB.shipVelocity
	state.grounded = false
end

local TRIGGER_TARGETS = { "bg", "ground" }
local START_COLORS = { bg = bgStart, ground = groundStart }

--------------------------------------------------------------------------------
-- OBJECT DEFINITIONS
-- every object is the same kind of thing; what it does comes from its fields:
--   id             unique number used in the level data
--   w, h           hitbox size in cells (default 1)
--   vw, vh         visual size in pixels (default one cell)
--   z              draw order, build(z) creates the visual (none = invisible)
--   valign         "c" centres the hitbox in its cell instead of sitting on the bottom
--   solid          blocks the player (landing, bonking, side hits kill)
--   hazard         kills on overlap
--   onEnter(obj)   runs when the player first touches it
--   onStay(obj)    runs every tick the player overlaps it
--   params         names of the extra level values after id,x,y,rotation
--   defaults       values used when an extra is missing
--------------------------------------------------------------------------------
local OBJECTS = {}

local function define(id, name, spec)
	spec.name = name
	spec.w = spec.w or 1
	spec.h = spec.h or 1
	spec.z = spec.z or 2
	spec.vw = spec.vw or BLOCK
	spec.vh = spec.vh or BLOCK
	spec.valign = spec.valign or "b"
	spec.params = spec.params or {}
	spec.defaults = spec.defaults or {}
	spec.reactive = spec.onEnter ~= nil or spec.onStay ~= nil
	spec.hasHitbox = spec.solid == true or spec.hazard == true or spec.reactive
	OBJECTS[id] = spec
end

local function definePortal(id, name, color, dots, spec)
	spec.h = 3
	spec.z = 4
	spec.vh = 3 * BLOCK
	spec.build = function(z)
		return buildPortal(z, color, dots)
	end
	define(id, name, spec)
end

local function defineThornDeco(id, name, spec, w, h)
	define(id, name, {
		w = w, h = h, z = 1, vw = spec.width, vh = spec.height,
		build = function(z)
			local root = makeRoot(spec.width, spec.height, z)
			buildCluster(root, spec.height, spec.spikes, 0.55, gray(235))
			return { root = root }
		end,
	})
end

-- decoration shapes
local DECO_LARGE = {
	width = 165, height = 51,
	spikes = {
		{ 0, 14, 12 }, { 10, 16, 26 }, { 24, 12, 18 }, { 34, 18, 38 }, { 50, 14, 22 },
		{ 62, 20, 51 }, { 80, 14, 30 }, { 92, 18, 44 }, { 108, 14, 24 }, { 120, 18, 36 },
		{ 134, 14, 20 }, { 146, 19, 28 },
	},
}
local DECO_LARGE2 = {
	width = 150, height = 42,
	spikes = {
		{ 0, 16, 16 }, { 12, 14, 30 }, { 24, 18, 22 }, { 38, 16, 42 }, { 52, 14, 24 },
		{ 64, 18, 34 }, { 80, 14, 20 }, { 92, 20, 40 }, { 108, 14, 26 }, { 120, 16, 18 },
		{ 134, 16, 24 },
	},
}
local DECO_SMALL = {
	width = 51, height = 18,
	spikes = { { 0, 10, 8 }, { 8, 12, 15 }, { 18, 10, 10 }, { 26, 12, 18 }, { 36, 15, 9 } },
}
local DECO_SMALL2 = {
	width = 90, height = 27,
	spikes = {
		{ 0, 12, 10 }, { 8, 12, 20 }, { 18, 14, 14 }, { 30, 12, 27 }, { 40, 12, 16 },
		{ 52, 14, 22 }, { 64, 12, 12 }, { 76, 14, 18 },
	},
}

define(1, "spike", { w = 0.2, h = 0.4, z = 3, build = buildSpike, hazard = true })
define(2, "spike_small", { w = 0.2, h = 0.2, z = 3, build = buildSmallSpike, hazard = true })
define(3, "thorns", { w = 0.9, h = 0.3, z = 3, build = buildThorns, hazard = true })

define(4, "block", { solid = true, build = function(z) return buildBlock(z, BLOCK) end })
define(5, "slab", { solid = true, h = 0.5, vh = BLOCK / 2, build = function(z) return buildBlock(z, BLOCK / 2) end })
-- outline sides are given for rotation 0; rotating 90 turns top -> right -> bottom -> left
local GRID_BLOCKS = {
	{ id = 6, name = "grid_0", sides = {}, solid = false }, -- pattern only, no hitbox
	{ id = 7, name = "grid_1", sides = { top = true } },
	{ id = 8, name = "grid_2_corner", sides = { top = true, left = true } },
	{ id = 9, name = "grid_2_straight", sides = { top = true, bottom = true } },
	{ id = 10, name = "grid_3", sides = { top = true, left = true, bottom = true } },
	{ id = 11, name = "grid_4", sides = { top = true, left = true, bottom = true, right = true } },
}

for _, block in GRID_BLOCKS do
	define(block.id, block.name, {
		solid = block.solid ~= false,
		build = function(z)
			return buildGridBlock(z, block.sides)
		end,
	})
end

define(12, "pad_yellow", {
	w = 0.8, h = 0.3, z = 4, build = buildPad,
	onEnter = function()
		state.velocity = PAD_VELOCITY
		state.grounded = false
	end,
})

define(13, "orb_yellow", {
	w = 1.25, h = 1.25, z = 4, build = buildOrb, valign = "c",
	onStay = function(object)
		-- a click just before touching (or still held) fires it
		if not object.used and (state.orbReady or state.clickBuffer > 0) then
			useOrb(object)
		end
	end,
})

definePortal(14, "portal_gravity_up", Color3.fromRGB(255, 220, 40), false, {
	onEnter = function() setFlip(true) end,
})
definePortal(15, "portal_gravity_down", Color3.fromRGB(60, 200, 255), false, {
	onEnter = function() setFlip(false) end,
})
definePortal(16, "portal_ship", Color3.fromRGB(255, 70, 220), true, {
	params = { "zoneFloor" },
	onEnter = function(object)
		state.mode = "ship"
		state.zoneFloor = (object.props.zoneFloor or math.max(0, object.cellY - 2)) * BLOCK
		state.grounded = false
	end,
})
definePortal(17, "portal_cube", Color3.fromRGB(60, 255, 90), true, {
	onEnter = function() state.mode = "cube" end,
})

-- hairline hitbox, tall enough to be crossed at any height
define(20, "color_trigger", {
	w = 0.02, h = 100, z = 1,
	params = { "color", "opacity", "target", "duration" },
	defaults = { color = 255255255, opacity = 1, target = 1, duration = 0.5 },
	onEnter = function(object)
		local props = object.props
		local target = TRIGGER_TARGETS[props.target] or "bg"
		local color = START_COLORS[target]:Lerp(decodeColor(props.color), props.opacity)
		startFade(target, color, props.duration)
	end,
})

defineThornDeco(30, "deco_thorns_large", DECO_LARGE, 5.5, 1.7)
defineThornDeco(31, "deco_thorns_large2", DECO_LARGE2, 5, 1.4)
defineThornDeco(32, "deco_thorns_small", DECO_SMALL, 1.7, 0.6)
defineThornDeco(33, "deco_thorns_small2", DECO_SMALL2, 3, 0.9)
define(34, "deco_chain", { w = 0.55, h = 1.6, z = 1, vw = 16, vh = 48, build = buildChain })
define(35, "deco_post_tall", { w = 0.2, h = 1.7, z = 1, vw = 6, vh = 51, build = buildPost(51) })
define(36, "deco_post_short", { w = 0.2, h = 0.9, z = 1, vw = 6, vh = 27, build = buildPost(27) })

--------------------------------------------------------------------------------
-- LEVEL LOADING
--------------------------------------------------------------------------------
local reactiveObjects = {}

-- rotates a box by quarter turns (clockwise) around (px, py)
local function rotateBox(left, bottom, right, top, px, py, rotation)
	local quarter = math.round(rotation / 90) % 4
	if quarter == 0 then
		return left, bottom, right, top
	end

	local function rotate(x, y)
		local dx, dy = x - px, y - py
		if quarter == 1 then
			return px + dy, py - dx
		elseif quarter == 2 then
			return px - dx, py - dy
		end
		return px - dy, py + dx
	end

	local x1, y1 = rotate(left, bottom)
	local x2, y2 = rotate(right, top)
	return math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2)
end

local function placeObject(def, cellX, cellY, rotation, props)
	local left = (cellX + (1 - def.w) / 2) * BLOCK
	local bottom = cellY * BLOCK
	if def.valign == "c" then
		bottom = (cellY + (1 - def.h) / 2) * BLOCK
	end

	-- the visual pivots around its own centre, and the hitbox turns with it
	local pivotX = cellX * BLOCK + HALF
	local pivotY = cellY * BLOCK + def.vh / 2
	local boxLeft, boxBottom, boxRight, boxTop =
		rotateBox(left, bottom, left + def.w * BLOCK, bottom + def.h * BLOCK, pivotX, pivotY, rotation)

	local object = {
		def = def,
		cellX = cellX,
		cellY = cellY,
		rotation = rotation,
		props = props,
		left = boxLeft,
		right = boxRight,
		bottom = boxBottom,
		top = boxTop,
		touching = false,
		used = false,
	}

	local column = columns[cellX]
	if not column then
		column = {}
		columns[cellX] = column
	end
	column[#column + 1] = object

	if def.reactive then
		reactiveObjects[#reactiveObjects + 1] = object
	end
end

local function loadLevel()
	local lastCell = 0

	for record in string.gmatch(OBJECT_DATA, "[^;]+") do
		local values = {}
		for text in string.gmatch(record, "[^,%s]+") do
			values[#values + 1] = tonumber(text) or 0
		end
		if #values == 0 then
			continue
		end

		local def = OBJECTS[values[1]]
		if not def then
			warn("unknown object id: " .. tostring(values[1]))
			continue
		end

		local cellX, cellY, rotation = values[2] or 0, values[3] or 0, values[4] or 0
		local props = {}
		for index, key in def.params do
			props[key] = values[4 + index] or def.defaults[key]
		end

		placeObject(def, cellX, cellY, rotation, props)
		lastCell = math.max(lastCell, cellX)
	end

	V.levelEnd = (lastCell + LEVEL_END_PADDING) * BLOCK
end

--------------------------------------------------------------------------------
-- COLLISION (vertical logic runs in the "local" frame, see toLocalY)
--------------------------------------------------------------------------------
local nearbySolids = {} -- solids horizontally under the player, refreshed every tick

local function overlaps(left, right, bottom, top, object)
	return left < object.right and right > object.left and bottom < object.top and top > object.bottom
end

local function cellSpan(x, half)
	return math.floor((x - half) / BLOCK), math.floor((x + half) / BLOCK)
end

local function localBottom(object, flip)
	return flip and -object.top or object.bottom
end

local function localTop(object, flip)
	return flip and -object.bottom or object.top
end

local function gatherSolids()
	table.clear(nearbySolids)
	local x = state.scroll
	local firstCell, lastCell = cellSpan(x, HALF)

	for cell = firstCell, lastCell do
		for _, object in columns[cell] or EMPTY do
			if object.def.solid and object.left < x + HALF and object.right > x - HALF then
				nearbySolids[#nearbySolids + 1] = object
			end
		end
	end
end

-- lowest block underside the player's head crossed this tick
local function findBlockCeiling(previousYl, yl, flip)
	local best = nil
	for _, object in nearbySolids do
		local bottom = localBottom(object, flip)
		if previousYl + BLOCK <= bottom + 1e-6 and yl + BLOCK > bottom and (best == nil or bottom < best) then
			best = bottom
		end
	end
	return best
end

-- highest block top the player's feet landed on this tick
local function findBlockSupport(previousYl, yl, flip, best)
	for _, object in nearbySolids do
		local top = localTop(object, flip)
		if yl <= top and previousYl >= top - STEP_TOLERANCE and (best == nil or top > best) then
			best = top
		end
	end
	return best
end

-- hazards use the full hitbox, solids only kill through the small inner hitbox
local function isDead()
	local x, y = state.scroll, state.y
	local firstCell, lastCell = cellSpan(x, HALF)

	for cell = firstCell, lastCell do
		for _, object in columns[cell] or EMPTY do
			local def = object.def
			if def.hazard and overlaps(x - HALF, x + HALF, y, y + BLOCK, object) then
				return true
			end
			if def.solid then
				local bottom = y + SMALL_INSET
				if overlaps(x - SMALL_HALF, x + SMALL_HALF, bottom, bottom + SMALL_HITBOX, object) then
					return true
				end
			end
		end
	end

	return false
end

-- runs the onEnter / onStay hooks of every object the player overlaps
local function checkTouches()
	local x, y = state.scroll, state.y
	local firstCell, lastCell = cellSpan(x, HALF)

	for cell = firstCell - 1, lastCell + 1 do
		for _, object in columns[cell] or EMPTY do
			local def = object.def
			if not def.reactive then
				continue
			end

			if overlaps(x - HALF, x + HALF, y, y + BLOCK, object) then
				local first = not object.touching
				object.touching = true
				if first and def.onEnter then
					def.onEnter(object)
				end
				if def.onStay then
					def.onStay(object)
				end
			else
				object.touching = false
				object.used = false
			end
		end
	end
end

--------------------------------------------------------------------------------
-- CAMERA
--------------------------------------------------------------------------------
-- Ship: the 10-block zone is centred on screen. Cube (normal or flipped): eases toward
-- the surface while grounded, otherwise only moves if the cube would leave the safe band.
local function updateCamera()
	local cam = state.camY

	if state.mode == "ship" then
		local target = state.floorY + ZONE.height / 2 - (VIEW_HEIGHT / 2 - GROUND_HEIGHT)
		state.camY = cam + (target - cam) * (1 - math.exp(-CAMERA.rate * DT))
		return
	end

	local viewTop = VIEW_HEIGHT - GROUND_HEIGHT
	if state.grounded then
		local target
		if state.flip then
			target = math.max(0, state.y + BLOCK - (viewTop - CAMERA.groundFollow))
		else
			target = math.max(0, state.y - CAMERA.groundFollow)
		end
		cam += (target - cam) * (1 - math.exp(-CAMERA.rate * DT))
	end

	local minCam = state.y + BLOCK - (viewTop - CAMERA.topMargin)
	local maxCam = state.y - CAMERA.bottomMargin
	local band = math.max(0, math.clamp(cam, minCam, maxCam))
	state.camY = cam + (band - cam) * (1 - math.exp(-CAMERA.bandRate * DT))
end

--------------------------------------------------------------------------------
-- RESPAWN
--------------------------------------------------------------------------------
-- the state table is reset in place so every module's reference to it stays valid
local function resetState()
	table.clear(state)
	for key, value in newState() do
		state[key] = value
	end
	resetColors()
	hideParticles()

	for _, object in reactiveObjects do
		object.touching = false
		object.used = false
	end
end

local function beginRespawn(explode)
	state.crashed = true
	state.respawnTimer = RESPAWN_DELAY

	if explode then
		state.hidden = true
		burstParticles(playerScreenX(), VIEW_HEIGHT - GROUND_HEIGHT - BLOCK / 2 - state.y + state.camY)
	end
end

--------------------------------------------------------------------------------
-- SIMULATION STEP (240 TPS)
--------------------------------------------------------------------------------
local function updateRotation()
	if state.mode == "cube" then
		if state.grounded then
			-- snap to the nearest quarter turn
			local target = math.round(state.rotation / 90) * 90
			if math.abs(target - state.rotation) < 0.5 then
				state.rotation = target % 360
			else
				state.rotation += (target - state.rotation) * (1 - math.exp(-CUBE.landRotationRate * DT))
			end
		end
	else
		local worldVelocity = state.flip and -state.velocity or state.velocity
		local target = -math.deg(math.atan2(worldVelocity, SPEED))
		state.shipRotation += (target - state.shipRotation) * (1 - math.exp(-SHIP.rotationRate * DT))
	end
end

-- zone floor / ceiling ease toward their targets (free mode otherwise)
local function updateZone()
	local inShip = state.mode == "ship"
	local targetFloor = inShip and state.zoneFloor or 0
	local targetCeil = inShip and (state.zoneFloor + ZONE.height) or (targetFloor + ZONE.height * 3)
	local maxStep = ZONE.speed * DT
	state.floorY += math.clamp(targetFloor - state.floorY, -maxStep, maxStep)
	state.ceilY += math.clamp(targetCeil - state.ceilY, -maxStep, maxStep)
end

-- a fresh click is remembered for a few ticks and stays "ready" while held
local function updateClicks(pressed)
	if pressed then
		state.clickBuffer = ORB.bufferTicks
		state.orbReady = true
	else
		state.clickBuffer = math.max(0, state.clickBuffer - 1)
		if not V.held then
			state.orbReady = false
		end
	end
end

local function stepCube(v, yl, flip, pressed)
	local skipGravity = false

	if state.grounded and V.held then
		v = CUBE.jumpVelocity
		state.grounded = false
		-- the jump uses up the click, so holding to re-jump does not fire orbs
		state.orbReady = false
		state.clickBuffer = 0
		-- a fresh click applies gravity on the same tick, a held / buffered re-jump does not
		skipGravity = not pressed
	end

	if not state.grounded then
		if not skipGravity then
			v = math.max(v - CUBE.gravity * DT, -CUBE.maxFallSpeed)
		end
		yl += v * DT
		state.rotation += CUBE.spinSpeed * DT * (flip and -1 or 1)
	end

	return v, yl
end

local function stepShip(v, yl)
	local acceleration = V.held and SHIP.accelUp or -SHIP.accelDown
	if (V.held and v < 0) or (not V.held and v > 0) then
		acceleration *= SHIP.turnBoost
	end

	v = math.clamp(v + acceleration * DT, -SHIP.maxDown, SHIP.maxUp)
	return v, yl + v * DT
end

local function step()
	state.prevY = state.y
	state.prevScroll = state.scroll
	state.prevCamY = state.camY

	local pressed = V.pressQueued
	V.pressQueued = false

	if state.crashed then
		state.respawnTimer -= DT
		if state.respawnTimer <= 0 then
			resetState()
		end
		return
	end

	state.time += DT
	state.scroll += SPEED * DT
	updateZone()
	updateClicks(pressed)
	gatherSolids()

	local flip = state.flip
	local floorL = flip and -state.ceilY or state.floorY
	local ceilL = flip and -state.floorY or state.ceilY
	local previousYl = toLocalY(state.y, flip)
	local yl = previousYl
	local v = state.velocity
	local bonked = false

	if state.mode == "cube" then
		v, yl = stepCube(v, yl, flip, pressed)
	else
		v, yl = stepShip(v, yl)
	end

	-- zone floor / ceiling lines
	if yl < floorL then
		yl = floorL
		v = math.max(v, 0)
	end
	if yl + BLOCK > ceilL then
		yl = ceilL - BLOCK
		v = math.min(v, 0)
	end

	-- head hits the underside of a block: fatal for the cube, the ship slides along it
	if yl > previousYl then
		local ceiling = findBlockCeiling(previousYl, yl, flip)
		if ceiling then
			yl = ceiling - BLOCK
			v = 0
			bonked = state.mode == "cube"
		end
	end

	-- land on the floor line or a block top
	local surface = nil
	if v <= 0 then
		if yl <= floorL + 1e-6 then
			surface = floorL
		end
		surface = findBlockSupport(previousYl, yl, flip, surface)
	end

	if surface then
		yl = surface
		v = 0
		state.grounded = state.mode == "cube"
	else
		state.grounded = false
	end

	state.y = flip and -(yl + BLOCK) or yl
	state.velocity = v

	checkTouches()
	updateRotation()
	updateCamera()

	if state.scroll >= V.levelEnd then
		state.scroll = V.levelEnd
		beginRespawn(false)
	elseif not V.noclip and (bonked or isDead()) then
		beginRespawn(true)
	end
end

--------------------------------------------------------------------------------
-- EXPORTS
--------------------------------------------------------------------------------
G.OBJECTS = OBJECTS
G.colorFade = colorFade -- read by ui.lua's applyColors
G.fadeValue = fadeValue
G.loadLevel = loadLevel
G.resetState = resetState
G.step = step
