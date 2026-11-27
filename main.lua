-- main.lua: entry point. Set getgenv().GD_BASE to the raw GitHub folder URL (ending in "/"),
-- then loadstring(game:HttpGet(GD_BASE .. "main.lua"))().
-- Loads level.lua, ui.lua and game.lua from the same folder and wires them together
-- through the shared table G.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

--------------------------------------------------------------------------------
-- LOADER
--------------------------------------------------------------------------------
local env = getgenv and getgenv() or _G
local BASE = env.GD_BASE
assert(type(BASE) == "string" and BASE ~= "", "set getgenv().GD_BASE to the raw GitHub folder URL before loading main.lua")
if string.sub(BASE, -1) ~= "/" then
	BASE ..= "/"
end

local function fetch(name, ...)
	local source = game:HttpGet(BASE .. name)
	local chunk, err = loadstring(source)
	assert(chunk, name .. " failed to compile: " .. tostring(err))
	return chunk(...)
end

local LEVEL_DATA = fetch("level.lua")

--------------------------------------------------------------------------------
-- CONFIG
--------------------------------------------------------------------------------
local CONFIG = {
	color1 = Color3.fromRGB(120, 246, 80), -- cube body / ship hull
	color2 = Color3.fromRGB(110, 226, 255), -- cube inner / ship cockpit
}

local IMAGES = {} -- optional: IMAGES.block = "rbxassetid://..." (any object name works)

--------------------------------------------------------------------------------
-- CONSTANTS
--------------------------------------------------------------------------------
-- physics (values from the GD docs; 1 "vel" = 60 units/sec, 1 block = 30 units)
local TPS = 240
local DT = 1 / TPS
local MAX_FRAME_TIME = 0.25
local VEL = 60
local BLOCK = 30
local HALF = BLOCK / 2
local SPEED = 311.58
local RESPAWN_DELAY = 0.5
local LEVEL_END_PADDING = 12

local CUBE = {
	jumpVelocity = 11.180032 * VEL,
	gravity = 0.958199 * 0.9 * VEL * VEL,
	maxFallSpeed = 15 * VEL,
	spinSpeed = 415.3849,
	landRotationRate = 25,
}

-- tuned lighter than the docs values
local SHIP = {
	accelUp = 0.958199 * 0.62 * VEL * VEL,
	turnBoost = 1.6, -- extra acceleration when the input fights the current velocity
	maxUp = 7 * VEL,
	maxDown = 6 * VEL,
	rotationRate = 12,
	width = 42,
	height = 26,
}
SHIP.accelDown = 0.85 * SHIP.accelUp

local PAD_VELOCITY = 16 * VEL
local ORB = {
	cubeVelocity = 11.180032 * VEL,
	shipVelocity = 8 * VEL,
	bufferTicks = 14, -- a click this recent (or still held) fires the next orb touched
}

-- red (main) hitbox = BLOCK, blue (inner) hitbox = 9
local SMALL_HITBOX = 9
local SMALL_HALF = SMALL_HITBOX / 2
local SMALL_INSET = (BLOCK - SMALL_HITBOX) / 2
local STEP_TOLERANCE = SMALL_INSET

-- ship zone: floor and ceiling are 10 blocks apart; in free mode the ceiling is 3 zones up
local ZONE = { height = 10 * BLOCK, speed = 900 }

local CAMERA = {
	groundFollow = 3 * BLOCK,
	topMargin = 40,
	bottomMargin = 30,
	rate = 7,
	bandRate = 25,
	bgYParallax = 0.1,
}

-- look
local VIEW_HEIGHT = 320
local PLAYER_OFFSET = 2 * BLOCK
local GROUND_HEIGHT = 3 * BLOCK
local BG_PARALLAX = 0.25
local WINDOW = { topBar = 28, handle = 18, startWidth = 480, minWidth = 320 }
local PROGRESS = { height = 14, textWidth = 72, fill = Color3.fromRGB(0, 255, 0) }
local PARTICLES = { count = 14, lifetime = 0.5 }

local WHITE = Color3.fromRGB(255, 255, 255)
local BLACK = Color3.fromRGB(0, 0, 0)
local TOP_BAR_COLOR = Color3.fromRGB(25, 25, 35)
local TOGGLE_COLORS = { off = Color3.fromRGB(60, 60, 75), on = Color3.fromRGB(60, 170, 90) }

local HITBOX_COLORS = {
	hazard = Color3.fromRGB(255, 60, 60),
	solid = Color3.fromRGB(70, 140, 255),
	gameplay = Color3.fromRGB(255, 220, 60),
	player = Color3.fromRGB(255, 225, 60),
	playerSmall = Color3.fromRGB(80, 255, 120),
}

