--[[
	EMOTE MENU: every emote, favorites, search, filters and quick emotes

	HOW TO USE
	  Run this script in your executor. That's all.

	SAVING
	  Everything is saved in your executor's workspace folder "EmoteMenu" (favorites, mixes, settings).

	AUTO RE-EXECUTE
	  - Server hops / teleports: handled for you (needs queue_on_teleport; this script saves a
	    copy of itself to EmoteMenu/main.lua so it can start again in the next place).
	  - Leaving and re-joining a game: put this one line in your executor's auto-execute list/folder:
	        pcall(function() loadstring(readfile("EmoteMenu/main.lua"))() end)
	    (run this full script once first so that file exists).

	INTRO
	  Running this full script by hand plays a short intro (press the Skip button to skip it).
	  Auto re-runs (teleports, the one-line auto-execute above) skip the intro.

	HIDING THE EMOTE BUTTON
	  Settings (gear icon) > "Emote button" hides the floating button (the quick button stays).
	  To bring it back: type /sofi or /emotes in chat, or run this full script by hand again.
	  (Roblox's own menu has no way to list scripts, so there is no entry for it there.)
]]

local KEY = "EmoteMenu"
local SRC = [==[
--[[
	EMOTE MENU
	Every emote, favorites, search, filters and a quick-emotes half circle.
	Saves to your executor's workspace folder "EmoteMenu" (or to a DataStore through
	EmoteMenuServer.lua when run as a normal LocalScript in a game you own).
	Needs an R15 avatar. Paid emotes you don't own may refuse to play.
]]

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AvatarEditorService = game:GetService("AvatarEditorService")

local player = Players.LocalPlayer
while not player do
	task.wait(0.1)
	player = Players.LocalPlayer
end

-- Re-running the script first removes the old copy (GUI + connections), so nothing stacks up.
local genv = (type(getgenv) == "function" and getgenv()) or _G
do
	local prev = genv.__EmoteMenuInstance
	if type(prev) == "table" and type(prev.destroy) == "function" then
		pcall(prev.destroy)
	end
end
-- the full script sets this flag when you run it yourself; the auto-run loaders do not.
-- A manual run always shows the emote button again.
local manualRun = genv.__EmoteManualRun == true
genv.__EmoteManualRun = nil
local Inst = { alive = true, conns = {}, cleanups = {} }
genv.__EmoteMenuInstance = Inst

local function track(conn)
	Inst.conns[#Inst.conns + 1] = conn
	return conn
end

local function onCleanup(fn)
	Inst.cleanups[#Inst.cleanups + 1] = fn
end

function Inst.destroy()
	if not Inst.alive then
		return
	end
	Inst.alive = false
	for i = #Inst.cleanups, 1, -1 do
		pcall(Inst.cleanups[i])
	end
	for _, c in ipairs(Inst.conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	if Inst.gui then
		pcall(function()
			Inst.gui:Destroy()
		end)
	end
	if genv.__EmoteMenuInstance == Inst then
		genv.__EmoteMenuInstance = nil
	end
end

---------------------------------------------------------------------- config
local GUI_NAME = "EmoteMenuGui"
local CARDS_PER_PAGE = 10
local QUICK_PER_PAGE = 7
local PANEL_TOP = 6
local BTN = 36

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromRGB(255, 190, 0)
local DARK = Color3.fromRGB(18, 18, 24)
local GREEN = Color3.fromRGB(70, 200, 110)
local GREY = Color3.fromRGB(120, 120, 130)
local CIRCLE = UDim.new(1, 0)

local HEADSHOT = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", player.UserId)
local function thumb(id)
	return string.format("rbxthumb://type=Asset&id=%d&w=150&h=150", id)
end

---------------------------------------------------------------------- ui helpers
local function new(className, props, parent)
	local inst = Instance.new(className)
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

local function corner(inst, radius)
	return new("UICorner", { CornerRadius = radius or UDim.new(0, 8) }, inst)
end

local function stroke(inst, color, thickness, transparency)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, inst)
end

local function tween(inst, duration, props, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

---------------------------------------------------------------------- icons (drawn from shapes, no emoji, no images)
local Icons = { glyphs = {} }

local function rect(box, s, cx, cy, w, h, color, radius)
	local f = new("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx * s, cy * s),
		Size = UDim2.fromOffset(math.max(1, w * s), math.max(1, h * s)),
	}, box)
	if radius then
		corner(f, UDim.new(0, radius * s))
	end
	return f
end

local function disc(box, s, cx, cy, d, color)
	local f = rect(box, s, cx, cy, d, d, color)
	corner(f, CIRCLE)
	return f
end

local function seg(box, s, x1, y1, x2, y2, th, color)
	local dx, dy = x2 - x1, y2 - y1
	local len = math.sqrt(dx * dx + dy * dy) + th
	local f = new("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((x1 + x2) / 2 * s, (y1 + y2) / 2 * s),
		Size = UDim2.fromOffset(math.max(1, len * s), math.max(1, th * s)),
		Rotation = math.deg(math.atan2(dy, dx)),
	}, box)
	corner(f, CIRCLE)
	return f
end

local function ring(box, s, cx, cy, d, th, color)
	local f = new("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx * s, cy * s),
		Size = UDim2.fromOffset(d * s, d * s),
	}, box)
	corner(f, CIRCLE)
	stroke(f, color, math.max(1, th * s), 0)
	return f
end

local function box_outline(box, s, cx, cy, w, h, th, color, radius)
	local f = new("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx * s, cy * s),
		Size = UDim2.fromOffset(w * s, h * s),
	}, box)
	corner(f, UDim.new(0, (radius or 2) * s))
	stroke(f, color, math.max(1, th * s), 0)
	return f
end

local G = Icons.glyphs

G.chevL = function(b, s, c)
	seg(b, s, 15, 5, 8, 12, 2.4, c)
	seg(b, s, 8, 12, 15, 19, 2.4, c)
end
G.chevR = function(b, s, c)
	seg(b, s, 9, 5, 16, 12, 2.4, c)
	seg(b, s, 16, 12, 9, 19, 2.4, c)
end
G.chevU = function(b, s, c)
	seg(b, s, 5, 15, 12, 8, 2.4, c)
	seg(b, s, 12, 8, 19, 15, 2.4, c)
end
G.chevD = function(b, s, c)
	seg(b, s, 5, 9, 12, 16, 2.4, c)
	seg(b, s, 12, 16, 19, 9, 2.4, c)
end
G.plus = function(b, s, c)
	seg(b, s, 12, 5, 12, 19, 2.4, c)
	seg(b, s, 5, 12, 19, 12, 2.4, c)
end
G.minus = function(b, s, c)
	seg(b, s, 5, 12, 19, 12, 2.4, c)
end
G.close = function(b, s, c)
	seg(b, s, 6, 6, 18, 18, 2.4, c)
	seg(b, s, 18, 6, 6, 18, 2.4, c)
end
G.check = function(b, s, c)
	seg(b, s, 5, 12.5, 10, 17.5, 2.6, c)
	seg(b, s, 10, 17.5, 19, 7, 2.6, c)
end
G.search = function(b, s, c)
	ring(b, s, 10.5, 10.5, 13, 2.4, c)
	seg(b, s, 15.5, 15.5, 20, 20, 2.6, c)
end
G.filter = function(b, s, c)
	seg(b, s, 4, 6.5, 20, 6.5, 2.4, c)
	seg(b, s, 7, 12, 17, 12, 2.4, c)
	seg(b, s, 10, 17.5, 14, 17.5, 2.4, c)
end
local function starPoints()
	local pts = {}
	for k = 0, 4 do
		local a = math.rad(-90 + k * 72)
		pts[k + 1] = { 12 + 10.5 * math.cos(a), 13 + 10.5 * math.sin(a) }
	end
	return pts
end
G.star = function(b, s, c)
	local pts = starPoints()
	local order = { 1, 3, 5, 2, 4, 1 }
	for i = 1, 5 do
		local p, q = pts[order[i]], pts[order[i + 1]]
		seg(b, s, p[1], p[2], q[1], q[2], 2.2, c)
	end
end
G.starFill = function(b, s, c)
	local pts = starPoints()
	local order = { 1, 3, 5, 2, 4, 1 }
	for i = 1, 5 do
		local p, q = pts[order[i]], pts[order[i + 1]]
		seg(b, s, p[1], p[2], q[1], q[2], 3.6, c)
	end
	disc(b, s, 12, 13.5, 9, c)
end
G.gear = function(b, s, c)
	ring(b, s, 12, 12, 12, 2.8, c)
	for k = 0, 7 do
		local a = math.rad(k * 45)
		seg(b, s, 12 + 7.2 * math.cos(a), 12 + 7.2 * math.sin(a), 12 + 10 * math.cos(a), 12 + 10 * math.sin(a), 3, c)
	end
end
G.trash = function(b, s, c)
	seg(b, s, 5, 7, 19, 7, 2.2, c)
	seg(b, s, 9.5, 4, 14.5, 4, 2, c)
	box_outline(b, s, 12, 14.5, 11, 11, 2, c, 2)
	seg(b, s, 10, 12, 10, 17, 1.6, c)
	seg(b, s, 14, 12, 14, 17, 1.6, c)
end
G.pencil = function(b, s, c)
	seg(b, s, 7, 17, 17, 7, 4, c)
	seg(b, s, 5, 19, 7, 17, 2, c)
	seg(b, s, 17.5, 6.5, 19, 5, 3, c)
end
G.play = function(b, s, c)
	for i = 0, 10 do
		local x = 8 + i + 0.5
		local h = 14 * (1 - i / 11.5)
		rect(b, s, x, 12, 1.2, h, c)
	end
end
G.pause = function(b, s, c)
	rect(b, s, 9, 12, 3.4, 13, c, 1)
	rect(b, s, 15, 12, 3.4, 13, c, 1)
end
G.stop = function(b, s, c)
	rect(b, s, 12, 12, 12, 12, c, 2)
end
G.person = function(b, s, c)
	disc(b, s, 12, 8, 8, c)
	disc(b, s, 12, 23, 17, c)
end
G.grid = function(b, s, c)
	rect(b, s, 7.5, 7.5, 6, 6, c, 1.5)
	rect(b, s, 16.5, 7.5, 6, 6, c, 1.5)
	rect(b, s, 7.5, 16.5, 6, 6, c, 1.5)
	rect(b, s, 16.5, 16.5, 6, 6, c, 1.5)
end
G.dots = function(b, s, c)
	disc(b, s, 5.5, 12, 4, c)
	disc(b, s, 12, 12, 4, c)
	disc(b, s, 18.5, 12, 4, c)
end
G.bundle = function(b, s, c)
	box_outline(b, s, 12, 13, 16, 13, 2, c, 2)
	seg(b, s, 4, 9, 20, 9, 2, c)
	seg(b, s, 12, 4.5, 12, 9, 2, c)
end
G.mix = function(b, s, c)
	ring(b, s, 9, 12, 11, 2, c)
	ring(b, s, 15, 12, 11, 2, c)
end
G.save = function(b, s, c)
	box_outline(b, s, 12, 12, 16, 16, 2, c, 2)
	rect(b, s, 12, 16.5, 8, 5, c, 1)
	rect(b, s, 10.5, 7.5, 6, 3.2, c, 1)
end
G.clock = function(b, s, c)
	ring(b, s, 12, 12, 17, 2.2, c)
	seg(b, s, 12, 12, 12, 7, 2, c)
	seg(b, s, 12, 12, 16, 14, 2, c)
end
G.undo = function(b, s, c)
	seg(b, s, 5, 10, 9.5, 5.5, 2.2, c)
	seg(b, s, 5, 10, 9.5, 14.5, 2.2, c)
	seg(b, s, 5, 10, 14, 10, 2.2, c)
	seg(b, s, 14, 10, 19, 13.5, 2.2, c)
	seg(b, s, 19, 13.5, 17, 19, 2.2, c)
end
G.dot = function(b, s, c)
	disc(b, s, 12, 12, 6, c)
end

function Icons.draw(parent, name, size, color)
	size = size or 18
	color = color or BLACK
	local box = new("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		ClipsDescendants = true,
	}, parent)
	local fn = G[name] or G.dot
	fn(box, size / 24, color)
	return box
