-- ui.lua: everything that draws. Receives the shared table G from main.lua and adds
-- the GUI pieces, object visual builders, layout and render function to it.
local G = ...

local Players = game:GetService("Players")

local state, V = G.state, G.V
local create, frame, shade, gray, sequence, createPool = G.create, G.frame, G.shade, G.gray, G.sequence, G.createPool
local isPointerPress, playerScreenX = G.isPointerPress, G.playerScreenX

local DT, BLOCK, HALF, SHIP, CAMERA = G.DT, G.BLOCK, G.HALF, G.SHIP, G.CAMERA
local SMALL_HITBOX = G.SMALL_HITBOX
local VIEW_HEIGHT, GROUND_HEIGHT, BG_PARALLAX = G.VIEW_HEIGHT, G.GROUND_HEIGHT, G.BG_PARALLAX
local WINDOW, PROGRESS, PARTICLES = G.WINDOW, G.PROGRESS, G.PARTICLES
local WHITE, BLACK, TOP_BAR_COLOR, TOGGLE_COLORS, HITBOX_COLORS =
	G.WHITE, G.BLACK, G.TOP_BAR_COLOR, G.TOGGLE_COLORS, G.HITBOX_COLORS
local BG_SPRITE, GROUND_SPRITE, CUBE_LAYERS, TRIANGLE_CUT = G.BG_SPRITE, G.GROUND_SPRITE, G.CUBE_LAYERS, G.TRIANGLE_CUT
local CONFIG, IMAGES = G.CONFIG, G.IMAGES
local bgStart, groundStart, EMPTY, columns = G.bgStart, G.groundStart, G.EMPTY, G.columns

--------------------------------------------------------------------------------
-- GUI: WINDOW AND STAGE
--------------------------------------------------------------------------------
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("GeometryDashFrame")
if oldGui then
	oldGui:Destroy() -- running the loader twice replaces the old window
end

local gui = create("ScreenGui", {
	Name = "GeometryDashFrame",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local function screenSize()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		size = workspace.CurrentCamera.ViewportSize
	end
	return size
end

do
	local screen = screenSize()
	V.aspect = screen.X / screen.Y
end

local window = frame({
	Name = "Window",
	Position = UDim2.fromOffset(100, 100),
	Size = UDim2.fromOffset(WINDOW.startWidth, WINDOW.topBar + WINDOW.startWidth / V.aspect),
	BackgroundColor3 = TOP_BAR_COLOR,
	Active = true,
}, gui)

local topBar = create("TextButton", {
	Name = "TopBar",
	Size = UDim2.new(1, 0, 0, WINDOW.topBar),
	BackgroundColor3 = TOP_BAR_COLOR,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Geometry Dash",
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	ZIndex = 1,
}, window)
create("UIPadding", { PaddingLeft = UDim.new(0, 10) }, topBar)

local viewport = frame({
	Name = "Viewport",
	Position = UDim2.fromOffset(0, WINDOW.topBar),
	Size = UDim2.new(1, 0, 1, -WINDOW.topBar),
	BackgroundColor3 = bgStart,
	ClipsDescendants = true,
	ZIndex = 1,
}, window)

-- stage layers: bg(1) fade(2) ground/ceiling(3) objects(4) player(5) hitboxes(6)
local stage = frame({
	Name = "Stage",
	Size = UDim2.fromOffset(VIEW_HEIGHT * V.aspect, VIEW_HEIGHT),
	ClipsDescendants = true,
	ZIndex = 1,
}, viewport)

local stageScale = create("UIScale", {}, stage)

local bgLayer = frame({ Name = "BackgroundLayer", Size = UDim2.fromScale(1, 1), ZIndex = 1 }, stage)

local bgFade = frame({
	Name = "BackgroundFade",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = BLACK,
	ZIndex = 2,
}, stage)
create("UIGradient", { Rotation = 90, Transparency = sequence(BG_SPRITE.fade) }, bgFade)

-- ground and ceiling share one builder (the ceiling is the ground rotated 180)
local function createBand(name, rotation)
	local root = frame({
		Name = name,
		Size = UDim2.new(1, 0, 0, GROUND_HEIGHT),
		BackgroundColor3 = groundStart,
		Rotation = rotation,
		ZIndex = 3,
	}, stage)

	local layer = frame({ Name = "Layer", Size = UDim2.fromScale(1, 1), ZIndex = 1 }, root)

	local vignette = frame({
		Name = "Vignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		ZIndex = 2,
	}, root)
	create("UIGradient", { Transparency = sequence(GROUND_SPRITE.vignette) }, vignette)

	local glow = frame({
		Name = "Glow",
		Position = UDim2.fromOffset(0, -GROUND_SPRITE.glowWidth / 2),
		Size = UDim2.new(1, 0, 0, GROUND_SPRITE.glowWidth),
		BackgroundColor3 = GROUND_SPRITE.glowColor,
		ZIndex = 3,
	}, root)
	create("UIGradient", { Transparency = sequence(GROUND_SPRITE.glow) }, glow)

	local line = frame({
		Name = "Line",
		Position = UDim2.fromOffset(0, -GROUND_SPRITE.lineWidth / 2),
		Size = UDim2.new(1, 0, 0, GROUND_SPRITE.lineWidth),
		BackgroundColor3 = WHITE,
		ZIndex = 4,
	}, root)
	create("UIGradient", { Transparency = sequence(GROUND_SPRITE.line) }, line)

	local band = { frame = root, layer = layer, layerWidth = 1 }
	band.tiles = createPool(function()
		local tile = frame({ BackgroundColor3 = shade(V.currentGround, GROUND_SPRITE.tileShade) }, layer)
		create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(WHITE, GROUND_SPRITE.tileBottom),
		}, tile)

		local right = frame({
			BackgroundColor3 = BLACK,
			BackgroundTransparency = GROUND_SPRITE.shadowTransparency,
		}, tile)

		return { root = tile, right = right }
	end)

	return band