local BG_SPRITE = {
	period = 2231,
	height = 1533,
	shadow = 6,
	shadowTransparency = 0.7,
	tileShade = 0.84,
	rects = {
		{ 5, -100, 438, 120 },
		{ 0, 167, 430, 592 },
		{ 488, -100, 1090, 582 },
		{ 1143, -100, 1928, 282 },
		{ 1985, -100, 2175, 25 },
		{ 1976, 62, 2175, 673 },
		{ 1141, 322, 1720, 902 },
		{ 1770, 328, 1932, 489 },
		{ 1770, 522, 1932, 684 },
		{ 0, 630, 258, 886 },
		{ 333, 630, 591, 886 },
		{ 653, 626, 1088, 1060 },
		{ 1775, 717, 2175, 1700 },
		{ 0, 930, 607, 1700 },
		{ 1139, 945, 1719, 1700 },
		{ 653, 1098, 1088, 1700 },
	},
	fade = { { 0, 0.35 }, { 0.73, 1 }, { 1, 1 } },
}

local GROUND_SPRITE = {
	pitch = 583,
	height = 415,
	tileX = 26,
	tileY = 27,
	tileWidth = 531,
	shadow = 8,
	shadowTransparency = 0.6,
	tileShade = 0.76,
	tileBottom = Color3.fromRGB(150, 150, 150),
	vignette = { { 0, 0.3 }, { 0.2, 0.8 }, { 0.35, 1 }, { 0.65, 1 }, { 0.8, 0.8 }, { 1, 0.3 } },
	line = { { 0, 1 }, { 0.1, 0.5 }, { 0.3, 0 }, { 0.7, 0 }, { 0.9, 0.5 }, { 1, 1 } },
	glow = { { 0, 1 }, { 0.1, 0.85 }, { 0.5, 0.45 }, { 0.9, 0.85 }, { 1, 1 } },
	glowColor = Color3.fromRGB(120, 215, 255),
	lineWidth = 2,
	glowWidth = 5,
}

-- edges as fractions of the cube, drawn back to front; layers with `inner` are hollow
-- frames, the rest are filled. The space between the two black squares is left empty.
local CUBE_LAYERS = {
	{ color = WHITE, outer = 0, inner = 0.04 }, -- outline
	{ color = CONFIG.color1, outer = 0.04, inner = 0.25 }, -- body
	{ color = BLACK, outer = 0.25, inner = 0.286 }, -- outer square
	{ color = BLACK, outer = 0.361 }, -- inner square
	{ color = CONFIG.color2, outer = 0.392 }, -- centre
}

local TRIANGLE_CUT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 1),
	NumberSequenceKeypoint.new(0.501, 0),
	NumberSequenceKeypoint.new(1, 0),
})

--------------------------------------------------------------------------------
-- STATE
-- `state` is one table that is reset in place (never replaced), so every module can
-- keep a reference to it. Everything else that changes at runtime lives in V.
--------------------------------------------------------------------------------
local function newState()
	return {
		y = 0, -- world y of the bottom of the player
		prevY = 0,
		prevScroll = 0,
		camY = 0,
		prevCamY = 0,
		velocity = 0, -- LOCAL frame: positive = away from the floor (gravity side)
		rotation = 0,
		shipRotation = 0,
		scroll = 0,
		grounded = true,
		mode = "cube",
		flip = false,
		zoneFloor = 0,
		floorY = 0,
		ceilY = ZONE.height * 3,
		clickBuffer = 0,
		orbReady = false, -- true from a fresh click until it is used up (or released)
		time = 0,
		crashed = false,
		hidden = false,
		respawnTimer = 0,
	}
end

local state = newState()

local V = {
	held = false,
	pressQueued = false,
	noclip = false,
	showHitboxes = false,
	fullscreen = false,
	paused = false,
	activeDrag = nil,
	accumulator = 0,
	aspect = 16 / 9,
	windowWidth = WINDOW.startWidth,
	viewWidth = 0,
	bgPeriod = 1,
	groundPitch = 1,
	levelEnd = 0,
	visibleFirst = nil,
	visibleLast = nil,
	particleTime = nil,
	lastProgressText = "",
	currentBg = nil,
	currentGround = nil,
}

--------------------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------------------
local function create(className, properties, parent)
	local instance = Instance.new(className)
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

-- borderless frame, transparent unless a colour is given
local function frame(properties, parent)
	properties.BorderSizePixel = 0
	if properties.BackgroundColor3 == nil and properties.BackgroundTransparency == nil then
		properties.BackgroundTransparency = 1
	end
	return create("Frame", properties, parent)
end

