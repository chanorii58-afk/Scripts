local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local env = (getgenv and getgenv()) or _G
if env.SofiBuildSaver and env.SofiBuildSaver.Destroy then
	pcall(env.SofiBuildSaver.Destroy)
end

local CONFIG = {
	FOLDER = "BuildSaver",
	GRID = 4,
	SCAN_YIELD = 400,

	MODE_NORMAL = "normal",
	MODE_DETAILED = "detailed",
	SMART_MODE = true,
	BUILD_WAIT = 3.0, -- longest wait for an answer (the real wait follows your ping)
	BUILD_TRIES = 4,
	BUILD_DELAY = 0,
	QUICK_AFTER = 10, -- after this many refusals in a row, one try per brick (it never gives up)
	PAINT_MODE = "both \u{1F91D}",
	PAINT_TRIES = 3,

	COLLIDE_MODE = "material",
	COLLIDE_WORD = "collide",
	CHECK_PASSES = 6,

	RESIZE_TOL = 0.01,
	RESIZE_MAX = 400,
	RESIZE_PASSES = 2,
	HIDE_KEY = Enum.KeyCode.RightControl, -- computer: hides and shows the window
	RESIZE_GAP = 0.08, -- seconds between reshape calls (raise it if sizes still come out wrong)
	RESIZE_GAP_MAX = 0.3, -- it slows down to this by itself when the game ignores calls
	RESIZE_STEP = 1, -- studs one reshape moves a face (measured during the first one)
	DETAIL_SIZE = 1, -- size of the block "detailed" mode makes (measured during the first one)
	NEIGHBOR_REACH = 8, -- how far from a spot to look for a block worth copying and reshaping

	SUPPORT_MAX = 150, -- longest temporary support, in blocks

	COPY_NEIGHBOR = true,
	COPY_TRIES = 3,

	DELETE_TOOL = "Delete",
	DELETE_BURST = 5, -- delete calls sent at once
	DELETE_DELAY = 0.05, -- pause between bursts (raise it if the game lags)

	RANGE_SAFE = 20,
	RETRY_SAFE = 8,
	HOVER = 6,
	MOVE_SPEED = 150,
	SLOW_SPEED = 40,
	TP_DISTANCE = 300,
	TP_SETTLE = 0.15,
	LOOKAHEAD = 6,
	RETURN_AFTER = true,

	AIM_DISTANCE = 3000,
	GHOST_MAX_PARTS = 1500,
	HIGHLIGHT_MAX_PARTS = 2500,
	AUTO_DETECT = true,

	CHAT_MESSAGE = "Akira Inc. Auto Building Script!",

	-- Kept in your hands together while loading. Their on-screen GUIs are hidden.
	HOLD_TOOLS = { "Build", "Paint", "Shape" },

	-- Paint calls that don't wait for an answer are sent in small bursts.
	TURBO_BURST = 5, -- calls sent at once
	TURBO_DELAY = 0.05, -- pause between bursts (raise it if the game lags or kicks you)

	INTRO_CREDIT = "Created By: Sofiakira",
	INTRO_LOGO = "91573019090673",
	INTRO_SECOND = "130156127082640",
	INTRO_FRAMES = { "99624962473339", "112640496743714", "91884788557414", "76322789652613", "105053980616067" },
	INTRO_FRAME_TIME = 0.12,
	INTRO_LOOPS = 3,

	SIGN_TOOL = "Sign", -- signs are placed with this tool, not with Build

	-- The floating title. TITLE_USER is the username, not the display name.
	TITLE_USER = "warmachine12908",
	TITLE_TEXT = "Goddess",
	TITLE_DECAL = "3383955828", -- wings drawn for the left side; the right side is mirrored
	TITLE_SCALE = 0.85, -- bigger number, bigger title
	TITLE_HEIGHT = 3, -- studs above the head
}
local G = CONFIG.GRID

local C = {
	bg = Color3.fromRGB(13, 16, 23),
	panel = Color3.fromRGB(21, 25, 36),
	card = Color3.fromRGB(30, 35, 50),
	cardHi = Color3.fromRGB(40, 47, 68),
	stroke = Color3.fromRGB(48, 56, 80),
	text = Color3.fromRGB(232, 236, 246),
	dim = Color3.fromRGB(140, 150, 175),
	accent = Color3.fromRGB(108, 140, 255),
	accent2 = Color3.fromRGB(150, 98, 255),
	good = Color3.fromRGB(52, 199, 140),
	bad = Color3.fromRGB(240, 100, 100),
	warn = Color3.fromRGB(245, 180, 60),
	off = Color3.fromRGB(62, 70, 95),
	ghost = Color3.fromRGB(70, 225, 255),
	select = Color3.fromRGB(255, 215, 40),
}

local connections, extras = {}, {}

local function track(conn)
	connections[#connections + 1] = conn
	return conn
end

local function make(class, props, parent)
	local inst = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(obj, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end

local function stroke(obj, color, thickness, transparency)
	return make("UIStroke", {
		Color = color or C.stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, obj)
end

local function pad(obj, l, t, r, b)
	return make("UIPadding", {
		PaddingLeft = UDim.new(0, l or 0),
		PaddingTop = UDim.new(0, t or l or 0),
		PaddingRight = UDim.new(0, r or l or 0),
		PaddingBottom = UDim.new(0, b or t or l or 0),
	}, obj)
end

local function gradient(obj, c0, c1, rot)
	return make("UIGradient", { Color = ColorSequence.new(c0, c1), Rotation = rot or 0 }, obj)
end

local TI = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local function tween(obj, goal, info)
	local t = TweenService:Create(obj, info or TI, goal)
	t:Play()
	return t
end

local function lighten(c, a)
	return c:Lerp(Color3.new(1, 1, 1), a or 0.12)
end

local function fmtInt(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local Icons = {}

function Icons.make(name, parent, s, color, cut)
	color = color or C.text
	local t = math.max(1, math.floor(s / 10 + 0.5))
	local box = make("Frame", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(s, s) }, parent)

	local function shape(x, y, w, h, o)
		o = o or {}
		local f = make("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = o.fill and 0 or 1,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(w, h),
			Rotation = o.rot or 0,
		}, box)
		if o.circle then
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
		elseif o.r then
			make("UICorner", { CornerRadius = UDim.new(o.r, 0) }, f)
		end
		if not o.fill then
			stroke(f, color, o.th or t)
		end
		return f
	end

	local function tri(x, y, hf, right)
		local H = math.max(2, hf * s)
		local clip = make("Frame", {
			BackgroundTransparency = 1, ClipsDescendants = true, BorderSizePixel = 0,
			Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(math.max(1, H / 2), H),
		}, box)
		local side = H / math.sqrt(2)
		make("Frame", {
			BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(right and 0 or 1, 0, 0.5, 0), Size = UDim2.fromOffset(side, side), Rotation = 45,
		}, clip)
	end

	if name == "disk" then
		shape(0.14, 0.14, 0.72, 0.72, { r = 0.14 })
		shape(0.32, 0.14, 0.34, 0.24, { fill = true })
		shape(0.27, 0.56, 0.46, 0.3, { r = 0.1 })
	elseif name == "folder" then
		shape(0.12, 0.2, 0.36, 0.2, { fill = true, r = 0.25 })
		shape(0.12, 0.34, 0.76, 0.5, { r = 0.12 })
	elseif name == "refresh" or name == "rotr" or name == "rotl" then
		local left = (name == "rotl")
		local ring = shape(0.16, 0.16, 0.68, 0.68, { circle = true })
		local st = ring:FindFirstChildOfClass("UIStroke")
		make("UIGradient", {
			Rotation = left and 180 or 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0),
				NumberSequenceKeypoint.new(0.701, 1), NumberSequenceKeypoint.new(1, 1),
			}),
		}, st)
		if left then
			tri(0.28, 0.02, 0.34, false)
		else
			tri(0.56, 0.02, 0.34, true)
		end
	elseif name == "eye" then
		shape(0.06, 0.28, 0.88, 0.44, { circle = true })
		shape(0.38, 0.38, 0.24, 0.24, { fill = true, circle = true })
	elseif name == "trash" then
		shape(0.14, 0.2, 0.72, 0.08, { fill = true })
		shape(0.38, 0.1, 0.24, 0.1, { fill = true })
		shape(0.22, 0.32, 0.56, 0.54, { r = 0.1 })
		shape(0.4, 0.44, 0.05, 0.3, { fill = true })
		shape(0.55, 0.44, 0.05, 0.3, { fill = true })
	elseif name == "play" then
		tri(0.34, 0.1, 0.8, true)
	elseif name == "stop" then
		shape(0.22, 0.22, 0.56, 0.56, { fill = true, r = 0.16 })
	elseif name == "globe" then
		shape(0.12, 0.12, 0.76, 0.76, { circle = true })
		shape(0.34, 0.12, 0.32, 0.76, { circle = true })
		shape(0.12, 0.47, 0.76, 0.06, { fill = true })
	elseif name == "person" then
		shape(0.35, 0.14, 0.3, 0.3, { fill = true, circle = true })
		shape(0.2, 0.52, 0.6, 0.34, { fill = true, r = 0.5 })
	elseif name == "file" then
		shape(0.24, 0.12, 0.52, 0.76, { r = 0.1 })
		shape(0.36, 0.34, 0.28, 0.06, { fill = true })
		shape(0.36, 0.48, 0.28, 0.06, { fill = true })
		shape(0.36, 0.62, 0.18, 0.06, { fill = true })
	elseif name == "phone" then
		shape(0.3, 0.34, 0.4, 0.58, { r = 0.14 })
		shape(0.38, 0.42, 0.24, 0.16, { fill = true })
		shape(0.38, 0.68, 0.24, 0.16, { fill = true })
		shape(0.22, 0.16, 0.56, 0.18, { fill = true, r = 0.2 })
		shape(0.64, 0.0, 0.07, 0.26, { fill = true, rot = 18 })
	elseif name == "gear" then
		for i = 0, 7 do
			local a = i * math.pi / 4
			shape(0.42 + 0.37 * math.cos(a), 0.42 + 0.37 * math.sin(a), 0.16, 0.16, { fill = true, rot = i * 45 })
		end
		shape(0.26, 0.26, 0.48, 0.48, { circle = true, th = t + 1 })
	elseif name == "target" then
		shape(0.2, 0.2, 0.6, 0.6, { circle = true })
		shape(0.42, 0.42, 0.16, 0.16, { fill = true, circle = true })
	elseif name == "lock" or name == "unlock" then
		-- cut is the colour behind the icon, used for the keyhole and the open gap
		local open = name == "unlock"
		shape(0.3, open and 0.12 or 0.18, 0.4, 0.55, { r = 0.5, th = t + 1 }).ZIndex = 1
		if open then
			local gap = shape(0.62, 0.3, 0.24, 0.2, { fill = true })
			gap.BackgroundColor3, gap.ZIndex = cut, 2
		end
		shape(0.14, 0.48, 0.72, 0.48, { fill = true, r = 0.2 }).ZIndex = 3
		local hole = shape(0.43, 0.6, 0.14, 0.14, { fill = true, circle = true })
		hole.BackgroundColor3, hole.ZIndex = cut, 4
		local slot = shape(0.465, 0.68, 0.07, 0.16, { fill = true })
		slot.BackgroundColor3, slot.ZIndex = cut, 4
	end
	return box
end

function Icons.setColor(box, col)
	for _, d in ipairs(box:GetDescendants()) do
		if d:IsA("Frame") then
			if d.BackgroundTransparency < 1 then
				d.BackgroundColor3 = col
			end
		elseif d:IsA("UIStroke") then
			d.Color = col
		end
	end
end

local function addContent(btn, iconName, text, o)
	o = o or {}
	local isz = o.iconSize or 14
	local content = { color = o.color or C.text }
	local holder = make("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, isz + 4),
		AutomaticSize = Enum.AutomaticSize.X,
	}, btn)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, o.gap or 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, holder)
	local label = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, isz + 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = o.font or Enum.Font.GothamBold,
		TextSize = o.textSize or 12,
		TextColor3 = content.color,
		Text = text or "",
		Visible = (text or "") ~= "",
		LayoutOrder = 2,
	}, holder)
	function content.setIcon(n)
		if content.icon then
			content.icon:Destroy()
			content.icon = nil
		end
		if n then
			content.icon = Icons.make(n, holder, isz, content.color)
			content.icon.LayoutOrder = 1
		end
	end
	function content.setText(t)
		label.Text = t or ""
		label.Visible = (t or "") ~= ""
	end
	function content.setColor(c)
		content.color = c
		label.TextColor3 = c
		if content.icon then
			Icons.setColor(content.icon, c)
		end
	end
	content.setIcon(iconName)
	return content
end

local function makeButton(parent, props)
	local base = props.Color or C.card
	local hasIcon = props.Icon ~= nil
	local b = make("TextButton", {
		Text = hasIcon and "" or (props.Text or ""),
		Font = props.Font or Enum.Font.GothamBold,
		TextSize = props.TextSize or 12,
		TextColor3 = props.TextColor or C.text,
		BackgroundColor3 = base,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.new(1, 0, 0, 26),
		Position = props.Position or UDim2.new(),
		LayoutOrder = props.LayoutOrder or 0,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	corner(b, props.Radius or 7)
	if props.Stroke then
		stroke(b, props.Stroke, 1, 0.2)
	end
	local content = nil
	if hasIcon then
		content = addContent(b, props.Icon, props.Text, {
			color = props.TextColor or C.text, textSize = props.TextSize or 12, iconSize = props.IconSize or 13,
		})
	end
	local current = base
	track(b.MouseEnter:Connect(function()
		tween(b, { BackgroundColor3 = lighten(current, 0.1) })
	end))
	track(b.MouseLeave:Connect(function()
		tween(b, { BackgroundColor3 = current })
	end))
	local function setColor(col)
		current = col
		tween(b, { BackgroundColor3 = col })
	end
	return b, setColor, content
end

local function makeToggle(parent, text, initial, onChange, order)
	local row = make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = order or 0,
	}, parent)
	corner(row, 7)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -46, 1, 0),
		Text = text,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)
	local pill = make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(30, 16),
		BackgroundColor3 = C.off,
		BorderSizePixel = 0,
	}, row)
	corner(pill, 8)
	local knob = make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, pill)
	corner(knob, 6)
	local value = initial and true or false
	local function paint()
		tween(pill, { BackgroundColor3 = value and C.good or C.off })
		tween(knob, { Position = value and UDim2.new(1, -14, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) })
	end
	paint()
	track(row.Activated:Connect(function()
		value = not value
		paint()
		if onChange then
			onChange(value)
		end
	end))
	local function set(v)
		value = v and true or false
		paint()
	end
	return row, set
end

local state = {
	tab = "save",
	selected = nil,
	highlight = true,
	selectedSave = nil,
	prepared = nil,
	preview = false,
	pinned = false, -- the lock button: the preset can't be moved or turned
	rot = CFrame.new(),
	minimized = false,
	nudge = { 0, 0, 0 },
	rayCell = nil,
	tp = true,
	busy = false,
	windowOpen = false,
}

-- Kept in one table: Luau allows only 200 local variables at the top level.
local Smart = { gz = {} }

-- What has been found out about the game's tools. Kept while you stay in the server.
Smart.learned = env.SofiBuildSaverLearned or { invert = false }
env.SofiBuildSaverLearned = Smart.learned

-- A computer has a mouse and a keyboard.
function Smart.onPC()
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
end

-- A touch-screen laptop counts as a mouse until you actually touch it.
function Smart.usingMouse()
	return UserInputService.MouseEnabled and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
end

function Smart.clickWord()
	return Smart.usingMouse() and "Click" or "Tap"
end

local notify = function() end
local setStatus = function() end
local setProgress = function() end
local refreshLoadButtons = function() end
local refreshSaves = function() end
local overGui = false

local hasFS = type(writefile) == "function"
	and type(readfile) == "function"
	and type(isfile) == "function"
	and type(listfiles) == "function"
	and type(makefolder) == "function"
	and type(isfolder) == "function"

local memStore = env.SofiBuildSaverMem or {}
env.SofiBuildSaverMem = memStore

local FS = {}

function FS.ensure()
	if hasFS and not isfolder(CONFIG.FOLDER) then
		pcall(makefolder, CONFIG.FOLDER)
	end
end

function FS.path(name, ext)
	return CONFIG.FOLDER .. "/" .. name .. ext
end

function FS.write(name, ext, text)
	if hasFS then
		FS.ensure()
		writefile(FS.path(name, ext), text)
	else
		memStore[name .. ext] = text
	end
end

function FS.read(name, ext)
	if hasFS then
		local p = FS.path(name, ext)
		if isfile(p) then
			local ok, text = pcall(readfile, p)
			if ok and type(text) == "string" and #text > 0 then
				return text
			end
		end
		return nil
	end
	local t = memStore[name .. ext]
	if t and #t > 0 then
		return t
	end
	return nil
end

function FS.delete(name, ext)
	if hasFS then
		local p = FS.path(name, ext)
		if isfile(p) then
			if type(delfile) == "function" then
				pcall(delfile, p)
			else
				pcall(writefile, p, "")
			end
		end
	else
		memStore[name .. ext] = nil
	end
end

