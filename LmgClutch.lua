-- auto lmg: water bucket clutch 

local CONFIG = {
	MIN_FALL_BLOCKS = 8, -- only clutch falls this high or higher
	PLACE_AT_BLOCKS = 4, -- place water at least this close to the ground
	MAX_PLACE_BLOCKS = 5, -- never place from higher than this
	WATER_SLOT = 9,      -- hotbar slot (1-9) holding your water bucket
	RETURN_SLOT = 1,     -- slot to switch back to afterwards
}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local VIM = game:GetService("VirtualInputManager")
local Remotes = game:GetService("ReplicatedStorage").GameShared.Remotes
local Action = Remotes.Action
local player = Players.LocalPlayer

local env = getgenv()
env.AutoLMG = env.AutoLMG or { k = 0 }
local S = env.AutoLMG
if S.connection then S.connection:Disconnect() end

local function notify(text)
	print("[auto lmg] " .. text)
	pcall(function()
		StarterGui:SetCore("SendNotification", { Title = "auto lmg", Text = text, Duration = 5 })
	end)
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	params.RespectCanCollide = true
	return params
end

local BLOCK = 3 -- studs per block
S.onPlace = function() end -- disables setup left over from version 1

-- Watches the game's own remotes to keep the k counter in sync
if not S.hooked then
	S.hooked = true
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if not checkcaller() and getnamecallmethod() == "FireServer" and self.Parent == Remotes then
			local msg = ...
			if type(msg) == "table" and type(msg.k) == "number" then
				S.k = msg.k
			end
		end
		return old(self, ...)
	end))
end

local function useBucket(item, cell)
	S.k = S.k + 1
	local msg = {
		a = "use",
		item = item,
		cell = cell,
		look = Vector3.new(0, -1, 0),
		hand = "main",
		k = S.k,
	}
	if item == "water_bucket" then
		msg.normal = Vector3.new(0, 1, 0)
		msg.hitY = 1
	end
	Action:FireServer(msg)
end

local KEYS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }

local function selectSlot(slot)
	local key = Enum.KeyCode[KEYS[slot]]
	VIM:SendKeyEvent(true, key, false, game)
	task.wait()
	VIM:SendKeyEvent(false, key, false, game)
end

-- Highest ground under the center and corners of your character
local OFFSETS = {
	Vector3.new(0, 0, 0),
	Vector3.new(0.9, 0, 0.9), Vector3.new(-0.9, 0, 0.9),
	Vector3.new(0.9, 0, -0.9), Vector3.new(-0.9, 0, -0.9),
}

local function groundBelow(position)
	local params = rayParams()
	local best
	for _, offset in ipairs(OFFSETS) do
		local hit = workspace:Raycast(position + offset, Vector3.new(0, -2000, 0), params)
		if hit and (not best or hit.Position.Y > best.Position.Y) then
			best = hit
		end
	end
	return best
end

local lastY, peak
local stage = 0 -- 0 = watching, 1 = bucket equipped, 2 = water placed

S.connection = RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (S.k > 0 and root and hum and hum.Health > 0) then
		lastY, peak = nil, nil
		if stage == 1 then stage = 0 end
		return
	end

	local position = root.Position
	local speed = lastY and (position.Y - lastY) / dt or 0
	lastY = position.Y

	local ground = groundBelow(position)
	if not ground then return end

	local legs = hum.RigType == Enum.HumanoidRigType.R6 and 3 or hum.HipHeight + root.Size.Y / 2
	local feet = position.Y - legs
	local distance = feet - ground.Position.Y

	-- on the ground or going up: restart the fall measurement
	if distance < 1 or speed > 2 then
		peak = feet
		if stage == 1 then
			stage = 0
			task.spawn(selectSlot, CONFIG.RETURN_SLOT)
		end
		return
	end
	peak = math.max(peak or feet, feet)

	local fallBlocks = (peak - ground.Position.Y) / BLOCK

	if stage == 0 and speed < -10 and fallBlocks >= CONFIG.MIN_FALL_BLOCKS then
		stage = 1
		task.spawn(selectSlot, CONFIG.WATER_SLOT)
	elseif stage == 1 then
		-- place earlier when falling fast or lagging
		local fallSpeed = math.max(-speed, -root.AssemblyLinearVelocity.Y, 0)
		local lead = fallSpeed * (player:GetNetworkPing() * 2 + 0.1)
		local placeAt = math.max(CONFIG.PLACE_AT_BLOCKS * BLOCK, math.min(lead, CONFIG.MAX_PLACE_BLOCKS * BLOCK))
		if distance > placeAt then return end
		stage = 2
		local p = ground.Position
		local cell = Vector3.new(
			math.floor(p.X / BLOCK),
			math.floor(p.Y / BLOCK + 0.5), -- the space on top of the ground
			math.floor(p.Z / BLOCK)
		)
		print("[auto lmg] clutch at", cell, "blocks above ground:", distance / BLOCK)
		useBucket("water_bucket", cell)

		-- pick the water back up after landing
		task.delay(0.8, function()
			useBucket("bucket", cell)
			task.wait(0.2)
			selectSlot(CONFIG.RETURN_SLOT)
			stage = 0
		end)
	end
end)

if S.k > 0 then
	notify("Ready!")
else
	notify("Running! Place or break any block once")
end