end

function Icons.tint(box, color)
	for _, d in ipairs(box:GetDescendants()) do
		if d:IsA("UIStroke") then
			d.Color = color
		elseif d:IsA("Frame") and d.BackgroundTransparency < 1 then
			d.BackgroundColor3 = color
		end
	end
end

-- swap which glyph an existing icon shows
function Icons.set(parent, box, name, size, color)
	if box then
		box:Destroy()
	end
	return Icons.draw(parent, name, size, color)
end

---------------------------------------------------------------------- saved data
local Save = {
	favorites = {}, -- [key] = true
	names = {}, -- [key] = emote name (so favorites show even before the catalog loads)
	usage = {}, -- [key] = times played
	settings = { quick = false, hideButton = false },
}

local Storage = {}
local FOLDER = "EmoteMenu"
local hasFiles = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
local useFolder = false
if hasFiles and type(makefolder) == "function" then
	pcall(function()
		if type(isfolder) ~= "function" or not isfolder(FOLDER) then
			makefolder(FOLDER)
		end
	end)
	if type(isfolder) == "function" then
		local okF, resF = pcall(isfolder, FOLDER)
		useFolder = okF and resF == true
	end
end
-- saves go to <executor workspace>/EmoteMenu/ (or flat files if folders aren't supported)
local function filePath(name)
	if useFolder then
		return FOLDER .. "/" .. name
	end
	return "EmoteMenu_" .. name
end
local SAVE_FILE = filePath("Save_" .. player.UserId .. ".json")
local SAVE_BAK = filePath("Save_" .. player.UserId .. ".bak.json")
local CATALOG_FILE = filePath("Catalog.json")
local remote = nil

local function mergeSave(data)
	if type(data) ~= "table" then
		return
	end
	if type(data.favorites) == "table" then
		for k, v in pairs(data.favorites) do
			if v then
				Save.favorites[tostring(k)] = true
			end
		end
	end
	if type(data.names) == "table" then
		for k, v in pairs(data.names) do
			if type(v) == "string" then
				Save.names[tostring(k)] = v
			end
		end
	end
	if type(data.usage) == "table" then
		for k, v in pairs(data.usage) do
			if type(v) == "number" then
				Save.usage[tostring(k)] = v
			end
		end
	end
	if type(data.settings) == "table" and type(data.settings.hideButton) == "boolean" then
		Save.settings.hideButton = data.settings.hideButton
	end
	if type(data.settings) == "table" and type(data.settings.quick) == "boolean" then
		Save.settings.quick = data.settings.quick
	end
end

local function readJson(path)
	local ok, raw = pcall(function()
		if isfile(path) then
			return readfile(path)
		end
		return nil
	end)
	if not ok or type(raw) ~= "string" or raw == "" then
		return nil
	end
	local ok2, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok2 and type(data) == "table" then
		return data
	end
	return nil
end

-- Can this environment really write and read a file back?
function Storage.selfTest()
	if not hasFiles then
		return false
	end
	local probe = filePath("probe.txt")
	local okW = pcall(function()
		writefile(probe, "ok")
	end)
	if not okW then
		return false
	end
	local okR, back = pcall(function()
		return readfile(probe)
	end)
	return okR and back == "ok"
end

-- Storage.mode: "files" (executor workspace), "server" (DataStore script) or "none"
Storage.mode = "none"
-- nothing is written until the saved data has been read, so a re-run or a quick
-- leave can never overwrite your favorites with an empty list
local saveLoaded = false

function Storage.load()
	if hasFiles and not Storage.selfTest() then
		hasFiles = false
	end
	if hasFiles then
		Storage.mode = "files"
		local data = readJson(SAVE_FILE) or readJson(SAVE_BAK)
		if data then
			mergeSave(data)
		end
		saveLoaded = true
		return
	end
	remote = ReplicatedStorage:WaitForChild("EmoteMenuRemote", 6)
	if remote then
		Storage.mode = "server"
		local ok, data = pcall(function()
			return remote:InvokeServer("load")
		end)
		if ok then
			mergeSave(data)
			saveLoaded = true
		end
	end
end

function Storage.flush()
	if not saveLoaded then
		return
	end
	if hasFiles then
		local ok, json = pcall(function()
			return HttpService:JSONEncode(Save)
		end)
		if not ok then
			return
		end
		-- write the main file and a backup copy, so one bad write can't lose everything
		pcall(function()
			writefile(SAVE_FILE, json)
		end)
		pcall(function()
			writefile(SAVE_BAK, json)
		end)
	elseif remote then
		task.spawn(function()
			pcall(function()
				remote:InvokeServer("save", Save)
			end)
		end)
	end
end

local saveQueued = false
function Storage.queueSave()
	if saveQueued then
		return
	end
	saveQueued = true
	task.delay(hasFiles and 0.4 or 2.5, function()
		saveQueued = false
		Storage.flush()
	end)
end

-- also save when you leave the game
track(Players.PlayerRemoving:Connect(function(p)
	if p == player then
		Storage.flush()
	end
end))
onCleanup(function()
	Storage.flush()
end)

function Storage.loadCatalog()
	if not hasFiles then
		return nil
	end
	local data = readJson(CATALOG_FILE)
	if type(data) ~= "table" then
		return nil
	end
	if type(data.list) == "table" then
		return data.list, tonumber(data.t) or 0
	end
	return data, 0
end

function Storage.saveCatalog(list)
	if hasFiles then
		pcall(function()
			writefile(CATALOG_FILE, HttpService:JSONEncode({ t = os.time(), list = list }))
		end)
	end
end

---------------------------------------------------------------------- emote data
-- Filters: an emote joins every category whose pattern matches its (lowercase) name.
-- "%f[%a]" means "at the start of a word".
local CATEGORIES = {
	{ name = "Dancing", pats = { "danc", "groov", "shuffl", "floss", "disco", "moonwalk", "tango", "salsa", "%f[%a]jig", "twist", "boogie", "twerk", "%f[%a]hype", "%f[%a]rave", "breakdan" } },
	{ name = "Sit", pats = { "%f[%a]sit", "seated" } },
	{ name = "Idle", pats = { "idle", "%f[%a]stand" } },
	{ name = "Pose", pats = { "%f[%a]pose", "posing", "flex", "%f[%a]stance" } },
	{ name = "Laying", pats = { "%f[%a]lay", "%f[%a]lying", "%f[%a]lie%f[%A]", "sleep", "%f[%a]nap%f[%A]", "laid", "reclin", "sunbath" } },
	{ name = "Dead", pats = { "dead", "%f[%a]die", "dying", "death", "faint", "ragdoll", "corpse", "%f[%a]rip%f[%A]", "knocked" } },
	{ name = "Wave", pats = { "wave", "waving", "hello", "%f[%a]hi%f[%A]", "greet", "salut", "%f[%a]bow" } },
	{ name = "Cheer", pats = { "cheer", "celebrat", "victory", "%f[%a]win", "party", "applau", "clap", "hooray", "%f[%a]yay" } },
	{ name = "Laugh", pats = { "laugh", "%f[%a]lol", "giggl", "funny", "joke", "chuckl" } },
	{ name = "Sad", pats = { "%f[%a]sad", "%f[%a]cry", "sob", "tear", "angry", "rage", "%f[%a]mad%f[%A]", "shock", "scared", "fear", "bored", "tired", "sigh" } },
	{ name = "Fight", pats = { "fight", "punch", "kick", "karate", "%f[%a]box", "sword", "slash", "attack", "martial", "ninja", "battle", "fist" } },
	{ name = "Sports", pats = { "soccer", "footbal", "basketbal", "dunk", "baseball", "tennis", "golf", "skate", "surf", "yoga", "stretch", "exercis", "%f[%a]push", "squat", "workout", "dribbl" } },
	{ name = "Music", pats = { "guitar", "drum", "piano", "violin", "%f[%a]sing", "%f[%a]mic", "%f[%a]dj%f[%A]", "music", "%f[%a]rock", "concert", "trumpet", "sax" } },
	{ name = "Moving", pats = { "walk", "%f[%a]run", "sprint", "strut", "march", "%f[%a]jog", "%f[%a]skip", "sneak", "tiptoe", "crawl", "climb", "swim", "%f[%a]fly", "flying", "glid" } },
	{ name = "Gesture", pats = { "point", "thumb", "shrug", "facepalm", "peace", "handshake", "high five", "%f[%a]hug", "kiss", "think", "%f[%a]nod", "shake" } },
}

local FILTERS = { { name = "All", icon = "grid" } }
for _, c in ipairs(CATEGORIES) do
	FILTERS[#FILTERS + 1] = c
end
FILTERS[#FILTERS + 1] = { name = "Other", icon = "dots" }

local function categorize(lname)
	local result = {}
	for _, c in ipairs(CATEGORIES) do
		for _, p in ipairs(c.pats) do
			if string.find(lname, p) then
				result[c.name] = true
				break
			end
		end
	end
	if next(result) == nil then
		result.Other = true
	end
	return result
end

local emotes = {} -- ordered list of every known emote
local byKey = {} -- key -> emote
local rep = {} -- category name -> first emote that has a thumbnail (used for filter icons)

-- The built-in Roblox chat emotes (no catalog asset, played by name)
local BUILTIN = {
	{ "wave", "Wave" },
	{ "point", "Point" },
	{ "cheer", "Cheer" },
	{ "laugh", "Laugh" },
	{ "dance", "Dance" },
	{ "dance2", "Dance 2" },
	{ "dance3", "Dance 3" },
}
for _, b in ipairs(BUILTIN) do
	local lname = string.lower(b[2])
	local e = {
		key = "b:" .. b[1],
		builtin = b[1],
		name = b[2],
		icon = "person",
		lname = lname,
		cats = categorize(lname),
		idx = #emotes + 1,
	}
	emotes[#emotes + 1] = e
	byKey[e.key] = e
end

local function registerEmote(id, name)
	local key = tostring(id)
	if byKey[key] then
		return byKey[key], false
	end
	local lname = string.lower(name)
	local e = { key = key, id = id, name = name, lname = lname, cats = categorize(lname), idx = #emotes + 1 }
	emotes[#emotes + 1] = e
	byKey[key] = e
	for cat in pairs(e.cats) do
		if not rep[cat] then
			rep[cat] = e
		end
	end
	return e, true
end

---------------------------------------------------------------------- state
local state = {
	favMode = false, -- tapping an emote favorites it
	viewFavs = false, -- bar shows favorites only
	filter = nil, -- category name or nil
	query = "",
	compact = nil,
}
local shown = {}
local pageCount = 1
local currentPage = 1
local usageSnap = {}
local built = {} -- [pageIndex] = { frame, sig }
local loadingCatalog = false

-- forward declarations
local toast, fullRefresh, softRefresh, goPage, playEmote, rebuildQuickIfOpen

---------------------------------------------------------------------- gui root
-- Pick the safest place for the GUI: hidden UI container (executors), then CoreGui, then PlayerGui.
local parentGui
do
	local ok, hui = pcall(function()
		return gethui()
	end)
	if ok and typeof(hui) == "Instance" then
		parentGui = hui
	end
	if not parentGui then
		local ok2, core = pcall(function()
			local c = game:GetService("CoreGui")
			local t = Instance.new("Folder")
			t.Parent = c
			t:Destroy()
			return c
		end)
		if ok2 and typeof(core) == "Instance" then
			parentGui = core
		end
	end
	if not parentGui then
		parentGui = player:WaitForChild("PlayerGui")
	end
end

-- remove an older copy (re-running the script, auto-execute, etc.) from every place it could be
do
	local places = { parentGui, player:FindFirstChildOfClass("PlayerGui") }
	pcall(function()
		table.insert(places, game:GetService("CoreGui"))
	end)
	for _, place in ipairs(places) do
		local old = place and place:FindFirstChild(GUI_NAME)
		if old then
			old:Destroy()
		end
	end
end

local gui = new("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 1000,
	IgnoreGuiInset = false,
}, parentGui)
Inst.gui = gui

---------------------------------------------------------------------- panel (sliding bar + controls)
local panel = new("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, -700),
	Size = UDim2.new(0.96, 0, 0, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
new("UIListLayout", {
	Padding = UDim.new(0, 8),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, panel)

-- bar
local bar = new("Frame", {
	Name = "Bar",
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 132),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.5,
	ClipsDescendants = true,
}, panel)
corner(bar, UDim.new(0, 14))
stroke(bar, WHITE, 1, 0.8)

local pageTrack = new("Frame", {
	Name = "Track",
	Size = UDim2.new(1, 0, 1, -18),
	BackgroundTransparency = 1,
}, bar)

local footer = new("TextLabel", {
	Name = "Footer",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -2),
	Size = UDim2.new(1, -16, 0, 14),
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextColor3 = WHITE,
	TextTransparency = 0.15,
	Text = "",
	ZIndex = 5,
}, bar)

local emptyLabel = new("TextLabel", {
	Name = "Empty",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, -8),
	Size = UDim2.new(0.9, 0, 0, 40),
	Font = Enum.Font.GothamMedium,
	TextSize = 15,
	TextColor3 = WHITE,
	TextWrapped = true,
	Text = "No emotes found",
	Visible = false,
	ZIndex = 5,
}, bar)

-- controls row
local controls = new("Frame", {
	Name = "Controls",
	LayoutOrder = 2,
	Size = UDim2.new(1, 0, 0, BTN + 4),
	BackgroundTransparency = 1,
}, panel)

local function circleButton(parent, props)
	local b = new("TextButton", {
		Size = UDim2.fromOffset(BTN, BTN),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = BLACK,
	})
	if props then
		for k, v in pairs(props) do
			b[k] = v
		end
	end
	corner(b, CIRCLE)
	stroke(b, BLACK, 1, 0.7)
	b.Parent = parent
	return b
end

local function group(parent, anchorX, posX)
	local g = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(anchorX, 0.5),
		Position = UDim2.new(posX, 0, 0.5, 0),
		Size = UDim2.fromOffset(0, BTN),
		AutomaticSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, g)
	return g
end

local leftGroup = group(controls, 0, 0)
local centerGroup = group(controls, 0.5, 0.5)
local rightGroup = group(controls, 1, 1)

local function setActive(btn, active)
	tween(btn, 0.15, {
		BackgroundColor3 = active and GOLD or WHITE,
		BackgroundTransparency = active and 0.1 or 0.45,
	})
end

-- left group: search, filter
local btnSearch = circleButton(leftGroup, { LayoutOrder = 1 })
do
	local ring = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(14, 14),
	}, btnSearch)
	corner(ring, CIRCLE)
	stroke(ring, BLACK, 2.5, 0)
	local handle = new("Frame", {
		BackgroundColor3 = BLACK,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(24, 24),
		Size = UDim2.fromOffset(3, 9),
		Rotation = -45,
	}, btnSearch)
	corner(handle, UDim.new(0, 2))
end

local btnFilter = circleButton(leftGroup, { LayoutOrder = 2 })
do
	local widths = { 16, 11, 6 }
	for i, w in ipairs(widths) do
		local bar_ = new("Frame", {
			BackgroundColor3 = BLACK,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, (i - 2) * 6),
			Size = UDim2.fromOffset(w, 2.5),
		}, btnFilter)
		corner(bar_, UDim.new(0, 2))
	end
end

-- center group: left arrow, favorite-mode star, right arrow
local btnLeft = circleButton(centerGroup, { LayoutOrder = 1 })
Icons.draw(btnLeft, "chevL", 18, BLACK)
local btnFavMode = circleButton(centerGroup, { LayoutOrder = 2 })
local favIcon = Icons.draw(btnFavMode, "starFill", 21, Color3.fromRGB(255, 160, 0))
local btnRight = circleButton(centerGroup, { LayoutOrder = 3 })
Icons.draw(btnRight, "chevR", 18, BLACK)

-- right group: favorites view (avatar + star), settings
local btnFavView = circleButton(rightGroup, { LayoutOrder = 1 })
do
	local av = new("ImageLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		Image = HEADSHOT,
		ZIndex = 2,
	}, btnFavView)
	corner(av, CIRCLE)
	local favBadge = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 3, 1, 3),
		Size = UDim2.fromOffset(16, 16),
		ZIndex = 3,
	}, btnFavView)
	Icons.draw(favBadge, "starFill", 16, GOLD)
