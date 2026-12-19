--[[
    DRUNKEN GODDESS REFLUX
    Host-side cup game for the paint-tool building game.

    YOU (host) - type in chat:
        /host      get the "cup" tool. Tap a brick to make it a cup (tap again to remove). 2-3 cups.
        /stop      abort the current game
        /auto      toggle auto mode: the script picks Femme's cups for you (/auto on, /auto off)
        /go        Nightmare / Till death: carry on with the cups you already placed (3 or more) instead of waiting for all of them
        /2v1       toggle 2v1 mode: TWO players drink with Femme (/2v1 on, /2v1 off). Needs 3+ cups. Both say /play.
        /host reset   clears every cup, then you place new ones
        /meters    show both meters in chat
        /hand      show the player's cards in chat
        /cardinfo (card)
        /leaderboard   asks "top 8" or "mine", then shows the top 8 or your own rank
        1 2 3 / left front right (or touch a cup)   pick a cup on your turn

    PLAYER - type in chat:
        /play      join (once cups are set)
        /start     begin (after the welcome message)
        (then)     the script asks "Choose difficulty": say casual, hard, difficult, nightmare or till death
        /rules     rules page 1,  /page (number) for more,  /rules all for every page
        lock in    accepts the shuffle
        change     rerolls the shuffle (the cups reshuffle with the light pattern, then they're asked again)
        1 2 3 / left front right (or touch a cup)   pick a cup on their turn
        /meters    both meters
        /hand      their cards
        /cardinfo (card)   what a card does
        /draw (card)       play a card from their hand (example: /draw cool off!)
        /leaderboard       asks "top 8" or "mine", then shows the top 8 or their own rank

    Cups:  pink = every cup at rest.  Hidden roles: safe, toxic, green (anti-toxic), orange (+1 card).
    Cards: Check, Double-fist, Cool off!, Swap!

    LEADERBOARD: wins and scores are saved to a file in your executor's workspace folder
    (CONFIG.LeaderboardFile) every time a game finishes, so they survive rejoining, server hopping and
    running the script again.  Win = the player beat Femme.  Score = Femme's meter % at the end of each
    finished game, added up (the points a player earned from Femme).

    If the new Roblox chat swallows a slash command, type it without the slash.

    INTRO + TITLE: when the script loads it shows an intro (decal, "Drunken Goddess Reflux", "created by: ...";
    tap/click to skip) and puts an animated "Femme Soule" title like a Roblox name tag above the account named in CONFIG.TitleAccount, with a
    decal on top that changes at random every few seconds. Everything is in CONFIG (IntroEnabled, TitleEnabled,
    Decals, ...). These are GUIs on YOUR screen, so only you see them (Roblox doesn't send client-made GUIs to others).

    CHAT FILTER NOTE: Roblox hashtags some words and I can't see which one it dislikes. The welcome message
    is split into two short lines (MSG.Welcome) so you can see which half gets tagged, and it no longer says
    "Drunken". Edit the wording in MSG below if something still gets tagged.
    A message written as a LIST in MSG (like MSG.Femme50) is a set of fallbacks: the script sends the first
    line, and if Roblox tags it (you'll see ####) it automatically sends the next line instead.

    Paint remote (from your Cobalt capture):
        Event:FireServer(brick, Enum.NormalId.Top, hitPos, "both <handshake>", Color3, "<paint type>", "")
    Only "toxic" was visible in the screenshots. If "neon" is not the exact string the
    paint tool uses for neon, capture one neon paint in Cobalt and change PAINT.Neon below.
]]

local env = (getgenv and getgenv()) or _G
if env.DGR_Cleanup then pcall(env.DGR_Cleanup) end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

------------------------------------------------------------------------ CONFIG
local CONFIG = {
    CupMin = 2,
    CupMax = 3,
    ToxicGain = 10,          -- intoxication per toxic cup
    AntiDrop = 5,            -- intoxication removed by a green cup (whoever picks it)
    CoolOffAmount = 8,       -- intoxication removed by the Cool off! card
    ShuffleDelay = 5,        -- seconds between both picks and the reshuffle
    FlashTime = 2,           -- purple/green flash on a picked cup
    OrangeFlashTime = 3,     -- orange flash on a picked card cup
    ShufflePasses = 3,       -- how many times the blue light runs across the cups while shuffling
    BlinkTime = 0.2,         -- how long each cup stays blue
    Milestone1 = 30,         -- Femme: "that's what I like it!" + hard mode
    Milestone2 = 50,         -- Femme: unlocks see-safe-cup / swap
    HardModeChance = 0.35,   -- per round in hard mode: 2 toxic + 1 safe
    GreenChance = 0.20,      -- per round: one safe cup becomes anti-toxic (green)
    CardChance = 0.30,       -- per round: one safe cup becomes a card cup (orange)
    SeeSafeChance = 0.25,    -- per round once Femme >= Milestone2
    SwapChance = 0.15,       -- per round once Femme >= Milestone2 (Femme's own cup swap)
    SwapWindow = 6,          -- seconds Femme has to swap before the swap tool disappears
    SwapTimeout = 25,        -- Swap! card: seconds the player has to touch a cup to toxify it
    SwapRedTime = 3,         -- Swap! card: how long the new toxic cup stays red
    SwapSkipsPick = true,    -- Swap! card replaces the player's own pick for that round
    CmdCooldown = 2,         -- seconds between /meters, /hand, /cardinfo replies
    HideCupRoles = true,     -- true: every cup stays pink neon until picked. false: toxic cups show their real paint
    PaintGap = 0.12,         -- seconds between paint remote calls
    EquipPaintTool = false,  -- set true if the server only accepts paint while the tool is equipped
    AutoDelayMin = 1.2,      -- /auto: Femme waits a random time between these two numbers (seconds) before picking
    AutoDelayMax = 2.6,
    AutoUsesBlessing = true, -- /auto: when the goddess blessing shows the safe cups, the auto picker uses it
    LeaderboardWindow = 60,  -- seconds someone has to say "top 8" / "mine" after /leaderboard
    LeaderboardRankBy = "wins", -- "wins" (ties broken by score) or "score" (ties broken by wins)
    LeaderboardFile = "DrunkenGoddessReflux_Leaderboard.json", -- saved in your executor's workspace folder
    NightmareCupMin = 3,     -- Nightmare / Till death: the script picks the number of cups at random between these
    NightmareCupMax = 6,     --   two numbers (3 to 6). You add the extra cups with the "extra cup" tool.
    TripleSafeChance = 0.10, -- Nightmare / Till death once Femme >= Milestone2: chance of 3 safe cups instead of 2
    BlackCupChance = 1.0,    -- Till death: chance per round that a black trick cup is among the cups
    BlackCupBonus = 5,       -- Till death: extra toxification toxic cups give the round after the black cup is picked
    ConfirmTimeout = 60,     -- every shuffle: seconds the player(s) have to say "lock in" / "change" before it locks in by itself (0 = wait forever)
    IntroEnabled = true,     -- show the intro when the script loads
    IntroTime = 4.5,         -- seconds the intro stays up (tap/click to skip)
    IntroTitle = "Drunken Goddess Reflux",
    CreditText = "created by: SofiAkira",
    IntroDecal = 128377740678279, -- the decal in the intro
    TitleEnabled = true,     -- the animated title (only shown above TitleAccount)
    TitleAccount = "warmachine12908", -- the account (username) that gets the title, no matter who runs the script
    TitleText = "Femme Soule",
    TitleHeight = 3.6,       -- studs above that account's head (raise it if it overlaps the head)
    Decals = { 128377740678279, 103435434931559, 81150204339744, 95246596097919, 91573019090673 },
    DecalSwapMin = 2,        -- the decal on top of the title changes at random every DecalSwapMin..DecalSwapMax seconds
    DecalSwapMax = 6,
}

-- Difficulties (the player picks one after /start). Edit the numbers here.
--   PlayerGain / HostGain : toxification a toxic cup gives the player / Femme
--   CardChance            : chance per round that a safe cup turns into an orange (card) cup
--   Brutal                : Nightmare rules: 3-6 cups and only 1 safe cup. Once Femme reaches Milestone1 the safe
--                           cup is doubled. At Milestone2: 2 safe cups (10% chance of 3) plus one anti-toxic cup
--                           every shuffle.
--   BlackCup              : a black trick cup hides among the cups (shows its color only when picked)
local DIFFS = {
    casual    = { Name = "Casual",     PlayerGain = CONFIG.ToxicGain, HostGain = CONFIG.ToxicGain },
    hard      = { Name = "Hard",       PlayerGain = 11,               HostGain = CONFIG.ToxicGain },
    difficult = { Name = "Difficult",  PlayerGain = 15,               HostGain = CONFIG.ToxicGain,
                  CardChance = CONFIG.CardChance + 0.30 },
    nightmare = { Name = "Nightmare",  PlayerGain = CONFIG.ToxicGain, HostGain = CONFIG.ToxicGain, Brutal = true },
    tilldeath = { Name = "Till death", PlayerGain = 20,               HostGain = 15,
                  Brutal = true, BlackCup = true },
}

-- one chat line describing a difficulty (numbers come from DIFFS)
local function diffDesc(key)
    local d = DIFFS[key]
    if key == "casual" then
        return "Casual: the normal game."
    elseif key == "hard" then
        return string.format("Hard: toxic cups give you +%d%%.", d.PlayerGain)
    elseif key == "difficult" then
        return string.format("Difficult: toxic cups give you +%d%% and orange (card) cups show up more often.", d.PlayerGain)
    elseif key == "nightmare" then
        return string.format("Nightmare: %d-%d cups and only 1 safe cup.", CONFIG.NightmareCupMin, CONFIG.NightmareCupMax)
    end
    return string.format("Till death: like Nightmare, but toxic cups give you +%d%% (Femme +%d%%) and a black trick cup hides among the cups.",
        d.PlayerGain, d.HostGain)
end

local PAINT = {
    Mode = "both " .. string.char(240, 159, 164, 157), -- the "both <handshake>" string from the capture
    Neon = "neon",    -- <<< CONFIRM with Cobalt
    Toxic = "toxic",
    Extra = "",
}

local COLORS = {
    Pink = Color3.fromRGB(255, 152, 220),   -- 1, 0.596, 0.863 from the capture
    Green = Color3.fromRGB(80, 255, 120),
    Purple = Color3.fromRGB(170, 70, 255),
    Blue = Color3.fromRGB(60, 140, 255),
    Orange = Color3.fromRGB(255, 140, 0),
    Red = Color3.fromRGB(255, 30, 30),
    Black = Color3.fromRGB(15, 15, 15),
}

-- Emotes. Excited / fallback use Roblox's built-in emotes.
-- Paste your headpat animation id (e.g. "rbxassetid://123456") to use a custom animation.
local EMOTES = {
    Excited = { Emote = "cheer" },
    Headpat = { Emote = "wave", AnimationId = "" },
    -- Femme at 50%+ ("whooo" dances, "I don't feel good..." pukes). Paste a puke animation id to use your own
    -- animation; without one the script bends her forward and makes her heave.
    Dance = { Emote = "dance" },
    Puke = { AnimationId = "" },
}

local MSG = {
    -- split in two so you can see which half the chat filter tags (see the note at the top)
    Welcome = {
        "Welcome to the Goddess Reflux Game!",
        "I'm Femme and I will tell you how to play.",
    },
    HowTo = "Use command /rules to check rules and /start to start",
    LockPrompt = "Lock in or Change?",
    -- This is the first thing said after /start. A LIST = fallbacks (see Femme50).
    ChooseDifficulty = {
        "Choose difficulty: Casual, Hard, Difficult, Nightmare, till death",
        "Choose difficulty: Casual, Hard, Difficult, Nightmare, or the last one (say \"till\")",
    },
    BrutalCups = "This game has %d cups and only 1 safe cup!",
    ExtraCupsWait = "Femme is setting up the extra cups...",
    SafeDoubled = "Femme hit 30%! The safe cup is now doubled.",
    SafeBoost = "Femme hit 50%! Double safe cups (small chance of 3) and one anti-toxic cup every shuffle.",
    BlackPicked = "Trick cup! Toxic cups hit +%d%% harder next round.",
    Choose = "choose",
    Reshuffle = "reshuffling",
    Finished = "finished",
    Intoxicated = "Intoxicated. (%d%%)",
    Refreshed = "Anti-toxic! (%d%%)",
    PlayerSafe = "Safe!",
    Blehh = { "blehh", "blehh!" },
    FemmeMeter = "Femme (%d%%)",
    EarnedCard = "earned +1 card",
    ChooseAnother = "choose another!",
    TouchToxify = "touch any cup to toxify",
    Femme30 = "that's what I like it!",
    Hard = "you have hit 10+ points above Femme! Difficulty increased",
    -- A LIST = fallbacks. The first line is sent; if Roblox's filter tags it (####), the next line is sent.
    -- (The old line was getting tagged. Words like "feels so good" and "intoxication" are likely suspects.)
    Femme50 = {
        "Whoo! That hit the spot! You pushed Femme's meter past 50%!",
        "Femme's meter just passed 50%! The game is getting wilder...",
    },
    HostLose = "you win",
    Lose30 = "well that was disappointing",
    Lose50 = "aww come on! I was just getting started!",
    Lose90 = "you did well...",
    Draw = "we're both wasted! It's a draw.",
    Meters = "Meters - %s",
    NoCards = "You have no cards.",
    Hand = "Cards (%d): %s",
    CheckUsed = "Check! The toxic cup is revealed.",
    DoubleUsed = "Double-fist! You can choose 2 cups.",
    CoolUsed = "Cool off! -%d%% (%d%%)",
    SwapUsed = "Swap! Femme is blindfolded...",
    RulesMore = "Use /page %d for more rules, or /start to start.",
    RulesEnd = "That's all the rules! Say /start to start.",
    -- Femme at 50% or more: instead of "blehh" she says one of these (Do = the emote she does while saying it)
    Femme50Reactions = {
        { Say = "Ayaahh!" },
        { Say = "whooo", Do = "dance" },
        { Say = "aghh! Blegghh!", Do = "fall" },
        { Say = "I don't feel good... Blegghhh!", Do = "puke" },
    },
    ConfirmTimeout = "Time's up - locked in!",
    WaitSecond = "2v1 mode! Waiting for a second player. Say /play to join Femme!",
    CupLost = "A cup got deleted, so the game had to stop. Femme will set the cups again - say /play to start over.",
    -- /leaderboard
    LbAsk = "leaderboard? Okay! Wanna see yours or the top 8?",
    LbHow = "Say \"top 8\" to see the top 8. And \"mine\" to see yours in the leaderboard!",
    LbEmpty = "The leaderboard is empty. Finish a game to get on it!",
    LbTopHeader = "Top %d - wins and score (score = points earned from Femme):",
    LbMine = "%s is #%d on the leaderboard (out of %d): %d %s, %d score, %d %s.",
    LbNotYet = "%s isn't on the leaderboard yet. Finish a game to get on it!",
    -- one table per page: Title + Lines. Each line is one chat message (max 200 characters).
    -- The first line of a page gets "TITLE (page/total): " added in front automatically.
    RulePages = {
        { Title = "RULES", Lines = {
            "Pick a cup by saying its number (1, 2, 3...) or left/front/right, or just touch it. Femme picks after you.",
            "One cup is toxic each round: pick it and you gain +10% intoxication. Reach 100% and you lose!",
        } },
        { Title = "RULES", Lines = {
            "Green cups are anti-toxic and lower your meter by 5%. Orange cups give you +1 card.",
            "Cups all look the same until someone picks one, and they reshuffle after every round.",
        } },
        { Title = "RULES", Lines = {
            "Femme drinks too. If Femme's meter hits 100% YOU WIN. The more Femme drinks, the harder and sneakier the game gets.",
            "Every finished game earns you score from how high you push Femme's meter. See /leaderboard for the best players!",
        } },
        { Title = "DIFFICULTY", Lines = {
            "After /start I ask the difficulty. Say Casual, Hard, Difficult, Nightmare or till death.",
            diffDesc("casual") .. " " .. diffDesc("hard") .. " " .. diffDesc("difficult"),
            diffDesc("nightmare") .. " " .. diffDesc("tilldeath"),
        } },
        { Title = "2V1", Lines = {
            "In 2v1 mode two players drink with Femme. You take turns picking different cups, and each of you has your own meter and cards.",
            "If either of you reaches 100% you both lose. If Femme reaches 100% you both win!",
        } },
        { Title = "GUIDE", Lines = {
            "Cards are Check, Double-fist, Cool off! and Swap!. You get them from orange cups.",
            "/hand - check the cards in your deck.",
            "/cardinfo (card) - see what a card does. Example: /cardinfo swap",
        } },
        { Title = "GUIDE", Lines = {
            "/draw (card) - use a card from your hand. Example: /draw cool off!",
            "Check, Double-fist and Swap! are played on your turn before you pick a cup. Cool off! can be played any time.",
        } },
        { Title = "GUIDE", Lines = {
            "lock in - accepts the shuffle. I ask \"Lock in or Change?\" again before every new shuffle.",
            "change - rerolls the shuffle: the cups reshuffle with the light pattern, then you're asked again.",
        } },
        { Title = "GUIDE", Lines = {
            "/meters - see both meters.",
            "/leaderboard - I'll ask if you want the top 8 or yours. Say \"top 8\" or \"mine\".",
            "/page (number) jumps to a rules page. /rules all sends every page at once. Good luck!",
        } },
    },
}

local CARD_ORDER = { "check", "doublefist", "cooloff", "swap" }
local CARDS = {
    check = {
        Name = "Check", Weight = 1,
        Info = { "turns the toxic cup red (its true color) until the round ends. Play it on your turn before you pick." },
    },
    doublefist = {
        Name = "Double-fist", Weight = 1,
        Info = { "choose 2 cups this turn instead of 1. Both cups apply their effects. Play it before you pick." },
    },
    cooloff = {
        Name = "Cool off!", Weight = 1,
        Info = { "lowers your intoxication by " .. CONFIG.CoolOffAmount .. "%. Play it any time." },
    },
    swap = {
        Name = "Swap!", Weight = 1,
        Info = {
            "you decide where the toxic cup goes. Femme is blindfolded while you touch a cup to toxify it (it flashes red), then Femme picks.",
            "It replaces your own pick for that round. Play it on your turn before you pick.",
        },
    },
}
local CARD_ALIASES = {
    check = "check",
    doublefist = "doublefist", double = "doublefist", fist = "doublefist", df = "doublefist",
    cooloff = "cooloff", cool = "cooloff", cooldown = "cooloff",
    swap = "swap",
}
-- Fallback: if what they typed CONTAINS one of these words it still counts ("cool-off!!", "double fist x", ...)
local CARD_MATCH = {
    { "cool", "cooloff" },
    { "double", "doublefist" },
    { "fist", "doublefist" },
    { "check", "check" },
    { "swap", "swap" },
}

------------------------------------------------------------------------ STATE
-- States: Idle, Setup, Ready, Waiting (2v1: waiting for the 2nd player), Lobby, Difficulty, Preparing, ExtraCups,
--         Confirm, Shuffling, Playing
local State = "Idle"
local Game = nil
local cups = {}
local tools = { cup = nil, swap = nil }
local wantCup = false
local HL = { setup = {}, safe = {}, pick = {}, swap = {} }
local conns = {}
local Auto = { On = false }  -- /auto: the script picks Femme's cups
local Mode = { TwoVOne = false }  -- /2v1: two players drink with Femme
local lbPending = {}         -- userId -> time they said /leaderboard (waiting for "top 8" / "mine")

------------------------------------------------------------------------ UTILS
local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(1, i)
        t[i], t[j] = t[j], t[i]
    end
end

local function notify(text)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = "Drunken Goddess Reflux", Text = text, Duration = 5 })
    end)
end

local function normalize(text)
    local t = string.lower(tostring(text))
    t = string.gsub(t, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    t = string.gsub(t, "^[/!]+", "")
    t = string.gsub(t, "[%p%s]+$", "")
    return t
end

-- "Cool off!" / "cool off" / "cool-off" / "cooloff" / "cool" all become the cooloff card.
local function cardKey(arg)
    local k = string.lower(tostring(arg or ""))
    k = string.gsub(k, "[^%w]", "")
    if k == "" then return nil end
    if CARD_ALIASES[k] then return CARD_ALIASES[k] end
    for _, rule in ipairs(CARD_MATCH) do
        if string.find(k, rule[1], 1, true) then return rule[2] end
    end
    return nil
end

local function addHL(cat, part, color)
    local h = Instance.new("Highlight")
    h.Name = "DGR_" .. cat
    h.Adornee = part
    h.FillColor = color
    h.OutlineColor = color
    h.FillTransparency = 0.6
    h.OutlineTransparency = 0
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    h.Parent = part
    HL[cat][#HL[cat] + 1] = h
    return h
end

local function clearHL(cat)
    for _, h in ipairs(HL[cat]) do
        pcall(function() h:Destroy() end)
    end
    HL[cat] = {}
end

local function removeTool(name)
    local t = tools[name]
    if t then pcall(function() t:Destroy() end) end
    tools[name] = nil
    if name == "cup" then wantCup = false end
end

------------------------------------------------------------------------ CHAT
local lastSay, sayLock = 0, false

local function sendChat(msg)
    local ok = false
    if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
        local channels = TextChatService:FindFirstChild("TextChannels")
        local general = channels and channels:FindFirstChild("RBXGeneral")
        if general then
            ok = pcall(function() general:SendAsync(msg) end)
        end
    end
    if not ok then
        local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
        local req = events and events:FindFirstChild("SayMessageRequest")
        if req then pcall(function() req:FireServer(msg, "All") end) end
    end
end

-- Roblox's chat filter replaces words it dislikes with ####. With the new chat we can see our own message
-- come back, so say() can take a LIST of lines: it sends the first one, and if it comes back tagged it
-- sends the next one instead (and so on). A plain string is sent once, as before.
local echoSlot = nil

local function unescapeText(s)
    s = tostring(s)
    s = string.gsub(s, "&apos;", "'")
    s = string.gsub(s, "&quot;", '"')
    s = string.gsub(s, "&lt;", "<")
    s = string.gsub(s, "&gt;", ">")
    s = string.gsub(s, "&amp;", "&")
    return s
end

-- called with the text of every message the local player's chat shows back to us
local function noteEcho(text)
    local slot = echoSlot
    if slot and not slot.got and #unescapeText(text) == #slot.sent then
        slot.got = text
    end
end

local function wasTagged(sent, got)
    return got ~= nil
        and string.find(sent, "#", 1, true) == nil
        and string.find(got, "#", 1, true) ~= nil
end

-- Sends as you, spaced out so Roblox's chat rate limit doesn't eat messages.
local function say(msg)
    local lines = (type(msg) == "table") and msg or { msg }
    while sayLock do task.wait() end
    sayLock = true
    pcall(function()
        for _, line in ipairs(lines) do
            local gap = 1.4 - (os.clock() - lastSay)
            if gap > 0 then task.wait(gap) end
            local slot = { sent = line }
            if #lines > 1 then echoSlot = slot end
            sendChat(line)
            lastSay = os.clock()
            if #lines == 1 then break end
            local t0 = os.clock()
            while not slot.got and os.clock() - t0 < 2 do task.wait(0.05) end
            echoSlot = nil
            if not wasTagged(line, slot.got) then break end
        end
    end)
    echoSlot = nil
    sayLock = false
end

------------------------------------------------------------------------ PAINT
local lastPaint = 0
local warnedPaint = false

local function resolvePaintEvent()
    local function from(tool)
        local s = tool and tool:FindFirstChild("Script")
        return s and s:FindFirstChild("Event")
    end
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local ev = from(LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Paint"))
        or from(backpack and backpack:FindFirstChild("Paint"))
    if ev then return ev end
    if getnilinstances then
        for _, o in ipairs(getnilinstances()) do
            if o.Name == "Event" and o:IsA("RemoteEvent") then return o end
        end
    end
    return nil
end

local function paint(part, color, paintType)
    if not (part and part.Parent) then return false end
    if CONFIG.EquipPaintTool then
        local backpack = LocalPlayer:FindFirstChild("Backpack")
        local tool = backpack and backpack:FindFirstChild("Paint")
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if tool and hum then pcall(function() hum:EquipTool(tool) end) end
    end
    local ev = resolvePaintEvent()
    if not ev then
        if not warnedPaint then
            warnedPaint = true
            notify("Couldn't find your Paint tool. Get the Paint tool from the game first.")
        end
        return false
    end
    local gap = CONFIG.PaintGap - (os.clock() - lastPaint)
    if gap > 0 then task.wait(gap) end
    lastPaint = os.clock()
    local hitPos = part.Position + Vector3.new(0, part.Size.Y / 2, 0)
    local ok, err = pcall(function()
        ev:FireServer(part, Enum.NormalId.Top, hitPos, PAINT.Mode, color, paintType, PAINT.Extra)
    end)
    if not ok then warn("[DGR] paint failed: " .. tostring(err)) end
    return ok
end

local function paintHidden(cup)
    return paint(cup, COLORS.Pink, PAINT.Neon)
end

-- How a cup looks when nobody has picked it. Green and orange cups rest as pink neon too:
-- they only show their color once picked.
local function paintRole(cup, role)
    if role == "toxic" then return paint(cup, COLORS.Pink, PAINT.Toxic) end   -- pink, toxified, not neon
    return paint(cup, COLORS.Pink, PAINT.Neon)
end

local function paintResting(cup, role)
    if CONFIG.HideCupRoles then return paintHidden(cup) end
    return paintRole(cup, role)
end

local function paintAllHidden()
    for _, cup in ipairs(cups) do paintHidden(cup) end
end

------------------------------------------------------------------------ EMOTES
local function playEmote(spec, duration)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if spec.AnimationId and spec.AnimationId ~= "" then
        local animator = hum:FindFirstChildOfClass("Animator")
        if not animator then return end
        local anim = Instance.new("Animation")
        anim.AnimationId = spec.AnimationId
        local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
        if ok and track then
            track:Play()
            task.delay(duration or 3, function() pcall(function() track:Stop() end) end)
        end
    else
        pcall(function() hum:PlayEmote(spec.Emote or "cheer") end)
    end
end

local function headpat(target)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local thrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
    if not (hum and hrp and thrp) then return end
    local t0 = os.clock()
    while (hrp.Position - thrp.Position).Magnitude > 4 and os.clock() - t0 < 5 do
        hum:MoveTo(thrp.Position)
        task.wait(0.3)
    end
    hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(thrp.Position.X, hrp.Position.Y, thrp.Position.Z))
    playEmote(EMOTES.Headpat, 3)
end

-- Ragdoll yourself and drop through the floor, then pop back where you stood.
local function ragdollAndFall()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and hrp) then return end
    local home = hrp.CFrame
    hum.PlatformStand = true
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
    local noclip = RunService.Stepped:Connect(function()
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then d.CanCollide = false end
        end
    end)
    hrp.AssemblyLinearVelocity = Vector3.new(math.random(-8, 8), 18, math.random(-8, 8))
    hrp.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6))
    task.wait(1.6)
    noclip:Disconnect()
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = home
    hum.PlatformStand = false
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
end

