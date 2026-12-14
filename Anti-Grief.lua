--[[
    AUTO FIX

    Watches workspace.Bricks. When a player deletes blocks that belong to someone else,
    the script remembers each deleted block (position, size, colour, material, shape)
    and counts them per griefer + owner.

    After GRIEF_THRESHOLD blocks it teleports you to the owner and asks in chat:
        "I have detected <griefer> has been deleting your blocks. Should I fix it? Y/N"
    Owner says Y / Yes -> every remembered block is rebuilt at its exact coordinate
                          (any range) with the Build, Paint and Shape (resize) tools.
    Owner says N / No  -> the griefer is left alone for that owner.

    Tap the small "AF" bubble to open / close the menu (drag the bubble to move it):
        Auto Fix      master ON / OFF
        Notify grief  ON / OFF  ->  "<griefer> is griefing <owner>'s blocks - N counted"
        Whitelist     opens a player list, tap a name to (un)whitelist that player
        Console       live log of what the script sees and decides.
                      Buttons: Test (same as /test), Raw (log every removed block), Copy, Clear

    Secret chat command:  /test
        Self-test mode. Your own deleted blocks are treated as grief by "another you":
        it counts them, asks YOU Y/N, then rebuilds. To test the infinite range, walk far
        away before answering Y. Type /test again to turn it off.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local spawnFn = (task and task.spawn) or spawn
local waitFn = (task and task.wait) or wait

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    waitFn()
    LocalPlayer = Players.LocalPlayer
end

-- re-running the script replaces the old copy
local env = (getgenv and getgenv()) or _G
if env.AutoFixCleanup then
    pcall(env.AutoFixCleanup)
end

------------------------------------------------------------------------
-- SETTINGS
------------------------------------------------------------------------
local CONFIG = {
    GRIEF_THRESHOLD = 10,      -- deleted blocks (per griefer + owner) before asking the owner
    TEST_THRESHOLD = 10,       -- same, but while /test mode is on (lower it to test faster)
    ASK_TIMEOUT = 60,          -- seconds to wait for the owner's Y/N
    ATTRIBUTION_WINDOW = 2,    -- seconds a "Delete" tool counts as being used by a player
    TELEPORT_OFFSET = CFrame.new(0, 0, 5),
    EVENT_DELAY = 0.06,        -- delay between fired events
    REPLICATE_WAIT = 1,        -- wait after building so the server blocks show up
    PASS_WAIT = 0.6,
    MAX_FIX_PASSES = 12,
    MAX_BUILD_TRIES = 3,
    MAX_PAINT_TRIES = 4,
    MAX_SHAPE_TRIES = 12,
    MATCH_RADIUS = 2.5,        -- how close a brick must be to count as "the" rebuilt block
    NOTIFY_INTERVAL = 5,       -- min seconds between grief notifications per player
    NEAR_RANGE = 30,           -- only build attempts farther than this count when ranking build methods
    MAX_BUILD_ROUNDS = 12,     -- build + verify rounds per pass (chains of touching blocks need several)
    RISKY_PROBES = 2,          -- how often an unproven "hit next to you" method may be tried
    TELEPORT_TO_OWNER = true,  -- teleport next to the owner before asking Y/N (never used for rebuilding)
}

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
local alive = true
local connections = {}
local state = { enabled = true, notify = true, repairing = false, test = false, raw = true }

local whitelist = {}           -- [userId] = true
local deleteSeen = {}          -- [Player] = last time a Delete tool was seen on them
local pairsMap = {}            -- ["griefer:owner"] = pair
local askQueue = {}
local fixQueue = {}
local currentAsk = nil
local proxyOwners = setmetatable({}, { __mode = "k" }) -- rebuilt part -> original owner name

local function track(conn)
    table.insert(connections, conn)
    return conn
end

local function currentThreshold()
    if state.test then
        return CONFIG.TEST_THRESHOLD
    end
    return CONFIG.GRIEF_THRESHOLD
end

local function resetTracking()
    for _, pair in pairs(pairsMap) do
        pair.status = "dead"
    end
    pairsMap = {}
    askQueue = {}
    fixQueue = {}
    currentAsk = nil
end

------------------------------------------------------------------------
-- CONSOLE LOG (shown in the Console panel)
------------------------------------------------------------------------
local LOGC = {
    info = Color3.fromRGB(205, 205, 205),
    dim = Color3.fromRGB(125, 125, 125),
    count = Color3.fromRGB(255, 165, 0),
    ask = Color3.fromRGB(255, 255, 0),
    good = Color3.fromRGB(80, 255, 120),
    bad = Color3.fromRGB(255, 90, 90),
}

local MAX_LOG = 300
local logEntries = {}
local logCounter = 0
local logHook = nil -- set by the console panel

local function log(text, color)
    local last = logEntries[#logEntries]
    if last and last.text == text then
        last.count = last.count + 1
        last.time = os.date("%H:%M:%S")
        if logHook then logHook(last, true) end
        return
    end
    logCounter = logCounter + 1
    local entry = {
        id = logCounter,
        text = text,
        color = color or LOGC.info,
        count = 1,
        time = os.date("%H:%M:%S"),
    }
    table.insert(logEntries, entry)
    if #logEntries > MAX_LOG then
        local old = table.remove(logEntries, 1)
        if old.label then
            pcall(function() old.label:Destroy() end)
        end
    end
    if logHook then logHook(entry, false) end
end

local function clearLog()
    for _, e in ipairs(logEntries) do
        if e.label then
            pcall(function() e.label:Destroy() end)
        end
    end
    logEntries = {}
end

local function fmtPos(v)
    return math.floor(v.X + 0.5) .. ", " .. math.floor(v.Y + 0.5) .. ", " .. math.floor(v.Z + 0.5)
end

------------------------------------------------------------------------
-- GUI SHELL (toast first so alerts can use it)
------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "AutoFixGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function addCorner(obj, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = obj
end

local toastLabel = Instance.new("TextLabel")
toastLabel.Size = UDim2.new(0, 340, 0, 40)
toastLabel.Position = UDim2.new(0.5, -170, 0, 56)
toastLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
toastLabel.BackgroundTransparency = 0.25
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextSize = 12
toastLabel.TextWrapped = true
toastLabel.TextColor3 = Color3.new(1, 1, 1)
toastLabel.Visible = false
toastLabel.Parent = gui
addCorner(toastLabel, 8)

local toastToken = 0
local function toast(text, color3)
    toastToken = toastToken + 1
    local mine = toastToken
    toastLabel.Text = text
    toastLabel.TextColor3 = color3 or Color3.new(1, 1, 1)
    toastLabel.Visible = true
    spawnFn(function()
        waitFn(4)
        if toastToken == mine then
            toastLabel.Visible = false
        end
    end)
end

------------------------------------------------------------------------
-- CHAT HELPERS
------------------------------------------------------------------------
-- local-only system message (only you see it)
local function sendAlert(message, hexColor, color3)
    spawnFn(function()
        local done = false
        pcall(function()
            if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
                local channels = TextChatService:FindFirstChild("TextChannels")
                local channel = channels and (channels:FindFirstChild("RBXSystem") or channels:FindFirstChild("RBXGeneral"))
                if channel then
                    channel:DisplaySystemMessage("<font color='" .. hexColor .. "'>" .. message .. "</font>")
                    done = true
                end
            end
        end)
        if not done then
            for _ = 1, 10 do
                local ok = pcall(function()
                    game:GetService("StarterGui"):SetCore("ChatMakeSystemMessage", {
                        Text = message,
                        Color = color3 or Color3.fromRGB(255, 255, 255),
                        Font = Enum.Font.SourceSansBold,
                        TextSize = 18,
                    })
                end)
                if ok then break end
                waitFn(0.5)
            end
        end
    end)
end

-- alert in chat + on-screen toast
local function notify(message, hexColor, color3)
    log(message, color3)
    sendAlert(message, hexColor or "#FFFFFF", color3 or Color3.new(1, 1, 1))
    toast(message, color3)
end

-- real chat message that everyone (including the owner) sees.
-- returns the method that worked ("TextChatService" / "legacy chat") or nil
local function sendChat(message)
    local method = nil
    pcall(function()
        if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            local channels = TextChatService:FindFirstChild("TextChannels")
            local channel = channels and channels:FindFirstChild("RBXGeneral")
            if channel then
                channel:SendAsync(message)
                method = "TextChatService"
            end
        end
    end)
    if not method then
        pcall(function()
            local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
            local say = events and events:FindFirstChild("SayMessageRequest")
            if say then
                say:FireServer(message, "All")
                method = "legacy chat"
            end
        end)
    end
    return method
end

------------------------------------------------------------------------
-- BUILD / PAINT / SHAPE HELPERS (same call formats as the original build script)
------------------------------------------------------------------------
local materialMap = {
    SmoothPlastic = "smooth", Plastic = "plastic", Wood = "wood", WoodPlanks = "planks",
    Brick = "bricks", Glass = "glass", Slate = "stone", Cobblestone = "pebble",
    Marble = "marble", Ice = "ice", Grass = "grass", Sand = "sand", Snow = "snow",
    Granite = "granite", DiamondPlate = "steel", CorrodedMetal = "metal", Metal = "metal",
    Asphalt = "asphalt", Concrete = "concrete", Pavement = "pavement", Neon = "neon",
}

local function getMaterialStr(mat)
    local name = (typeof(mat) == "EnumItem") and mat.Name or tostring(mat)
    return materialMap[name] or "plastic"
end

local function findTool(...)
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    for _, name in ipairs({ ... }) do
        local tool = (backpack and backpack:FindFirstChild(name)) or (char and char:FindFirstChild(name))
        if tool and tool:IsA("Tool") then
            return tool
        end
    end
    return nil
end

local function toolEvent(tool)
    local scriptObj = tool and tool:FindFirstChild("Script")
    if scriptObj then
        return scriptObj:FindFirstChild("Event")
    end
    return nil
end

local function spoofEquip(tool)
    if not tool then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local current = char:FindFirstChildOfClass("Tool")
    if current == tool then return end
    hum:EquipTool(tool)
    waitFn(0.05)
    hum:UnequipTools()
    waitFn(0.05)
    if current then
        hum:EquipTool(current)
    end
end

local overlap = OverlapParams.new()
local function findBrickAt(pos)
    local bricks = workspace:FindFirstChild("Bricks")
    if not bricks then return nil end
    overlap.FilterType = Enum.RaycastFilterType.Include
    overlap.FilterDescendantsInstances = { bricks }
    local best, bestDist
    for _, p in ipairs(workspace:GetPartBoundsInRadius(pos, 1, overlap)) do
        if p:IsA("BasePart") then
            local d = (p.Position - pos).Magnitude
            if not bestDist or d < bestDist then
                best, bestDist = p, d
            end
        end
    end
    return best, bestDist
end

local function colorsDiffer(a, b)
    return math.abs(a.R - b.R) > 0.01 or math.abs(a.G - b.G) > 0.01 or math.abs(a.B - b.B) > 0.01
end

------------------------------------------------------------------------
-- BRICK INFO
------------------------------------------------------------------------
local function isValidBrick(p)
    if not p:IsA("BasePart") then return false end
    if string.find(string.lower(p.Name), "sign") then return false end
    if p:FindFirstChildOfClass("SurfaceGui") then return false end
    return true
end

local OWNER_VALUE_NAMES = { creator = true, owner = true, player = true, builder = true }
local OWNER_ATTRIBUTES = { "Owner", "Creator", "Player", "OwnerName", "OwnerId", "Builder" }

local function valueToPlayerName(v)
    if typeof(v) == "Instance" then
        return v.Name
    elseif type(v) == "number" then
        local plr = Players:GetPlayerByUserId(v)
        return plr and plr.Name or nil
    elseif type(v) == "string" and v ~= "" then
        local n = tonumber(v)
        if n then
            local plr = Players:GetPlayerByUserId(n)
            if plr then return plr.Name end
        end
        return v
    end
    return nil
end

local OWNER_TAG_NAMES = { "Creator", "creator", "Owner", "owner", "Player", "player", "Builder", "builder" }

local function findPlayerByName(name)
    if name == nil then return nil end
    local wanted = string.lower(tostring(name))
    for _, plr in ipairs(Players:GetPlayers()) do
        if string.lower(plr.Name) == wanted or string.lower(plr.DisplayName) == wanted or tostring(plr.UserId) == wanted then
            return plr
        end
    end
    return nil
end

-- owner tag stored directly on one object (a value inside it, or an attribute)
local function ownerFromNode(node)
    for _, tagName in ipairs(OWNER_TAG_NAMES) do
        local child = node:FindFirstChild(tagName)
        if child and (child:IsA("StringValue") or child:IsA("ObjectValue") or child:IsA("IntValue") or child:IsA("NumberValue")) then
            local name = valueToPlayerName(child.Value)
            if name then return name end
        end
    end
    for _, attr in ipairs(OWNER_ATTRIBUTES) do
        local name = valueToPlayerName(node:GetAttribute(attr))
        if name then return name end
    end
    return nil
end

-- who owns this brick? owner tag on the brick or any folder above it -> folder named after a
-- player -> brick named after a player -> (last resort) the top folder under Bricks
local function getOwnerName(part)
    local bricks = workspace:FindFirstChild("Bricks")
    local node = part
    local topContainer = nil
    while node and node ~= bricks and node ~= workspace do
        local tagged = ownerFromNode(node)
        if tagged then return tagged end
        if node ~= part and not node:IsA("BasePart") then
            if findPlayerByName(node.Name) then return node.Name end
            if node.Parent == bricks then topContainer = node.Name end
        end
        node = node.Parent
    end
    if findPlayerByName(part.Name) then return part.Name end
    return topContainer
end

-- short description of a brick for the console (path + what is inside it)
local function describePart(part)
    local kids = {}
    for i, child in ipairs(part:GetChildren()) do
        if i > 6 then
            table.insert(kids, "...")
            break
        end
        table.insert(kids, child.ClassName .. ":" .. child.Name)
    end
    local inside = (#kids > 0) and table.concat(kids, ", ") or "no children"
    return part:GetFullName() .. " [" .. inside .. "]"
end

local function snapshotBrick(part, ownerName)
    return {
        pos = part.Position,
        size = part.Size,
        color = part.Color,
        mat = part.Material,
        shape = part:IsA("Part") and part.Shape or nil,
        owner = ownerName,
        built = false,
        done = false,
        buildTries = 0,
        paintTries = 0,
        shapeTries = 0,
        tried = {},
        giveUp = false,
    }
end

------------------------------------------------------------------------
-- AUTO FIX (rebuild with Build + Paint + Shape)
------------------------------------------------------------------------
local function myRoot()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

-- sorts records into: missing / needs paint / needs resize. Marks finished ones as done.
local function scanRecords(records)
    local missing, needPaint, needShape = {}, {}, {}
    for _, rec in ipairs(records) do
        if not rec.done then
            local part, dist = findBrickAt(rec.pos)
            if not part or dist > CONFIG.MATCH_RADIUS then
                table.insert(missing, rec)
            elseif not rec.built then
                rec.done = true -- something is already there (owner rebuilt it), leave it alone
            else
                proxyOwners[part] = rec.owner
                local paintOff = colorsDiffer(part.Color, rec.color) or part.Material ~= rec.mat
                local sizeOff = (part.Size - rec.size).Magnitude > 0.05
                local shapeOff = rec.shape ~= nil and part:IsA("Part") and part.Shape ~= rec.shape
                if paintOff then
                    table.insert(needPaint, { rec = rec, part = part })
                end
                if sizeOff or shapeOff then
                    table.insert(needShape, { rec = rec, part = part })
                end
                if not paintOff and not sizeOff and not shapeOff then
                    rec.done = true
                end
            end
        end
    end
    return missing, needPaint, needShape
end

-- Build needs something to attach to. Look for a brick touching the missing cell.
-- (direction from the cell to the neighbour, and the neighbour's face that points at the cell)
local NEIGHBOR_DIRS = {
    { dir = Vector3.new(0, -1, 0), face = Enum.NormalId.Top },
    { dir = Vector3.new(1, 0, 0), face = Enum.NormalId.Left },
    { dir = Vector3.new(-1, 0, 0), face = Enum.NormalId.Right },
    { dir = Vector3.new(0, 0, 1), face = Enum.NormalId.Front },
    { dir = Vector3.new(0, 0, -1), face = Enum.NormalId.Back },
    { dir = Vector3.new(0, 1, 0), face = Enum.NormalId.Bottom },
}

local function findNeighbor(pos)
    local bricks = workspace:FindFirstChild("Bricks")
    if not bricks then return nil end
    overlap.FilterType = Enum.RaycastFilterType.Include
    overlap.FilterDescendantsInstances = { bricks }
    for _, info in ipairs(NEIGHBOR_DIRS) do
        local probe = pos + info.dir * 2.6
        for _, p in ipairs(workspace:GetPartBoundsInRadius(probe, 0.3, overlap)) do
            if p:IsA("BasePart") then
                return { part = p, normal = info.face, face = pos + info.dir * 2 }
            end
        end
    end
    return nil
end

-- Every way of asking the server to place a block that never moves your character.
-- They are tried in order (best-ranked first) and a method only counts as working when the
-- block really shows up at the right place. c = { part, normal, face, target, root }
local BUILD_METHODS = {
    {
        name = "touching brick, cell hit + your position",
        needsNeighbor = true,
        args = function(c) return c.part, c.normal, c.target, "normal", c.root.Position end,
    },
    {
        name = "touching brick, hit on the shared face",
        needsNeighbor = true,
        args = function(c) return c.part, c.normal, c.face, "normal" end,
    },
    {
        name = "touching brick, cell hit + cell position",
        needsNeighbor = true,
        args = function(c) return c.part, c.normal, c.target, "normal", c.target end,
    },
    {
        -- if the server places blocks from the hit position this puts a stray block next to you,
        -- so it is only probed a couple of times until it proves it works
        name = "touching brick, hit spoofed next to you",
        needsNeighbor = true,
        risky = true,
        args = function(c) return c.part, c.normal, c.root.Position, "normal" end,
    },
    {
        name = "ground, hit on the ground surface",
        needsNeighbor = false,
        args = function(c)
            return workspace.Terrain, Enum.NormalId.Top, Vector3.new(c.target.X, c.target.Y - 2, c.target.Z), "normal"
        end,
    },
    {
        name = "ground, cell hit + your position",
        needsNeighbor = false,
        args = function(c) return workspace.Terrain, Enum.NormalId.Top, c.target, "normal", c.root.Position end,
    },
    {
        name = "ground, cell hit + cell position",
        needsNeighbor = false,
        args = function(c) return workspace.Terrain, Enum.NormalId.Top, c.target, "normal", c.target end,
    },
}

local rangeStats = {} -- [method name] = results so far (kept until the script is re-run)
local riskyUsed = {}  -- [method name] = how often an unproven risky method was tried

local function methodStat(name)
    local st = rangeStats[name]
    if not st then
        st = { ok = 0, fail = 0, farOk = 0, farFail = 0, maxOk = 0, minFail = math.huge }
        rangeStats[name] = st
    end
    return st
end

local function recordBuildResult(name, dist, ok)
    local st = methodStat(name)
    if ok then
        st.ok = st.ok + 1
        st.maxOk = math.max(st.maxOk, dist)
        if dist > CONFIG.NEAR_RANGE then st.farOk = st.farOk + 1 end
    else
        st.fail = st.fail + 1
        st.minFail = math.min(st.minFail, dist)
        if dist > CONFIG.NEAR_RANGE then st.farFail = st.farFail + 1 end
    end
end

-- next method this block has not tried yet; methods that worked far away rank first
local function nextBuildMethod(rec, hasNeighbor)
    local candidates = {}
    for i, m in ipairs(BUILD_METHODS) do
        if m.needsNeighbor == hasNeighbor and not rec.tried[m.name] then
            local st = methodStat(m.name)
            local allowed = true
            local score = st.farOk * 2 - st.farFail
            if m.risky and st.ok == 0 then
                score = score - 100
                if (riskyUsed[m.name] or 0) >= CONFIG.RISKY_PROBES then
                    allowed = false
                end
            end
            if allowed then
                table.insert(candidates, { m = m, score = score, idx = i })
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.idx < b.idx
    end)
    if candidates[1] then
        return candidates[1].m
    end
    return nil
end

-- rebuilds the missing blocks in rounds: blocks touching something first, then the ones that
-- touch the blocks just rebuilt. Each block walks through the build methods until one works.
local function buildMissing(records, buildTool, buildEvent)
    for round = 1, CONFIG.MAX_BUILD_ROUNDS do
        if not state.enabled or not alive then return end
        local root = myRoot()
        if not root then return end

        local missing = scanRecords(records)
        local touching, loose = {}, {}
        for _, rec in ipairs(missing) do
            if not rec.giveUp then
                local ctx = findNeighbor(rec.pos)
                if ctx then
                    table.insert(touching, { rec = rec, ctx = ctx })
                else
                    table.insert(loose, { rec = rec, ctx = nil })
                end
            end
        end
        local batch = (#touching > 0) and touching or loose
        if #batch == 0 then return end

        spoofEquip(buildTool)
        local fired = {}
        for _, item in ipairs(batch) do
            local rec = item.rec
            local method = nextBuildMethod(rec, item.ctx ~= nil)
            local dist = (rec.pos - root.Position).Magnitude
            if not method then
                rec.giveUp = true
                log("giving up on the block at (" .. fmtPos(rec.pos) .. "), " .. math.floor(dist + 0.5)
                    .. " studs away: every build method was rejected", LOGC.bad)
            else
                rec.tried[method.name] = true
                rec.built = true
                rec.buildTries = rec.buildTries + 1
                if method.risky and methodStat(method.name).ok == 0 then
                    riskyUsed[method.name] = (riskyUsed[method.name] or 0) + 1
                end
                local c = item.ctx or {}
                c.target = rec.pos
                c.root = root
                pcall(function()
                    buildEvent:FireServer(method.args(c))
                end)
                table.insert(fired, { rec = rec, method = method, dist = dist })
                waitFn(CONFIG.EVENT_DELAY)
            end
        end

        if #fired > 0 then
            waitFn(CONFIG.REPLICATE_WAIT)
            local usage, order, okCount = {}, {}, 0
            for _, f in ipairs(fired) do
                local part, d = findBrickAt(f.rec.pos)
                local ok = part ~= nil and d <= CONFIG.MATCH_RADIUS
                recordBuildResult(f.method.name, f.dist, ok)
                local u = usage[f.method.name]
                if not u then
                    u = { ok = 0, total = 0 }
                    usage[f.method.name] = u
                    table.insert(order, f.method.name)
                end
                u.total = u.total + 1
                if ok then
                    u.ok = u.ok + 1
                    okCount = okCount + 1
                end
            end
            local bits = {}
            for _, name in ipairs(order) do
                table.insert(bits, name .. " " .. usage[name].ok .. "/" .. usage[name].total)
            end
            log("build round " .. round .. ": " .. okCount .. "/" .. #fired .. " appeared (" .. table.concat(bits, "; ") .. ")",
                (okCount == #fired) and LOGC.good or LOGC.info)
        end
    end
end

local function logRangeSummary()
    for name, st in pairs(rangeStats) do
        if st.ok + st.fail > 0 then
            local text = "method '" .. name .. "': " .. st.ok .. " worked (up to " .. math.floor(st.maxOk + 0.5) .. " studs)"
            if st.fail > 0 then
                text = text .. ", " .. st.fail .. " rejected (from " .. math.floor(st.minFail + 0.5) .. " studs)"
            end
            log(text, LOGC.info)
        end
    end
end

local function repairRecords(records)
    local buildTool = findTool("Build")
    local paintTool = findTool("Paint")
    local shapeTool = findTool("Shape", "Resize")
    local buildEvent = toolEvent(buildTool)
    local paintEvent = toolEvent(paintTool)
    local shapeEvent = toolEvent(shapeTool)

    if not buildEvent then
        notify("Auto Fix: couldn't find your Build tool, nothing was rebuilt.", "#FF0000", Color3.fromRGB(255, 0, 0))
        return 0, #records
    end
    log("repair: " .. #records .. " block(s), no teleporting. tools: build=ok paint=" .. (paintEvent and "ok" or "MISSING")
        .. " resize=" .. (shapeEvent and "ok" or "MISSING"), LOGC.info)

    for pass = 1, CONFIG.MAX_FIX_PASSES do
        if not state.enabled or not alive then break end
        local root = myRoot()
        if not root then
            waitFn(0.5)
        else
            local missing, needPaint, needShape = scanRecords(records)
            local actionable = 0
            for _, rec in ipairs(missing) do
                if not rec.giveUp then actionable = actionable + 1 end
            end
            if actionable == 0 and #needPaint == 0 and #needShape == 0 then break end
            log("pass " .. pass .. ": " .. #missing .. " missing, " .. #needPaint .. " need paint, " .. #needShape .. " need resize", LOGC.info)

            -- 1) build what is gone
            if actionable > 0 then
                local far = 0
                for _, rec in ipairs(missing) do
                    far = math.max(far, (rec.pos - root.Position).Magnitude)
                end
                log("building " .. actionable .. " block(s) from where you stand, the farthest is "
                    .. math.floor(far + 0.5) .. " studs away", LOGC.info)
                buildMissing(records, buildTool, buildEvent)
                missing, needPaint, needShape = scanRecords(records)
                log("after building: " .. #missing .. " still missing", (#missing > 0) and LOGC.bad or LOGC.good)
            end

            -- 2) paint (colour + material). The hit position alternates between "you" and "the block".
            if #needPaint > 0 and paintEvent then
                spoofEquip(paintTool)
                for _, item in ipairs(needPaint) do
                    local rec = item.rec
                    if rec.paintTries < CONFIG.MAX_PAINT_TRIES then
                        rec.paintTries = rec.paintTries + 1
                        local hit = (rec.paintTries % 2 == 1) and root.Position or item.part.Position
                        pcall(function()
                            paintEvent:FireServer(item.part, Enum.NormalId.Top, hit, "both 🤝", rec.color, getMaterialStr(rec.mat), "")
                        end)
                        waitFn(CONFIG.EVENT_DELAY)
                    end
                end
            end

            -- 3) resize / reshape (same alternating hit position)
            if #needShape > 0 and shapeEvent then
                spoofEquip(shapeTool)
                for _, item in ipairs(needShape) do
                    local rec, part = item.rec, item.part
                    if rec.shapeTries < CONFIG.MAX_SHAPE_TRIES then
                        rec.shapeTries = rec.shapeTries + 1
                        local hit = (rec.shapeTries % 2 == 1) and root.Position or part.Position
                        pcall(function()
                            local diff = rec.size - part.Size
                            local fired = false
                            if math.abs(diff.X) > 0.05 then
                                shapeEvent:FireServer(part, Enum.NormalId.Right, hit, diff.X > 0 and "increase" or "decrease")
                                fired = true
                                waitFn(CONFIG.EVENT_DELAY)
                            end
                            if math.abs(diff.Y) > 0.05 then
                                shapeEvent:FireServer(part, Enum.NormalId.Top, hit, diff.Y > 0 and "increase" or "decrease")
                                fired = true
                                waitFn(CONFIG.EVENT_DELAY)
                            end
                            if math.abs(diff.Z) > 0.05 then
                                shapeEvent:FireServer(part, Enum.NormalId.Front, hit, diff.Z > 0 and "increase" or "decrease")
                                fired = true
                                waitFn(CONFIG.EVENT_DELAY)
                            end
                            if not fired then
                                shapeEvent:FireServer(part, Enum.NormalId.Top, hit, "increase")
                            end
                        end)
                    end
                end
            end

            waitFn(CONFIG.PASS_WAIT)
        end
    end

    scanRecords(records) -- final check so rec.done is accurate
    local fixed = 0
    local shownFail = 0
    for _, rec in ipairs(records) do
        if rec.done then
            fixed = fixed + 1
        elseif shownFail < 5 then
            shownFail = shownFail + 1
            log("NOT restored: block at (" .. fmtPos(rec.pos) .. "), tries: build " .. rec.buildTries
                .. ", paint " .. rec.paintTries .. ", resize " .. rec.shapeTries
                .. (rec.giveUp and ", every build method was rejected" or ""), LOGC.bad)
        end
    end
    logRangeSummary()
    return fixed, #records
end

------------------------------------------------------------------------
-- GRIEF TRACKING
------------------------------------------------------------------------
local function getPair(griefer, ownerName)
    local key = tostring(griefer.UserId) .. ":" .. ownerName
    local pair = pairsMap[key]
    if not pair then
        pair = {
            key = key,
            griefer = griefer,
            ownerName = ownerName,
            count = 0,
            blocks = {},
            status = "counting", -- counting | queued | asking | approved | declined | dead
            nextAskAt = currentThreshold(),
            test = state.test,
            dirty = false,
            lastNotify = 0,
        }
        pairsMap[key] = pair
    end
    return pair
end

-- which player just used a Delete tool? nearest one wins; if that is the owner it is not a grief.
-- returns the player (or nil) and a short explanation for the console
local function findDeleter(pos, owner)
    local now = tick()
    local best, bestDist, bestAge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local seen = deleteSeen[plr]
            if seen and now - seen <= CONFIG.ATTRIBUTION_WINDOW then
                local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                local dist = root and (root.Position - pos).Magnitude or math.huge
                if not best or dist < bestDist then
                    best, bestDist, bestAge = plr, dist, now - seen
                end
            end
        end
    end
    if not best then
        return nil, "nobody had a Delete tool out in the last " .. CONFIG.ATTRIBUTION_WINDOW .. "s, so I can't tell who deleted it"
    end
    if best == owner then
        return nil, owner.Name .. " is the closest Delete user, so it's their own block"
    end
    local distText = (bestDist == math.huge) and "?" or tostring(math.floor(bestDist + 0.5))
    return best, "Delete tool seen " .. string.format("%.1f", bestAge) .. "s ago, " .. distText .. " studs from the block"
end

local function onBrickRemoving(part)
    if not state.enabled or not alive then return end

    if state.raw and (part:IsA("BasePart") or part:IsA("Model")) then
        log("removed: " .. part.ClassName .. " " .. part:GetFullName(), LOGC.dim)
    end
    if not part:IsA("BasePart") then return end
    if not isValidBrick(part) then
        log("ignored: '" .. part.Name .. "' is a sign / has a SurfaceGui", LOGC.dim)
        return
    end

    -- who owns it?
    local ownerName = proxyOwners[part] or getOwnerName(part)
    local assumed = false
    if not ownerName then
        if state.test then
            ownerName = LocalPlayer.Name -- /test: no owner tag found, assume it is yours
            assumed = true
        else
            log("ignored: can't tell who owns it -> " .. describePart(part), LOGC.dim)
            return
        end
    end

    local owner = findPlayerByName(ownerName)
    if not owner then
        log("ignored: owner '" .. ownerName .. "' isn't a player in this server (left / not a player name) -> " .. part:GetFullName(), LOGC.dim)
        return
    end
    ownerName = owner.Name

    -- /test mode: your own deleted blocks count as grief done by "another you"
    local selfTest = state.test and owner == LocalPlayer
    if owner == LocalPlayer and not selfTest then
        log("ignored: one of your own blocks was removed (type /test to count these)", LOGC.dim)
        return
    end

    -- who deleted it?
    local griefer, why
    if selfTest then
        griefer = LocalPlayer
        why = assumed and "/test mode, no owner tag found so I assumed it's yours" or "/test mode, counting you as the griefer"
    else
        griefer, why = findDeleter(part.Position, owner)
    end
    if not griefer then
        log("ignored: " .. why, LOGC.dim)
        return
    end
    if whitelist[griefer.UserId] then
        log("ignored: " .. griefer.Name .. " is whitelisted", LOGC.dim)
        return
    end

    local pair = getPair(griefer, ownerName)
    if pair.status == "declined" or pair.status == "dead" then
        log("ignored: not tracking " .. griefer.Name .. " -> " .. ownerName .. " (owner said NO, or tracking was reset)", LOGC.dim)
        return
    end

    -- count it and remember it
    local rec = snapshotBrick(part, ownerName)
    pair.count = pair.count + 1
    pair.dirty = true

    local note
    if pair.status == "approved" then
        table.insert(fixQueue, rec)
        note = ownerName .. " said YES earlier, rebuilding right away"
    else
        table.insert(pair.blocks, rec)
        if pair.status == "counting" and pair.count >= pair.nextAskAt then
            pair.status = "queued"
            table.insert(askQueue, pair)
            note = "limit reached, going to ask " .. ownerName
        elseif pair.status == "counting" then
            note = pair.count .. "/" .. pair.nextAskAt .. " before I ask " .. ownerName
        else
            note = "waiting for " .. ownerName .. " to answer"
        end
    end
    log("COUNTED " .. pair.count .. ": " .. griefer.Name .. " deleted " .. ownerName .. "'s block at (" .. fmtPos(rec.pos)
        .. ") - " .. why .. " [" .. note .. "]", LOGC.count)
end

------------------------------------------------------------------------
-- ASKING THE OWNER
------------------------------------------------------------------------
local ANSWERS = { y = true, yes = true, n = false, no = false }

local function approvePair(pair)
    pair.status = "approved"
    for _, rec in ipairs(pair.blocks) do
        table.insert(fixQueue, rec)
    end
    pair.blocks = {}
    notify(pair.ownerName .. " said YES. Rebuilding " .. pair.griefer.Name .. "'s deleted blocks...", "#00FF00", Color3.fromRGB(0, 255, 0))
end

local function declinePair(pair)
    pair.status = "declined"
    pair.blocks = {}
    notify(pair.ownerName .. " said NO. Letting " .. pair.griefer.Name .. " be.", "#FFA500", Color3.fromRGB(255, 165, 0))
end

local function onPlayerChat(plr, text)
    local pair = currentAsk
    if not pair or pair.status ~= "asking" then
        if plr == LocalPlayer then
            local k = string.gsub(string.lower(tostring(text)), "[^%a]", "")
            if ANSWERS[k] ~= nil then
                log('you typed "' .. tostring(text) .. '" but no question is waiting for an answer', LOGC.dim)
            end
        end
        return
    end
    if plr.Name ~= pair.ownerName then return end
    local key = string.gsub(string.lower(tostring(text)), "[^%a]", "")
    local answer = ANSWERS[key]
    if answer == nil then
        log(plr.Name .. ' said "' .. tostring(text) .. '" (not Y/N, still waiting)', LOGC.dim)
        return
    end
    log(plr.Name .. ' answered "' .. tostring(text) .. '" = ' .. (answer and "YES" or "NO"), LOGC.ask)
    if answer then
        approvePair(pair)
    else
        declinePair(pair)
    end
end

local function teleportToPlayer(plr)
    local deadline = tick() + 5
    while tick() < deadline do
        local mine = myRoot()
        local theirs = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if mine and theirs then
            mine.CFrame = theirs.CFrame * CONFIG.TELEPORT_OFFSET
            mine.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            return true
        end
        waitFn(0.25)
    end
    return false
end

local function resetAsk(pair)
    pair.status = "counting"
    pair.nextAskAt = pair.count + currentThreshold()
end

local function askOwner(pair)
    local owner = Players:FindFirstChild(pair.ownerName)
    if not owner or not owner:IsA("Player") then
        pair.status = "dead"
        pair.blocks = {}
        return
    end

    local goToOwner = owner ~= LocalPlayer and CONFIG.TELEPORT_TO_OWNER
    if goToOwner and not teleportToPlayer(owner) then
        resetAsk(pair)
        notify("Couldn't reach " .. owner.Name .. ". Will ask again later.", "#FFA500", Color3.fromRGB(255, 165, 0))
        return
    end
    if goToOwner then
        log("teleported next to " .. owner.Name, LOGC.info)
    end
    waitFn(0.5)
    if not state.enabled or pair.status ~= "queued" then return end

    pair.status = "asking"
    pair.askedAt = tick()
    currentAsk = pair
    local question = "I have detected " .. pair.griefer.Name .. " has been deleting your blocks. Should I fix it? Y/N"
    -- always a real message in Roblox chat, sent as you (also in /test mode)
    local text = (owner ~= LocalPlayer) and ("@" .. owner.Name .. " " .. question) or question
    local method = sendChat(text)
    if method then
        log("sent in Roblox chat (" .. method .. "): " .. text, LOGC.ask)
        toast("Asked in chat: " .. question, Color3.fromRGB(255, 255, 0))
    else
        notify("Couldn't send to Roblox chat (no chat channel), so only you see this: " .. question, "#FF0000", Color3.fromRGB(255, 0, 0))
    end

    while pair.status == "asking" and state.enabled and alive and tick() - pair.askedAt < CONFIG.ASK_TIMEOUT do
        waitFn(0.25)
    end

    if pair.status == "asking" then
        resetAsk(pair)
        notify(owner.Name .. " didn't answer. Blocks are still remembered; I'll ask again after " .. currentThreshold() .. " more.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    if currentAsk == pair then
        currentAsk = nil
    end
end

------------------------------------------------------------------------
-- WHITELIST
------------------------------------------------------------------------
local function setWhitelisted(plr, on)
    whitelist[plr.UserId] = on or nil
    if on then
        for key, pair in pairs(pairsMap) do
            if pair.griefer == plr then
                pair.status = "declined"
                pair.blocks = {}
                pairsMap[key] = nil
            end
        end
        notify(plr.Name .. " is whitelisted.", "#00FFFF", Color3.fromRGB(0, 255, 255))
    else
        notify(plr.Name .. " removed from the whitelist.", "#FFFFFF", Color3.new(1, 1, 1))
    end
end

------------------------------------------------------------------------
-- PLAYER HOOKS (Delete-tool tracking + chat replies)
------------------------------------------------------------------------
local refreshPlayerList -- set when the GUI is built

local onStateChanged = nil -- set when the GUI is built

-- secret command: /test (the Test button in the console does the same)
local lastTestToggle = 0
local function toggleTest(force)
    local now = tick()
    if not force and now - lastTestToggle < 2 then return end -- chat can report one message twice
    lastTestToggle = now
    state.test = not state.test
    resetTracking()
    if onStateChanged then onStateChanged() end
    if state.test then
        local extra = state.enabled and "" or " (Auto Fix is OFF, turn it on!)"
        notify("[TEST] ON. Delete " .. CONFIG.TEST_THRESHOLD .. " of your own blocks, then answer Y/N in chat." .. extra, "#FFFF00", Color3.fromRGB(255, 255, 0))
    else
        notify("[TEST] OFF.", "#FFFFFF", Color3.new(1, 1, 1))
    end
end

local function handleCommand(text)
    local trimmed = string.gsub(tostring(text), "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    if string.lower(trimmed) == "/test" then
        log("command received: /test", LOGC.dim)
        toggleTest()
    end
end

local function hookPlayer(plr)
    if plr == LocalPlayer then return end
    track(plr.Chatted:Connect(function(msg)
        onPlayerChat(plr, msg)
    end))

    local function watchChar(char)
        local function check(child, announce)
            if child:IsA("Tool") and child.Name == "Delete" then
                deleteSeen[plr] = tick()
                if announce then
                    log(plr.Name .. " took out a Delete tool", LOGC.dim)
                end
            end
        end
        for _, c in ipairs(char:GetChildren()) do check(c, false) end
        track(char.ChildAdded:Connect(function(c) check(c, true) end))
    end
    if plr.Character then watchChar(plr.Character) end
    track(plr.CharacterAdded:Connect(watchChar))
end

for _, plr in ipairs(Players:GetPlayers()) do
    hookPlayer(plr)
end
-- your own chat: /test command + your Y/N when you are testing on yourself
track(LocalPlayer.Chatted:Connect(function(msg)
    handleCommand(msg)
    onPlayerChat(LocalPlayer, msg)
end))
track(Players.PlayerAdded:Connect(function(plr)
    hookPlayer(plr)
    if refreshPlayerList then refreshPlayerList() end
end))
track(Players.PlayerRemoving:Connect(function(plr)
    deleteSeen[plr] = nil
    if refreshPlayerList then
        waitFn(0.1)
        refreshPlayerList()
    end
end))

-- keeps "who has a Delete tool out" fresh while it is equipped
track(RunService.Heartbeat:Connect(function()
    local now = tick()
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        local tool = char and char:FindFirstChild("Delete")
        if tool and tool:IsA("Tool") then
            deleteSeen[plr] = now
        end
    end
end))

-- /test typed into the new chat bar (slash commands may not reach the other hooks)
pcall(function()
    track(TextChatService.SendingMessage:Connect(function(msg)
        handleCommand(msg.Text)
    end))
end)

-- owner replies when the new TextChatService is in use
pcall(function()
    if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
        track(TextChatService.MessageReceived:Connect(function(msg)
            local src = msg.TextSource
            if src then
                local plr = Players:GetPlayerByUserId(src.UserId)
                if plr then
                    onPlayerChat(plr, msg.Text)
                    if plr == LocalPlayer then
                        handleCommand(msg.Text)
                    end
                end
            end
        end))
    end
end)

------------------------------------------------------------------------
-- WORKERS
------------------------------------------------------------------------
-- asks owners one at a time
spawnFn(function()
    while alive do
        waitFn(0.25)
        if state.enabled and #askQueue > 0 then
            local pair = table.remove(askQueue, 1)
            if pair.status == "queued" then
                local ok, err = pcall(askOwner, pair)
                if not ok then
                    warn("[Auto Fix] ask failed: " .. tostring(err))
                    log("ERROR while asking: " .. tostring(err), LOGC.bad)
                    if pair.status == "queued" or pair.status == "asking" then
                        resetAsk(pair)
                    end
                end
            end
        end
    end
end)

-- rebuilds approved blocks
spawnFn(function()
    while alive do
        waitFn(0.5)
        if state.enabled and not state.repairing and #fixQueue > 0 then
            state.repairing = true
            local batch = fixQueue
            fixQueue = {}
            local ok, fixed, total = pcall(repairRecords, batch)
            if ok then
                local good = fixed == total
                notify("Auto Fix restored " .. tostring(fixed) .. "/" .. tostring(total) .. " blocks.",
                    good and "#00FF00" or "#FFA500",
                    good and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 165, 0))
            else
                warn("[Auto Fix] repair failed: " .. tostring(fixed))
                log("ERROR while rebuilding: " .. tostring(fixed), LOGC.bad)
            end
            state.repairing = false
        end
    end
end)

-- "Notify grief" alerts
spawnFn(function()
    while alive do
        waitFn(1)
        if state.enabled and state.notify then
            local now = tick()
            for _, pair in pairs(pairsMap) do
                if pair.dirty and now - pair.lastNotify >= CONFIG.NOTIFY_INTERVAL
                    and pair.status ~= "declined" and pair.status ~= "dead"
                    and not whitelist[pair.griefer.UserId] then
                    pair.dirty = false
                    pair.lastNotify = now
                    notify((pair.test and "[TEST] " or "") .. "⚠ " .. pair.griefer.Name .. " is griefing " .. pair.ownerName .. "'s blocks — " .. pair.count .. " counted.",
                        "#FFA500", Color3.fromRGB(255, 165, 0))
                end
            end
        end
    end
end)

------------------------------------------------------------------------
-- ONE SMALL MENU: tap the "AF" bubble to open / close it
------------------------------------------------------------------------
local GREEN = Color3.fromRGB(50, 160, 85)
local RED = Color3.fromRGB(185, 65, 65)
local GREY = Color3.fromRGB(70, 70, 70)
local BLUE = Color3.fromRGB(45, 125, 220)

local box = Instance.new("Frame")
box.Name = "AutoFixBox"
box.Size = UDim2.new(0, 36, 0, 36)
box.Position = UDim2.new(0, 12, 0.35, 0)
box.BackgroundTransparency = 1
box.Parent = gui

local bubble = Instance.new("TextButton")
bubble.Size = UDim2.new(0, 36, 0, 36)
bubble.Text = "AF"
bubble.Font = Enum.Font.GothamBold
bubble.TextSize = 13
bubble.TextColor3 = Color3.new(1, 1, 1)
bubble.BackgroundColor3 = GREEN
bubble.Parent = box
addCorner(bubble, 18)

local menu = Instance.new("Frame")
menu.Size = UDim2.new(0, 126, 0, 132)
menu.Position = UDim2.new(0, 0, 0, 42)
menu.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
menu.BackgroundTransparency = 0.15
menu.Visible = false
menu.Parent = box
addCorner(menu, 10)

local function makeButton(text, index)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 28)
    b.Position = UDim2.new(0, 4, 0, 4 + (index - 1) * 32)
    b.BackgroundColor3 = GREY
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.Parent = menu
    addCorner(b, 8)
    return b
end

local mainBtn = makeButton("", 1)
local notifyBtn = makeButton("", 2)
local wlBtn = makeButton("Whitelist", 3)
local consoleBtn = makeButton("Console", 4)

-- side panels (whitelist / console) open to the right of the menu, one at a time
local PANEL_X = 132

local function makePanel(width, height)
    local p = Instance.new("Frame")
    p.Size = UDim2.new(0, width, 0, height)
    p.Position = UDim2.new(0, PANEL_X, 0, 0)
    p.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    p.BackgroundTransparency = 0.1
    p.Visible = false
    p.Parent = box
    addCorner(p, 10)
    return p
end

-- whitelist panel
local wlPanel = makePanel(210, 200)

local wlTitle = Instance.new("TextLabel")
wlTitle.Size = UDim2.new(1, -10, 0, 26)
wlTitle.Position = UDim2.new(0, 5, 0, 2)
wlTitle.BackgroundTransparency = 1
wlTitle.Text = "Whitelist (tap a player)"
wlTitle.Font = Enum.Font.GothamBold
wlTitle.TextSize = 13
wlTitle.TextColor3 = Color3.new(1, 1, 1)
wlTitle.Parent = wlPanel

local wlList = Instance.new("ScrollingFrame")
wlList.Size = UDim2.new(1, -10, 1, -34)
wlList.Position = UDim2.new(0, 5, 0, 30)
wlList.BackgroundTransparency = 1
wlList.BorderSizePixel = 0
wlList.ScrollBarThickness = 4
wlList.CanvasSize = UDim2.new(0, 0, 0, 0)
wlList.AutomaticCanvasSize = Enum.AutomaticSize.Y
wlList.Parent = wlPanel

local wlLayout = Instance.new("UIListLayout")
wlLayout.Padding = UDim.new(0, 4)
wlLayout.SortOrder = Enum.SortOrder.LayoutOrder
wlLayout.Parent = wlList

-- console panel
local consolePanel = makePanel(290, 210)

local consoleTitle = Instance.new("TextLabel")
consoleTitle.Size = UDim2.new(0, 100, 0, 20)
consoleTitle.Position = UDim2.new(0, 8, 0, 4)
consoleTitle.BackgroundTransparency = 1
consoleTitle.Text = "Console"
consoleTitle.Font = Enum.Font.GothamBold
consoleTitle.TextSize = 13
consoleTitle.TextColor3 = Color3.new(1, 1, 1)
consoleTitle.TextXAlignment = Enum.TextXAlignment.Left
consoleTitle.Parent = consolePanel

local function makeSmallButton(text, xFromRight)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 40, 0, 20)
    b.Position = UDim2.new(1, xFromRight, 0, 4)
    b.BackgroundColor3 = GREY
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.Parent = consolePanel
    addCorner(b, 6)
    return b
end

local clearBtn = makeSmallButton("Clear", -44)
local copyBtn = makeSmallButton("Copy", -88)
local rawBtn = makeSmallButton("Raw", -132)
local testBtn = makeSmallButton("Test", -176)

-- live status: what the script is tracking right now
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 50)
statusLabel.Position = UDim2.new(0, 8, 0, 26)
statusLabel.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
statusLabel.BackgroundTransparency = 0.2
statusLabel.Font = Enum.Font.Code
statusLabel.TextSize = 10
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextColor3 = Color3.fromRGB(150, 220, 255)
statusLabel.ClipsDescendants = true
statusLabel.Text = ""
statusLabel.Parent = consolePanel
addCorner(statusLabel, 6)

-- scrolling log
local logList = Instance.new("ScrollingFrame")
logList.Size = UDim2.new(1, -12, 1, -86)
logList.Position = UDim2.new(0, 6, 0, 80)
logList.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
logList.BackgroundTransparency = 0.2
logList.BorderSizePixel = 0
logList.ScrollBarThickness = 4
logList.CanvasSize = UDim2.new(0, 0, 0, 0)
logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logList.Parent = consolePanel
addCorner(logList, 6)

local logLayout = Instance.new("UIListLayout")
logLayout.Padding = UDim.new(0, 2)
logLayout.SortOrder = Enum.SortOrder.LayoutOrder
logLayout.Parent = logList

local menuOpen = false
local panelMode = "none" -- "none" | "whitelist" | "console"
local consoleShown = false

local function entryText(entry)
    local t = "[" .. entry.time .. "] " .. entry.text
    if entry.count > 1 then
        t = t .. "  (x" .. entry.count .. ")"
    end
    return t
end

local function makeLogLabel(entry)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -6, 0, 0)
    l.AutomaticSize = Enum.AutomaticSize.Y
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.Code
    l.TextSize = 10
    l.TextWrapped = true
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.TextColor3 = entry.color
    l.Text = entryText(entry)
    l.LayoutOrder = entry.id
    l.Parent = logList
    entry.label = l
end

local scrollQueued = false
local function scrollToBottom()
    if scrollQueued then return end
    scrollQueued = true
    spawnFn(function()
        waitFn(0.05)
        scrollQueued = false
        local maxY = math.max(0, logList.AbsoluteCanvasSize.Y - logList.AbsoluteWindowSize.Y)
        logList.CanvasPosition = Vector2.new(0, maxY)
    end)
end

local function renderConsole()
    for _, c in ipairs(logList:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
    for _, entry in ipairs(logEntries) do
        entry.label = nil
        makeLogLabel(entry)
    end
    scrollToBottom()
end

logHook = function(entry, isUpdate)
    if not consoleShown then return end
    if isUpdate then
        if entry.label then
            entry.label.Text = entryText(entry)
        end
        return
    end
    local maxY = math.max(0, logList.AbsoluteCanvasSize.Y - logList.AbsoluteWindowSize.Y)
    local atBottom = logList.CanvasPosition.Y >= maxY - 24
    makeLogLabel(entry)
    if atBottom then
        scrollToBottom()
    end
end

local function statusText()
    local lines = {}
    table.insert(lines, (state.enabled and "ON" or "OFF")
        .. "  test:" .. (state.test and "on" or "off")
        .. "  notify:" .. (state.notify and "on" or "off")
        .. "  ask-queue:" .. #askQueue
        .. "  fix-queue:" .. #fixQueue
        .. (state.repairing and "  REBUILDING" or ""))
    local shown, total = 0, 0
    for _, pair in pairs(pairsMap) do
        total = total + 1
        if shown < 3 then
            shown = shown + 1
            table.insert(lines, pair.griefer.Name .. " -> " .. pair.ownerName .. ": " .. pair.count .. "/" .. pair.nextAskAt .. " [" .. pair.status .. "]")
        end
    end
    if total == 0 then
        table.insert(lines, "nobody is being tracked")
    elseif total > shown then
        table.insert(lines, "+" .. (total - shown) .. " more")
    end
    return table.concat(lines, "\n")
end

local function refreshButtons()
    bubble.BackgroundColor3 = state.enabled and GREEN or RED
    mainBtn.Text = state.enabled and "Auto Fix: ON" or "Auto Fix: OFF"
    mainBtn.BackgroundColor3 = state.enabled and GREEN or RED
    notifyBtn.Text = state.notify and "Notify grief: ON" or "Notify grief: OFF"
    notifyBtn.BackgroundColor3 = state.notify and GREEN or GREY
    wlBtn.BackgroundColor3 = (panelMode == "whitelist") and BLUE or GREY
    consoleBtn.BackgroundColor3 = (panelMode == "console") and BLUE or GREY
    testBtn.BackgroundColor3 = state.test and BLUE or GREY
    rawBtn.BackgroundColor3 = state.raw and BLUE or GREY
end

refreshPlayerList = function()
    for _, child in ipairs(wlList:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local list = Players:GetPlayers()
    table.sort(list, function(a, b)
        return string.lower(a.Name) < string.lower(b.Name)
    end)
    for _, plr in ipairs(list) do
        if plr ~= LocalPlayer then
            local row = Instance.new("TextButton")
            row.Size = UDim2.new(1, -6, 0, 28)
            row.Font = Enum.Font.GothamSemibold
            row.TextSize = 11
            row.TextColor3 = Color3.new(1, 1, 1)
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextTruncate = Enum.TextTruncate.AtEnd
            addCorner(row, 6)

            local function paintRow()
                local on = whitelist[plr.UserId]
                row.Text = " " .. (on and "✓ " or "") .. plr.DisplayName .. " (@" .. plr.Name .. ")"
                row.BackgroundColor3 = on and GREEN or GREY
            end
            paintRow()

            row.Activated:Connect(function()
                setWhitelisted(plr, not whitelist[plr.UserId])
                paintRow()
            end)
            row.Parent = wlList
        end
    end
end

-- shows / hides the menu and whichever side panel is selected
local function applyLayout()
    menu.Visible = menuOpen
    wlPanel.Visible = menuOpen and panelMode == "whitelist"
    local showConsole = menuOpen and panelMode == "console"
    consolePanel.Visible = showConsole
    if showConsole and not consoleShown then
        consoleShown = true
        renderConsole()
        statusLabel.Text = statusText()
    elseif not showConsole then
        consoleShown = false
    end
    if wlPanel.Visible then
        refreshPlayerList()
    end
end

local function setEnabled(on)
    state.enabled = on
    if not on then
        resetTracking()
    end
    refreshButtons()
    if on then
        notify("Auto Fix ON.", "#00FF00", Color3.fromRGB(0, 255, 0))
    else
        notify("Auto Fix OFF. Counted blocks cleared.", "#FF0000", Color3.fromRGB(255, 0, 0))
    end
end

-- bubble: tap = open / close the menu, drag = move everything
local dragging, moved = false, false
local dragStart, startPos

track(bubble.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        moved = false
        dragStart = input.Position
        startPos = box.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end))

track(UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        if delta.Magnitude > 8 then
            moved = true
        end
        if moved then
            box.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end
end))

track(bubble.Activated:Connect(function()
    if moved then return end
    menuOpen = not menuOpen
    applyLayout()
end))

track(mainBtn.Activated:Connect(function()
    setEnabled(not state.enabled)
end))

track(notifyBtn.Activated:Connect(function()
    state.notify = not state.notify
    log("Notify grief " .. (state.notify and "ON" or "OFF"), LOGC.info)
    refreshButtons()
end))

track(wlBtn.Activated:Connect(function()
    panelMode = (panelMode == "whitelist") and "none" or "whitelist"
    refreshButtons()
    applyLayout()
end))

track(consoleBtn.Activated:Connect(function()
    panelMode = (panelMode == "console") and "none" or "console"
    refreshButtons()
    applyLayout()
end))

track(testBtn.Activated:Connect(function()
    toggleTest(true)
    refreshButtons()
end))

track(rawBtn.Activated:Connect(function()
    state.raw = not state.raw
    log("raw removal log " .. (state.raw and "ON" or "OFF"), LOGC.info)
    refreshButtons()
end))

track(clearBtn.Activated:Connect(function()
    clearLog()
    for _, c in ipairs(logList:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
end))

track(copyBtn.Activated:Connect(function()
    local lines = {}
    for _, entry in ipairs(logEntries) do
        table.insert(lines, entryText(entry))
    end
    local clip = setclipboard or toclipboard
    if clip then
        pcall(clip, table.concat(lines, "\n"))
        toast("Console copied to clipboard.")
    else
        toast("Your executor has no clipboard function.")
    end
end))

-- keeps the status box fresh while the console is open
spawnFn(function()
    while alive do
        waitFn(0.5)
        if consoleShown then
            statusLabel.Text = statusText()
        end
    end
end)

onStateChanged = refreshButtons
refreshButtons()
refreshPlayerList()
applyLayout()

local function mountGui()
    local ok = pcall(function()
        gui.Parent = game:GetService("CoreGui")
    end)
    if not ok or not gui.Parent then
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
end
mountGui()

------------------------------------------------------------------------
-- START
------------------------------------------------------------------------
env.AutoFixCleanup = function()
    alive = false
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function() gui:Destroy() end)
end

local function toolStatus(...)
    local tool = findTool(...)
    if not tool then return "not in your backpack" end
    if not toolEvent(tool) then return "no Script.Event inside" end
    return "ok"
end

spawnFn(function()
    local chatKind = "?"
    pcall(function() chatKind = tostring(TextChatService.ChatVersion) end)
    log("starting. you are " .. LocalPlayer.Name .. " (" .. LocalPlayer.DisplayName .. "), chat: " .. chatKind
        .. ", StreamingEnabled: " .. tostring(workspace.StreamingEnabled), LOGC.info)

    local bricks = workspace:WaitForChild("Bricks", 15)
    if not bricks then
        local names = {}
        for i, c in ipairs(workspace:GetChildren()) do
            if i > 12 then break end
            table.insert(names, c.Name)
        end
        log("workspace children: " .. table.concat(names, ", "), LOGC.bad)
        notify("Auto Fix: workspace.Bricks not found! Open the console.", "#FF0000", Color3.fromRGB(255, 0, 0))
        return
    end
    track(bricks.DescendantRemoving:Connect(onBrickRemoving))
    log("watching workspace.Bricks (" .. #(bricks:GetDescendants()) .. " objects inside)", LOGC.good)
    log("tools: Build=" .. toolStatus("Build") .. ", Paint=" .. toolStatus("Paint")
        .. ", Resize=" .. toolStatus("Shape", "Resize") .. ", Delete=" .. toolStatus("Delete"), LOGC.info)
    if workspace.StreamingEnabled then
        notify("Auto Fix: StreamingEnabled is on, far-away blocks may be counted wrongly.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    notify("Auto Fix loaded. Watching for grief.", "#00FF00", Color3.fromRGB(0, 255, 0))
end)