local function shade(color, factor)
	return Color3.new(color.R * factor, color.G * factor, color.B * factor)
end

local function gray(value)
	return Color3.fromRGB(value, value, value)
end

local function sequence(points)
	local keypoints = {}
	for index, point in points do
		keypoints[index] = NumberSequenceKeypoint.new(point[1], point[2])
	end
	return NumberSequence.new(keypoints)
end

local function createPool(factory)
	local pool = { items = {}, count = 0 }

	function pool:resize(count)
		local items = self.items
		for index = #items + 1, count do
			items[index] = factory()
		end
		for index = count + 1, self.count do
			items[index].root.Visible = false
		end
		for index = self.count + 1, count do
			items[index].root.Visible = true
		end
		self.count = count
	end

	return pool
end

local function isPointerPress(input)
	local inputType = input.UserInputType
	return inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch
end

local function isPointerMove(input)
	local inputType = input.UserInputType
	return inputType == Enum.UserInputType.MouseMovement or inputType == Enum.UserInputType.Touch
end

local function pointerPosition(input)
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function playerScreenX()
	return V.viewWidth / 2 - PLAYER_OFFSET
end

-- when gravity is flipped the world is mirrored so one physics path serves both directions
local function toLocalY(worldY, flip)
	if flip then
		return -(worldY + BLOCK)
	end
	return worldY
end

-- 9-digit packed colour: 255255255 -> (255, 255, 255)
local function decodeColor(packed)
	return Color3.fromRGB(packed // 1000000, packed // 1000 % 1000, packed % 1000)
end

local OBJECT_DATA = string.match(LEVEL_DATA, "objects%s*{(.-)}") or ""
local bgStart, groundStart = Color3.fromRGB(0, 0, 0), Color3.fromRGB(0, 0, 0)
do
	local background, ground = string.match(LEVEL_DATA, "colors%s*{%s*(%d+)%s*,%s*(%d+)%s*}")
	if background then
		bgStart, groundStart = decodeColor(tonumber(background)), decodeColor(tonumber(ground))
	else
		warn("level data has no colors{background,ground} section")
	end
end
V.currentBg = bgStart
V.currentGround = groundStart

--------------------------------------------------------------------------------
-- SHARED TABLE + MODULES
--------------------------------------------------------------------------------
local G = {
	V = V,
	state = state,
	newState = newState,

	-- helpers
	create = create,
	frame = frame,
	shade = shade,
	gray = gray,
	sequence = sequence,
	createPool = createPool,
	isPointerPress = isPointerPress,
	playerScreenX = playerScreenX,
	toLocalY = toLocalY,
	decodeColor = decodeColor,

	-- level
	OBJECT_DATA = OBJECT_DATA,
	bgStart = bgStart,
	groundStart = groundStart,
	EMPTY = table.freeze({}),
	columns = {}, -- cellX -> list of objects (filled by game.lua, read by ui.lua)

	-- config + constants
	CONFIG = CONFIG,
	IMAGES = IMAGES,
	DT = DT,
	BLOCK = BLOCK,
	HALF = HALF,
	SPEED = SPEED,
	RESPAWN_DELAY = RESPAWN_DELAY,
	LEVEL_END_PADDING = LEVEL_END_PADDING,
	CUBE = CUBE,
	SHIP = SHIP,
	PAD_VELOCITY = PAD_VELOCITY,
	ORB = ORB,
	SMALL_HITBOX = SMALL_HITBOX,
	SMALL_HALF = SMALL_HALF,
	SMALL_INSET = SMALL_INSET,
	STEP_TOLERANCE = STEP_TOLERANCE,
	ZONE = ZONE,
	CAMERA = CAMERA,
	VIEW_HEIGHT = VIEW_HEIGHT,
	GROUND_HEIGHT = GROUND_HEIGHT,
	BG_PARALLAX = BG_PARALLAX,
	WINDOW = WINDOW,
	PROGRESS = PROGRESS,
	PARTICLES = PARTICLES,
	WHITE = WHITE,
	BLACK = BLACK,
	TOP_BAR_COLOR = TOP_BAR_COLOR,
	TOGGLE_COLORS = TOGGLE_COLORS,
	HITBOX_COLORS = HITBOX_COLORS,
	BG_SPRITE = BG_SPRITE,
	GROUND_SPRITE = GROUND_SPRITE,
	CUBE_LAYERS = CUBE_LAYERS,
	TRIANGLE_CUT = TRIANGLE_CUT,
}

fetch("ui.lua", G) -- builds the GUI, adds G.gui, G.render, G.layout, the object builders ...
fetch("game.lua", G) -- adds G.step, G.resetState, G.loadLevel, the object table ...

local gui, window, viewport, topBar, clickArea = G.gui, G.window, G.viewport, G.topBar, G.clickArea
local pauseButton, pauseMenu = G.pauseButton, G.pauseMenu
local resumeButton, restartButton, resizeHandle = G.resumeButton, G.restartButton, G.resizeHandle
local createToggle, setHitboxes = G.createToggle, G.setHitboxes
local setWindowWidth, moveWindow, onScreenChanged, layout = G.setWindowWidth, G.moveWindow, G.onScreenChanged, G.layout
local render, step, resetState, loadLevel = G.render, G.step, G.resetState, G.loadLevel

--------------------------------------------------------------------------------
-- INPUT AND WINDOW DRAGGING
--------------------------------------------------------------------------------
local function beginDrag(input, onMove)
	V.activeDrag = { origin = pointerPosition(input), onMove = onMove }
end

local function isJumpKey(input)
	local key = input.KeyCode
	return key == Enum.KeyCode.Space or key == Enum.KeyCode.Up or key == Enum.KeyCode.W
end

local function setPaused(value)
	V.paused = value
	V.held = false
	V.pressQueued = false
	pauseMenu.Visible = value
	pauseButton.Visible = not value
end

local function press()
	if V.paused then
		return
	end
	V.held = true
	V.pressQueued = true
end

pauseButton.Activated:Connect(function()
	setPaused(true)
end)

resumeButton.Activated:Connect(function()
	setPaused(false)
end)

restartButton.Activated:Connect(function()
	resetState()
	setPaused(false)
end)

createToggle("Hitboxes", 1, setHitboxes)
createToggle("Noclip", 2, function(enabled)
	V.noclip = enabled
end)

-- fullscreen: the window covers the screen (above other UI, Roblox's own panels hidden),
-- the top bar stays so it can be left again
local HIDDEN_CORE_GUIS = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.Chat,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.EmotesMenu,
}
local savedCoreGui = {}
local windowedPosition = Vector2.new(100, 100)
local fullscreenButton

local function setCoreGuiHidden(hidden)
	for _, coreType in HIDDEN_CORE_GUIS do
		if hidden then
			savedCoreGui[coreType] = StarterGui:GetCoreGuiEnabled(coreType)
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, false)
		elseif savedCoreGui[coreType] ~= nil then
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, savedCoreGui[coreType])
			savedCoreGui[coreType] = nil
		end
	end