-- Puking: plays your animation if you pasted an id in EMOTES.Puke, otherwise bends the character forward and heaves.
local function pukeEmote()
    local spec = EMOTES.Puke
    if spec.AnimationId and spec.AnimationId ~= "" then
        playEmote(spec, 3)
        task.wait(3)
        return
    end
    local char = LocalPlayer.Character
    local waist = char and char:FindFirstChild("Waist", true)
    local neck = char and char:FindFirstChild("Neck", true)
    if not (waist and waist:IsA("Motor6D")) then return end
    local w0 = waist.C0
    local n0 = (neck and neck:IsA("Motor6D")) and neck.C0 or nil
    pcall(function()
        TweenService:Create(waist, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { C0 = w0 * CFrame.Angles(math.rad(-40), 0, 0) }):Play()
        if n0 then
            TweenService:Create(neck, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { C0 = n0 * CFrame.Angles(math.rad(-25), 0, 0) }):Play()
        end
        task.wait(0.4)
        for _ = 1, 3 do -- heave
            TweenService:Create(waist, TweenInfo.new(0.18), { C0 = w0 * CFrame.Angles(math.rad(-52), 0, 0) }):Play()
            task.wait(0.2)
            TweenService:Create(waist, TweenInfo.new(0.18), { C0 = w0 * CFrame.Angles(math.rad(-36), 0, 0) }):Play()
            task.wait(0.2)
        end
        task.wait(0.5)
    end)
    pcall(function() waist.C0 = w0 end)
    if n0 then pcall(function() neck.C0 = n0 end) end