end
local btnSettings = circleButton(rightGroup, { LayoutOrder = 2 })
Icons.draw(btnSettings, "gear", 20, BLACK)

-- extras: search drawer
local searchHolder = new("Frame", {
	Name = "SearchHolder",
	LayoutOrder = 3,
	Size = UDim2.new(1, 0, 0, 36),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	Visible = false,
}, panel)
local searchBox = new("TextBox", {
	Name = "SearchBox",
	Size = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.4,
	TextColor3 = BLACK,
	PlaceholderText = "Search emotes (or paste an emote ID)",
	PlaceholderColor3 = Color3.fromRGB(70, 70, 70),
	Text = "",
	ClearTextOnFocus = false,
	Font = Enum.Font.GothamMedium,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClipsDescendants = true,
}, searchHolder)
corner(searchBox, CIRCLE)
stroke(searchBox, BLACK, 1, 0.7)
new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 12) }, searchBox)

-- extras: filter row
local filterRow = new("ScrollingFrame", {
	Name = "FilterRow",
	LayoutOrder = 4,
	Size = UDim2.new(1, 0, 0, 94),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	ScrollingDirection = Enum.ScrollingDirection.X,
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	CanvasSize = UDim2.new(),
	ScrollBarThickness = 3,
	Visible = false,
}, panel)
corner(filterRow, UDim.new(0, 12))
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, filterRow)
new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, filterRow)

local filterUI = {}
for i, f in ipairs(FILTERS) do
	local btn = new("TextButton", {
		Name = f.name,
		LayoutOrder = i,
		Size = UDim2.fromOffset(66, 80),
		BackgroundTransparency = 1,
		Text = "",
	}, filterRow)
	local icon = new("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(50, 50),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.7,
		ScaleType = Enum.ScaleType.Fit,
		Image = "",
	}, btn)
	corner(icon, UDim.new(0, 12))
	local glyphBox = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, icon)
	Icons.draw(glyphBox, f.icon or "person", 30, WHITE)
	local label = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 0, 20),
		Text = f.name,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = WHITE,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, btn)
	filterUI[f.name] = { icon = icon, glyph = glyphBox, label = label }
	btn.Activated:Connect(function()
		if f.name == "All" then
			state.filter = nil
		else
			state.filter = (state.filter == f.name) and nil or f.name
		end
		for name, ui in pairs(filterUI) do
			local selected = (name == "All" and state.filter == nil) or name == state.filter
			ui.icon.BackgroundColor3 = selected and GOLD or WHITE
			ui.icon.BackgroundTransparency = selected and 0.2 or 0.7
			ui.label.TextColor3 = selected and GOLD or WHITE
		end
		fullRefresh(true)
	end)