end

local groundBand = createBand("Ground", 0)
local ceilingBand = createBand("Ceiling", 180)

local objectLayer = frame({ Name = "ObjectLayer", Size = UDim2.fromOffset(0, 0), ZIndex = 4 }, stage)

local bgTiles = createPool(function()
	local shadowProperties = {
		BackgroundColor3 = BLACK,
		BackgroundTransparency = BG_SPRITE.shadowTransparency,
	}
	local root = frame({ BackgroundColor3 = shade(V.currentBg, BG_SPRITE.tileShade) }, bgLayer)
	return {
		root = root,
		right = frame(table.clone(shadowProperties), root),
		bottom = frame(table.clone(shadowProperties), root),
	}
end)

--------------------------------------------------------------------------------
-- GUI: SHAPES AND PLAYER
--------------------------------------------------------------------------------
-- corner = where the right angle sits: "BR" "BL" "TL" "TR"
local TRI_ANGLE = {
	BR = function(a) return a end,
	BL = function(a) return 180 - a end,
	TL = function(a) return 180 + a end,
	TR = function(a) return -a end,
}
local MIRRORED_CORNER = { BR = "TR", TR = "BR", BL = "TL", TL = "BL" }

local function addRect(parent, x, y, w, h, color, z, transparency)
	return frame({
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency or 0,
		ZIndex = z or 1,
	}, parent)
end

local function addTriangle(parent, corner, x, y, w, h, color, z, transparency)
	local triangle = addRect(parent, x, y, w, h, color, z, transparency)
	create("UIGradient", {
		Rotation = TRI_ANGLE[corner](math.deg(math.atan2(w, h))),
		Transparency = TRIANGLE_CUT,
	}, triangle)
	return triangle
end

-- hollow rectangle from four overlapping edge strips
local function addBorder(parent, x, y, w, h, thickness, color, z)
	addRect(parent, x, y, w, thickness, color, z)
	addRect(parent, x, y + h - thickness, w, thickness, color, z)
	addRect(parent, x, y, thickness, h, color, z)
	addRect(parent, x + w - thickness, y, thickness, h, color, z)
end

local player = frame({
	Name = "Cube",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(BLOCK, BLOCK),
	ZIndex = 5,
}, stage)

-- every layer is centred on the cube by anchor, so rounding can't push anything off-centre.
-- hollow layers are a transparent frame with an inside UIStroke instead of 4 overlapping strips
for index, layer in CUBE_LAYERS do
	-- a UIStroke is drawn OUTSIDE its frame, so a hollow layer's frame is sized to the ring's
	-- inner edge and the stroke grows outward to the ring's outer edge (mitered = square corners)
	local edge = layer.inner or layer.outer
	local size = 1 - 2 * edge
	local layerFrame = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		ZIndex = index,
	}, player)

	if layer.inner then
		create("UIStroke", {
			Color = layer.color,
			Thickness = (layer.inner - layer.outer) * BLOCK,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			LineJoinMode = Enum.LineJoinMode.Miter,
		}, layerFrame)
	else
		layerFrame.BackgroundColor3 = layer.color
		layerFrame.BackgroundTransparency = 0
	end
end

-- { kind, corner, x, y, w, h, colourKey }
local SHIP_SHAPES = {
	{ "tri", "TR", 1, 5, 12, 5, "hull" }, -- nose cone top slope
	{ "rect", false, 1, 10, 12, 9, "hull" }, -- nose cone middle
	{ "tri", "BR", 1, 19, 12, 5, "hull" }, -- nose cone bottom slope
	{ "rect", false, 13, 11, 26, 12, "hull" }, -- body
	{ "rect", false, 13, 11, 1, 12, "seam" },
	{ "rect", false, 25, 11, 1, 12, "seam" },
	{ "rect", false, 8, 0, 4, 12, "cockpit" }, -- cockpit fin
	{ "rect", false, 12, 6, 24, 5, "cockpit" }, -- cockpit canopy
	{ "tri", "BL", 36, 6, 4, 5, "cockpit" },
}