end

-- Femme's reaction emote ("dance", "fall" or "puke"). One at a time, and never twice at once.
local reacting = false
local function femmeDo(kind)
    if not kind or reacting then return end
    reacting = true
    task.spawn(function()
        pcall(function()
            if kind == "dance" then
                playEmote(EMOTES.Dance, 4)
                task.wait(4)
            elseif kind == "fall" then
                ragdollAndFall()
            elseif kind == "puke" then
                pukeEmote()
            end
        end)
        reacting = false
    end)
end

------------------------------------------------------------------------ BLINDFOLD (Swap! card)
local blindGui = nil

local function setBlind(on)
    if on then
        if blindGui then return end
        local gui = Instance.new("ScreenGui")
        gui.Name = "DGR_Blind"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 1000
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
        local frame = Instance.new("Frame")
        frame.Size = UDim2.fromScale(1, 1)
        frame.BackgroundColor3 = Color3.new(0, 0, 0)
        frame.BorderSizePixel = 0
        frame.Parent = gui
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.AnchorPoint = Vector2.new(0.5, 0.5)
        label.Position = UDim2.fromScale(0.5, 0.5)
        label.Size = UDim2.fromScale(0.8, 0.2)
        label.Font = Enum.Font.GothamBold
        label.TextSize = 22
        label.TextWrapped = true
        label.TextColor3 = Color3.fromRGB(255, 152, 220)
        label.Text = "You're blindfolded...\nthe player is swapping the cups."
        label.Parent = frame
        blindGui = gui
    elseif blindGui then
        pcall(function() blindGui:Destroy() end)
        blindGui = nil
    end
end

------------------------------------------------------------------------ CUPS / TOOLS
local function getTarget()
    local mouse = LocalPlayer:GetMouse()
    if mouse.Target then return mouse.Target end
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local loc = UserInputService:GetMouseLocation()
    local ray = cam:ViewportPointToRay(loc.X, loc.Y)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = { LocalPlayer.Character }
    local res = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
    return res and res.Instance
end

local function cupIndexOf(part)
    if not part then return nil end
    for i, cup in ipairs(cups) do
        if cup == part then return i end
    end
    return nil
end

local function isOwnBrick(part)
    local folder = workspace:FindFirstChild("Bricks")
    local mine = folder and folder:FindFirstChild(LocalPlayer.Name)
    return (mine and part:IsDescendantOf(mine)) and true or false
end

-- A cup only counts while its brick still exists in the workspace. Bricks that were deleted or blown up are
-- dropped from the list, so they can't block new cups or be picked.
local function cupAlive(part)
    return part ~= nil and part.Parent ~= nil and part:IsDescendantOf(workspace)
end

-- 2v1 needs one cup per picker (2 players + Femme), so at least 3
local function minCups()
    if Mode.TwoVOne then return math.max(3, CONFIG.CupMin) end
    return CONFIG.CupMin
end

-- removes dead cups from the list, returns how many were removed
local function pruneCups()
    local removed = 0
    for i = #cups, 1, -1 do
        if not cupAlive(cups[i]) then
            table.remove(cups, i)
            removed = removed + 1
        end
    end
    return removed
end

local function rebuildSetupHL()
    clearHL("setup")
    for _, cup in ipairs(cups) do addHL("setup", cup, Color3.fromRGB(255, 255, 255)) end
end

