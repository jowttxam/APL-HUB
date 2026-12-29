-- Anime Pixel Legend [APL] auto-farm script
-- Revised startup, error reporting, and loop safety.
-- Requires the matching Roblox project and its own modules/remotes.

-- Visual startup diagnostics. Test only in a project you own or are authorized to test.
local fatalReport
local function main()
local statusGui, statusText, goalTitle, goalText, teamText, metricsText, stopButton
local running = true
local stopCurrent

local function report(kind, ...)
	local pieces = {}
	for i = 1, select("#", ...) do
		pieces[i] = tostring(select(i, ...))
	end
	local message = table.concat(pieces, " ")
	if kind == "ERROR" then
		warn("[APL] " .. message)
	else
		print("[APL] " .. message)
	end
	if statusText then
		statusText.Text = kind .. " | " .. message
	end
end

fatalReport = report
report("START", "Script execution began")
local players = game:GetService("Players")
local deadline = os.clock() + 15
while not players.LocalPlayer and os.clock() < deadline do task.wait(0.1) end
local player = players.LocalPlayer
if not player then
	report("ERROR", "LocalPlayer is unavailable")
	return
end
local playerGui = player:WaitForChild("PlayerGui", 15)
if not playerGui then
	report("ERROR", "PlayerGui is unavailable")
	return
end

local oldGui = playerGui:FindFirstChild("APLStatusDebug")
if oldGui then oldGui:Destroy() end
statusGui = Instance.new("ScreenGui")
statusGui.Name = "APLStatusDebug"
statusGui.ResetOnSpawn = false
statusGui.DisplayOrder = 25
statusGui.Parent = playerGui

local WHITE = Color3.fromRGB(245, 245, 245)
local BLACK = Color3.fromRGB(15, 15, 15)
local GREY = Color3.fromRGB(155, 155, 155)
local EDGE = Color3.fromRGB(65, 65, 65)
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 12)
panel.Size = UDim2.new(0.90, 0, 0, 260)
panel.BackgroundColor3 = BLACK
panel.BorderSizePixel = 1
panel.BorderColor3 = WHITE
panel.Parent = statusGui
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(430, 260)
limit.Parent = panel

local stripe = Instance.new("Frame")
stripe.Size = UDim2.new(1, 0, 0, 3)
stripe.BackgroundColor3 = WHITE
stripe.BorderSizePixel = 0
stripe.Parent = panel

local header = Instance.new("Frame")
header.Position = UDim2.new(0, 0, 0, 3)
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundTransparency = 1
header.Active = true
header.Parent = panel

local content = Instance.new("Frame")
content.Position = UDim2.new(0, 0, 0, 41)
content.Size = UDim2.new(1, 0, 0, 219)
content.BackgroundTransparency = 1
content.Parent = panel

local function makeLabel(parent, x, y, h, size, color)
	local t = Instance.new("TextLabel")
	t.Position = UDim2.new(0, x, 0, y)
	t.Size = UDim2.new(1, -x * 2, 0, h)
	t.BackgroundTransparency = 1
	t.TextWrapped = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.TextColor3 = color or WHITE
	t.Font = Enum.Font.Gotham
	t.TextSize = size
	t.Parent = parent
	return t
end
local title = makeLabel(header, 12, 0, 38, 17)
title.Size = UDim2.new(1, -64, 0, 38)
title.Font = Enum.Font.GothamBold
title.Text = "APL   /   META"
title.Active = true

local function makeButton(parent, text, position, size)
	local b = Instance.new("TextButton")
	b.Position = position
	b.Size = size
	b.BackgroundColor3 = WHITE
	b.BorderSizePixel = 0
	b.Text = text
	b.TextColor3 = BLACK
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.Parent = parent
	return b
end

local toggleButton = makeButton(header, "-", UDim2.new(1, -40, 0, 6), UDim2.new(0, 30, 0, 26))
local collapsed = false
toggleButton.Activated:Connect(function()
	collapsed = not collapsed
	content.Visible = not collapsed
	panel.Size = UDim2.new(0.90, 0, 0, collapsed and 41 or 260)
	toggleButton.Text = collapsed and "+" or "-"
end)

local divider = Instance.new("Frame")
divider.Size = UDim2.new(1, 0, 0, 1)
divider.BackgroundColor3 = EDGE
divider.BorderSizePixel = 0
divider.Parent = content

statusText = makeLabel(content, 12, 5, 32, 12, GREY)
statusText.Text = "Loading..."
local goalBox = Instance.new("Frame")
goalBox.Position = UDim2.new(0, 12, 0, 41)
goalBox.Size = UDim2.new(1, -24, 0, 77)
goalBox.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
goalBox.BorderSizePixel = 1
goalBox.BorderColor3 = WHITE
goalBox.Parent = content
goalTitle = makeLabel(goalBox, 10, 3, 20, 12, GREY)
goalTitle.Font = Enum.Font.GothamBold
goalTitle.Text = "NEXT GOAL"
goalText = makeLabel(goalBox, 10, 24, 49, 14)
goalText.Text = "Waiting for roster..."
goalText.Font = Enum.Font.GothamBold
teamText = makeLabel(content, 12, 122, 50, 12, WHITE)
teamText.Text = "TEAM  /  Loading..."
metricsText = makeLabel(content, 12, 177, 30, 12, GREY)
metricsText.Size = UDim2.new(1, -96, 0, 30)
metricsText.Text = "Gems  -   |   Power  -"

stopButton = makeButton(content, "STOP", UDim2.new(1, -72, 0, 180), UDim2.new(0, 60, 0, 28))
stopButton.Activated:Connect(function()
	running = false
	if stopCurrent then stopCurrent() end
	report("STOPPED", "Stopped by user")
end)