-- white outline pass first, then the coloured pass on top
local function buildShip(mirror)
	local root = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(SHIP.width, SHIP.height),
		ZIndex = 5,
		Visible = false,
	}, stage)

	local colors = {
		hull = CONFIG.color1,
		seam = shade(CONFIG.color1, 0.55),
		cockpit = CONFIG.color2,
	}

	for pass = 1, 2 do
		local pad = pass == 1 and 1.5 or 0
		for _, shape in SHIP_SHAPES do
			local kind, corner, x, y, w, h, key = table.unpack(shape)
			local color = pass == 1 and WHITE or colors[key]

			if mirror then
				y = SHIP.height - (y + h)
				corner = corner and MIRRORED_CORNER[corner]
			end

			if kind == "rect" then
				addRect(root, x - pad, y - pad, w + 2 * pad, h + 2 * pad, color, pass)
			else
				addTriangle(root, corner, x - pad, y - pad, w + 2 * pad, h + 2 * pad, color, pass)
			end
		end
	end

	return root
end

local shipNormal = buildShip(false)
local shipFlipped = buildShip(true)
local SHIPS = { shipNormal, shipFlipped }

local hitLayer = frame({ Name = "HitboxLayer", Size = UDim2.fromOffset(0, 0), Visible = false, ZIndex = 6 }, stage)

local function createHitboxFrame(parent, color, fillTransparency)
	local root = frame({ BackgroundColor3 = color, BackgroundTransparency = fillTransparency, ZIndex = 1 }, parent)
	local stroke = create("UIStroke", {
		Color = color,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, root)
	return { root = root, stroke = stroke }
end

local function createPlayerHitbox(color, transparency, size, z)
	local hitbox = createHitboxFrame(stage, color, transparency)
	hitbox.root.AnchorPoint = Vector2.new(0.5, 0.5)
	hitbox.root.Size = UDim2.fromOffset(size, size)
	hitbox.root.ZIndex = z
	hitbox.root.Visible = false
	return hitbox
end

local playerHit = createPlayerHitbox(HITBOX_COLORS.player, 0.85, BLOCK, 7)
local playerHitSmall = createPlayerHitbox(HITBOX_COLORS.playerSmall, 0.7, SMALL_HITBOX, 8)

local hitboxPool = createPool(function()
	return createHitboxFrame(hitLayer, HITBOX_COLORS.hazard, 0.8)
end)

--------------------------------------------------------------------------------
-- GUI: PARTICLES, PROGRESS BAR, CONTROLS
--------------------------------------------------------------------------------
local particles = {}

for index = 1, PARTICLES.count do
	particles[index] = {
		x = 0,
		y = 0,
		vx = 0,
		vy = 0,
		frame = frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(6, 6),
			BackgroundColor3 = index % 2 == 0 and CONFIG.color1 or CONFIG.color2,
			Visible = false,
			ZIndex = 5,
		}, stage),
	}
end

local function hideParticles()
	V.particleTime = nil
	for _, particle in particles do
		particle.frame.Visible = false
	end
end

local function burstParticles(x, y)
	V.particleTime = 0
	for index, particle in particles do
		local angle = (index / PARTICLES.count) * math.pi * 2 + math.random() * 0.4
		local speed = math.random(120, 320)
		particle.x, particle.y = x, y
		particle.vx = math.cos(angle) * speed
		particle.vy = math.sin(angle) * speed - 80
		particle.frame.BackgroundTransparency = 0
		particle.frame.Position = UDim2.fromOffset(x, y)
		particle.frame.Visible = true
	end
end

local function updateParticles(dt)
	if not V.particleTime then
		return
	end

	V.particleTime += dt
	if V.particleTime >= PARTICLES.lifetime then
		hideParticles()
		return
	end

	for _, particle in particles do
		particle.vy += 900 * dt
		particle.x += particle.vx * dt
		particle.y += particle.vy * dt
		particle.frame.Position = UDim2.fromOffset(particle.x, particle.y)
		particle.frame.BackgroundTransparency = V.particleTime / PARTICLES.lifetime
	end
end

local clickArea = create("TextButton", {
	Name = "ClickArea",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 6,
}, viewport)

local progressHolder = frame({
	Name = "Progress",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.new(0.7, 0, 0, PROGRESS.height),
	ZIndex = 7,
}, viewport)

local progressTrack = frame({
	Name = "Track",
	Size = UDim2.new(1, -PROGRESS.textWidth, 1, 0),
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.5,
	ZIndex = 7,
}, progressHolder)
create("UICorner", { CornerRadius = UDim.new(0, 4) }, progressTrack)
create("UIStroke", { Color = WHITE, Transparency = 0.6, Thickness = 1 }, progressTrack)

local progressFill = frame({
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = PROGRESS.fill,
	ZIndex = 8,
}, progressTrack)
create("UICorner", { CornerRadius = UDim.new(0, 4) }, progressFill)