local function refreshSetupState()
    rebuildSetupHL()
    if #cups >= minCups() then
        State = "Ready"
        notify(string.format("Cups: %d/%d. Waiting for a player to say /play.", #cups, CONFIG.CupMax))
    else
        State = "Setup"
        notify(string.format("Cups: %d/%d. Need at least %d.", #cups, CONFIG.CupMax, minCups()))
    end
end

local function toggleCup(part)
    if State ~= "Setup" and State ~= "Ready" then return end
    if not (part and part:IsA("BasePart")) then return end
    local model = part:FindFirstAncestorOfClass("Model")
    if model and Players:GetPlayerFromCharacter(model) then return end
    pruneCups() -- forget cups whose brick is gone before counting
    local idx = cupIndexOf(part)
    if idx then
        table.remove(cups, idx)
    else
        if #cups >= CONFIG.CupMax then
            notify("Max " .. CONFIG.CupMax .. " cups. Tap a cup again to remove it.")
            return
        end
        cups[#cups + 1] = part
        if not isOwnBrick(part) then
            notify("Heads up: that isn't one of your bricks, the paint tool may not recolor it.")
        end
    end
    refreshSetupState()
end

local function giveCupTool()
    removeTool("cup")
    local tool = Instance.new("Tool")
    tool.Name = "cup"
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = "Tap a brick to make it a cup"
    tool.Activated:Connect(function() toggleCup(getTarget()) end)
    tool.Parent = LocalPlayer:WaitForChild("Backpack")
    tools.cup = tool
    wantCup = true
end

------------------------------------------------------------------------ METER GUI
local function makeBar(parent, y, name)
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.new(0, 8, 0, y)
    lbl.Size = UDim2.new(1, -16, 0, 16)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextColor3 = Color3.new(1, 1, 1)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = name .. "  0%"
    lbl.Parent = parent

    local back = Instance.new("Frame")
    back.Position = UDim2.new(0, 8, 0, y + 18)
    back.Size = UDim2.new(1, -16, 0, 10)
    back.BackgroundColor3 = Color3.fromRGB(50, 50, 58)
    back.BorderSizePixel = 0
    back.Parent = parent
    local c1 = Instance.new("UICorner")
    c1.CornerRadius = UDim.new(1, 0)
    c1.Parent = back

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BorderSizePixel = 0
    fill.BackgroundColor3 = Color3.fromHSV(0.33, 0.8, 0.9)
    fill.Parent = back
    local c2 = Instance.new("UICorner")
    c2.CornerRadius = UDim.new(1, 0)
    c2.Parent = fill

    return function(pct)
        lbl.Text = string.format("%s  %d%%", name, pct)
        TweenService:Create(fill, TweenInfo.new(0.3), {
            Size = UDim2.new(pct / 100, 0, 1, 0),
            BackgroundColor3 = Color3.fromHSV(0.33 * (1 - pct / 100), 0.8, 0.9),
        }):Play()
    end
end

local function buildGui(g)
    local gui = Instance.new("ScreenGui")
    gui.Name = "DGR_Meters"
    gui.ResetOnSpawn = false
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(1, 0.5)
    panel.Position = UDim2.new(1, -8, 0.5, 0)
    panel.Size = UDim2.fromOffset(150, 8 + 38 * (1 + #g.Seats))
    panel.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
    panel.BackgroundTransparency = 0.25
    panel.BorderSizePixel = 0
    panel.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = panel

    g.SetHost = makeBar(panel, 6, "Femme")
    for i, seat in ipairs(g.Seats) do
        seat.SetBar = makeBar(panel, 6 + 38 * i, seat.Name)
    end
    g.Gui = gui
end

------------------------------------------------------------------------ COMMANDS BUTTON
-- A pink "?" button on the left side of your screen. Tap it to show/hide the command list.
local HELP = {
    { "HOST (you)" },
    { "/host", "Get the cup tool. Tap a brick to make it a cup (max 3). Tap it again to remove it. Deleted bricks are dropped automatically; /host reset clears every cup." },
    { "/stop", "Abort the current game." },
    { "/auto", "Toggle auto mode: the script picks Femme's cups for you (and uses the goddess blessing). /auto on, /auto off." },
    { "/meters", "Both meters in chat." },
    { "/hand", "The player's cards in chat." },
    { "/go", "Nightmare / Till death: carry on with the cups you already placed (3 or more) instead of waiting for all of them." },
    { "/2v1", "Toggle 2v1 mode: TWO players drink with Femme (needs 3+ cups). The first player says /play, then the second says /play too. /2v1 on, /2v1 off." },
    { "/cardinfo (card)", "What a card does, in chat." },
    { "1 / 2 / 3  or  left / front / right", "Pick a cup on your turn. Touching a cup works too." },
    { "PLAYER" },
    { "/play", "Join the game once your cups are set. In 2v1 mode a second player says /play too." },
    { "/rules", "Rules page 1. /rules all sends every page." },
    { "/page (number)", "Another rules page (the rules now include the full command guide)." },
    { "/start", "Begin, after the welcome message. The script then asks the difficulty." },
    { "casual / hard / difficult / nightmare / till death", diffDesc("casual") .. " " .. diffDesc("hard") .. " " .. diffDesc("difficult") .. " " .. diffDesc("nightmare") .. " " .. diffDesc("tilldeath") },
    { "lock in", "Accepts the shuffle. The script asks again before every new shuffle (every round)." },
    { "change", "Rerolls the shuffle: the cups reshuffle with the light pattern, then they get asked again." },
    { "1 / 2 / 3  or  left / front / right", "Pick a cup on their turn. Touching a cup works too." },
    { "/meters", "Both meters in chat." },
    { "/hand", "Check the cards in their deck, by name." },
    { "/cardinfo (card)", "What a card does. Cards: Check, Double-fist, Cool off!, Swap!" },
    { "/draw (card)", "Use a card from their hand, e.g. /draw cool off! (Check, Double-fist and Swap! on their turn before picking; Cool off! any time)." },
    { "LEADERBOARD (host and players)" },
    { "/leaderboard", "Asks: top 8 or mine? Say top 8 for the best 8 players (wins + score) or mine for your own rank. Saved to a file, so it survives rejoin, server hop and re-executing." },
    { "CUPS" },
    { "Pink", "Every cup looks pink until picked. Green = -5%, orange = +1 card, toxic = +10%." },
    { "TIP" },
    { "No slash?", "If the chat swallows a slash command, type it without the slash (e.g. host)." },
}

local helpGui = nil

local function buildHelpGui()
    local gui = Instance.new("ScreenGui")
    gui.Name = "DGR_Help"
    gui.ResetOnSpawn = false
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

    local btn = Instance.new("TextButton")
    btn.Name = "Toggle"
    btn.AnchorPoint = Vector2.new(0, 0.5)
    btn.Position = UDim2.new(0, 8, 0.5, 0)
    btn.Size = UDim2.fromOffset(40, 40)
    btn.BackgroundColor3 = COLORS.Pink
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 22
    btn.TextColor3 = Color3.fromRGB(30, 30, 36)
    btn.Text = "?"
    btn.AutoButtonColor = true
    btn.Parent = gui
    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(1, 0)
    bc.Parent = btn

    local panel = Instance.new("Frame")
    panel.Name = "Panel"
    panel.Visible = false
    panel.AnchorPoint = Vector2.new(0, 0.5)
    panel.Position = UDim2.new(0, 56, 0.5, 0)
    panel.Size = UDim2.new(0, 290, 0.8, 0)
    panel.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
    panel.BackgroundTransparency = 0.1
    panel.BorderSizePixel = 0
    panel.Parent = gui
    local pc = Instance.new("UICorner")
    pc.CornerRadius = UDim.new(0, 10)
    pc.Parent = panel

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.new(0, 12, 0, 6)
    title.Size = UDim2.new(1, -24, 0, 22)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 15
    title.TextColor3 = COLORS.Pink
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "Drunken Goddess Reflux - commands"
    title.Parent = panel

    local scroll = Instance.new("ScrollingFrame")
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.Position = UDim2.new(0, 0, 0, 32)
    scroll.Size = UDim2.new(1, 0, 1, -36)
    scroll.ScrollBarThickness = 4
    scroll.CanvasSize = UDim2.new()
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = panel
    local list = Instance.new("UIListLayout")
    list.Padding = UDim.new(0, 6)
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Parent = scroll
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 12)
    pad.PaddingTop = UDim.new(0, 4)
    pad.PaddingBottom = UDim.new(0, 8)
    pad.Parent = scroll

    for i, e in ipairs(HELP) do
        local lbl = Instance.new("TextLabel")
        lbl.LayoutOrder = i
        lbl.BackgroundTransparency = 1
        lbl.Size = UDim2.new(1, 0, 0, 0)
        lbl.AutomaticSize = Enum.AutomaticSize.Y
        lbl.RichText = true
        lbl.TextWrapped = true
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextYAlignment = Enum.TextYAlignment.Top
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 13
        lbl.TextColor3 = Color3.fromRGB(230, 230, 235)
        if e[2] then
            lbl.Text = '<b><font color="#FF98DC">' .. e[1] .. "</font></b>\n" .. e[2]
        else
            lbl.TextSize = 12
            lbl.Text = '<b><font color="#9A9AA6">' .. e[1] .. "</font></b>"
        end
        lbl.Parent = scroll
    end

    btn.Activated:Connect(function()
        panel.Visible = not panel.Visible
        btn.Text = panel.Visible and "X" or "?"
    end)
    helpGui = gui
end

------------------------------------------------------------------------ LEADERBOARD
-- Saved to a file in your executor's workspace folder (CONFIG.LeaderboardFile) every time a game finishes,
-- so it survives rejoining, server hopping and running the script again.
--   Win   = the player beat Femme (Femme's meter hit 100% first).
--   Score = Femme's meter % at the end of each finished game, added up (points earned from Femme).
-- Games you /stop or that end because the player left are not counted.
local LB = { data = {}, canSave = false }

local function plural(n, one, many)
    if n == 1 then return one end
    return many
end

local function lbLoad()
    LB.canSave = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
    local data = nil
    if LB.canSave then
        local okHas, has = pcall(isfile, CONFIG.LeaderboardFile)
        if okHas and has then
            local okRead, raw = pcall(readfile, CONFIG.LeaderboardFile)
            if okRead and type(raw) == "string" and raw ~= "" then
                local okJson, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
                if okJson and type(decoded) == "table" then
                    data = decoded
                else
                    pcall(writefile, CONFIG.LeaderboardFile .. ".bak", raw) -- keep a copy of an unreadable file
                end
            end
        end
    end
    if not data and type(env.DGR_Board) == "table" then data = env.DGR_Board end
    LB.data = {}
    for id, e in pairs(data or {}) do
        if type(e) == "table" then
            LB.data[tostring(id)] = {
                name = tostring(e.name or ("Player " .. tostring(id))),
                wins = tonumber(e.wins) or 0,
                score = tonumber(e.score) or 0,
                games = tonumber(e.games) or 0,
            }
        end
    end
    env.DGR_Board = LB.data
    local count = 0
    for _ in pairs(LB.data) do count = count + 1 end
    if LB.canSave then
        notify(string.format("Leaderboard loaded (%d players).", count))
    else
        notify("Your executor can't save files, so the leaderboard only lasts until you close the executor.")
    end
end

local function lbSave()
    env.DGR_Board = LB.data
    if not LB.canSave then return false end
    local okJson, raw = pcall(function() return HttpService:JSONEncode(LB.data) end)
    if not okJson then return false end
    local okWrite = pcall(writefile, CONFIG.LeaderboardFile, raw)
    return okWrite
end

-- called when a game finishes: femmePct = Femme's meter at the end, won = the player beat Femme
local function recordResult(player, femmePct, won)
    if not player then return end
    local id = tostring(player.UserId)
    local e = LB.data[id]
    if not e then
        e = { name = player.DisplayName, wins = 0, score = 0, games = 0 }
        LB.data[id] = e
    end
    e.name = player.DisplayName
    e.games = e.games + 1
    e.score = e.score + math.floor(femmePct + 0.5)
    if won then e.wins = e.wins + 1 end
    local saved = lbSave()
    notify(string.format("Leaderboard: %s now has %d %s and %d score.%s",
        e.name, e.wins, plural(e.wins, "win", "wins"), e.score, saved and "" or " (not saved to a file)"))
end

local function sortedBoard()
    local list = {}
    for id, e in pairs(LB.data) do
        list[#list + 1] = { id = id, name = e.name, wins = e.wins, score = e.score, games = e.games }
    end
    local byScore = (CONFIG.LeaderboardRankBy == "score")
    table.sort(list, function(a, b)
        local a1, b1, a2, b2 = a.wins, b.wins, a.score, b.score
        if byScore then a1, b1, a2, b2 = a.score, b.score, a.wins, b.wins end
        if a1 ~= b1 then return a1 > b1 end
        if a2 ~= b2 then return a2 > b2 end
        return a.id < b.id
    end)
    return list
end

-- turns what they said after /leaderboard into "top" or "mine"
local function lbChoice(cmd)
    local flat = string.gsub(cmd, "[^%w]", "")
    if flat == "top8" or flat == "top" or flat == "topeight" then return "top" end
    if flat == "mine" or flat == "me" or flat == "my" or flat == "myrank" then return "mine" end
    return nil
end

local function sendTop8()
    local list = sortedBoard()
    local n = math.min(8, #list)
    if n == 0 then
        say(MSG.LbEmpty)
        return
    end
    say(string.format(MSG.LbTopHeader, n))
    local row = {}
    for i = 1, n do
        local e = list[i]
        row[#row + 1] = string.format("#%d %s - %d %s, %d score", i, e.name, e.wins, plural(e.wins, "win", "wins"), e.score)
        if #row == 2 or i == n then
            say(table.concat(row, "  |  "))
            row = {}
        end
    end
end

local function sendMine(player)
    local list = sortedBoard()
    local id = tostring(player.UserId)
    for i, e in ipairs(list) do
        if e.id == id then
            say(string.format(MSG.LbMine, player.DisplayName, i, #list, e.wins, plural(e.wins, "win", "wins"),
                e.score, e.games, plural(e.games, "game", "games")))
            return
        end
    end
    say(string.format(MSG.LbNotYet, player.DisplayName))
end

------------------------------------------------------------------------ GAME CORE
local function isLive(g)
    return g ~= nil and Game == g and g.Alive
end

-- Christmas-light shuffle: one cup flashes blue and goes back to pink, then the next one lights up.
-- Pass 1 runs forward, pass 2 backward, later passes jump around. Everything ends pink.
local function shuffleLights(g)
    local n = #cups
    for pass = 1, CONFIG.ShufflePasses do
        local order = {}
        for i = 1, n do order[i] = i end
        if pass == 2 then
            for i = 1, n do order[i] = n - i + 1 end
        elseif pass > 2 then
            shuffle(order)
        end
        for _, i in ipairs(order) do
            if not isLive(g) then return end
            paint(cups[i], COLORS.Blue, PAINT.Neon)
            task.wait(CONFIG.BlinkTime)
            paint(cups[i], COLORS.Pink, PAINT.Neon)
        end
    end
    for _, cup in ipairs(cups) do paintHidden(cup) end
    g.PaintedPink = true
end

local function endGame(g)
    g.Alive = false
    setBlind(false)
    clearHL("pick")
    clearHL("safe")
    clearHL("swap")
    removeTool("swap")
    removeTool("extra")
    clearHL("setup")
    -- Nightmare / Till death added extra cups: go back to the cups you had before the game
    if g.BaseCups then
        for i = #cups, 1, -1 do cups[i] = nil end
        for _, c in ipairs(g.BaseCups) do
            if cupAlive(c) then cups[#cups + 1] = c end
        end
        g.BaseCups = nil
    end
    if Game == g then Game = nil end
    State = (#cups >= minCups()) and "Ready" or "Setup"
    task.delay(6, function()
        if g.Gui then pcall(function() g.Gui:Destroy() end) end
    end)
    task.delay(CONFIG.OrangeFlashTime + 1.5, function()
        if not Game then paintAllHidden() end
    end)
end

local function abortGame(reason)
    if Game then
        endGame(Game)
        notify(reason)
    end
end

local SEAT_COLORS = { Color3.fromRGB(255, 140, 40), Color3.fromRGB(255, 80, 200) } -- pick highlight per player

-- One "seat" per player: 1v1 has one seat, 2v1 has two. Everything a player owns lives in their seat.
local function newSeat(player, n)
    return {
        Player = player, Name = player.DisplayName, Color = SEAT_COLORS[n] or SEAT_COLORS[1],
        P = 0,
        Hand = { check = 0, doublefist = 0, cooloff = 0, swap = 0 },
        Pick = nil, Pick2 = nil, DoubleFist = false, Done = false,
        SetBar = function() end,
    }
end

local function newGame(player)
    return {
        Player = player, Alive = true,
        Seats = { newSeat(player, 1) },
        H = 0, Hard = false, Hit30 = false, Hit50 = false,
        Round = 0, Roles = {}, Pick = {}, Order = {}, Baseline = {},
        Chooser = nil, Turn = nil, ShowSafe = false, PreRoles = nil, PaintedPink = false,
        CheckUsed = false, CardBusy = false, SwapTarget = nil,
        RoundActive = false, Confirming = false, LockedIn = false, ChangeReq = false,
        Diff = "casual", DiffCfg = DIFFS.casual, MaxCups = nil, BaseCups = nil,
        Curse = false, CursePending = false,
        SetHost = function() end,
    }
end

-- Roles: toxic, safe, anti (green, -5%), card (orange, +1 card).
-- Green and orange cups only replace extra safe cups, so at least one plain safe cup always stays.
-- cups that add no toxification when picked (the black trick cup is not "safe": it curses the next round)
local function isHarmless(role)
    return role ~= "toxic" and role ~= "trick"
end

-- Nightmare / Till death: only 1 safe cup. Once Femme reaches Milestone1 the safe cup is doubled (2).
-- At Milestone2: 2 safe cups (CONFIG.TripleSafeChance for 3) plus exactly one anti-toxic cup every shuffle.
-- There is always at least one toxic cup, so on small boards the safe count is trimmed.
-- Till death also hides one black trick cup (it replaces a toxic cup when there are 2 or more).
local function buildRolesBrutal(g)
    local d = g.DiffCfg
    local n = #cups
    local safe, anti = 1, 0
    if g.Hit50 then
        safe = (math.random() < CONFIG.TripleSafeChance) and 3 or 2
        anti = 1
    elseif g.Hit30 then
        safe = 2
    end
    while safe + anti > n - 1 do
        if safe > 1 then
            safe = safe - 1
        elseif anti > 0 then
            anti = anti - 1
        else
            break
        end
    end
    local roles = {}
    for _ = 1, anti do roles[#roles + 1] = "anti" end
    for _ = 1, safe do roles[#roles + 1] = "safe" end
    while #roles < n do roles[#roles + 1] = "toxic" end
    -- orange (card) cup: replaces one extra safe cup, so a plain safe cup always stays
    if safe >= 2 and math.random() < (d.CardChance or CONFIG.CardChance) then
        for i, r in ipairs(roles) do
            if r == "safe" then
                roles[i] = "card"
                break
            end
        end
    end
    -- Till death: the black trick cup
    if d.BlackCup and math.random() < CONFIG.BlackCupChance then
        local toxicIdx = {}
        for i, r in ipairs(roles) do
            if r == "toxic" then toxicIdx[#toxicIdx + 1] = i end
        end
        if #toxicIdx >= 2 then
            roles[toxicIdx[math.random(#toxicIdx)]] = "trick"
        end
    end
    shuffle(roles)
    return roles
end

local function buildRoles(g)
    local d = g.DiffCfg
    if d.Brutal then return buildRolesBrutal(g) end
    local n = #cups
    local toxicCount = 1
    if g.Hard and n >= 3 and math.random() < CONFIG.HardModeChance then toxicCount = 2 end
    local roles = {}
    for i = 1, n do roles[i] = (i <= toxicCount) and "toxic" or "safe" end
    local specials = { { "anti", CONFIG.GreenChance }, { "card", d.CardChance or CONFIG.CardChance } }
    shuffle(specials)
    for _, s in ipairs(specials) do
        local safeIdx = {}
        for i, r in ipairs(roles) do
            if r == "safe" then safeIdx[#safeIdx + 1] = i end
        end
        if #safeIdx >= 2 and math.random() < s[2] then
            roles[safeIdx[math.random(#safeIdx)]] = s[1]
        end
    end
    shuffle(roles)
    return roles
end

local function refreshSafeHL(g)
    clearHL("safe")
    if not g.ShowSafe then return end
    for i, cup in ipairs(cups) do
        if isHarmless(g.Roles[i]) then addHL("safe", cup, Color3.fromRGB(80, 255, 120)) end
    end
end

------------------------------------------------------------------------ DIFFICULTY
-- After /start the script asks "Choose difficulty" and the player says one of them (see DIFFS at the top).
-- Nightmare / Till death: the script picks 3-6 cups at random and gives YOU the "extra cup" tool to add them.

-- what the player said -> a key of DIFFS
local function difficultyKey(cmd)
    local flat = string.gsub(cmd, "[^%w]", "")
    local map = {
        casual = "casual", hard = "hard", difficult = "difficult", nightmare = "nightmare",
        tilldeath = "tilldeath", tildeath = "tilldeath", till = "tilldeath", death = "tilldeath",
    }
    return map[flat]
end

-- last step of picking a difficulty: roll the cups and ask "Lock in or Change?"
local function askLockIn(g)
    if not isLive(g) then return end
    removeTool("extra")
    clearHL("setup")
    g.PreRoles = buildRoles(g)
    State = "Confirm"
    say(MSG.LockPrompt)
end

-- the "extra cup" tool: tap a brick to add it as a cup (tap a cup again to remove it)
local function toggleExtraCup(part)
    local g = Game
    if not (g and g.Alive and State == "ExtraCups") then return end
    if not (part and part:IsA("BasePart")) then return end
    local model = part:FindFirstAncestorOfClass("Model")
    if model and Players:GetPlayerFromCharacter(model) then return end
    pruneCups()
    local idx = cupIndexOf(part)
    if idx then
        table.remove(cups, idx)
    else
        if #cups >= g.MaxCups then
            notify("That's already " .. g.MaxCups .. " cups. Tap a cup again to remove it.")
            return
        end
        cups[#cups + 1] = part
        if not isOwnBrick(part) then
            notify("Heads up: that isn't one of your bricks, the paint tool may not recolor it.")
        end
    end
    rebuildSetupHL()
    if #cups >= g.MaxCups then
        askLockIn(g)
    else
        notify(string.format("Cups: %d/%d. Tap %d more with the extra cup tool.", #cups, g.MaxCups, g.MaxCups - #cups))
    end
end

local function giveExtraCupTool()
    removeTool("extra")
    local tool = Instance.new("Tool")
    tool.Name = "extra cup"
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = "Tap a brick to add an extra cup (tap a cup again to remove it)"
    tool.Activated:Connect(function() toggleExtraCup(getTarget()) end)
    tool.Parent = LocalPlayer:WaitForChild("Backpack")
    tools.extra = tool
end

-- /go (host): carry on with the cups you've already placed (3 or more)
local function hostGo()
    local g = Game
    if not (g and g.Alive and State == "ExtraCups") then return end
    if #cups < 3 then
        notify("You need at least 3 cups for this difficulty.")
        return
    end
    askLockIn(g)
end

local function chooseDifficulty(g, key)
    if State ~= "Difficulty" or not isLive(g) then return end
    local d = DIFFS[key]
    if not d then return end
    State = "Preparing"
    g.Diff = key
    g.DiffCfg = d
    say(diffDesc(key))
    if not isLive(g) then return end

    if not d.Brutal then
        askLockIn(g)
        return
    end

    -- Nightmare / Till death: random number of cups (3-6); you add the extra ones with the "extra cup" tool
    local lo = math.max(3, CONFIG.NightmareCupMin)
    local hi = math.min(6, math.max(lo, CONFIG.NightmareCupMax))
    g.MaxCups = math.random(lo, hi)
    g.BaseCups = {}
    for i, c in ipairs(cups) do g.BaseCups[i] = c end
    say(string.format(MSG.BrutalCups, g.MaxCups))
    if not isLive(g) then return end
    if #cups >= g.MaxCups then
        askLockIn(g)
        return
    end
    say(MSG.ExtraCupsWait)
    if not isLive(g) then return end
    State = "ExtraCups"
    rebuildSetupHL()
    giveExtraCupTool()
    notify(string.format("%s: %d cups this game, you have %d. Tap %d more bricks with the extra cup tool (or say /go to start with 3+ cups).",
        d.Name, g.MaxCups, #cups, g.MaxCups - #cups))
end

local function newRound(g)
    g.Round = g.Round + 1
    g.Pick = {}
    g.Chooser = nil
    g.Turn = nil
    g.ShowSafe = false
    g.CheckUsed = false
    g.SwapTarget = nil
    for _, seat in ipairs(g.Seats) do
        seat.Pick, seat.Pick2 = nil, nil
        seat.DoubleFist = false
        seat.Done = false
    end
    clearHL("pick")
    clearHL("safe")
    clearHL("swap")
    g.Curse = g.CursePending       -- the black cup's trick: toxic cups hit harder for this one round
    g.CursePending = false
    if g.PreRoles and #g.PreRoles ~= #cups then g.PreRoles = nil end -- a cup was lost since the roll
    g.Roles = g.PreRoles or buildRoles(g)
    g.PreRoles = nil
    for i, cup in ipairs(cups) do
        if CONFIG.HideCupRoles then
            if not g.PaintedPink then paintHidden(cup) end
        else
            paintRole(cup, g.Roles[i])
        end
    end
    g.PaintedPink = false
    g.RoundActive = true
end

-- Runs twice a second. If a brick that was counted as a cup is gone (deleted or blown up), drop it.
-- During a round that stops the game (the roles are tied to the cups); between rounds it just carries on.
local function checkCups()
    if #cups == 0 then return end
    local removed = pruneCups()
    if removed == 0 then return end
    local g = Game
    if not g then
        rebuildSetupHL()
        if State == "Setup" or State == "Ready" then
            State = (#cups >= minCups()) and "Ready" or "Setup"
        end
        notify(string.format("%d cup(s) got deleted and were removed. Cups: %d/%d.", removed, #cups, CONFIG.CupMax))
        return
    end
    notify(string.format("%d cup(s) got deleted. Cups left: %d.", removed, #cups))
    if State == "ExtraCups" then
        rebuildSetupHL()
        return
    end
    local need = minCups()
    if g.DiffCfg and g.DiffCfg.Brutal then need = math.max(need, 3) end
    if g.RoundActive or #cups < need then
        abortGame("A cup got deleted. Game stopped.")
        task.spawn(say, MSG.CupLost)
        return
    end
    if g.PreRoles then g.PreRoles = buildRoles(g) end
end

-- Order cups left-to-right from the chooser's point of view: 1/left, 2/front, 3/right.
local function computeOrder(char)
    local order = {}
    for i = 1, #cups do order[i] = i end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        table.sort(order, function(a, b)
            return hrp.CFrame:PointToObjectSpace(cups[a].Position).X
                < hrp.CFrame:PointToObjectSpace(cups[b].Position).X
        end)
    end
    return order
end

local function isTouching(cup, char)
    if not (cup and cup.Parent and char) then return false end
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { char }
    local size = cup.Size + Vector3.new(1.2, 3, 1.2)
    local cf = cup.CFrame * CFrame.new(0, 1.5, 0)
    return #workspace:GetPartBoundsInBox(cf, size, params) > 0
end

-- the seat that belongs to a Roblox player (nil if they aren't playing)
local function seatOf(g, player)
    if not g then return nil end
    for _, seat in ipairs(g.Seats) do
        if seat.Player == player then return seat end
    end
    return nil
end

-- has any player already picked (or finished their turn) this round?
local function picksStarted(g)
    for _, seat in ipairs(g.Seats) do
        if seat.Pick or seat.Done then return true end
    end
    return false
end

-- in 2v1 every line says who it is about ("Bob: Safe!")
local function tagged(g, seat, text)
    if #g.Seats > 1 then return seat.Name .. ": " .. text end
    return text
end

-- who: "player" (a seat picking), "host", or "swap" (a seat touching a cup to toxify it). g.Turn = whose seat.
local function charOf(g, who)
    if who == "host" then return LocalPlayer.Character end
    return g.Turn and g.Turn.Player.Character or nil
end

local function beginTurn(g, who, seat)
    g.Turn = (who ~= "host") and seat or nil
    local char = charOf(g, who)
    g.Order = computeOrder(char)
    g.Baseline = {}
    if char then
        -- cups you're already standing on don't count until you step off and back on
        for i, cup in ipairs(cups) do
            if isTouching(cup, char) then g.Baseline[i] = true end
        end
    end
    g.Chooser = who
end

local function takenBy(g, idx)
    if g.Pick.host == idx then return true end
    for _, seat in ipairs(g.Seats) do
        if seat.Pick == idx or seat.Pick2 == idx then return true end
    end
    return false
end

local function finishSeatPick(g, seat)
    seat.Done = true
    g.Chooser = nil
end

local function submitChoice(who, idx)
    local g = Game
    if not (g and g.Alive and idx and cups[idx]) then return end
    if g.Chooser ~= who then return end
    local seat = g.Turn

    if who == "swap" then
        g.SwapTarget = idx
        g.Chooser = nil
        return
    end

    if takenBy(g, idx) then
        if who == "host" then notify("That cup is already taken - pick another one.") end
        return
    end

    if who == "player" then
        if not seat then return end
        if not seat.Pick then
            seat.Pick = idx
            removeTool("swap")
            clearHL("swap")
            addHL("pick", cups[idx], seat.Color)
            if not seat.DoubleFist then finishSeatPick(g, seat) end
        elseif seat.DoubleFist and not seat.Pick2 then
            seat.Pick2 = idx
            addHL("pick", cups[idx], seat.Color)
            finishSeatPick(g, seat)
        end
    else
        g.Pick.host = idx
        g.Chooser = nil
        addHL("pick", cups[idx], Color3.fromRGB(80, 160, 255))
    end
end

local function choiceIndex(cmd)
    local n = #cups
    local mid = math.ceil(n / 2)
    local map = {
        ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5, ["6"] = 6,
        one = 1, two = 2, three = 3, four = 4, five = 5, six = 6,
        left = 1, front = mid, middle = mid, center = mid, right = n,
    }
    local k = map[cmd]
    if k and k >= 1 and k <= n then return k end
    return nil
end

-- Femme's own cup swap (unlocked at Milestone2)
local function swapRoles(g, a, b)
    g.Roles[a], g.Roles[b] = g.Roles[b], g.Roles[a]
    refreshSafeHL(g)
    if not CONFIG.HideCupRoles then
        task.spawn(function()
            for i, cup in ipairs(cups) do paintRole(cup, g.Roles[i]) end
        end)
    end
end

-- /auto: if the player used Check (the toxic cup shows red), the blessing swap moves the toxic role
-- onto another cup so the red one is no longer the toxic one.
local function autoSwap(g, tool)
    local t0 = os.clock()
    while isLive(g) and tools.swap == tool and os.clock() - t0 < CONFIG.SwapWindow - 0.5 do
        if g.CheckUsed and not picksStarted(g) then
            local from, others = nil, {}
            for i, r in ipairs(g.Roles) do
                if r == "toxic" then
                    from = from or i
                else
                    others[#others + 1] = i
                end
            end
            if from and #others > 0 then
                swapRoles(g, from, others[math.random(#others)])
                removeTool("swap")
                clearHL("swap")
                notify("Auto: swapped the cups!")
            end
            return
        end
        task.wait(0.1)
    end
end

local function giveSwapTool(g)
    removeTool("swap")
    local sel = nil
    local tool = Instance.new("Tool")
    tool.Name = "swap"
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.ToolTip = "Tap one cup, then another, to swap them"
    tool.Activated:Connect(function()
        if not isLive(g) or picksStarted(g) then return end
        local idx = cupIndexOf(getTarget())
        if not idx then return end
        if not sel then
            sel = idx
            clearHL("swap")
            addHL("swap", cups[idx], Color3.fromRGB(255, 220, 60))
        elseif sel == idx then
            sel = nil
            clearHL("swap")
        else
            local a, b = sel, idx
            sel = nil
            clearHL("swap")
            removeTool("swap")
            swapRoles(g, a, b)
            notify("Swapped!")
        end
    end)
    tool.Parent = LocalPlayer:WaitForChild("Backpack")
    tools.swap = tool
    notify("Goddess blessing: you can swap two cups. Hurry!")
    task.delay(CONFIG.SwapWindow, function()
        if tools.swap == tool then
            removeTool("swap")
            clearHL("swap")
        end
    end)
    if Auto.On then task.spawn(autoSwap, g, tool) end
end

local function startAbilities(g)
    if not g.Hit50 or picksStarted(g) then return end
    if math.random() < CONFIG.SeeSafeChance then
        g.ShowSafe = true
        refreshSafeHL(g)
        notify("Goddess blessing: the safe cup is glowing green for you.")
    end
    if math.random() < CONFIG.SwapChance then giveSwapTool(g) end
end

local function sleepLive(g, t)
    local t0 = os.clock()
    while os.clock() - t0 < t do
        if not isLive(g) then return false end
        task.wait(0.1)
    end
    return isLive(g)
end

-- /auto: Femme's pick is made for you after a short, human-looking pause. If the goddess blessing is showing
-- the safe cups (or HideCupRoles is off) it prefers a safe cup, otherwise it picks randomly.
local function autoPickHost(g)
    task.wait(CONFIG.AutoDelayMin + math.random() * math.max(0, CONFIG.AutoDelayMax - CONFIG.AutoDelayMin))
    if not (isLive(g) and Auto.On and g.Chooser == "host" and not g.Pick.host) then return end
    local free, safe = {}, {}
    local sees = CONFIG.AutoUsesBlessing and (g.ShowSafe or not CONFIG.HideCupRoles)
    for i = 1, #cups do
        if not takenBy(g, i) then
            free[#free + 1] = i
            if sees and isHarmless(g.Roles[i]) then safe[#safe + 1] = i end
        end
    end
    local pool = (#safe > 0) and safe or free
    if #pool == 0 then return end
    submitChoice("host", pool[math.random(#pool)])
end

local function awaitPick(g, who)
    local autoBusy = false
    while isLive(g) and not g.Pick[who] do
        if who == "host" and Auto.On and not autoBusy and g.Chooser == "host" then
            autoBusy = true
            task.spawn(function()
                pcall(autoPickHost, g)
                autoBusy = false
            end)
        end
        task.wait(0.05)
    end
    return isLive(g)
end

-- /auto, /auto on, /auto off
local function setAuto(arg)
    local a = string.lower(tostring(arg or ""))
    if a == "on" then
        Auto.On = true
    elseif a == "off" then
        Auto.On = false
    else
        Auto.On = not Auto.On
    end
    if Auto.On then
        notify("Auto mode ON: the script picks Femme's cups for you. Say /auto again to turn it off.")
    else
        notify("Auto mode OFF: you pick your own cups.")
    end
end

-- A player's turn ends when their pick(s) are made, or when the Swap! card replaces the pick.
local function awaitSeatTurn(g, seat)
    local prompted = false
    while isLive(g) and not seat.Done do
        if seat.DoubleFist and seat.Pick and not seat.Pick2 and not prompted then
            prompted = true
            say(tagged(g, seat, MSG.ChooseAnother))
        end
        task.wait(0.05)
    end
    return isLive(g)
end

-- A picked cup shows its true color for a moment, then goes back to pink.
local function revealCup(idx, role)
    local cup = idx and cups[idx]
    if not cup or role == "safe" then return end
    task.spawn(function()
        local flash
        if role == "toxic" then
            paint(cup, COLORS.Purple, PAINT.Toxic)
            flash = CONFIG.FlashTime
        elseif role == "anti" then
            paint(cup, COLORS.Green, PAINT.Neon)
            flash = CONFIG.FlashTime
        elseif role == "card" then
            paint(cup, COLORS.Orange, PAINT.Neon)
            flash = CONFIG.OrangeFlashTime
        elseif role == "trick" then
            paint(cup, COLORS.Black, PAINT.Neon)
            flash = CONFIG.FlashTime
        else
            return
        end
        task.wait(flash)
        paintResting(cup, role)
    end)
end

------------------------------------------------------------------------ CARDS
local function giveRandomCard(seat)
    local total = 0
    for _, id in ipairs(CARD_ORDER) do total = total + CARDS[id].Weight end
    local r = math.random() * total
    for _, id in ipairs(CARD_ORDER) do
        r = r - CARDS[id].Weight
        if r <= 0 then
            seat.Hand[id] = seat.Hand[id] + 1
            return id
        end
    end
    local last = CARD_ORDER[#CARD_ORDER]
    seat.Hand[last] = seat.Hand[last] + 1
    return last
end

local function handText(seat)
    local parts, total = {}, 0
    for _, id in ipairs(CARD_ORDER) do
        local n = seat.Hand[id]
        if n > 0 then
            parts[#parts + 1] = CARDS[id].Name .. " x" .. n
            total = total + n
        end
    end
    if total == 0 then return MSG.NoCards end
    return string.format(MSG.Hand, total, table.concat(parts, ", "))
end

local function cardNames()
    local names = {}
    for _, id in ipairs(CARD_ORDER) do names[#names + 1] = CARDS[id].Name end
    return table.concat(names, ", ")
end

-- Swap! card: Femme is blindfolded, the player touches a cup to move the toxic role onto it
-- (it flashes red), then Femme is unblinded and picks.
local function runSwap(g, seat)
    seat.Hand.swap = seat.Hand.swap - 1

    if g.CheckUsed then
        g.CheckUsed = false
        for i, role in ipairs(g.Roles) do
            if role == "toxic" then paintResting(cups[i], role) end
        end
    end

    setBlind(true)
    say(MSG.SwapUsed)
    beginTurn(g, "swap", seat)
    say(MSG.TouchToxify)

    local t0 = os.clock()
    while isLive(g) and not g.SwapTarget and os.clock() - t0 < CONFIG.SwapTimeout do
        task.wait(0.05)
    end
    if not isLive(g) then
        setBlind(false)
        return
    end

    local target = g.SwapTarget
    g.SwapTarget = nil
    g.Chooser = nil

    if target then
        if g.Roles[target] ~= "toxic" then
            local toxicIdx = {}
            for i, r in ipairs(g.Roles) do
                if r == "toxic" then toxicIdx[#toxicIdx + 1] = i end
            end
            local from = toxicIdx[math.random(#toxicIdx)]
            g.Roles[from], g.Roles[target] = g.Roles[target], g.Roles[from]
        end
        paint(cups[target], COLORS.Red, PAINT.Toxic)
        task.wait(CONFIG.SwapRedTime)
        paintResting(cups[target], "toxic")
        if not CONFIG.HideCupRoles then
            for i, cup in ipairs(cups) do paintRole(cup, g.Roles[i]) end
        end
        refreshSafeHL(g)
    else
        seat.Hand.swap = seat.Hand.swap + 1 -- nobody touched a cup: card goes back to the hand
        say("Swap! timed out. The card is back in your hand.")
    end

    setBlind(false)
    if not isLive(g) then return end

    if target then
        notify("The cups are shuffled. Pick the SAFE cup!")
        if CONFIG.SwapSkipsPick then
            finishSeatPick(g, seat)
            return
        end
    end
    beginTurn(g, "player", seat)
end

local function playCard(g, seat, id)
    local def = CARDS[id]
    if State ~= "Playing" or not isLive(g) then return end
    if (seat.Hand[id] or 0) <= 0 then
        say(tagged(g, seat, "You don't have the " .. def.Name .. " card. Check /hand"))
        return
    end

    -- Cool off! can be played any time, even while another card (like Swap!) is still running.
    local locks = (id ~= "cooloff")
    if locks then
        if g.CardBusy then
            say("One moment - another card is still being played.")
            return
        end
        g.CardBusy = true
    end

    local ok, err = pcall(function()
        if id == "cooloff" then
            if seat.P <= 0 then
                say(tagged(g, seat, "Your meter is already at 0%."))
                return
            end
            seat.Hand.cooloff = seat.Hand.cooloff - 1
            seat.P = math.max(0, seat.P - CONFIG.CoolOffAmount)
            seat.SetBar(seat.P)
            say(tagged(g, seat, string.format(MSG.CoolUsed, CONFIG.CoolOffAmount, seat.P)))
            return
        end

        -- the other cards are played on your own turn, before you pick
        if g.Chooser ~= "player" or g.Turn ~= seat or seat.Done or seat.Pick then
            say("Play that card on your turn, before you pick a cup.")
            return
        end

        if id == "check" then
            if g.CheckUsed then
                say("The toxic cup is already revealed.")
                return
            end
            seat.Hand.check = seat.Hand.check - 1
            g.CheckUsed = true
            say(tagged(g, seat, MSG.CheckUsed))
            for i, role in ipairs(g.Roles) do
                if role == "toxic" then paint(cups[i], COLORS.Red, PAINT.Toxic) end
            end
        elseif id == "doublefist" then
            if seat.DoubleFist then
                say("Double-fist is already active.")
                return
            end
            -- every picker needs a cup of their own: all players + Femme, plus one extra per Double-fist
            local doubles = 0
            for _, s2 in ipairs(g.Seats) do
                if s2.DoubleFist then doubles = doubles + 1 end
            end
            local needed = #g.Seats + 1 + doubles + 1
            if #cups < needed then
                say(string.format("Double-fist needs %d cups.", needed))
                return
            end
            seat.Hand.doublefist = seat.Hand.doublefist - 1
            seat.DoubleFist = true
            say(tagged(g, seat, MSG.DoubleUsed))
        elseif id == "swap" then
            runSwap(g, seat)
        end
    end)

    if locks then g.CardBusy = false end
    if not ok then warn("[DGR] card error: " .. tostring(err)) end
end

------------------------------------------------------------------------ ROUND RESOLUTION
-- how much a toxic cup adds to a meter: depends on the difficulty (and on the black cup's trick)
local function gainFor(g, who)
    local d = g.DiffCfg
    local base = (who == "host") and d.HostGain or d.PlayerGain
    if g.Curse then base = base + CONFIG.BlackCupBonus end
    return base
end

-- returns true when the game is over
local function resolveRound(g)
    -- show what was picked
    for _, seat in ipairs(g.Seats) do
        if seat.Pick then revealCup(seat.Pick, g.Roles[seat.Pick]) end
        if seat.Pick2 then revealCup(seat.Pick2, g.Roles[seat.Pick2]) end
    end
    local hi = g.Pick.host
    local hRole = hi and g.Roles[hi]
    revealCup(hi, hRole)

    if g.CheckUsed then
        task.spawn(function()
            task.wait(CONFIG.FlashTime + 0.5)
            for i, role in ipairs(g.Roles) do
                if role == "toxic" then paintResting(cups[i], role) end
            end
        end)
    end

    -- players (in turn order)
    for _, seat in ipairs(g.Seats) do
        local picks = {}
        if seat.Pick then picks[#picks + 1] = seat.Pick end
        if seat.Pick2 then picks[#picks + 1] = seat.Pick2 end
        local spoke = false
        for _, idx in ipairs(picks) do
            local role = g.Roles[idx]
            if role == "toxic" then
                spoke = true
                seat.P = math.min(100, seat.P + gainFor(g, "player"))
                seat.SetBar(seat.P)
                say(tagged(g, seat, string.format(MSG.Intoxicated, seat.P)))
            elseif role == "anti" then
                spoke = true
                seat.P = math.max(0, seat.P - CONFIG.AntiDrop)
                seat.SetBar(seat.P)
                say(tagged(g, seat, string.format(MSG.Refreshed, seat.P)))
            elseif role == "card" then
                spoke = true
                giveRandomCard(seat)
                say(tagged(g, seat, MSG.EarnedCard))
            elseif role == "trick" then
                spoke = true
                g.CursePending = true
                say(string.format(MSG.BlackPicked, CONFIG.BlackCupBonus))
            end
            if not isLive(g) then return true end
        end
        if #picks > 0 and not spoke then say(tagged(g, seat, MSG.PlayerSafe)) end
        if not isLive(g) then return true end
    end

    -- Femme
    if hRole == "toxic" then
        g.H = math.min(100, g.H + gainFor(g, "host"))
        g.SetHost(g.H)
        if g.H >= CONFIG.Milestone2 then
            -- 50% or more: instead of "blehh" she reacts (with an emote)
            local r = MSG.Femme50Reactions[math.random(#MSG.Femme50Reactions)]
            if g.H < 100 then femmeDo(r.Do) end -- at 100% the game-over animation plays instead
            say(r.Say)
        else
            say(MSG.Blehh[math.random(#MSG.Blehh)])
        end
        say(string.format(MSG.FemmeMeter, g.H))
    elseif hRole == "anti" then
        g.H = math.max(0, g.H - CONFIG.AntiDrop)
        g.SetHost(g.H)
    elseif hRole == "trick" then
        g.CursePending = true
        say(string.format(MSG.BlackPicked, CONFIG.BlackCupBonus))
    end
    if not isLive(g) then return true end

    -- milestones
    if not g.Hit30 and g.H >= CONFIG.Milestone1 then
        g.Hit30 = true
        task.spawn(playEmote, EMOTES.Excited, 3)
        say(MSG.Femme30)
        if g.DiffCfg.Brutal then
            say(MSG.SafeDoubled)
        else
            g.Hard = true
            say(MSG.Hard)
        end
    end
    if not g.Hit50 and g.H >= CONFIG.Milestone2 then
        g.Hit50 = true
        say(MSG.Femme50) -- a list: falls back to the next line if Roblox tags the first
        if g.DiffCfg.Brutal then say(MSG.SafeBoost) end
    end
    if not isLive(g) then return true end

    -- end of game: in 2v1 the players share their fate (either one hitting 100% ends it)
    local pLost, hLost = false, g.H >= 100
    local loser = g.Seats[1]
    for _, seat in ipairs(g.Seats) do
        if seat.P >= 100 then
            pLost = true
            loser = seat
        end
    end
    if not (pLost or hLost) then return false end

    -- leaderboard: auto-updated and saved to the file when a game finishes (every player gets the result)
    for _, seat in ipairs(g.Seats) do
        pcall(recordResult, seat.Player, g.H, hLost and not pLost)
    end

    if pLost and hLost then
        say(MSG.Draw)
    elseif hLost then
        task.spawn(ragdollAndFall)
        say(MSG.HostLose)
    elseif g.H >= 90 then
        task.spawn(headpat, loser.Player)
        say(MSG.Lose90)
    elseif g.H >= 50 then
        task.spawn(playEmote, EMOTES.Excited, 3)
        say(MSG.Lose50)
    else
        say(MSG.Lose30) -- covers 30% and anything below it
    end
    endGame(g)
    return true
end

-- "choose" (1v1) or "Bob, choose" (2v1)
local function chooseLine(g, seat)
    if #g.Seats > 1 then return seat.Name .. ", " .. MSG.Choose end
    return MSG.Choose
end

-- Between rounds: reshuffle, then ask "Lock in or Change?" EVERY time. "change" rerolls the shuffle (light pattern
-- again, new roles) and asks again; "lock in" accepts it. Either player can answer in 2v1.
-- Returns false if the game ended while waiting.
local function shuffleAndConfirm(g)
    say(MSG.Reshuffle)
    shuffleLights(g)
    if not isLive(g) then return false end
    while true do
        g.PreRoles = buildRoles(g)
        g.LockedIn, g.ChangeReq = false, false
        say(MSG.LockPrompt)
        if not isLive(g) then return false end
        g.Confirming = true
        local t0 = os.clock()
        while isLive(g) and not g.LockedIn and not g.ChangeReq do
            if CONFIG.ConfirmTimeout > 0 and os.clock() - t0 > CONFIG.ConfirmTimeout then
                g.LockedIn = true
                say(MSG.ConfirmTimeout)
            end
            task.wait(0.1)
        end
        g.Confirming = false
        if not isLive(g) then return false end
        if g.LockedIn then return true end
        -- change: reroll the shuffle and ask again
        say(MSG.Reshuffle)
        shuffleLights(g)
        if not isLive(g) then return false end
        say(MSG.Finished)
    end
end

local function runGame(g)
    local firstRound = true
    while isLive(g) do
        if not firstRound then
            if not sleepLive(g, CONFIG.ShuffleDelay) then return end
            if not shuffleAndConfirm(g) then return end
        end
        firstRound = false

        newRound(g)
        if not isLive(g) then return end

        -- every player picks in turn (a different cup each), then Femme
        for i, seat in ipairs(g.Seats) do
            beginTurn(g, "player", seat)
            say(chooseLine(g, seat))
            if i == 1 then startAbilities(g) end
            if not awaitSeatTurn(g, seat) then return end
        end

        beginTurn(g, "host")
        if not Auto.On then
            notify("Your turn: say a cup number (1, 2, 3...), left/front/right, or touch a cup.")
        end
        if not awaitPick(g, "host") then return end

        local over = resolveRound(g)
        g.RoundActive = false
        if over then return end
    end
end

------------------------------------------------------------------------ LOBBY FLOW
local function startHosting(arg)
    if Game then
        notify("A game is running. Say /stop first.")
        return
    end
    if string.lower(tostring(arg or "")) == "reset" then
        for i = #cups, 1, -1 do cups[i] = nil end
    end
    pruneCups() -- bricks that were deleted or blown up no longer count
    giveCupTool()
    State = (#cups >= minCups()) and "Ready" or "Setup"
    rebuildSetupHL()
    notify(string.format("Cup tool added. Cups: %d/%d. Tap bricks to make them cups (/host reset clears them all).",
        #cups, CONFIG.CupMax))
end

local function sendWelcome()
    for _, line in ipairs(MSG.Welcome) do say(line) end
    say(MSG.HowTo)
end

local function startLobby(player)
    removeTool("cup")
    clearHL("setup")
    Game = newGame(player)
    if Mode.TwoVOne then
        State = "Waiting"
        say(MSG.WaitSecond)
    else
        State = "Lobby"
        sendWelcome()
    end
end

-- 2v1: the second player joins with /play
local function joinSecond(g, player)
    if State ~= "Waiting" or #g.Seats >= 2 or seatOf(g, player) then return end
    State = "Lobby"
    g.Seats[2] = newSeat(player, 2)
    sendWelcome()
end

local rulesBusy = false
local rulesSeen = {}

-- the chat lines of one rules page; the first line gets "TITLE (page/total): " in front
local function pageLines(n)
    local p = MSG.RulePages[n]
    local out = {}
    for i, line in ipairs(p.Lines) do
        if i == 1 then
            out[#out + 1] = string.format("%s (%d/%d): %s", p.Title, n, #MSG.RulePages, line)
        else
            out[#out + 1] = line
        end
    end
    return out
end

local function sendRulesPage(player, page)
    if rulesBusy then return end
    local total = #MSG.RulePages
    if page < 1 or page > total then
        say(string.format("There are %d pages. Use /page 1 to /page %d.", total, total))
        return
    end
    rulesBusy = true
    rulesSeen[player.UserId] = page
    for _, line in ipairs(pageLines(page)) do say(line) end
    if page < total then
        say(string.format(MSG.RulesMore, page + 1))
    else
        say(MSG.RulesEnd)
    end
    rulesBusy = false
end

-- /rules all: every page in a row
local function sendAllRules(player)
    if rulesBusy then return end
    rulesBusy = true
    rulesSeen[player.UserId] = #MSG.RulePages
    for n = 1, #MSG.RulePages do
        for _, line in ipairs(pageLines(n)) do say(line) end
    end
    say(MSG.RulesEnd)
    rulesBusy = false
end

local lastCmd = {}
local function cooledDown(word)
    local now = os.clock()
    if lastCmd[word] and now - lastCmd[word] < CONFIG.CmdCooldown then return false end
    lastCmd[word] = now
    return true
end

-- /2v1 (host): two players drink with Femme. /2v1, /2v1 on, /2v1 off
local function setTwoVOne(arg)
    if Game then
        notify("Finish or /stop the current game first, then switch the mode.")
        return
    end
    local a = string.lower(tostring(arg or ""))
    if a == "on" then
        Mode.TwoVOne = true
    elseif a == "off" then
        Mode.TwoVOne = false
    else
        Mode.TwoVOne = not Mode.TwoVOne
    end
    if State == "Setup" or State == "Ready" then
        State = (#cups >= minCups()) and "Ready" or "Setup"
    end
    if Mode.TwoVOne then
        notify("2v1 mode ON: needs 3+ cups. Two players say /play to drink with Femme.")
    else
        notify("2v1 mode OFF: back to one player vs Femme.")
    end
end

local function meterLine(g)
    local parts = { string.format("Femme: %d%%", g.H) }
    for _, seat in ipairs(g.Seats) do
        parts[#parts + 1] = string.format("%s: %d%%", seat.Name, seat.P)
    end
    return string.format(MSG.Meters, table.concat(parts, " | "))
end

-- /meters, /hand and /cardinfo can be used by you and by the players
local function handleShared(word, arg, player)
    local g = Game
    if word == "meters" then
        if g and cooledDown("meters") then say(meterLine(g)) end
        return true
    elseif word == "hand" then
        if g and cooledDown("hand") then
            local mine = seatOf(g, player)
            if mine then
                say(tagged(g, mine, handText(mine)))
            else
                for _, seat in ipairs(g.Seats) do
                    if #g.Seats > 1 then
                        say(seat.Name .. " - " .. handText(seat))
                    else
                        say(handText(seat))
                    end
                end
            end
        end
        return true
    elseif word == "cardinfo" then
        if not cooledDown("cardinfo") then return true end
        local id = cardKey(arg)
        if not id then
            say("Cards: " .. cardNames() .. ". Use /cardinfo (card) for details.")
        else
            local def = CARDS[id]
            for i, line in ipairs(def.Info) do
                if i == 1 then say(def.Name .. ": " .. line) else say(line) end
            end
        end
        return true
    end
    return false
end

local function handleChat(player, text)
    local cmd = normalize(text)
    if cmd == "" then return end
    local word, arg = string.match(cmd, "^(%S+)%s*(.*)$")
    local g = Game

    -- leaderboard (host and players): /leaderboard, then the same person says "top 8" or "mine"
    if word == "leaderboard" then
        if (player == LocalPlayer or State ~= "Idle") and cooledDown("leaderboard") then
            lbPending[player.UserId] = os.clock()
            say(MSG.LbAsk)
            say(MSG.LbHow)
        end
        return
    end
    local asked = lbPending[player.UserId]
    if asked then
        if os.clock() - asked > CONFIG.LeaderboardWindow then
            lbPending[player.UserId] = nil
        else
            local pick = lbChoice(cmd)
            if pick then
                lbPending[player.UserId] = nil
                if pick == "top" then sendTop8() else sendMine(player) end
                return
            end
        end
    end

    -- you (the host)
    if player == LocalPlayer then
        if word == "host" then
            startHosting(arg)
        elseif word == "stop" then
            abortGame("Game stopped.")
        elseif word == "auto" then
            setAuto(arg)
        elseif word == "go" then
            hostGo()
        elseif word == "2v1" then
            setTwoVOne(arg)
        elseif handleShared(word, arg, player) then
            return
        elseif g and g.Chooser == "host" then
            local k = choiceIndex(cmd)
            if k then submitChoice("host", g.Order[k]) end
        end
        return
    end

    if State == "Idle" then return end

    if word == "rules" then
        if arg == "all" then
            sendAllRules(player)
        else
            sendRulesPage(player, 1)
        end
        return
    end
    if word == "page" then
        local n = tonumber(arg)
        if not n then n = (rulesSeen[player.UserId] or 0) + 1 end
        sendRulesPage(player, math.floor(n))
        return
    end
    if word == "play" then
        if State == "Ready" then
            startLobby(player)
        elseif State == "Waiting" then
            if g then joinSecond(g, player) end
        elseif State == "Setup" then
            notify(player.DisplayName .. " wants to play, but your cups aren't set yet (need " .. minCups() .. ").")
        end
        return
    end
    if handleShared(word, arg, player) then return end

    local seat = seatOf(g, player)
    if not seat then return end

    if word == "draw" then
        local id = cardKey(arg)
        if id then
            playCard(g, seat, id)
        elseif cooledDown("draw") then
            say("Which card? " .. cardNames() .. ". Example: /draw cool off!")
        end
    elseif word == "start" and State == "Lobby" then
        State = "Difficulty"
        say(MSG.ChooseDifficulty) -- a list: falls back to the next line if Roblox tags the first
    elseif (word == "lock" or word == "lockin") and g.Confirming then
        g.LockedIn = true -- between rounds: accepts the next shuffle
    elseif (word == "lock" or word == "lockin") and State == "Confirm" then
        State = "Playing"
        buildGui(g)
        task.spawn(function()
            local ok, err = pcall(runGame, g)
            if not ok then
                warn("[DGR] " .. tostring(err))
                notify("Game error: " .. tostring(err))
                if isLive(g) then endGame(g) end
            end
        end)
    elseif word == "change" and g.Confirming then
        g.ChangeReq = true -- between rounds: rerolls the next shuffle
    elseif word == "change" and State == "Confirm" then
        State = "Shuffling"
        say(MSG.Reshuffle)
        shuffleLights(g)
        if not isLive(g) then return end
        g.PreRoles = buildRoles(g)
        say(MSG.Finished)
        if not isLive(g) then return end
        State = "Confirm"
        say(MSG.LockPrompt)
    elseif State == "Difficulty" then
        local key = difficultyKey(cmd)
        if key then chooseDifficulty(g, key) end
    elseif g.Chooser == "player" or g.Chooser == "swap" then
        if g.Turn == seat then
            local k = choiceIndex(cmd)
            if k then submitChoice(g.Chooser, g.Order[k]) end
        end
    end
end

------------------------------------------------------------------------ INTRO + FEMME TITLE
-- The intro (decal + title + "created by") shows when the script loads. The animated "Femme Soule" title hovers
-- above the head of the account named in CONFIG.TitleAccount (like a Roblox name tag), with a decal on top that
-- changes at random every few seconds. Nobody else gets it, not even whoever is running the script.
-- NOTE: these GUIs are made on YOUR screen, so only you see them (Roblox doesn't send client-made GUIs to others).
local ContentProvider = game:GetService("ContentProvider")

local Deco = { dead = false, intro = nil, title = nil }

-- A decal id is not an image id. GetObjects gives us the Decal, and its Texture is the real image to show.
-- Until that is resolved (or if GetObjects isn't available) the decal id is used directly.
local decalImages = {} -- decal id -> image to show (filled in the background)

local function decalImage(id)
    return decalImages[id] or ("rbxassetid://" .. tostring(id))
end

local function resolveDecals()
    local ids = { CONFIG.IntroDecal }
    for _, id in ipairs(CONFIG.Decals) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        if Deco.dead then return end
        if not decalImages[id] then
            local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(id)) end)
            if ok and type(objs) == "table" then
                local d = objs[1]
                if d and d:IsA("Decal") and d.Texture ~= "" then
                    decalImages[id] = d.Texture
                end
            end
        end
    end
    -- warm the cache so the swaps don't flicker
    pcall(function()
        local list = {}
        for _, id in ipairs(ids) do
            local l = Instance.new("ImageLabel")
            l.Image = decalImage(id)
            list[#list + 1] = l
        end
        ContentProvider:PreloadAsync(list)
        for _, l in ipairs(list) do l:Destroy() end
    end)
end

-- pink -> lilac -> sky blue -> lilac -> pink (loops smoothly when the offset slides)
local function themeSequence()
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 152, 220)),
        ColorSequenceKeypoint.new(0.25, Color3.fromRGB(205, 150, 255)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 205, 255)),
        ColorSequenceKeypoint.new(0.75, Color3.fromRGB(205, 150, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 152, 220)),
    })
end

local function playIntro()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
    local side = math.clamp(math.floor(math.min(vp.X, vp.Y) * 0.42), 120, 300)
    local titleSize = math.clamp(math.floor(vp.X * 0.06), 22, 44)

    local gui = Instance.new("ScreenGui")
    gui.Name = "DGR_Intro"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 900
    gui.Parent = pg
    Deco.intro = gui

    -- everything lives in a CanvasGroup so the whole intro can fade in and out at once
    local root = Instance.new("CanvasGroup")
    root.Size = UDim2.fromScale(1, 1)
    root.BackgroundTransparency = 1
    root.GroupTransparency = 1
    root.Parent = gui

    local bg = Instance.new("Frame")
    bg.Size = UDim2.fromScale(1, 1)
    bg.BackgroundColor3 = Color3.new(1, 1, 1)
    bg.BorderSizePixel = 0
    bg.Parent = root
    local bgGrad = Instance.new("UIGradient")
    bgGrad.Color = ColorSequence.new(Color3.fromRGB(38, 10, 56), Color3.fromRGB(10, 6, 24))
    bgGrad.Rotation = 90
    bgGrad.Parent = bg

    local box = Instance.new("Frame")
    box.AnchorPoint = Vector2.new(0.5, 0.5)
    box.Position = UDim2.fromScale(0.5, 0.46)
    box.Size = UDim2.new(0.92, 0, 0, side + titleSize + 40)
    box.BackgroundTransparency = 1
    box.Parent = root
    local list = Instance.new("UIListLayout")
    list.FillDirection = Enum.FillDirection.Vertical
    list.HorizontalAlignment = Enum.HorizontalAlignment.Center
    list.VerticalAlignment = Enum.VerticalAlignment.Center
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 16)
    list.Parent = box

    -- the decal
    local img = Instance.new("ImageLabel")
    img.LayoutOrder = 1
    img.Size = UDim2.fromOffset(side, side)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    img.Image = decalImage(CONFIG.IntroDecal)
    img.Parent = box
    local ic = Instance.new("UICorner")
    ic.CornerRadius = UDim.new(0, 18)
    ic.Parent = img
    local istroke = Instance.new("UIStroke")
    istroke.Color = Color3.fromRGB(255, 152, 220)
    istroke.Thickness = 2
    istroke.Parent = img
    local iscale = Instance.new("UIScale")
    iscale.Scale = 0.6
    iscale.Parent = img

    -- the title
    local title = Instance.new("TextLabel")
    title.LayoutOrder = 2
    title.Size = UDim2.new(1, 0, 0, titleSize + 8)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBlack
    title.TextScaled = true
    title.TextColor3 = Color3.new(1, 1, 1)
    title.Text = CONFIG.IntroTitle
    title.Parent = box
    local tcon = Instance.new("UITextSizeConstraint")
    tcon.MaxTextSize = titleSize
    tcon.Parent = title
    local tg = Instance.new("UIGradient")
    tg.Color = themeSequence()
    tg.Parent = title
    local ts = Instance.new("UIStroke")
    ts.Color = Color3.fromRGB(70, 20, 90)
    ts.Thickness = 2
    ts.Parent = title

    -- small text at the bottom of the screen
    local credit = Instance.new("TextLabel")
    credit.AnchorPoint = Vector2.new(0.5, 1)
    credit.Position = UDim2.new(0.5, 0, 1, -16)
    credit.Size = UDim2.new(0.9, 0, 0, 18)
    credit.BackgroundTransparency = 1
    credit.Font = Enum.Font.GothamMedium
    credit.TextSize = 13
    credit.TextColor3 = Color3.fromRGB(255, 152, 220)
    credit.TextTransparency = 0.1
    credit.Text = CONFIG.CreditText
    credit.Parent = root

    -- once the decal is resolved to its image, swap it in
    task.spawn(function()
        local t1 = os.clock()
        while not decalImages[CONFIG.IntroDecal] and os.clock() - t1 < 3 and not Deco.dead do task.wait(0.1) end
        if decalImages[CONFIG.IntroDecal] and img.Parent then img.Image = decalImages[CONFIG.IntroDecal] end
    end)

    TweenService:Create(root, TweenInfo.new(0.7, Enum.EasingStyle.Sine), { GroupTransparency = 0 }):Play()
    TweenService:Create(iscale, TweenInfo.new(0.9, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

    local skip = false
    local skipConn = UserInputService.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            skip = true
        end
    end)

    local t0 = os.clock()
    while not Deco.dead and gui.Parent do
        local t = os.clock() - t0
        if t >= CONFIG.IntroTime or (skip and t > 0.8) then break end
        img.Rotation = 3 * math.sin(t * 1.6)
        if t > 1 then iscale.Scale = 1 + 0.03 * math.sin(t * 2.4) end
        tg.Offset = Vector2.new(0.5 * math.sin(t * 1.6), 0)
        ts.Thickness = 1.6 + 0.8 * (0.5 + 0.5 * math.sin(t * 3))
        istroke.Color = Color3.fromHSV(0.85 + 0.06 * math.sin(t * 2), 0.55, 1)
        RunService.Heartbeat:Wait()
    end
    skipConn:Disconnect()
    if not Deco.dead and gui.Parent then
        TweenService:Create(root, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { GroupTransparency = 1 }):Play()
        task.wait(0.65)
    end
    pcall(function() gui:Destroy() end)
    if Deco.intro == gui then Deco.intro = nil end
end

-- The "Femme Soule" title: a small name-tag style BillboardGui above the head of CONFIG.TitleAccount.
-- Animations: hovering, a swaying decal that "pops" every time it changes, shimmering theme colors,
-- a pulsing glow outline and little sparkles rising around the text.
local function buildTitle(char)
    if Deco.dead or not CONFIG.TitleEnabled then return end
    local head = char:WaitForChild("Head", 5)
    if not head or Deco.dead then return end
    if Deco.title then pcall(function() Deco.title:Destroy() end) end

    local decals = CONFIG.Decals
    if #decals == 0 then decals = { CONFIG.IntroDecal } end

    local gui = Instance.new("BillboardGui")
    gui.Name = "DGR_Title"
    gui.Adornee = head
    gui.Size = UDim2.fromOffset(190, 128)
    gui.StudsOffset = Vector3.new(0, CONFIG.TitleHeight, 0)
    gui.AlwaysOnTop = false
    gui.LightInfluence = 0
    gui.MaxDistance = 150
    gui.Parent = head
    Deco.title = gui

    local holder = Instance.new("Frame")
    holder.Size = UDim2.fromScale(1, 1)
    holder.BackgroundTransparency = 1
    holder.Parent = gui

    -- the decal on top of the title
    local current = decals[math.random(#decals)]
    local img = Instance.new("ImageLabel")
    img.AnchorPoint = Vector2.new(0.5, 0)
    img.Position = UDim2.new(0.5, 0, 0, 2)
    img.Size = UDim2.fromOffset(72, 72)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Fit
    img.Image = decalImage(current)
    img.Parent = holder
    local ic = Instance.new("UICorner")
    ic.CornerRadius = UDim.new(0, 12)
    ic.Parent = img
    local istroke = Instance.new("UIStroke")
    istroke.Color = Color3.fromRGB(255, 152, 220)
    istroke.Thickness = 1.5
    istroke.Parent = img
    local iscale = Instance.new("UIScale")
    iscale.Parent = img

    -- the title text
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Position = UDim2.new(0.5, 0, 0, 78)
    label.Size = UDim2.new(1, 0, 0, 30)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    label.TextSize = 22
    label.TextColor3 = Color3.new(1, 1, 1)
    label.Text = CONFIG.TitleText
    label.Parent = holder
    local lg = Instance.new("UIGradient")
    lg.Color = themeSequence()
    lg.Parent = label
    local ls = Instance.new("UIStroke")
    ls.Color = Color3.fromRGB(70, 20, 90)
    ls.Thickness = 1.5
    ls.Parent = label

    -- sparkles (little diamonds) that float up and fade around the title
    local sparks = {}
    local sparkColors = { Color3.fromRGB(255, 152, 220), Color3.fromRGB(205, 150, 255), Color3.fromRGB(130, 205, 255) }
    for i = 1, 6 do
        local f = Instance.new("Frame")
        local size = 5 + (i % 3) * 2
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Size = UDim2.fromOffset(size, size)
        f.BackgroundColor3 = sparkColors[(i % 3) + 1]
        f.BorderSizePixel = 0
        f.BackgroundTransparency = 1
        f.Rotation = 45
        f.Parent = holder
        sparks[i] = { f = f, x = 0.1 + 0.8 * (i - 1) / 5, speed = 0.3 + 0.08 * (i % 3), phase = i / 6 }
    end

    local function alive()
        return gui.Parent ~= nil and not Deco.dead
    end
    local swapT = -10

    -- the decal changes at random every DecalSwapMin..DecalSwapMax seconds (never to the same one twice in a row)
    task.spawn(function()
        while alive() do
            local waitT = CONFIG.DecalSwapMin + math.random() * math.max(0, CONFIG.DecalSwapMax - CONFIG.DecalSwapMin)
            local w0 = os.clock()
            while alive() and os.clock() - w0 < waitT do task.wait(0.1) end
            if not alive() then break end
            local nextId = current
            if #decals > 1 then
                for _ = 1, 20 do
                    nextId = decals[math.random(#decals)]
                    if nextId ~= current then break end
                end
            end
            TweenService:Create(img, TweenInfo.new(0.22), { ImageTransparency = 1 }):Play()
            task.wait(0.25)
            if not alive() then break end
            current = nextId
            img.Image = decalImage(current)
            swapT = os.clock()
            TweenService:Create(img, TweenInfo.new(0.22), { ImageTransparency = 0 }):Play()
        end
    end)

    -- the animation loop
    task.spawn(function()
        local t0 = os.clock()
        while alive() do
            local t = os.clock() - t0
            gui.StudsOffset = Vector3.new(0, CONFIG.TitleHeight + 0.22 * math.sin(t * 2.1), 0) -- hovering
            local bump = math.max(0, 1 - (os.clock() - swapT) / 0.45)                         -- pop after a swap
            img.Rotation = 5 * math.sin(t * 1.7)
            iscale.Scale = 1 + 0.05 * math.sin(t * 2.6) + 0.18 * bump * bump
            istroke.Color = Color3.fromHSV(0.85 + 0.06 * math.sin(t * 2), 0.55, 1)
            lg.Offset = Vector2.new(0.5 * math.sin(t * 1.6), 0)                                -- shimmering colors
            ls.Thickness = 1.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 3.2))                         -- glow pulse
            label.Rotation = 1.5 * math.sin(t * 1.3)
            for _, sp in ipairs(sparks) do
                local ph = (t * sp.speed + sp.phase) % 1
                sp.f.Position = UDim2.new(sp.x, 0, 0, 108 - ph * 74)
                sp.f.BackgroundTransparency = 1 - math.sin(ph * math.pi) * 0.9
                sp.f.Rotation = 45 + ph * 120
            end
            RunService.Heartbeat:Wait()
        end
    end)
end

local function startDecor()
    task.spawn(function() pcall(resolveDecals) end)
    if CONFIG.IntroEnabled then
        task.spawn(function()
            local ok, err = pcall(playIntro)
            if not ok then warn("[DGR] intro failed: " .. tostring(err)) end
        end)
    end
    if CONFIG.TitleEnabled then
        -- only the account named in CONFIG.TitleAccount gets the title (it follows them when they join or respawn)
        local wanted = string.lower(CONFIG.TitleAccount)
        local function attach(char)
            task.spawn(function()
                local ok, err = pcall(buildTitle, char)
                if not ok then warn("[DGR] title failed: " .. tostring(err)) end
            end)
        end
        local function hookTarget(p)
            if string.lower(p.Name) ~= wanted then return end
            if p.Character then attach(p.Character) end
            conns[#conns + 1] = p.CharacterAdded:Connect(attach)
        end
        for _, p in ipairs(Players:GetPlayers()) do hookTarget(p) end
        conns[#conns + 1] = Players.PlayerAdded:Connect(hookTarget)
    end
end

local function decorCleanup()
    Deco.dead = true
    if Deco.intro then pcall(function() Deco.intro:Destroy() end) end
    if Deco.title then pcall(function() Deco.title:Destroy() end) end
end

------------------------------------------------------------------------ HOOKS
local seen = {}
local function onChat(player, text)
    local key = player.UserId .. ":" .. tostring(text)
    local now = os.clock()
    if seen[key] and now - seen[key] < 0.8 then return end
    seen[key] = now
    task.spawn(handleChat, player, text)
end

local function hookPlayer(p)
    conns[#conns + 1] = p.Chatted:Connect(function(m) onChat(p, m) end)
end
for _, p in ipairs(Players:GetPlayers()) do hookPlayer(p) end
conns[#conns + 1] = Players.PlayerAdded:Connect(hookPlayer)

local function hookChannel(ch)
    if not ch:IsA("TextChannel") then return end
    conns[#conns + 1] = ch.MessageReceived:Connect(function(m)
        local src = m.TextSource
        if not src then return end
        local p = Players:GetPlayerByUserId(src.UserId)
        if p == LocalPlayer then noteEcho(m.Text) end
        if p then onChat(p, m.Text) end
    end)
end
pcall(function()
    if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
        local channels = TextChatService:WaitForChild("TextChannels", 5)
        if channels then
            for _, ch in ipairs(channels:GetChildren()) do hookChannel(ch) end
            conns[#conns + 1] = channels.ChildAdded:Connect(hookChannel)
        end
    end
end)

conns[#conns + 1] = Players.PlayerRemoving:Connect(function(p)
    if Game and seatOf(Game, p) then abortGame(p.DisplayName .. " left. Game ended.") end
end)

conns[#conns + 1] = LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    if wantCup then giveCupTool() end
    if State == "ExtraCups" and Game then giveExtraCupTool() end
end)

-- touch-to-pick (polls every 0.1s)
local acc = 0
local pruneAcc = 0
conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
    -- twice a second: forget cups whose brick was deleted or blown up
    pruneAcc = pruneAcc + dt
    if pruneAcc >= 0.5 then
        pruneAcc = 0
        local okCheck, errCheck = pcall(checkCups)
        if not okCheck then warn("[DGR] cup check failed: " .. tostring(errCheck)) end
    end
    acc = acc + dt
    if acc < 0.1 then return end
    acc = 0
    local g = Game
    if not (g and g.Alive and g.Chooser) then return end
    local who = g.Chooser
    local char = charOf(g, who)
    if not char then return end
    for i, cup in ipairs(cups) do
        -- cups already picked this round can't be picked again (the swap card can touch any cup)
        if who == "swap" or not takenBy(g, i) then
            if isTouching(cup, char) then
                if not g.Baseline[i] then
                    submitChoice(who, i)
                    return
                end
            else
                g.Baseline[i] = nil
            end
        end
    end
end)

env.DGR_Cleanup = function()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    if Game then
        Game.Alive = false
        if Game.Gui then pcall(function() Game.Gui:Destroy() end) end
    end
    setBlind(false)
    if helpGui then pcall(function() helpGui:Destroy() end) end
    removeTool("cup")
    removeTool("swap")
    removeTool("extra")
    decorCleanup()
    for k in pairs(HL) do clearHL(k) end
    env.DGR_Cleanup = nil
end

lbLoad()
buildHelpGui()
startDecor()
notify("Loaded. Say /host to get the cup tool, /auto for auto mode. Tap the pink ? button for commands.")