end
filterUI.All.icon.BackgroundColor3 = GOLD
filterUI.All.icon.BackgroundTransparency = 0.2
filterUI.All.label.TextColor3 = GOLD

local function updateFilterIcons()
	for name, ui in pairs(filterUI) do
		local e = rep[name]
		if e and e.id then
			ui.icon.Image = thumb(e.id)
			ui.glyph.Visible = false
		end
	end
end

-- extras: settings
local settingsFrame = new("Frame", {
	Name = "Settings",
	LayoutOrder = 5,
	Size = UDim2.new(1, 0, 0, 92),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.5,
	Visible = false,
}, panel)
corner(settingsFrame, UDim.new(0, 12))
stroke(settingsFrame, WHITE, 1, 0.85)
new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -90, 0, 46),
	Text = "Quick emotes button",
	Font = Enum.Font.GothamMedium,
	TextSize = 15,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
}, settingsFrame)

new("Frame", {
	Position = UDim2.new(0, 14, 0, 46),
	Size = UDim2.new(1, -28, 0, 1),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.88,
	BorderSizePixel = 0,
}, settingsFrame)
new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 46),
	Size = UDim2.new(1, -90, 0, 46),
	Text = "Emote button",
	Font = Enum.Font.GothamMedium,
	TextSize = 15,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
}, settingsFrame)

local function makeToggle(parent, initial, onChanged, rowY)
	local value = initial
	local sw = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0, rowY or 23),
		Size = UDim2.fromOffset(46, 24),
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = initial and GREEN or GREY,
	}, parent)
	corner(sw, CIRCLE)
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, initial and 25 or 3, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = WHITE,
	}, sw)
	corner(knob, CIRCLE)
	local function apply(v)
		value = v
		tween(knob, 0.18, { Position = UDim2.new(0, v and 25 or 3, 0.5, 0) })
		tween(sw, 0.18, { BackgroundColor3 = v and GREEN or GREY })
	end
	sw.Activated:Connect(function()
		apply(not value)
		onChanged(value)
	end)
	return { set = apply }
end

---------------------------------------------------------------------- toast
local toastLabel = new("TextLabel", {
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -70),
	Size = UDim2.fromOffset(0, 30),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.3,
	TextColor3 = WHITE,
	Font = Enum.Font.GothamMedium,
	TextSize = 14,
	Text = "",
	Visible = false,
	ZIndex = 60,
}, gui)
corner(toastLabel, UDim.new(0, 15))
new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, toastLabel)
local toastToken = 0
toast = function(msg)
	toastToken = toastToken + 1
	local mine = toastToken
	toastLabel.Text = msg
	toastLabel.Visible = true
	task.delay(2.4, function()
		if mine == toastToken then
			toastLabel.Visible = false
		end
	end)
end

---------------------------------------------------------------------- list + pages
local function computeShown()
	local list = {}
	local q = string.lower(state.query):match("^%s*(.-)%s*$")
	for _, e in ipairs(emotes) do
		local okFav = (not state.viewFavs) or Save.favorites[e.key]
		local okCat = (not state.filter) or e.cats[state.filter]
		local okQuery = (q == "") or string.find(e.lname, q, 1, true)
		if okFav and okCat and okQuery then
			list[#list + 1] = e
		end
	end
	-- typed an emote ID that isn't in the list: offer it as a card
	if q:match("^%d+$") and #q >= 4 and not byKey[q] and not state.viewFavs and not state.filter then
		list[#list + 1] = { key = q, id = tonumber(q), name = "Emote " .. q, lname = "", cats = {}, idx = 1e9, custom = true }
	end
	table.sort(list, function(a, b)
		local ua, ub = usageSnap[a.key] or 0, usageSnap[b.key] or 0
		if ua ~= ub then
			return ua > ub
		end
		return a.idx < b.idx
	end)
	return list
end

local function updateFooter()
	local txt = string.format("Page %d / %d   |   %d emote%s", currentPage, pageCount, #shown, #shown == 1 and "" or "s")
	if state.viewFavs then
		txt = txt .. "   |   Favorites"
	end
	if state.filter then
		txt = txt .. "   |   " .. state.filter
	end
	if loadingCatalog then
		txt = txt .. "   |   loading catalog..."
	end
	footer.Text = txt
	emptyLabel.Visible = (#shown == 0)
	if state.viewFavs then
		emptyLabel.Text = "No favorites yet. Tap the star button, then tap emotes to add them."
	else
		emptyLabel.Text = "No emotes found"
	end
	btnLeft.BackgroundTransparency = currentPage > 1 and 0.45 or 0.8
	btnRight.BackgroundTransparency = currentPage < pageCount and 0.45 or 0.8
end

local function toggleFavorite(e)
	if Save.favorites[e.key] then
		Save.favorites[e.key] = nil
		Save.names[e.key] = nil
		toast("Removed from favorites")
	else
		Save.favorites[e.key] = true
		if not e.builtin then
			Save.names[e.key] = e.name
		end
		toast("Favorited: " .. e.name)
	end
	Storage.queueSave()
	rebuildQuickIfOpen()
end

local function onCardActivated(e, starLabel, card)
	card.BackgroundTransparency = 0.1
	tween(card, 0.3, { BackgroundTransparency = 0.35 })
	if e.custom then
		e = registerEmote(e.id, e.name)
	end
	if state.favMode then
		toggleFavorite(e)
		starLabel.Visible = Save.favorites[e.key] == true
	else
		playEmote(e)
	end
end

local function buildCard(parent, e, order)
	local card = new("Frame", {
		Name = "Card",
		LayoutOrder = order,
		BackgroundColor3 = Color3.fromRGB(25, 25, 32),
		BackgroundTransparency = 0.35,
	}, parent)
	corner(card, UDim.new(0, 10))
	stroke(card, WHITE, 1, 0.85)

	if e.id then
		new("ImageLabel", {
			Name = "Thumb",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -34),
			ScaleType = Enum.ScaleType.Fit,
			Image = thumb(e.id),
		}, card)
	else
		local thumbBox = new("Frame", {
			Name = "Thumb",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -34),
		}, card)
		Icons.draw(thumbBox, e.icon or "person", 40, WHITE)
	end

	local nameLbl = new("TextLabel", {
		Name = "Name",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 3, 1, -30),
		Size = UDim2.new(1, -6, 0, 28),
		Text = e.name,
		TextScaled = true,
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextColor3 = WHITE,
	}, card)
	new("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 6 }, nameLbl)

	local star = new("Frame", {
		Name = "Fav",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 2),
		Size = UDim2.fromOffset(18, 18),
		Visible = Save.favorites[e.key] == true,
		ZIndex = 3,
	}, card)
	Icons.draw(star, "starFill", 16, GOLD)

	local hit = new("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		ZIndex = 4,
	}, card)
	hit.Activated:Connect(function()
		onCardActivated(e, star, card)
	end)
	return card
end