local progressText = create("TextLabel", {
	Name = "Text",
	Position = UDim2.new(1, -PROGRESS.textWidth, 0, 0),
	Size = UDim2.fromOffset(PROGRESS.textWidth, PROGRESS.height),
	BackgroundTransparency = 1,
	Text = "0.00%",
	TextColor3 = WHITE,
	TextStrokeTransparency = 0.4,
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	ZIndex = 8,
}, progressHolder)
create("UIPadding", { PaddingLeft = UDim.new(0, 6) }, progressText)

local toggles = frame({
	Name = "Toggles",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -6, 0, 0),
	Size = UDim2.fromOffset(208, WINDOW.topBar),
	ZIndex = 5,
}, window)

create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, toggles)

local function createToggle(text, order, onChanged)
	local button = create("TextButton", {
		Size = UDim2.fromOffset(64, 20),
		BackgroundColor3 = TOGGLE_COLORS.off,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = text,
		TextColor3 = WHITE,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		LayoutOrder = order,
	}, toggles)
	create("UICorner", { CornerRadius = UDim.new(0, 4) }, button)

	local on = false
	button.Activated:Connect(function()
		on = not on
		button.BackgroundColor3 = on and TOGGLE_COLORS.on or TOGGLE_COLORS.off
		onChanged(on)
	end)

	return button
end

local resizeHandle = create("TextButton", {
	Name = "ResizeHandle",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.fromScale(1, 1),
	Size = UDim2.fromOffset(WINDOW.handle, WINDOW.handle),
	BackgroundTransparency = 1,
	Text = "◢",
	TextColor3 = WHITE,
	TextSize = 14,
	ZIndex = 10,
}, window)

--------------------------------------------------------------------------------
-- GUI: PAUSE MENU
--------------------------------------------------------------------------------
-- laid out in the stage's 320-unit space (see layout) so it scales with the window,
-- but above the click area so it can take clicks
local uiRoot = frame({ Name = "UiRoot", Size = stage.Size, ZIndex = 10 }, viewport)
local uiScale = create("UIScale", {}, uiRoot)

local function createRoundButton(parent, size, color, order)
	local button = create("TextButton", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
	}, parent)
	create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, button)
	create("UIStroke", { Color = BLACK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)

	-- grows slightly while pressed
	local scale = create("UIScale", {}, button)
	button.InputBegan:Connect(function(input)
		if isPointerPress(input) then
			scale.Scale = 1.12
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPointerPress(input) then
			scale.Scale = 1
		end
	end)
	button.MouseLeave:Connect(function()
		scale.Scale = 1
	end)

	return button
end

-- right-pointing triangle from two right triangles
local function addPlayIcon(parent, x, y, w, h, color, z)
	addTriangle(parent, "BL", x, y, w, h / 2, color, z)
	addTriangle(parent, "TL", x, y + h / 2 - 0.5, w, h / 2 + 0.5, color, z)
end

local pauseButton = create("TextButton", {
	Name = "PauseButton",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 8),
	Size = UDim2.fromOffset(26, 26),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 1,
}, uiRoot)

for _, x in { 5, 15 } do
	local bar = addRect(pauseButton, x, 3, 7, 20, WHITE, 1, 0.15)
	create("UICorner", { CornerRadius = UDim.new(0, 3) }, bar)
	create("UIStroke", { Color = BLACK, Thickness = 1.5, Transparency = 0.4 }, bar)
end

local pauseMenu = frame({
	Name = "PauseMenu",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.45,
	Active = true, -- swallows clicks so nothing underneath reacts
	Visible = false,
	ZIndex = 2,
}, uiRoot)

create("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.24),
	Size = UDim2.fromOffset(300, 40),
	BackgroundTransparency = 1,
	Text = "Paused",
	TextColor3 = WHITE,
	TextStrokeTransparency = 0,
	Font = Enum.Font.FredokaOne,
	TextSize = 34,
	ZIndex = 1,
}, pauseMenu)

local buttonRow = frame({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	AutomaticSize = Enum.AutomaticSize.XY,
	ZIndex = 1,
}, pauseMenu)

create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 28),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, buttonRow)

local BLUE = Color3.fromRGB(40, 150, 255)
local GREEN = Color3.fromRGB(80, 225, 60)

-- restart: open ring with an arrowhead in the gap
local restartButton = createRoundButton(buttonRow, 46, BLUE, 1)
do
	local ring = frame({
		Position = UDim2.fromOffset(11, 11),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 1,
	}, restartButton)
	create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
	create("UIStroke", { Color = WHITE, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
	addRect(restartButton, 27, 8, 11, 11, BLUE, 2) -- gap in the ring
	addPlayIcon(restartButton, 25, 8, 9, 12, WHITE, 3)
end

local resumeButton = createRoundButton(buttonRow, 64, GREEN, 2)
addPlayIcon(resumeButton, 23, 17, 24, 30, WHITE, 1)

--------------------------------------------------------------------------------
-- OBJECT VISUALS
--------------------------------------------------------------------------------
local function makeRoot(w, h, z)
	return frame({ Size = UDim2.fromOffset(w, h), ZIndex = z }, objectLayer)
end

local function roundCorners(instance)
	create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, instance)
end

-- block / slab: white outline, the inside fades from black (top) to transparent (bottom)
local function buildBlock(z, height)
	local root = makeRoot(BLOCK, height, z)
	local inner = frame({
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundColor3 = BLACK,
		ZIndex = 1,
	}, root)
	create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0, 1) }, inner)
	addBorder(root, 0, 0, BLOCK, height, 2, WHITE, 2)
	return { root = root }