-- Drag by the title bar using mouse or touch; the collapse button is separate.
local inputService = game:GetService("UserInputService")
local dragOrigin, dragPosition, dragTouch
local function beginDrag(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragOrigin = input.Position
		dragPosition = panel.Position
		dragTouch = input
	end
end
header.InputBegan:Connect(beginDrag)
title.InputBegan:Connect(beginDrag)
local dragConnection = inputService.InputChanged:Connect(function(input)
	if not dragOrigin or not dragTouch then return end
	if (dragTouch.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseMovement)
		or (dragTouch.UserInputType == Enum.UserInputType.Touch and input == dragTouch) then
		local delta = input.Position - dragOrigin
		panel.Position = UDim2.new(dragPosition.X.Scale, dragPosition.X.Offset + delta.X,
			dragPosition.Y.Scale, dragPosition.Y.Offset + delta.Y)
	end
end)
local releaseConnection = inputService.InputEnded:Connect(function(input)
	if input == dragTouch or (dragTouch and dragTouch.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseButton1) then
		dragOrigin, dragPosition, dragTouch = nil, nil, nil
	end
end)
statusGui.Destroying:Connect(function()
	dragConnection:Disconnect()
	releaseConnection:Disconnect()
end)

report("START", "GUI ready")
if not game:IsLoaded() then
	report("WAIT", "Waiting for Roblox to finish loading")
	local deadline = os.clock() + 45
	while running and not game:IsLoaded() and os.clock() < deadline do task.wait(0.2) end
	if not game:IsLoaded() then
		report("ERROR", "Game loading timed out")
		return
	end
end
if not running then return end

local DEFAULT_CONFIG = {
	Todo = {
		["Summon"] = true,
		["Best Team"] = true,
		["Upgrade Heroes"] = true,
		["Story"] = true,
		["Boss Rush"] = true,
		["Raid"] = true,
		["World Boss"] = true,
		["Pets"] = true,
		["Gear"] = true,
		["Upgrade Gear"] = false,
		["Guild"] = true,
		["Claim Rewards"] = true,
	},
	GemReserve = 0,
	SalvageGear = "Common",
	SellSparePets = true,
	Codes = {},
}

local TIMINGS = {
	LoopDelay = 3,
	TeamEvery = 60,
	ModeEvery = 15,
	PowerMargin = 1,
	LossBackoff = 600,
	AntiAfkEvery = 90,
	StatusEvery = 60,
}

local function mergeConfig(defaults, overrides)
	local out = {}
	for k, v in pairs(defaults) do
		out[k] = v
	end
	if type(overrides) == "table" then
		for k, v in pairs(overrides) do
			if type(v) == "table" and type(out[k]) == "table" and k ~= "Codes" then
				out[k] = mergeConfig(out[k], v)
			else
				out[k] = v
			end
		end
	end
	return out
end

local env = _G
if type(getgenv) == "function" then
	local ok, result = pcall(getgenv)
	if ok and type(result) == "table" then
		env = result
	end
end
local config = mergeConfig(DEFAULT_CONFIG, env.APL_Config)
-- Diagnostic mode is enabled by default; do not spend items or start gameplay.
local diagnosticOnly = false

local function isEnabled(feature)
	return config.Todo[feature] == true
end

if env.APL and env.APL.stop then
	pcall(env.APL.stop)
end

local apl = {
	alive = running,
	conns = {},
}

function apl.stop()
	apl.alive = false
	for _, conn in ipairs(apl.conns) do
		pcall(function()
			conn:Disconnect()
		end)
	end
end

env.APL = apl
stopCurrent = apl.stop

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = game:GetService("Players").LocalPlayer
report("CHECK", "Looking for ReplicatedStorage.Remotes")
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not running then return end
if not LocalPlayer or not Remotes then
	report("ERROR", "Missing LocalPlayer or ReplicatedStorage.Remotes")
	apl.stop()
	return
end

local function log(...)
	report("INFO", ...)
end

local function runChecked(label, fn, ...)
	local ok, result = pcall(fn, ...)
	if not ok then
		report("ERROR", label .. ": " .. tostring(result))
	end
	return ok, result
end

local Modules = {}
local modulesOk = true
local modulePaths = {
	UI = {"Client", "UI"},
	Defs = {"Shared", "Defs"},
	Meta = {"Shared", "Meta"},
	Balance = {"Shared", "Balance"},
	Banner = {"Client", "Screens", "BannerUI"},
	Story = {"Shared", "Story"},
	Raid = {"Shared", "Raid"},
	Rush = {"Shared", "BossRush"},
	Pets = {"Shared", "Pets"},
}
local missing = {}
local disabledFeatures = {}
local function unavailable(label, reason)
	if label == "Banner" then
		config.Todo["Summon"] = false
		table.insert(disabledFeatures, "Summon")
		report("SKIP", "Summon disabled: " .. reason)
	else
		modulesOk = false
		table.insert(missing, reason)
		report("ERROR", reason)
	end
end
for label, path in pairs(modulePaths) do
	if not running then return end
	report("CHECK", "Loading " .. label)
	local module = ReplicatedStorage
	for _, part in ipairs(path) do
		module = module and module:FindFirstChild(part)
	end
	if not module or not module:IsA("ModuleScript") then
		local pathName = "ReplicatedStorage." .. table.concat(path, ".")
		unavailable(label, "Missing module: " .. pathName)
	else
		local ok, value = runChecked("Loading " .. label, require, module)
		if ok and type(value) == "table" then
			Modules[label] = value
		else
			unavailable(label, label .. " failed to load")
		end
	end
end
if not modulesOk then
	report("ERROR", "Unavailable: " .. table.concat(missing, ", "))
	apl.stop()
	return
end
if type(Modules.UI.Data) ~= "function" then
	report("ERROR", "UI.Data is not a function")
	apl.stop()
	return
end

local lastDataWarning = 0
local function getData()
	local ok, data = pcall(Modules.UI.Data)
	if (not ok or type(data) ~= "table") and (lastDataWarning == 0 or os.clock() - lastDataWarning >= 30) then
		report("ERROR", "UI.Data unavailable: " .. tostring(data))
		lastDataWarning = os.clock()
	end
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

local remoteWarnings = {}
local function remoteWarning(name, reason)
	local now = os.clock()
	if not remoteWarnings[name] or now - remoteWarnings[name] >= 30 then
		remoteWarnings[name] = now
		report("ERROR", "Remote " .. name .. ": " .. tostring(reason))
	end
end

local function invokeRemote(name, ...)
	local remote = Remotes:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteFunction") then
		remoteWarning(name, "missing or not a RemoteFunction")
		return nil
	end
	local ok, res = pcall(remote.InvokeServer, remote, ...)
	if not ok then
		remoteWarning(name, res)
	elseif type(res) == "table" then
		return res
	else
		remoteWarning(name, "unexpected response type: " .. type(res))
	end
	return nil
end

local function fireRemote(name, ...)
	local remote = Remotes:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteEvent") then
		remoteWarning(name, "missing or not a RemoteEvent")
		return
	end
	local ok, err = pcall(remote.FireServer, remote, ...)
	if not ok then
		remoteWarning(name, err)
	end
end

local cooldowns = {}
local function cooldownReady(key, interval)
	local now = os.clock()
	if cooldowns[key] and (now - cooldowns[key]) < interval then
		return false
	end
	cooldowns[key] = now
	return true
end

local function serverNow()
	local ok, now = pcall(Modules.Defs.ServerNow)
	if ok and now then
		return now
	end
	return os.time()
end

local function heroPower(data, uid)
	local ok, power = pcall(function()
		return Modules.Meta.Power(Modules.Meta.FighterStats(data, uid))
	end)
	if ok then
		local num = tonumber(power)
		if num then
			return num
		end
	end
	return 0
end

local function teamPower(data)
	local ok, power = pcall(Modules.Meta.TeamPower, data)
	if ok then
		local num = tonumber(power)
		if num then
			return num
		end
	end
	return 0
end

local modeState = {
	cur = "unknown",
	expire = os.clock() + 20,
	lock = 0,
}

local lossTimes = {}

local MODE_MAP = {
	story = "story",
	rush = "rush",
	raid = "raid",
	wb = "worldboss",
	worldboss = "worldboss",
	erush = "erush",
	dungeon = "dungeon",
	arena = "arena",
	gboss = "gboss",
	duel = "duel",
}

local MODE_TIMEOUTS = {
	story = 900,
	rush = 900,
	raid = 900,
	worldboss = 330,
	erush = 600,
	dungeon = 900,
	arena = 300,
	gboss = 600,
	duel = 300,
}

local function setMode(mode, lockSec)
	modeState.cur = mode
	modeState.expire = os.clock() + (MODE_TIMEOUTS[mode] or 600)
	if lockSec then
		modeState.lock = os.clock() + lockSec
	end
end

local function onBattleEvent(event, payload)
	if event == "state" or event == "wave" then
		local matched = nil
		if type(payload) == "table" then
			for k, modeName in pairs(MODE_MAP) do
				if payload[k] ~= nil then
					matched = modeName
					break
				end
			end
		end
		if matched then
			setMode(matched)
		elseif modeState.lock <= os.clock() then
			modeState.cur = "infinite"
		end
	elseif event == "storyend" then
		if type(payload) == "table" then
			if payload.win == false then
				lossTimes.story = os.clock()
				log("story lost at stage", payload.stage)
			end
			if payload.win and payload.gems then
				log("story stage", payload.stage, "cleared +" .. tostring(payload.gems) .. " gems")
			end
		end
	elseif event == "rushend" then
		if type(payload) == "table" then
			if payload.result ~= "win" then
				lossTimes.rush = os.clock()
			end
			log("boss rush", payload.result, "reached", payload.reached, "/", payload.of)
			modeState.expire = os.clock() + 5
		end
	elseif event == "raidend" then
		if type(payload) == "table" and payload.win == false then
			lossTimes.raid = os.clock()
		end
		log("raid ended", type(payload) ~= "table" and "" or (tostring(payload.win) or ""))
		modeState.expire = os.clock() + 5
	end
end

local battleRemote = Remotes:FindFirstChild("Battle")
if not battleRemote or not battleRemote:IsA("RemoteEvent") then
	report("ERROR", "Remotes.Battle missing or wrong type")
	apl.stop()
	return
end
if diagnosticOnly then
	report("CHECK", "Waiting for UI.Data")
	local timeout = os.clock() + 15
	local data = getData()
	while running and not data and os.clock() < timeout do
		task.wait(1)
		data = getData()
	end
	if not running then return end
	if data then
		local summary = #disabledFeatures > 0 and ("Unavailable: " .. table.concat(disabledFeatures, ", ") .. ". ") or ""
		report("READY", summary .. "Core startup checks passed. Diagnostic only.")
	else
		report("ERROR", "UI.Data not available after 15 seconds")
	end
	return
end
table.insert(apl.conns, battleRemote.OnClientEvent:Connect(onBattleEvent))

local function isIdle()
	if os.clock() < modeState.lock then
		return false
	end
	if modeState.cur == "infinite" then
		return true
	end
	return os.clock() > modeState.expire
end

local function isInLossBackoff(mode)
	local t = lossTimes[mode]
	if t then
		return (os.clock() - t) < TIMINGS.LossBackoff
	end
	return nil
end

local function finishTutorial(data)
	if data.tut == 2 then
		return
	end
	if data.tut == 0 then
		local res = invokeRemote("Tutorial", "pull")
		log("tutorial free summon", res and res.ok)
		task.wait(1)
	end
	local res = invokeRemote("Tutorial", "done")
	log("tutorial done", res and res.ok, res and res.gems)
	pcall(function()
		LocalPlayer.PlayerGui.RollBrawl.HUD.Tutorial.Visible = false
	end)
end

local function syncSettings(data)
	local ok, maxSpeed = pcall(Modules.Defs.MaxSpeed, data)
	local targetSpeed = (ok and tonumber(maxSpeed)) or 1
	if (data.speed and data.speed < targetSpeed) or (not data.speed and targetSpeed > 1) then
		fireRemote("Setting", "speed", targetSpeed)
		log("speed ->", targetSpeed)
	end
	if data.auto == false then
		fireRemote("Setting", "auto", true)
	end
	if data.opts and data.opts.skipSummon ~= true then
		fireRemote("Setting", "opt", { "skipSummon", true })
	end
	if isEnabled("Story") and data.storyAuto ~= true then
		fireRemote("Setting", "storyAuto", true)
	end
	if isEnabled("Boss Rush") and data.opts and data.opts.rushAuto ~= true then
		fireRemote("Setting", "opt", { "rushAuto", true })
	end
end

local function claimRewards(data)
	if data.daily and data.daily.claimed == false then
		local res = invokeRemote("Claim", "daily")
		log("daily reward", res and res.ok)
	end

	local allRes = invokeRemote("Claim", "all")
	if allRes and allRes.ok and allRes.reward then
		log("quest rewards", allRes.reward.count)
	end

	if data.quest and data.quest.bonus == false then
		invokeRemote("Claim", "bonus")
	end

	invokeRemote("Claim", "offline")
	invokeRemote("Claim", "group")

	local quest = data.quest or {}
	for _, mission in ipairs(Modules.Meta.Missions or {}) do
		local prog = (quest.prog and quest.prog[mission.stat]) or 0
		if not (quest.done and quest.done[mission.id]) then
			local goal = mission.goal or math.huge
			if prog >= goal then
				local res = invokeRemote("Claim", "mission", mission.id)
				if res and res.ok then
					log("mission", mission.id)
				end
				task.wait(0.3)
			end
		end
	end

	for _, milestone in ipairs(Modules.Meta.Milestones or {}) do
		if not (data.ms and data.ms[milestone.id]) then
			local ok, prog = pcall(Modules.Meta.MilestoneProgress, data, milestone)
			local num = ok and tonumber(prog)
			if num then
				local goal = milestone.goal or math.huge
				if num >= goal then
					local res = invokeRemote("Claim", "milestone", milestone.id)
					if res and res.ok then
						log("milestone", milestone.id)
					end
					task.wait(0.3)
				end
			end
		end
	end
end

local redeemedCodes = {}
local function redeemCodes()
	for _, code in ipairs(config.Codes or {}) do
		if type(code) == "string" and code ~= "" and not redeemedCodes[code] then
			redeemedCodes[code] = true
			local res = invokeRemote("Code", code)
			local status = (res and res.ok) and "OK" or tostring(res and res.msg)
			log("code", code, status)
			task.wait(1)
		end
	end
end

local function rollBanner(isFree)
	local ok, featured, tierId = pcall(function()
		return Modules.Banner.FeaturedNow(), Modules.Banner.TierId()
	end)
	if not ok then
		return nil
	end
	if isFree then
		return invokeRemote("Roll", 10, nil, "free", featured, nil)
	end
	return invokeRemote("Roll", 10, nil, nil, featured, tierId)
end

local function autoSummon(data)
	local okFree, freeLeft = pcall(function()
		return Modules.Defs.FreeLeft(data, Modules.Banner.Now())
	end)
	if okFree and tonumber(freeLeft) and tonumber(freeLeft) <= 0 then
		local res = rollBanner(true)
		log("free summon", res and res.ok, res and res.msg)
		task.wait(2.2)
	end

	local okCost, costVal = pcall(function()
		return Modules.Defs.SummonCost(data, 10, nil, Modules.Banner.Tier())
	end)
	local rollCost = (okCost and tonumber(costVal)) or 1000

	for _ = 1, 10 do
		if not apl.alive then
			return
		end
		local curData = getData()
		if not curData then
			return
		end
		local gems = tonumber(curData.gems) or 0
		local reserve = tonumber(config.GemReserve) or 0
		if gems - reserve < rollCost then
			return
		end
		local res = rollBanner(false)
		if not (res and res.ok) then
			log("summon stopped:", res and res.msg)
			return
		end
		local newKeys = {}
		for _, item in ipairs(res.results or {}) do
			if item.new then
				table.insert(newKeys, item.key)
			end
		end
		log("10x summon", #newKeys > 0 and ("new: " .. table.concat(newKeys, ", ")) or "")
		task.wait(2.2)
	end
end

local function upgradeHeroes(data)
	for uid, count in pairs(data.dupes or {}) do
		local left = tonumber(count) or 0
		local attempts = 0
		while apl.alive and left > 0 and attempts < 100 do
			attempts = attempts + 1
			local res = invokeRemote("Level", "dupe", uid)
			if not (res and res.ok) then
				break
			end
			left = tonumber(res.left) or 0
			log("grade", uid, "+" .. tostring(res.stars))
			task.wait(0.4)
		end
	end

	local curData = getData() or data
	for uid in pairs(curData.owned or {}) do
		if not (curData.evo and curData.evo[uid]) then
			local ok, canAwaken = pcall(Modules.Defs.CanAwaken, curData, uid)
			if ok and canAwaken then
				local res = invokeRemote("Evolve", uid)
				log("awaken", uid, res and res.ok, res and res.msg)
				task.wait(0.5)
			end
		end
	end

	curData = getData() or curData
	if not (curData.scrolls and curData.team) then
		return
	end

	local scrollOrder = {}
	for _, sc in ipairs(Modules.Balance.Scrolls or {}) do
		table.insert(scrollOrder, 1, sc.id)
	end

	for _, scrollId in ipairs(scrollOrder) do
		local uses = 0
		while apl.alive and (tonumber(curData.scrolls[scrollId]) or 0) > 0 and uses < 12 do
			uses = uses + 1
			local target, minPow = nil, math.huge
			for _, uid in ipairs(curData.team) do
				local pow = heroPower(curData, uid)
				if pow < minPow then
					minPow = pow
					target = uid
				end
			end
			if not target then
				break
			end
			local have = tonumber(curData.scrolls[scrollId]) or 1
			local res = invokeRemote("Level", "scroll", target, scrollId, math.min(10, have))
			if not (res and res.ok) then
				break
			end
			log("scroll", scrollId, "->", target, "lv", res.lv)
			task.wait(0.4)
			curData = getData() or curData
		end
	end
end

-- Meta priorities normalized from the late-December 2026 team/tier references.
-- A tier is a recommendation, not a guarantee of the strongest actual team.
local META_RANK = {
	["Masked Sovereign"] = 4, ["Soul King"] = 4, ["Contract Queen"] = 4,
	["Stitched Scythemaster"] = 4, ["Number One Hero"] = 4, ["Final Moon Fang"] = 4,
	["Crimson Lioness"] = 4, ["Thousand Blades Knight"] = 4, ["Guardian Overseer"] = 4,
	["Sawtooth Warhound"] = 4, ["Absolute Despair"] = 4,
	["Chief of the Science Village"] = 3, ["Chief of the Kingdom of Science"] = 3,
	["Krampus, Winter Puppeteer"] = 3, ["Pale Storm Lancer"] = 3,
	["Dragonfire Demon"] = 3, ["Wrath Shield Guardian"] = 3, ["Wrath Shield Hero"] = 3,
	["Requiem Gangstar"] = 3, ["Lord of Curses"] = 3,
	["Golden Gangstar"] = 2, ["Silver Princess"] = 2, ["Stone World Scientist"] = 2,
	["Phantom Knight"] = 3, ["Pure-White Devil"] = 3, ["Sawtooth Hound"] = 3,
	["Krampus"] = 2, ["Shield Guardian"] = 2, ["Shield Hero"] = 2,
	["Dragonfire Brawler"] = 2, ["Cursed King"] = 2, ["Devil's Footprints"] = 3,
	["Tempest Slime"] = 3, ["Pale Lancer"] = 2,
}

local function metaHero(data, uid)
	local base = Modules.Defs.Chars and Modules.Defs.Chars[uid]
	local evolved = data.evo and data.evo[uid] == true
	local ok, form = pcall(Modules.Defs.Form, uid, evolved)
	local okBase, baseForm = pcall(Modules.Defs.Form, uid, false)
	local displayName = ok and type(form) == "table" and form.name or nil
	local baseName = okBase and type(baseForm) == "table" and baseForm.name or nil
	baseName = baseName or (base and base.name) or tostring(uid)
	displayName = displayName or baseName
	local roleOk, role = pcall(Modules.Defs.Role, uid)
	role = roleOk and role or (base and (base.role or base.class))
	if role == "balanced" or role == "fighter" or role == "ranged" then role = "dps" end
	local p = heroPower(data, uid)
	return {k = uid, p = math.max(0, p), name = displayName, base = baseName,
		role = role, evolved = evolved, rank = META_RANK[displayName] or META_RANK[baseName] or 1}
end

local function getMetaRoster(data)
	local roster = {}
	local maxima = {}
	local topPower = 1
	for uid in pairs(data.owned or {}) do
		local hero = metaHero(data, uid)
		table.insert(roster, hero)
		local role = hero.role or "other"
		maxima[role] = math.max(maxima[role] or 1, hero.p)
		topPower = math.max(topPower, hero.p)
	end
	for _, hero in ipairs(roster) do
		hero.score = 0.55 * hero.p / (maxima[hero.role or "other"] or topPower)
			+ 0.45 * hero.rank / 4
		hero.fallback = 0.65 * hero.p / topPower + 0.35 * hero.rank / 4
	end
	return roster
end

local function selectMetaTeam(roster, size)
	local desired = {}
	if size == 1 then desired = {"dps"}
	elseif size == 2 then desired = {"dps", "support"}
	else
		desired[1] = "tank"
		for i = 2, size - 1 do desired[i] = "dps" end
		desired[size] = "support"
	end
	local chosen, used = {}, {}
	local function matches(hero, role)
		return hero.role == role or (role == "support" and hero.role == "healer")
	end
	local function pick(slot, role)
		local best, bestScore
		for _, hero in ipairs(roster) do
			if not used[hero.k] and (not role or matches(hero, role)) then
				local score = role and hero.score or hero.fallback
				if role == "support" and hero.role == "support" then score = score + 0.08 end
				if not best or score > bestScore or (score == bestScore and tostring(hero.k) < tostring(best.k)) then
					best, bestScore = hero, score
				end
			end
		end
		if best then
			chosen[slot], used[best.k] = best.k, true
		end
	end
	-- Reserve a support and tank before filling damage and missing roles.
	for slot = 1, size do pick(slot, desired[slot]) end
	for slot = 1, size do if not chosen[slot] then pick(slot, nil) end end
	local result = {}
	for i = 1, size do if chosen[i] then table.insert(result, chosen[i]) end end
	return result
end

local function nextMetaGoal(roster)
	local support, tank, damage = nil, nil, {}
	local names = {}
	for _, h in ipairs(roster) do
		names[h.base], names[h.name] = h, h
		if h.role == "support" and (not support or h.rank > support.rank) then support = h end
		if h.role == "tank" and (not tank or h.rank > tank.rank) then tank = h end
		if h.role == "dps" and h.rank >= 2 then table.insert(damage, h) end
	end
	local scientist = names["Stone World Scientist"]
	if not support or support.rank < 2 then
		return "EARLY  /  SUPPORT", "Obtain Stone World Scientist / support slot"
	end
	if not tank or tank.rank < 2 then
		return "EARLY  /  TANK", "Obtain Shield Guardian or a stronger tank"
	end
	if #damage < 1 then
		return "EARLY  /  DPS", "Obtain Cursed King or a stronger DPS"
	end
	if #damage < 2 then
		return "EARLY  /  DPS", "Build a second DPS / Dragonfire Brawler / Devil's Footprints"
	end
	if scientist and not scientist.evolved and support.rank < 4 then
		return "MID  /  AWAKEN", "Level and awaken Stone World Scientist"
	end
	if tank and tank.rank < 4 then
		return "MID  /  TANK", "Develop Guardian Overseer or Thousand Blades Knight"
	end
	if not names["Masked Sovereign"] and not names["Soul King"] then
		return "LATE  /  DPS", "Target Masked Sovereign or Soul King when available"
	end
	if not names["Contract Queen"] then
		return "LATE  /  SUPPORT", "Future target: Contract Queen / trade disabled"
	end
	if not names["Masked Sovereign"] or not names["Soul King"] then
		return "LATE  /  DPS", "Complete the second premium DPS slot"
	end
	return "ENDGAME  /  TEAM", "Improve levels, stars, gear and battle performance"
end

local function refreshMetaPanel(data)
	local roster = getMetaRoster(data)
	local phase, goal = nextMetaGoal(roster)
	goalTitle.Text = "NEXT GOAL  |  " .. phase
	goalText.Text = goal
	local byId = {}
	for _, hero in ipairs(roster) do byId[hero.k] = hero end
	local names = {}
	for _, uid in ipairs(data.team or {}) do
		table.insert(names, byId[uid] and byId[uid].name or tostring(uid))
	end
	teamText.Text = "TEAM  /  " .. (#names > 0 and table.concat(names, "  /  ") or "Not equipped")
	metricsText.Text = "Gem " .. tostring(data.gems or 0) .. "  |  Power " .. tostring(math.floor(teamPower(data)))
end

local function applyBestTeam(data)
	local roster = getMetaRoster(data)
	local teamSize = math.max(1, math.floor(tonumber(Modules.Defs.TeamSize) or 4))
	local bestTeam = selectMetaTeam(roster, teamSize)
	if #bestTeam == 0 then return end
	local current = data.team or {}
	local same = #bestTeam == #current
	if same then
		for i, uid in ipairs(bestTeam) do
			if current[i] ~= uid then same = false break end
		end
	end
	if not same then
		fireRemote("SetTeam", bestTeam)
		log("Meta team selected")
	end
end

local RARITY_RANK = {
	None = 0,
	Common = 1,
	Rare = 2,
	Epic = 3,
}

local function evalHeroWithGear(data, heroUid, equipSlots)
	local equipCopy = {}
	for k, v in pairs(data.equip or {}) do
		equipCopy[k] = v
	end
	equipCopy[heroUid] = equipSlots
	return heroPower(setmetatable({ equip = equipCopy }, { __index = data }), heroUid)
end

local function autoGear(data)
	if not (data.gear and data.team) then
		return
	end

	local curData = data
	local gearSlots = math.max(1, math.floor(tonumber(Modules.Meta.GearSlots) or 2))
	local equippedBy = {}
	for uid, slots in pairs(curData.equip or {}) do
		for _, gid in ipairs(slots) do
			if gid ~= "" then
				equippedBy[gid] = uid
			end
		end
	end

	for _, heroUid in ipairs(curData.team) do
		curData = getData() or curData
		local heroSlots = {}
		local curEquip = (curData.equip and curData.equip[heroUid]) or {}
		for slot = 1, gearSlots do
			heroSlots[slot] = curEquip[slot] or ""
		end

		for slot = 1, gearSlots do
			local bestGid = heroSlots[slot]
			local bestPow = evalHeroWithGear(curData, heroUid, heroSlots)
			local usedTypes = {}
			for other = 1, gearSlots do
				if other ~= slot and heroSlots[other] ~= "" and curData.gear[heroSlots[other]] then
					usedTypes[curData.gear[heroSlots[other]].t] = true
				end
			end
			for gid, g in pairs(curData.gear) do
				if not equippedBy[gid] and not usedTypes[g.t] then
					local cand = table.clone(heroSlots)
					cand[slot] = gid
					local candPow = evalHeroWithGear(curData, heroUid, cand)
					if candPow > bestPow + 0.5 then
						bestPow = candPow
						bestGid = gid
					end
				end
			end
			if bestGid ~= heroSlots[slot] then
				local res = invokeRemote("Gear", "equip", heroUid, slot, bestGid)
				if res and res.ok then
					log("gear", bestGid, "->", heroUid, "slot", slot)
					if heroSlots[slot] ~= "" then
						equippedBy[heroSlots[slot]] = nil
					end
					equippedBy[bestGid] = heroUid
					heroSlots[slot] = bestGid
				end
				task.wait(0.4)
			end
		end
	end

	if isEnabled("Upgrade Gear") then
		curData = getData() or curData
		local maxLevel = Modules.Meta.GearMaxLevel or 5
		local upgrades = 0
		for gid in pairs(equippedBy) do
			local g = curData.gear[gid]
			if g and (g.l or 0) < maxLevel and upgrades < 4 then
				local okCost, cost = pcall(Modules.Meta.UpgradeCost, g)
				if okCost then
					local availGems = (curData.gems or 0) - (config.GemReserve or 0)
					if availGems >= (tonumber(cost) or math.huge) then
						local res = invokeRemote("Gear", "upgrade", gid)
						if res and res.ok then
							log("gear upgrade", gid, "+" .. tostring((g.l or 0) + 1))
							upgrades = upgrades + 1
						end
						task.wait(0.4)
						curData = getData() or curData
					end
				end
			end
		end
	end

	local maxRarity = RARITY_RANK[config.SalvageGear]
	if maxRarity and maxRarity > 0 then
		curData = getData() or curData
		local toSalvage = {}
		for gid, g in pairs(curData.gear) do
			local okWorn, wearer = pcall(Modules.Meta.Wearer, curData, gid)
			if not equippedBy[gid] and not (okWorn and wearer) then
				if (tonumber(g.r) or 99) <= maxRarity then
					table.insert(toSalvage, gid)
				end
			end
		end
		if #toSalvage > 0 then
			local res = invokeRemote("Gear", "salvagemany", toSalvage)
			log("salvaged", #toSalvage, "gear", res and res.ok)
		end
	end
end

local function autoPets(data)
	local curData = data
	for kind in pairs(Modules.Pets.EggKind or { pet = true }) do
		local attempts = 0
		while apl.alive and attempts < 20 do
			attempts = attempts + 1
			local okEggs, eggs = pcall(Modules.Pets.Eggs, curData, kind)
			local okRoom, room = pcall(Modules.Pets.Room, curData)
			local count = math.min(
				(okEggs and tonumber(eggs)) or 0,
				(okRoom and tonumber(room)) or 0,
				Modules.Pets.HatchMany or 10
			)
			if count <= 0 then
				break
			end
			local res = invokeRemote("Pet", kind == "beast" and "beast" or "hatch", count)
			log("hatched", count, kind, res and res.ok, res and res.msg)
			if not (res and res.ok) then
				break
			end
			task.wait(1)
			curData = getData() or curData
		end
	end

	local bestScore = -1
	local bestPetId = nil
	for pid, pet in pairs(curData.petBag or {}) do
		local okDef, def = pcall(Modules.Pets.Def, pet.k)
		if okDef and def and not def.beast then
			local okQual, qual = pcall(Modules.Pets.Quality, pet.k, pet.s)
			local score = (def.rarity or 0) * 1000
				+ (tonumber(pet.st) or 0) * 100
				+ (pet.sh and 50 or 0)
				+ ((okQual and tonumber(qual) or 0) * 10)
			if score > bestScore then
				bestScore = score
				bestPetId = pid
			end
		end
	end

	if bestPetId and bestPetId ~= curData.petId then
		local res = invokeRemote("Pet", "equip", bestPetId)
		log("pet ->", bestPetId, res and res.ok)
	end

	if config.SellSparePets then
		local okEx, extras = pcall(Modules.Pets.Extras, curData)
		if okEx and type(extras) == "table" and #extras > 0 then
			local res = invokeRemote("Pet", "extras")
			log("sold spare pets", res and res.sold, "+" .. tostring(res and res.gems))
		end
	end
end

local function autoGuild(data)
	if type(data.guild) ~= "string" or data.guild == "" then
		return
	end
	local resClaim = invokeRemote("Guild", "claim")
	local resBoss = invokeRemote("Guild", "bossclaim")
	if (resClaim and resClaim.ok) or (resBoss and resBoss.ok) then
		log("guild claims", resClaim and resClaim.ok, resBoss and resBoss.ok)
	end
end

local cachedWorldBoss = nil
local function tryWorldBoss()
	if cooldownReady("wbview", 60) then
		cachedWorldBoss = invokeRemote("WorldBoss", "view")
	end
	local wb = cachedWorldBoss
	if wb and wb.ok and wb.up and not wb.dead then
		local leavesIn = tonumber(wb.leavesIn)
		if leavesIn and leavesIn > 20 then
			local res = invokeRemote("WorldBoss", "fight")
			if res and res.ok then
				log("world boss: fighting")
				setMode("worldboss", 20)
				cachedWorldBoss = nil
				return true
			end
			return false
		end
	end
	return false
end

local function nextStoryStage(data)
	local pick = nil
	for _, diff in ipairs(Modules.Story.Diffs or {}) do
		local okDiff, diffUnlocked = pcall(Modules.Story.DiffUnlocked, data, diff.id)
		local prog = data[diff.key]
		if okDiff and diffUnlocked and type(prog) == "table" then
			for stage = 1, (Modules.Story.Count or 0) do
				local okStage, stageUnlocked = pcall(Modules.Story.Unlocked, prog, stage)
				if okStage and stageUnlocked and (tonumber(prog[stage]) or 0) == 0 then
					pick = { stage = stage, diff = diff.id }
					break
				end
			end
		end
	end
	return pick
end

local function tryStory(data)
	if isInLossBackoff("story") then
		return false
	end
	local pick = nextStoryStage(data)
	if not pick then
		return false
	end
	local res = invokeRemote("Story", "start", pick.stage, pick.diff)
	if res and res.ok then
		log("story: stage", pick.stage, "difficulty", pick.diff)
		setMode("story", 20)
		return true
	end
	log("story start refused:", res and res.msg)
	lossTimes.story = os.clock()
	return false
end

local function tryBossRush(data)
	if isInLossBackoff("rush") then
		return false
	end
	local okRest, rest = pcall(Modules.Rush.RestLeft, data.rushClearAt, serverNow())
	if not okRest or not tonumber(rest) or tonumber(rest) > 0 then
		return false
	end
	local rush = Modules.Rush.Rushes and Modules.Rush.Rushes[1]
	if not rush then
		return false
	end
	local okRec, recPow = pcall(Modules.Rush.RecPower, rush, 1)
	if not okRec then
		return false
	end
	if teamPower(data) < (tonumber(recPow) or math.huge) * TIMINGS.PowerMargin then
		return false
	end
	local res = invokeRemote("Rush", "start", rush.id)
	if res and res.ok then
		log("boss rush started:", rush.id)
		setMode("rush", 20)
		return true
	end
	lossTimes.rush = os.clock()
	return false
end

local function tryRaid(data)
	if isInLossBackoff("raid") then
		return false
	end
	local power = teamPower(data)
	local bestDiff = nil
	for i, diff in ipairs(Modules.Raid.Diffs or {}) do
		local rec = tonumber(diff.rec) or math.huge
		if power >= rec * TIMINGS.PowerMargin then
			bestDiff = i
		end
	end
	if not bestDiff then
		return false
	end
	local createRes = invokeRemote("Raid", "create", bestDiff, Modules.Raid.BossKey)
	if createRes and createRes.ok then
		task.wait(1)
		local startRes = invokeRemote("Raid", "start")
		if startRes and startRes.ok then
			log("raid started:", Modules.Raid.BossKey, "difficulty", bestDiff)
			setMode("raid", 20)
			return true
		end
		invokeRemote("Raid", "leave")
		lossTimes.raid = os.clock()
		return false
	end
	lossTimes.raid = os.clock()
	log("raid create refused:", createRes and createRes.msg)
	return false
end

local function runModes(data)
	if not isIdle() then
		return
	end
	local curData = data
	if isEnabled("Best Team") then
		pcall(applyBestTeam, curData)
		task.wait(1)
		curData = getData() or curData
	end
	if isEnabled("World Boss") and tryWorldBoss() then
		return
	end
	if isEnabled("Story") and tryStory(curData) then
		return
	end
	if isEnabled("Boss Rush") and tryBossRush(curData) then
		return
	end
	if isEnabled("Raid") and tryRaid(curData) then
		return
	end
end

-- Executor-only anti-idle, identity elevation and teleport persistence removed.

log("started  (team power " .. tostring(teamPower(getData() or {})) .. ")")
runChecked("redeemCodes", redeemCodes)

while apl.alive do
	local data = getData()
	if data then
		runChecked("finishTutorial", finishTutorial, data)
		if cooldownReady("settings", 30) then
			runChecked("syncSettings", syncSettings, data)
		end
		if isEnabled("Claim Rewards") and cooldownReady("claim", 120) then
			runChecked("claimRewards", claimRewards, getData() or data)
		end
		if isEnabled("Summon") and cooldownReady("summon", 20) then
			runChecked("autoSummon", autoSummon, getData() or data)
		end
		if isEnabled("Upgrade Heroes") and cooldownReady("heroes", 30) then
			runChecked("upgradeHeroes", upgradeHeroes, getData() or data)
		end
		if isEnabled("Pets") and cooldownReady("pets", 60) then
			runChecked("autoPets", autoPets, getData() or data)
		end
		if isEnabled("Gear") and cooldownReady("gear", 120) then
			runChecked("autoGear", autoGear, getData() or data)
		end
		if isEnabled("Guild") and cooldownReady("guild", 300) then
			runChecked("autoGuild", autoGuild, getData() or data)
		end
		if isEnabled("Best Team") and isIdle() and cooldownReady("team", TIMINGS.TeamEvery) then
			runChecked("applyBestTeam", applyBestTeam, getData() or data)
		end
		if cooldownReady("modes", TIMINGS.ModeEvery) then
			runChecked("runModes", runModes, getData() or data)
		end
		if cooldownReady("metaPanel", 10) then
			runChecked("refreshMetaPanel", refreshMetaPanel, getData() or data)
		end
		if cooldownReady("status", TIMINGS.StatusEvery) then
			local statusData = getData() or data
			log(string.format(
				"mode=%s wave=%s best=%s gems=%s power=%s",
				modeState.cur,
				tostring(statusData.wave),
				tostring(statusData.best),
				tostring(statusData.gems),
				tostring(teamPower(statusData))
			))
		end
	end
	task.wait(TIMINGS.LoopDelay)
end

end
local ok, err = pcall(main)
if not ok then
	if fatalReport then fatalReport("ERROR", "Fatal: " .. tostring(err)) else warn("[APL FATAL] " .. tostring(err)) end
end