function FS.names()
	local out = {}
	if hasFS then
		FS.ensure()
		local ok, files = pcall(listfiles, CONFIG.FOLDER)
		if ok and type(files) == "table" then
			for _, f in ipairs(files) do
				local n = tostring(f):match("([^/\\]+)%.meta$")
				if n then
					out[#out + 1] = n
				end
			end
		end
	else
		for k in pairs(memStore) do
			local n = tostring(k):match("^(.*)%.meta$")
			if n then
				out[#out + 1] = n
			end
		end
	end
	return out
end

local function cleanName(s)
	s = tostring(s or ""):gsub("[^%w%s%._%-]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then
		s = "Build"
	end
	return string.sub(s, 1, 40)
end

function FS.uniqueName(base)
	local name, n = base, 1
	while FS.read(name, ".meta") do
		n = n + 1
		name = base .. "_" .. n
	end
	return name
end

local Settings = { autoMessage = true }
do
	local text = FS.read("settings", ".cfg")
	if text then
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		if ok and type(data) == "table" and data.autoMessage == false then
			Settings.autoMessage = false
		end
	end
end

local function saveSettings()
	pcall(function()
		FS.write("settings", ".cfg", HttpService:JSONEncode(Settings))
	end)
end

local function r3(v)
	return math.floor(v * 1000 + 0.5) / 1000
end

local function r4(v)
	return math.floor(v * 10000 + 0.5) / 10000
end

local function packColor(c)
	return math.floor(c.R * 255 + 0.5) * 65536 + math.floor(c.G * 255 + 0.5) * 256 + math.floor(c.B * 255 + 0.5)
end

local function unpackColor(n)
	return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local function snapColor(c)
	local ok, bc = pcall(function()
		return BrickColor.new(c)
	end)
	if ok and bc then
		return bc.Color
	end
	return c
end

local function colorClose(a, b)
	return math.abs(a.R - b.R) < 0.004 and math.abs(a.G - b.G) < 0.004 and math.abs(a.B - b.B) < 0.004
end

local MATERIAL_WORDS = {
	SmoothPlastic = { "smooth" }, Plastic = { "plastic" }, Slate = { "tiles", "slate", "stone" },
	Brick = { "bricks", "brick" }, WoodPlanks = { "planks" }, Ice = { "ice" }, Grass = { "grass" },
	Sand = { "sand" }, Snow = { "snow" }, Glass = { "glass" }, Wood = { "wood" },
	Cobblestone = { "stone", "cobblestone" }, Rock = { "stone", "rock" }, Pebble = { "pebble" },
	Marble = { "marble" }, Granite = { "granite", "stone" }, Metal = { "metal" }, DiamondPlate = { "steel", "diamondplate" },
	CorrodedMetal = { "rust", "corrodedmetal" }, Asphalt = { "asphalt" }, Concrete = { "concrete", "stone" },
	Pavement = { "pavement", "concrete" }, Fabric = { "fabric" }, Foil = { "foil" }, Neon = { "neon" },
}
-- Every word worth trying when the usual ones don't make the saved material.
local TRY_WORDS = {
	"stone", "concrete", "smooth", "plastic", "tiles", "tile", "bricks", "brick", "planks", "wood",
	"ice", "grass", "sand", "snow", "glass", "pebble", "marble", "granite", "metal", "steel",
	"rust", "slate", "cobblestone", "cobble", "rock", "diamond", "diamondplate", "corrodedmetal",
	"asphalt", "road", "pavement", "fabric", "cloth", "foil", "neon", "forcefield", "glacier",
	"leafygrass", "sandstone", "mud", "ground", "dirt", "limestone", "basalt", "salt", "lava",
	"crackedlava", "cardboard", "carpet", "leather", "plaster", "rubber", "roofshingles",
	"ceramictiles", "clayrooftiles",
}

-- paint word -> the material the game really gives it (saved, so it is only worked out once)
local wordPaints = {}
do
	local text = FS.read("materials", ".cfg")
	if text then
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		if ok and type(data) == "table" then
			wordPaints = data
		end
	end
end

local function matEnum(name)
	local ok, e = pcall(function()
		return Enum.Material[name]
	end)
	if ok then
		return e
	end
	return nil
end

function Smart.learnWord(word, enumName)
	if wordPaints[word] == enumName then
		return
	end
	wordPaints[word] = enumName
	print("[BuildSaver] paint word '" .. word .. "' makes " .. enumName)
	pcall(function()
		FS.write("materials", ".cfg", HttpService:JSONEncode(wordPaints))
	end)
end

function Smart.wordFor(enumName)
	for word, made in pairs(wordPaints) do
		if made == enumName then
			return word
		end
	end
	return nil
end

-- The words to try for a material, best first.
function Smart.materialWords(enumName)
	if not enumName then
		return { "plastic" }
	end
	local out, seen = {}, {}
	local function add(word)
		-- skip words already known to make something else
		if word and not seen[word] and (wordPaints[word] == nil or wordPaints[word] == enumName) then
			seen[word] = true
			out[#out + 1] = word
		end
	end
	add(Smart.wordFor(enumName))
	for _, w in ipairs(MATERIAL_WORDS[enumName] or {}) do
		add(w)
	end
	add(string.lower(enumName))
	for _, w in ipairs(TRY_WORDS) do
		add(w)
	end
	if #out == 0 then
		out[1] = "plastic"
	end
	return out
end

local function matWord(enumName)
	return Smart.materialWords(enumName)[1]
end

local function bricksRoot()
	return workspace:FindFirstChild("Bricks")
end

local function partsIn(inst, out)
	if inst:IsA("BasePart") then
		out[#out + 1] = inst
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			out[#out + 1] = d
		end
	end
end

local OWNER_KEYS = {
	"Owner", "owner", "OwnerName", "OwnerId", "Creator", "creator", "CreatorName", "CreatorId",
	"Player", "PlayerName", "Builder", "UserId", "Placer", "PlacedBy",
}

local function readOwnerKey(inst, k)
	local a = inst:GetAttribute(k)
	if a ~= nil then
		return a
	end
	local c = inst:FindFirstChild(k)
	if c and c:IsA("ValueBase") then
		return c.Value
	end
	return nil
end

local function findOwnerKey(sample)
	local keys = {}
	for _, k in ipairs(OWNER_KEYS) do
		keys[#keys + 1] = k
	end
	local first = sample[1]
	if first then
		for name in pairs(first:GetAttributes()) do
			local l = string.lower(name)
			if l:find("owner") or l:find("creator") or l:find("player") or l:find("builder") or l:find("user") then
				keys[#keys + 1] = name
			end
		end
		for _, ch in ipairs(first:GetChildren()) do
			if ch:IsA("ValueBase") then
				local l = string.lower(ch.Name)
				if l:find("owner") or l:find("creator") or l:find("player") or l:find("builder") then
					keys[#keys + 1] = ch.Name
				end
			end
		end
	end
	local best, bestN = nil, 0
	for _, k in ipairs(keys) do
		local n = 0
		for _, inst in ipairs(sample) do
			if readOwnerKey(inst, k) ~= nil then
				n = n + 1
			end
		end
		if n > bestN then
			best, bestN = k, n
		end
	end
	return best
end

local function resolvePlayer(v)
	local t = typeof(v)
	if t == "Instance" then
		if v:IsA("Player") then
			return v
		end
		if v:IsA("Model") then
			return Players:GetPlayerFromCharacter(v)
		end
		return nil
	end
	if t == "number" then
		return Players:GetPlayerByUserId(v)
	end
	if t == "string" and v ~= "" then
		local direct = Players:FindFirstChild(v)
		if direct and direct:IsA("Player") then
			return direct
		end
		local lv = string.lower(v)
		for _, pl in ipairs(Players:GetPlayers()) do
			if string.lower(pl.Name) == lv or string.lower(pl.DisplayName) == lv or tostring(pl.UserId) == v then
				return pl
			end
		end
	end
	return nil
end

local GENERIC_NAMES = { Brick = true, Part = true, Model = true, Folder = true, Bricks = true }

local function scanBuilds()
	local root = bricksRoot()
	if not root then
		return nil, "workspace.Bricks wasn't found in this game."
	end
	local groups, byKey = {}, {}
	local function group(k, label, plr)
		local g = byKey[k]
		if not g then
			g = { key = k, label = label, player = plr, userId = plr and plr.UserId or nil, parts = {} }
			byKey[k] = g
			groups[#groups + 1] = g
		end
		return g
	end

	local all, flat = {}, {}
	local method = "containers"
	local n = 0
	for _, child in ipairs(root:GetChildren()) do
		local plr = resolvePlayer(child.Name)
		local isContainer = (not child:IsA("BasePart"))
			and (plr ~= nil or (#child:GetChildren() > 3 and not GENERIC_NAMES[child.Name]))
		if isContainer then
			local g = group(plr and ("u" .. plr.UserId) or ("n:" .. child.Name), plr and plr.Name or child.Name, plr)
			partsIn(child, g.parts)
		else
			local item = { inst = child, parts = {} }
			partsIn(child, item.parts)
			if #item.parts > 0 then
				flat[#flat + 1] = item
			end
		end
		n = n + 1
		if n % CONFIG.SCAN_YIELD == 0 then
			task.wait()
		end
	end

	if #flat > 0 then
		local sample = {}
		for i = 1, math.min(#flat, 30) do
			sample[#sample + 1] = flat[i].inst
		end
		local okey = findOwnerKey(sample)
		method = okey and ("owner tag '" .. okey .. "'") or "no owner info"
		for i, item in ipairs(flat) do
			local v = okey and readOwnerKey(item.inst, okey) or nil
			local plr = v ~= nil and resolvePlayer(v) or nil
			local g
			if plr then
				g = group("u" .. plr.UserId, plr.Name, plr)
			elseif v ~= nil then
				g = group("n:" .. tostring(v), tostring(v), nil)
			else
				g = group("unknown", "Unknown owner", nil)
			end
			for _, p in ipairs(item.parts) do
				g.parts[#g.parts + 1] = p
			end
			if i % CONFIG.SCAN_YIELD == 0 then
				task.wait()
			end
		end
	end

	for _, g in ipairs(groups) do
		for _, p in ipairs(g.parts) do
			all[#all + 1] = p
		end
	end

	table.sort(groups, function(a, b)
		local la = a.player == player
		local lb = b.player == player
		if la ~= lb then
			return la
		end
		return string.lower(a.label) < string.lower(b.label)
	end)
	return { groups = groups, all = all, method = method }
end

local function boundsOf(parts)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(parts) do
		if p.Parent then
			local h = p.Size / 2
			local pos = p.Position
			minV = Vector3.new(math.min(minV.X, pos.X - h.X), math.min(minV.Y, pos.Y - h.Y), math.min(minV.Z, pos.Z - h.Z))
			maxV = Vector3.new(math.max(maxV.X, pos.X + h.X), math.max(maxV.Y, pos.Y + h.Y), math.max(maxV.Z, pos.Z + h.Z))
		end
	end
	if minV.X == math.huge then
		return Vector3.zero, Vector3.zero
	end
	return minV, maxV
end

local PART_PROPS = {
	"Anchored", "CanTouch", "CanQuery", "CastShadow", "Massless", "Locked", "MaterialVariant",
	"TopSurface", "BottomSurface", "LeftSurface", "RightSurface", "FrontSurface", "BackSurface",
}

local LIGHT = { "Brightness", "Color", "Range", "Shadows", "Enabled", "Angle", "Face" }
local CHILD_PROPS = {
	PointLight = LIGHT, SpotLight = LIGHT, SurfaceLight = LIGHT,
	Fire = { "Color", "SecondaryColor", "Size", "Heat", "Enabled" },
	Smoke = { "Color", "Size", "Opacity", "RiseVelocity", "Enabled" },
	Sparkles = { "SparkleColor", "Enabled" },
	ParticleEmitter = { "Texture", "Rate", "Enabled" },
	SurfaceGui = { "Face", "Enabled" },
	BillboardGui = { "Size", "Enabled" },
	TextLabel = { "Text", "TextColor3", "BackgroundColor3", "BackgroundTransparency", "Font", "TextSize", "TextScaled" },
	TextBox = { "Text", "TextColor3" },
	ImageLabel = { "Image", "ImageColor3" },
	Sound = { "SoundId", "Volume", "Looped", "Playing" },
}
local defaultPart = nil

local function encodeValue(v)
	local t = typeof(v)
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return tostring(v)
		end
		return v
	elseif t == "string" or t == "boolean" then
		return v
	elseif t == "Color3" then
		return { "Color3", v.R, v.G, v.B }
	elseif t == "Vector3" then
		return { "Vector3", v.X, v.Y, v.Z }
	elseif t == "Vector2" then
		return { "Vector2", v.X, v.Y }
	end
	return { t, tostring(v) }
end

local function readProp(inst, name)
	local ok, v = pcall(function()
		return inst[name]
	end)
	if ok then
		return v
	end
	return nil
end

local function serializePart(p)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
	local col = p.Color
	local d = {
		c = p.ClassName,
		s = { p.Size.X, p.Size.Y, p.Size.Z },
		p = { x, y, z },
		col = packColor(col),
		c3 = { col.R, col.G, col.B },
		m = p.Material.Name,
		cc = p.CanCollide,
	}
	local function off(v)
		return math.abs(v) > 0.00001
	end
	if off(r00 - 1) or off(r11 - 1) or off(r22 - 1) or off(r01) or off(r02) or off(r10) or off(r12) or off(r20) or off(r21) then
		d.r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 }
	end
	if p.Transparency ~= 0 then
		d.t = p.Transparency
	end
	if p.Reflectance ~= 0 then
		d.rf = p.Reflectance
	end
	if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
		d.sh = p.Shape.Name
	end
	if p.Name ~= "Brick" then
		d.n = p.Name
	end

	defaultPart = defaultPart or Instance.new("Part")
	for _, name in ipairs(PART_PROPS) do
		local v = readProp(p, name)
		if v ~= nil and v ~= readProp(defaultPart, name) then
			d.pp = d.pp or {}
			d.pp[name] = encodeValue(v)
		end
	end
	local okA, attrs = pcall(function()
		return p:GetAttributes()
	end)
	if okA and attrs then
		for name, v in pairs(attrs) do
			d.at = d.at or {}
			d.at[name] = encodeValue(v)
		end
	end
	local okT, tags = pcall(function()
		return p:GetTags()
	end)
	if okT and tags and #tags > 0 then
		d.tg = tags
	end

	for _, ch in ipairs(p:GetDescendants()) do
		local direct = ch.Parent == p
		if direct and ch:IsA("SpecialMesh") then
			d.ex = d.ex or {}
			d.ex[#d.ex + 1] = {
				k = "Mesh", mt = ch.MeshType.Name, id = ch.MeshId, tx = ch.TextureId,
				sc = { ch.Scale.X, ch.Scale.Y, ch.Scale.Z },
				off = { ch.Offset.X, ch.Offset.Y, ch.Offset.Z },
			}
		elseif direct and ch:IsA("Decal") then
			local e = { k = ch.ClassName, id = ch.Texture, f = ch.Face.Name, t = ch.Transparency, col = packColor(ch.Color3) }
			if ch:IsA("Texture") then
				e.su, e.sv = ch.StudsPerTileU, ch.StudsPerTileV
			end
			d.ex = d.ex or {}
			d.ex[#d.ex + 1] = e
		elseif not ch:IsA("BasePart") then
			local e = { k = ch.ClassName, n = ch.Name }
			if not direct then
				e.up = ch.Parent.Name
			end
			if ch:IsA("ValueBase") then
				e.v = encodeValue(ch.Value)
			end
			for _, name in ipairs(CHILD_PROPS[ch.ClassName] or {}) do
				local v = readProp(ch, name)
				if v ~= nil then
					e[name] = encodeValue(v)
				end
			end
			d.x = d.x or {}
			d.x[#d.x + 1] = e
		end
	end
	return d
end

local function hasExtra(b)
	if b.t or b.rf or b.sh or b.ex or b.c == "WedgePart" or b.c == "CornerWedgePart" or b.c == "TrussPart" then
		return true
	end
	for _, e in ipairs(b.x or {}) do
		if CHILD_PROPS[e.k] then
			return true
		end
	end
	for _, v in ipairs(b.r or {}) do
		local a = math.abs(v)
		if a > 0.001 and math.abs(a - 1) > 0.001 then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- telling signs apart
function Smart.signName(name)
	local n = string.lower(tostring(name))
	return n == "sign" or n == "signpost" or n == "signboard" or n == "sign post" or n == "sign board"
		or n:match("^sign[%s_%-]*%d+$") ~= nil
end

-- The part or model that is the whole sign, or nil for an ordinary brick.
function Smart.signOwner(p)
	local root = bricksRoot()
	local a = p
	while a and a ~= root and a ~= workspace do
		-- a player's own folder is skipped, whatever the player is called
		local container = a.Parent == root and (a:IsA("Folder") or resolvePlayer(a.Name) ~= nil)
		if not container and Smart.signName(a.Name) then
			return a
		end
		a = a.Parent
	end
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextBox") then
			local m = p.Parent
			if m and m:IsA("Model") and #m:GetChildren() <= 6 and resolvePlayer(m.Name) == nil then
				return m
			end
			return p
		end
	end
	return nil
end

-- The same question for a brick in a save file (also works on older saves).
function Smart.isSignData(b)
	if b.sg or (b.n and Smart.signName(b.n)) then
		return true
	end
	for _, e in ipairs(b.x or {}) do
		if e.k == "TextLabel" or e.k == "TextBox" then
			return true
		end
	end
	return false
end

function Smart.signText(b)
	for _, e in ipairs(b.x or {}) do
		if (e.k == "TextLabel" or e.k == "TextBox") and type(e.Text) == "string" and e.Text ~= "" then
			return e.Text
		end
	end
	return nil
end

local function serializeParts(parts, progress)
	local list, signs, signCount = {}, {}, 0
	for i, p in ipairs(parts) do
		if p.Parent then
			local d = serializePart(p)
			local owner = Smart.signOwner(p)
			if owner then
				if not signs[owner] then
					signCount = signCount + 1
					signs[owner] = signCount
				end
				d.sg = signs[owner] -- parts with the same number are one sign
			end
			list[#list + 1] = d
		end
		if i % CONFIG.SCAN_YIELD == 0 then
			if progress then
				progress(i / #parts)
			end
			task.wait()
		end
	end
	return list, signCount
end

local Library = {}

function Library.save(name, parts, src, progress)
	local bricks, signs = serializeParts(parts, progress)
	if #bricks == 0 then
		return nil, "There are no bricks to save."
	end
	local saved, count, bytes = Library.store(name, bricks, src)
	return saved, count, bytes, saved and signs
end

-- Writes a list of bricks to disk under this name.
function Library.store(name, bricks, src)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, b in ipairs(bricks) do
		local hx, hy, hz = b.s[1] / 2, b.s[2] / 2, b.s[3] / 2
		minV = Vector3.new(math.min(minV.X, b.p[1] - hx), math.min(minV.Y, b.p[2] - hy), math.min(minV.Z, b.p[3] - hz))
		maxV = Vector3.new(math.max(maxV.X, b.p[1] + hx), math.max(maxV.Y, b.p[2] + hy), math.max(maxV.Z, b.p[3] + hz))
	end
	local size = { r3(maxV.X - minV.X), r3(maxV.Y - minV.Y), r3(maxV.Z - minV.Z) }
	local data = {
		v = 2, name = name, src = src, date = os.time(), place = game.PlaceId,
		grid = G, count = #bricks, size = size, bricks = bricks,
	}
	local ok, json = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if not ok then
		return nil, "Couldn't encode the build: " .. tostring(json)
	end
	local wok, werr = pcall(FS.write, name, ".json", json)
	if not wok then
		return nil, "Couldn't write the file: " .. tostring(werr)
	end
	local rok, back = pcall(function()
		return HttpService:JSONDecode(FS.read(name, ".json"))
	end)
	if not (rok and type(back) == "table" and type(back.bricks) == "table" and #back.bricks == #bricks) then
		return nil, "The file didn't read back completely. Please save again."
	end
	local meta = { name = name, src = src, date = data.date, count = #bricks, size = size }
	FS.write(name, ".meta", HttpService:JSONEncode(meta))
	return name, #bricks, #json
end

function Library.list()
	local out = {}
	for _, name in ipairs(FS.names()) do
		local text = FS.read(name, ".meta")
		if text then
			local ok, meta = pcall(function()
				return HttpService:JSONDecode(text)
			end)
			if ok and type(meta) == "table" and meta.count then
				meta.name = name
				out[#out + 1] = meta
			end
		end
	end
	table.sort(out, function(a, b)
		return (a.date or 0) > (b.date or 0)
	end)
	return out
end

function Library.load(name)
	local text = FS.read(name, ".json")
	if not text then
		return nil, "The file for '" .. name .. "' is missing."
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if not ok or type(data) ~= "table" or type(data.bricks) ~= "table" then
		return nil, "That save is damaged."
	end
	return data
end

function Library.delete(name)
	FS.delete(name, ".json")
	FS.delete(name, ".meta")
end

---------------------------------------------------------------- rename, share, add
Library.SHARE = CONFIG.FOLDER .. "/share"

function Library.rename(old, new)
	new = cleanName(new)
	if new == old then
		return old
	end
	local json, metaText = FS.read(old, ".json"), FS.read(old, ".meta")
	if not json or not metaText then
		return nil, "The file for '" .. old .. "' is missing."
	end
	-- phones and Windows often treat "House" and "house" as the same file
	local sameFile = string.lower(new) == string.lower(old)
	if not sameFile then
		new = FS.uniqueName(new)
	end
	local ok, newJson, newMeta = pcall(function()
		local data, meta = HttpService:JSONDecode(json), HttpService:JSONDecode(metaText)
		data.name, meta.name = new, new
		return HttpService:JSONEncode(data), HttpService:JSONEncode(meta)
	end)
	if not ok then
		return nil, "That save is damaged."
	end
	if sameFile then
		Library.delete(old)
	end
	local wrote = pcall(function()
		FS.write(new, ".json", newJson)
		FS.write(new, ".meta", newMeta)
	end)
	if not wrote or FS.read(new, ".json") ~= newJson then
		Library.delete(new)
		pcall(FS.write, old, ".json", json) -- put the old one back
		pcall(FS.write, old, ".meta", metaText)
		return nil, "Couldn't write the renamed file."
	end
	if not sameFile then
		Library.delete(old)
	end
	return new
end

-- A compact copy for sharing: each kind of brick is written once, then only the positions.
function Library.pack(data)
	local styles, seen, list = {}, {}, {}
	for i, b in ipairs(data.bricks) do
		local style = {}
		for k, v in pairs(b) do
			if k ~= "p" and k ~= "at" and k ~= "tg" and k ~= "pp" then -- not used when loading
				style[k] = v
			end
		end
		for _, k in ipairs({ "s", "c3", "r" }) do
			if style[k] then
				local short = {}
				for j, v in ipairs(style[k]) do
					short[j] = r4(v)
				end
				style[k] = short
			end
		end
		local id = HttpService:JSONEncode(style)
		local n = seen[id]
		if not n then
			styles[#styles + 1] = style
			n = #styles
			seen[id] = n
		end
		local m = #list
		list[m + 1], list[m + 2], list[m + 3], list[m + 4] = n, r4(b.p[1]), r4(b.p[2]), r4(b.p[3])
		if i % 1000 == 0 then
			task.wait()
		end
	end
	return HttpService:JSONEncode({ buildsaver = 1, name = data.name, styles = styles, list = list })
end

function Library.unpack(data)
	if type(data.bricks) == "table" then
		return data.bricks -- a plain save file
	end
	if type(data.styles) ~= "table" or type(data.list) ~= "table" or #data.list % 4 ~= 0 then
		return nil
	end
	local bricks = {}
	for i = 1, #data.list, 4 do
		local style = data.styles[data.list[i]]
		if type(style) ~= "table" then
			return nil
		end
		local b = {}
		for k, v in pairs(style) do
			b[k] = v
		end
		b.p = { data.list[i + 1], data.list[i + 2], data.list[i + 3] }
		bricks[#bricks + 1] = b
		if #bricks % 2000 == 0 then
			task.wait()
		end
	end
	return bricks
end

-- A shared build comes from someone else, so every brick is checked before it is kept.
function Library.goodBrick(b)
	local function nums(t, n)
		if type(t) ~= "table" then
			return false
		end
		for i = 1, n do
			local v = t[i]
			if type(v) ~= "number" or v ~= v or math.abs(v) > 1000000 then
				return false
			end
		end
		return true
	end
	if type(b) ~= "table" or not nums(b.s, 3) or not nums(b.p, 3) then
		return false
	end
	for i = 1, 3 do
		if b.s[i] <= 0 or b.s[i] > 2048 then
			return false
		end
	end
	if (b.r ~= nil and not nums(b.r, 9)) or (b.c3 ~= nil and not nums(b.c3, 3)) then
		return false
	end
	for k, kind in pairs({ col = "number", m = "string", n = "string", c = "string", sh = "string", x = "table" }) do
		if b[k] ~= nil and type(b[k]) ~= kind then
			return false
		end
	end
	for _, e in ipairs(b.x or {}) do
		if type(e) ~= "table" or type(e.k) ~= "string" then
			return false
		end
	end
	return true
end

function Library.export(name)
	local data, err = Library.load(name)
	if not data then
		return nil, err
	end
	data.name = name
	local ok, text = pcall(Library.pack, data)
	if not ok then
		return nil, "That save is damaged."
	end
	return text
end

function Library.import(text)
	text = tostring(text or "")
	local first = string.find(text, "{", 1, true)
	local last = string.match(text, "^.*()}")
	if not first or not last then
		return nil, "That isn't a shared build."
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(string.sub(text, first, last))
	end)
	if not ok or type(data) ~= "table" then
		return nil, "The shared build is cut off or damaged. For a big build, use the file."
	end
	local bricks = Library.unpack(data)
	if not bricks or #bricks == 0 or #bricks > 200000 then
		return nil, "That isn't a shared build."
	end
	for _, b in ipairs(bricks) do
		if not Library.goodBrick(b) then
			return nil, "That shared build has broken bricks in it."
		end
	end
	local name = FS.uniqueName(cleanName(type(data.name) == "string" and data.name or "Shared build"))
	return Library.store(name, bricks, "Shared")
end

function Library.shareFolder()
	FS.ensure()
	if not isfolder(Library.SHARE) then
		makefolder(Library.SHARE)
	end
end

function Library.saveShare(name)
	if not hasFS then
		return nil, "Your executor has no file functions."
	end
	local text, err = Library.export(name)
	if not text then
		return nil, err
	end
	local path = Library.SHARE .. "/" .. name .. ".txt"
	local ok = pcall(function()
		Library.shareFolder()
		writefile(path, text)
	end)
	if not ok then
		return nil, "Couldn't write the file."
	end
	return path
end

function Library.shareFiles()
	local out = {}
	if not hasFS then
		return out
	end
	pcall(function()
		Library.shareFolder()
		for _, f in ipairs(listfiles(Library.SHARE)) do
			local file = tostring(f):match("([^/\\]+)$")
			local lower = file and string.lower(file)
			if lower and (lower:match("%.txt$") or lower:match("%.json$")) then
				out[#out + 1] = { name = file, path = Library.SHARE .. "/" .. file }
			end
		end
	end)
	table.sort(out, function(a, b)
		return string.lower(a.name) < string.lower(b.name)
	end)
	return out
end

local function rotXZ(x, z, yaw)
	for _ = 1, yaw do
		x, z = -z, x
	end
	return x, z
end

local function prepareBuild(data)
	local items = {}
	local N = #data.bricks
	local minCx, minCy = math.huge, math.huge
	local maxCx, minCz, maxCz = -math.huge, math.huge, -math.huge
	local perLayer = {}
	for i, b in ipairs(data.bricks) do

		local sx, sy, sz = b.s[1], b.s[2], b.s[3]
		local ex, ey, ez = sx, sy, sz
		if b.r then
			local r = b.r
			ex = math.abs(r[1]) * sx + math.abs(r[2]) * sy + math.abs(r[3]) * sz
			ey = math.abs(r[4]) * sx + math.abs(r[5]) * sy + math.abs(r[6]) * sz
			ez = math.abs(r[7]) * sx + math.abs(r[8]) * sy + math.abs(r[9]) * sz
		end
		local cx = math.floor(b.p[1] / G)
		local cz = math.floor(b.p[3] / G)
		local cy = math.floor((b.p[2] - ey / 2 + 0.05) / G)
		items[i] = { b = b, cx = cx, cy = cy, cz = cz, ext = { ex, ey, ez } }
		minCx, minCz = math.min(minCx, cx), math.min(minCz, cz)
		maxCx, maxCz = math.max(maxCx, cx), math.max(maxCz, cz)
		minCy = math.min(minCy, cy)
		perLayer[cy] = (perLayer[cy] or 0) + 1
		if i % 3000 == 0 then
			task.wait()
		end
	end

	local ys = {}
	for cy in pairs(perLayer) do
		ys[#ys + 1] = cy
	end
	table.sort(ys)
	local need = math.min(N, math.max(3, math.floor(N * 0.002)))
	local baseCy = minCy
	for _, cy in ipairs(ys) do
		if perLayer[cy] >= need then
			baseCy = cy
			break
		end
	end
	local bx, bz = math.floor((minCx + maxCx) / 2), math.floor((minCz + maxCz) / 2)
	local prep = { data = data, items = items, bx = bx, by = baseCy, bz = bz, name = data.name }
	prep.minCx, prep.maxCx, prep.minCz, prep.maxCz = minCx, maxCx, minCz, maxCz
	prep.cellsX, prep.cellsZ = maxCx - minCx + 1, maxCz - minCz + 1
	return prep
end

---------------------------------------------------------------- turning the preset
-- state.rot is a pure rotation made of quarter turns around the world axes.
function Smart.turnSize(rot, e)
	local a, b, c = rot.RightVector * e[1], rot.UpVector * e[2], rot.LookVector * e[3]
	return Vector3.new(
		math.abs(a.X) + math.abs(b.X) + math.abs(c.X),
		math.abs(a.Y) + math.abs(b.Y) + math.abs(c.Y),
		math.abs(a.Z) + math.abs(b.Z) + math.abs(c.Z)
	)
end

function Smart.snapRot(cf)
	local v = { cf:GetComponents() }
	for i = 4, 12 do
		v[i] = math.floor(v[i] + 0.5)
	end
	return CFrame.new(0, 0, 0, v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11], v[12])
end

function Smart.rotKey(rot)
	local v = { rot:GetComponents() }
	for i = 1, 12 do
		v[i] = math.floor(v[i] + 0.5)
	end
	return table.concat(v, ",")
end

-- Where a saved brick sits, measured from the middle of the build's base cell.
function Smart.savedOffset(prep, b)
	return Vector3.new(b.p[1] - (prep.bx + 0.5) * G, b.p[2] - (prep.by + 0.5) * G, b.p[3] - (prep.bz + 0.5) * G)
end

-- A build tipped on its side or upside down is raised so it still sits on the ground.
function Smart.lift(prep, rot)
	if rot.UpVector.Y > 0.5 then
		return 0
	end
	prep.lifts = prep.lifts or {}
	local k = Smart.rotKey(rot)
	if not prep.lifts[k] then
		local low = math.huge
		for _, it in ipairs(prep.items) do
			local y = (rot * Smart.savedOffset(prep, it.b)).Y - Smart.turnSize(rot, it.ext).Y / 2
			low = math.min(low, y)
		end
		prep.lifts[k] = -math.floor((low + G / 2 + 0.05) / G) * G
	end
	return prep.lifts[k]
end

function Smart.placement(prep, ox, oy, oz, rot)
	return CFrame.new((ox + 0.5) * G, (oy + 0.5) * G + Smart.lift(prep, rot), (oz + 0.5) * G) * rot
end

local function buildCells(prep, ox, oy, oz, rot)
	local cells = {}
	local origin = Smart.placement(prep, ox, oy, oz, rot)
	for i, it in ipairs(prep.items) do
		local b = it.b
		local color = b.c3 and Color3.new(b.c3[1], b.c3[2], b.c3[3]) or unpackColor(b.col or 0)
		local matName = b.m
		cells[i] = {
			tpos = origin:PointToWorldSpace(Smart.savedOffset(prep, b)),
			tsize = Smart.turnSize(rot, it.ext),
			color = color,
			snapped = snapColor(color),
			matName = matName,
			matEnum = matName and matEnum(matName) or nil,
			collide = b.cc,
			extra = hasExtra(b),
			sign = Smart.isSignData(b),
			sg = b.sg,
			text = Smart.signText(b),
		}
		if i % 2000 == 0 then
			task.wait()
		end
	end
	return cells
end

local ghostFolder = make("Folder", { Name = "SofiBuildSaverGhost" }, workspace)
local hlFolder = make("Folder", { Name = "SofiBuildSaverSelect" }, workspace)

local function key(x, y, z)
	return (x + 0) .. "," .. (y + 0) .. "," .. (z + 0)
end

local function cellOf(pos)
	return math.floor(pos.X / G), math.floor(pos.Y / G), math.floor(pos.Z / G)
end

local function cellCenter(ix, iy, iz)
	return Vector3.new((ix + 0.5) * G, (iy + 0.5) * G, (iz + 0.5) * G)
end

local function getRoot()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart"), ch
end

local function getHumanoid()
	local ch = player.Character
	return ch and ch:FindFirstChildOfClass("Humanoid"), ch
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function setFilter()
	rayParams.FilterDescendantsInstances = { ghostFolder, hlFolder, player.Character }
end

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

local function brickAtCell(ix, iy, iz)
	local root = bricksRoot()
	if not root then
		return nil
	end
	overlapParams.FilterDescendantsInstances = { root }
	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(cellCenter(ix, iy, iz)),
		Vector3.new(G * 0.4, G * 0.4, G * 0.4),
		overlapParams
	)
	return parts[1]
end

local function brickPosition(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("Model") then
		local ok, cf = pcall(function()
			return inst:GetPivot()
		end)
		if ok then
			return cf.Position
		end
	end
	return nil
end

local function brickTopHit(brick)
	local pos = brickPosition(brick)
	if not pos then
		return nil
	end
	local half = G / 2
	if brick:IsA("BasePart") then
		half = brick.Size.Y / 2
	end
	return pos + Vector3.new(0, half, 0)
end

local function findIn(container, toolName)
	if not container then
		return nil
	end
	local t = container:FindFirstChild(toolName)
	local s = t and t:FindFirstChild("Script")
	local e = s and s:FindFirstChild("Event")
	if e and e:IsA("RemoteEvent") then
		return e
	end
	return nil
end

local function getToolRemote(toolName)
	return findIn(player:FindFirstChildOfClass("Backpack"), toolName) or findIn(player.Character, toolName)
end

local function equipTool(name)
	local hum, ch = getHumanoid()
	if not hum then
		return false
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	local t = (bp and bp:FindFirstChild(name)) or (ch and ch:FindFirstChild(name))
	if not (t and t:IsA("Tool")) then
		return false
	end
	if t.Parent ~= ch then
		pcall(function()
			hum:EquipTool(t)
		end)
		task.wait(0.25)
	end
	return true
end

local function detectPaintMode()
	if not CONFIG.AUTO_DETECT or type(decompile) ~= "function" then
		return
	end
	for _, container in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
		local t = container and container:FindFirstChild("Paint")
		if t then
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("LuaSourceContainer") then
					local ok, src = pcall(decompile, d)
					if ok and type(src) == "string" then
						local m = src:match('"(both[^"]*)"') or src:match("'(both[^']*)'")
						if m and m ~= "" then
							CONFIG.PAINT_MODE = m
							return
						end
					end
				end
			end
			return
		end
	end
end

local currentJob = nil
local mover = { holding = false, pos = nil, target = nil, origin = nil, root = nil, conn = nil, noclip = nil, saved = nil, speed = CONFIG.MOVE_SPEED, catchUp = false }

local function releaseHold()
	if mover.conn then
		mover.conn:Disconnect()
		mover.conn = nil
	end
	if mover.noclip then
		mover.noclip:Disconnect()
		mover.noclip = nil
	end
	for p, v in pairs(mover.saved or {}) do
		if p.Parent then
			p.CanCollide = v
		end
	end
	mover.pos, mover.target, mover.root, mover.saved, mover.holding = nil, nil, nil, nil, false
end

local function holdStart(root, ch)
	mover.root = root
	mover.origin = root.CFrame
	mover.pos = root.Position
	mover.target = root.Position
	mover.saved = {}
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") then
			mover.saved[p] = p.CanCollide
		end
	end

	mover.noclip = RunService.Stepped:Connect(function()
		for p in pairs(mover.saved or {}) do
			p.CanCollide = false
		end
	end)
	mover.conn = RunService.Heartbeat:Connect(function(dt)
		if getRoot() ~= mover.root then
			releaseHold()
			return
		end
		local delta = mover.target - mover.pos
		local step = (mover.catchUp and CONFIG.MOVE_SPEED or mover.speed) * dt
		if delta.Magnitude <= step then
			mover.pos = mover.target
		else
			mover.pos = mover.pos + delta.Unit * step
		end
		local rot = mover.origin - mover.origin.Position
		mover.root.CFrame = CFrame.new(mover.pos) * rot
		mover.root.AssemblyLinearVelocity = Vector3.zero
		mover.root.AssemblyAngularVelocity = Vector3.zero
	end)
	mover.holding = true
end

function mover.moveTo(pos)
	local root, ch = getRoot()
	if not root then
		return false
	end
	if not mover.holding then
		holdStart(root, ch)
	end
	mover.target = pos
	if (pos - mover.pos).Magnitude > CONFIG.TP_DISTANCE then
		mover.pos = pos
		root.CFrame = CFrame.new(pos) * (mover.origin - mover.origin.Position)
		task.wait(CONFIG.TP_SETTLE)
	end
	return true
end

local function glideUntil(done)
	while mover.holding and (mover.target - mover.pos).Magnitude > 0.1 and not done() do
		RunService.Heartbeat:Wait()
	end
end

function mover.finish(goBack)
	if not mover.holding then
		return
	end
	mover.speed = CONFIG.MOVE_SPEED
	if goBack and mover.moveTo(mover.origin.Position) then
		glideUntil(function()
			return false
		end)
	end
	releaseHold()
end

function mover.abort()
	if not mover.holding then
		return
	end
	local root = getRoot()
	if root and mover.origin then
		root.CFrame = mover.origin
	end
	releaseHold()
end

local function reachNow()
	return (currentJob and currentJob.reach) or CONFIG.RANGE_SAFE
end

local function distTo(pos)
	local root = getRoot()
	return root and (root.Position - pos).Magnitude
end

local function ensureRange(pos, standAt, safe)
	safe = safe or reachNow()
	local root = getRoot()
	if not root or (currentJob and currentJob.cancelled and not currentJob.cleaning) then
		return
	end
	if not state.tp then
		releaseHold()
		return
	end
	if not mover.holding and (root.Position - pos).Magnitude <= safe then
		return
	end

	local stand = standAt or (currentJob and currentJob.standAt) or pos
	local lead = stand - pos
	if lead.Magnitude > safe * 0.4 then
		stand = pos + lead.Unit * (safe * 0.4)
	end
	local hover = math.min(CONFIG.HOVER, math.max(2, safe * 0.5))
	if not mover.moveTo(stand + Vector3.new(0, hover, 0)) then
		return
	end

	mover.catchUp = true
	glideUntil(function()
		return (mover.pos - pos).Magnitude <= safe * 0.7
	end)
	mover.catchUp = false
end

local Hl = { token = 0, light = nil }

local function overlayPart(size, cf, color, transparency)
	return make("Part", {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Locked = true,
		Material = Enum.Material.Neon,
		Transparency = transparency or 0.5,
		Color = color or C.select,
		Size = size,
		CFrame = cf,
	})
end

function Hl.clear()
	Hl.token = Hl.token + 1
	Hl.light = nil
	hlFolder:ClearAllChildren()
end

function Hl.show(g)
	Hl.clear()
	if not state.highlight or not g or #g.parts == 0 then
		return
	end
	local token = Hl.token
	local model = make("Model", { Name = "Selection" })
	local parts = g.parts
	if #parts > CONFIG.HIGHLIGHT_MAX_PARTS then
		local minV, maxV = boundsOf(parts)
		overlayPart(maxV - minV + Vector3.new(0.8, 0.8, 0.8), CFrame.new((minV + maxV) / 2), C.select, 0.6).Parent = model
	else
		for i, p in ipairs(parts) do
			if token ~= Hl.token then
				model:Destroy()
				return
			end
			if p.Parent then
				overlayPart(p.Size + Vector3.new(0.3, 0.3, 0.3), p.CFrame, C.select, 0.5).Parent = model
			end
			if i % 250 == 0 then
				task.wait()
			end
		end
	end
	if token ~= Hl.token then
		model:Destroy()
		return
	end

	local light = make("Highlight", {
		Adornee = model,
		FillColor = C.select,
		FillTransparency = 0.45,
		OutlineColor = Color3.new(1, 1, 1),
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, model)
	model.Parent = hlFolder
	Hl.light = light
end

local Ghost = { model = nil, parts = {}, rels = {}, box = nil, boxRel = nil, foot = nil, light = nil }

local function ghostPart(b)
	local class = (b.c == "WedgePart" or b.c == "CornerWedgePart") and b.c or "Part"
	local p = make(class, {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Locked = true,
		Material = Enum.Material.Neon,
		Transparency = 0.4,
	})
	if class == "Part" and b.sh then
		local ok, e = pcall(function()
			return Enum.PartType[b.sh]
		end)
		if ok and e then
			p.Shape = e
		end
	end
	p.Size = Vector3.new(math.max(b.s[1], 0.1), math.max(b.s[2], 0.1), math.max(b.s[3], 0.1))
	p.Color = unpackColor(b.col or 0)
	return p
end

function Ghost.clear()
	if Ghost.model then
		Ghost.model:Destroy()
	end
	Ghost.model, Ghost.parts, Ghost.rels, Ghost.box, Ghost.boxRel = nil, {}, {}, nil, nil
	Ghost.foot, Ghost.light = nil, nil
	Ghost.mid, Ghost.span, Ghost.centre = nil, nil, nil
end

local function relCFrame(prep, b)
	local rel = CFrame.new(Smart.savedOffset(prep, b))
	if b.r then
		rel = rel * CFrame.new(0, 0, 0, b.r[1], b.r[2], b.r[3], b.r[4], b.r[5], b.r[6], b.r[7], b.r[8], b.r[9])
	end
	return rel
end

function Ghost.build(prep)
	Ghost.clear()
	if not prep then
		return
	end
	local model = make("Model", { Name = "Ghost" })
	local items = prep.items

	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, it in ipairs(items) do
		local rel = Smart.savedOffset(prep, it.b)
		local h = Vector3.new(it.ext[1], it.ext[2], it.ext[3]) / 2
		minV = Vector3.new(math.min(minV.X, rel.X - h.X), math.min(minV.Y, rel.Y - h.Y), math.min(minV.Z, rel.Z - h.Z))
		maxV = Vector3.new(math.max(maxV.X, rel.X + h.X), math.max(maxV.Y, rel.Y + h.Y), math.max(maxV.Z, rel.Z + h.Z))
	end
	Ghost.mid, Ghost.span = (minV + maxV) / 2, maxV - minV

	if #items > CONFIG.GHOST_MAX_PARTS then
		Ghost.box = overlayPart(Ghost.span, CFrame.new(), C.ghost, 0.5)
		Ghost.box.Parent = model
		Ghost.boxRel = CFrame.new(Ghost.mid)
	else
		for i, it in ipairs(items) do
			local p = ghostPart(it.b)
			p.Parent = model
			Ghost.parts[i] = p
			Ghost.rels[i] = relCFrame(prep, it.b)
		end
	end

	Ghost.foot = overlayPart(Vector3.new(1, 0.3, 1), CFrame.new(), C.ghost, 0.4)
	Ghost.foot.Parent = model

	Ghost.light = make("Highlight", {
		Adornee = model,
		FillColor = C.ghost,
		FillTransparency = 0.6,
		OutlineColor = Color3.new(1, 1, 1),
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, model)
	Ghost.model = model
end

local function getOrigin()
	local rc = state.rayCell
	if rc then
		return rc[1] + state.nudge[1], rc[2] + state.nudge[2], rc[3] + state.nudge[3]
	end
	local root = getRoot()
	if root then
		local f = root.CFrame.LookVector
		local ix = math.floor((root.Position.X + f.X * 12) / G)
		local iz = math.floor((root.Position.Z + f.Z * 12) / G)
		local iy = math.floor((root.Position.Y - 2.5) / G)
		return ix + state.nudge[1], iy + state.nudge[2], iz + state.nudge[3]
	end
	return nil
end

function Ghost.pose()
	if not Ghost.model then
		return
	end
	if not (state.preview and state.windowOpen and state.prepared and state.tab == "load" and not state.busy) then
		Ghost.model.Parent = nil
		return
	end
	local ox, oy, oz = getOrigin()
	if not ox then
		Ghost.model.Parent = nil
		return
	end
	local origin = Smart.placement(state.prepared, ox, oy, oz, state.rot)
	local size = Smart.turnSize(state.rot, { Ghost.span.X, Ghost.span.Y, Ghost.span.Z })
	Ghost.centre = origin * Ghost.mid
	if Ghost.foot then
		Ghost.foot.Size = Vector3.new(size.X + 0.8, 0.3, size.Z + 0.8)
		Ghost.foot.CFrame = CFrame.new(Ghost.centre.X, oy * G + 0.25, Ghost.centre.Z)
	end
	if Ghost.box then
		Ghost.box.CFrame = origin * Ghost.boxRel
	else
		for i, p in ipairs(Ghost.parts) do
			p.CFrame = origin * Ghost.rels[i]
		end
	end
	if Ghost.model.Parent ~= ghostFolder then
		Ghost.model.Parent = ghostFolder
	end
end

track(RunService.Heartbeat:Connect(function()
	local k = (math.sin(os.clock() * 4) + 1) / 2
	if Hl.light and Hl.light.Parent then
		Hl.light.FillTransparency = 0.3 + 0.35 * k
	end
	if Ghost.light and Ghost.light.Parent then
		Ghost.light.FillTransparency = 0.5 + 0.3 * k
	end
end))

function Smart.turn(axis, dir)
	state.rot = Smart.snapRot(CFrame.fromAxisAngle(axis, dir * math.pi / 2) * state.rot)
	Ghost.pose()
	refreshLoadButtons()
end

local aimConns = {}
local function stopAim()
	for i, c in pairs(aimConns) do
		c:Disconnect()
		aimConns[i] = nil
	end
end

local function aimFromRay(ray)
	setFilter()
	local res = workspace:Raycast(ray.Origin, ray.Direction.Unit * CONFIG.AIM_DISTANCE, rayParams)
	if not res then
		return
	end
	local p = res.Position + res.Normal * (G * 0.5)
	local ix, iy, iz = cellOf(p)
	local rc = state.rayCell
	if rc and rc[1] == ix and rc[2] == iy and rc[3] == iz then
		return
	end
	state.rayCell = { ix, iy, iz }
	Ghost.pose()
	refreshLoadButtons()
end

local function aimActive()
	return state.windowOpen and state.tab == "load" and not state.busy
end

local function startAim()
	stopAim()
	local lastFallback = nil
	aimConns[1] = RunService.RenderStepped:Connect(function()
		if not aimActive() then
			return
		end

		if Smart.usingMouse() and not overGui and not state.locked and not state.pinned then
			aimFromRay(mouse.UnitRay)
		end

		if not state.rayCell then
			local ox, oy, oz = getOrigin()
			local k = tostring(ox) .. "," .. tostring(oy) .. "," .. tostring(oz)
			if k ~= lastFallback then
				lastFallback = k
				Ghost.pose()
				refreshLoadButtons()
			end
		end
	end)
	local tap = nil
	local function aimAt(pos)
		local cam = workspace.CurrentCamera
		if cam then
			aimFromRay(cam:ScreenPointToRay(pos.X, pos.Y))
		end
	end
	-- Only a tap places the preset, so swiping to look around leaves it where it is.
	aimConns[2] = UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or not aimActive() then
			return
		end
		tap = { input = input, pos = input.Position, t = os.clock() }
	end)
	aimConns[3] = UserInputService.TouchMoved:Connect(function(input)
		if tap and input == tap.input and (input.Position - tap.pos).Magnitude > 12 then
			tap = nil
		end
	end)
	aimConns[4] = UserInputService.TouchEnded:Connect(function(input)
		if tap and input == tap.input then
			if os.clock() - tap.t < 0.5 and aimActive() and not Smart.gz.drag and not state.pinned then
				state.nudge[1], state.nudge[3] = 0, 0
				aimAt(input.Position)
				Ghost.pose()
				refreshLoadButtons()
			end
			tap = nil
		end
	end)
	aimConns[5] = UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not aimActive() or state.pinned then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			Smart.turn(Vector3.new(0, 1, 0), -1)
		elseif input.KeyCode == Enum.KeyCode.T then
			Smart.turn(Vector3.new(0, 1, 0), 1)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not overGui then

			state.locked = not state.locked
			if not state.locked then
				state.nudge[1], state.nudge[3] = 0, 0
				Ghost.pose()
			end
			refreshLoadButtons()
		end
	end)
end

local function setPreview(on)
	state.preview = on and true or false
	state.pinned = false
	if state.preview then
		state.locked = false
	end
	if state.preview and state.prepared then
		if not Ghost.model then
			Ghost.build(state.prepared)
		end
		startAim()
	else
		stopAim()
	end
	Ghost.pose()
	refreshLoadButtons()
end

local Tools = {}

function Tools.refresh(job, name)
	job.reequips[name] = (job.reequips[name] or 0) + 1
	local t0 = os.clock()
	local tool, ch, bp = Smart.findTool(name)
	while not tool and os.clock() - t0 < 2 and not job.cancelled do
		task.wait(0.1)
		tool, ch, bp = Smart.findTool(name)
	end
	if tool and ch then
		-- only this tool is taken out again; the others stay in your hands
		if tool.Parent == ch and bp then
			tool.Parent = bp
			task.wait(0.05)
		end
		Smart.hold(name)
		task.wait(0.15)
	end
	return getToolRemote(name)
end

---------------------------------------------------------------- holding every build tool at once
Smart.held = {} -- tool -> its old ManualActivationOnly
Smart.later = {} -- tool GUIs to show again when you next take a tool out yourself
Smart.hooked = {}

function Smart.findTool(name)
	local ch = player.Character
	local bp = player:FindFirstChildOfClass("Backpack")
	local t = (ch and ch:FindFirstChild(name)) or (bp and bp:FindFirstChild(name))
	if t and t:IsA("Tool") then
		return t, ch, bp
	end
	return nil, ch, bp
end

function Smart.showLater()
	for d, prop in pairs(Smart.later) do
		if d.Parent then
			pcall(function()
				d[prop] = true
			end)
		end
	end
	Smart.later = {}
end

-- Puts a tool in your hand without putting the others away.
-- Returns whether you have it, and whether it had to be taken out.
function Smart.hold(name)
	local t, ch = Smart.findTool(name)
	if not t or not ch then
		return false, false
	end
	if Smart.held[t] == nil then
		Smart.held[t] = t.ManualActivationOnly
		if not Smart.hooked[t] then
			Smart.hooked[t] = true
			track(t.Equipped:Connect(function()
				if not state.busy then
					Smart.showLater()
				end
			end))
		end
	end
	-- a stray click or tap must not use the tools while loading
	t.ManualActivationOnly = true
	if t.Parent == ch then
		return true, false
	end
	t.Parent = ch
	return true, true
end

function Smart.guiProp(d)
	if d:IsA("LayerCollector") then
		return "Enabled"
	elseif d:IsA("GuiObject") or d:IsA("GuiBase3d") then
		return "Visible"
	end
	return nil
end

function Smart.ours(d)
	for _, inst in ipairs(extras) do
		if d == inst or d:IsDescendantOf(inst) then
			return true
		end
	end
	return false
end

function Smart.hide(h, d, prop, made)
	if h.hidden[d] then
		return
	end
	h.hidden[d] = { prop = prop, made = made }
	if d:IsA("LayerCollector") then
		h.names[d.Name] = true
	end
	d[prop] = false
	h.conns[#h.conns + 1] = d:GetPropertyChangedSignal(prop):Connect(function()
		if d[prop] then
			d[prop] = false
		end
	end)
end

-- Hides whatever the tools put on screen when they are taken out.
function Smart.hushStart()
	Smart.hushStop()
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local h = { before = {}, hidden = {}, conns = {}, names = {}, templates = {}, open = true }
	Smart.hush = h
	for _, name in ipairs(CONFIG.HOLD_TOOLS) do
		local t = Smart.findTool(name)
		if t then
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("GuiObject") then
					h.templates[d.Name] = true
				end
			end
		end
	end
	for _, d in ipairs(pg:GetDescendants()) do
		local prop = Smart.guiProp(d)
		if prop and not Smart.ours(d) then
			h.before[d] = d[prop]
		end
	end
	h.conns[1] = pg.DescendantAdded:Connect(function(d)
		local prop = Smart.guiProp(d)
		if not prop or Smart.ours(d) then
			return
		end
		local newScreen = d:IsA("LayerCollector") and (h.open or h.names[d.Name])
		local newPanel = h.open and h.before[d.Parent] ~= nil and h.templates[d.Name]
		if newScreen or newPanel then
			Smart.hide(h, d, prop, true)
		end
	end)
	-- GUIs that were already there but get switched on by taking the tools out
	task.spawn(function()
		local t0 = os.clock()
		while Smart.hush == h and os.clock() - t0 < 1 do
			for d, was in pairs(h.before) do
				if not was and d.Parent then
					local prop = Smart.guiProp(d)
					if d[prop] then
						Smart.hide(h, d, prop, false)
					end
				end
			end
			task.wait()
		end
		h.open = false
	end)
end

function Smart.hushStop()
	local h = Smart.hush
	if not h then
		return
	end
	Smart.hush = nil
	for _, c in ipairs(h.conns) do
		c:Disconnect()
	end
	for d, info in pairs(h.hidden) do
		if info.made and d.Parent then
			Smart.later[d] = info.prop
		end
	end
end

function Smart.holdAll()
	Smart.hushStart()
	for _, name in ipairs(CONFIG.HOLD_TOOLS) do
		Smart.hold(name)
	end
	task.wait(0.25)
end

function Smart.releaseAll()
	local bp = player:FindFirstChildOfClass("Backpack")
	for t, manual in pairs(Smart.held) do
		pcall(function()
			t.ManualActivationOnly = manual
			if bp and t.Parent == player.Character then
				t.Parent = bp
			end
		end)
	end
	Smart.held = {}
	Smart.hushStop()
end

---------------------------------------------------------------- sending calls without waiting
function Smart.remote(job, name)
	local _, took = Smart.hold(name)
	if took then
		task.wait(0.15)
	end
	return getToolRemote(name) or Tools.refresh(job, name)
end

-- How long a call can take to be answered.
function Smart.lag()
	local ok, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	return math.clamp((ok and ping or 0.1) * 2 + 0.15, 0.25, 1.2)
end

function Smart.pace(job)
	job.lastSend = os.clock()
	job.burst = job.burst + 1
	if job.burst >= CONFIG.TURBO_BURST then
		job.burst = 0
		task.wait(CONFIG.TURBO_DELAY)
	end
end

function Smart.settleSends(job)
	local left = job.lastSend + Smart.lag() - os.clock()
	if left > 0 then
		task.wait(left)
	end
end

-- Moves only when the spot is out of reach, after earlier calls have had time to arrive.
function Smart.approach(job, hit)
	local d = distTo(hit)
	if state.tp and d and d > job.reach then
		Smart.settleSends(job)
		ensureRange(hit)
	end
end

local function fmtTime(s)
	s = math.max(0, math.floor(s + 0.5))
	if s >= 3600 then
		return string.format("%dh %02dm", math.floor(s / 3600), math.floor((s % 3600) / 60))
	elseif s >= 60 then
		return string.format("%dm %02ds", math.floor(s / 60), s % 60)
	end
	return s .. "s"
end

local function partsAround(center, size)
	local root = bricksRoot()
	if not root then
		return {}
	end
	overlapParams.FilterDescendantsInstances = { root }
	return workspace:GetPartBoundsInBox(CFrame.new(center), size, overlapParams)
end

local overlapAll = OverlapParams.new()
overlapAll.FilterType = Enum.RaycastFilterType.Exclude

local function insideBox(p, c, s, slack)
	return math.abs(p.X - c.X) <= s.X / 2 + slack
		and math.abs(p.Y - c.Y) <= s.Y / 2 + slack
		and math.abs(p.Z - c.Z) <= s.Z / 2 + slack
end

local AXES = { "X", "Y", "Z" }
local DIRS = {
	{ Vector3.new(0, -1, 0), "Y", -1 },
	{ Vector3.new(-1, 0, 0), "X", -1 },
	{ Vector3.new(1, 0, 0), "X", 1 },
	{ Vector3.new(0, 0, -1), "Z", -1 },
	{ Vector3.new(0, 0, 1), "Z", 1 },
	{ Vector3.new(0, 1, 0), "Y", 1 },
}
local TANGENTS = {
	X = { Vector3.new(0, 1, 0), Vector3.new(0, 0, 1), "Y", "Z" },
	Y = { Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), "X", "Z" },
	Z = { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), "X", "Y" },
}

local function normalFace(inst, worldNormal)
	local n = inst.CFrame:VectorToObjectSpace(worldNormal)
	local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
	if ay >= ax and ay >= az then
		return n.Y > 0 and Enum.NormalId.Top or Enum.NormalId.Bottom
	elseif ax >= az then
		return n.X > 0 and Enum.NormalId.Right or Enum.NormalId.Left
	end
	return n.Z > 0 and Enum.NormalId.Back or Enum.NormalId.Front
end

local function patchOffsets(it)
	local res = {}
	local tp, half = it.tpos, it.tsize / 2
	for _, n in ipairs(it.nbr or {}) do
		local nb = n.brick
		if nb and nb.Parent then
			local np, nh = n.tpos, n.tsize / 2
			local contact, sign, clean = nil, 0, true
			for _, a in ipairs(AXES) do
				local gap = math.max((tp[a] - half[a]) - (np[a] + nh[a]), (np[a] - nh[a]) - (tp[a] + half[a]))
				if gap > -0.1 then
					if contact then
						clean = false
					end
					contact = a
					sign = (np[a] > tp[a]) and 1 or -1
				end
			end
			if clean and contact then
				local k = contact .. sign
				local list = res[k]
				if not list then
					list = {}
					res[k] = list
				end
				if #list < 3 then
					local off = {}
					for _, t in ipairs(AXES) do
						if t ~= contact then
							local lo = math.max(tp[t] - half[t], np[t] - nh[t])
							local hi = math.min(tp[t] + half[t], np[t] + nh[t])
							off[t] = (lo + hi) / 2 - tp[t]
						end
					end
					list[#list + 1] = off
				end
			end
		end
	end
	return res
end

local function probe(it)
	setFilter()
	local tp, half = it.tpos, it.tsize / 2
	local out = {}
	local haveDown = false
	local patches = patchOffsets(it)
	for _, d in ipairs(DIRS) do
		local dir, ax = d[1], d[2]
		local tg = TANGENTS[ax]
		local o1 = math.min(half[tg[3]] * 0.6, 6)
		local o2 = math.min(half[tg[4]] * 0.6, 6)
		local inset = math.min(0.3, half[ax] * 0.5)
		local samples = {}
		for _, off in ipairs(patches[ax .. d[3]] or {}) do
			samples[#samples + 1] = { off[tg[3]], off[tg[4]] }
		end
		for _, s in ipairs({ { 0, 0 }, { o1, 0 }, { -o1, 0 }, { 0, o2 }, { 0, -o2 } }) do
			samples[#samples + 1] = s
		end
		for _, s in ipairs(samples) do
			local origin = tp + dir * (half[ax] - inset) + tg[1] * s[1] + tg[2] * s[2]
			local res = workspace:Raycast(origin, dir * (inset + 0.6), rayParams)
			if res and res.Instance then
				out[#out + 1] = {
					inst = res.Instance,
					face = normalFace(res.Instance, res.Normal),
					hit = res.Position,
					dir = ax .. d[3],
				}
				if ax == "Y" and d[3] == -1 then
					haveDown = true
				end
				break
			end
		end
	end
	if not haveDown then

		local bottom = tp.Y - half.Y
		overlapAll.FilterDescendantsInstances = { ghostFolder, hlFolder, player.Character }
		local parts = workspace:GetPartBoundsInBox(
			CFrame.new(tp.X, bottom - 0.2, tp.Z),
			Vector3.new(math.min(it.tsize.X, 3), 0.5, math.min(it.tsize.Z, 3)),
			overlapAll
		)
		local p = parts[1]
		if p then
			table.insert(out, 1, {
				inst = p,
				face = Enum.NormalId.Top,
				hit = Vector3.new(tp.X, bottom, tp.Z),
				dir = "Y-1",
			})
		end
	end
	return out
end

local function cubeFits(it, cand)
	local ax = string.sub(cand.dir, 1, 1)
	local sign = tonumber(string.sub(cand.dir, 2))
	local tp, half = it.tpos, it.tsize / 2
	for _, a in ipairs(AXES) do
		local lo, hi
		if a == ax then
			local plane = tp[a] + sign * half[a]
			if sign < 0 then
				lo, hi = plane, plane + G
			else
				lo, hi = plane - G, plane
			end
		else
			lo = math.floor(cand.hit[a] / G) * G
			hi = lo + G
		end
		if lo < tp[a] - half[a] - 0.5 or hi > tp[a] + half[a] + 0.5 then
			return false
		end
	end
	return true
end

function Smart.stepSize()
	return Smart.learned.step or CONFIG.RESIZE_STEP
end

function Smart.detailSize()
	return Smart.learned.detail or Vector3.new(CONFIG.DETAIL_SIZE, CONFIG.DETAIL_SIZE, CONFIG.DETAIL_SIZE)
end

-- Reshape calls needed to turn one size into another.
function Smart.sizeSteps(from, to)
	local step, total = Smart.stepSize(), 0
	for _, a in ipairs(AXES) do
		total = total + math.floor(math.abs(to[a] - from[a]) / step + 0.5)
	end
	return total
end

-- Reshape calls needed to turn this box into that one, or nil if it can't be made exact.
function Smart.steps(pos, size, tpos, tsize)
	local step, total = Smart.stepSize(), 0
	for _, a in ipairs(AXES) do
		for _, sign in ipairs({ -1, 1 }) do
			local err = math.abs((tpos[a] + sign * tsize[a] / 2) - (pos[a] + sign * size[a] / 2))
			local n = math.floor(err / step + 0.5)
			if math.abs(err - n * step) > 0.02 then
				return nil
			end
			total = total + n
		end
	end
	return total
end

-- Is there already a block where this box would be?
function Smart.crowded(pos, size)
	local inner = Vector3.new(math.max(0.05, size.X - 0.1), math.max(0.05, size.Y - 0.1), math.max(0.05, size.Z - 0.1))
	return #partsAround(pos, inner) > 0
end

-- Where a "normal" click on this surface puts a block, and how big that block is.
function Smart.landing(it, cand)
	local ax = string.sub(cand.dir, 1, 1)
	local sign = tonumber(string.sub(cand.dir, 2))
	local root = bricksRoot()
	if root and cand.inst:IsDescendantOf(root) and cand.inst:IsA("BasePart") then
		-- on a block it is a copy of that block
		local size = cand.inst.Size
		local toward = Vector3.new(ax == "X" and -sign or 0, ax == "Y" and -sign or 0, ax == "Z" and -sign or 0)
		return cand.inst.Position + toward * size[ax], size
	end
	-- on the map it is a full block in the grid cell in front of the surface
	local tp, half = it.tpos, it.tsize / 2
	local c = {}
	for _, a in ipairs(AXES) do
		if a == ax then
			c[a] = tp[a] + sign * half[a] - sign * G / 2
		else
			c[a] = math.floor(cand.hit[a] / G) * G + G / 2
		end
	end
	return Vector3.new(c.X, c.Y, c.Z), Vector3.new(G, G, G)
end

-- "normal" or "detailed": whichever leaves fewer reshapes.
local function chooseMode(job, it, cand)
	local want = "normal"
	if CONFIG.SMART_MODE then
		local pos, size = Smart.landing(it, cand)
		local steps = Smart.steps(pos, size, it.tpos, it.tsize)
		if not steps or steps > Smart.sizeSteps(Smart.detailSize(), it.tsize) or (steps > 0 and Smart.crowded(pos, size)) then
			want = "detailed"
		end
	end
	local other = (want == "normal") and "detailed" or "normal"

	if job.failMode[want] >= 3 and job.okMode[want] == 0 and job.okMode[other] > 0 then
		return other, want
	end
	return want, other
end

local function modeWord(mode)
	return mode == "detailed" and CONFIG.MODE_DETAILED or CONFIG.MODE_NORMAL
end

local claimed = {}

local function claim(it, b)
	it.brick = b
	claimed[b] = it
end

local function freeFor(it, p)
	return claimed[p] == nil or claimed[p] == it
end

local function myFolder()
	local root = bricksRoot()
	return root and root:FindFirstChild(player.Name)
end

local function liveBrick(it)
	local b = it.brick
	if b and b.Parent then
		return b
	end
	local mine = myFolder()
	local function find(pos)
		if not pos then
			return nil
		end
		local best, bestD
		for _, p in ipairs(partsAround(pos, Vector3.new(0.5, 0.5, 0.5))) do
			if freeFor(it, p) and (not mine or p:IsDescendantOf(mine)) then
				local d = (p.Position - pos).Magnitude + (p.Size - (it.lastSize or it.tsize)).Magnitude
				if not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		return best
	end
	local nb = find(it.lastPos) or find(it.tpos)
	if nb then
		claim(it, nb)
	end
	return nb
end

local serverSnaps = false

local function brickPainted(it, b, loose)
	if not b:IsA("BasePart") then
		return it.paintFired
	end
	local colorOk = colorClose(b.Color, it.color) or ((loose or serverSnaps) and colorClose(b.Color, it.snapped))
	local matOk = (not it.matEnum) or b.Material == it.matEnum
	return colorOk and matOk
end

local function collideOk(it, b)
	return it.collide == nil or not b:IsA("BasePart") or b.CanCollide == it.collide
end

local function findExisting(it)
	local ts = it.tsize
	local core = Vector3.new(math.clamp(ts.X * 0.5, 0.2, 6), math.clamp(ts.Y * 0.5, 0.2, 6), math.clamp(ts.Z * 0.5, 0.2, 6))
	local found = {}
	for _, p in ipairs(partsAround(it.tpos, core)) do
		if freeFor(it, p) then
			found[#found + 1] = p
		end
	end
	if #found == 0 then
		return nil
	end
	for _, p in ipairs(found) do
		if (p.Position - it.tpos).Magnitude < 0.1 and (p.Size - ts).Magnitude < 0.2 then
			return "done", p
		end
	end
	local root = bricksRoot()
	local mine = root and root:FindFirstChild(player.Name)
	for _, p in ipairs(found) do
		if mine and p:IsDescendantOf(mine) and insideBox(p.Position, it.tpos, ts, 0.5) then
			return "stub", p
		end
	end
	return "blocked"
end

local function isTwin(it, p)
	local root = bricksRoot()
	return root ~= nil and p:IsA("BasePart") and p:IsDescendantOf(root) and brickPainted(it, p) and collideOk(it, p)
end

local function preferTwin(it, cands)
	local fits = cubeFits(it, cands[1])
	local function score(c)
		if not isTwin(it, c.inst) or cubeFits(it, c) ~= fits then
			return 0
		end
		return (c.inst.Size - it.tsize).Magnitude < 0.1 and 2 or 1
	end
	local best = 1
	for i = 2, #cands do
		if score(cands[i]) > score(cands[best]) then
			best = i
		end
	end
	table.insert(cands, 1, table.remove(cands, best))
end

local REGION = Vector3.new(14, 14, 14)

local function newBrickNear(job, center, before, seconds)
	local t0 = os.clock()
	repeat
		local best, bestD
		local mine = myFolder()
		for _, p in ipairs(partsAround(center, REGION)) do
			if not before[p] and p.Parent and not claimed[p] and (not mine or p:IsDescendantOf(mine)) then
				local d = (p.Position - center).Magnitude
				if not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		if best then
			return best
		end
		task.wait()
	until job.cancelled or os.clock() - t0 >= seconds
	return nil
end

local function reachNote(job, ok, dist)
	if not dist then
		return
	end
	if ok then
		job.okDist = math.max(job.okDist, dist)
	elseif dist > job.okDist + 2 then
		job.reach = math.max(6, math.min(job.reach, dist - 2))
	end
end

function Smart.sameSpot(a, b)
	return (a - b).Magnitude < 0.05
end

function Smart.exactBrick(it, b)
	return b:IsA("BasePart") and Smart.sameSpot(b.Size, it.tsize) and Smart.sameSpot(b.Position, it.tpos)
end

function Smart.upright(p)
	return p.CFrame.RightVector.X > 0.999 and p.CFrame.UpVector.Y > 0.999
end

function Smart.overlaps(p1, s1, p2, s2)
	for _, a in ipairs(AXES) do
		if math.abs(p1[a] - p2[a]) >= (s1[a] + s2[a]) / 2 - 0.05 then
			return false
		end
	end
	return true
end

-- Every way to copy one of my nearby blocks (any size) into this spot, cheapest first.
function Smart.findSources(job, it)
	local list = {}
	local mine = myFolder()
	if not mine or not CONFIG.COPY_NEIGHBOR then
		return list
	end
	local reach = CONFIG.NEIGHBOR_REACH * 2
	for _, p in ipairs(partsAround(it.tpos, it.tsize + Vector3.new(reach, reach, reach))) do
		if p:IsDescendantOf(mine) and Smart.upright(p) and not Smart.signOwner(p) then
			local pos, size = p.Position, p.Size
			local owner = claimed[p]
			-- a copy keeps the paint and collide of its source
			local painted = brickPainted(it, p)
				or (owner ~= nil and owner.paintFired == true and owner.matName == it.matName and colorClose(owner.color, it.color))
			local extra = (painted and 0 or 1) + (collideOk(it, p) and 0 or 1)
			for _, d in ipairs(DIRS) do
				local dir, axis = d[1], d[2]
				local land = pos + dir * size[axis]
				if Smart.overlaps(land, size, it.tpos, it.tsize) then
					local steps = Smart.steps(land, size, it.tpos, it.tsize)
					if steps and steps <= CONFIG.RESIZE_MAX then
						list[#list + 1] = {
							brick = p, toward = dir, pos = pos, size = size, land = land, steps = steps,
							score = steps + extra + (pos - it.tpos).Magnitude * 0.01,
						}
					end
				end
			end
		end
	end
	local function cheaper(x, y)
		return x.score < y.score
	end
	table.sort(list, cheaper)
	-- only the best few are worth checking for room
	local best = {}
	for i = 1, math.min(8, #list) do
		local s = list[i]
		s.crowded = Smart.crowded(s.land, s.size)
		if not s.crowded then
			best[#best + 1] = s
		elseif job.crowdFails < 2 or job.crowdOk then
			s.score = s.score + 1.5
			best[#best + 1] = s
		end
	end
	table.sort(best, cheaper)
	return best
end

-- Build in normal mode on a neighbor. It is reshaped afterwards if its size differs.
-- An unanswered call is retried (on another neighbor if there is one).
function Smart.copyNeighbor(job, it, sources, attempts)
	if #sources == 0 then
		return nil
	end
	local asked = {}
	local function late()
		for _, a in ipairs(asked) do
			local b = newBrickNear(job, a.land, a.before, 0)
			if b then
				return b
			end
		end
		return nil
	end
	for attempt = 1, attempts or CONFIG.COPY_TRIES do
		if job.cancelled then
			return nil
		end
		local brick = late()
		if brick then
			return brick
		end
		if attempt > 1 then
			Tools.refresh(job, "Build")
		end
		local remote = Smart.remote(job, "Build")
		if not remote then
			return nil
		end
		local src = sources[(attempt - 1) % #sources + 1]
		local source = src.brick
		if source.Parent then
			local hit = src.pos + src.toward * (src.size / 2)
			mover.speed = CONFIG.MOVE_SPEED
			ensureRange(hit, job.standAt, attempt > 1 and CONFIG.RETRY_SAFE or nil)
			if job.cancelled then
				return nil
			end
			local before = {}
			for _, p in ipairs(partsAround(src.land, REGION)) do
				before[p] = true
			end
			asked[#asked + 1] = { land = src.land, before = before }
			job.asked[#job.asked + 1] = { pos = src.land, size = src.size, slack = 0.05 }
			local dist = distTo(hit)
			local sent = os.clock()
			remote:FireServer(source, normalFace(source, src.toward), hit, modeWord("normal"))
			brick = newBrickNear(job, src.land, before, Smart.patience(job))
			if brick then
				Smart.heard(job, sent)
				reachNote(job, true, dist)
				if src.crowded then
					job.crowdOk = true
				end
				job.copied = job.copied + 1
				if src.steps > 0 then
					job.reshaped = job.reshaped + 1
				end
				return brick
			end
			if src.crowded then
				job.crowdFails = job.crowdFails + 1
			else
				reachNote(job, false, dist)
			end
		end
	end
	for _, a in ipairs(asked) do
		local b = newBrickNear(job, a.land, a.before, 0.3)
		if b then
			return b
		end
	end
	return nil
end

-- Surfaces to try, safest first: my own blocks, then the map, then other people's blocks.
function Smart.rankCands(job, cands)
	local root, mine = bricksRoot(), myFolder()
	local own, map, others = {}, {}, {}
	for _, c in ipairs(cands) do
		local list = map
		if mine and c.inst:IsDescendantOf(mine) then
			list = own
		elseif root and c.inst:IsDescendantOf(root) then
			list, c.borrowed = others, true
		end
		list[#list + 1] = c
	end
	-- stop asking once the game keeps refusing other people's blocks
	if job.borrowFails >= 3 and not job.borrowOk then
		others = {}
	end
	for _, list in ipairs({ map, others }) do
		for _, c in ipairs(list) do
			own[#own + 1] = c
		end
	end
	return own
end

-- Roughly how many reshapes a block built from a surface would need.
function Smart.surfaceSteps(it)
	local s = it.tsize
	if math.min(s.X, s.Y, s.Z) >= G - 0.5 then
		return Smart.sizeSteps(Vector3.new(G, G, G), s)
	end
	return Smart.sizeSteps(Smart.detailSize(), s)
end

local function placeItem(job, it)
	local kind, existing = findExisting(it)
	if kind == "done" or kind == "stub" then
		return existing, kind
	end
	local sources = Smart.findSources(job, it)
	local copyTries = (job.quick or kind == "blocked") and 1 or nil
	local copied = false
	-- a neighbor wins whenever it needs no more reshapes than a fresh block would
	if sources[1] and sources[1].steps <= Smart.surfaceSteps(it) then
		copied = true
		local copy = Smart.copyNeighbor(job, it, sources, copyTries)
		if copy then
			return copy, "new"
		end
	end
	if job.cancelled then
		return nil, "cancelled"
	end
	local cands = probe(it)
	if #cands == 0 then
		local copy = not copied and Smart.copyNeighbor(job, it, sources, copyTries)
		if copy then
			return copy, "new"
		end
		return nil, "unsupported"
	end
	preferTwin(it, cands)
	cands = Smart.rankCands(job, cands)
	if #cands == 0 then
		local copy = not copied and Smart.copyNeighbor(job, it, sources, copyTries)
		if copy then
			return copy, "new"
		end
		return nil, "unsupported"
	end

	mover.speed = CONFIG.SLOW_SPEED
	local mode, other = chooseMode(job, it, cands[1])
	local tries = (job.quick and 1) or (kind == "blocked" and 2) or CONFIG.BUILD_TRIES
	local firstBefore, firstHit
	for attempt = 1, tries do
		if job.cancelled then
			return nil, "cancelled"
		end
		local useMode, cand, safe = mode, cands[1], nil
		if attempt == 2 or attempt == 4 then
			Tools.refresh(job, "Build")
		end
		if firstBefore then

			local late = newBrickNear(job, firstHit, firstBefore, 0)
			if late then
				job.okMode[mode] = job.okMode[mode] + 1
				return late, "new"
			end
		end
		if attempt == 2 and kind == "blocked" then
			cand = cands[2] or cands[1]
		elseif attempt == 3 then
			useMode = other
			cand = cands[2] or cands[1]
		elseif attempt == 4 then
			safe = CONFIG.RETRY_SAFE
			cand = cands[3] or cands[1]
		end
		local remote = Smart.remote(job, "Build")
		if not remote then
			return nil, "notool"
		end
		ensureRange(cand.hit, job.standAt, safe)
		local before = {}
		for _, p in ipairs(partsAround(cand.hit, REGION)) do
			before[p] = true
		end
		if attempt == 1 then
			firstBefore, firstHit = before, cand.hit
		end
		if useMode == "normal" then
			local pos, size = Smart.landing(it, cand)
			job.asked[#job.asked + 1] = { pos = pos, size = size, slack = 0.05 }
		else
			job.asked[#job.asked + 1] = { pos = cand.hit, size = Smart.detailSize(), slack = 1.5 }
		end
		local dist = distTo(cand.hit)
		local sent = os.clock()
		remote:FireServer(cand.inst, cand.face, cand.hit, modeWord(useMode))
		local brick = newBrickNear(job, cand.hit, before, Smart.patience(job))
		if brick then
			Smart.heard(job, sent)
			-- remember how big a detailed block is, to judge later spots better
			if useMode == "detailed" and brick:IsA("BasePart") and math.max(brick.Size.X, brick.Size.Y, brick.Size.Z) < G then
				Smart.learned.detail = brick.Size
			end
		end
		if cand.borrowed then
			if brick then
				job.borrowOk = true
			else
				job.borrowFails = job.borrowFails + 1
			end
		end
		if brick then
			job.okMode[useMode] = job.okMode[useMode] + 1
			reachNote(job, true, dist)
			return brick, "new"
		end
		job.failMode[useMode] = job.failMode[useMode] + 1
		reachNote(job, false, dist)
	end
	local copy = not copied and Smart.copyNeighbor(job, it, sources, copyTries)
	if copy then
		return copy, "new"
	end
	return nil, "failed"
end

local FACE_OF = {
	X = { [1] = Enum.NormalId.Right, [-1] = Enum.NormalId.Left },
	Y = { [1] = Enum.NormalId.Top, [-1] = Enum.NormalId.Bottom },
	Z = { [1] = Enum.NormalId.Back, [-1] = Enum.NormalId.Front },
}

local function faceCoord(b, axis, sign)
	return b.Position[axis] + sign * b.Size[axis] / 2
end

local function faceErrors(b, tpos, tsize)
	local list, total = {}, 0
	for _, axis in ipairs(AXES) do
		for _, sign in ipairs({ -1, 1 }) do
			local err = ((tpos[axis] + sign * tsize[axis] / 2) - faceCoord(b, axis, sign)) * sign
			list[#list + 1] = { axis = axis, sign = sign, err = err }
			total = total + math.abs(err)
		end
	end
	return list, total
end

local function needsResize(it)
	local b = liveBrick(it)
	if not b or not b:IsA("BasePart") then
		return false
	end
	local _, total = faceErrors(b, it.tpos, it.tsize)
	return total > CONFIG.RESIZE_TOL * 2
end

-- Waits until a face reaches its goal, or the block has stopped changing.
-- With no goal, it waits for the first change.
function Smart.awaitFace(job, it, b, axis, sign, goal)
	local pos, size = b.Position, b.Size
	local changed, lastChange = false, 0
	local t0 = os.clock()
	local quiet = math.max(0.5, Smart.lag())
	while not job.cancelled do
		task.wait()
		local now = os.clock()
		local nb = liveBrick(it)
		if nb and nb:IsA("BasePart") and (nb ~= b or nb.Position ~= pos or nb.Size ~= size) then
			b, pos, size = nb, nb.Position, nb.Size
			changed, lastChange = true, now
		end
		if goal and math.abs(faceCoord(b, axis, sign) - goal) <= CONFIG.RESIZE_TOL then
			break
		end
		if changed then
			if not goal or now - lastChange > quiet then
				break
			end
		elseif now - t0 > math.max(1.5, Smart.patience(job) * 1.5) then
			break
		end
	end
	return b, changed
end

-- Reshapes one face at a time and does not return until the game shows the new size.
-- The calls are spaced out, and spaced further apart if the game ignores any.
local function resizeBrick(job, it)
	local b = liveBrick(it)
	if not b or not b:IsA("BasePart") then
		return false
	end
	local L = Smart.learned
	local calls, stuck, worse, flipped = 0, 0, 0, false
	while not job.cancelled do
		b = liveBrick(it)
		if not b or not b:IsA("BasePart") then
			return false
		end
		it.lastPos, it.lastSize = b.Position, b.Size
		local errs, total = faceErrors(b, it.tpos, it.tsize)

		-- growing faces first, then the biggest difference
		local need = math.max(CONFIG.RESIZE_TOL, (L.step or 0) * 0.5)
		local pick
		for _, f in ipairs(errs) do
			if math.abs(f.err) > need and (not pick or f.err > pick.err) then
				pick = f
			end
		end
		if not pick then
			return true
		end
		if calls >= CONFIG.RESIZE_MAX then
			return false
		end

		local remote = Smart.remote(job, "Shape")
		if not remote then
			return false
		end
		local face = FACE_OF[pick.axis][pick.sign]
		ensureRange(b.CFrame:PointToWorldSpace(Vector3.FromNormalId(face) * (b.Size / 2)))

		local measuring = not L.step
		local single = measuring or L.oneByOne
		local n = 1
		if not single then
			n = math.clamp(math.floor(math.abs(pick.err) / L.step + 0.5), 1, CONFIG.RESIZE_MAX - calls)
		end
		local word = ((pick.err > 0) ~= L.invert) and "increase" or "decrease"
		local before = faceCoord(b, pick.axis, pick.sign)
		local dist
		for i = 1, n do
			if job.cancelled then
				return false
			end
			-- the same pause is kept between faces and blocks too
			local rest = (job.lastShape or 0) + (L.gap or CONFIG.RESIZE_GAP) - os.clock()
			if rest > 0 then
				task.wait(rest)
			end
			b = liveBrick(it) or b
			local hit = b.CFrame:PointToWorldSpace(Vector3.FromNormalId(face) * (b.Size / 2))
			dist = distTo(hit)
			remote:FireServer(b, face, hit, word)
			job.lastShape = os.clock()
		end
		calls = calls + n
		job.lastSend = os.clock()

		local goal = not single and (it.tpos[pick.axis] + pick.sign * it.tsize[pick.axis] / 2) or nil
		local after, changed = Smart.awaitFace(job, it, b, pick.axis, pick.sign, goal)
		b = after
		reachNote(job, changed, dist)
		if not changed then
			stuck = stuck + 1
			-- the calls may have come too close together
			L.gap = math.min(CONFIG.RESIZE_GAP_MAX, (L.gap or CONFIG.RESIZE_GAP) * 1.5)
			if stuck == 1 then
				Tools.refresh(job, "Shape")
			elseif stuck == 2 and L.step then
				L.step = nil -- measure again, the old numbers may be wrong
			elseif stuck <= 3 and not flipped then
				flipped = true
				L.invert = not L.invert
			elseif stuck >= 4 then
				return false
			end
		else
			stuck = 0
			local moved = (faceCoord(b, pick.axis, pick.sign) - before) * pick.sign
			if measuring then
				if math.abs(moved) > 0.01 and math.abs(moved) <= 4 then
					L.step = math.abs(moved)
					L.invert = ((word == "increase") ~= (moved > 0))
				end
			elseif moved * pick.err < 0 or math.abs(moved) > n * L.step + 0.05 then
				L.step = nil -- not what was measured before
			elseif not single and math.abs(moved) < n * L.step - 0.05 then
				-- some calls were ignored: leave more time between them from now on
				local gap = L.gap or CONFIG.RESIZE_GAP
				if gap >= CONFIG.RESIZE_GAP_MAX then
					L.oneByOne = true
				else
					L.gap = math.min(CONFIG.RESIZE_GAP_MAX, gap * 1.5)
				end
			end
			local _, newTotal = faceErrors(b, it.tpos, it.tsize)
			if newTotal >= total - 0.001 then
				worse = worse + 1
				if worse >= 4 then
					return false
				end
			else
				worse = 0
			end
		end
	end
	return false
end

local function colorOk(it, b)
	return colorClose(b.Color, it.color) or colorClose(b.Color, it.snapped)
end

-- Paints one block and waits for the answer. If the word it tries makes a different
-- material, it moves to the next word and remembers what each one really does.
local function paintItem(job, it)
	local b = liveBrick(it)
	if not b then
		return false
	end
	if brickPainted(it, b) then
		return true
	end
	local mat = it.matName
	local words = Smart.materialWords(mat)
	local given = mat ~= nil and job.noWord[mat]
	if given and b:IsA("BasePart") and colorOk(it, b) then
		return false
	end
	local index, silent, fails = 1, 0, 0
	while index <= #words do
		if job.cancelled then
			return false
		end
		b = liveBrick(it)
		if not b then
			return false
		end
		local remote = Smart.remote(job, "Paint")
		local hit = brickTopHit(b) or brickPosition(b)
		if not remote or not hit then
			return false
		end
		local word = words[index]
		ensureRange(hit)
		local dist = distTo(hit)
		local wasColor, wasMat = b.Color, b.Material
		local hadColor = colorOk(it, b)
		remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.PAINT_MODE, it.color, word, "")
		it.paintFired = true
		local answered = false
		local t0 = os.clock()
		while os.clock() - t0 < Smart.patience(job) do
			task.wait()
			local nb = liveBrick(it)
			if nb and (brickPainted(it, nb) or nb.Material ~= wasMat or not colorClose(nb.Color, wasColor)) then
				answered = true
				break
			end
		end
		if answered then
			task.wait() -- color and material can land a frame apart
		end
		local nb = liveBrick(it)
		if not nb then
			return false
		end
		if nb:IsA("BasePart") and nb.Material ~= wasMat then
			Smart.learnWord(word, nb.Material.Name)
		end
		if brickPainted(it, nb) then
			job.anyPaint = true
			reachNote(job, true, dist)
			return true
		end
		if nb:IsA("BasePart") and not colorClose(nb.Color, wasColor) and brickPainted(it, nb, true) then
			serverSnaps = true
			job.anyPaint = true
			return true
		end
		if given then
			return false
		end
		if answered then
			job.anyPaint = true
			silent = 0
			index = index + 1
		elseif hadColor then
			-- right color already: nothing changing means the word isn't the one
			index = index + 1
			fails = fails + 1
		else
			silent = silent + 1
			fails = fails + 1
			reachNote(job, false, dist)
			if silent == 1 then
				Tools.refresh(job, "Paint")
			else
				silent = 0
				index = index + 1
			end
		end
		if not job.anyPaint and fails >= CONFIG.PAINT_TRIES * 2 then
			return false -- painting isn't working at all
		end
	end
	if mat then
		job.noWord[mat] = true
	end
	return false
end

local function setCollide(job, it)
	for try = 1, 2 do
		local b = liveBrick(it)
		if not b then
			return false
		end
		if collideOk(it, b) then
			return true
		end
		if job.cancelled or (not job.collideWorks and job.collideFails >= 3) then
			return false
		end
		if try == 2 then
			Tools.refresh(job, "Paint")
		end
		local remote = Smart.remote(job, "Paint")
		if not remote then
			return false
		end
		local hit = brickTopHit(b) or brickPosition(b)
		ensureRange(hit)
		remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.COLLIDE_MODE, it.color, CONFIG.COLLIDE_WORD, "")
		local t0 = os.clock()
		while os.clock() - t0 < Smart.patience(job) * 2.5 do
			task.wait()
			local nb = liveBrick(it)
			if nb and collideOk(it, nb) then
				job.collideWorks = true
				return true
			end
		end
	end
	job.collideFails = job.collideFails + 1
	return false
end

local function orderItems(job, items)
	local n = #items
	local TOL = 0.3
	local x0, y0, z0, x1, y1, z1 = {}, {}, {}, {}, {}, {}
	local grid, bigs = {}, {}
	local function cid(ix, iy, iz)
		return ((ix + 32768) * 65536 + (iz + 32768)) * 8192 + (iy + 4096)
	end
	local lowest = math.huge
	for i, it in ipairs(items) do
		local p, h = it.tpos, it.tsize / 2
		x0[i], y0[i], z0[i] = p.X - h.X, p.Y - h.Y, p.Z - h.Z
		x1[i], y1[i], z1[i] = p.X + h.X, p.Y + h.Y, p.Z + h.Z
		lowest = math.min(lowest, y0[i])

		local ax, bx = math.floor(x0[i] / G), math.floor((x1[i] - 0.01) / G)
		local ay, by = math.floor(y0[i] / G), math.floor((y1[i] - 0.01) / G)
		local az, bz = math.floor(z0[i] / G), math.floor((z1[i] - 0.01) / G)
		if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) > 600 then
			bigs[#bigs + 1] = i
		else
			for ix = ax, bx do
				for iy = ay, by do
					for iz = az, bz do
						local k = cid(ix, iy, iz)
						local cell = grid[k]
						if not cell then
							cell = {}
							grid[k] = cell
						end
						cell[#cell + 1] = i
					end
				end
			end
		end
		if i % 3000 == 0 then
			task.wait()
		end
	end

	local function touch(i, j)
		local gx = math.max(x0[i] - x1[j], x0[j] - x1[i])
		local gy = math.max(y0[i] - y1[j], y0[j] - y1[i])
		local gz = math.max(z0[i] - z1[j], z0[j] - z1[i])
		if gx > TOL or gy > TOL or gz > TOL then
			return false
		end
		local overlapping = 0
		if gx < -0.1 then
			overlapping = overlapping + 1
		end
		if gy < -0.1 then
			overlapping = overlapping + 1
		end
		if gz < -0.1 then
			overlapping = overlapping + 1
		end
		return overlapping >= 2
	end

	local adj = {}
	local function neighbors(i)
		local list = adj[i]
		if list then
			return list
		end
		list = {}
		adj[i] = list
		local ax, bx = math.floor((x0[i] - TOL) / G), math.floor((x1[i] + TOL) / G)
		local ay, by = math.floor((y0[i] - TOL) / G), math.floor((y1[i] + TOL) / G)
		local az, bz = math.floor((z0[i] - TOL) / G), math.floor((z1[i] + TOL) / G)
		local seen = { [i] = true }
		if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) <= 20000 then
			for ix = ax, bx do
				for iy = ay, by do
					for iz = az, bz do
						local cell = grid[cid(ix, iy, iz)]
						if cell then
							for _, j in ipairs(cell) do
								if not seen[j] then
									seen[j] = true
									if touch(i, j) then
										list[#list + 1] = j
									end
								end
							end
						end
					end
				end
			end
		end
		for _, j in ipairs(bigs) do
			if not seen[j] then
				seen[j] = true
				if touch(i, j) then
					list[#list + 1] = j
				end
			end
		end
		return list
	end

	setFilter()
	local seed = {}
	for i, it in ipairs(items) do
		if y0[i] <= lowest + 0.5 then
			seed[i] = true
		else
			local h = y1[i] - y0[i]
			local oy = y0[i] + math.min(0.3, h * 0.5)
			local res = workspace:Raycast(
				Vector3.new((x0[i] + x1[i]) / 2, oy, (z0[i] + z1[i]) / 2),
				Vector3.new(0, -(oy - y0[i] + 0.7), 0),
				rayParams
			)
			if res then
				seed[i] = true
			end
		end
		if i % 1500 == 0 then
			task.wait()
		end
	end

	local sorted = {}
	for i = 1, n do
		sorted[i] = i
	end
	table.sort(sorted, function(a, b)
		if y0[a] ~= y0[b] then
			return y0[a] < y0[b]
		end
		if x0[a] ~= x0[b] then
			return x0[a] < x0[b]
		end
		if z0[a] ~= z0[b] then
			return z0[a] < z0[b]
		end
		return a < b
	end)
	task.wait()

	local order, placed, deferred = {}, {}, {}
	local function release(i)
		local stack = { i }
		while #stack > 0 do
			local k = table.remove(stack)
			if not placed[k] then
				placed[k] = true
				order[#order + 1] = items[k]
				for _, m in ipairs(neighbors(k)) do
					if deferred[m] and not placed[m] then
						deferred[m] = nil
						stack[#stack + 1] = m
					end
				end
			end
		end
	end
	local function hasPlacedNeighbor(i)
		for _, m in ipairs(neighbors(i)) do
			if placed[m] then
				return true
			end
		end
		return false
	end
	for c, i in ipairs(sorted) do
		if not placed[i] then
			if seed[i] or hasPlacedNeighbor(i) then
				release(i)
			else
				deferred[i] = true
			end
		end
		if c % 1500 == 0 then
			task.wait()
		end
	end

	for i = 1, n do
		local refs = {}
		for k, j in ipairs(neighbors(i)) do
			refs[k] = items[j]
		end
		items[i].nbr = refs
		if i % 1500 == 0 then
			task.wait()
		end
	end

	local islands = 0
	for _, i in ipairs(sorted) do
		if not placed[i] then
			placed[i] = true
			order[#order + 1] = items[i]
			islands = islands + 1
		end
	end
	return order, islands
end

---------------------------------------------------------------- sending paint without waiting
function Smart.sendPaint(job, it, b)
	local remote = Smart.remote(job, "Paint")
	local hit = brickTopHit(b) or brickPosition(b)
	if not remote or not hit then
		return
	end
	Smart.approach(job, hit)
	local word = matWord(it.matName)
	remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.PAINT_MODE, it.color, word, "")
	it.paintFired = true
	Smart.pace(job)
end

function Smart.sendCollide(job, it, b)
	local remote = Smart.remote(job, "Paint")
	local hit = brickTopHit(b) or brickPosition(b)
	if not remote or not hit then
		return
	end
	Smart.approach(job, hit)
	remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.COLLIDE_MODE, it.color, CONFIG.COLLIDE_WORD, "")
	Smart.pace(job)
end

-- Paint and collide. The first brick of each material waits for the game's answer.
-- After that the calls are sent without waiting, and everything is checked at the end.
function Smart.dress(job, it)
	local b = liveBrick(it)
	if not b then
		return
	end
	if not brickPainted(it, b) then
		local mat = tostring(it.matName)
		if job.proven[mat] then
			Smart.sendPaint(job, it, b)
		elseif paintItem(job, it) then
			-- only send blind once the word for this material is known for sure
			job.proven[mat] = it.matName == nil or Smart.wordFor(it.matName) ~= nil
			job.painted = job.painted + 1
		else
			job.unpainted[#job.unpainted + 1] = it
		end
	end
	if job.cancelled then
		return
	end
	b = liveBrick(it)
	if b and not collideOk(it, b) then
		if job.collideWorks then
			Smart.sendCollide(job, it, b)
		else
			setCollide(job, it)
		end
	end
end

function Smart.sizeKey(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

-- The new brick at this spot, if the game has made it, and whether it is exact.
function Smart.arrived(it, mine)
	local other
	for _, p in ipairs(partsAround(it.tpos, Vector3.new(0.2, 0.2, 0.2))) do
		if not claimed[p] and (not mine or p:IsDescendantOf(mine)) then
			if Smart.exactBrick(it, p) then
				return p, true
			end
			other = p
		end
	end
	return other, false
end

-- How many of these bricks still have the wrong paint or collide setting.
function Smart.wrong(list)
	local out = {}
	for i, it in ipairs(list) do
		local b = it.brick and liveBrick(it)
		if b and (not brickPainted(it, b) or not collideOk(it, b)) then
			out[#out + 1] = it
		end
		if i % 500 == 0 then
			task.wait()
		end
	end
	return out
end

-- Wait until paint changes stop arriving.
function Smart.awaitPaint(job, list)
	Smart.settleSends(job)
	local count = #Smart.wrong(list)
	local t0, quiet = os.clock(), os.clock()
	while count > 0 and os.clock() - quiet < Smart.lag() and os.clock() - t0 < 8 and not job.cancelled do
		task.wait(0.1)
		local now = #Smart.wrong(list)
		if now < count then
			count, quiet = now, os.clock()
		end
	end
end

-- Paints everything that is still wrong in one quick sweep.
function Smart.paintBatch(job, list, ui)
	Smart.settleSends(job)
	for _ = 1, 2 do
		local todo = Smart.wrong(list)
		if #todo == 0 or job.cancelled then
			return
		end
		for i, it in ipairs(todo) do
			if job.cancelled then
				return
			end
			Smart.dress(job, it)
			ui(i, #todo, "Painting")
		end
		Smart.awaitPaint(job, todo)
	end
end

-- Resize (if needed), then paint a brick that is already standing.
function Smart.finishItem(job, it)
	local brick = liveBrick(it)
	if not brick then
		return "failed"
	end
	mover.speed = needsResize(it) and CONFIG.SLOW_SPEED or CONFIG.MOVE_SPEED
	if needsResize(it) then
		local fine = false
		for round = 1, 3 do
			if resizeBrick(job, it) then
				fine = true
				break
			end
			if job.cancelled then
				break
			end
			if round < 3 then
				Tools.refresh(job, "Shape")
			end
		end
		if fine then
			job.sized = job.sized + 1
		else
			job.unsized[#job.unsized + 1] = it
		end
	end
	if job.cancelled then
		return "cancelled"
	end
	Smart.dress(job, it)
	return "ok"
end

local function processItem(job, it)
	local brick, how = placeItem(job, it)
	if not brick then
		return how
	end
	claim(it, brick)
	it.lastPos, it.lastSize = brick.Position, brick.Size
	if how == "new" or how == "stub" then
		job.placed = job.placed + 1
	else
		job.skipped = job.skipped + 1
	end
	return Smart.finishItem(job, it)
end

---------------------------------------------------------------- answer times and build order

-- How long to give the game to answer, based on how fast it has really been answering.
function Smart.patience(job)
	return math.clamp((job.peak or Smart.lag()) * 1.5 + 0.3, 0.9, CONFIG.BUILD_WAIT)
end

function Smart.heard(job, sent)
	local took = os.clock() - sent
	job.peak = math.max(took, (job.peak or took) * 0.98)
end

-- Bottom layer first, rows snaking back and forth, so each brick is right beside the last one.
function Smart.buildOrder(list)
	local lowX, highX, lowZ, highZ = math.huge, -math.huge, math.huge, -math.huge
	for _, it in ipairs(list) do
		lowX, highX = math.min(lowX, it.tpos.X), math.max(highX, it.tpos.X)
		lowZ, highZ = math.min(lowZ, it.tpos.Z), math.max(highZ, it.tpos.Z)
	end
	-- rows run along the longer side
	local run, step = "X", "Z"
	if highZ - lowZ > highX - lowX then
		run, step = "Z", "X"
	end

	local layers, heights = {}, {}
	for i, it in ipairs(list) do
		it.order = i
		local h = math.floor((it.tpos.Y - it.tsize.Y / 2) * 2 + 0.5)
		local r = math.floor(it.tpos[step] * 2 + 0.5)
		local layer = layers[h]
		if not layer then
			layer = { rows = {}, keys = {} }
			layers[h] = layer
			heights[#heights + 1] = h
		end
		local row = layer.rows[r]
		if not row then
			row = {}
			layer.rows[r] = row
			layer.keys[#layer.keys + 1] = r
		end
		row[#row + 1] = it
		if i % 1500 == 0 then
			task.wait()
		end
	end
	table.sort(heights)

	local out, forward, upward = {}, true, true
	for n, h in ipairs(heights) do
		local layer = layers[h]
		table.sort(layer.keys)
		for k = 1, #layer.keys do
			local row = layer.rows[layer.keys[upward and k or (#layer.keys - k + 1)]]
			table.sort(row, function(a, b)
				if a.tpos[run] ~= b.tpos[run] then
					return a.tpos[run] < b.tpos[run]
				end
				return a.order < b.order
			end)
			for j = 1, #row do
				out[#out + 1] = row[forward and j or (#row - j + 1)]
			end
			forward = not forward
		end
		upward = not upward -- the next layer starts where this one ended
		if n % 20 == 0 then
			task.wait()
		end
	end
	return out
end

---------------------------------------------------------------- temporary supports
-- A brick can only be made by clicking a surface or copying a neighbor. When the preset hangs in
-- thin air, or no face of a spot can be clicked, a short line of spare blocks is built from the
-- nearest surface up to it. Those blocks are deleted again when the load is over.

-- Every grid cell the build itself will fill. Supports stay out of them.
function Smart.plannedCells(list)
	local set = {}
	for i, it in ipairs(list) do
		local lo, hi = it.tpos - it.tsize / 2, it.tpos + it.tsize / 2
		for x = math.floor((lo.X + 0.05) / G), math.floor((hi.X - 0.05) / G) do
			for y = math.floor((lo.Y + 0.05) / G), math.floor((hi.Y - 0.05) / G) do
				for z = math.floor((lo.Z + 0.05) / G), math.floor((hi.Z - 0.05) / G) do
					set[key(x, y, z)] = true
				end
			end
		end
		if i % 1500 == 0 then
			task.wait()
		end
	end
	return set
end

-- Something a block can be put against. Invisible trigger zones and players don't count.
function Smart.isSolid(p)
	if p.Parent and p.Parent:FindFirstChildOfClass("Humanoid") then
		return false
	end
	return p.CanCollide or p.Transparency < 0.95
end

-- A ray that looks through anything that isn't solid.
function Smart.solidRay(from, vec)
	local skip = { ghostFolder, hlFolder, player.Character }
	for _ = 1, 5 do
		rayParams.FilterDescendantsInstances = skip
		local res = workspace:Raycast(from, vec, rayParams)
		if not res or Smart.isSolid(res.Instance) then
			return res
		end
		skip[#skip + 1] = res.Instance
	end
	return nil
end

function Smart.cellFree(site, c)
	if site.planned[key(c[1], c[2], c[3])] then
		return false
	end
	overlapAll.FilterDescendantsInstances = { ghostFolder, hlFolder, player.Character }
	local parts = workspace:GetPartBoundsInBox(CFrame.new(cellCenter(c[1], c[2], c[3])), Vector3.new(0.5, 0.5, 0.5), overlapAll)
	for _, p in ipairs(parts) do
		if Smart.isSolid(p) then
			return false
		end
	end
	return true
end

-- A surface that, when clicked, puts a block in this cell.
function Smart.groundAt(site, c)
	local from = cellCenter(c[1], c[2], c[3])
	local root, mine = bricksRoot(), myFolder()
	for _, d in ipairs(DIRS) do
		local dir = d[1]
		local res = Smart.solidRay(from, dir * (G + 0.05))
		local p = res and res.Instance
		if p and not site.bad[p] then
			if root and p:IsDescendantOf(root) then
				-- copying a brick copies its size, so only a full block will do
				if
					(site.loose or (mine and p:IsDescendantOf(mine)))
					and Smart.sameSpot(p.Size, Vector3.new(G, G, G))
					and Smart.sameSpot(p.Position - dir * G, from)
				then
					return { inst = p, face = normalFace(p, -dir), hit = p.Position - dir * (G / 2), brick = true }
				end
			else
				local x, y, z = cellOf(res.Position + res.Normal * (G / 2))
				if x == c[1] and y == c[2] and z == c[3] then
					return { inst = p, face = normalFace(p, res.Normal), hit = res.Position }
				end
			end
		end
	end
	return nil
end

function Smart.backwards(list)
	local out = {}
	for i = #list, 1, -1 do
		out[#out + 1] = list[i]
	end
	return out
end

-- A route is the cells to fill, from the surface to the cell beside the brick.
-- First way: a straight line out from one of the brick's sides.
function Smart.lineRoute(site, ends)
	local best
	for _, e in ipairs(ends) do
		for _, d in ipairs(DIRS) do
			local dir = d[1]
			local from = cellCenter(e[1], e[2], e[3])
			local res = Smart.solidRay(from, dir * (CONFIG.SUPPORT_MAX * G))
			local far = res and math.ceil((res.Position - from).Magnitude / G) or 0
			local walked, c = {}, e
			for k = 1, math.min(far + 1, CONFIG.SUPPORT_MAX) do
				if (best and k >= #best.cells) or (k > 1 and not Smart.cellFree(site, c)) then
					break
				end
				walked[#walked + 1] = c
				local ground = Smart.groundAt(site, c)
				if ground then
					best = { cells = Smart.backwards(walked), ground = ground }
					break
				end
				c = { c[1] + dir.X, c[2] + dir.Y, c[3] + dir.Z }
			end
		end
	end
	return best
end

-- Second way: the shortest route around whatever is in the way (close range).
function Smart.searchRoute(site, ends, limit)
	local queue, seen = {}, {}
	for _, e in ipairs(ends) do
		queue[#queue + 1] = e
		seen[key(e[1], e[2], e[3])] = true
	end
	local i = 1
	while i <= #queue and i <= limit do
		local c = queue[i]
		local ground = Smart.groundAt(site, c)
		if ground then
			local cells = {}
			while c do
				cells[#cells + 1] = c
				c = c.from
			end
			return { cells = cells, ground = ground }
		end
		for _, d in ipairs(DIRS) do
			local n = { c[1] + d[1].X, c[2] + d[1].Y, c[3] + d[1].Z, from = c }
			local k = key(n[1], n[2], n[3])
			if not seen[k] then
				seen[k] = true
				if Smart.cellFree(site, n) then
					queue[#queue + 1] = n
				end
			end
		end
		i = i + 1
		if i % 100 == 0 then
			task.wait()
		end
	end
	return nil
end

-- Third way, for a preset out over nothing: head for the ground you are standing on.
function Smart.walkRoute(site, ends)
	local root = getRoot()
	if not root then
		return nil
	end
	local stand = (mover.holding and mover.origin.Position) or root.Position
	local res = Smart.solidRay(stand, Vector3.new(0, -60, 0))
	if not res then
		return nil
	end
	local tx, ty, tz = cellOf(res.Position + Vector3.new(0, G / 2, 0))
	local target = { tx, ty, tz }
	local best
	for _, e in ipairs(ends) do
		for _, order in ipairs({ { 1, 3, 2 }, { 3, 1, 2 }, { 2, 1, 3 } }) do
			local c, walked = e, { e }
			local ground = Smart.groundAt(site, c)
			for _, a in ipairs(order) do
				while not ground and c[a] ~= target[a] and #walked < CONFIG.SUPPORT_MAX do
					local n = { c[1], c[2], c[3] }
					n[a] = n[a] + (target[a] > n[a] and 1 or -1)
					if not Smart.cellFree(site, n) then
						break
					end
					c = n
					walked[#walked + 1] = c
					ground = Smart.groundAt(site, c)
				end
				if ground or c[a] ~= target[a] then
					break
				end
			end
			if ground and (not best or #walked < #best.cells) then
				best = { cells = Smart.backwards(walked), ground = ground }
			end
		end
	end
	return best
end

function Smart.supportRoute(site, it)
	local home = { math.floor(it.tpos.X / G), math.floor(it.tpos.Y / G), math.floor(it.tpos.Z / G) }
	local flush, rest = {}, {}
	for _, d in ipairs(DIRS) do
		local a, s = d[2], d[3]
		local plane = it.tpos[a] + s * it.tsize[a] / 2
		local n, gap
		if s > 0 then
			n = math.ceil((plane - 0.05) / G)
			gap = n * G - plane
		else
			n = math.floor((plane + 0.05) / G) - 1
			gap = plane - (n + 1) * G
		end
		local c = { home[1], home[2], home[3], side = d, gap = gap }
		c[(a == "X" and 1) or (a == "Y" and 2) or 3] = n
		if Smart.cellFree(site, c) then
			local list = gap <= 0.5 and flush or rest
			list[#list + 1] = c
		end
	end
	local ends = #flush > 0 and flush or rest
	if #ends == 0 then
		return nil
	end
	-- other people's blocks only if there is no other way (some games don't allow building on them)
	for _, loose in ipairs({ false, true }) do
		site.loose = loose
		local line = Smart.lineRoute(site, ends)
		if line and #line.cells <= 4 then
			return line
		end
		local route = Smart.searchRoute(site, ends, 500) or line or Smart.walkRoute(site, ends)
		if route then
			return route
		end
	end
	return nil
end

-- One block of a support: click the surface, or copy the block before it.
function Smart.supportBlock(job, from, want)
	for attempt = 1, 3 do
		if job.cancelled or not from.inst.Parent then
			return nil
		end
		local remote = Smart.remote(job, "Build")
		if not remote then
			return nil
		end
		job.standAt = from.hit
		mover.speed = CONFIG.MOVE_SPEED
		ensureRange(from.hit, from.hit, attempt > 1 and CONFIG.RETRY_SAFE or nil)
		if job.cancelled then
			return nil
		end
		local before = {}
		for _, p in ipairs(partsAround(want, REGION)) do
			before[p] = true
		end
		local dist = distTo(from.hit)
		job.tried[key(cellOf(want))] = true
		remote:FireServer(from.inst, from.face, from.hit, modeWord("normal"))
		-- wait for the answer even if Stop was pressed, so this block gets cleaned up too
		local brick = newBrickNear({}, want, before, math.max(1, Smart.patience(job)))
		reachNote(job, brick ~= nil, dist)
		if brick then
			claim({}, brick) -- so it is never mistaken for part of the build
			job.scaffold[#job.scaffold + 1] = brick
			return brick
		end
	end
	return nil
end

-- Builds a route block by block. Returns the last block, or nil and the step that was refused.
function Smart.raise(job, route)
	local brick
	for i, c in ipairs(route.cells) do
		local from, want = route.ground, cellCenter(c[1], c[2], c[3])
		if i > 1 then
			local prev = route.cells[i - 1]
			local dir = Vector3.new(c[1] - prev[1], c[2] - prev[2], c[3] - prev[3])
			from = { inst = brick, face = normalFace(brick, dir), hit = brick.Position + dir * (G / 2) }
			want = brick.Position + dir * G
		end
		brick = Smart.supportBlock(job, from, want)
		if not brick then
			return nil, i
		end
	end
	return brick
end

function Smart.support(job, it)
	for _ = 1, 3 do
		local route = Smart.supportRoute(job.site, it)
		if not route or job.cancelled then
			return false
		end
		setStatus("Building a temporary support...")
		local brick, refused = Smart.raise(job, route)
		if brick then
			-- a brick that sits off the grid needs the last support block nudged up against it
			local last = route.cells[#route.cells]
			if last.gap > 0.5 then
				local d = last.side
				local a = d[2]
				local pos = brick.Position
				local goal = it.tpos[a] + d[3] * (it.tsize[a] / 2 + G / 2)
				resizeBrick(job, { tpos = pos + d[1] * d[3] * (goal - pos[a]), tsize = Vector3.new(G, G, G), brick = brick })
			end
			return true
		end
		if job.cancelled then
			return false
		end
		-- that way is refused: remember it and look for another
		if refused == 1 and route.ground.brick then
			job.site.bad[route.ground.inst] = true
		else
			local c = route.cells[refused]
			job.site.planned[key(c[1], c[2], c[3])] = true
		end
	end
	return false
end

-- Nothing more can be placed: give each separate group of stuck bricks something to hang on to.
function Smart.addSupports(job, stuck, all)
	if not job.site then
		job.site = { planned = Smart.plannedCells(all), bad = {} }
	end
	local waiting, seen = {}, {}
	for _, it in ipairs(stuck) do
		waiting[it] = true
	end
	local added = 0
	for _, first in ipairs(stuck) do
		if job.cancelled or job.supportFails >= 4 then
			break
		end
		if not seen[first] then
			seen[first] = true
			local group, i = { first }, 1
			while i <= #group do
				for _, n in ipairs(group[i].nbr or {}) do
					if waiting[n] and not seen[n] then
						seen[n] = true
						group[#group + 1] = n
					end
				end
				i = i + 1
			end
			local tries = 0
			for _, it in ipairs(group) do
				if tries >= 3 or job.cancelled or job.supportFails >= 4 then
					break
				end
				if not it.supported then
					it.supported = true
					tries = tries + 1
					if Smart.support(job, it) then
						job.supportFails = 0
						added = added + 1
						break
					end
					job.supportFails = job.supportFails + 1
				end
			end
		end
	end
	return added > 0
end

-- Takes the supports away again. Returns how many could not be removed.
function Smart.clearSupports(job)
	-- support blocks that showed up after we stopped waiting for them
	for _, p in ipairs(job.made or {}) do
		if p.Parent and not claimed[p] and job.tried[key(cellOf(p.Position))] then
			claim({}, p)
			job.scaffold[#job.scaffold + 1] = p
		end
	end
	-- a call that was only slow, then sent again, can leave two bricks in one spot
	for _, p in ipairs(job.made or {}) do
		if p.Parent and not claimed[p] then
			for _, q in ipairs(partsAround(p.Position, Vector3.new(0.2, 0.2, 0.2))) do
				if q ~= p and claimed[q] and Smart.sameSpot(q.Position, p.Position) and Smart.sameSpot(q.Size, p.Size) then
					claim({}, p)
					job.scaffold[#job.scaffold + 1] = p
					job.twins = (job.twins or 0) + 1
					break
				end
			end
		end
	end
	-- a block that turned up after the script stopped waiting for it is taken out again
	for _, p in ipairs(job.made or {}) do
		if p.Parent and not claimed[p] then
			local late = false
			for _, a in ipairs(job.asked or {}) do
				if Smart.sameSpot(p.Size, a.size) and (p.Position - a.pos).Magnitude < a.slack then
					late = true
					break
				end
			end
			if late then
				-- never remove one that is exactly a part of the save and still needed
				for _, it in ipairs(job.queue or {}) do
					if Smart.exactBrick(it, p) and not (it.brick and it.brick.Parent) then
						claim(it, p)
						late = false
						break
					end
				end
			end
			if late then
				claim({}, p)
				job.scaffold[#job.scaffold + 1] = p
				job.twins = (job.twins or 0) + 1
			end
		end
	end
	local list = Smart.backwards(Smart.liveOnes(job.scaffold))
	if #list == 0 then
		return 0
	end
	local remote, name = Smart.deleteRemote()
	if not remote then
		return #list
	end
	setStatus("Removing the temporary supports...")
	job.cleaning = true -- may still walk after Stop was pressed
	for i, p in ipairs(list) do
		remote:FireServer(p, Smart.deletePoint(p))
		if i % CONFIG.DELETE_BURST == 0 then
			task.wait(CONFIG.DELETE_DELAY)
		end
	end
	Smart.settle(list)
	local left = Smart.liveOnes(list)
	if #left > 0 then
		-- some games want the Delete tool in your hand, or you closer
		Smart.hushStart()
		Smart.hold(name)
		task.wait(0.3)
		local misses = 0
		for _, p in ipairs(left) do
			if p.Parent then
				ensureRange(p.Position, p.Position)
				if Smart.tryDelete(remote, p) then
					misses = 0
				else
					misses = misses + 1
					if misses >= 4 then
						break
					end
				end
			end
		end
	end
	job.cleaning = false
	return #Smart.liveOnes(list)
end

---------------------------------------------------------------- signs
-- Takes the signs out of the list of bricks: one entry for each sign.
function Smart.splitSigns(cells)
	local bricks, signs, byId = {}, {}, {}
	for _, it in ipairs(cells) do
		if not it.sign then
			bricks[#bricks + 1] = it
		else
			local lo, hi = it.tpos - it.tsize / 2, it.tpos + it.tsize / 2
			local s = it.sg and byId[it.sg]
			if not it.sg then
				-- an older save: parts stacked on each other are one sign
				for _, o in ipairs(signs) do
					local mid = (o.lo + o.hi) / 2
					if not o.sg and math.abs(mid.X - it.tpos.X) < 1 and math.abs(mid.Z - it.tpos.Z) < 1
						and lo.Y <= o.hi.Y + 0.1 and hi.Y >= o.lo.Y - 0.1
					then
						s = o
						break
					end
				end
			end
			if s then
				s.lo = Vector3.new(math.min(s.lo.X, lo.X), math.min(s.lo.Y, lo.Y), math.min(s.lo.Z, lo.Z))
				s.hi = Vector3.new(math.max(s.hi.X, hi.X), math.max(s.hi.Y, hi.Y), math.max(s.hi.Z, hi.Z))
				s.text = s.text or it.text
			else
				s = { lo = lo, hi = hi, sg = it.sg, text = it.text }
				signs[#signs + 1] = s
				if it.sg then
					byId[it.sg] = s
				end
			end
		end
	end
	return bricks, signs
end

-- Places one sign with the same call the game's Sign tool makes: surface, face, point.
-- It gives up after two tries, so a sign can never hold up the load.
function Smart.placeSign(job, s)
	local mid, size = (s.lo + s.hi) / 2, s.hi - s.lo
	for _, p in ipairs(partsAround(mid, Vector3.new(0.4, math.max(0.4, size.Y * 0.8), 0.4))) do
		if Smart.signOwner(p) then
			return "there"
		end
	end
	local tries = 0
	for _, d in ipairs(DIRS) do -- the ground first, then walls, then a ceiling
		if job.cancelled or tries >= 2 then
			break
		end
		local dir, axis = d[1], d[2]
		local reach = size[axis] / 2 + ((axis == "Y" and d[3] < 0) and 6 or 1.5)
		local res = Smart.solidRay(mid, dir * reach)
		if res then
			local remote = Smart.remote(job, CONFIG.SIGN_TOOL)
			if not remote then
				return "notool"
			end
			ensureRange(res.Position, res.Position)
			if job.cancelled then
				break
			end
			tries = tries + 1
			local made = {}
			local conn = (bricksRoot() or workspace).DescendantAdded:Connect(function(p)
				local mine = myFolder()
				if p:IsA("BasePart") and (p.Position - res.Position).Magnitude <= size.Magnitude + 4
					and ((mine and p:IsDescendantOf(mine)) or Smart.signOwner(p))
				then
					made[#made + 1] = p
				end
			end)
			remote:FireServer(res.Instance, normalFace(res.Instance, res.Normal), res.Position)
			local t0 = os.clock()
			local longest = math.max(1.5, Smart.patience(job) * 1.5)
			while #made == 0 and os.clock() - t0 < longest and not job.cancelled do
				task.wait()
			end
			task.wait(0.1)
			conn:Disconnect()
			if #made > 0 then
				local known = {}
				for _, p in ipairs(job.made or {}) do
					known[p] = true
				end
				for _, p in ipairs(made) do
					claim({}, p) -- not a stray block: the clean-up must leave it
					if job.made and not known[p] then
						job.made[#job.made + 1] = p -- so Undo removes it too
					end
				end
				return "new"
			end
		end
	end
	return "failed"
end

local function finishJob(job)
	job.done = true
	currentJob = nil
	state.busy = false
	setProgress(1, "")
	Smart.endLoad(job)
	refreshLoadButtons()
end

local function runLoad(job)
	local ok, err = pcall(function()
		-- (a brand new server may not have the Bricks folder until the first block is placed)
		if not bricksRoot() then
			workspace:WaitForChild("Bricks", 1)
		end
		job.scaffold, job.tried, job.supportFails, job.borrowFails = {}, {}, 0, 0
		detectPaintMode()
		Smart.watchLoad(job)

		setStatus("Getting your tools ready...")
		Smart.holdAll()
		if not getToolRemote("Build") then
			notify("Couldn't find the game's Build tool in your Backpack.", 4)
			setStatus("Not loaded: you don't have the Build tool.")
			return
		end
		if not getToolRemote("Shape") then
			notify("No Shape tool found: bricks can't be resized.", 4)
		end
		if not getToolRemote("Paint") then
			notify("No Paint tool found: bricks can't be painted.", 4)
		end

		setStatus("Preparing the bricks...")
		local items, signs = Smart.splitSigns(buildCells(job.prep, job.ox, job.oy, job.oz, job.rot))
		if #signs > 0 and not Smart.findTool(CONFIG.SIGN_TOOL) then
			notify("No Sign tool found: signs will be skipped.", 4)
		end
		local total = #items
		local extras, oldSave = 0, (job.prep.data.v or 1) < 2
		for _, it in ipairs(items) do
			if it.extra then
				extras = extras + 1
			end
		end
		setStatus("Ordering " .. fmtInt(total) .. " bricks...")
		local queue, islands = orderItems(job, items)
		items = nil
		queue = Smart.buildOrder(queue)
		job.queue = queue
		job.streak = 0

		claimed = {}
		for i, it in ipairs(queue) do
			local kind, existing = findExisting(it)
			if kind == "done" then
				claim(it, existing)
			end
			if i % 500 == 0 then
				task.wait()
			end
		end
		job.t0 = os.clock()

		local lastUi = 0
		local abortMsg

		local function ui(done, count, label)
			local now = os.clock()
			if now - lastUi < 0.25 and done < count then
				return
			end
			lastUi = now
			local eta = ""
			local el = now - job.t0
			if job.done_n >= 5 and el > 5 and label ~= "Fixing" and label ~= "Painting" and label ~= "Turbo" then
				eta = "   ~" .. fmtTime(el / job.done_n * (total - job.done_n)) .. " left"
			end
			setProgress(done / math.max(1, count), string.format("%s  %s / %s%s", label, fmtInt(done), fmtInt(count), eta))
		end

		local function runList(list, label)
			local out = {} -- bricks that could not be placed this time
			local n = #list
			for i, it in ipairs(list) do
				if job.cancelled or abortMsg then
					break
				end

				local sum, cnt = Vector3.zero, 0
				for j = i, math.min(i + CONFIG.LOOKAHEAD - 1, n) do
					sum = sum + list[j].tpos
					cnt = cnt + 1
				end
				job.standAt = sum / cnt

				local res = processItem(job, it)
				if res == "ok" then
					job.streak = 0
					job.quick = false
					job.anyOk = true
					job.done_n = job.done_n + 1
				elseif res == "unsupported" then
					it.stuck = res
					out[#out + 1] = it
				elseif res == "failed" then
					it.stuck = res
					out[#out + 1] = it
					job.streak = job.streak + 1
					if job.streak >= CONFIG.QUICK_AFTER then
						job.quick = true
						if not job.warned and not job.anyOk then
							job.warned = true
							notify("The game isn't accepting these spots yet. Still trying. Press Stop to give up.", 6)
						end
					end
				elseif res == "notool" then
					abortMsg = "The game's Build tool disappeared from your inventory."
				elseif res == "cancelled" then
					break
				end
				ui(i, n, label)
				if CONFIG.BUILD_DELAY > 0 then
					task.wait(CONFIG.BUILD_DELAY)
				elseif i % 25 == 0 then
					task.wait()
				end
			end
			return out
		end

		local function fixLeftovers()
			mover.speed = CONFIG.SLOW_SPEED
			for _ = 1, CONFIG.RESIZE_PASSES do
				if #job.unsized == 0 or job.cancelled then
					break
				end
				local still, fixed = {}, 0
				for i, it in ipairs(job.unsized) do
					if job.cancelled then
						break
					end
					if not needsResize(it) or resizeBrick(job, it) then
						job.sized = job.sized + 1
						fixed = fixed + 1
					else
						still[#still + 1] = it
					end
					ui(i, #job.unsized, "Fixing")
				end
				job.unsized = still
				if fixed == 0 then
					break
				end
			end
			for _ = 1, 2 do
				if #job.unpainted == 0 or job.cancelled then
					break
				end
				local still, fixed = {}, 0
				for i, it in ipairs(job.unpainted) do
					if job.cancelled then
						break
					end
					if paintItem(job, it) then
						job.painted = job.painted + 1
						fixed = fixed + 1
					else
						still[#still + 1] = it
					end
					ui(i, #job.unpainted, "Fixing")
				end
				job.unpainted = still
				if fixed == 0 then
					break
				end
			end
		end

		-- Paint (and set collide on) every built block that doesn't match the save yet.
		local function paintPass()
			mover.speed = CONFIG.SLOW_SPEED
			Smart.paintBatch(job, queue, ui)
			local todo = {}
			for i, it in ipairs(queue) do
				local b = it.brick and liveBrick(it)
				if b and (not brickPainted(it, b) or not collideOk(it, b)) then
					todo[#todo + 1] = it
				end
				if i % 500 == 0 then
					task.wait()
				end
			end
			job.unpainted = {}
			for i, it in ipairs(todo) do
				if job.cancelled then
					break
				end
				local sum, cnt = Vector3.zero, 0
				for j = i, math.min(i + CONFIG.LOOKAHEAD - 1, #todo) do
					sum = sum + todo[j].tpos
					cnt = cnt + 1
				end
				job.standAt = sum / cnt
				local b = liveBrick(it)
				if b then
					if not brickPainted(it, b) then
						if paintItem(job, it) then
							job.painted = job.painted + 1
						else
							job.unpainted[#job.unpainted + 1] = it
						end
					end
					if not job.cancelled then
						setCollide(job, it)
					end
				end
				ui(i, #todo, "Painting")
				if i % 25 == 0 then
					task.wait()
				end
			end
		end

		local pending = runList(queue, "Building")
		local dry, before = 0, 0
		while #pending > 0 and not job.cancelled and not abortMsg do
			fixLeftovers()
			if job.done_n == before then
				-- the last pass placed nothing: give the stuck bricks something to attach to
				if dry >= 3 or (not Smart.addSupports(job, pending, queue) and dry > 0) then
					break
				end
				dry = dry + 1
				if #job.scaffold == 0 and not job.anyOk and job.supportFails == 0 then
					break -- there is nothing anywhere to build from
				end
			else
				dry = 0
			end
			before = job.done_n
			pending = runList(pending, "Retrying")
		end
		fixLeftovers()
		if not job.cancelled then
			paintPass()
			fixLeftovers()
		end

		local function check()
			local bad = { missing = {}, size = {}, paint = {}, collide = {}, count = 0 }
			local function add(list, it)
				list[#list + 1] = it
				bad.count = bad.count + 1
			end
			for i, it in ipairs(queue) do
				local b = it.brick and liveBrick(it)
				if not b then
					add(bad.missing, it)
				else
					if needsResize(it) then
						add(bad.size, it)
					end
					if not brickPainted(it, b) then
						add(bad.paint, it)
					end
					if not collideOk(it, b) then
						add(bad.collide, it)
					end
				end
				if i % 500 == 0 then
					task.wait()
				end
			end
			return bad
		end

		local bad = nil
		if not job.cancelled and not abortMsg then
			setStatus("Checking every brick against the save...")
			task.wait(Smart.lag() * 1.5) -- let anything late arrive first
			bad = check()
			local stale = 0
			for _ = 1, CONFIG.CHECK_PASSES do
				if bad.count == 0 or job.cancelled then
					break
				end
				local before = bad.count
				job.streak = 0
				-- ones that were built and then vanished; stuck ones had their turns already
				local stuck, lost = {}, {}
				for _, it in ipairs(pending) do
					stuck[it] = true
				end
				for _, it in ipairs(bad.missing) do
					if not stuck[it] then
						lost[#lost + 1] = it
					end
				end
				runList(lost, "Adding missed")
				mover.speed = CONFIG.SLOW_SPEED
				for i, it in ipairs(bad.size) do
					if job.cancelled then
						break
					end
					resizeBrick(job, it)
					ui(i, #bad.size, "Fixing")
				end
				if not job.cancelled then
					paintPass()
				end
				task.wait(Smart.lag() * 1.5)
				bad = check()
				stale = (bad.count >= before) and stale + 1 or 0
				if stale >= 2 then
					break
				end
			end
		end
		local leftOver = Smart.clearSupports(job)
		local supports = #job.scaffold - (job.twins or 0)

		-- signs go on last, when everything they stand on is there
		local signsDone = 0
		if not abortMsg and Smart.findTool(CONFIG.SIGN_TOOL) then
			mover.speed = CONFIG.MOVE_SPEED
			for i, s in ipairs(signs) do
				if job.cancelled then
					break
				end
				setStatus(string.format("Placing signs  %d / %d", i, #signs))
				local res = Smart.placeSign(job, s)
				if res == "new" or res == "there" then
					signsDone = signsDone + 1
				elseif res == "notool" then
					break
				end
			end
		end
		mover.finish(CONFIG.RETURN_AFTER)

		local msg
		if job.cancelled then
			msg = string.format("Stopped. %s of %s bricks were done.", fmtInt(job.placed + job.skipped), fmtInt(total))
		elseif not bad then
			msg = abortMsg
		else
			msg = string.format("Loaded '%s': %s of %s bricks in %s.", job.label, fmtInt(total - #bad.missing), fmtInt(total), fmtTime(os.clock() - job.t0))
			local left = {}
			local function note(list, text)
				if #list > 0 then
					left[#left + 1] = fmtInt(#list) .. " " .. text
				end
			end
			local floating = false
			for _, it in ipairs(pending) do
				floating = floating or it.stuck == "unsupported"
			end
			local refused = false
			for _, it in ipairs(pending) do
				refused = refused or it.stuck == "failed"
			end
			note(
				bad.missing,
				(refused and not job.anyOk and "missing (the game accepted no blocks at all: check the Build tool and stand near the preset)")
					or (floating and "missing (no surface found to reach them from)")
					or "missing (the game refused those spots)"
			)
			note(bad.size, "not the exact size or spot")
			note(bad.paint, "with the wrong color or material")
			note(bad.collide, "with the wrong collide setting")
			if #left > 0 then
				msg = msg .. " Still off: " .. table.concat(left, ", ") .. "."
			else
				msg = msg .. (oldSave and " Checked: size, spot, color and material match."
					or " Checked: size, spot, color, material and collide all match.")
			end
			if extras > 0 then
				msg = msg .. string.format(" See-through, shape, decal, light or tilt details are saved but can't be rebuilt (bricks affected: %s).", fmtInt(extras))
			end
			if oldSave then
				msg = msg .. " Old save with no collide info: save the build again."
			end
		end
		if #signs > 0 and not job.cancelled then
			msg = msg .. string.format(" Signs placed: %d of %d.", signsDone, #signs)
			local written = false
			for _, s in ipairs(signs) do
				if s.text then
					written = true
					print("[BuildSaver] sign text: " .. s.text)
				end
			end
			if written then
				msg = msg .. " Sign text isn't typed in for you; it's listed in the console."
			end
		end
		if job.copied > 0 then
			msg = msg .. string.format(" (%s copied from a neighbor, %s of them reshaped)", fmtInt(job.copied), fmtInt(job.reshaped))
		end
		local unknown = {}
		for name in pairs(job.noWord) do
			unknown[#unknown + 1] = name
		end
		if #unknown > 0 then
			msg = msg .. " No paint word made: " .. table.concat(unknown, ", ") .. "."
		end
		local equips = 0
		for _, c in pairs(job.reequips) do
			equips = equips + c
		end
		if equips > 0 and not job.cancelled then
			msg = msg .. string.format(" (tools re-equipped %d times)", equips)
		end
		if leftOver > 0 then
			msg = msg .. string.format(" %s spare or support blocks are still there: ", fmtInt(leftOver))
				.. (Smart.deleteRemote() and "the game wouldn't delete them." or "you don't have the Delete tool.")
		elseif supports > 0 then
			msg = msg .. string.format(" (%s temporary support blocks used and removed)", fmtInt(supports))
		end
		notify(msg, 10)
		setStatus(msg)
	end)
	if job.scaffold then
		pcall(Smart.clearSupports, job) -- only finds something if the load ended on an error
	end
	if not ok then
		warn("[BuildSaver] " .. tostring(err))
		notify("The load stopped because of an error (see the console).", 5)
		setStatus("Error: " .. tostring(err))
	end
	Smart.releaseAll()
	mover.finish(CONFIG.RETURN_AFTER)
	finishJob(job)

	task.delay(0.2, function()
		if state.windowOpen and not state.minimized then
			equipTool("Remote Cellar")
		end
	end)
end

local function startLoad()
	if currentJob then
		currentJob.cancelled = true
		return
	end
	local prep = state.prepared
	if not prep then
		notify("Pick a saved build first.", 3)
		return
	end
	local ox, oy, oz = getOrigin()
	if not ox then
		notify("Couldn't work out where to place the build.", 3)
		return
	end
	local job = {
		cancelled = false, done = false,
		prep = prep, ox = ox, oy = oy, oz = oz, rot = state.rot,
		burst = 0, lastSend = 0, proven = {},
		asked = {},
		noWord = {}, reshaped = 0, crowdFails = 0,
		label = prep.name or "build",
		reach = CONFIG.RANGE_SAFE, okDist = 0, collideWorks = false, collideFails = 0,
		reequips = {},
		okMode = { normal = 0, detailed = 0 }, failMode = { normal = 0, detailed = 0 },
		placed = 0, skipped = 0, sized = 0, painted = 0, done_n = 0, anyOk = false,
		copied = 0,
		unsized = {}, unpainted = {},
	}
	currentJob = job
	state.busy = true
	refreshLoadButtons()
	task.spawn(runLoad, job)
end

local function stopLoad()
	if currentJob then
		currentJob.cancelled = true
	end
end

local UI = { saveRows = {}, loadRows = {}, autoName = true, lastAuto = "", W = 380, H = 282 }

local gui = make("ScreenGui", {
	Name = "SofiBuildSaver",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 9999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
extras[#extras + 1] = gui
do
	local ok = pcall(function()
		gui.Parent = (type(gethui) == "function" and gethui()) or CoreGui
	end)
	if not ok or not gui.Parent then
		gui.Parent = player:WaitForChild("PlayerGui")
	end
end

local function viewport()
	local s = gui.AbsoluteSize
	if s.X < 50 or s.Y < 50 then
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(1280, 720)
	end
	return s
end

local function uiScaleFor()
	local vp = viewport()
	local fit = math.min(vp.X / 700, (vp.Y * 0.62) / UI.H)
	-- on a monitor it grows with the screen, so the small text stays readable
	if Smart.onPC() then
		return math.clamp(math.min(fit, vp.Y / 800), 0.7, 1.5)
	end
	return math.clamp(fit, 0.5, 1)
end

local function label(parent, p)
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Font = p.Font or Enum.Font.Gotham,
		TextSize = p.Size or 11,
		TextColor3 = p.Color or C.text,
		Text = p.Text or "",
		TextXAlignment = p.AlignX or Enum.TextXAlignment.Left,
		TextYAlignment = p.AlignY or Enum.TextYAlignment.Center,
		Position = p.Position or UDim2.new(),
		Size = p.SizeU or UDim2.new(1, 0, 0, 14),
		TextTruncate = p.Wrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
		TextWrapped = p.Wrapped or false,
		RichText = p.Rich or false,
		LayoutOrder = p.Order or 0,
	}, parent)
end

local function gradButton(parent, iconName, text, c0, c1, height, order)
	local b = make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height or 30),
		LayoutOrder = order or 0,
	}, parent)
	corner(b, 8)
	local g = gradient(b, c0, c1, 0)
	local content = addContent(b, iconName, text, { color = Color3.new(1, 1, 1), textSize = 12, iconSize = 14 })
	track(b.MouseEnter:Connect(function()
		tween(b, { BackgroundTransparency = 0.15 })
	end))
	track(b.MouseLeave:Connect(function()
		tween(b, { BackgroundTransparency = 0 })
	end))
	local function setColors(a, bb)
		g.Color = ColorSequence.new(a, bb)
	end
	return b, setColors, content
end

local function makeScroll(parent, pos, size)
	local sf = make("ScrollingFrame", {
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Position = pos,
		Size = size,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.accent,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, parent)
	corner(sf, 8)
	stroke(sf, C.stroke, 1, 0.3)
	pad(sf, 5, 5, 7, 5)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
	return sf
end

local function makeDraggable(handle, target)
	local dragging, dragInput, startPos, startFrame = false, nil, nil, nil
	track(handle.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging, dragInput = true, input
			startPos, startFrame = input.Position, target.Position
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					c:Disconnect()
					dragging = false
				end
			end)
		end
	end))
	track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		local isMove = input.UserInputType == Enum.UserInputType.MouseMovement
			and dragInput.UserInputType == Enum.UserInputType.MouseButton1
		if input == dragInput or isMove then
			local d = input.Position - startPos
			local vp = viewport()
			target.Position = UDim2.fromScale(
				math.clamp(startFrame.X.Scale + d.X / vp.X, 0.05, 0.95),
				math.clamp(startFrame.Y.Scale + d.Y / vp.Y, 0.08, 0.95)
			)
		end
	end))
end

local function showHint()
	local intro = make("TextLabel", {
		Name = "Intro",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.14, 0),
		Size = UDim2.fromOffset(600, 60),
		BackgroundTransparency = 1,
		RichText = true,
		Text = 'Use <font color="#FFD878">"/autobuild"</font> to use the tool. It will be in your inventory.',
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		TextColor3 = C.text,
		TextWrapped = true,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 70,
	}, gui)
	make("UIScale", { Scale = math.clamp(viewport().X / 950, 0.6, 1) }, intro)
	TweenService:Create(intro, TweenInfo.new(0.6), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(7, function()
		pcall(function()
			TweenService:Create(intro, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
		task.delay(1, function()
			pcall(function()
				intro:Destroy()
			end)
		end)
	end)
end

do
	local ContentProvider = game:GetService("ContentProvider")

	local introGui = make("ScreenGui", {
		Name = "SofiBuildSaverIntro",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	pcall(function()
		introGui.ScreenInsets = Enum.ScreenInsets.None
	end)
	introGui.Parent = gui.Parent
	extras[#extras + 1] = introGui

	local black = make("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, introGui)

	local vp = viewport()
	local side = math.floor(math.min(vp.X, vp.Y) * 0.6)

	local ids = { CONFIG.INTRO_LOGO, CONFIG.INTRO_SECOND }
	for _, id in ipairs(CONFIG.INTRO_FRAMES) do
		ids[#ids + 1] = id
	end

	local function thumbnail(id)
		return "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420"
	end

	local function imageFor(id)
		local ok, image = pcall(function()
			local object = game:GetObjects("rbxassetid://" .. id)[1]
			local found = object:IsA("Decal") and object.Texture or nil
			object:Destroy()
			return found
		end)
		if ok and type(image) == "string" and image ~= "" then
			return image
		end
		return thumbnail(id)
	end

	local pictures = {}
	for i, id in ipairs(ids) do
		pictures[i] = make("ImageLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(side, side),
			ScaleType = Enum.ScaleType.Fit, Image = thumbnail(id), ImageTransparency = 1, ZIndex = 2,
		}, introGui)
	end

	local credit = make("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.45, math.floor(side / 2) + 8), Size = UDim2.new(1, 0, 0, 34),
		Font = Enum.Font.GothamBlack, TextSize = math.clamp(math.floor(side / 12), 16, 30),
		TextColor3 = Color3.new(1, 1, 1), TextTransparency = 1, Text = CONFIG.INTRO_CREDIT, ZIndex = 3,
	}, introGui)

	local function alive()
		return introGui.Parent ~= nil
	end

	local function fade(obj, goal, seconds)
		if alive() then
			tween(obj, goal, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(seconds)
		end
	end

	local function loadPictures()
		local left, done = #ids, false
		for i, id in ipairs(ids) do
			task.spawn(function()
				pictures[i].Image = imageFor(id)
				left = left - 1
			end)
		end
		task.spawn(function()
			while left > 0 do
				task.wait()
			end
			pcall(function()
				ContentProvider:PreloadAsync(pictures)
			end)
			done = true
		end)
		local t0 = os.clock()
		while not done and os.clock() - t0 < 6 do
			task.wait()
		end
	end

	task.spawn(function()
		local ok, err = pcall(function()
			fade(black, { BackgroundTransparency = 0 }, 0.4)
			loadPictures()

			tween(credit, { TextTransparency = 0 }, TweenInfo.new(0.6))
			fade(pictures[1], { ImageTransparency = 0 }, 0.6)
			task.wait(1.6)
			tween(credit, { TextTransparency = 1 }, TweenInfo.new(0.5))
			fade(pictures[1], { ImageTransparency = 1 }, 0.5)

			fade(pictures[2], { ImageTransparency = 0 }, 0.6)
			task.wait(1.2)
			fade(pictures[2], { ImageTransparency = 1 }, 0.4)

			local shown = nil
			for _ = 1, CONFIG.INTRO_LOOPS do
				for i = 3, #pictures do
					if not alive() then
						return
					end
					pictures[i].ImageTransparency = 0
					if shown and shown ~= pictures[i] then
						shown.ImageTransparency = 1
					end
					shown = pictures[i]
					task.wait(CONFIG.INTRO_FRAME_TIME)
				end
			end

			fade(black, { BackgroundTransparency = 1 }, 1.8)
			task.wait(0.6)
			if shown then
				fade(shown, { ImageTransparency = 1 }, 1.2)
			end
		end)
		if not ok then
			warn("[BuildSaver] intro: " .. tostring(err))
		end
		if alive() then
			introGui:Destroy()
			showHint()
		end
	end)
end

do
	local toast = make("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -200),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		ZIndex = 60,
	}, gui)
	corner(toast, 10)
	stroke(toast, C.accent, 1.5, 0.25)
	pad(toast, 12, 8, 12, 8)
	local tScale = make("UIScale", { Scale = uiScaleFor() }, toast)
	local text = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = C.text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, toast)
	local token = 0
	notify = function(msg, secs)
		token = token + 1
		local my = token
		text.Text = tostring(msg)
		tScale.Scale = uiScaleFor()
		tween(toast, { Position = UDim2.new(0.5, 0, 0, 12) }, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		task.delay(secs or 4, function()
			if my == token and toast.Parent then
				tween(toast, { Position = UDim2.new(0.5, 0, 0, -200) }, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
			end
		end)
	end
end

do
	local W, H = UI.W, UI.H
	local window = make("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.78, 0.5),
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 10,
	}, gui)
	corner(window, 12)
	stroke(window, C.stroke, 1.5)
	local winScale = make("UIScale", { Scale = uiScaleFor() }, window)
	UI.window, UI.winScale = window, winScale

	local header = make("Frame", { Name = "Header", BackgroundColor3 = C.panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 32) }, window)
	corner(header, 12)
	make("Frame", { BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 12) }, header)
	local hline = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 32), Size = UDim2.new(1, 0, 0, 2) }, window)
	gradient(hline, C.accent, C.accent2, 0)
	local badge = Icons.make("phone", header, 18, C.accent)
	badge.Position = UDim2.fromOffset(10, 7)
	label(header, { Text = "Remote Cellar", Size = 13, Font = Enum.Font.GothamBlack, Position = UDim2.fromOffset(34, 0), SizeU = UDim2.new(0, 120, 1, 0) })
	label(header, { Text = "Build Saver", Size = 10, Color = C.dim, Font = Enum.Font.GothamMedium, AlignX = Enum.TextXAlignment.Right, Position = UDim2.new(0, 0, 0, 0), SizeU = UDim2.new(1, -38, 1, 0) })
	makeDraggable(header, window)

	-- X closes the window; the round button that appears opens it again.
	local closeBtn = makeButton(header, { Text = "X", Size = UDim2.fromOffset(24, 22), Position = UDim2.new(1, -30, 0, 5), Color = C.card, Radius = 6 })
	local openBtn = makeButton(gui, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromScale(0.93, 0.3), Color = C.panel, Radius = 24, Stroke = C.accent })
	openBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	openBtn.Visible = false
	local openIcon = Icons.make("phone", openBtn, 20, C.accent)
	openIcon.Position = UDim2.fromOffset(14, 7)
	UI.openLabel = label(openBtn, { Text = "Open", Size = 9, Font = Enum.Font.GothamBold, AlignX = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 30), SizeU = UDim2.new(1, 0, 0, 12) })
	UI.openButton = openBtn
	makeDraggable(openBtn, openBtn)
	local pressAt = nil
	track(openBtn.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			pressAt = openBtn.Position
		end
	end))
	track(openBtn.Activated:Connect(function()
		if pressAt then
			local vp = viewport()
			local dx = (openBtn.Position.X.Scale - pressAt.X.Scale) * vp.X
			local dy = (openBtn.Position.Y.Scale - pressAt.Y.Scale) * vp.Y
			if math.abs(dx) + math.abs(dy) > 10 then
				return -- it was dragged, not tapped
			end
		end
		UI.minimize(false)
	end))
	track(closeBtn.Activated:Connect(function()
		UI.minimize(true)
	end))

	local tabs = make("Frame", { Name = "Tabs", BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 28) }, window)
	local function tabButton(iconName, text, x, width)
		local b = make("TextButton", {
			Text = "", BackgroundTransparency = 1, AutoButtonColor = false, BorderSizePixel = 0,
			Position = UDim2.new(x, 0, 0, 0), Size = UDim2.new(width, 0, 1, -2),
		}, tabs)
		local content = addContent(b, iconName, text, { color = C.dim, textSize = 11, iconSize = 13, gap = 6 })
		return b, content
	end
	local tabSave, tabSaveContent = tabButton("disk", "Save Builds", 0, 0.34)
	local tabLoad, tabLoadContent = tabButton("folder", "Load / Saved Builds", 0.34, 0.4)
	local tabSettings, tabSettingsContent = tabButton("gear", "Settings", 0.74, 0.26)
	local underline = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(0.34, 0, 0, 2) }, tabs)
	gradient(underline, C.accent, C.accent2, 0)
	UI.tabSave, UI.tabLoad, UI.underline = tabSave, tabLoad, underline
	UI.tabSaveContent, UI.tabLoadContent = tabSaveContent, tabLoadContent
	UI.tabSettingsContent = tabSettingsContent

	local body = make("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 1, -84) }, window)
	UI.saveTab = make("Frame", { Name = "SaveTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, body)
	pad(UI.saveTab, 8)
	UI.loadTab = make("Frame", { Name = "LoadTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
	pad(UI.loadTab, 8)

	UI.settingsTab = make("Frame", { Name = "SettingsTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
	pad(UI.settingsTab, 8)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, UI.settingsTab)
	makeToggle(UI.settingsTab, "Auto chat message when executed", Settings.autoMessage, function(v)
		Settings.autoMessage = v
		saveSettings()
		setStatus(v and "The message will be sent next time." or "The message is off from now on.")
	end, 1)
	label(UI.settingsTab, {
		Text = 'Message: "' .. CONFIG.CHAT_MESSAGE .. '"', Size = 10, Color = C.dim, Wrapped = true,
		SizeU = UDim2.new(1, 0, 0, 30), Order = 2,
	})

	local footer = make("Frame", { Name = "Footer", BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 22) }, window)
	corner(footer, 12)
	make("Frame", { BackgroundColor3 = C.panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 12) }, footer)
	local barBack = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, footer)
	local barFill = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, barBack)
	gradient(barFill, C.accent, C.accent2, 0)
	local status = label(footer, { Text = "Ready.", Size = 10, Color = C.dim, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(10, 4), SizeU = UDim2.new(1, -20, 1, -4) })

	setStatus = function(t)
		status.Text = tostring(t or "")
	end
	local barToken = 0
	setProgress = function(f, text)
		barToken = barToken + 1
		local my = barToken
		tween(barFill, { Size = UDim2.new(math.clamp(f or 0, 0, 1), 0, 1, 0) }, TweenInfo.new(0.12))
		UI.openLabel.Text = (state.busy and (f or 0) < 1) and (math.floor((f or 0) * 100) .. "%") or "Open"
		if text and text ~= "" then
			setStatus(text)
		end
		if (f or 0) >= 1 then
			task.delay(1.4, function()
				if my == barToken and barFill.Parent then
					tween(barFill, { Size = UDim2.new(0, 0, 1, 0) }, TweenInfo.new(0.2))
				end
			end)
		end
	end

	track(tabSave.Activated:Connect(function()
		UI.setTab("save")
	end))
	track(tabLoad.Activated:Connect(function()
		UI.setTab("load")
	end))
	track(tabSettings.Activated:Connect(function()
		UI.setTab("settings")
	end))
end

track(RunService.RenderStepped:Connect(function()
	if Smart.gz.drag or Smart.gz.over then
		overGui = true
		return
	end
	local m = UserInputService:GetMouseLocation()
	-- frames are measured from under Roblox's top bar, the mouse from the screen's edge
	local origin = gui.AbsolutePosition
	local over = false
	for _, frame in ipairs({ UI.window, UI.openButton, Smart.Area and Smart.Area.frame }) do
		if frame.Visible then
			local p, size = frame.AbsolutePosition - origin, frame.AbsoluteSize
			if m.X >= p.X and m.X <= p.X + size.X and m.Y >= p.Y and m.Y <= p.Y + size.Y then
				over = true
			end
		end
	end
	overGui = over
end))

track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	UI.winScale.Scale = uiScaleFor()
end))

-- Everything below hangs off the Smart table (no new top-level locals).

---------------------------------------------------------------- smart saving area
Smart.Area = { on = false, held = false, points = {}, token = 0 }

-- The box that covers the 4 positions, widened to whole grid cells.
function Smart.areaRect()
	local pts = Smart.Area.points
	if #pts < 4 then
		return nil
	end
	local x0, z0, x1, z1, base = math.huge, math.huge, -math.huge, -math.huge, math.huge
	for _, p in ipairs(pts) do
		local cx, cz = math.floor(p.X / G), math.floor(p.Z / G)
		x0, z0 = math.min(x0, cx * G), math.min(z0, cz * G)
		x1, z1 = math.max(x1, (cx + 1) * G), math.max(z1, (cz + 1) * G)
		base = math.min(base, p.Y - 3)
	end
	return x0, z0, x1, z1, base
end

-- Every brick whose center is inside the box, at any height.
function Smart.areaParts()
	local x0, z0, x1, z1 = Smart.areaRect()
	local root = bricksRoot()
	local all, inside = {}, {}
	if not x0 or not root then
		return inside
	end
	partsIn(root, all)
	for i, p in ipairs(all) do
		local pos = p.Position
		if pos.X > x0 and pos.X < x1 and pos.Z > z0 and pos.Z < z1 then
			inside[#inside + 1] = p
		end
		if i % CONFIG.SCAN_YIELD == 0 then
			task.wait()
		end
	end
	return inside
end

function Smart.areaPart(size, cf, transparency)
	local p = overlayPart(size, cf, C.ghost, transparency)
	p.Parent = Smart.Area.folder
	return p
end

function Smart.areaDraw()
	local A = Smart.Area
	if not A.folder then
		A.folder = make("Folder", { Name = "SofiBuildSaverArea" }, workspace)
		extras[#extras + 1] = A.folder
	end
	A.folder:ClearAllChildren()
	A.token = A.token + 1
	A.parts = nil
	if not A.on then
		return
	end
	for i, p in ipairs(A.points) do
		local post = Smart.areaPart(Vector3.new(0.6, 8, 0.6), CFrame.new(p.X, p.Y + 1, p.Z), 0.25)
		local tag = make("BillboardGui", { Size = UDim2.fromOffset(26, 26), StudsOffset = Vector3.new(0, 5.5, 0), AlwaysOnTop = true }, post)
		label(tag, {
			Text = tostring(i), Size = 18, Font = Enum.Font.GothamBlack, Color = C.select,
			AlignX = Enum.TextXAlignment.Center, SizeU = UDim2.fromScale(1, 1),
		})
	end
	local x0, z0, x1, z1, base = Smart.areaRect()
	if not x0 then
		return
	end
	local token = A.token
	task.spawn(function()
		local parts = Smart.areaParts()
		if token ~= A.token then
			return
		end
		local top = base + 24
		for _, p in ipairs(parts) do
			top = math.max(top, p.Position.Y + p.Size.Y / 2 + 2)
		end
		local h, y = top - base, (top + base) / 2
		local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
		Smart.areaPart(Vector3.new(x1 - x0, h, 0.2), CFrame.new(mx, y, z0), 0.8)
		Smart.areaPart(Vector3.new(x1 - x0, h, 0.2), CFrame.new(mx, y, z1), 0.8)
		Smart.areaPart(Vector3.new(0.2, h, z1 - z0), CFrame.new(x0, y, mz), 0.8)
		Smart.areaPart(Vector3.new(0.2, h, z1 - z0), CFrame.new(x1, y, mz), 0.8)
		A.parts = parts
		setStatus(fmtInt(#parts) .. " bricks inside the area.")
		Hl.show({ parts = parts })
	end)
end

-- While the area is up, the yellow highlight shows the bricks inside it.
Smart.plainShow = Hl.show
function Hl.show(g)
	local A = Smart.Area
	if A.on and A.parts then
		g = { parts = A.parts }
	end
	return Smart.plainShow(g)
end

function Smart.areaSync()
	local A = Smart.Area
	if not A.frame then
		return
	end
	A.frame.Visible = A.on and A.held
	A.title.Text = "AREA  " .. #A.points .. "/4"
end

function Smart.setPos()
	local A = Smart.Area
	if #A.points >= 4 then
		notify("All 4 positions are set. Press Undo pos. to change one.", 3)
		return
	end
	local root = getRoot()
	if not root then
		return
	end
	A.points[#A.points + 1] = root.Position
	Smart.areaSync()
	Smart.areaDraw()
	notify(#A.points < 4 and string.format("Position %d of 4 set. Walk to the next corner.", #A.points)
		or "Area ready. Press Save build.", 2)
end

function Smart.undoPos()
	local A = Smart.Area
	if #A.points == 0 then
		notify("There's no position to undo.", 2)
		return
	end
	table.remove(A.points)
	Hl.clear()
	Smart.areaSync()
	Smart.areaDraw()
	if state.selected and state.windowOpen and state.tab == "save" then
		task.spawn(Hl.show, state.selected)
	end
	notify(string.format("Removed position %d.", #A.points + 1), 2)
end

function Smart.saveArea()
	if UI.saving then
		return
	end
	if #Smart.Area.points < 4 then
		notify(string.format("Set all 4 positions first (%d of 4).", #Smart.Area.points), 3)
		return
	end
	UI.saving = true
	UI.refreshSaveButton()
	task.spawn(function()
		local ok, err = pcall(function()
			local parts = Smart.areaParts()
			if #parts == 0 then
				notify("There are no bricks inside the area.", 3)
				return
			end
			local typed = UI.nameBox.Text
			local base = (not UI.autoName and typed ~= "") and typed or "Area"
			local name = FS.uniqueName(cleanName(base))
			local saved, count = Library.save(name, parts, "Smart area", function(f)
				setProgress(f * 0.95, string.format("Saving...  %d%%", math.floor(f * 100)))
			end)
			if not saved then
				notify("Couldn't save: " .. tostring(count), 6)
				return
			end
			setProgress(1, string.format("Saved '%s' - %s bricks", saved, fmtInt(count)))
			notify(string.format("Saved '%s' (%s bricks inside the area).", saved, fmtInt(count)), 5)
			refreshSaves()
		end)
		if not ok then
			notify("Couldn't save: " .. tostring(err), 6)
		end
		UI.saving = false
		UI.refreshSaveButton()
	end)
end

function Smart.areaToggle(v)
	local A = Smart.Area
	A.on = v
	if not A.frame then
		local frame = make("Frame", {
			Name = "AreaButtons", BackgroundColor3 = C.panel, BorderSizePixel = 0, Active = true, Visible = false,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.09, 0.45), Size = UDim2.fromOffset(104, 120),
		}, gui)
		corner(frame, 10)
		stroke(frame, C.stroke, 1.2)
		-- The title doubles as a drag handle.
		local title = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18),
			Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = C.dim,
		}, frame)
		makeDraggable(title, frame)
		if Smart.onPC() then
			make("UIScale", { Scale = uiScaleFor() }, frame)
		end
		for i, spec in ipairs({
			{ "Set pos.", C.accent, Smart.setPos },
			{ "Save build", C.good, Smart.saveArea },
			{ "Undo pos.", C.cardHi, Smart.undoPos },
		}) do
			local b = makeButton(frame, {
				Text = spec[1], Color = spec[2], TextSize = 11,
				Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(5, 20 + (i - 1) * 32),
			})
			track(b.Activated:Connect(spec[3]))
		end
		A.frame, A.title = frame, title
	end
	Smart.areaSync()
	Hl.clear()
	Smart.areaDraw()
	if not v and state.selected and state.windowOpen and state.tab == "save" then
		task.spawn(Hl.show, state.selected)
	end
	setStatus(v and "Smart saving on: stand on a corner and press Set pos." or "Smart saving off.")
end

---------------------------------------------------------------- undo the last load
-- Records every brick that appears in your folder while a load is running.
function Smart.watchLoad(job)
	local made = {}
	job.made = made
	job.key = table.concat({ tostring(job.prep.name), job.ox, job.oy, job.oz, Smart.rotKey(job.rot) }, "|")
	job.watch = (bricksRoot() or workspace).DescendantAdded:Connect(function(d)
		local mine = myFolder()
		if mine and d:IsA("BasePart") and d:IsDescendantOf(mine) then
			made[#made + 1] = d
		end
	end)
end

function Smart.endLoad(job)
	local conn, made = job.watch, job.made
	if not conn then
		return
	end
	job.watch = nil
	if #made > 0 then
		local last = Smart.lastLoad
		if last and last.key == job.key then
			-- Same build in the same spot (a resumed load): undo removes both runs.
			for _, p in ipairs(last.bricks) do
				made[#made + 1] = p
			end
		end
		Smart.lastLoad = { key = job.key, bricks = made }
	end
	task.delay(0.5, function()
		conn:Disconnect()
	end)
end

-- The game's delete tool remote, wherever the tool is. It never needs to be in your hand.
function Smart.deleteRemote()
	local wanted = string.lower(CONFIG.DELETE_TOOL)
	for _, name in ipairs({ wanted, "delet", "remov", "eras", "destroy" }) do
		for _, box in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			for _, tool in ipairs(box:GetChildren()) do
				if tool:IsA("Tool") and string.find(string.lower(tool.Name), name, 1, true) then
					local remote = findIn(box, tool.Name)
					if not remote then
						for _, d in ipairs(tool:GetDescendants()) do
							if d:IsA("RemoteEvent") then
								remote = d
								break
							end
						end
					end
					if remote then
						return remote, tool.Name
					end
				end
			end
		end
	end
	return nil
end

-- The call the game's Delete tool makes: the brick, then the point that was tapped.
function Smart.deletePoint(p)
	return p.Position + Vector3.new(0, p.Size.Y / 2, 0)
end

function Smart.liveOnes(list)
	local out = {}
	for _, p in ipairs(list) do
		if p.Parent then
			out[#out + 1] = p
		end
	end
	return out
end

-- Delete one brick and wait to see whether the game accepted it.
function Smart.tryDelete(remote, p)
	remote:FireServer(p, Smart.deletePoint(p))
	local t0 = os.clock()
	while p.Parent and os.clock() - t0 < 0.8 do
		task.wait(0.03)
	end
	return not p.Parent
end

function Smart.fireDelete(job, remote, group, total)
	for _, p in ipairs(group) do
		if job.cancelled then
			return
		end
		if p.Parent then
			remote:FireServer(p, Smart.deletePoint(p))
			job.sent = job.sent + 1
			if job.sent % CONFIG.DELETE_BURST == 0 then
				local n = math.min(job.sent, total)
				setProgress(n / total, string.format("Undoing  %s / %s", fmtInt(n), fmtInt(total)))
				task.wait(CONFIG.DELETE_DELAY)
			end
		end
	end
end

-- Wait until removals stop arriving from the server.
function Smart.settle(list)
	local count = #Smart.liveOnes(list)
	local t0, quiet = os.clock(), os.clock()
	while count > 0 and os.clock() - quiet < 0.8 and os.clock() - t0 < 6 do
		task.wait(0.05)
		local now = #Smart.liveOnes(list)
		if now < count then
			count, quiet = now, os.clock()
		end
	end
end

function Smart.nearestBrick(list)
	local root = getRoot()
	local best, bestD
	for _, p in ipairs(list) do
		if p.Parent then
			local d = root and (p.Position - root.Position).Magnitude or 0
			if not bestD or d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

-- Infinite range: every brick is fired at from where you stand. Your character never moves.
-- Returns false only if the game would not accept the delete call at all.
function Smart.deleteAll(job, list, name)
	local total = #list
	local remote = Smart.deleteRemote()
	local first = Smart.nearestBrick(list)
	if first and not Smart.tryDelete(remote, first) then
		-- A tool's script may only start once it has been held, so hold it for a moment.
		Smart.hushStart()
		Smart.hold(name)
		task.wait(0.3)
		Smart.releaseAll()
		task.wait(0.1)
		if not Smart.tryDelete(remote, first) then
			return false
		end
	end
	-- Send everything, then send again whatever the server missed.
	for _ = 1, 3 do
		local left = Smart.liveOnes(list)
		if #left == 0 or job.cancelled then
			break
		end
		Smart.fireDelete(job, remote, left, total)
		Smart.settle(left)
		if #Smart.liveOnes(left) == #left then
			break
		end
	end
	return true
end

function Smart.startUndo(record)
	local remote, name = Smart.deleteRemote()
	if not remote then
		notify("Couldn't find the game's Delete tool in your Backpack.", 5)
		setStatus("No Delete tool found.")
		return
	end
	local job = { cancelled = false, reequips = {}, sent = 0 }
	currentJob = job
	state.busy = true
	refreshLoadButtons()
	task.spawn(function()
		-- Newest first, so upper bricks go before the ones under them.
		local list = {}
		for i = #record.bricks, 1, -1 do
			if record.bricks[i].Parent then
				list[#list + 1] = record.bricks[i]
			end
		end
		local t0 = os.clock()
		local ok, accepted = pcall(Smart.deleteAll, job, list, name)
		local left = Smart.liveOnes(record.bricks)
		local gone = #list - #Smart.liveOnes(list)
		record.bricks = left
		Smart.releaseAll()
		currentJob = nil
		state.busy = false
		setProgress(1, "")
		refreshLoadButtons()
		local msg
		if not ok then
			warn("[BuildSaver] " .. tostring(accepted))
			msg = "Undo stopped because of an error (see the console)."
		elseif not accepted and not job.cancelled then
			msg = "The game ignored the " .. name .. " tool, so nothing was removed. It may be checking distance."
		elseif #left > 0 then
			msg = string.format("Removed %s bricks, %s still there.", fmtInt(gone), fmtInt(#left))
		else
			msg = string.format("Removed %s bricks in %s.", fmtInt(gone), fmtTime(os.clock() - t0))
		end
		notify(msg, 8)
		setStatus(msg)
		task.delay(0.2, function()
			if state.windowOpen and not state.minimized then
				equipTool("Remote Cellar")
			end
		end)
	end)
end

-- One tap: no confirmation. The Load button turns into Stop while it runs.
function Smart.undoPressed()
	if state.busy then
		return
	end
	local record = Smart.lastLoad
	if not record or #record.bricks == 0 then
		notify("There's no loaded build to undo yet.", 3)
		return
	end
	Smart.startUndo(record)
end

function Smart.makeUndoButton(row)
	local b = makeButton(row, {
		Icon = "rotl", Text = "Undo", Size = UDim2.fromOffset(52, 28), Color = C.cardHi,
		TextSize = 10, Radius = 8, LayoutOrder = 2, IconSize = 12,
	})
	Smart.undoButton = b
	track(b.Activated:Connect(Smart.undoPressed))
end

do
	local tab = UI.saveTab
	local LEFT = 132
	local left = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, LEFT, 1, 0) }, tab)
	label(left, { Text = "BUILDERS", Size = 10, Font = Enum.Font.GothamBold, Color = C.dim, Position = UDim2.fromOffset(2, 0), SizeU = UDim2.new(1, -30, 0, 16) })
	local refreshBtn = makeButton(left, { Icon = "refresh", Size = UDim2.fromOffset(24, 16), Position = UDim2.new(1, -24, 0, 0), Color = C.card, Radius = 5, IconSize = 12 })
	local list = makeScroll(left, UDim2.fromOffset(0, 20), UDim2.new(1, 0, 1, -20))
	UI.saveList = list
	UI.saveEmpty = label(left, {
		Text = "Scanning the bricks...", Size = 11, Color = C.dim, AlignX = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 60), SizeU = UDim2.new(1, -16, 0, 60), Wrapped = true,
	})

	local right = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, LEFT + 8, 0, 0), Size = UDim2.new(1, -(LEFT + 8), 1, 0) }, tab)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, right)

	local info = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 1 }, right)
	corner(info, 8)
	stroke(info, C.stroke, 1, 0.4)
	UI.siTitle = label(info, { Text = "Nothing selected", Size = 12, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(26, 5), SizeU = UDim2.new(1, -34, 0, 15) })
	UI.siCount = label(info, { Text = "", Size = 11, Color = C.accent, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(8, 22), SizeU = UDim2.new(1, -16, 0, 13) })
	UI.siSize = label(info, { Text = "", Size = 10, Color = C.dim, Position = UDim2.fromOffset(8, 35), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.siSrc = label(info, { Text = "", Size = 9, Color = C.dim, Position = UDim2.fromOffset(8, 46), SizeU = UDim2.new(1, -16, 0, 11) })
	UI.siInfo = info

	makeToggle(right, "Highlight selected build", true, function(v)
		state.highlight = v
		if v and state.selected and state.windowOpen and state.tab == "save" then
			task.spawn(Hl.show, state.selected)
		else
			Hl.clear()
		end
	end, 2)

	local nameBox = make("TextBox", {
		BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 3,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = C.text, PlaceholderText = "Name this save...",
		PlaceholderColor3 = C.dim, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
	}, right)
	corner(nameBox, 7)
	stroke(nameBox, C.stroke, 1, 0.3)
	pad(nameBox, 8, 0, 8, 0)
	UI.nameBox = nameBox
	track(nameBox.FocusLost:Connect(function()
		if nameBox.Text ~= UI.lastAuto then
			UI.autoName = (nameBox.Text == "")
		end
	end))

	local saveBtn, setSaveColors, saveContent = gradButton(right, "disk", "Save build", C.accent, C.accent2, 30, 4)
	UI.saveBtn = saveBtn
	makeToggle(right, "Smart saving mode", false, Smart.areaToggle, 5)

	function UI.refreshSaveButton()
		if UI.saving then
			setSaveColors(C.off, C.off)
			saveContent.setIcon(nil)
			saveContent.setText("Saving...")
		elseif not state.selected then
			setSaveColors(C.off, C.off)
			saveContent.setIcon(nil)
			saveContent.setText("Pick a builder first")
		else
			setSaveColors(C.accent, C.accent2)
			saveContent.setIcon("disk")
			saveContent.setText("Save build")
		end
	end

	function UI.updateSaveInfo()
		local g = state.selected
		if UI.siIcon then
			UI.siIcon:Destroy()
			UI.siIcon = nil
		end
		if not g then
			UI.siTitle.Text = "Nothing selected"
			UI.siCount.Text = ""
			UI.siSize.Text = ""
			UI.siSrc.Text = "Pick a builder on the left."
			UI.refreshSaveButton()
			return
		end
		UI.siIcon = Icons.make(g.isAll and "globe" or "person", UI.siInfo, 13, C.accent)
		UI.siIcon.Position = UDim2.fromOffset(8, 6)
		UI.siTitle.Text = g.label
		UI.siCount.Text = fmtInt(#g.parts) .. " bricks"
		if not g.size then
			local mn, mx = boundsOf(g.parts)
			g.size = mx - mn
		end
		local function n(v)
			return math.floor(v + 0.5)
		end
		UI.siSize.Text = string.format("%d x %d x %d studs", n(g.size.X), n(g.size.Y), n(g.size.Z))
		UI.siSrc.Text = g.isAll and "Every player's bricks in workspace.Bricks"
			or ("Found by: " .. ((UI.scan and UI.scan.method) or "?"))
		UI.refreshSaveButton()
	end

	function UI.paintSaveRows()
		for _, r in ipairs(UI.saveRows) do
			local sel = (state.selected == r.g)
			r.bar.Visible = sel
			r.stroke.Transparency = sel and 0.2 or 1
			r.base = sel and C.cardHi or C.card
			tween(r.row, { BackgroundColor3 = r.base })
		end
	end

	function UI.selectGroup(g)
		state.selected = g
		UI.paintSaveRows()
		UI.updateSaveInfo()
		if g and (UI.autoName or nameBox.Text == "") then
			UI.lastAuto = cleanName(g.label)
			nameBox.Text = UI.lastAuto
			UI.autoName = true
		end
		if g and state.windowOpen and state.tab == "save" then
			task.spawn(Hl.show, g)
		else
			Hl.clear()
		end
	end

	local function addRow(g, order)
		local row = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = C.card, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order,
		}, list)
		corner(row, 7)
		local st = stroke(row, C.accent, 1.2, 1)
		local bar = make("Frame", { BackgroundColor3 = C.accent, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.5, -8), Size = UDim2.fromOffset(3, 16), Visible = false }, row)
		corner(bar, 2)
		local r = { g = g, row = row, bar = bar, stroke = st, base = C.card }
		local av = make("Frame", { BackgroundColor3 = C.cardHi, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(22, 22) }, row)
		corner(av, 11)
		if g.isAll then
			local ic = Icons.make("globe", av, 14, C.accent)
			ic.Position = UDim2.fromOffset(4, 4)
		else
			local ini = label(av, {
				Text = string.upper(string.sub(g.label, 1, 1)), Size = 11, Font = Enum.Font.GothamBold,
				AlignX = Enum.TextXAlignment.Center, SizeU = UDim2.fromScale(1, 1),
			})
			if g.userId then
				task.spawn(function()
					local ok, img = pcall(function()
						return Players:GetUserThumbnailAsync(g.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
					end)
					if ok and img and av.Parent then
						local im = make("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = img }, av)
						corner(im, 11)
						ini.Visible = false
					end
				end)
			end
		end
		label(row, { Text = g.label, Size = 11, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(36, 3), SizeU = UDim2.new(1, -40, 0, 14) })
		label(row, {
			Text = fmtInt(#g.parts) .. " bricks" .. ((g.player == player) and "  (you)" or ""),
			Size = 9, Color = C.dim, Position = UDim2.fromOffset(36, 18), SizeU = UDim2.new(1, -40, 0, 12),
		})
		row.MouseEnter:Connect(function()
			tween(row, { BackgroundColor3 = lighten(r.base, 0.08) })
		end)
		row.MouseLeave:Connect(function()
			tween(row, { BackgroundColor3 = r.base })
		end)
		row.Activated:Connect(function()
			UI.selectGroup(g)
		end)
		UI.saveRows[#UI.saveRows + 1] = r
	end

	local function clearRows()
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		UI.saveRows = {}
	end

	function UI.rescan()
		if UI.scanning then
			return
		end
		UI.scanning = true
		UI.saveEmpty.Text = "Scanning the bricks..."
		UI.saveEmpty.Visible = true
		setStatus("Scanning the bricks...")
		task.spawn(function()
			local ok, res, err = pcall(scanBuilds)
			UI.scanning = false
			if not ok then
				err, res = res, nil
			end
			if not res then
				UI.groups, UI.scan = nil, nil
				clearRows()
				state.selected = nil
				UI.updateSaveInfo()
				UI.saveEmpty.Text = tostring(err or "Couldn't read the bricks.")
				UI.saveEmpty.Visible = true
				setStatus(tostring(err or "Scan failed."))
				return
			end
			UI.scan = res
			UI.scanAt = os.clock()
			local groups = { { key = "all", label = "Entire Server", isAll = true, parts = res.all } }
			for _, g in ipairs(res.groups) do
				groups[#groups + 1] = g
			end
			UI.groups = groups

			local keepKey = state.selected and state.selected.key
			clearRows()
			state.selected = nil
			if #res.all == 0 then
				UI.saveEmpty.Text = "No bricks in the world yet."
				UI.saveEmpty.Visible = true
				UI.updateSaveInfo()
				setStatus("No bricks found.")
				return
			end
			UI.saveEmpty.Visible = false
			for i, g in ipairs(groups) do
				addRow(g, i)
			end
			local pick
			for _, g in ipairs(groups) do
				if keepKey and g.key == keepKey then
					pick = g
				end
			end
			if not pick then
				for _, g in ipairs(groups) do
					if g.player == player then
						pick = g
					end
				end
			end
			UI.selectGroup(pick or groups[1])
			setStatus(string.format("%s bricks found  (%s).", fmtInt(#res.all), res.method))
		end)
	end

	track(refreshBtn.Activated:Connect(function()
		UI.rescan()
	end))

	local function doSave()
		if UI.saving then
			return
		end
		local g = state.selected
		if not g or #g.parts == 0 then
			notify("Pick a builder (or the entire server) first.", 3)
			return
		end
		UI.saving = true
		UI.refreshSaveButton()
		task.spawn(function()
			local typed = nameBox.Text
			local base = cleanName((typed ~= "" and typed) or g.label)
			local name = FS.uniqueName(base)

			setStatus("Scanning the bricks...")
			local parts = g.parts
			local sok, res = pcall(scanBuilds)
			if sok and res then
				if g.isAll then
					parts = res.all
				else
					for _, fresh in ipairs(res.groups) do
						if fresh.key == g.key then
							parts = fresh.parts
						end
					end
				end
			end
			setProgress(0.02, "Reading " .. fmtInt(#parts) .. " bricks...")
			local ok, n, a, b, signs = pcall(Library.save, name, parts, g.label, function(f)
				setProgress(f * 0.95, string.format("Saving...  %d%%", math.floor(f * 100)))
			end)
			if ok and n then
				setProgress(1, string.format("Saved '%s' - %s bricks, %.1f KB", n, fmtInt(a), b / 1024))
				local streamed = false
				pcall(function()
					streamed = workspace.StreamingEnabled
				end)
				local signNote = (signs and signs > 0) and string.format(", signs: %d", signs) or ""
				notify(string.format("Saved '%s' (%s bricks%s). Open the Load tab to place it.", n, fmtInt(a), signNote)
					.. (streamed and " This game only loads nearby parts, so walk around big builds before saving." or ""), streamed and 9 or 5)
				refreshSaves()
				if UI.autoName then
					UI.lastAuto = cleanName(g.label)
					nameBox.Text = UI.lastAuto
				end
			else
				local msg = ok and tostring(a) or tostring(n)
				notify("Couldn't save: " .. msg, 6)
				setStatus("Couldn't save: " .. msg)
			end
			UI.saving = false
			UI.refreshSaveButton()
		end)
	end
	track(saveBtn.Activated:Connect(doSave))
	UI.refreshSaveButton()
end

do
	local tab = UI.loadTab
	local LEFT = 132
	local left = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, LEFT, 1, 0) }, tab)
	label(left, { Text = "SAVED BUILDS", Size = 10, Font = Enum.Font.GothamBold, Color = C.dim, Position = UDim2.fromOffset(2, 0), SizeU = UDim2.new(1, -30, 0, 16) })
	local refreshBtn = makeButton(left, { Icon = "refresh", Size = UDim2.fromOffset(24, 16), Position = UDim2.new(1, -24, 0, 0), Color = C.card, Radius = 5, IconSize = 12 })
	local list = makeScroll(left, UDim2.fromOffset(0, 20), UDim2.new(1, 0, 1, -20))
	UI.loadList = list
	local empty = label(left, {
		Text = "No saves yet.\nSave a build on the first tab and it will show up here.", Size = 10, Color = C.dim,
		AlignX = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 56), SizeU = UDim2.new(1, -16, 0, 70), Wrapped = true,
	})

	local right = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, LEFT + 8, 0, 0), Size = UDim2.new(1, -(LEFT + 8), 1, 0) }, tab)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, right)

	local info = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 1 }, right)
	corner(info, 8)
	stroke(info, C.stroke, 1, 0.4)
	UI.liName = label(info, { Text = "Select a saved build", Size = 12, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(8, 4), SizeU = UDim2.new(1, -16, 0, 14) })
	UI.liCount = label(info, { Text = "", Size = 10, Color = C.accent, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(8, 19), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.liPlace = label(info, { Text = "", Size = 10, Color = C.text, Position = UDim2.fromOffset(8, 31), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.liHint = label(info, { Text = "", Size = 9, Color = C.dim, Position = UDim2.fromOffset(8, 42), SizeU = UDim2.new(1, -16, 0, 11) })

	local function hrow(order, height)
		local r = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order }, right)
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center,
		}, r)
		return r
	end

	local presetRow = hrow(2, 24)
	local presetBtn, setPresetColor, presetContent = makeButton(presetRow, {
		Icon = "eye", Text = "Preset", Size = UDim2.new(1, -62, 1, 0), Color = C.card, Stroke = C.stroke, TextSize = 11, LayoutOrder = 1,
	})
	local resetBtn = makeButton(presetRow, {
		Icon = "target", Text = "Reset", Size = UDim2.fromOffset(58, 24), Color = C.cardHi, TextSize = 10, LayoutOrder = 2, IconSize = 12,
	})
	track(resetBtn.Activated:Connect(function()
		if state.pinned then
			notify("The preset is locked. " .. Smart.clickWord() .. " the lock next to the arrows first.", 3)
			return
		end
		state.nudge = { 0, 0, 0 }
		state.rot = CFrame.new()
		state.rayCell = nil
		state.locked = false
		Ghost.pose()
		refreshLoadButtons()
	end))

	makeToggle(right, "Glide to unreachable blocks", true, function(v)
		state.tp = v
	end, 4)

	local loadRow = hrow(5, 28)
	local loadBtn, setLoadColors, loadContent = gradButton(loadRow, "play", "Load build", C.accent, C.accent2, 28, 1)
	loadBtn.Size = UDim2.new(1, -118, 1, 0)
	Smart.makeUndoButton(loadRow)
	local delBtn, _, delContent = makeButton(loadRow, {
		Icon = "trash", Text = "Delete", Size = UDim2.fromOffset(58, 28), Color = Color3.fromRGB(110, 44, 52),
		TextSize = 10, Radius = 8, LayoutOrder = 3, IconSize = 12,
	})

	UI.loadReady = true
	UI.loadRight = right

	local function paintRows()
		local sel = state.selectedSave and state.selectedSave.name
		for _, r in ipairs(UI.loadRows) do
			local on = (r.meta.name == sel)
			r.bar.Visible = on
			r.stroke.Transparency = on and 0.2 or 1
			r.base = on and C.cardHi or C.card
			tween(r.row, { BackgroundColor3 = r.base })
		end
	end

	local selectToken = 0
	local function selectSave(meta)
		state.selectedSave = meta
		paintRows()
		selectToken = selectToken + 1
		local my = selectToken
		state.prepared = nil
		state.pinned = false
		Ghost.clear()
		refreshLoadButtons()
		if not meta then
			return
		end
		setStatus("Reading '" .. meta.name .. "'...")
		task.spawn(function()
			local data, err = Library.load(meta.name)
			if my ~= selectToken then
				return
			end
			if not data then
				notify(err or "Couldn't read that save.", 5)
				setStatus(err or "Couldn't read that save.")
				return
			end
			data.name = meta.name
			task.wait()
			local ok, prep = pcall(prepareBuild, data)
			if my ~= selectToken then
				return
			end
			if not ok then
				notify("That save looks damaged.", 5)
				setStatus("That save looks damaged.")
				return
			end
			state.prepared = prep
			state.nudge = { 0, 0, 0 }
			if state.preview then
				Ghost.build(prep)
				startAim()
			end
			Ghost.pose()
			refreshLoadButtons()
			setStatus(string.format("'%s' is ready: %s bricks. Press Preset to see where it will go.", meta.name, fmtInt(#prep.items)))
		end)
	end
	UI.selectSave = selectSave

	local function addRow(meta, order)
		local row = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = C.card, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 36), LayoutOrder = order,
		}, list)
		corner(row, 7)
		local st = stroke(row, C.accent, 1.2, 1)
		local bar = make("Frame", { BackgroundColor3 = C.accent, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.5, -9), Size = UDim2.fromOffset(3, 18), Visible = false }, row)
		corner(bar, 2)
		local r = { meta = meta, row = row, bar = bar, stroke = st, base = C.card }
		local ic = Icons.make("file", row, 16, C.dim)
		ic.Position = UDim2.fromOffset(8, 10)
		label(row, { Text = meta.name, Size = 11, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(30, 4), SizeU = UDim2.new(1, -34, 0, 14) })
		local when = ""
		if meta.date then
			local ok, s = pcall(os.date, "%b %d, %H:%M", meta.date)
			when = ok and s or ""
		end
		label(row, {
			Text = fmtInt(meta.count or 0) .. " bricks" .. (when ~= "" and ("  -  " .. when) or ""),
			Size = 9, Color = C.dim, Position = UDim2.fromOffset(30, 19), SizeU = UDim2.new(1, -34, 0, 12),
		})
		row.MouseEnter:Connect(function()
			tween(row, { BackgroundColor3 = lighten(r.base, 0.08) })
		end)
		row.MouseLeave:Connect(function()
			tween(row, { BackgroundColor3 = r.base })
		end)
		row.Activated:Connect(function()
			if state.busy then
				return
			end
			selectSave(meta)
		end)
		UI.loadRows[#UI.loadRows + 1] = r
	end

	refreshSaves = function()
		local ok, saves = pcall(Library.list)
		if not ok then
			saves = {}
		end
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		UI.loadRows = {}
		UI.saves = saves
		empty.Visible = #saves == 0
		if not hasFS then
			empty.Text = "No saves yet.\n(Your executor has no file functions, so saves are kept in memory until you leave.)"
		end
		local still = nil
		for i, meta in ipairs(saves) do
			addRow(meta, i)
			if state.selectedSave and state.selectedSave.name == meta.name then
				still = meta
			end
		end
		if state.selectedSave and not still then
			selectSave(nil)
		elseif still then
			state.selectedSave = still
			paintRows()
		end
		refreshLoadButtons()
	end

	track(refreshBtn.Activated:Connect(function()
		refreshSaves()
	end))

	track(presetBtn.Activated:Connect(function()
		if not state.prepared then
			notify("Pick a saved build first.", 3)
			return
		end
		setPreview(not state.preview)
	end))
	track(loadBtn.Activated:Connect(function()
		if state.busy then
			stopLoad()
			setStatus("Stopping...")
		elseif state.prepared then
			startLoad()
		else
			notify("Pick a saved build first.", 3)
		end
	end))

	local confirmUntil = 0
	track(delBtn.Activated:Connect(function()
		local meta = state.selectedSave
		if not meta or state.busy then
			return
		end
		if os.clock() > confirmUntil then
			confirmUntil = os.clock() + 3
			delContent.setText("Sure?")
			task.delay(3.1, function()
				if os.clock() >= confirmUntil and delBtn.Parent then
					delContent.setText("Delete")
				end
			end)
			return
		end
		confirmUntil = 0
		delContent.setText("Delete")
		pcall(Library.delete, meta.name)
		state.selectedSave, state.prepared = nil, nil
		Ghost.clear()
		setPreview(false)
		refreshSaves()
		notify("Deleted '" .. meta.name .. "'.", 3)
	end))

	refreshLoadButtons = function()
		local meta = state.selectedSave
		local prep = state.prepared
		if meta then
			UI.liName.Text = meta.name
			local sz = ""
			if meta.size then
				sz = string.format("  -  %d x %d x %d studs", math.floor(meta.size[1] + 0.5), math.floor(meta.size[2] + 0.5), math.floor(meta.size[3] + 0.5))
			end
			UI.liCount.Text = fmtInt(meta.count or 0) .. " bricks" .. sz
			if prep then
				local ox, oy, oz = getOrigin()
				if ox then
					local turned = "tipped"
					if state.rot.UpVector.Y > 0.5 then
						local r = state.rot.RightVector
						turned = "turn " .. (math.floor(math.deg(math.atan2(r.Z, r.X)) + 360.5) % 360) .. " deg"
					end
					UI.liPlace.Text = string.format("Place at  X %d  Y %d  Z %d  -  %s", ox * G, oy * G, oz * G, turned)
				else
					UI.liPlace.Text = ""
				end
				if state.preview then
					UI.liHint.Text = (state.pinned and ("Preset locked. " .. Smart.clickWord() .. " the lock to move it."))
						or (Smart.usingMouse()
							and (state.locked and "Drag the arrows. Click the map to re-aim." or "Click to place and show arrows.  R / T turn")
							or "Tap to place, then use the arrows.")
				else
					UI.liHint.Text = "Press Preset to see a ghost of it."
				end
			else
				UI.liPlace.Text = "Reading file..."
				UI.liHint.Text = ""
			end
		else
			UI.liName.Text = "Select a saved build"
			UI.liCount.Text = ""
			UI.liPlace.Text = ""
			UI.liHint.Text = ""
		end

		if state.preview then
			presetContent.setText("Preset on")
			setPresetColor(C.accent)
		else
			presetContent.setText("Preset")
			setPresetColor(C.card)
		end

		if state.busy then
			setLoadColors(C.bad, Color3.fromRGB(190, 60, 90))
			loadContent.setIcon("stop")
			loadContent.setText("Stop")
		elseif not prep then
			setLoadColors(C.off, C.off)
			loadContent.setIcon(nil)
			loadContent.setText(meta and "Reading..." or "Pick a build")
		else
			setLoadColors(C.accent, C.accent2)
			loadContent.setIcon("play")
			loadContent.setText("Load build")
		end
		delBtn.BackgroundTransparency = (meta and not state.busy) and 0 or 0.6
		Smart.undoButton.BackgroundTransparency = (Smart.lastLoad and #Smart.lastLoad.bricks > 0 and not state.busy) and 0 or 0.6
	end
	refreshLoadButtons()
end

---------------------------------------------------------------- Rename, Share, Add build
do
	local tab = UI.loadTab
	local copy = (type(setclipboard) == "function" and setclipboard)
		or (type(toclipboard) == "function" and toclipboard) or nil
	local paste = type(getclipboard) == "function" and getclipboard or nil
	local overlay, working = nil, false
	local addDialog, fileDialog

	local function closeDialog()
		if overlay then
			overlay:Destroy()
			overlay = nil
		end
	end

	function UI.showSave(name)
		refreshSaves()
		for _, m in ipairs(UI.saves or {}) do
			if m.name == name then
				UI.selectSave(m)
				return
			end
		end
	end

	-- a box that covers the tab; it is a button so taps don't reach what is under it
	local function dialog(title, hint)
		closeDialog()
		local d = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = C.bg, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), ZIndex = 20,
		}, tab)
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, d)
		label(d, { Text = title, Size = 13, Font = Enum.Font.GothamBold, Order = 1, SizeU = UDim2.new(1, 0, 0, 16) })
		if hint then
			label(d, { Text = hint, Size = 10, Color = C.dim, Wrapped = true, Order = 2, SizeU = UDim2.new(1, 0, 0, 40) })
		end
		overlay = d
		return d
	end

	local function buttons(d, list)
		local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 5 }, d)
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		for i, spec in ipairs(list) do
			local b = makeButton(row, {
				Text = spec[1], Color = spec[2], TextSize = 11, Size = UDim2.new(1 / #list, -4, 1, 0), LayoutOrder = i,
			})
			b.Activated:Connect(spec[3])
		end
	end

	-- returns a function that gives the typed or pasted text
	local function inputBox(d, placeholder, text)
		local box = make("TextBox", {
			BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 3,
			Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = C.text, PlaceholderText = placeholder,
			PlaceholderColor3 = C.dim, Text = text, ClearTextOnFocus = false, ClipsDescendants = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, d)
		corner(box, 7)
		pad(box, 8, 0, 8, 0)
		-- a very long paste is kept aside so the box doesn't lag
		local big, marker = nil, nil
		box:GetPropertyChangedSignal("Text"):Connect(function()
			local t = box.Text
			if #t > 2000 then
				big = t
				marker = "Pasted " .. fmtInt(#t) .. " characters"
				box.Text = marker
			elseif t ~= marker then
				big = nil
			end
		end)
		return function()
			return big or box.Text
		end
	end

	local function take(read)
		if working or state.busy then
			return
		end
		working = true
		setStatus("Adding the build...")
		task.spawn(function()
			local ok, name, count = pcall(function()
				return Library.import(read())
			end)
			working = false
			if not ok or not name then
				notify(tostring((ok and count) or "Couldn't add that build."), 6)
				setStatus("Nothing was added.")
				return
			end
			closeDialog()
			UI.showSave(name)
			notify(string.format("Added '%s' (%s bricks).", name, fmtInt(count)), 4)
		end)
	end

	fileDialog = function()
		local d = dialog("Add from a file")
		local scroll = makeScroll(d, UDim2.new(), UDim2.new(1, 0, 0, 120))
		scroll.LayoutOrder = 3
		local files = Library.shareFiles()
		if #files == 0 then
			label(scroll, {
				Text = "No files yet. Put a shared .txt in your executor's workspace/BuildSaver/share folder.",
				Size = 10, Color = C.dim, Wrapped = true, SizeU = UDim2.new(1, 0, 0, 44),
			})
		end
		for i, f in ipairs(files) do
			local b = makeButton(scroll, { Text = f.name, TextSize = 11, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = i })
			b.Activated:Connect(function()
				take(function()
					return readfile(f.path)
				end)
			end)
		end
		buttons(d, { { "Back", C.cardHi, function()
			addDialog()
		end } })
	end

	addDialog = function()
		local d = dialog("Add build", "Paste a shared build in the box and press Add, or press File to pick a shared .txt file.")
		local get = inputBox(d, "Paste here...", "")
		local list = { { "Add", C.good, function()
			take(get)
		end } }
		if paste then
			list[#list + 1] = { "Clipboard", C.accent, function()
				take(paste)
			end }
		end
		list[#list + 1] = { "File", C.accent, fileDialog }
		list[#list + 1] = { "Cancel", C.cardHi, closeDialog }
		buttons(d, list)
	end

	local function renameDialog(meta)
		local d = dialog("Rename build", "Type a new name for '" .. meta.name .. "'.")
		local get = inputBox(d, "New name...", meta.name)
		buttons(d, {
			{ "Rename", C.accent, function()
				local typed = get()
				if state.busy or not typed:match("%S") then
					return
				end
				local new, err = Library.rename(meta.name, typed)
				if not new then
					notify(err, 5)
					return
				end
				closeDialog()
				UI.showSave(new)
				notify("Renamed to '" .. new .. "'.", 3)
			end },
			{ "Cancel", C.cardHi, closeDialog },
		})
	end

	local function shareDialog(meta)
		local d = dialog("Share '" .. meta.name .. "'", "Copy it to your clipboard, or save it as a file you can send.")
		buttons(d, {
			{ "Clipboard", C.accent, function()
				if not copy then
					notify("Your executor can't copy to the clipboard. Use Save file.", 5)
					return
				end
				task.spawn(function()
					local text, err = Library.export(meta.name)
					if not text then
						notify(err, 5)
						return
					end
					if not pcall(copy, text) then
						notify("Copying failed. Use Save file.", 5)
						return
					end
					closeDialog()
					notify(#text > 190000 and "Copied, but it may be too long to paste into a box. Save file is safer."
						or "Copied. Paste it into Add build.", 6)
				end)
			end },
			{ "Save file", C.good, function()
				task.spawn(function()
					local path, err = Library.saveShare(meta.name)
					if not path then
						notify(err, 5)
						return
					end
					closeDialog()
					notify("Saved in your executor's workspace folder: " .. path, 8)
				end)
			end },
			{ "Cancel", C.cardHi, closeDialog },
		})
	end

	local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 6 }, UI.loadRight)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	for i, spec in ipairs({
		{ "Rename", renameDialog, true },
		{ "Share", shareDialog, true },
		{ "Add build", addDialog, false },
	}) do
		local b = makeButton(row, {
			Text = spec[1], Color = C.cardHi, TextSize = 10, Size = UDim2.new(1 / 3, -3, 1, 0), LayoutOrder = i,
		})
		track(b.Activated:Connect(function()
			if state.busy then
				return
			end
			if not spec[3] then
				spec[2]()
			elseif state.selectedSave then
				spec[2](state.selectedSave)
			else
				notify("Pick a saved build first.", 3)
			end
		end))
	end
end

function UI.setTab(name)
	state.tab = name
	UI.saveTab.Visible = (name == "save")
	UI.loadTab.Visible = (name == "load")
	UI.settingsTab.Visible = (name == "settings")
	local spot = (name == "save" and { 0, 0.34 }) or (name == "load" and { 0.34, 0.4 }) or { 0.74, 0.26 }
	tween(UI.underline, { Position = UDim2.new(spot[1], 0, 1, -2), Size = UDim2.new(spot[2], 0, 0, 2) }, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	UI.tabSettingsContent.setColor(name == "settings" and C.text or C.dim)
	UI.tabSaveContent.setColor(name == "save" and C.text or C.dim)
	UI.tabLoadContent.setColor(name == "load" and C.text or C.dim)
	if name == "save" then
		if not UI.groups or (os.clock() - (UI.scanAt or 0)) > 20 then
			UI.rescan()
		elseif state.selected and state.windowOpen then
			task.spawn(Hl.show, state.selected)
		end
		UI.updateSaveInfo()
	else
		Hl.clear()
		if name == "load" then
			refreshSaves()
		end
	end
	Ghost.pose()
end

function UI.minimize(on)
	state.minimized = on and true or false
	UI.window.Visible = state.windowOpen and not state.minimized
	UI.openButton.Visible = state.windowOpen and state.minimized
	if state.minimized then
		Hl.clear()
	elseif state.windowOpen and state.tab == "save" and state.selected then
		task.spawn(Hl.show, state.selected)
	end
end

track(UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == CONFIG.HIDE_KEY and state.windowOpen and not UserInputService:GetFocusedTextBox() then
		UI.minimize(not state.minimized)
	end
end))

function UI.openWindow()
	state.minimized = false
	UI.openButton.Visible = false
	local window = UI.window
	local s = uiScaleFor()
	if not UI.placed then
		UI.placed = true
		local vp = viewport()
		window.Position = UDim2.fromScale(math.clamp((vp.X - 10 - UI.W * s / 2) / vp.X, 0.3, 0.97), 0.5)
	end
	if not window.Visible then
		UI.winScale.Scale = s * 0.9
		window.Visible = true
		tween(UI.winScale, { Scale = s }, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
	end
	state.windowOpen = true
	UI.setTab(state.tab)
	if Smart.onPC() and not UI.toldKeys then
		UI.toldKeys = true
		notify("Click the map to place a preset, R / T turns it, Right Ctrl hides this window.", 7)
	end
	if not hasFS and not UI.warnedFS then
		UI.warnedFS = true
		notify("Your executor has no file functions, so saves are kept in memory until you leave the game.", 7)
	end
end

function UI.closeWindow()
	state.minimized = false
	UI.openButton.Visible = false
	UI.window.Visible = false
	state.windowOpen = false
	Hl.clear()
	Ghost.pose()
end

---------------------------------------------------------------- arrows on the preset
-- Straight arrows move the preset one block at a time (tap) or slide it (drag).
-- Round arrows turn it a quarter turn. Red = X, green = Y, blue = Z.
do
	local layer = make("ScreenGui", {
		Name = "SofiBuildSaverArrows", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = 9998, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false,
	})
	pcall(function()
		layer.ScreenInsets = Enum.ScreenInsets.None
	end)
	layer.Parent = gui.Parent
	extras[#extras + 1] = layer

	local gz = Smart.gz
	local AXIS = {
		{ vec = Vector3.new(1, 0, 0), color = Color3.fromRGB(255, 60, 60) },
		{ vec = Vector3.new(0, 1, 0), color = Color3.fromRGB(60, 220, 80) },
		{ vec = Vector3.new(0, 0, 1), color = Color3.fromRGB(60, 130, 255) },
	}
	local HALF = 20 -- half the size of the area you can grab
	local handles = {}

	-- Keep the preset where it is, so moving it doesn't fight with it following you.
	local function pin()
		if not state.rayCell then
			local ox, oy, oz = getOrigin()
			if ox then
				state.rayCell = { ox - state.nudge[1], oy - state.nudge[2], oz - state.nudge[3] }
			end
		end
	end

	local function nudgeTo(i, value)
		if state.nudge[i] ~= value then
			state.nudge[i] = value
			Ghost.pose()
			refreshLoadButtons()
		end
	end

	for i, a in ipairs(AXIS) do
		a.shaft = make("Frame", { BackgroundColor3 = a.color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5) }, layer)
		for _, sign in ipairs({ 1, -1 }) do
			local head = make("TextButton", {
				Text = "▲", Font = Enum.Font.GothamBlack, TextSize = 30, TextColor3 = a.color,
				TextStrokeTransparency = 0.2, BackgroundTransparency = 1, AutoButtonColor = false,
				AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(HALF * 2, HALF * 2), ZIndex = 3,
			}, layer)
			handles[#handles + 1] = { gui = head, axis = i, sign = sign }
			track(head.InputBegan:Connect(function(input)
				local t = input.UserInputType
				if gz.drag or state.pinned or not a.dir or (t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch) then
					return
				end
				pin()
				gz.drag = { input = input, axis = i, sign = sign, start = input.Position, base = state.nudge[i], dir = a.dir, px = a.px }
			end))
		end
		local turn = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = a.color, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30), ZIndex = 4,
		}, layer)
		corner(turn, 15)
		stroke(turn, Color3.new(1, 1, 1), 1.5)
		local icon = Icons.make("rotr", turn, 18, Color3.new(1, 1, 1))
		icon.Position = UDim2.fromOffset(6, 6)
		handles[#handles + 1] = { gui = turn, axis = i, turn = true }
		track(turn.Activated:Connect(function()
			if state.pinned then
				return
			end
			pin()
			Smart.turn(a.vec, 1)
		end))
	end

	local lock = make("TextButton", {
		Name = "Lock", Text = "", AutoButtonColor = false, BackgroundColor3 = C.panel, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(36, 36), ZIndex = 5,
	}, layer)
	corner(lock, 18)
	stroke(lock, Color3.new(1, 1, 1), 1.5)
	local openIcon = Icons.make("unlock", lock, 22, Color3.new(1, 1, 1), C.panel)
	openIcon.Name = "Open"
	openIcon.Position = UDim2.fromOffset(7, 7)
	local shutIcon = Icons.make("lock", lock, 22, C.panel, C.select)
	shutIcon.Name = "Shut"
	shutIcon.Position = UDim2.fromOffset(7, 7)
	shutIcon.Visible = false
	local shownPinned = false

	local function paintLock()
		if shownPinned ~= state.pinned then
			shownPinned = state.pinned
			lock.BackgroundColor3 = shownPinned and C.select or C.panel
			shutIcon.Visible = shownPinned
			openIcon.Visible = not shownPinned
		end
	end

	track(lock.Activated:Connect(function()
		if state.busy then
			return
		end
		if not state.pinned then
			pin() -- stop it following you
			state.locked = true
			gz.drag = nil
		end
		state.pinned = not state.pinned
		paintLock()
		refreshLoadButtons()
	end))

	-- Sits in the roomiest gap between the arrows, and only moves when it has to.
	local spot
	local function lockSpot(c, reach)
		local best, bestScore, oldScore
		for k = 0, 7 do
			local ang = math.pi / 8 + k * math.pi / 4
			local at = c + Vector2.new(math.cos(ang), math.sin(ang)) * (reach * 0.85)
			local score = 1000
			for _, a in ipairs(AXIS) do
				if a.usable then
					local rel = at - c
					local along = math.clamp(rel.X * a.u.X + rel.Y * a.u.Y, -a.len, a.len)
					score = math.min(
						score,
						(rel - a.u * along).Magnitude,
						(rel - a.u * a.len).Magnitude - 12,
						(rel + a.u * a.len).Magnitude - 12,
						(rel - a.u * (a.len + 40)).Magnitude - 8
					)
				end
			end
			-- a little preference for below the preset, away from the build itself
			score = score + math.sin(ang) * 3
			if not bestScore or score > bestScore then
				best, bestScore = k, score
			end
			if k == spot then
				oldScore = score
			end
		end
		if not oldScore or bestScore > oldScore + 10 then
			spot = best
		end
		local ang = math.pi / 8 + spot * math.pi / 4
		return c + Vector2.new(math.cos(ang), math.sin(ang)) * (reach * 0.85)
	end

	track(UserInputService.InputChanged:Connect(function(input)
		local d = gz.drag
		if not d then
			return
		end
		local mouseMove = input.UserInputType == Enum.UserInputType.MouseMovement
			and d.input.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= d.input and not mouseMove then
			return
		end
		local mx, my = input.Position.X - d.start.X, input.Position.Y - d.start.Y
		if mx * mx + my * my > 64 then
			d.moved = true
		end
		if d.moved then
			nudgeTo(d.axis, d.base + math.floor((mx * d.dir.X + my * d.dir.Y) / d.px + 0.5))
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input)
		local d = gz.drag
		if not d then
			return
		end
		local mouseUp = input.UserInputType == Enum.UserInputType.MouseButton1
			and d.input.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= d.input and not mouseUp then
			return
		end
		gz.drag = nil
		if not d.moved then
			nudgeTo(d.axis, d.base + d.sign)
		end
	end))

	track(RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		local shown = cam and Ghost.model and Ghost.model.Parent == ghostFolder and Ghost.centre
			and (state.locked or state.pinned or not Smart.usingMouse())
		local p = shown and cam:WorldToViewportPoint(Ghost.centre)
		if not p or p.Z <= 0 then
			layer.Enabled = false
			gz.drag, gz.over = nil, false
			return
		end
		layer.Enabled = true
		local vp = cam.ViewportSize
		local reach = math.clamp(math.min(vp.X, vp.Y) * 0.17, 62, 100)
		-- stay on screen even when the middle of a big build isn't
		local edge = reach + 55
		local c = Vector2.new(
			math.clamp(p.X, edge, math.max(edge, vp.X - edge)),
			math.clamp(p.Y, edge, math.max(edge, vp.Y - edge))
		)
		local side = cam:WorldToViewportPoint(Ghost.centre + cam.CFrame.RightVector * G)
		local block = Vector2.new(side.X - p.X, side.Y - p.Y).Magnitude

		for _, a in ipairs(AXIS) do
			local o = cam.CFrame:VectorToObjectSpace(a.vec)
			local flat = Vector2.new(o.X, -o.Y)
			local lean = flat.Magnitude
			-- an arrow pointing straight at you can't be dragged, so it is hidden
			a.usable = lean > 0.3
			a.u = a.usable and flat.Unit or Vector2.new(0.707, -0.707)
			a.len = reach * math.max(0.6, lean)
			a.dir, a.px = a.u, math.max(14, block * lean)
			a.shaft.Visible = a.usable and not state.pinned
			if a.usable then
				local d = a.u * (a.len * 2)
				a.shaft.Position = UDim2.fromOffset(c.X, c.Y)
				a.shaft.Size = UDim2.fromOffset(d.Magnitude, 4)
				a.shaft.Rotation = math.deg(math.atan2(d.Y, d.X))
			end
		end

		local mouseAt = Smart.usingMouse() and UserInputService:GetMouseLocation()
		local over = false
		for _, h in ipairs(handles) do
			local a = AXIS[h.axis]
			local at
			if h.turn then
				h.gui.Visible = not state.pinned
				at = c + a.u * (a.len + 40)
			else
				h.gui.Visible = a.usable and not state.pinned
				at = c + a.u * (a.len * h.sign)
				h.gui.Rotation = math.deg(math.atan2(a.u.Y * h.sign, a.u.X * h.sign)) + 90
			end
			h.gui.Position = UDim2.fromOffset(at.X, at.Y)
			if mouseAt and h.gui.Visible and (mouseAt - at).Magnitude <= HALF then
				over = true
			end
		end
		paintLock()
		local at = lockSpot(c, reach)
		lock.Position = UDim2.fromOffset(at.X, at.Y)
		if mouseAt and (mouseAt - at).Magnitude <= 18 then
			over = true
		end
		gz.over = over
	end))
end

local function buildTool()
	local tool = make("Tool", {
		Name = "Remote Cellar",
		RequiresHandle = true,
		CanBeDropped = false,
		ToolTip = "Build Saver",
		GripPos = Vector3.new(0, -0.3, 0),
	})
	local handle = make("Part", {
		Name = "Handle",
		Size = Vector3.new(0.9, 1.7, 0.16),
		Color = Color3.fromRGB(26, 29, 38),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false, CanQuery = false, CanTouch = false, Massless = true,
		TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
	}, tool)

	local function add(props, cf)
		local p = make("Part", {
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false, CanQuery = false, CanTouch = false, Massless = true,
			TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
		})
		for k, v in pairs(props) do
			p[k] = v
		end
		make("Weld", { Part0 = handle, Part1 = p, C0 = cf }, p)
		p.Parent = tool
		return p
	end
	local function cylinderZ(len, diam, pos, color, mat)

		return add({
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, diam, diam),
			Color = color, Material = mat or Enum.Material.SmoothPlastic,
		}, CFrame.new(pos) * CFrame.Angles(0, math.pi / 2, 0))
	end

	add({ Size = Vector3.new(0.74, 0.62, 0.03), Color = Color3.fromRGB(70, 200, 255), Material = Enum.Material.Neon }, CFrame.new(0, 0.42, 0.085))
	local bars = { 0.12, 0.3, 0.2, 0.42, 0.26, 0.16, 0.32 }
	for i, h in ipairs(bars) do
		add({ Size = Vector3.new(0.05, h, 0.012), Color = Color3.fromRGB(10, 40, 70) }, CFrame.new(-0.27 + (i - 1) * 0.09, 0.42, 0.106))
	end

	for row = 0, 2 do
		for col = 0, 2 do
			cylinderZ(0.03, 0.15, Vector3.new(-0.23 + col * 0.23, -0.05 - row * 0.23, 0.095), Color3.fromRGB(205, 210, 224))
		end
	end

	local radioY = 0.85 + 0.32
	add({ Size = Vector3.new(1.12, 0.64, 0.36), Color = Color3.fromRGB(222, 172, 78) }, CFrame.new(0, radioY, 0))
	for i = 0, 4 do
		add({ Size = Vector3.new(0.52, 0.035, 0.02), Color = Color3.fromRGB(92, 60, 30) }, CFrame.new(-0.2, radioY + 0.2 - i * 0.1, 0.19))
	end
	for _, dy in ipairs({ 0.17, -0.13 }) do
		cylinderZ(0.05, 0.2, Vector3.new(0.33, radioY + dy, 0.205), Color3.fromRGB(245, 240, 225))
		add({ Size = Vector3.new(0.02, 0.09, 0.02), Color = Color3.fromRGB(40, 30, 24) }, CFrame.new(0.33, radioY + dy + 0.045, 0.232))
	end

	add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.07, 0.07, 0.07), Color = Color3.fromRGB(80, 255, 140), Material = Enum.Material.Neon }, CFrame.new(-0.43, radioY + 0.24, 0.19))

	local tilt = 0.28
	local base = Vector3.new(0.42, radioY + 0.32, 0)
	local dir = Vector3.new(math.sin(tilt), math.cos(tilt), 0)
	add({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.1, 0.04, 0.04),
		Color = Color3.fromRGB(190, 196, 208), Material = Enum.Material.Metal,
	}, CFrame.new(base + dir * 0.55) * CFrame.Angles(0, 0, math.pi / 2 - tilt))
	add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.1, 0.1, 0.1), Color = Color3.fromRGB(255, 60, 60), Material = Enum.Material.Neon }, CFrame.new(base + dir * 1.12))

	return tool
end

do
	local tool = nil
	local given = false

	local function haveTool()
		local bp = player:FindFirstChildOfClass("Backpack")
		return (bp and bp:FindFirstChild("Remote Cellar")) or (player.Character and player.Character:FindFirstChild("Remote Cellar"))
	end

	function UI.giveTool(silent)
		given = true
		if haveTool() then
			if not silent then
				notify("You already have the Remote Cellar. Equip it to open Build Saver.", 4)
			end
			return
		end
		local bp = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 3)
		if not bp then
			notify("Couldn't find your Backpack.", 4)
			return
		end
		tool = buildTool()
		tool.Equipped:Connect(function()
			UI.openWindow()
			Smart.Area.held = true
			Smart.areaSync()
		end)
		tool.Unequipped:Connect(function()
			Smart.Area.held = false
			Smart.areaSync()

			if not state.busy then
				UI.closeWindow()
			end
		end)
		tool.Parent = bp
		extras[#extras + 1] = tool
		if not silent then
			notify("Remote Cellar added to your inventory. Equip it to open Build Saver.", 5)
		end
	end

	track(player.CharacterAdded:Connect(function()
		if given then
			Smart.Area.held = false
			Smart.areaSync()
			task.wait(1)
			UI.giveTool(true)
		end
	end))
end

do
	local lastTime = 0
	local function runCommand()

		local now = os.clock()
		if now - lastTime < 0.6 then
			return
		end
		lastTime = now
		UI.giveTool()
	end

	local function isCommand(text)
		if type(text) ~= "string" then
			return false
		end
		local t = text:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
		return t == "/autobuild" or t == "-remote cellar" or t == "-remotecellar"
	end

	track(player.Chatted:Connect(function(msg)
		if isCommand(msg) then
			runCommand()
		end
	end))
	pcall(function()
		track(TextChatService.MessageReceived:Connect(function(msg)
			local src = msg.TextSource
			if src and src.UserId == player.UserId and isCommand(msg.Text) then
				runCommand()
			end
		end))
	end)

	pcall(function()
		if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
			return
		end
		local cmd = Instance.new("TextChatCommand")
		cmd.Name = "SofiBuildSaver_autobuild"
		cmd.PrimaryAlias = "/autobuild"
		cmd.Parent = TextChatService
		extras[#extras + 1] = cmd
		track(cmd.Triggered:Connect(runCommand))
	end)
end

---------------------------------------------------------------- the floating title
-- Shown to whoever runs this script, above CONFIG.TITLE_USER. It is drawn on your own screen,
-- so players who aren't running the script don't see it.
do
	local shown = {} -- billboard -> its moving pieces
	local GLOW = Color3.fromRGB(255, 214, 120)
	local WIDE, TALL = 8, 2.8 -- studs, with room around the word for the aura
	local WINGS = "rbxthumb://type=Asset&id=" .. CONFIG.TITLE_DECAL .. "&w=420&h=420"

	local function word(parent, z, color, fade, edge)
		local t = make("TextLabel", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.4, 0.46), Font = Enum.Font.Fantasy, TextScaled = true,
			Text = CONFIG.TITLE_TEXT, TextColor3 = color, TextTransparency = fade, ZIndex = z,
		}, parent)
		return t, make("UIStroke", { Color = GLOW, Transparency = edge, Thickness = 1 }, t)
	end

	local function wing(parent, x, mirrored)
		local img = make("ImageLabel", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.5),
			Size = UDim2.fromScale(0.2, 0.6), ScaleType = Enum.ScaleType.Fit, Image = WINGS, ZIndex = 5,
		}, parent)
		if mirrored then
			-- a negative width draws the picture backwards
			img.ImageRectOffset = Vector2.new(420, 0)
			img.ImageRectSize = Vector2.new(-420, 420)
		end
	end

	local function add(plr, ch)
		local head = ch:WaitForChild("Head", 10)
		if not head or not gui.Parent or plr.Character ~= ch then
			return
		end
		local old = head:FindFirstChild("SofiTitle")
		if old then
			old:Destroy()
		end
		-- sized in studs, so it shrinks with distance; not AlwaysOnTop, so blocks hide it
		local bb = make("BillboardGui", {
			Name = "SofiTitle",
			Adornee = head,
			Size = UDim2.fromScale(WIDE * CONFIG.TITLE_SCALE, TALL * CONFIG.TITLE_SCALE),
			StudsOffsetWorldSpace = Vector3.new(0, CONFIG.TITLE_HEIGHT, 0),
			AlwaysOnTop = false,
			LightInfluence = 0,
			ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		})
		local it = { rings = {} }
		local _, wide = word(bb, 1, GLOW, 0.9, 0.85) -- soft outer glow
		local _, near = word(bb, 2, GLOW, 0.7, 0.6)
		for i = 1, 2 do -- waves of light that leave the word and fade
			local t, s = word(bb, 3, GLOW, 1, 1)
			it.rings[i] = { label = t, stroke = s, scale = make("UIScale", nil, t) }
		end
		local main, edge = word(bb, 4, Color3.new(1, 1, 1), 0, 0)
		edge.Color = Color3.fromRGB(196, 138, 40)
		make("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 220, 130)), Rotation = 90,
		}, main)
		wing(bb, 0.21, false)
		wing(bb, 0.79, true)
		it.main, it.wide, it.near, it.edge = main, wide, near, edge
		shown[bb] = it
		extras[#extras + 1] = bb
		bb.Parent = head
	end

	track(RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for bb, it in pairs(shown) do
			if not bb.Parent then
				shown[bb] = nil
			else
				bb.StudsOffsetWorldSpace = Vector3.new(0, CONFIG.TITLE_HEIGHT + math.sin(now * 2) * 0.2, 0)
				local h = it.main.AbsoluteSize.Y -- outlines are in pixels, so they follow the zoom
				local pulse = (math.sin(now * 3) + 1) / 2
				it.edge.Thickness = h * 0.035
				it.near.Thickness = h * (0.09 + 0.03 * pulse)
				it.wide.Thickness = h * (0.18 + 0.07 * pulse)
				for i, r in ipairs(it.rings) do
					local k = (now * 0.6 + i / 2) % 1
					r.scale.Scale = 1 + 0.35 * k
					r.label.TextTransparency = 0.75 + 0.25 * k
					r.stroke.Transparency = 0.5 + 0.5 * k
					r.stroke.Thickness = h * 0.03
				end
			end
		end
	end))

	local function watch(plr)
		if string.lower(plr.Name) ~= string.lower(CONFIG.TITLE_USER) then
			return
		end
		track(plr.CharacterAdded:Connect(function(ch)
			task.spawn(add, plr, ch)
		end))
		if plr.Character then
			task.spawn(add, plr, plr.Character)
		end
	end
	track(Players.PlayerAdded:Connect(watch))
	for _, plr in ipairs(Players:GetPlayers()) do
		watch(plr)
	end
end

local destroyed = false
env.SofiBuildSaver = {
	Destroy = function()
		if destroyed then
			return
		end
		destroyed = true
		if currentJob then
			currentJob.cancelled = true
		end
		pcall(mover.abort)
		pcall(Smart.releaseAll)
		stopAim()
		for _, c in ipairs(connections) do
			pcall(function()
				c:Disconnect()
			end)
		end
		pcall(Hl.clear)
		pcall(Ghost.clear)
		for _, inst in ipairs(extras) do
			pcall(function()
				inst:Destroy()
			end)
		end
		pcall(function()
			ghostFolder:Destroy()
			hlFolder:Destroy()
		end)
	end,
}

if Settings.autoMessage then
	task.spawn(function()
		local ok, err = pcall(function()
			if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
				local channels = TextChatService:WaitForChild("TextChannels", 5)
				local channel = channels and channels:WaitForChild("RBXGeneral", 5)
				channel = channel or TextChatService.ChatInputBarConfiguration.TargetTextChannel
				channel:SendAsync(CONFIG.CHAT_MESSAGE)
			else
				local events = game:GetService("ReplicatedStorage"):WaitForChild("DefaultChatSystemChatEvents", 5)
				events:WaitForChild("SayMessageRequest", 5):FireServer(CONFIG.CHAT_MESSAGE, "All")
			end
		end)
		if not ok then
			warn("[BuildSaver] couldn't send the chat message: " .. tostring(err))
		end
	end)
end