end

-- grid blocks: 3x3 black cells with see-through gaps. Cells are darkest next to an
-- outlined side and fade out away from it (rotate the object to move the outline)
local GRID = {
	cell = 8,
	gap = 2,
	outline = 1.5,
	base = 0.3, -- darkness of cells far from every outlined side
	falloff = { 0.92, 0.58 }, -- darkness of the 1st / 2nd cell row from an outlined side
}

local function buildGridBlock(z, sides)
	local root = makeRoot(BLOCK, BLOCK, z)
	local step = GRID.cell + GRID.gap
	local hasOutline = sides.top or sides.bottom or sides.left or sides.right

	for row = 0, 2 do
		for col = 0, 2 do
			if row == 1 and col == 1 and not hasOutline then
				continue -- the plain block has no middle cell
			end

			local darkness = GRID.base
			if sides.top then darkness = math.max(darkness, GRID.falloff[row + 1] or 0) end
			if sides.bottom then darkness = math.max(darkness, GRID.falloff[3 - row] or 0) end
			if sides.left then darkness = math.max(darkness, GRID.falloff[col + 1] or 0) end
			if sides.right then darkness = math.max(darkness, GRID.falloff[3 - col] or 0) end

			addRect(root, GRID.gap / 2 + col * step, GRID.gap / 2 + row * step, GRID.cell, GRID.cell, BLACK, 1, 1 - darkness)
		end
	end

	local line = GRID.outline
	if sides.top then addRect(root, 0, 0, BLOCK, line, WHITE, 2) end
	if sides.bottom then addRect(root, 0, BLOCK - line, BLOCK, line, WHITE, 2) end
	if sides.left then addRect(root, 0, 0, line, BLOCK, WHITE, 2) end
	if sides.right then addRect(root, BLOCK - line, 0, line, BLOCK, WHITE, 2) end

	return { root = root }
end

-- triangle stacks: layers are drawn outline -> fill, shrinking by `inset`
local function buildSpikeLike(z, wFull, hFull, ref, layers)
	local root = makeRoot(BLOCK, BLOCK, z)
	local holder = frame({
		Position = UDim2.fromOffset((BLOCK - wFull) / 2, BLOCK - hFull),
		Size = UDim2.fromOffset(wFull, hFull),
	}, root)

	for index, layer in layers do
		local scale = (ref - layer.inset) / ref
		local w = wFull * scale
		local h = hFull * scale
		local x = (wFull - w) / 2
		local y = hFull - layer.inset - h
		addTriangle(holder, "BR", x, y, w / 2, h, layer.color, index, layer.transparency)
		addTriangle(holder, "BL", x + w / 2, y, w / 2, h, layer.color, index, layer.transparency)

		-- covers the hairline where the halves meet; stops just under the tip, where the spike is thinner than it
		local seamTop = y + h / w
		addRect(holder, wFull / 2 - 0.5, seamTop, 1, y + h - seamTop, layer.color, index, layer.transparency)
	end

	return { root = root }
end

local SPIKE_LAYERS = {
	{ color = WHITE, inset = 0 },
	{ color = BLACK, inset = 2.5 },
	{ color = gray(55), inset = 6 },
}
local SMALL_SPIKE_LAYERS = {
	{ color = WHITE, inset = 0 },
	{ color = BLACK, inset = 1.5 },
	{ color = gray(55), inset = 3.5 },
}

local function buildSpike(z)
	return buildSpikeLike(z, BLOCK, BLOCK, 0.309 * BLOCK, SPIKE_LAYERS)
end

local function buildSmallSpike(z)
	return buildSpikeLike(z, BLOCK, 13, 5.5, SMALL_SPIKE_LAYERS)
end

-- jagged clusters: list of { x, width, height } in pixels
local function buildCluster(root, parentHeight, spikes, transparency, color)
	for _, spike in spikes do
		local x, w, h = spike[1], spike[2], spike[3]
		addTriangle(root, "BR", x, parentHeight - h, w / 2, h, color, 1, transparency)
		addTriangle(root, "BL", x + w / 2, parentHeight - h, w / 2, h, color, 1, transparency)
	end
end

local THORNS_SPIKES = { { 0, 6, 6 }, { 6, 6, 10 }, { 12, 6, 7 }, { 18, 6, 11 }, { 24, 6, 8 } }

local function buildThorns(z)
	local root = makeRoot(BLOCK, BLOCK, z)
	local holder = frame({
		Position = UDim2.fromOffset(0, BLOCK - 11),
		Size = UDim2.fromOffset(BLOCK, 11),
	}, root)
	buildCluster(holder, 11, THORNS_SPIKES, 0.25, gray(235))
	return { root = root }
end