end

local function setFullscreen(value)
	V.fullscreen = value
	resizeHandle.Visible = not value
	gui.DisplayOrder = value and 1000 or 0
	fullscreenButton.Text = value and "Exit" or "Fullscreen"
	setCoreGuiHidden(value)

	if value then
		windowedPosition = window.AbsolutePosition
		window.Position = UDim2.fromOffset(0, 0)
		window.Size = UDim2.fromScale(1, 1)
	else
		setWindowWidth(V.windowWidth)
		moveWindow(windowedPosition.X, windowedPosition.Y)
	end
end

fullscreenButton = createToggle("Fullscreen", 3, setFullscreen)

topBar.InputBegan:Connect(function(input)
	if V.fullscreen or not isPointerPress(input) then
		return
	end

	local start = window.AbsolutePosition
	beginDrag(input, function(delta)
		moveWindow(start.X + delta.X, start.Y + delta.Y)
	end)
end)

resizeHandle.InputBegan:Connect(function(input)
	if not isPointerPress(input) then
		return
	end

	local startWidth = V.windowWidth
	local direction = Vector2.new(1, 1 / V.aspect)
	beginDrag(input, function(delta)
		setWindowWidth(startWidth + delta:Dot(direction) / direction:Dot(direction))
	end)
end)

clickArea.InputBegan:Connect(function(input)
	if isPointerPress(input) then
		press()
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and isJumpKey(input) then
		press()
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if V.activeDrag and isPointerMove(input) then
		V.activeDrag.onMove(pointerPosition(input) - V.activeDrag.origin)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if isPointerPress(input) then
		V.activeDrag = nil
		V.held = false
	elseif isJumpKey(input) then
		V.held = false
	end
end)

--------------------------------------------------------------------------------
-- START
--------------------------------------------------------------------------------
loadLevel()
setWindowWidth(WINDOW.startWidth)
moveWindow(100, 100)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(onScreenChanged)
viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
layout()

RunService.PreRender:Connect(function(deltaTime)
	if not V.paused then
		V.accumulator = math.min(V.accumulator + deltaTime, MAX_FRAME_TIME)

		while V.accumulator >= DT do
			V.accumulator -= DT
			step()
		end
	end

	render(V.paused and 0 or deltaTime)
end)