local function pageSig(i)
	local from = (i - 1) * CARDS_PER_PAGE + 1
	local keys = {}
	for k = from, math.min(from + CARDS_PER_PAGE - 1, #shown) do
		keys[#keys + 1] = shown[k].key
	end
	return table.concat(keys, ",")
end

local function destroyPage(i)
	local b = built[i]
	if b then
		b.frame:Destroy()
		built[i] = nil
	end
end

local function ensurePage(i)
	if i < 1 or i > pageCount then
		return
	end
	local sig = pageSig(i)
	local b = built[i]
	if b and b.sig == sig then
		return
	end
	if b then
		b.frame:Destroy()
	end
	local frame = new("Frame", {
		Name = "Page" .. i,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(i - 1, 0),
	}, pageTrack)
	local grid = new("UIGridLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, frame)
	if state.compact then
		grid.CellSize = UDim2.new(0.2, -8, 0.5, -5)
		grid.CellPadding = UDim2.fromOffset(8, 6)
	else
		grid.CellSize = UDim2.new(0.1, -7, 1, -10)
		grid.CellPadding = UDim2.fromOffset(7, 0)
	end
	local from = (i - 1) * CARDS_PER_PAGE + 1
	for k = from, math.min(from + CARDS_PER_PAGE - 1, #shown) do
		buildCard(frame, shown[k], k)
	end
	built[i] = { frame = frame, sig = sig }
end

local function syncPages()
	local drop = {}
	for i in pairs(built) do
		if i > pageCount or math.abs(i - currentPage) > 2 then
			drop[#drop + 1] = i
		end
	end
	for _, i in ipairs(drop) do
		destroyPage(i)
	end
	for i = currentPage - 1, currentPage + 1 do
		ensurePage(i)
	end
end

-- full rebuild (re-sorts by how often you use each emote)
fullRefresh = function(resetPage)
	usageSnap = {}
	for k, v in pairs(Save.usage) do
		usageSnap[k] = v
	end
	shown = computeShown()
	pageCount = math.max(1, math.ceil(#shown / CARDS_PER_PAGE))
	if resetPage then
		currentPage = 1
	end
	currentPage = math.clamp(currentPage, 1, pageCount)
	local all = {}
	for i in pairs(built) do
		all[#all + 1] = i
	end
	for _, i in ipairs(all) do
		destroyPage(i)
	end
	syncPages()
	pageTrack.Position = UDim2.fromScale(-(currentPage - 1), 0)
	updateFooter()
end

-- gentle update used while the catalog is still streaming in (keeps your page and order)
softRefresh = function()
	shown = computeShown()
	pageCount = math.max(1, math.ceil(#shown / CARDS_PER_PAGE))
	currentPage = math.clamp(currentPage, 1, pageCount)
	syncPages()
	updateFooter()
end

local trackTween
goPage = function(p)
	p = math.clamp(p, 1, pageCount)
	if p == currentPage then
		return
	end
	currentPage = p
	syncPages()
	if trackTween then
		trackTween:Cancel()
	end
	trackTween = tween(pageTrack, 0.32, { Position = UDim2.fromScale(-(p - 1), 0) })
	updateFooter()
end

local function applyLayoutMode()
	local w = gui.AbsoluteSize.X
	if w <= 0 then
		return
	end
	local compact = w < 720
	local h
	if compact then
		h = 232
	else
		local cardW = (w * 0.96) / CARDS_PER_PAGE
		h = math.clamp(math.floor(cardW + 48), 124, 230)
	end
	bar.Size = UDim2.new(1, 0, 0, h)
	if compact ~= state.compact then
		state.compact = compact
		fullRefresh(false)
	end
end

---------------------------------------------------------------------- playing emotes
local customTrack = nil
local function tryPlayById(hum, id)
	local ok, success = pcall(function()
		return hum:PlayEmoteAndGetAnimTrackById(id)
	end)
	if ok and success then
		return true
	end
	local desc = hum:FindFirstChildOfClass("HumanoidDescription")
	if desc then
		local name = "EM" .. tostring(id)
		local pOk = pcall(function()
			local list = desc:GetEmotes()
			list[name] = { id }
			desc:SetEmotes(list)
		end)
		if pOk then
			local ok2, res = pcall(function()
				return hum:PlayEmote(name)
			end)
			if ok2 and res then
				return true
			end
		end
	end

	-- last resort (executors): load the emote's animation ourselves and play it
	local ok3 = pcall(function()
		local objs = game:GetObjects("rbxassetid://" .. tostring(id))
		local anim
		for _, o in ipairs(objs) do
			if o:IsA("Animation") then
				anim = o
			else
				anim = o:FindFirstChildWhichIsA("Animation", true)
			end
			if anim then
				break
			end
		end
		if not anim then
			error("no animation inside asset")
		end
		if customTrack then
			customTrack:Stop()
			customTrack = nil
		end
		local animator = hum:FindFirstChildOfClass("Animator") or hum
		local track = animator:LoadAnimation(anim)
		track.Priority = Enum.AnimationPriority.Action
		track:Play()
		customTrack = track
		local conn
		conn = hum.Running:Connect(function(speed)
			if speed > 0.5 then
				track:Stop()
				conn:Disconnect()
			end
		end)
	end)
	return ok3
end

playEmote = function(e)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		toast("No character to emote with")
		return
	end
	local ok = false
	if e.builtin then
		local s, r = pcall(function()
			return hum:PlayEmote(e.builtin)
		end)
		ok = s and r == true
	else
		ok = tryPlayById(hum, e.id)
	end
	if ok then
		Save.usage[e.key] = (Save.usage[e.key] or 0) + 1
		Storage.queueSave()
	else
		toast("Can't play that emote (needs R15, or you may not own it)")
	end
end

---------------------------------------------------------------------- floating icon (draggable)
local floatBtn = new("ImageButton", {
	Name = "FloatingIcon",
	Position = UDim2.fromOffset(14, 110),
	Size = UDim2.fromOffset(48, 48),
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.45,
	Image = HEADSHOT,
	ImageTransparency = 0.05,
	AutoButtonColor = false,
	Visible = false, -- shown once your saved settings are read (you may have hidden it)
	ZIndex = 50,
}, gui)
corner(floatBtn, CIRCLE)
stroke(floatBtn, WHITE, 2, 0.4)

local panelOpen = false
local function setPanel(open)
	panelOpen = open
	if open then
		fullRefresh(false)
		panel.Visible = true
		panel.Position = UDim2.new(0.5, 0, 0, -(math.max(panel.AbsoluteSize.Y, 260) + 140))
		tween(panel, 0.45, { Position = UDim2.new(0.5, 0, 0, PANEL_TOP) }, Enum.EasingStyle.Back)
	else
		tween(panel, 0.35, { Position = UDim2.new(0.5, 0, 0, -(panel.AbsoluteSize.Y + 140)) })
		task.delay(0.4, function()
			if not panelOpen then
				panel.Visible = false
			end
		end)
	end
end

do
	local dragging, moved = false, false
	local dragStart, startPx
	floatBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = input.Position
			local ss = gui.AbsoluteSize
			local p = floatBtn.Position
			startPx = Vector2.new(p.X.Scale * ss.X + p.X.Offset, p.Y.Scale * ss.Y + p.Y.Offset)
			local conn
			conn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					conn:Disconnect()
					if dragging then
						dragging = false
						if not moved then
							setPanel(not panelOpen)
						end
					end
				end
			end)
		end
	end)
	track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then
				moved = true
			end
			if moved then
				local ss = gui.AbsoluteSize
				local x = math.clamp(startPx.X + delta.X, 0, math.max(0, ss.X - floatBtn.AbsoluteSize.X))
				local y = math.clamp(startPx.Y + delta.Y, 0, math.max(0, ss.Y - floatBtn.AbsoluteSize.Y))
				floatBtn.Position = UDim2.fromOffset(x, y)
			end
		end
	end))
end

---------------------------------------------------------------------- quick emotes (half-circle)
local QR = 92 -- radius of the half circle
local CENTER = 13 -- half of the quick button size

local quickRoot = new("Frame", {
	Name = "QuickRoot",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -32, 0.5, 0),
	Size = UDim2.fromOffset(26, 26),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)

local ringBg = new("Frame", {
	Name = "Ring",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromOffset(CENTER, CENTER),
	Size = UDim2.fromOffset(0, 0),
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.72,
	Visible = false,
	ZIndex = 10,
}, quickRoot)
corner(ringBg, CIRCLE)
stroke(ringBg, WHITE, 1, 0.8)

local quickBtn = new("ImageButton", {
	Name = "QuickButton",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.55,
	Image = HEADSHOT,
	ImageTransparency = 0.15,
	AutoButtonColor = false,
	ZIndex = 20,
}, quickRoot)
corner(quickBtn, CIRCLE)
stroke(quickBtn, WHITE, 1, 0.5)

-- three tiny buttons under the quick button: previous page, filter, next page
local function quickSmallButton(x)
	local b = new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(x, 34),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		TextSize = 11,
		Font = Enum.Font.GothamBold,
		TextColor3 = BLACK,
		Visible = false,
		ZIndex = 21,
	}, quickRoot)
	corner(b, CIRCLE)
	stroke(b, BLACK, 1, 0.7)
	return b
end
local quickL = quickSmallButton(CENTER - 26)
Icons.draw(quickL, "chevL", 12, BLACK)
local quickF = quickSmallButton(CENTER)
local quickR = quickSmallButton(CENTER + 26)
Icons.draw(quickR, "chevR", 12, BLACK)
for i, w in ipairs({ 11, 8, 4 }) do
	local fbar = new("Frame", {
		BackgroundColor3 = BLACK,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, (i - 2) * 4),
		Size = UDim2.fromOffset(w, 2),
		ZIndex = 22,
	}, quickF)
	corner(fbar, UDim.new(0, 1))
end

local quickPageLabel = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(CENTER, 60),
	Size = UDim2.fromOffset(84, 12),
	BackgroundTransparency = 1,
	Text = "",
	TextSize = 11,
	Font = Enum.Font.GothamMedium,
	TextColor3 = WHITE,
	TextStrokeTransparency = 0.4,
	Visible = false,
	ZIndex = 21,
}, quickRoot)

local quickEmpty = new("TextLabel", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(0, -12, 0.5, 0),
	Size = UDim2.fromOffset(0, 26),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundColor3 = BLACK,
	BackgroundTransparency = 0.4,
	Text = "No favorites yet",
	TextSize = 13,
	Font = Enum.Font.GothamMedium,
	TextColor3 = WHITE,
	Visible = false,
	ZIndex = 21,
}, quickRoot)
corner(quickEmpty, UDim.new(0, 13))
new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, quickEmpty)

-- mode "emotes" = your favorites, mode "filters" = the category picker
local quick = { open = false, page = 1, items = {}, mode = "emotes", filter = nil }