local function buildPad(z)
	local root = makeRoot(BLOCK, BLOCK, z)
	roundCorners(addRect(root, 2, BLOCK - 7, BLOCK - 4, 7, Color3.fromRGB(255, 222, 0), 1))
	roundCorners(addRect(root, 6, BLOCK - 6, BLOCK - 12, 2, Color3.fromRGB(255, 250, 170), 2))
	return { root = root }
end

local function buildOrb(z)
	local root = makeRoot(BLOCK, BLOCK, z)
	local ring = frame({
		Position = UDim2.fromOffset(1, 1),
		Size = UDim2.fromOffset(BLOCK - 2, BLOCK - 2),
		ZIndex = 1,
	}, root)
	roundCorners(ring)
	create("UIStroke", { Color = WHITE, Thickness = 2 }, ring)

	roundCorners(addRect(root, 6, 6, BLOCK - 12, BLOCK - 12, Color3.fromRGB(255, 236, 70), 2))
	roundCorners(addRect(root, 10, 9, 6, 6, Color3.fromRGB(255, 255, 200), 3))
	return { root = root }
end

-- portals: coloured "(" arc plus a black ladder; pink / green ones have dots
local function buildPortal(z, color, dots)
	local root = makeRoot(BLOCK, 3 * BLOCK, z)
	local segments = 9

	for index = 0, segments - 1 do
		local t = index / (segments - 1) * 2 - 1
		local x = 4 + 9 * t * t
		local y = index * 10
		addRect(root, x + 4, y + 1, 24 - x, 8, BLACK, 1)
		addRect(root, x, y, 4, 11, color, 2)
	end

	if dots then
		for _, dot in { { 11, 0 }, { 11, 85 }, { 22, 25 }, { 22, 60 } } do
			roundCorners(addRect(root, dot[1], dot[2], 5, 5, color, 3))
		end
	end

	return { root = root }
end

local function buildChain(z)
	local root = makeRoot(16, 48, z)
	for index = 0, 4 do
		local link = frame({
			Position = UDim2.fromOffset(4, index * 8),
			Size = UDim2.fromOffset(8, 12),
			ZIndex = 1,
		}, root)
		roundCorners(link)
		create("UIStroke", { Color = gray(240), Thickness = 1.5, Transparency = 0.15 }, link)
	end
	addRect(root, 0, 45, 16, 3, gray(240), 2, 0.1)
	return { root = root }
end

local function buildPost(height)
	return function(z)
		local root = makeRoot(6, height, z)
		local post = addRect(root, 2, 4, 2, height - 4, BLACK, 1, 0.1)
		create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.9),
				NumberSequenceKeypoint.new(0.4, 0.1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, post)
		roundCorners(addRect(root, 1, 0, 4, 4, gray(40), 2))
		return { root = root }
	end
end

--------------------------------------------------------------------------------
-- OBJECT VISUAL POOLS (one pool per object definition)
--------------------------------------------------------------------------------
local function createObjectVisual(def)
	local visual
	local image = IMAGES[def.name]
	if image and image ~= "" then
		visual = {
			root = create("ImageLabel", {
				Size = UDim2.fromOffset(def.vw, def.vh),
				BackgroundTransparency = 1,
				Image = image,
				ZIndex = def.z,
			}, objectLayer),
		}
	else
		visual = def.build(def.z)
	end
	visual.root.AnchorPoint = Vector2.new(0.5, 0.5) -- rotate around the centre
	return visual
end

local objectPools = {}

local function getPool(def)
	local pool = objectPools[def]
	if not pool then
		pool = createPool(function()
			return createObjectVisual(def)
		end)
		objectPools[def] = pool
	end
	return pool
end

--------------------------------------------------------------------------------
-- COLOURS (the fades themselves live in game.lua)
--------------------------------------------------------------------------------
local function applyColors()
	local bgNow = G.fadeValue(G.colorFade.bg, state.time)
	local groundNow = G.fadeValue(G.colorFade.ground, state.time)

	if bgNow ~= V.currentBg then
		V.currentBg = bgNow
		viewport.BackgroundColor3 = bgNow
		local tint = shade(bgNow, BG_SPRITE.tileShade)
		for index = 1, bgTiles.count do
			bgTiles.items[index].root.BackgroundColor3 = tint
		end
	end

	if groundNow ~= V.currentGround then
		V.currentGround = groundNow
		local tint = shade(groundNow, GROUND_SPRITE.tileShade)
		for _, band in { groundBand, ceilingBand } do
			band.frame.BackgroundColor3 = groundNow
			for index = 1, band.tiles.count do
				band.tiles.items[index].root.BackgroundColor3 = tint
			end
		end
	end
end

--------------------------------------------------------------------------------
-- LAYOUT
--------------------------------------------------------------------------------
local function layoutBackground()
	local rects = BG_SPRITE.rects
	local scale = VIEW_HEIGHT / BG_SPRITE.height
	local shadow = math.max(1, BG_SPRITE.shadow * scale)
	local copies = math.ceil(V.viewWidth / (BG_SPRITE.period * scale)) + 1

	V.bgPeriod = BG_SPRITE.period * scale
	bgLayer.Size = UDim2.new(0, copies * V.bgPeriod, 1, 0)
	bgTiles:resize(copies * #rects)

	for index = 0, bgTiles.count - 1 do
		local copy = index // #rects
		local rect = rects[index % #rects + 1]
		local tile = bgTiles.items[index + 1]

		tile.root.Position = UDim2.fromOffset(copy * V.bgPeriod + rect[1] * scale, rect[2] * scale)
		tile.root.Size = UDim2.fromOffset((rect[3] - rect[1]) * scale, (rect[4] - rect[2]) * scale)
		tile.right.Position = UDim2.new(1, -shadow, 0, 0)
		tile.right.Size = UDim2.new(0, shadow, 1, 0)
		tile.bottom.Position = UDim2.new(0, 0, 1, -shadow)
		tile.bottom.Size = UDim2.new(1, 0, 0, shadow)
	end
end

local function layoutBand(band)
	local scale = GROUND_HEIGHT / GROUND_SPRITE.height
	local shadow = math.max(1, GROUND_SPRITE.shadow * scale)
	local copies = math.ceil(V.viewWidth / (GROUND_SPRITE.pitch * scale)) + 1
	local tileSize = UDim2.fromOffset(
		GROUND_SPRITE.tileWidth * scale,
		(GROUND_SPRITE.height - GROUND_SPRITE.tileY) * scale
	)

	V.groundPitch = GROUND_SPRITE.pitch * scale
	band.layerWidth = copies * V.groundPitch
	band.layer.Size = UDim2.new(0, band.layerWidth, 1, 0)
	band.tiles:resize(copies)

	for index = 0, copies - 1 do
		local tile = band.tiles.items[index + 1]
		tile.root.Position = UDim2.fromOffset(index * V.groundPitch + GROUND_SPRITE.tileX * scale, GROUND_SPRITE.tileY * scale)
		tile.root.Size = tileSize
		tile.right.Position = UDim2.new(1, -shadow, 0, 0)
		tile.right.Size = UDim2.new(0, shadow, 1, 0)
	end
end

local function layout()
	local size = viewport.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end

	local width = VIEW_HEIGHT * size.X / size.Y
	stageScale.Scale = size.Y / VIEW_HEIGHT
	uiScale.Scale = stageScale.Scale

	if math.abs(width - V.viewWidth) < 0.5 then
		return
	end

	V.viewWidth = width
	stage.Size = UDim2.fromOffset(V.viewWidth, VIEW_HEIGHT)
	uiRoot.Size = stage.Size
	V.visibleFirst, V.visibleLast = nil, nil
	layoutBackground()
	layoutBand(groundBand)
	layoutBand(ceilingBand)
end

local function setWindowWidth(width)
	local screen = screenSize()
	local position = window.AbsolutePosition
	local maxWidth = math.min(screen.X - position.X, (screen.Y - position.Y - WINDOW.topBar) * V.aspect)

	V.windowWidth = math.clamp(width, WINDOW.minWidth, math.max(WINDOW.minWidth, maxWidth))
	window.Size = UDim2.fromOffset(V.windowWidth, WINDOW.topBar + V.windowWidth / V.aspect)
end

local function moveWindow(x, y)
	local screen = screenSize()
	local height = WINDOW.topBar + V.windowWidth / V.aspect

	window.Position = UDim2.fromOffset(
		math.clamp(x, 0, math.max(0, screen.X - V.windowWidth)),
		math.clamp(y, 0, math.max(0, screen.Y - height))
	)
end

local function onScreenChanged()
	local screen = screenSize()
	local position = window.AbsolutePosition

	V.aspect = screen.X / screen.Y
	if V.fullscreen then
		layout() -- the window already follows the screen
		return
	end
	setWindowWidth(V.windowWidth)
	moveWindow(position.X, position.Y)
	layout()
end

local function hitboxColor(def)
	if def.hazard then
		return HITBOX_COLORS.hazard
	elseif def.solid then
		return HITBOX_COLORS.solid
	end
	return HITBOX_COLORS.gameplay
end

-- streams object visuals (and hitbox overlays) in and out as the view scrolls
local function refreshObjects()
	local left = state.scroll - playerScreenX()
	local first = math.floor(left / BLOCK) - 8
	local last = math.floor((left + V.viewWidth) / BLOCK) + 2

	if first == V.visibleFirst and last == V.visibleLast then
		return
	end
	V.visibleFirst, V.visibleLast = first, last

	local lists = {} -- def -> objects with a visual
	local hitboxed = {}

	for cell = first, last do
		for _, object in columns[cell] or EMPTY do
			local def = object.def
			if def.build then
				local list = lists[def]
				if not list then
					list = {}
					lists[def] = list
				end
				list[#list + 1] = object
			end
			if def.hasHitbox then
				hitboxed[#hitboxed + 1] = object
			end
		end
	end

	for def, pool in objectPools do
		if not lists[def] then
			pool:resize(0)
		end
	end

	for def, list in lists do
		local pool = getPool(def)
		pool:resize(#list)
		for index, object in list do
			local root = pool.items[index].root
			root.Position = UDim2.fromOffset(object.cellX * BLOCK + HALF, -(object.cellY * BLOCK + def.vh / 2))
			root.Rotation = object.rotation
		end
	end

	hitboxPool:resize(V.showHitboxes and #hitboxed or 0)
	if V.showHitboxes then
		for index, object in hitboxed do
			local item = hitboxPool.items[index]
			local color = hitboxColor(object.def)
			item.root.BackgroundColor3 = color
			item.stroke.Color = color
			item.root.Position = UDim2.fromOffset(object.left, -object.top)
			item.root.Size = UDim2.fromOffset(object.right - object.left, object.top - object.bottom)
		end
	end
end

local function setHitboxes(enabled)
	V.showHitboxes = enabled
	hitLayer.Visible = enabled
	playerHit.root.Visible = enabled
	playerHitSmall.root.Visible = enabled
	V.visibleFirst, V.visibleLast = nil, nil
end

--------------------------------------------------------------------------------
-- RENDER
--------------------------------------------------------------------------------
local function updateProgress()
	local ratio = V.levelEnd > 0 and math.clamp(state.scroll / V.levelEnd, 0, 1) or 0
	local text = string.format("%.2f%%", math.floor(ratio * 10000) / 100)

	if text ~= V.lastProgressText then
		V.lastProgressText = text
		progressText.Text = text
		progressFill.Size = UDim2.fromScale(ratio, 1)
	end
end

local function render(deltaTime)
	-- blend between the last two physics steps so motion stays smooth at any framerate
	local alpha = V.accumulator / DT
	local scroll = state.prevScroll + (state.scroll - state.prevScroll) * alpha
	local y = state.prevY + (state.y - state.prevY) * alpha
	local camY = state.prevCamY + (state.camY - state.prevCamY) * alpha

	local baseline = VIEW_HEIGHT - GROUND_HEIGHT
	local bgOffset = (scroll * BG_PARALLAX) % V.bgPeriod
	local groundOffset = scroll % V.groundPitch
	local playerPosition = UDim2.fromOffset(playerScreenX(), baseline - BLOCK / 2 - y + camY)
	local objectPosition = UDim2.fromOffset(playerScreenX() - scroll, baseline + camY)

	updateProgress()
	applyColors()
	refreshObjects()

	local maxBgShift = 100 * VIEW_HEIGHT / BG_SPRITE.height
	bgLayer.Position = UDim2.fromOffset(-bgOffset, math.min(camY * CAMERA.bgYParallax, maxBgShift))
	groundBand.layer.Position = UDim2.fromOffset(-groundOffset, 0)
	ceilingBand.layer.Position = UDim2.fromOffset(V.viewWidth - ceilingBand.layerWidth + groundOffset, 0)
	groundBand.frame.Position = UDim2.fromOffset(0, baseline - state.floorY + camY)
	ceilingBand.frame.Position = UDim2.fromOffset(0, baseline - state.ceilY + camY - GROUND_HEIGHT)
	objectLayer.Position = objectPosition

	local isCube = state.mode == "cube"
	local visible = not state.hidden
	player.Visible = isCube and visible
	shipNormal.Visible = not isCube and not state.flip and visible
	shipFlipped.Visible = not isCube and state.flip and visible

	player.Position = playerPosition
	local snapped = math.round(state.rotation / 90) * 90
	player.Rotation = (state.grounded and math.abs(snapped - state.rotation) < 2) and snapped or state.rotation
	for _, ship in SHIPS do
		ship.Position = playerPosition
		ship.Rotation = state.shipRotation
	end

	if V.showHitboxes then
		hitLayer.Position = objectPosition
		playerHit.root.Position = playerPosition
		playerHitSmall.root.Position = playerPosition
	end

	updateParticles(deltaTime)
end

--------------------------------------------------------------------------------
-- EXPORTS
--------------------------------------------------------------------------------
G.gui = gui
G.window = window
G.viewport = viewport
G.topBar = topBar
G.clickArea = clickArea
G.pauseButton = pauseButton
G.pauseMenu = pauseMenu
G.resumeButton = resumeButton
G.restartButton = restartButton
G.resizeHandle = resizeHandle
G.createToggle = createToggle

G.setWindowWidth = setWindowWidth
G.moveWindow = moveWindow
G.onScreenChanged = onScreenChanged
G.layout = layout
G.setHitboxes = setHitboxes
G.render = render

G.hideParticles = hideParticles
G.burstParticles = burstParticles

-- object visual builders, used by the object definitions in game.lua
G.makeRoot = makeRoot
G.buildCluster = buildCluster
G.buildBlock = buildBlock
G.buildGridBlock = buildGridBlock
G.buildSpike = buildSpike
G.buildSmallSpike = buildSmallSpike
G.buildThorns = buildThorns
G.buildPad = buildPad
G.buildOrb = buildOrb
G.buildPortal = buildPortal
G.buildChain = buildChain
G.buildPost = buildPost