local function favList(filterName)
	local list = {}
	for key in pairs(Save.favorites) do
		local e = byKey[key]
		if e and ((not filterName) or e.cats[filterName]) then
			list[#list + 1] = e
		end
	end
	table.sort(list, function(a, b)
		local ua, ub = Save.usage[a.key] or 0, Save.usage[b.key] or 0
		if ua ~= ub then
			return ua > ub
		end
		return a.idx < b.idx
	end)
	return list
end

-- "All" + only the categories that actually contain one of your favorites
local function quickCategories()
	local counts, firstWithImage = {}, {}
	local total = 0
	for _, e in ipairs(favList(nil)) do
		total = total + 1
		for cat in pairs(e.cats) do
			counts[cat] = (counts[cat] or 0) + 1
			if e.id and not firstWithImage[cat] then
				firstWithImage[cat] = e
			end
		end
	end
	local out = { { name = "All", icon = "grid", count = total, e = nil } }
	for _, f in ipairs(FILTERS) do
		if f.name ~= "All" and counts[f.name] then
			out[#out + 1] = { name = f.name, icon = f.icon, count = counts[f.name], e = firstWithImage[f.name] }
		end
	end
	return out
end

local function quickList()
	if quick.mode == "filters" then
		return quickCategories()
	end
	return favList(quick.filter)
end

local function clearQuickItems()
	for _, it in ipairs(quick.items) do
		it:Destroy()
	end
	quick.items = {}
end

local function quickPages()
	return math.max(1, math.ceil(#quickList() / QUICK_PER_PAGE))
end

local function showQuickPage(p)
	clearQuickItems()
	local filtersMode = quick.mode == "filters"
	local list = quickList()
	local pages = math.max(1, math.ceil(#list / QUICK_PER_PAGE))
	quick.page = math.clamp(p, 1, pages)

	local label = quick.page .. "/" .. pages
	if filtersMode then
		label = "Filters " .. label
	elseif quick.filter then
		label = label .. " | " .. quick.filter
	end
	quickPageLabel.Text = label

	local filterActive = filtersMode or quick.filter ~= nil
	quickF.BackgroundColor3 = filterActive and GOLD or WHITE
	quickF.BackgroundTransparency = filterActive and 0.1 or 0.45

	if quick.filter and not filtersMode then
		quickEmpty.Text = "No favorites in " .. quick.filter
	else
		quickEmpty.Text = "No favorites yet"
	end
	quickEmpty.Visible = (#list == 0)

	local first = (quick.page - 1) * QUICK_PER_PAGE
	local n = math.max(0, math.min(QUICK_PER_PAGE, #list - first))
	for i = 1, n do
		local entry = list[first + i]
		local theta = math.pi / 2 + ((i - 0.5) / n) * math.pi
		local tx = CENTER + QR * math.cos(theta)
		local ty = CENTER - QR * math.sin(theta)

		local iconId
		if filtersMode then
			iconId = entry.e and entry.e.id
		else
			iconId = entry.id
		end
		local selected = filtersMode and ((entry.name == "All" and quick.filter == nil) or entry.name == quick.filter)
		local size = filtersMode and 40 or 38

		local item = new("ImageButton", {
			Name = "Q" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(CENTER, CENTER),
			Size = UDim2.fromOffset(0, 0),
			BackgroundColor3 = DARK,
			BackgroundTransparency = 0.35,
			AutoButtonColor = false,
			ScaleType = Enum.ScaleType.Fit,
			Image = iconId and thumb(iconId) or "",
			ZIndex = 15,
		}, quickRoot)
		corner(item, CIRCLE)
		stroke(item, selected and GOLD or WHITE, selected and 2 or 1, selected and 0 or 0.6)
		if not iconId then
			local fallbackBox = new("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
			}, item)
			Icons.draw(fallbackBox, entry.icon or "person", 24, WHITE)
		end
		if filtersMode then
			-- category name under the circle
			new("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 1, 1),
				Size = UDim2.fromOffset(46, 11),
				BackgroundTransparency = 1,
				Text = entry.name,
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextColor3 = selected and GOLD or WHITE,
				TextStrokeTransparency = 0.2,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, item)
		end
		item.Activated:Connect(function()
			if filtersMode then
				if entry.name == "All" then
					quick.filter = nil
				else
					quick.filter = entry.name
				end
				quick.mode = "emotes"
				showQuickPage(1)
			else
				playEmote(entry)
				toast(entry.name)
			end
		end)
		quick.items[#quick.items + 1] = item
		task.delay((i - 1) * 0.035, function()
			if item.Parent then
				tween(item, 0.35, { Size = UDim2.fromOffset(size, size), Position = UDim2.fromOffset(tx, ty) }, Enum.EasingStyle.Back)
			end
		end)
	end
end

local RING_D = (QR + 30) * 2
local function setQuickControlsVisible(v)
	quickL.Visible = v
	quickF.Visible = v
	quickR.Visible = v
	quickPageLabel.Visible = v
end

local function openQuick()
	if quick.open then
		return
	end
	quick.open = true
	quick.mode = "emotes"
	ringBg.Visible = true
	ringBg.Size = UDim2.fromOffset(0, 0)
	tween(ringBg, 0.4, { Size = UDim2.fromOffset(RING_D, RING_D) }, Enum.EasingStyle.Back)
	setQuickControlsVisible(true)
	showQuickPage(1)
end

local function closeQuick()
	if not quick.open then
		return
	end
	quick.open = false
	for _, it in ipairs(quick.items) do
		tween(it, 0.2, { Size = UDim2.fromOffset(0, 0), Position = UDim2.fromOffset(CENTER, CENTER) })
	end
	tween(ringBg, 0.25, { Size = UDim2.fromOffset(0, 0) })
	setQuickControlsVisible(false)
	quickEmpty.Visible = false
	task.delay(0.3, function()
		if not quick.open then
			clearQuickItems()
			ringBg.Visible = false
		end
	end)
end

rebuildQuickIfOpen = function()
	if quick.open then
		showQuickPage(quick.page)
	end
end

quickBtn.Activated:Connect(function()
	if quick.open then
		closeQuick()
	else
		openQuick()
	end
end)
quickL.Activated:Connect(function()
	local pages = quickPages()
	showQuickPage(quick.page <= 1 and pages or quick.page - 1)
end)
quickR.Activated:Connect(function()
	local pages = quickPages()
	showQuickPage(quick.page >= pages and 1 or quick.page + 1)
end)
quickF.Activated:Connect(function()
	if quick.mode == "filters" then
		quick.mode = "emotes"
	else
		quick.mode = "filters"
	end
	showQuickPage(1)
end)

local quickSwitch = makeToggle(settingsFrame, false, function(v)
	Save.settings.quick = v
	quickRoot.Visible = v
	if not v then
		closeQuick()
	end
	Storage.queueSave()
end)

-- hide / show the floating emote button (the quick button is separate and stays as it is)
local function applyButtonVisibility()
	local hidden = Save.settings.hideButton == true
	floatBtn.Visible = not hidden
	if hidden and panelOpen then
		setPanel(false)
	end
end

local buttonSwitch = makeToggle(settingsFrame, true, function(v)
	Save.settings.hideButton = not v
	applyButtonVisibility()
	Storage.queueSave()
	if not v then
		toast("Emote button hidden. Type /sofi in chat to bring it back.")
	end
end, 69)

-- bring it back by typing /sofi or /emotes in chat (also opens or closes the menu when it is already showing)
-- safety net: if saved settings never finish loading, the button still shows up
task.delay(60, function()
	if Inst.alive and not Save.settings.hideButton then
		floatBtn.Visible = true
	end
end)

local lastCommand = 0
local function onRestoreCommand()
	if not Inst.alive or os.clock() - lastCommand < 1 then
		return
	end
	lastCommand = os.clock()
	if Save.settings.hideButton then
		Save.settings.hideButton = false
		buttonSwitch.set(true)
		applyButtonVisibility()
		Storage.queueSave()
		toast("Emote button is back")
	else
		setPanel(not panelOpen)
	end
end

track(player.Chatted:Connect(function(msg)
	local text = string.lower(tostring(msg)):match("^%s*(.-)%s*$")
	if text == "/sofi" or text == "/emotes" then
		onRestoreCommand()
	end
end))
pcall(function()
	-- the newer Roblox chat handles slash commands itself
	local TextChatService = game:GetService("TextChatService")
	local holder = TextChatService:FindFirstChild("TextChatCommands") or TextChatService
	local old = holder:FindFirstChild("SofiEmotesCommand")
	if old then
		old:Destroy()
	end
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = "SofiEmotesCommand"
	cmd.PrimaryAlias = "/sofi"
	cmd.SecondaryAlias = "/emotes"
	cmd.Parent = holder
	track(cmd.Triggered:Connect(onRestoreCommand))
	onCleanup(function()
		cmd:Destroy()
	end)
end)

---------------------------------------------------------------------- button wiring
btnLeft.Activated:Connect(function()
	goPage(currentPage - 1)
end)
btnRight.Activated:Connect(function()
	goPage(currentPage + 1)
end)

btnFavMode.Activated:Connect(function()
	state.favMode = not state.favMode
	setActive(btnFavMode, state.favMode)
	Icons.tint(favIcon, state.favMode and BLACK or Color3.fromRGB(255, 160, 0))
	toast(state.favMode and "Favorite mode ON: tap emotes to favorite them" or "Favorite mode OFF: tap emotes to play them")
end)

btnFavView.Activated:Connect(function()
	state.viewFavs = not state.viewFavs
	setActive(btnFavView, state.viewFavs)
	fullRefresh(true)
end)

local searchOpen = false
local function setSearch(open)
	searchOpen = open
	setActive(btnSearch, open)
	if open then
		searchHolder.Visible = true
		local w = math.min(280, math.max(120, searchHolder.AbsoluteSize.X - 4))
		tween(searchBox, 0.3, { Size = UDim2.new(0, w, 1, 0) })
		task.delay(0.3, function()
			if searchOpen then
				searchBox:CaptureFocus()
			end
		end)
	else
		searchBox.Text = ""
		tween(searchBox, 0.25, { Size = UDim2.new(0, 0, 1, 0) })
		task.delay(0.25, function()
			if not searchOpen then
				searchHolder.Visible = false
			end
		end)
	end
end
btnSearch.Activated:Connect(function()
	setSearch(not searchOpen)
end)

local queryToken = 0
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	queryToken = queryToken + 1
	local mine = queryToken
	task.delay(0.2, function()
		if mine == queryToken then
			state.query = searchBox.Text
			fullRefresh(true)
		end
	end)
end)

btnFilter.Activated:Connect(function()
	filterRow.Visible = not filterRow.Visible
	setActive(btnFilter, filterRow.Visible)
end)

btnSettings.Activated:Connect(function()
	settingsFrame.Visible = not settingsFrame.Visible
	setActive(btnSettings, settingsFrame.Visible)
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayoutMode)

---------------------------------------------------------------------- startup
applyLayoutMode()
if state.compact == nil then
	state.compact = false
end
fullRefresh(true)

-- ---- emote catalog loading (tries several routes so it works in different environments)
local function addCatalogItem(fresh, id, name, itemType)
	if type(id) ~= "number" or type(name) ~= "string" then
		return false
	end
	if tostring(itemType) == "Bundle" then
		return false
	end
	local _, isNew = registerEmote(id, name)
	fresh[#fresh + 1] = { id, name }
	return isNew
end

local lastSoft = 0
local function softThrottled()
	if os.clock() - lastSoft > 1.2 then
		lastSoft = os.clock()
		softRefresh()
		updateFilterIcons()
	end
end

-- route 1: Roblox's own catalog service
local function loadViaEditorService(fresh)
	local pages
	for attempt = 1, 3 do
		local ok, res = pcall(function()
			local params = CatalogSearchParams.new()
			params.AssetTypes = { Enum.AvatarAssetType.EmoteAnimation }
			pcall(function()
				params.SortType = Enum.CatalogSortType.MostFavorited
			end)
			pcall(function()
				params.SalesTypeFilter = Enum.SalesTypeFilter.All
			end)
			pcall(function()
				params.IncludeOffSale = true
			end)
			pcall(function()
				params.Limit = 120
			end)
			local okA, resA = pcall(function()
				return AvatarEditorService:SearchCatalogAsync(params)
			end)
			if okA and resA then
				return resA
			end
			return AvatarEditorService:SearchCatalog(params)
		end)
		if ok and res then
			pages = res
			break
		end
		task.wait(2 * attempt)
	end
	if not pages then
		return false
	end

	local gotAny = false
	for _ = 1, 400 do
		if not Inst.alive then
			return gotAny
		end
		local okP, items = pcall(function()
			return pages:GetCurrentPage()
		end)
		if okP and items then
			local changed = false
			for _, it in ipairs(items) do
				gotAny = true
				if addCatalogItem(fresh, it.Id, it.Name, it.ItemType) then
					changed = true
				end
			end
			if changed then
				softThrottled()
			end
		end
		if pages.IsFinished then
			break
		end
		local advanced = false
		for attempt = 1, 5 do
			local okA = pcall(function()
				pages:AdvanceToNextPageAsync()
			end)
			if okA then
				advanced = true
				break
			end
			task.wait(2 * attempt)
		end
		if not advanced then
			break
		end
		task.wait(0.35)
	end
	return gotAny
end

-- route 2: the executor's HTTP function talking to the public catalog web API
local function getRequestFunction()
	if type(request) == "function" then
		return request
	end
	if type(http_request) == "function" then
		return http_request
	end
	if type(syn) == "table" and type(syn.request) == "function" then
		return syn.request
	end
	if type(http) == "table" and type(http.request) == "function" then
		return http.request
	end
	return nil
end

local function loadViaHttp(fresh)
	local req = getRequestFunction()
	if not req then
		return false
	end
	local hosts = { "https://catalog.roblox.com", "https://catalog.roproxy.com" }
	for _, host in ipairs(hosts) do
		local cursor = ""
		local gotAny = false
		for _ = 1, 300 do
			if not Inst.alive then
				return gotAny
			end
			local url = host .. "/v1/search/items/details?Category=12&Subcategory=39&Limit=30"
			if cursor ~= "" then
				url = url .. "&cursor=" .. HttpService:UrlEncode(cursor)
			end
			local res
			for try = 1, 3 do
				local ok, r = pcall(function()
					return req({ Url = url, Method = "GET" })
				end)
				res = ok and r or nil
				local status = type(res) == "table" and (res.StatusCode or res.status_code) or nil
				if status == 429 then
					task.wait(3 * try)
				else
					break
				end
			end
			local status = type(res) == "table" and (res.StatusCode or res.status_code) or nil
			if status ~= 200 then
				break
			end
			local okJ, body = pcall(function()
				return HttpService:JSONDecode(res.Body)
			end)
			if not okJ or type(body) ~= "table" or type(body.data) ~= "table" then
				break
			end
			local changed = false
			for _, it in ipairs(body.data) do
				gotAny = true
				if addCatalogItem(fresh, it.id, it.name, it.itemType) then
					changed = true
				end
			end
			if changed then
				softThrottled()
			end
			cursor = body.nextPageCursor
			if type(cursor) ~= "string" or cursor == "" then
				break
			end
			task.wait(0.5)
		end
		if gotAny then
			return true
		end
	end
	return false
end

-- Re-execute this script on teleports / server hops (needs queue_on_teleport + file access).
local function queueReload()
	if Storage.mode ~= "files" then
		return
	end
	local selfFile = filePath("main.lua")
	local okFile, exists = pcall(function()
		return isfile(selfFile)
	end)
	if not okFile or not exists then
		return
	end
	local q = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
	if type(q) ~= "function" then
		return
	end
	local code = 'local g = (type(getgenv) == "function" and getgenv()) or _G '
		.. "if g.__EmoteMenuBootAt and os.clock() - g.__EmoteMenuBootAt < 5 then return end "
		.. "g.__EmoteMenuBootAt = os.clock() "
		.. "task.spawn(function() "
		.. "if not game:IsLoaded() then game.Loaded:Wait() end "
		.. "task.wait(2) "
		.. 'local ok, fn = pcall(function() return loadstring(readfile("' .. selfFile .. '")) end) '
		.. "if ok and fn then pcall(fn) end "
		.. "end)"
	pcall(q, code)
end

---------------------------------------------------------------------- intro (only when you run the script yourself)
-- Black screen fades in, a bubbly title scrambles and flies away, an avatar does emotes and runs off,
-- then "Welcome, <your name>". Press the Skip button to skip it. Auto-runs (teleports, auto-execute) skip it.
local intro = { active = false }

local function playIntro()
	local TextService = game:GetService("TextService")
	local camera = workspace.CurrentCamera
	local view = (camera and camera.ViewportSize) or Vector2.new(1280, 720)
	if view.X < 200 or view.Y < 120 then
		view = Vector2.new(1280, 720)
	end
	local W, H = view.X, view.Y
	local FONT = Enum.Font.FredokaOne
	local WHITE_T = Color3.new(1, 1, 1)
	local OUTLINE = Color3.fromRGB(25, 25, 45)

	local ig = new("ScreenGui", {
		Name = GUI_NAME .. "Intro",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 2000,
		IgnoreGuiInset = true,
	}, parentGui)
	intro.gui = ig
	onCleanup(function()
		pcall(function()
			ig:Destroy()
		end)
	end)

	local skipped = false
	local bg = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true, -- keeps taps from reaching the game while the intro plays
	}, ig)

	-- the Skip button (bottom right)
	local skipBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(104, 38),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "Skip",
		Font = Enum.Font.FredokaOne,
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 20,
	}, ig)
	new("UIPadding", { PaddingLeft = UDim.new(0, 22) }, skipBtn)
	corner(skipBtn, UDim.new(1, 0))
	local skipStroke = new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Transparency = 1 }, skipBtn)
	local skipIcon = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
	}, skipBtn)
	Icons.draw(skipIcon, "chevR", 16, Color3.new(1, 1, 1))
	skipBtn.Activated:Connect(function()
		skipped = true
		skipBtn.Visible = false
	end)
	tw(skipBtn, 0.6, { BackgroundTransparency = 0.82, TextTransparency = 0 })
	tw(skipStroke, 0.6, { Transparency = 0.35 })

	local function alive()
		return Inst.alive and ig.Parent ~= nil
	end
	local function pause(t)
		local t0 = os.clock()
		while not skipped and alive() and os.clock() - t0 < t do
			task.wait(0.03)
		end
	end
	local function tw(obj, t, props, style, dir)
		return tween(obj, t, props, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out)
	end
	-- a bubbly white text label with a soft dark outline (so it reads on a bright game too)
	local function bubbly(props)
		local base = {
			BackgroundTransparency = 1,
			Font = FONT,
			TextColor3 = WHITE_T,
			TextTransparency = 1,
		}
		for k, v in pairs(props) do
			base[k] = v
		end
		local lbl = new("TextLabel", base, ig)
		local st = new("UIStroke", { Color = OUTLINE, Thickness = 3, Transparency = 1 }, lbl)
		return lbl, st
	end

	local TS = math.floor(math.clamp(math.min(W * 0.075, H * 0.15), 28, 76))

	-- 1) black fades in
	tw(bg, 0.9, { BackgroundTransparency = 0 })

	-- start getting the avatar ready while the title plays
	local av = { done = false, emotes = {} }
	local vp, vpW, vpH
	task.spawn(function()
	local okBody, errBody = pcall(function()
		local okModel, model = pcall(function()
			local uid = player.UserId
			local okId, id = pcall(function()
				return Players:GetUserIdFromNameAsync("warmachine12908")
			end)
			if okId and type(id) == "number" then
				uid = id
			end
			local desc = Players:GetHumanoidDescriptionFromUserId(uid)
			return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		end)
		if okModel and typeof(model) == "Instance" then
			if alive() then
				vpH = math.floor(H * 0.58)
				vpW = math.floor(vpH * 0.8)
				vp = new("ViewportFrame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, 0, 0.47, 40),
					Size = UDim2.fromOffset(vpW, vpH),
					BackgroundTransparency = 1,
					ImageTransparency = 1,
					Ambient = Color3.fromRGB(170, 170, 170),
					LightColor = Color3.fromRGB(255, 255, 255),
					LightDirection = Vector3.new(0.3, -0.5, 1),
				}, ig)
				local world = new("WorldModel", nil, vp)
				model.Parent = world
				local hum = model:FindFirstChildOfClass("Humanoid")
				local hrp = model:FindFirstChild("HumanoidRootPart")
				if hrp then
					hrp.Anchored = true
				end
				if hum then
					hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
				model:PivotTo(CFrame.new(0, 3, 0))
				local cam = new("Camera", {
					FieldOfView = 40,
					CFrame = CFrame.lookAt(Vector3.new(0, 3.2, -10.5), Vector3.new(0, 3, 0)),
				}, vp)
				vp.CurrentCamera = cam
				av.model = model
				-- animations: only ones Roblox can actually load are kept
				local animator = hum and (hum:FindFirstChildOfClass("Animator") or new("Animator", nil, hum))
				local function loadAnim(ids)
					for _, id in ipairs(ids) do
						if not alive() or not animator then
							return nil
						end
						local anim = new("Animation", { AnimationId = "rbxassetid://" .. id })
						local ok, tr = pcall(function()
							return animator:LoadAnimation(anim)
						end)
						if ok and tr then
							local t0 = os.clock()
							while tr.Length <= 0 and os.clock() - t0 < 1.4 and alive() do
								task.wait(0.05)
							end
							if tr.Length > 0 then
								tr.Priority = Enum.AnimationPriority.Action
								tr.Looped = true
								return tr, id
							end
							pcall(function()
								tr:Destroy()
							end)
						end
					end
					return nil
				end
				av.idle = loadAnim({ 507766666, 616006778, 656117878 })
				-- two random emotes (dances, wave, cheer, laugh, point)
				local pool = { 507771019, 507776043, 507777268, 507770677, 507770239, 507770818, 507770453 }
				for i = #pool, 2, -1 do
					local j = math.random(1, i)
					pool[i], pool[j] = pool[j], pool[i]
				end
				local tried = 0
				while #av.emotes < 2 and tried < #pool and alive() do
					tried = tried + 1
					local tr = loadAnim({ pool[tried] })
					if tr then
						av.emotes[#av.emotes + 1] = tr
					end
				end
				-- then it runs or walks off the screen
				av.isRun = math.random() < 0.5
				if av.isRun then
					av.move = loadAnim({ 507767714, 616163682, 656118341 })
				else
					av.move = loadAnim({ 507777826, 616140816, 616010382 })
				end
				if not av.move then
					av.isRun = not av.isRun
					av.move = loadAnim(av.isRun and { 507767714, 616163682 } or { 507777826, 616140816 })
				end
				av.ok = (av.idle or av.emotes[1] or av.move) ~= nil
			else
				pcall(function()
					model:Destroy()
				end)
			end
		end
	end)
	if not okBody then
		warn("[EmoteMenu] intro avatar: " .. tostring(errBody))
	end
	av.done = true
	end)

	pause(1.0)

	-- 2) the title pops in letter by letter
	local text = "Sofi's Better Emotes"
	local widths, total = {}, 0
	for i = 1, #text do
		local ch = text:sub(i, i)
		local w = TextService:GetTextSize(ch, TS, FONT, Vector2.new(1000, 1000)).X
		if ch == " " then
			w = TS * 0.32
		end
		widths[i] = w
		total = total + w
	end
	local x = (W - total) / 2
	local y = H * 0.42 - TS / 2
	local letters = {}
	for i = 1, #text do
		local ch = text:sub(i, i)
		if ch ~= " " then
			local lbl, st = bubbly({
				Position = UDim2.fromOffset(x, y + 26),
				Size = UDim2.fromOffset(widths[i] + 2, TS * 1.25),
				Text = ch,
				TextSize = TS,
			})
			letters[#letters + 1] = { label = lbl, stroke = st, ch = ch, x = x, y = y, w = widths[i] }
		end
		x = x + widths[i]
	end
	for i, L in ipairs(letters) do
		task.delay(i * 0.04, function()
			if not alive() or skipped then
				return
			end
			tw(L.label, 0.45, { Position = UDim2.fromOffset(L.x, L.y), TextTransparency = 0 }, Enum.EasingStyle.Back)
			tw(L.stroke, 0.45, { Transparency = 0.15 })
		end)
	end
	pause(#letters * 0.04 + 1.5)

	-- 3) scramble, then the letters fly away
	if not skipped then
		local pool = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
		for _ = 1, 14 do
			if skipped or not alive() then
				break
			end
			for _, L in ipairs(letters) do
				local r = math.random(1, #pool)
				L.label.Text = pool:sub(r, r)
				L.label.Rotation = math.random(-10, 10)
			end
			pause(0.05)
		end
		for _, L in ipairs(letters) do
			L.label.Text = L.ch
			L.label.Rotation = 0
		end
		local reach = math.max(W, H)
		for _, L in ipairs(letters) do
			local ang = math.random() * math.pi * 2
			local dist = reach * (0.9 + math.random() * 0.5)
			local t = 0.9 + math.random() * 0.4
			tw(L.label, t, {
				Position = UDim2.fromOffset(L.x + math.cos(ang) * dist, L.y + math.sin(ang) * dist),
				Rotation = math.random(-540, 540),
				TextTransparency = 1,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tw(L.stroke, t, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end

	-- 4) the avatar does a couple of emotes under "everything free!"
	if not skipped then
		local waited = os.clock()
		while not av.done and not skipped and alive() and os.clock() - waited < 6 do
			task.wait(0.1)
		end
	end
	if not skipped and alive() and av.ok and vp then
		local free, freeStroke = bubbly({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.47, vpH / 2 + 26 + 20),
			Size = UDim2.fromOffset(W * 0.8, TS * 0.9),
			Text = "everything free!",
			TextSize = math.floor(TS * 0.65),
		})
		tw(vp, 0.6, { ImageTransparency = 0, Position = UDim2.new(0.5, 0, 0.47, 0) }, Enum.EasingStyle.Back)
		tw(free, 0.6, { TextTransparency = 0, Position = UDim2.new(0.5, 0, 0.47, vpH / 2 + 26) })
		tw(freeStroke, 0.6, { Transparency = 0.15 })
		-- the black slowly disappears while the avatar performs
		tw(bg, 7, { BackgroundTransparency = 0.7 }, Enum.EasingStyle.Linear)
		local current = av.idle
		if current then
			current:Play(0)
		end
		for _, tr in ipairs(av.emotes) do
			if skipped or not alive() then
				break
			end
			tr:Play(0.25)
			if current and current ~= tr then
				current:Stop(0.25)
			end
			current = tr
			pause(2.0)
		end
		-- then it runs or walks off to the left or right
		tw(free, 0.5, { TextTransparency = 1 })
		tw(freeStroke, 0.5, { Transparency = 1 })
		if not skipped and alive() and av.move then
			local dir = (math.random() < 0.5) and -1 or 1
			local angle = dir * math.rad(90)
			for i = 1, 8 do
				if av.model and av.model.Parent then
					av.model:PivotTo(CFrame.new(0, 3, 0) * CFrame.Angles(0, angle * (i / 8), 0))
				end
				task.wait(0.02)
			end
			if current then
				current:Stop(0.2)
			end
			av.move:Play(0.2)
			local dur = av.isRun and 1.9 or 3.0
			tw(vp, dur, { Position = UDim2.new(0.5, dir * (W / 2 + vpW), 0.47, 0) }, Enum.EasingStyle.Linear)
			pause(dur)
		end
		tw(vp, 0.3, { ImageTransparency = 1 })
	end

	-- 5) outro: the black is gone completely and the welcome title shows, then everything disappears
	if alive() then
		bg.Active = false
		pcall(function()
			bg.Interactable = false
		end)
		skipBtn.Visible = false
		if skipped then
			-- skipped: fade everything out quickly
			tw(bg, 0.3, { BackgroundTransparency = 1 })
			for _, d in ipairs(ig:GetDescendants()) do
				if d:IsA("TextLabel") then
					tw(d, 0.25, { TextTransparency = 1 })
				elseif d:IsA("UIStroke") then
					tw(d, 0.25, { Transparency = 1 })
				elseif d:IsA("ViewportFrame") then
					tw(d, 0.25, { ImageTransparency = 1 })
				end
			end
			task.wait(0.35)
		else
			tw(bg, 1.3, { BackgroundTransparency = 1 })
			local name = player.DisplayName
			if type(name) ~= "string" or name == "" then
				name = player.Name
			end
			local welcome, welcomeStroke = bubbly({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.42, 20),
				Size = UDim2.new(0.9, 0, 0, TS * 1.3),
				Text = "Welcome, " .. name,
				TextScaled = true,
			})
			new("UITextSizeConstraint", { MaxTextSize = TS, MinTextSize = 12 }, welcome)
			tw(welcome, 0.7, { TextTransparency = 0, Position = UDim2.new(0.5, 0, 0.42, 0) }, Enum.EasingStyle.Back)
			tw(welcomeStroke, 0.7, { Transparency = 0.15 })
			task.wait(2.4)
			tw(welcome, 0.6, { TextTransparency = 1, Position = UDim2.new(0.5, 0, 0.42, -16) })
			tw(welcomeStroke, 0.6, { Transparency = 1 })
			task.wait(0.7)
		end
	end
	pcall(function()
		ig:Destroy()
	end)
end

if manualRun then
	intro.active = true
	task.spawn(function()
		local ok, err = pcall(playIntro)
		if not ok then
			warn("[EmoteMenu] intro stopped: " .. tostring(err))
		end
		if intro.gui then
			pcall(function()
				intro.gui:Destroy() -- never leave the black screen behind
			end)
		end
		intro.active = false
	end)
end

task.spawn(function()
	-- stay light while the game is still starting up
	task.wait(1)
	if not Inst.alive then
		return
	end

	-- the intro (manual runs only) plays first; loading starts when it is over
	local waited = 0
	while intro.active and Inst.alive and waited < 40 do
		task.wait(0.25)
		waited = waited + 0.25
	end
	if not Inst.alive then
		return
	end

	-- 1) saved data
	Storage.load()
	if not Inst.alive then
		return
	end
	if manualRun and Save.settings.hideButton then
		Save.settings.hideButton = false -- you ran the script yourself: show the button again
		Storage.queueSave()
	end
	buttonSwitch.set(not Save.settings.hideButton)
	applyButtonVisibility()
	for key, name in pairs(Save.names) do
		if key:match("^%d+$") then
			registerEmote(tonumber(key), name)
		end
	end

	-- 2) cached catalog from last time (instant full list)
	local cached, cachedAt = Storage.loadCatalog()
	if cached then
		for _, pair in ipairs(cached) do
			if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "string" then
				registerEmote(pair[1], pair[2])
			end
		end
	end

	quickSwitch.set(Save.settings.quick)
	quickRoot.Visible = Save.settings.quick
	fullRefresh(false)
	updateFilterIcons()

	-- tell the user whether saving works in this environment
	local favCount = 0
	for _ in pairs(Save.favorites) do
		favCount = favCount + 1
	end
	if Storage.mode == "files" then
		toast(string.format("Saving ON  |  %d favorite%s loaded", favCount, favCount == 1 and "" or "s"))
	elseif Storage.mode == "server" then
		toast(string.format("Saving ON (server)  |  %d favorite%s loaded", favCount, favCount == 1 and "" or "s"))
	else
		toast("Saving is OFF here: no file access in this executor")
	end
	queueReload()

	-- 3) live catalog. Skipped completely while the saved copy is fresh, so re-running stays instant.
	local isFresh = cached ~= nil and #cached > 50 and cachedAt ~= nil and (os.time() - cachedAt) < 12 * 3600
	if isFresh then
		return
	end
	task.wait(3)
	if not Inst.alive then
		return
	end
	loadingCatalog = true
	updateFooter()

	local fresh = {}
	local ok = loadViaEditorService(fresh)
	if not ok and Inst.alive then
		ok = loadViaHttp(fresh)
	end
	if not Inst.alive then
		return
	end

	if #fresh > 50 then
		Storage.saveCatalog(fresh)
	end
	loadingCatalog = false
	softRefresh()
	updateFilterIcons()
	updateFooter()
	if not ok then
		toast("Couldn't load the emote catalog. Paste an emote ID into search to use any emote.")
	end
end)

]==]

-- keep a copy of the script in the workspace, then run it
pcall(function()
	if type(writefile) ~= "function" then
		return
	end
	if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder(KEY) then
		pcall(makefolder, KEY)
	end
	local inFolder = type(isfolder) == "function" and isfolder(KEY)
	writefile(inFolder and (KEY .. "/main.lua") or (KEY .. "_main.lua"), SRC)
end)

-- a manual run (this file) shows the intro and always brings the emote button back
pcall(function()
	local g = (type(getgenv) == "function" and getgenv()) or _G
	g.__EmoteManualRun = true
end)

local fn, err = loadstring(SRC)
if fn then
	fn()
else
	warn("[" .. KEY .. "] could not start: " .. tostring(err))
end
