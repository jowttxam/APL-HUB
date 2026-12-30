-- Anime Pixel Legend [APL] auto-farm script
-- Revised startup, error reporting, and loop safety.
-- Requires the matching Roblox project and its own modules/remotes.

-- Temporary food-only mode. Set this flag to false to restore the full APL
-- workflow below; no full-system code is deleted or changed.
local FOOD_ONLY = true

local function runFoodOnly()
 local env=_G
 if type(getgenv)=="function" then
  local ok,res=pcall(getgenv)
  if ok and type(res)=="table" then env=res end
 end
 local previous=env.APL
 if type(previous)=="table" and type(previous.stop)=="function" then
  pcall(previous.stop)
 end
 local apl={alive=true,conns={},foodOnly=true}
 -- Keep the previous session's progress available when full mode is restored.
 if type(previous)=="table" then
  apl.raidProgress=previous.raidProgress
  apl.smartStory=previous.smartStory
  apl.bossRushNextAt=previous.bossRushNextAt
 end
 function apl.stop() apl.alive=false end
 env.APL=apl

 -- Only remove our own old GUI. Never create a GUI in this mode.
 local players=game:GetService("Players")
 local deadline=os.clock()+15
 while apl.alive and not players.LocalPlayer and os.clock()<deadline do task.wait(.1) end
 local player=players.LocalPlayer
 if not player or not apl.alive then return end
 local playerGui=player:WaitForChild("PlayerGui",15)
 if playerGui then
  local oldGui=playerGui:FindFirstChild("APLStatusDebug")
  if oldGui then oldGui:Destroy() end
 end
 if not game:IsLoaded() then
  deadline=os.clock()+45
  while apl.alive and not game:IsLoaded() and os.clock()<deadline do task.wait(.2) end
 end
 if not apl.alive or not game:IsLoaded() then return end

 local rs=game:GetService("ReplicatedStorage")
 local shared=rs:WaitForChild("Shared",15)
 local client=rs:WaitForChild("Client",15)
 local remotes=rs:WaitForChild("Remotes",15)
 local recipeModule=shared and shared:WaitForChild("Ramen",15)
 local stateModule=client and client:WaitForChild("State",15)
 local remote=remotes and remotes:WaitForChild("Ramen",15)
 if not recipeModule or not stateModule or not remote or not remote:IsA("RemoteFunction") then
  warn("[APL] Food-only: kitchen unavailable")
  apl.stop()
  return
 end
 local kitchen,state=require(recipeModule),require(stateModule)
 local id="taiyaki"
 if not kitchen.MealById or not kitchen.MealById[id] then
  warn("[APL] Food-only: Taiyaki unavailable")
  apl.stop()
  return
 end
 local duration,maxTime=tonumber(kitchen.Duration),tonumber(kitchen.MaxTime)
 if not duration or not maxTime or duration<=0 or maxTime<duration then
  warn("[APL] Food-only: meal duration unavailable")
  apl.stop()
  return
 end
 local function peek()
  if not state.IsLoaded() then return nil end
  local data=state.Peek()
  if type(data)=="table" and type(data.foods)=="table" then return data end
 end
 local function eatAvailable()
  local data=peek()
  if not data or not apl.alive then return end
  -- Use the game's exact recipe/inventory cap to craft the largest valid batch.
  local cookCount=type(data.ingr)=="table" and math.floor(tonumber(kitchen.MaxCook(data,id)) or 0) or 0
  if cookCount>0 then
   local before=kitchen.Food(data,id)
   local ok,result=pcall(remote.InvokeServer,remote,"cook",id,cookCount)
   if ok and type(result)=="table" and result.ok then
    local updated
    for _=1,10 do
     if not apl.alive then return end
     local live=peek()
     if live and kitchen.Food(live,id)>before then updated=live;break end
     task.wait(.25)
    end
    if not updated then return end
    data=updated
    print("[APL] Food-only: cooked "..cookCount.." Taiyaki")
   else
    -- Existing servings can still be used if cooking fails.
    data=peek()
    if not data then return end
   end
  end
  local eaten=0
  for _=1,math.ceil(maxTime/duration) do
   if not apl.alive then break end
   local meal,left=kitchen.Meal(data)
   local remaining=meal and meal.id==id and (tonumber(left) or 0) or 0
   local count=kitchen.Food(data,id)
   if count<1 or maxTime-remaining<duration then break end

   -- Only use Taiyaki servings; never touch other gameplay systems.
   local replace=meal~=nil and meal.id~=id
   local ok,result=pcall(remote.InvokeServer,remote,"eat",id,replace)
   if not ok or type(result)~="table" or not result.ok then break end
   eaten=eaten+1
   -- Wait for the real inventory/buff update before using another serving.
   local nextData
   for _=1,10 do
    if not apl.alive then break end
    local live=peek()
    if live then
     local current,timeLeft=kitchen.Meal(live)
     if current and current.id==id and kitchen.Food(live,id)<count
      and (tonumber(timeLeft) or 0)>remaining then
      nextData=live;break
     end
    end
    task.wait(.25)
   end
   if not nextData then break end
   data=nextData
  end
  if eaten>0 then print("[APL] Food-only: used "..eaten.." Taiyaki") end
 end
 print("[APL] FOOD ONLY | Taiyaki craft + use; GUI and other systems disabled")
 while apl.alive do
  local ok,err=pcall(eatAvailable)
  if not ok then warn("[APL] Food-only: "..tostring(err)) end
  if apl.alive then task.wait(30) end
 end
end

if FOOD_ONLY then
 local ok,err=pcall(runFoodOnly)
 if not ok then warn("[APL] Food-only: "..tostring(err)) end
 return
end

-- Visual startup diagnostics. Test only in a project you own or are authorized to test.
local fatalReport
local function main()
local statusGui, statusText, goalTitle, goalText, metricsText, stopButton
local running = true
local stopCurrent
local Smart = {
 summon = {},
 story = {losses = {}, active = nil, goal = nil},
 farm = {buckets = {}, replays = {}, raids = {}, nextReplayAt = 0},
}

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
local BLACK = Color3.fromRGB(17, 17, 17)
local GREY = Color3.fromRGB(161, 161, 161)
local EDGE = Color3.fromRGB(56, 56, 56)
local HEIGHT, HEADER = 392, 43
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 12)
panel.Size = UDim2.new(0.92, 0, 0, HEIGHT)
panel.BackgroundColor3 = BLACK
panel.BorderSizePixel = 1
panel.BorderColor3 = WHITE
panel.ClipsDescendants = true
panel.Parent = statusGui
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(540, HEIGHT)
limit.Parent = panel
local viewportScale = Instance.new("UIScale")
viewportScale.Scale = 1
viewportScale.Parent = panel
local viewportConnection
local camera = workspace.CurrentCamera
local function adjustScale()
	local current = workspace.CurrentCamera
	if current then
		viewportScale.Scale = math.clamp((current.ViewportSize.Y - 24) / HEIGHT, 0.55, 1)
	end
end
adjustScale()
if camera then viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(adjustScale) end

local stripe = Instance.new("Frame")
stripe.Position = UDim2.fromOffset(12, 11)
stripe.Size = UDim2.new(1, -24, 0, 3)
stripe.BackgroundColor3 = WHITE
stripe.BorderSizePixel = 0
stripe.Parent = panel

local header = Instance.new("Frame")
header.Position = UDim2.fromOffset(0, 15)
header.Size = UDim2.new(1, 0, 0, HEADER - 15)
header.BackgroundTransparency = 1
header.Active = true
header.Parent = panel

local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(0, HEADER)
content.Size = UDim2.new(1, 0, 0, HEIGHT - HEADER)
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
local function lineAt(parent, y)
	local line = Instance.new("Frame")
	line.Position = UDim2.fromOffset(12, y)
	line.Size = UDim2.new(1, -24, 0, 1)
	line.BackgroundColor3 = EDGE
	line.BorderSizePixel = 0
	line.Parent = parent
end
local title = makeLabel(header, 12, 0, HEADER - 15, 16)
title.Size = UDim2.new(1, -64, 1, 0)
title.Font = Enum.Font.GothamBold
title.Text = "APL / META"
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
	b.TextSize = 12
	b.Parent = parent
	return b
end

local toggleButton = makeButton(header, "-", UDim2.new(1, -42, 0, 1), UDim2.fromOffset(30, 24))
toggleButton.BackgroundTransparency = 1
toggleButton.TextColor3 = WHITE
toggleButton.TextSize = 18
local collapsed = false
toggleButton.Activated:Connect(function()
	collapsed = not collapsed
	content.Visible = not collapsed
	panel.Size = UDim2.new(0.92, 0, 0, collapsed and HEADER or HEIGHT)
	toggleButton.Text = collapsed and "+" or "-"
end)

lineAt(content, 0)
local raidTitle = makeLabel(content, 12, 7, 18, 11, GREY)
raidTitle.Text = "RAID PROGRESSION"
local raidModeText = makeLabel(content, 12, 25, 24, 19)
raidModeText.Font = Enum.Font.GothamBold
raidModeText.Text = "LOADING"
local raidTargetText = makeLabel(content, 12, 50, 20, 12, GREY)
raidTargetText.Text = "Waiting for game data"
lineAt(content, 76)

-- Four fixed columns: no rarity panels or sprite background decorations.
local row = Instance.new("Frame")
row.Position = UDim2.fromOffset(12, 83)
row.Size = UDim2.new(1, -24, 0, 137)
row.BackgroundTransparency = 1
row.Parent = content
local heroCards = {}
for i = 1, 4 do
	local col = Instance.new("Frame")
	col.Name = "HeroColumn" .. i
	col.Position = UDim2.new((i - 1) / 4, 2, 0, 0)
	col.Size = UDim2.new(0.25, -4, 1, 0)
	col.BackgroundTransparency = 1
	col.ClipsDescendants = true
	col.Parent = row
	local imageHolder = Instance.new("Frame")
	imageHolder.Name = "TransparentHero"
	imageHolder.Position = UDim2.fromOffset(2, 0)
	imageHolder.Size = UDim2.new(1, -4, 0, 80)
	imageHolder.BackgroundTransparency = 1
	imageHolder.ClipsDescendants = true
	imageHolder.Parent = col
	local noImage = makeLabel(imageHolder, 1, 0, 80, 10, GREY)
	noImage.TextXAlignment = Enum.TextXAlignment.Center
	noImage.Text = "—"
	local name = makeLabel(col, 1, 82, 34, 12, WHITE)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextScaled = true
	name.Font = Enum.Font.GothamMedium
	name.Text = "Empty slot"
	local nameSize = Instance.new("UITextSizeConstraint")
	nameSize.MinTextSize = 8
	nameSize.MaxTextSize = 13
	nameSize.Parent = name
	local stars = makeLabel(col, 1, 118, 18, 14, WHITE)
	stars.TextXAlignment = Enum.TextXAlignment.Center
	stars.TextScaled = true
	stars.Text = "☆☆☆☆☆"
	local starSize = Instance.new("UITextSizeConstraint")
	starSize.MinTextSize = 9
	starSize.MaxTextSize = 14
	starSize.Parent = stars
	heroCards[i] = { holder = imageHolder, placeholder = noImage, name = name, stars = stars }
end

lineAt(content, 225)
goalTitle = makeLabel(content, 12, 231, 18, 11, GREY)
goalTitle.Text = "NEXT GOAL"
goalText = makeLabel(content, 12, 250, 31, 14, WHITE)
goalText.Font = Enum.Font.GothamBold
goalText.Text = "Waiting for roster..."
local progressTrack = Instance.new("Frame")
progressTrack.Position = UDim2.fromOffset(12, 286)
progressTrack.Size = UDim2.new(1, -24, 0, 4)
progressTrack.BackgroundColor3 = EDGE
progressTrack.BorderSizePixel = 0
progressTrack.Parent = content
local progressFill = Instance.new("Frame")
progressFill.Size = UDim2.new(0, 0, 1, 0)
progressFill.BackgroundColor3 = WHITE
progressFill.BorderSizePixel = 0
progressFill.Parent = progressTrack
local timerLabel = makeLabel(content, 12, 294, 20, 11, GREY)
timerLabel.Text = "NEXT TEAM CHECK"
timerLabel.Size = UDim2.new(0.72, -12, 0, 20)
local timerValue = makeLabel(content, 12, 294, 20, 13, WHITE)
timerValue.TextXAlignment = Enum.TextXAlignment.Right
timerValue.Font = Enum.Font.GothamBold
timerValue.Text = "—"
metricsText = makeLabel(content, 12, 318, 17, 11, GREY)
metricsText.Size = UDim2.new(1, -84, 0, 17)
metricsText.Text = "Gems —"
statusText = makeLabel(content, 12, 335, 12, 10, GREY)
statusText.Size = UDim2.new(1, -84, 0, 12)
statusText.TextWrapped = false
statusText.TextTruncate = Enum.TextTruncate.AtEnd
statusText.Text = "Loading..."
stopButton = makeButton(content, "STOP", UDim2.new(1, -65, 0, 318), UDim2.fromOffset(53, 24))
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
	if viewportConnection then viewportConnection:Disconnect() end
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
		["Traits"] = true,
		["Story"] = true,
		["Boss Rush"] = true,
		["Raid"] = true,
		["Anti AFK"] = true,
		["World Boss"] = true,
		["Pets"] = true,
		["Auto Taiyaki"] = true,
		["Gear"] = true,
		["Upgrade Gear"] = true,
		["Reforge Gear"] = true,
		["Limit Break Gear"] = true,
		["Farm Gear"] = true,
		["Farm Efficiency"] = true,
		["Guild"] = true,
		["Claim Rewards"] = true,
	},
	GemReserve = 0,
	GearOreReserve = 0, -- additional reserve, on top of target awakening medal costs
	GearFarmInterval = 600, -- prioritise Infinite income between targeted Story replays
	SalvageGear = "Common",
	SellSparePets = true,
	-- Active codes reported by Dexerto / GAMES.GG on 2026-12-27.
	Codes = {"MASKSANDREAPERS", "MERRYCHRISTMAS", "PIXELMAS", "CONTRACTQUEEN"},
}

local TIMINGS = {
	LoopDelay = 3,
	TeamEvery = 60,
	ModeEvery = 15,
	PowerMargin = 1,
	StoryPowerMultiplier = 1.2,
	StoryRetryMultiplier = 1.05, -- require at least 5% more power after a loss
	LossBackoff = 600,
	BossRushInterval = 3600,
	AntiAfkEvery = 19 * 60, -- act before the 20-minute idle disconnect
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
-- Existing gameplay configuration. Test only in a project you own or are authorized to test.
local diagnosticOnly = false

local function isEnabled(feature)
	return config.Todo[feature] == true
end

if env.APL and env.APL.stop then
	pcall(env.APL.stop)
end

local apl = {
 alive = running,
 previousRaid = type(env.APL)=="table" and env.APL.raidProgress or nil,
 previousStoryLosses = type(env.APL) == "table" and type(env.APL.smartStory) == "table"
  and env.APL.smartStory.losses or nil,
	conns = {},
	-- Preserve the timer when APL is restarted in the same game session.
	bossRushNextAt = type(env.APL) == "table" and tonumber(env.APL.bossRushNextAt) or 0,
}

function apl.stop()
 if Smart.nativeDesired and Smart.setNativeRaid then pcall(Smart.setNativeRaid,false,nil,false) end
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
	Equip = {"Shared", "Equip"},
	Balance = {"Shared", "Balance"},
	Banner = {"Client", "Screens", "BannerUI"},
	Story = {"Shared", "Story"},
	Raid = {"Shared", "Raid"},
	Crests = {"Shared", "Crests"},
	Rush = {"Shared", "BossRush"},
	Pets = {"Shared", "Pets"},
	Ramen = {"Shared", "Ramen"},
	KitchenState = {"Client", "State"},
}
local missing = {}
local disabledFeatures = {}
local function unavailable(label, reason)
	if label == "Crests" then
		config.Todo["Traits"] = false
		table.insert(disabledFeatures, "Traits")
		report("SKIP", "Traits disabled: " .. reason)
	elseif label == "Equip" then
		config.Todo["Gear"] = false
		table.insert(disabledFeatures, "Gear (catalog unavailable)")
		report("SKIP", "Gear disabled: " .. reason)
	elseif label == "Ramen" or label == "KitchenState" then
		config.Todo["Auto Taiyaki"] = false
		table.insert(disabledFeatures, "Auto Taiyaki")
		report("SKIP", "Auto Taiyaki disabled: " .. reason)
	elseif label == "Banner" then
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

-- The real RaidAutoFight button reads Client.State's raidAuto field.
-- Use the same server setting as its OnClick, not a cosmetic text change.
function Smart.nativeSetting(data)
 local state=Modules.KitchenState -- Client.State, also used by the kitchen
 if state and type(state.Peek)=="function" then
  local ok,live=pcall(state.Peek)
  if ok and type(live)=="table" then return live.raidAuto==true end
 end
 if type(data)=="table" then return data.raidAuto==true end
 return nil
end
function Smart.setNativeRaid(enabled,data,verify)
 enabled=enabled==true
 local wasDesired=Smart.nativeDesired==true
 Smart.nativeDesired=enabled
 data=data or getData()
 -- Even when OFF is still displayed, cancel any outstanding enable request.
 if data and Smart.nativeSetting(data)==enabled and not (wasDesired and not enabled) then return data end
 fireRemote("Setting","raidAuto",enabled)
 Smart.nativeSentAt=os.clock()
 if not verify then return end
 for _=1,12 do
  if not apl.alive then return nil end
  local live=getData()
  if live and Smart.nativeSetting(live)==enabled then return live end
  task.wait(.2)
 end
 return nil
end

function Smart.installAntiAfk()
 if not isEnabled("Anti AFK") then return end
 local last=-math.huge
 local interval=TIMINGS.AntiAfkEvery
 local nextTry=-math.huge
 local warned=false
 local ok,conn=pcall(function()
  return LocalPlayer.Idled:Connect(function(idleSeconds)
   local now=os.clock()
   if not apl.alive or (tonumber(idleSeconds) or 0)<interval
    or now-last<interval or now<nextTry then return end
   nextTry=now+30
   local success=pcall(function()
    local virtual=game:GetService("VirtualUser")
    virtual:CaptureController()
    virtual:ClickButton2(Vector2.new(0,0))
   end)
   if success then last=now
   elseif not warned then
    warned=true
    warn("[APL] Anti AFK input is unavailable in this runtime")
   end
  end)
 end)
 if ok then table.insert(apl.conns,conn)
 else warn("[APL] Anti AFK idle signal unavailable") end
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
local storyNeedsLeave = false
-- Current-session progression, accessible through APL.raidProgress for inspection.
local raidProgress = { nextDiff=1, bestCleared=0, active=nil, loss=nil, complete=false,
 farmMode="infinite", preparing=false, needsLeave=false }
-- Account + universe + boss scoping prevents reusing another account's progress.
Smart.raidKey=tostring(game.GameId)..":"..tostring(LocalPlayer.UserId)..":"..tostring(Modules.Raid.BossKey)
Smart.raidPath="APL_Raid_"..Smart.raidKey:gsub("[^%w_]","_")..".json"
raidProgress.key=Smart.raidKey
function Smart.saveRaid()
 local r=raidProgress
 local record={key=Smart.raidKey,bestCleared=r.bestCleared}
 if r.loss then
  record.loss={diff=r.loss.diff,snapshot=r.loss.snapshot,
   checkedUnix=os.time()-math.max(0,os.clock()-r.loss.checkedAt)}
 end
 if type(env.APL_RaidSaves)~="table" then env.APL_RaidSaves={} end
 env.APL_RaidSaves[Smart.raidKey]=record
 -- Optional local persistence when the existing runner supplies file access.
 -- No teleport hook or remote storage; ordinary Roblox sessions use memory only.
 if type(writefile)=="function" then
  pcall(function() writefile(Smart.raidPath,game:GetService("HttpService"):JSONEncode(record)) end)
 end
end
function Smart.loadRaid()
 local max=#(Modules.Raid.Diffs or {})
 local previous=apl.previousRaid
 local saved=type(env.APL_RaidSaves)=="table" and env.APL_RaidSaves[Smart.raidKey] or nil
 if not saved and type(readfile)=="function" then
  local ok,record=pcall(function() return game:GetService("HttpService"):JSONDecode(readfile(Smart.raidPath)) end)
  if ok and type(record)=="table" and record.key==Smart.raidKey then saved=record end
 end
 local n=0
 if type(previous)=="table" and (previous.key==Smart.raidKey or previous.key==nil) then
  n=tonumber(previous.bestCleared) or ((tonumber(previous.nextDiff) or 1)-1)
  if previous.key==Smart.raidKey and type(previous.samples)=="table" then Smart.farm.raids=previous.samples end
  if not saved and type(previous.loss)=="table" then
   saved={bestCleared=n,loss={diff=previous.loss.diff,snapshot=previous.loss.snapshot,
    checkedUnix=os.time()-math.max(0,os.clock()-(tonumber(previous.loss.checkedAt) or os.clock()))}}
  end
 end
 raidProgress.bestCleared=math.clamp(math.floor(math.max(n,tonumber(saved and saved.bestCleared) or 0)),0,max)
 raidProgress.nextDiff=raidProgress.bestCleared+1
 raidProgress.complete=raidProgress.bestCleared>=max
 local loss=saved and saved.loss
 if type(loss)=="table" and tonumber(loss.diff)==raidProgress.nextDiff
  and type(loss.snapshot)=="table" and tonumber(loss.checkedUnix) then
  local ago=math.clamp(os.time()-loss.checkedUnix,0,3600)
  raidProgress.loss={diff=raidProgress.nextDiff,snapshot=loss.snapshot,checkedAt=os.clock()-ago}
 end
 raidProgress.samples=Smart.farm.raids
 if type(previous)=="table" and previous.key==Smart.raidKey and type(previous.active)=="table" then
  Smart.resumeCandidate=previous.active
 end
 apl.previousRaid=nil
end
Smart.loadRaid()
apl.raidProgress = raidProgress
-- Keep per-stage Story failures on re-executing APL in this game session.
if type(apl.previousStoryLosses) == "table" then
 Smart.story.losses = apl.previousStoryLosses
end
apl.previousStoryLosses = nil
apl.smartStory = Smart.story
apl.farmEfficiency = Smart.farm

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


-- Counters use the game's actual reward events, not changes to gem balance.
-- A bounded 15-minute Infinite window limits memory and reacts to new builds.
function Smart.storyKey(stage, diff)
 return tostring(diff)..":"..tostring(stage)
end
function Smart.storyNeed(stage, diff, rec)
 if type(rec)~="number" or rec<=0 or rec>=math.huge then return math.huge end
 local loss=Smart.story.losses[Smart.storyKey(stage,diff)]
 return math.ceil(math.max(rec*TIMINGS.StoryPowerMultiplier,
  loss and (tonumber(loss.power) or 0)*TIMINGS.StoryRetryMultiplier or 0))
end
function Smart.bucket(minute)
 local buckets=Smart.farm.buckets
 if not buckets[minute] then buckets[minute]={seconds=0,gems=0,clears=0} end
 return buckets[minute]
end
function Smart.tickFarm()
 local f=Smart.farm
 local now=os.clock()
 local m=math.floor(now/60)
 if f.wasInfinite and f.at and now>f.at then
  local cursor=math.max(f.at,(m-14)*60)
  while cursor<now do
   local index=math.floor(cursor/60)
   local untilAt=math.min(now,(index+1)*60)
   if untilAt<=cursor then break end
   local b=Smart.bucket(index)
   b.seconds=b.seconds+untilAt-cursor
   cursor=untilAt
  end
 end
 for index in pairs(f.buckets) do if index<m-14 then f.buckets[index]=nil end end
 f.at=now
 f.wasInfinite=modeState.cur=="infinite" and f.confirmedInfinite==true
  and not Smart.story.active and not raidProgress.active
  and not raidProgress.preparing and not raidProgress.needsLeave and not f.infPaused
end
function Smart.infRate()
 Smart.tickFarm()
 local sec,gems,count=0,0,0
 for _,b in pairs(Smart.farm.buckets) do
  sec=sec+b.seconds;gems=gems+b.gems;count=count+b.clears
 end
 if sec<180 or count<3 then return nil,sec,count,gems end
 return gems*3600/sec,sec,count,gems
end
function Smart.raidRate(diff)
 local row=Smart.farm.raids[diff]
 local sec,gems,n=0,0,0
 for _,sample in ipairs(row and row.samples or {}) do
  if os.clock()-sample.at<=3600 then
   sec=sec+sample.seconds;gems=gems+sample.gems;n=n+1
  end
 end
 if n<3 or sec<=0 then return nil,n end
 return gems*3600/sec,n
end
function Smart.endRaid(attempt,won,gems)
 local r=raidProgress
 r.active=nil
 r.needsLeave=true
 r.pendingSample={diff=attempt.diff,started=attempt.started,won=won,gems=gems}
 if won then
  r.bestCleared=math.max(r.bestCleared,attempt.diff)
  r.nextDiff=r.bestCleared+1
  r.complete=r.bestCleared>=#(Modules.Raid.Diffs or {})
  if r.loss and r.loss.diff<=r.bestCleared then r.loss=nil end
 elseif attempt.diff>r.bestCleared then
  r.loss={diff=attempt.diff,snapshot=attempt.snapshot,checkedAt=os.clock()}
  r.nextDiff=r.bestCleared+1
 else
  -- A replay loss must not erase the higher challenge or the saved clear.
  r.farmBackoffUntil=os.clock()+600
  r.farmMode="infinite"
 end
 Smart.saveRaid()
 Smart.tickFarm()
end
function Smart.finishRaidSample()
 local sample=raidProgress.pendingSample
 raidProgress.pendingSample=nil
 if not sample then return end
 raidProgress.lastReadyAt=os.clock()
 local gems=tonumber(sample.gems)
 if not gems or gems<0 or gems>=math.huge then return end
 local rows=Smart.farm.raids
 local row=rows[sample.diff]
 if not row then row={samples={}};rows[sample.diff]=row end
 row.samples[#row.samples+1]={gems=gems,seconds=math.max(1,os.clock()-sample.started),win=sample.won,at=os.clock()}
 while #row.samples>5 do table.remove(row.samples,1) end
 local rate,n=Smart.raidRate(sample.diff)
 log("raid sample",sample.diff,"gems",gems,"seconds",math.floor(row.samples[#row.samples].seconds),
  "gems/h",rate and math.floor(rate) or ("sampling "..n.."/3"))
end
-- A native repeat is expected only after a real result countdown. Keep the
-- just-finished sample open until the game actually starts or exits the Raid.
function Smart.nativeResult(attempt,payload,won)
 local delay=tonumber(payload.autoIn)
 if not attempt.native and Smart.nativeDesired~=true and not delay then return end
 local r=raidProgress
 local keep=false
 if attempt.native and won and delay and delay>=0 and delay<120 and Smart.keepNativeRaid then
  local ok,decision=pcall(Smart.keepNativeRaid,attempt)
  keep=ok and decision==true
 end
 r.awaitNative={boss=attempt.boss,diff=attempt.diff,snapshot=attempt.snapshot,team=attempt.team,
  continue=keep,earliest=os.clock()+.05,
  deadline=os.clock()+math.clamp(delay or 0,0,120)+20,nativeUntil=attempt.nativeUntil}
 if keep then
  r.needsLeave=false;r.farmMode="raid"
 else
  Smart.setNativeRaid(false,nil,false);r.needsLeave=true
 end
end

function Smart.nativeStart(payload)
 local r=raidProgress
 local w=r.awaitNative
 if not w or type(payload)~="table" or payload.state~="fight" or type(payload.raid)~="table"
  or payload.raid.boss~=w.boss or tonumber(payload.raid.diff)~=w.diff
  or tonumber(payload.raid.leader)~=LocalPlayer.UserId or os.clock()<w.earliest then return end
 -- If a server repeat races the OFF request, track that actual fight too;
 -- never equip or manually create another party while it runs.
 Smart.finishRaidSample()
 r.awaitNative=nil;r.needsLeave=false;r.lastReadyAt=nil
 r.active={diff=w.diff,boss=w.boss,snapshot=w.snapshot,team=w.team,
  started=os.clock(),kind="farm",native=w.continue,nativeUntil=w.nativeUntil}
 r.farmMode="raid";Smart.farm.infPaused=true
 if not w.continue then Smart.setNativeRaid(false,nil,false) end
 log("native raid started:",w.boss,"difficulty",w.diff)
end

-- Recheck the actual switch during an active Raid as well. Some servers
-- acknowledge the setting only after party creation or battle entry.
function Smart.syncActiveRaidAuto(data)
 local attempt=raidProgress.active
 if not apl.alive or not attempt or not attempt.native or not isEnabled("Raid") then return end
 if Smart.nativeSetting(data)==true then return end
 if os.clock()-(Smart.nativeSentAt or -math.huge)>=5 then
  Smart.setNativeRaid(true,data,false)
 end
end

function Smart.recordReplay(attempt,payload)
 if attempt.kind~="gear" and attempt.kind~="gems" then return end
 if type(payload.win)~="boolean" then return end
 local gems=tonumber(payload.gems)
 if payload.win==false then gems=0 end
 if not gems or gems<0 or gems>=math.huge then return end
 local key=Smart.storyKey(attempt.stage,attempt.diff)
 local row=Smart.farm.replays[key]
 if not row then row={stage=attempt.stage,diff=attempt.diff,samples={}};Smart.farm.replays[key]=row end
 -- Count battle time plus conservative exit/selection allowance (15 sec).
 row.samples[#row.samples+1]={gems=gems,seconds=math.max(1,os.clock()-attempt.started)+15,
  win=payload.win,at=os.clock(),power=attempt.power}
 while #row.samples>4 do table.remove(row.samples,1) end
end
function Smart.replayRate(row)
 local sec,gems,wins=0,0,0
 for _,s in ipairs(row.samples) do
  if os.clock()-s.at<=3600 then
   sec=sec+s.seconds;gems=gems+s.gems
   if s.win then wins=wins+1 end
  end
 end
 if wins<2 or sec<=0 then return nil,wins end
 return gems*3600/sec,wins
end
function Smart.storyResult(payload)
 local a=Smart.story.active
 if not a or type(payload)~="table" or tostring(payload.stage)~=tostring(a.stage) then return end
 local diff=payload.diff
 if type(Modules.Story.DiffId)=="function" and diff~=nil then
  local ok,id=pcall(Modules.Story.DiffId,diff)
  if ok and id~=nil then diff=id end
 end
 if tostring(diff)~=tostring(a.diff) then return end
 Smart.story.active=nil
 local key=Smart.storyKey(a.stage,a.diff)
 if payload.win==false and a.power>0 then
  Smart.story.losses[key]={power=a.power,at=os.clock()}
 elseif payload.win==true then Smart.story.losses[key]=nil end
 Smart.recordReplay(a,payload)
 Smart.tickFarm()
end

local function setMode(mode, lockSec)
	modeState.cur = mode
	modeState.expire = os.clock() + (MODE_TIMEOUTS[mode] or 600)
	if lockSec then
		modeState.lock = os.clock() + lockSec
	end
	Smart.tickFarm()
end

local function onBattleEvent(event, payload)
	if event == "state" or event == "wave" then
  if event=="state" then Smart.nativeStart(payload) end
		local matched = nil
		if type(payload) == "table" then
			for k, modeName in pairs(MODE_MAP) do
				if payload[k] ~= nil then
					matched = modeName
					break
				end
			end
		end
  -- "cleared" rewards are Infinite-only when normal wave state is confirmed.
  Smart.farm.confirmedInfinite = not matched and type(payload)=="table"
   and tonumber(payload.wave)~=nil and not payload.secret and not payload.speedrun
  if matched then
   setMode(matched)
  elseif modeState.lock <= os.clock() then
   modeState.cur = "infinite"
  end
  Smart.tickFarm()
 elseif event == "cleared" then
  if type(payload)=="table" and modeState.cur=="infinite" and Smart.farm.confirmedInfinite
   and not Smart.story.active and not raidProgress.active and not raidProgress.preparing
   and not raidProgress.needsLeave and not Smart.farm.infPaused and not payload.secret and not payload.run then
   local special=false
   for k in pairs(MODE_MAP) do if payload[k] then special=true;break end end
   local gems=tonumber(payload.gems)
   if not special and gems and gems>=0 and gems<math.huge then
    Smart.tickFarm()
    local b=Smart.bucket(math.floor(os.clock()/60))
    b.gems=b.gems+gems;b.clears=b.clears+1
   end
  end
 elseif event == "storyend" then
  Smart.storyResult(payload)
  if type(payload) == "table" then
			if payload.win == false then
				lossTimes.story = os.clock()
				log("story lost at stage", payload.stage)
			end
			if payload.win and payload.gems then
				log("story stage", payload.stage, "cleared +" .. tostring(payload.gems) .. " gems")
			end
		end
		-- Exit the result screen before selecting another eligible stage.
		storyNeedsLeave = true
		modeState.expire = os.clock() + 5
	elseif event == "rushend" then
		-- Count every completed run, including losses or early quits.
		apl.bossRushNextAt = math.max(apl.bossRushNextAt, os.clock() + TIMINGS.BossRushInterval)
		if type(payload) == "table" then
			if payload.result ~= "win" then
				lossTimes.rush = os.clock()
			end
			log("boss rush", payload.result, "reached", payload.reached, "/", payload.of)
			modeState.expire = os.clock() + 5
		end
	elseif event == "raidend" then
  local attempt=raidProgress.active
  if attempt and type(payload)=="table" and payload.boss==attempt.boss and
   (payload.diff==nil or tonumber(payload.diff)==attempt.diff) then
   local won=payload.result=="win" or payload.win==true
   local known=payload.result~=nil or payload.win~=nil
   if known then
    local gems=tonumber(payload.gems)
    if not won and gems==nil then gems=0 end
    Smart.endRaid(attempt,won,gems)
    Smart.nativeResult(attempt,payload,won)
    log("raid",won and "won" or "lost",attempt.diff)
   end
  end
  modeState.expire=os.clock()+5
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
	if raidProgress.active or Smart.story.active or (raidProgress.awaitNative and raidProgress.awaitNative.continue) then return false end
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
	-- Low-visual-load settings from the in-game Settings UI.
	-- FX uses enum 1 for OFF, unlike the boolean damage numbers and flashes.
	if type(data.opts) == "table" then
		if data.opts.nums ~= false then fireRemote("Setting", "opt", { "nums", false }) end
		if data.opts.fx ~= 1 then fireRemote("Setting", "opt", { "fx", 1 }) end
		if data.opts.flash ~= false then fireRemote("Setting", "opt", { "flash", false }) end
	end
	-- Built-in Story auto-next/repeat would bypass the per-stage power check.
	if isEnabled("Story") and (data.storyAuto == true or data.storyAuto == "repeat") then
		fireRemote("Setting", "storyAuto", false)
	end
 if isEnabled("Raid") and Smart.nativeSetting(data)~=(Smart.nativeDesired==true) then
  Smart.setNativeRaid(Smart.nativeDesired==true,data,false)
 end
	if isEnabled("Boss Rush") and data.opts and data.opts.rushAuto ~= true then
		fireRemote("Setting", "opt", { "rushAuto", true })
	end
end

local claimedMilestones = {}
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

	-- The game's achievement and fighter-index reward buttons both use
	-- Claim("milestone", id). Use current progress, not static reward thresholds.
	data = getData() or data
	local meta = Modules.Meta
	local seen = {}
	for _, list in ipairs({meta.Achievements or {}, meta.IndexRewards or {}, meta.Milestones or {}}) do
		for _, milestone in pairs(list) do
			if not apl.alive then return end
			local id = milestone.id
			if id and not seen[id] then
				seen[id] = true
				if not claimedMilestones[id] and not (data.ms and data.ms[id]) then
					local ok, prog = pcall(meta.MilestoneProgress, data, milestone)
					local goal = tonumber(milestone.goal)
					local progress = ok and tonumber(prog)
					if progress and goal and progress >= goal then
						local res = invokeRemote("Claim", "milestone", id)
						if res and res.ok then
							claimedMilestones[id] = true
							log(milestone.sec == "index" and "index reward" or "achievement", milestone.text or id)
						end
						task.wait(0.3)
						data = getData() or data
					end
				end
			end
		end
	end
end

-- Only confirmed redemptions (or an explicit terminal response) are completed.
-- Unknown errors and level requirements are retried without blocking farming.
local codeStates = {}
local codeMinLevel = {MERRYCHRISTMAS = 25, PIXELMAS = 25, CONTRACTQUEEN = 25}
local function redeemCodes(data)
	if type(config.Codes) ~= "table" then return end
	local level = tonumber(data.level) or 1
	for _, entry in ipairs(config.Codes) do
		if not apl.alive then return end
		if type(entry) == "string" then
			local code = entry:match("^%s*(.-)%s*$")
			local minimum = codeMinLevel[code] or 1
			local state = codeStates[code]
			local now = os.clock()
			-- MASKSANDREAPERS has conflicting published level requirements;
			-- try it early, and retry at level 25 if the first attempt failed.
			local reachedLevel = state and state.level < 25 and level >= 25
			if code ~= "" and level >= minimum and
				(not state or (not state.done and (now >= state.retryAt or reachedLevel))) then
				local res = invokeRemote("Code", code)
				local message = tostring(res and res.msg or "")
				local lower = message:lower()
				local alreadyUsed = lower:find("already", 1, true) and
					(lower:find("redeem", 1, true) or lower:find("used", 1, true) or lower:find("claim", 1, true))
				local expired = lower:find("expired", 1, true) ~= nil
				local success = res and res.ok == true
				codeStates[code] = {
					done = success or alreadyUsed ~= nil or expired,
					retryAt = now + 600,
					level = level,
				}
				log("code", code, success and "OK" or (message ~= "" and message or "retry later"))
				task.wait(1)
			end
		end
	end
end

-- Target pool: front left, front right, back left, back right.
-- Match both forms so a not-yet-awakened hero still counts as owned.
local TARGETS = {
	{ name = "Wrath Shield Hero", role = "tank", aliases = {"Wrath Shield Guardian", "Shield Guardian", "Shield Hero"} },
	{ name = "Twin Wolf Lord", role = "dps", aliases = {"White Wolf"} },
	{ name = "Requiem Gangster", role = "healer", aliases = {"Requiem Gangstar", "Golden Gangstar"} },
	{ name = "King of Curses", role = "dps", aliases = {"Lord of Curses", "Cursed King"} },
	{ name = "Demon Lord of Tempest", role = "dps", aliases = {"Demon Lord of the Storm", "Demon Lord of the Tempest", "Storm Slime", "Tempest Slime"} },
	{ name = "Conqueror of Flames", role = "dps", aliases = {"Masked Flame Swordswoman", "Masked Flame Swordsman", "Flame Unmasked"} },
	{ name = "Bankai Captain", role = "healer", aliases = {"Unbound Captain", "Braided Captain"} },
	{ name = "Chief of Kingdom of Science", role = "support", aliases = {"Chief of the Kingdom of Science", "Chief of the Science Village", "Stone World Scientist"} },
}
local function normalizeName(value)
	return tostring(value or ""):lower():gsub("[^%w]", "")
end
local function matchesTarget(target, name)
	local key = normalizeName(name)
	if key == normalizeName(target.name) then return true end
	for _, alias in ipairs(target.aliases) do
		if key == normalizeName(alias) then return true end
	end
	return false
end
local function targetIndex(data, uid)
	local base = Modules.Defs.Chars and Modules.Defs.Chars[uid]
	local _, baseForm = pcall(Modules.Defs.Form, uid, false)
	local _, evolvedForm = pcall(Modules.Defs.Form, uid, true)
	for i, target in ipairs(TARGETS) do
		if matchesTarget(target, type(baseForm) == "table" and baseForm.name)
			or matchesTarget(target, type(evolvedForm) == "table" and evolvedForm.name)
			or matchesTarget(target, type(base) == "table" and base.name) then
			return i
		end
	end
end
-- The live catalog is authoritative for new units. Wiki kit distinctions resolve
-- utility heroes even when an older version labels every buffer as HEALER.
local roleByName = {}
for role, names in pairs({
	support = {"Stone World Scientist", "Chief of Kingdom of Science", "Chief of the Kingdom of Science",
		"Chief of the Science Village", "White Hawk", "Wing of Darkness", "Sleigh Beggy", "Dragon's Curse",
		"Water Goddess", "Goddess of the Sacred Flood", "Contract Queen", "Krampus",
		"Sky Dragon Slayer", "Sky Wyrm Healer", "Dragon Force Slayer", "Seal Mage", "Anti-Bird Seal Mage"},
	healer = {"Golden Gangstar", "Requiem Gangster", "Requiem Gangstar", "Braided Captain",
		"Bankai Captain", "Unbound Captain", "Silver Princess", "Goddess of Light", "Hairpin Healer",
		"Rejection Princess", "Cleaver Doctor", "No-Death Doctor", "Reindeer Doctor", "Monster Point Doctor",
		"Surgeon Pirate", "Room Surgeon"},
	dps = {"Wind Spirit Mage", "Spirit Saint", "Devil's Footprints", "All-Creation Devil",
		"Masked Flame Swordswoman", "Conqueror of Flames", "Flame Unmasked"},
}) do
	for _, name in ipairs(names) do roleByName[normalizeName(name)] = role end
end
local function resolveRole(uid, base, form, target)
	if target then return TARGETS[target].role end
	local role = roleByName[normalizeName(type(form) == "table" and form.name)]
		or roleByName[normalizeName(type(base) == "table" and base.name)]
	if role then return role end
	local ok, live = pcall(Modules.Defs.Role, uid)
	if ok and (live == "tank" or live == "dps" or live == "healer" or live == "support") then return live end
	local class = type(form) == "table" and form.class or (type(base) == "table" and base.class)
	if class == "tank" or class == "healer" or class == "support" then return class end
	if class == "fighter" or class == "ranged" then return "dps" end
	return "unknown"
end
local function heroInfo(data, uid)
	local evolved = data.evo and data.evo[uid] == true
	local _, form = pcall(Modules.Defs.Form, uid, evolved)
	local base = Modules.Defs.Chars and Modules.Defs.Chars[uid]
	local idx = targetIndex(data, uid)
	return { k = uid, p = heroPower(data, uid), target = idx, evolved = evolved,
		name = type(form) == "table" and form.name or (base and base.name) or tostring(uid),
		role = resolveRole(uid, base, form, idx) }
end
local function targetRoster(data)
	local found = {}
	for uid in pairs(data.owned or {}) do
		local hero = heroInfo(data, uid)
		local old = hero.target and found[hero.target]
		if hero.target and (not old or hero.p > old.p or (hero.p == old.p and tostring(uid) < tostring(old.k))) then
			found[hero.target] = hero
		end
	end
	return found
end
local function readyRaid(found)
	for i = 5, 8 do if not found[i] then return false end end
	return true
end
local function allTargets(found)
	for i = 1, 8 do if not found[i] then return false end end
	return true
end
local function awakenReq(uid)
	local ok, req = pcall(Modules.Defs.AwakenReq, uid)
	return ok and type(req) == "table" and req or nil
end
local function awakenReserve(data)
	local amount = 0
	for _, hero in pairs(targetRoster(data)) do
		if not hero.evolved then
			local req = awakenReq(hero.k)
			-- Unknown prices must not cause accidental spending.
			if not req then return math.huge end
			amount = amount + (tonumber(req.gems) or 0)
		end
	end
	return math.max(amount, tonumber(config.GemReserve) or 0)
end

-- The standard banner uses the same Mythic pity across normal and free pulls.
-- Data fields: Defs.PityOf(data) / data.pity.mythic; standard guarantee 5000.
-- Verified catalog keys: "tempest" (Storm Slime -> Demon Lord of the Storm)
-- and "flamemask" (Masked Flame Swordswoman -> Flame Unmasked).
function Smart.readPity(data)
 if type(data)~="table" or type(data.pity)~="table" then return nil end
 if data.pity.mythic~=nil then
  local raw=tonumber(data.pity.mythic)
  if not raw or raw~=raw or raw<0 or raw>=math.huge then return nil end
 end
 local ok,pity=pcall(Modules.Defs.PityOf,data)
 pity=ok and tonumber(pity) or nil
 if not pity or pity~=pity or pity<0 or pity>=math.huge then return nil end
 return math.floor(pity)
end
function Smart.featuredTarget(key,data)
 if key=="tempest" then return "Demon Lord" end
 if key=="flamemask" then return "Flame Unmasked" end
 local ix=type(key)=="string" and targetIndex(data,key) or nil
 if ix==5 then return "Demon Lord" end
 if ix==6 then return "Flame Unmasked" end
 return nil
end
function Smart.summonGate(data)
 local pity=Smart.readPity(data)
 if not pity then return false,nil,nil,"Pity unavailable" end
 -- Never send another pull on a stale client snapshot after a successful roll.
 local pending=Smart.summon.pending
 if pending then
  local rolls=tonumber(data.rolls)
  if pity~=pending.pity or (pending.pity<10 and rolls and pending.rolls and rolls>pending.rolls) then
   Smart.summon.pending=nil
  else return false,pity,nil,"Waiting for updated pity" end
 end
 local ok,featured,ends=pcall(Modules.Banner.FeaturedNow)
 if not ok or type(featured)~="string" or not (Modules.Defs.Chars and Modules.Defs.Chars[featured]) then
  return false,pity,nil,"Waiting for banner data"
 end
 if pity>=4950 then
  local target=Smart.featuredTarget(featured,data)
  if not target then return false,pity,featured,"Wait for Demon Lord / Flame Unmasked" end
  -- FeaturedNow falls back to a catalog entry when the live attribute is
  -- absent. At protected pity, require the actual server-published banner
  -- and enough time to avoid sending a pull during the rotation boundary.
  local attrOk,live,liveEnds=pcall(function()
   return ReplicatedStorage:GetAttribute("FeaturedMythic"),ReplicatedStorage:GetAttribute("FeaturedEnds")
  end)
  local nowOk,now=pcall(Modules.Banner.Now)
  if not attrOk or live~=featured or type(liveEnds)~="number" or type(ends)~="number"
   or not nowOk or not tonumber(now) or math.min(liveEnds,ends)-tonumber(now)<=5 then
   return false,pity,featured,"Waiting for confirmed banner"
  end
 end
 return true,pity,featured,nil
end
local function rollBanner(isFree,data)
 local allowed,pity,featured,reason=Smart.summonGate(data)
 if not allowed then return nil,reason end
 local beforeRolls=tonumber(data.rolls)
 local res
 -- Keep the existing normal-luck tier. No spending on gold/diamond or Robux.
 if isFree then res=invokeRemote("Roll",10,nil,"free",featured,nil)
 else res=invokeRemote("Roll",10,nil,nil,featured,"normal") end
 if res and res.ok then
  Smart.summon.pending={pity=pity,rolls=beforeRolls}
 end
 return res
end
local function autoSummon(data)
 -- Free pulls can also consume the shared guarantee; check before both paths.
 local current=getData() or data
 if not Smart.summonGate(current) then return end
 local okFree,freeLeft=pcall(function()
  return Modules.Defs.FreeLeft(current,Modules.Banner.Now())
 end)
 if okFree and tonumber(freeLeft) and freeLeft<=0 then
  local res=rollBanner(true,current)
  if not (res and res.ok) then return end
  log("free summon",res.ok,res.msg)
  task.wait(2.2)
 end
 for _=1,5 do
  if not apl.alive then return end
  current=getData()
  if not current or not Smart.summonGate(current) then return end
  local okCost,cost=pcall(function()
   return Modules.Defs.SummonCost(current,10,nil,Modules.Defs.Tier("normal"))
  end)
  cost=okCost and tonumber(cost) or nil
  if not cost or cost<=0 then return end
  local budget=Smart.resourceBudget(current,cost)
  local reserve=budget.awaken+budget.gearReserve
  if (tonumber(current.gems) or 0)-reserve<cost then return end
  for _,hero in pairs(targetRoster(current)) do
   if not hero.evolved then
    local ok,can=pcall(Modules.Defs.CanAwaken,current,hero.k)
    if ok and can then return end
   end
  end
  local res=rollBanner(false,current)
  if not (res and res.ok) then return end
  task.wait(2.2)
 end
end
local function levelOf(data, uid)
	local ok, lv = pcall(Modules.Defs.LevelOf, data, uid)
	return ok and tonumber(lv) or 0
end
local function orderedTargets(data)
	local found = targetRoster(data)
	local list = {}
	for i = 1, 8 do if found[i] then table.insert(list, found[i]) end end
	return list
end
local function upgradeHeroes(data)
	local cur = data
	-- Pool units only: try crafting the required medal where the game permits it.
	for _, hero in ipairs(orderedTargets(cur)) do
		if not apl.alive then return end
		if not hero.evolved then
			local req = awakenReq(hero.k)
			if req and req.medal and levelOf(cur, hero.k) >= (tonumber(req.level) or math.huge)
				and (tonumber(cur.medals and cur.medals[hero.k]) or 0) < req.medal then
				local ok, cost = pcall(Modules.Defs.MedalCraftCost, hero.k)
				if ok and tonumber(cost) and (tonumber(cur.ore) or 0) >= cost then
					invokeRemote("Evolve", hero.k, "craftmedal")
					task.wait(0.5)
					cur = getData() or cur
				end
			end
			local ok, can = pcall(Modules.Defs.CanAwaken, cur, hero.k)
			if ok and can then
				local res = invokeRemote("Evolve", hero.k)
				log("awaken", hero.name, res and res.ok, res and res.msg)
				task.wait(0.5)
				cur = getData() or cur
			end
		end
	end
	-- Prefer target heroes for scrolls, first those below their awakening level.
	local scrollOrder = {}
	for _, sc in ipairs(Modules.Balance.Scrolls or {}) do table.insert(scrollOrder, 1, sc.id) end
	for _, scrollId in ipairs(scrollOrder) do
		for _ = 1, 12 do
			if not apl.alive then return end
			local have = tonumber(cur.scrolls and cur.scrolls[scrollId]) or 0
			if have <= 0 then break end
			local target, bestPriority
			local pool = orderedTargets(cur)
			local used = {}
			for _, h in ipairs(pool) do used[h.k] = true end
			for _, uid in ipairs(cur.team or {}) do
				if not used[uid] then table.insert(pool, heroInfo(cur, uid)) end
			end
			for _, h in ipairs(pool) do
				local ok, lv, cap = pcall(Modules.Defs.LevelOf, cur, h.k)
				lv, cap = tonumber(lv), tonumber(cap)
				if ok and lv and cap and lv < cap then
					local priority = (h.target and 100000 or 0) + (h.target and not h.evolved and 10000 or 0) - lv
					if not target or priority > bestPriority then target, bestPriority = h.k, priority end
				end
			end
			if not target then break end
			local res = invokeRemote("Level", "scroll", target, scrollId, math.min(10, have))
			if not (res and res.ok) then break end
			task.wait(0.4)
			cur = getData() or cur
			local after = tonumber(cur.scrolls and cur.scrolls[scrollId]) or 0
			if after >= have then break end
		end
	end
	-- Recheck awakening after scrolls, before stars or paid summons.
	for _, h in ipairs(orderedTargets(cur)) do
		if not apl.alive then return end
		local ok, can = pcall(Modules.Defs.CanAwaken, cur, h.k)
		if not h.evolved and ok and can then
			invokeRemote("Evolve", h.k)
			task.wait(0.5)
			cur = getData() or cur
		end
	end
	for _, h in ipairs(orderedTargets(cur)) do
		for _ = 1, 10 do
			if not apl.alive or (tonumber(cur.dupes and cur.dupes[h.k]) or 0) <= 0 then break end
			local before = tonumber(cur.dupes[h.k]) or 0
			local res = invokeRemote("Level", "dupe", h.k)
			if not (res and res.ok) then break end
			task.wait(0.4)
			cur = getData() or cur
			if (tonumber(cur.dupes and cur.dupes[h.k]) or 0) >= before then break end
		end
	end
end
local function selectMetaTeam(data, forRaid)
	local found, chosen, used = targetRoster(data), {}, {}
	local offset = forRaid and 4 or 0
	for i = 1, 4 do
		local h = found[offset + i]
		if h then chosen[i], used[h.k] = h.k, true end
	end
	if forRaid then return chosen end
	-- While building, fill gaps with the relevant raid-target role or strongest matching hero.
	local roster = {}
	for uid in pairs(data.owned or {}) do table.insert(roster, heroInfo(data, uid)) end
	for i = 1, 4 do
		if not chosen[i] then
			local best, score
			for _, h in ipairs(roster) do
				if not used[h.k] then
					local match = h.role == TARGETS[i].role or (TARGETS[i].role == "support" and h.role == "healer")
					local p = (match and 100000000 or 0) + (h.target and 1000000 or 0) + math.min(h.p, 999999)
					if not best or p > score or (p == score and tostring(h.k) < tostring(best.k)) then best, score = h, p end
				end
			end
			if best then chosen[i], used[best.k] = best.k, true end
		end
	end
	local compact = {}
	for i = 1, 4 do if chosen[i] then table.insert(compact, chosen[i]) end end
	return compact
end
local function sameTeam(a,b)
	if #a ~= #b then return false end
	for i, uid in ipairs(a) do if b[i] ~= uid then return false end end
	return true
end
local function applyBestTeam(data, forRaid)
	local desired = selectMetaTeam(data, forRaid == true)
	if #desired == 0 or (forRaid and #desired ~= 4) then return false end
	if not sameTeam(data.team or {}, desired) then
		fireRemote("SetTeam", desired)
		log(forRaid and "Raid team selected" or "Progression team selected")
	end
	return true
end
local function crestDef(id)
	return id and Modules.Crests and Modules.Crests.Defs and Modules.Crests.Defs[id]
end
-- Explicit progression from the supplied role guide; game IDs are stable across name changes.
Smart.crestPaths = {
 support={"crest_frozen","crest_twin","crest_celestial"},
 healer={"crest_frozen","crest_twin","crest_celestial"},
 tank={"crest_dragon","crest_moon","crest_celestial"},
 dps={"crest_water","crest_susanoo","crest_drums","crest_void"},
}
local function crestScore(role, id)
 local path=Smart.crestPaths[role]
 if not path or not crestDef(id) then return 0,false end
 for i,key in ipairs(path) do if key==id then return i,true end end
 return 0,false
end
function Smart.crestGoal(data, hero)
 local path=Smart.crestPaths[hero.role]
 if not path then return 0 end
 local phase=Smart.guidePhase and Smart.guidePhase(data,hero) or 1
 local goal=phase==3 and #path or (phase==2 and 2 or 1)
 -- Preserve the existing raid-loss recovery goal: aim for the correct Mythic first.
 if raidProgress.loss and hero.target and hero.target>=5 then
  goal=math.max(goal,hero.role=="dps" and 3 or 2)
 end
 return goal
end
local function crestNeedsUpgrade(hero, id, data)
 local score,suitable=crestScore(hero.role,id)
 local goal=Smart.crestGoal(data,hero)
 if goal==0 then return false end
 local def=crestDef(id)
 -- An unrelated Secret is still valuable. Don't sacrifice it for a lower rarity.
 if not suitable and def and tonumber(def.r)==5 and goal<#Smart.crestPaths[hero.role] then return false end
 return not suitable or score<goal
end
local function chooseCrest(hero, old, new)
 local oldScore,oldGood=crestScore(hero.role,old)
 local newScore,newGood=crestScore(hero.role,new)
 if not newGood or (oldGood and newScore<=oldScore) then return false end
 local od,nd=crestDef(old),crestDef(new)
 if od and tonumber(od.r)==5 and (tonumber(nd.r) or 0)<5 then return false end
 return true
end
function Smart.crestHeroes(data)
 local list,seen={},{}
 for _,hero in ipairs(orderedTargets(data)) do
  if Smart.crestPaths[hero.role] then list[#list+1]=hero;seen[hero.k]=true end
 end
 for _,uid in ipairs(data.team or {}) do
  if not seen[uid] then
   local hero=heroInfo(data,uid)
   if Smart.crestPaths[hero.role] then list[#list+1]=hero;seen[uid]=true end
  end
 end
 return list,seen
end
local function autoCrests(data)
 if not Modules.Crests or not isEnabled("Traits") then return end
 local list,seen=Smart.crestHeroes(data)
 local pending=data.crestPending
 if type(pending)=="table" then
  if seen[pending.k] then
   local hero=heroInfo(data,pending.k)
   local old=data.crests and data.crests[pending.k]
   invokeRemote("Crest",chooseCrest(hero,old,pending.c) and "replace" or "keep",nil)
  end
  return
 end
 if (tonumber(data.crestTokens) or 0)<(tonumber(Modules.Crests.RollCost) or 1) then return end
 -- Complete everybody's early crest before chasing Mythic/Secret for a single hero.
 local best,lowest
 for _,hero in ipairs(list) do
  local old=data.crests and data.crests[hero.k]
  if crestNeedsUpgrade(hero,old,data) then
   local score,suitable=crestScore(hero.role,old)
   local def=crestDef(old)
   if not suitable and def and tonumber(def.r)==5 then score=#Smart.crestPaths[hero.role]-1 end
   if not best or score<lowest then best,lowest=hero,score end
  end
 end
 if not best then return end
 local res=invokeRemote("Crest","roll",best.k)
 if not (res and res.ok and type(res.res)=="table") then return end
 local rolled=res.res
 if rolled.pending and rolled.old and rolled.key==best.k then
  invokeRemote("Crest",chooseCrest(best,rolled.old,rolled.crest) and "replace" or "keep",nil)
 end
end

local function updateHeroCard(card, data, uid)
	if type(uid) ~= "string" or uid == "" then uid = nil end
	local hero = uid and heroInfo(data, uid)
	card.name.Text = hero and hero.name or "Empty slot"
	local grade = hero and tonumber(data.owned and data.owned[uid]) or 0
	local maxGrade = math.max(1, math.min(10, math.floor(tonumber(Modules.Balance.MaxGrade) or 5)))
	grade = math.clamp(math.floor(grade or 0), 0, maxGrade)
	card.stars.Text = string.rep("★", grade) .. string.rep("☆", maxGrade - grade)
	local imageKey = hero and (tostring(uid) .. ":" .. tostring(hero.evolved)) or ""
	if card.imageKey == imageKey and card.image then
		if card.image.IsLoaded then card.placeholder.Visible = false; return end
		if os.clock() < (card.retryAt or 0) then return end
		card.placeholder.Visible = true
		card.placeholder.Text = "No image"
	end
	if card.imageKey == imageKey and (not hero or os.clock() < (card.retryAt or 0)) then return end
	card.imageKey = imageKey
	card.retryAt = os.clock() + 15
	-- Destroy only the previous sprite; the label is the safe fallback.
	for _, child in ipairs(card.holder:GetChildren()) do
		if child ~= card.placeholder then child:Destroy() end
	end
	card.image = nil
	card.placeholder.Visible = true
	card.placeholder.Text = hero and "No image" or "—"
	if not hero or type(Modules.UI.Sprite) ~= "function" then return end
	-- The existing game helper renders the transparent full-body sprite directly.
	-- No card, rarity color, cosmetic skin, or external image is created/fetched.
	local ok, sprite = pcall(Modules.UI.Sprite, card.holder, uid, hero.evolved == true, {
		Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, 0),
		ZIndex = card.holder.ZIndex + 1, skin = false, full = true,
	})
	if ok and typeof(sprite) == "Instance" and sprite:IsA("ImageLabel") and sprite.Image ~= "" then
		sprite.BackgroundTransparency = 1
		sprite.BorderSizePixel = 0
		sprite.ScaleType = Enum.ScaleType.Fit
		card.image = sprite
		card.placeholder.Visible = not sprite.IsLoaded
		card.placeholder.Text = "Loading..."
	else
		for _, child in ipairs(card.holder:GetChildren()) do
			if child ~= card.placeholder then child:Destroy() end
		end
	end
end
local function updateRaidTimer()
	local loss = raidProgress.loss
	if loss then
		local remaining = math.ceil(math.clamp(3600 - (os.clock() - loss.checkedAt), 0, 3600))
		progressFill.Size = UDim2.new(1 - remaining / 3600, 0, 1, 0)
		timerValue.Text = string.format("%02d:%02d", math.floor(remaining / 60), remaining % 60)
	else
		progressFill.Size = UDim2.new(0, 0, 1, 0)
		timerValue.Text = "—"
	end
end
local function refreshMetaPanel(data)
	local found = targetRoster(data)
	local goal, phase
	for i = 1, 8 do
		local hero = found[i]
		if hero and not hero.evolved then
			local ok, can, why = pcall(Modules.Defs.CanAwaken, data, hero.k)
			phase = "AWAKEN"
			goal = TARGETS[i].name .. (ok and can and ": ready" or (": " .. tostring(why or "check requirements")))
			break
		end
	end
	if not goal then
		for i = 1, 8 do
			if not found[i] then phase, goal = "COLLECT", "Summon " .. TARGETS[i].name break end
		end
	end
	if not goal then phase, goal = "COMPLETE", "All 8 found: summon for stars / improve builds" end
 local diffId=raidProgress.active and raidProgress.active.diff or raidProgress.nextDiff
 if not raidProgress.active and (raidProgress.complete or (raidProgress.loss and raidProgress.farmMode=="raid")) then
  diffId=raidProgress.bestCleared
 end
 local diff=Modules.Raid.Diffs and Modules.Raid.Diffs[diffId]
	local bossKey = Modules.Raid.BossKey
	local boss = Modules.Raid.Bosses and Modules.Raid.Bosses[bossKey]
	local bossName = (bossKey == "raid_gun" and "Gun Devil Raid") or (type(boss) == "table" and boss.name) or "Raid"
	raidTargetText.Text = "Target: " .. bossName .. (diff and (" / " .. tostring(diff.name or diffId)) or "")
	local modeNames = { infinite = "FARMING / INFINITE", story = "STORY", rush = "BOSS RUSH",
		worldboss = "WORLD BOSS", raid = "RAID", unknown = "LOADING" }
	raidModeText.Text = modeNames[modeState.cur] or string.upper(tostring(modeState.cur))
 if raidProgress.active then
  raidModeText.Text="RAID IN PROGRESS"
  phase,goal="RAID","Fighting difficulty "..tostring(diffId)
 elseif raidProgress.loss then
  phase="RAID / FARM"
  goal="Improve team · retry "..tostring(raidProgress.nextDiff)
 elseif readyRaid(found) and not raidProgress.complete and phase=="COMPLETE" then
  phase,goal="RAID","Prepare difficulty "..tostring(diffId)
 end
 local cleared=Modules.Raid.Diffs and Modules.Raid.Diffs[raidProgress.bestCleared]
 raidTitle.Text="RAID PROGRESSION"..(cleared and (" / "..tostring(cleared.name).." CLEARED") or "")
 if (phase=="COLLECT" or phase=="COMPLETE") and Smart.story.active then
  local a=Smart.story.active
  phase="STORY"
  goal=a.name and ("Farm "..a.name) or ("Clear stage "..a.stage.." / D"..a.diff)
 end

 if isEnabled("Summon") and (phase=="COLLECT" or phase=="COMPLETE") then
  local allowed,pity,featured,reason=Smart.summonGate(data)
  if pity and pity>=4950 then
   phase=allowed and "PITY / READY" or "PITY / WAIT"
   goal=tostring(pity).."/5000 · "..(allowed and ("Summon "..(Smart.featuredTarget(featured,data) or "target")) or (reason or "Waiting"))
  elseif not pity then
   phase="PITY / CHECK"
   goal="Waiting for pity data"
  end
 end
 goalTitle.Text = "NEXT GOAL  |  " .. phase
	goalText.Text = goal
	-- Same visual ordering as the reference: back L, back R, front R, front L.
	local order = {3, 4, 2, 1}
	local count = 0
	for _, _ in pairs(found) do count = count + 1 end
	for i = 1, 4 do updateHeroCard(heroCards[i], data, (data.team or {})[order[i]]) end
	metricsText.Text = "Pool " .. count .. "/8   |   Gems " .. tostring(data.gems or 0)
	updateRaidTimer()
end

-- UI-only timer: does not start battles or alter farming/check intervals.
task.spawn(function()
	while apl.alive and statusGui.Parent do
		updateRaidTimer()
		task.wait(1)
	end
end)


-- Strict, ordered hero loadouts. Sources (Update 4.0, checked 2026-12-30):
-- https://loadset.net/games/anime-pixel-legends/heroes/<hero-slug>
-- https://animepixel.wiki/heroes/<hero-slug> and https://animepixel.wiki/gear
-- Item IDs checked against the provided Shared.Equip catalog. In particular:
-- eq_se_brooch = Black Widow Brooch (guide: Arachne Spider Brooch)
-- eq_bl_lanza = Stormbolt Lance (guide: Lanza del Relampago)
-- eq_rd_gun/maw/heart = Arsenal Horror Rifle/Maw/Heart (guide: Gun Devil gear)
-- Higher stages and earlier rows are preferred ONLY when the full pair exists.
-- For incomplete collections use an explicitly listed lower pair, or one listed
-- piece when no pair exists. Never compare unrelated items using raw power.
local GearBuild = {
 weights = {
  dps = { atk=.08, crit=9, critDmg=5, spd=10, sp=7, en=4, ls=2 },
  tank = { hp=.008, dr=18, dodge=14, ls=4 },
  healer = { heal=20, en=12, spd=12, hp=.004, dr=4, dodge=3 },
  support = { en=18, spd=13, hp=.004, dr=4, dodge=3, heal=4 },
 },
 -- Each pair comes from the supplied gear guide. Within a phase the later
 -- upgrade is listed first; no unrelated fallback IDs are auto-equipped.
 profiles = {
  tank={
   early={{"eq_rd_ribs","eq_bl_helm"}},
   mid={{"eq_gb_cloak","eq_s2_hat"},{"eq_tw_mantle","eq_rd_heart"},{"eq_rd_ribs","eq_rd_heart"}},
   late={{"eq_sb_mantle","eq_wb_carapace"}},
  },
  healer={
   early={{"eq_sl_staff","eq_se_brooch"}},
   mid={{"eq_tw_pendant","eq_sl_crown"},{"eq_tw_pendant","eq_rd_heart"},{"eq_sl_staff","eq_rd_heart"}},
   late={{"eq_sb_mantle","eq_sb_throne"},{"eq_ed_flail","glacier_leash"}},
  },
  support={
   early={{"eq_sl_staff","eq_se_brooch"}},
   mid={{"eq_tw_pendant","eq_sl_crown"},{"eq_tw_pendant","eq_rd_heart"},{"eq_sl_staff","eq_rd_heart"}},
   late={{"eq_ed_flail","glacier_leash"},{"eq_sb_mantle","eq_sb_throne"}},
  },
  dps={
   early={{"eq_rd_cannon","eq_db_bracer"}},
   mid={{"eq_rd_cannon","eq_rd_gun"}},
   late={{"eq_gl_staff","eq_tw_scythe"}},
  },
 },
 -- The last row of the DPS guide names specific units, not all damage dealers.
 specificDps={
  numberonehero={
   late={{"eq_n2_scythe","eq_rd_maw"}},
   mid={{"eq_gl_staff","eq_rd_maw"},{"eq_rd_cannon","eq_rd_gun"}},
  },
  soulking={
   late={{"eq_rp_mask","eq_el_lance"}},
   mid={{"eq_gl_staff","eq_tw_scythe"},{"eq_rd_cannon","eq_rd_gun"}},
  },
  maskedsovereign={
   late={{"eq_rp_mask","eq_el_lance"}},
   mid={{"eq_gl_staff","eq_tw_scythe"},{"eq_rd_cannon","eq_rd_gun"}},
  },
  stitchedscythemaster={
   late={{"eq_rp_mask","eq_el_lance"}},
   mid={{"eq_gl_staff","eq_tw_scythe"},{"eq_rd_cannon","eq_rd_gun"}},
  },
  finalmoonfang={
   late={{"eq_rp_mask","eq_el_lance"}},
   mid={{"eq_gl_staff","eq_tw_scythe"},{"eq_rd_cannon","eq_rd_gun"}},
  },
  crimsonlioness={
   late={{"eq_s2_bat","eq_ef_fang"}},
   mid={{"eq_s2_bat","eq_tw_scythe"},{"eq_gl_staff","eq_tw_scythe"},{"eq_rd_cannon","eq_rd_gun"}},
  },
 },
}
function GearBuild.def(piece)
 if type(piece) ~= "table" or not Modules.Equip then return nil end
 local ok, def = pcall(Modules.Equip.Def, piece.t)
 return ok and type(def) == "table" and def or nil
end
function GearBuild.profile(hero)
 local profile=GearBuild.profiles[hero.role]
 if not profile then return nil end
 if hero.role=="dps" then
  local exact=GearBuild.specificDps[normalizeName(hero.name)]
  if exact then return {early=profile.early,mid=exact.mid,late=exact.late} end
 end
 return profile
end
function GearBuild.pairsFor(hero)
 local out,phases={},{}
 local profile=GearBuild.profile(hero)
 if profile then
  for _,phase in ipairs({"late","mid","early"}) do
   for _,pair in ipairs(profile[phase]) do
    out[#out+1]=pair
    phases[#phases+1]=({early=1,mid=2,late=3})[phase]
   end
  end
 end
 return out,phases
end
function Smart.guidePhase(data,hero)
 local worn={}
 for _,gid in pairs((data.equip or {})[hero.k] or {}) do
  local item=(data.gear or {})[gid]
  if type(item)=="table" then worn[item.t]=true end
 end
 local builds,phases=GearBuild.pairsFor(hero)
 for i,pair in ipairs(builds) do
  if worn[pair[1]] and worn[pair[2]] then return phases[i] end
 end
 return 1
end
function GearBuild.compatible(piece, hero)
 if not GearBuild.def(piece) or type(hero)~="table" then return false end
 for _, pair in ipairs(GearBuild.pairsFor(hero)) do
  if pair[1]==piece.t or pair[2]==piece.t then return true end
 end
 return false
end
-- Roll score is used only to compare copies of the SAME whitelisted item.
function GearBuild.score(piece, hero)
 if not GearBuild.compatible(piece, hero) then return 0 end
 local ok, values = pcall(Modules.Equip.Value, piece)
 if not ok or type(values) ~= "table" then return 0 end
 local score = 0
 for key, weight in pairs(GearBuild.weights[hero.role] or {}) do
  score = score + math.max(0, tonumber(values[key]) or 0) * weight
 end
 return score
end
function GearBuild.quality(piece)
	local ok, q = pcall(Modules.Equip.Quality, piece)
	return ok and tonumber(q) or nil
end
function GearBuild.grade(piece)
	local ok, g = pcall(Modules.Equip.Grade, piece)
	return ok and type(g) == "table" and g.id or nil
end
function GearBuild.order(data)
	local rows = {}
	for slot, uid in ipairs(data.team or {}) do
		local hero = heroInfo(data, uid)
		local role = hero.role
		local priority = ({dps=1, tank=2, healer=3, support=4})[role] or 5
		table.insert(rows, {uid=uid, hero=hero, slot=slot, priority=priority})
	end
	table.sort(rows, function(a,b)
		if a.priority ~= b.priority then return a.priority < b.priority end
		if a.priority == 1 and a.slot ~= b.slot then
			-- Front Right is normally the main carry; otherwise retain lineup order.
			if a.slot == 2 or b.slot == 2 then return a.slot == 2 end
		end
		return a.slot < b.slot
	end)
	return rows
end
local function evalHeroWithGear(data, heroUid, equipSlots, knownRole)
	local equipCopy = {}
	for k, v in pairs(data.equip or {}) do equipCopy[k] = v end
	equipCopy[heroUid] = equipSlots
	local candidate = setmetatable({ equip = equipCopy }, { __index = data })
	local ok, stats = pcall(Modules.Meta.FighterStats, candidate, heroUid)
	if not ok or type(stats) ~= "table" then return 0 end
	local role = knownRole or heroInfo(data, heroUid).role
	local hp, atk = tonumber(stats.hp) or 0, tonumber(stats.atk) or 0
	local dr, dodge = tonumber(stats.dr) or 0, tonumber(stats.dodge) or 0
	local gain, sp = tonumber(stats.gain) or 25, tonumber(stats.sp) or 1
	local interval = math.max(0.1, tonumber(stats.interval) or 1)
	local crit, mult = tonumber(stats.crit) or 0, tonumber(stats.critMult) or 1
	if role == "tank" then
		return hp / math.max(0.1, (1-dr)*(1-dodge)) * (1 + (tonumber(stats.ls) or 0))
	elseif role == "healer" then
		return 1000 * gain * (1 + (tonumber(stats.heal) or 0)) / interval + hp * .05
	elseif role == "support" then
		return 1000 * gain / interval + hp * .05
	elseif role == "dps" then
		return atk * (1 + crit * math.max(0,mult-1)) * (0.65 + .35*sp*gain/25) / interval
	end
	return 0
end

-- Equipment is shared between the currently selected four fighters.
-- Only mutate gear while the normal Infinite mode is confirmed; never during
-- Story, Raid, Boss Rush, or another tracked encounter.
local gearState = { lastTeam = nil }
local function canManageGear()
	return apl.alive and isIdle() and modeState.cur == "infinite"
		and not storyNeedsLeave and not raidProgress.needsLeave
end
local function gearSlotsCount()
	return math.max(1, math.floor(tonumber(Modules.Meta.GearSlots) or 2))
end
local function activeGearData(expected)
	if not canManageGear() then return nil end
	local data = getData()
	if type(data) ~= "table" or type(data.team) ~= "table"
		or type(data.gear) ~= "table" or type(data.equip) ~= "table"
		or not sameTeam(data.team, expected) then return nil end
	return data
end
local function waitForGearSlot(expected, uid, slot, desired)
	for _ = 1, 12 do
		local live = activeGearData(expected)
		if not live then return nil end
		local slots = live.equip[uid]
		if ((type(slots) == "table" and slots[slot]) or "") == desired then return live end
		task.wait(0.2)
	end
	return nil
end
local function mapGearOwners(data)
	local owners = {}
	for uid, slots in pairs(data.equip or {}) do
		if type(slots) == "table" then
			for _, gid in pairs(slots) do
				if type(gid) == "string" and gid ~= "" then owners[gid] = uid end
			end
		end
	end
	return owners
end
local function hasBenchGear(data, active)
	for uid, slots in pairs(data.equip or {}) do
		if not active[uid] and type(slots) == "table" then
			for _, gid in pairs(slots) do
				if type(gid) == "string" and gid ~= "" then return true end
			end
		end
	end
	return false
end

-- Preserve manual gear for unclassified heroes. For a
-- classified hero, allocate only named guide pairs and explicitly listed items.
-- Select complete pairs first, then a SINGLE partial piece if none is possible.
function GearBuild.plan(data, slots)
 local result, used, ranks, protected = {}, {}, {}, {}
 local rows = GearBuild.order(data)
 for _,row in ipairs(rows) do
  for _,gid in pairs(data.equip[row.uid] or {}) do
   if GearBuild.compatible(data.gear[gid],row.hero) then protected[gid]=row.uid end
  end
 end
 for _, row in ipairs(rows) do
  if #GearBuild.pairsFor(row.hero)==0 then
   local worn=data.equip[row.uid] or {}
   for slot=1,slots do
    local gid=worn[slot]
    if gid and data.gear[gid] then used[gid]=true end
   end
  end
 end
 for _, row in ipairs(rows) do
  local uid, hero = row.uid, row.hero
  local worn, desired = data.equip[uid] or {}, {}
  local builds, phases = GearBuild.pairsFor(hero)
  for slot=1,slots do desired[slot]="" end
  if #builds==0 then
   for slot=1,slots do
    if data.gear[worn[slot] or ""] then desired[slot]=worn[slot] end
   end
  else
   -- Index all eligible copies in inventory once per hero. Stats/quality are
   -- only tiebreakers within one exact item ID, never across builds.
   local copies={}
   local wornSet={}
   for _, gid in pairs(worn) do wornSet[gid]=true end
   for gid,piece in pairs(data.gear) do
    if type(gid)=="string" and not used[gid] and (not protected[gid] or protected[gid]==uid) and GearBuild.compatible(piece,hero) then
     local val=GearBuild.score(piece,hero)
     local q=GearBuild.quality(piece) or 0
     local prev=copies[piece.t]
     if not prev or val>prev.score+1e-6 or (math.abs(val-prev.score)<=1e-6
      and (q>prev.q+1e-6 or (math.abs(q-prev.q)<=1e-6
       and ((wornSet[gid] and not wornSet[prev.gid]) or ((wornSet[gid]==true)==(wornSet[prev.gid]==true) and gid<prev.gid))))) then
      copies[piece.t]={gid=gid,score=val,q=q}
     end
    end
   end
   -- A previously equipped high-stage piece is never discarded for a lower pair.
   -- Shared items belong to their earliest listed stage for this comparison.
   local itemPhase={}
   for i,pair in ipairs(builds) do
    for _,key in ipairs(pair) do itemPhase[key]=math.min(itemPhase[key] or 3,phases[i]) end
   end
   local floor=1
   for _,gid in pairs(worn) do
    local item=data.gear[gid]
    if item and itemPhase[item.t] and not used[gid] then floor=math.max(floor,itemPhase[item.t]) end
   end
   local selected
   if slots>=2 then
    for i,pair in ipairs(builds) do
     local a,b=copies[pair[1]],copies[pair[2]]
     if a and b and a.gid~=b.gid and phases[i]>=floor then
      selected={a.gid,b.gid}; ranks[uid]=i; break
     end
    end
   end
   if not selected then
    for i,pair in ipairs(builds) do
     for _,key in ipairs(pair) do
      local choice=copies[key]
      if choice and itemPhase[key]>=floor then selected={choice.gid}; ranks[uid]=i+1; break end
     end
     if selected then break end
    end
    -- Before the first named guide piece drops, retain manual equipment only.
    -- Never auto-equip unlisted equipment from inventory.
    if not selected then
     selected={}
     for _,gid in ipairs(worn) do
      if data.gear[gid] and not used[gid] and (not protected[gid] or protected[gid]==uid) then
       selected[#selected+1]=gid
      end
     end
    end
   end
   -- Keep a selected copy in its existing slot, avoiding needless unequip/equip.
   for _,gid in ipairs(selected or {}) do
    for slot=1,slots do if worn[slot]==gid then desired[slot]=gid end end
   end
   for _,gid in ipairs(selected or {}) do
    local placed=false
    for _,current in ipairs(desired) do if current==gid then placed=true end end
    if not placed then
     for slot=1,slots do if desired[slot]=="" then desired[slot]=gid; break end end
    end
    used[gid]=true
   end
  end
  result[uid]=desired
 end
 return result,ranks
end
local function syncGearForTeam(data)
	gearState.lastTeam = nil
	if not Modules.Equip or not canManageGear() or type(data.team) ~= "table" or #data.team == 0 then return nil end
	local expected = table.clone(data.team)
	local curData = activeGearData(expected)
	if not curData or curData.smithPending then return nil end
	if not GearBuild.def({t="eq_ds_gauntlet"}) then return nil end -- live item catalog unavailable
	local active, gearSlots = {}, gearSlotsCount()
	for _, uid in ipairs(expected) do active[uid] = true end
	local desired = GearBuild.plan(curData, gearSlots)
	-- First release bench gear and any active piece moving to a different slot.
	local toRemove = {}
	for uid, slots in pairs(curData.equip) do
		if type(slots) == "table" then
			for slot = 1, gearSlots do
				local gid = slots[slot]
				local want = desired[uid] and desired[uid][slot] or ""
				if type(gid) == "string" and gid ~= "" and gid ~= want then
					table.insert(toRemove, {uid=uid, slot=slot, gid=gid})
				end
			end
		end
	end
	for _, entry in ipairs(toRemove) do
		curData = activeGearData(expected)
		if not curData then return nil end
		local worn = curData.equip[entry.uid]
		if worn and worn[entry.slot] == entry.gid then
			local res = invokeRemote("Gear", "unequip", entry.uid, entry.slot)
			if not (res and res.ok) then return nil end
			curData = waitForGearSlot(expected, entry.uid, entry.slot, "")
			if not curData then return nil end
		elseif worn and worn[entry.slot] and worn[entry.slot] ~= "" then return nil end
	end
	for _, uid in ipairs(expected) do
		for slot = 1, gearSlots do
			curData = activeGearData(expected)
			if not curData then return nil end
			local want = desired[uid][slot]
			local worn = (curData.equip[uid] or {})[slot] or ""
			if want ~= "" and want ~= worn then
				if worn ~= "" or not curData.gear[want] or mapGearOwners(curData)[want] then return nil end
				local res = invokeRemote("Gear", "equip", uid, slot, want)
				if not (res and res.ok) then return nil end
				curData = waitForGearSlot(expected, uid, slot, want)
				if not curData then return nil end
				log("gear", want, "->", heroInfo(curData, uid).name, "slot", slot)
			end
		end
	end
	curData = activeGearData(expected)
	if not curData or hasBenchGear(curData, active) then return nil end
 for _,uid in ipairs(expected) do
  for slot=1,gearSlots do
   if ((curData.equip[uid] or {})[slot] or "")~=(desired[uid][slot] or "") then return nil end
  end
 end
	gearState.lastTeam = expected
	return curData
end

local function ensureTeamGear(data)
	if not isEnabled("Gear") then return data end
	if type(data.team) ~= "table" then return nil end
	local active = {}
	for _, uid in ipairs(data.team) do active[uid] = true end
	if gearState.lastTeam and sameTeam(gearState.lastTeam, data.team) and not hasBenchGear(data, active) then
		return data
	end
	return syncGearForTeam(data)
end
function GearBuild.oreReserve(data)
	local reserve = math.max(0, tonumber(config.GearOreReserve) or 0)
	for _, hero in pairs(targetRoster(data)) do
		if not hero.evolved then
			local req = awakenReq(hero.k)
			if not req then return math.huge end
			if tonumber(req.medal) and req.medal > (tonumber(data.medals and data.medals[hero.k]) or 0) then
				local ok, cost = pcall(Modules.Defs.MedalCraftCost, hero.k)
				if not ok then return math.huge end
				if tonumber(cost) then
					reserve = reserve + math.max(0, tonumber(cost)) * (req.medal - (tonumber(data.medals and data.medals[hero.k]) or 0))
				end
			end
		end
	end
	return reserve
end
function GearBuild.investable(piece, hero)
	return (hero.target ~= nil or GearBuild.specificDps[normalizeName(hero.name)]~=nil) and type(piece) == "table"
		and (tonumber(piece.r) or 0) >= 3
		and GearBuild.compatible(piece, hero)
end
function GearBuild.activeItems(data)
	local list = {}
	for _, row in ipairs(GearBuild.order(data)) do
		for slot, gid in ipairs(data.equip[row.uid] or {}) do
			local piece = data.gear[gid]
			if GearBuild.investable(piece, row.hero) then
				table.insert(list, {gid=gid, uid=row.uid, hero=row.hero, slot=slot})
			end
		end
	end
	return list
end
function GearBuild.readAfter(expected, predicate)
	for _ = 1, 12 do
		local live = activeGearData(expected)
		if not live then return nil end
		if predicate(live) then return live end
		task.wait(.2)
	end
	return nil
end
function GearBuild.resolvePending(data, expected)
	local p = data.smithPending
	if not p then return data end
	if type(p) ~= "table" or type(p.s) ~= "table" then return nil end
	local old = data.gear[p.id]
	local owner = mapGearOwners(data)[p.id]
	if not old or not owner then return nil end
	local active = false
	for _, uid in ipairs(expected) do if uid == owner then active = true end end
	if not active then return nil end -- don't decide a manually opened roll on a bench item
	local hero = heroInfo(data, owner)
	if not GearBuild.investable(old, hero) then
		if not hero.target then return nil end
		-- Keep existing stats; do not accept a roll on an obsolete build item.
		local res = invokeRemote("Gear", "keep")
		if not (res and res.ok) then return nil end
		return GearBuild.readAfter(expected, function(live) return not live.smithPending end)
	end
	local new = table.clone(old)
	new.s = p.s
	local oldScore, newScore = GearBuild.score(old, hero), GearBuild.score(new, hero)
	local oldQ, newQ = GearBuild.quality(old), GearBuild.quality(new)
	if not oldQ or not newQ then return nil end
	local take = newScore > oldScore + 1e-6 and newQ + 1e-6 >= oldQ
	local res = invokeRemote("Gear", take and "take" or "keep")
	if not (res and res.ok) then return nil end
	log("reforge", (GearBuild.def(old) or {}).name or p.id, take and "kept improvement" or "kept old", GearBuild.grade(take and new or old))
	return GearBuild.readAfter(expected, function(live) return not live.smithPending end)
end
function GearBuild.pickReforge(data)
	local rows = GearBuild.activeItems(data)
	-- First bring every worthwhile DPS/tank/healer/support item to A. Only then
	-- invest in S for the main carry. Quality is checked again after every roll.
	for _, row in ipairs(rows) do
		local q = GearBuild.quality(data.gear[row.gid])
		if q and q < .7 then return row end
	end
	local primary
	for _, row in ipairs(rows) do
		if row.hero.role == "dps" then
			primary = primary or row.uid
			local q = GearBuild.quality(data.gear[row.gid])
			if row.uid == primary and q and q < .9 then return row end
		end
	end
end
function GearBuild.reforge(data, expected)
	for _ = 1, 4 do
		if not data or not apl.alive then return nil end
		if data.smithPending then
			data = GearBuild.resolvePending(data, expected)
			if not data then return nil end
		end
		local row = GearBuild.pickReforge(data)
		if not row then break end
		local item = data.gear[row.gid]
		local ok, c = pcall(Modules.Meta.ReforgeCostOf, item)
		local cost = ok and type(c) == "table" and tonumber(c.ore)
		if not cost or cost <= 0 or (tonumber(data.ore) or 0) - GearBuild.oreReserve(data) < cost then break end
		local res = invokeRemote("Gear", "reforge", row.gid)
		if not (res and res.ok) then break end
		data = GearBuild.readAfter(expected, function(live) return type(live.smithPending)=="table" and live.smithPending.id==row.gid end)
		if not data then return nil end
		data = GearBuild.resolvePending(data, expected)
		task.wait(.3)
	end
	return data
end
function GearBuild.spare(data, gid, item)
	local ok, dupes = pcall(Modules.Meta.BreakDupes, data, gid)
	if not ok or type(dupes) ~= "table" then return nil end
	-- Reserve enough copies for every compatible role in the planned pool.
	local keep = 1
	local roles = 0
	for i,t in ipairs(TARGETS) do
  if GearBuild.compatible(item,{target=i,role=t.role,name=t.name}) then roles=roles+1 end
 end
 for _,row in ipairs(GearBuild.order(data)) do
  if not row.hero.target and GearBuild.compatible(item,row.hero) then roles=roles+1 end
 end
	keep = math.max(keep, roles)
	local sameCount = 0
	for _, g in pairs(data.gear) do if type(g)=="table" and g.t==item.t then sameCount=sameCount+1 end end
	if sameCount <= keep then return nil end
	local owners = mapGearOwners(data)
	local oldQ = GearBuild.quality(item)
	if not oldQ then return nil end
	for _, copyId in ipairs(dupes) do
		local copy = data.gear[copyId]
		local q = copy and GearBuild.quality(copy)
		-- Never consume equipped, locked, upgraded, A/S/X, or equally good copies.
		if copyId ~= gid and copy and copy.t == item.t and copy.r == item.r and not copy.lk and not owners[copyId]
			and (tonumber(copy.l) or 0)==0 and q and q < .7 and q < oldQ then
			return copyId
		end
	end
end
function GearBuild.upgrade(data, expected)
	local meta = Modules.Meta
	local max = tonumber(meta.GearMaxLevel) or 5
	local cap = math.min(10, tonumber(meta.GearBreakMax) or 10)
	local actions = 0
	for _, row in ipairs(GearBuild.activeItems(data)) do
		if actions >= 4 then break end
		data = activeGearData(expected)
		if not data or data.smithPending then return nil end
		local item = data.gear[row.gid]
		if item and GearBuild.investable(item, row.hero) and mapGearOwners(data)[row.gid] == row.uid then
			local lv = tonumber(item.l) or 0
   local budget=Smart.resourceBudget(data)
   local gems=(tonumber(data.gems) or 0)-budget.awaken
   -- Fill the target pool first once cheap guide pieces reach +3.
   if lv>=3 and budget.nextGear and budget.nextGear.level<3 then
    gems=-1 -- basic guide pieces take priority over expensive upgrades
   elseif budget.missing>0 and lv>=3 and isEnabled("Summon") then
    gems=gems-(budget.rollCost or math.huge)
   end
			local op, extra
			if lv < max and isEnabled("Upgrade Gear") then
				local ok, cost = pcall(meta.UpgradeCost, item)
				if ok and tonumber(cost) and cost >= 0 and gems >= cost then op = "upgrade" end
			elseif lv >= max and lv < cap and isEnabled("Limit Break Gear")
				and (GearBuild.quality(item) or 0) >= .7 then
				local ok, cost = pcall(meta.BreakCost, item)
				local okNeed, need = pcall(meta.BreakNeed, item)
				if ok and tonumber(cost) and cost >= 0 and gems >= cost and okNeed and need == 1 then
					local copy = GearBuild.spare(data, row.gid, item)
					if copy then op, extra = "limit", {copy} end
				end
			end
			if op then
				local res
				if op=="limit" then res=invokeRemote("Gear", op, row.gid, extra)
				else res=invokeRemote("Gear", op, row.gid) end
				if res and res.ok then
					actions = actions + 1
					data = GearBuild.readAfter(expected, function(live)
						return live.gear[row.gid] and (tonumber(live.gear[row.gid].l) or 0) > lv
					end)
					if not data then return nil end
					log(op, row.hero.name, (GearBuild.def(item) or {}).name or row.gid, "+" .. tostring(data.gear[row.gid].l))
				end
				task.wait(.3)
			end
		end
	end
	return data
end

-- Determine the next actual, purchasable upgrade from the guide-approved gear.
-- Don't reserve for a Limit Break that has no eligible duplicate.
function GearBuild.nextSpend(data)
 if not data or data.smithPending or not Modules.Equip or type(data.gear)~="table"
  or type(data.equip)~="table" or not isEnabled("Gear") then return nil end
 local meta=Modules.Meta
 local best
 for _,row in ipairs(GearBuild.activeItems(data)) do
  local item=data.gear[row.gid]
  local lv=tonumber(item.l) or 0
  local ok,cost,op
  if lv<(tonumber(meta.GearMaxLevel) or 5) and isEnabled("Upgrade Gear") then
   ok,cost=pcall(meta.UpgradeCost,item);op="upgrade"
  elseif lv>=(tonumber(meta.GearMaxLevel) or 5)
   and lv<math.min(10,tonumber(meta.GearBreakMax) or 10)
   and isEnabled("Limit Break Gear") and (GearBuild.quality(item) or 0)>=.7 then
   local needOk,need=pcall(meta.BreakNeed,item)
   if needOk and need==1 and GearBuild.spare(data,row.gid,item) then
    ok,cost=pcall(meta.BreakCost,item);op="limit"
   end
  end
  cost=ok and tonumber(cost) or nil
  if cost and cost>=0 and cost<math.huge then
   local entry={cost=cost,level=lv,uid=row.uid,name=(GearBuild.def(item) or {}).name or row.gid,op=op}
   if not best or (lv<3 and best.level>=3) then best=entry end
  end
 end
 return best
end
function Smart.resourceBudget(data, knownRollCost)
 local found=targetRoster(data)
 local missing=0
 for i=1,#TARGETS do if not found[i] then missing=missing+1 end end
 local awaken=isEnabled("Upgrade Heroes") and awakenReserve(data) or math.max(0,tonumber(config.GemReserve) or 0)
 local roll=knownRollCost
 if not roll and isEnabled("Summon") then
  local ok,cost=pcall(function() return Modules.Defs.SummonCost(data,10,nil,Modules.Defs.Tier("normal")) end)
  if ok then roll=tonumber(cost) end
 end
 if roll and (roll<=0 or roll>=math.huge) then roll=nil end
 local nextGear=GearBuild.nextSpend(data)
 local gearReserve=nextGear and (missing==0 or nextGear.level<3 or not isEnabled("Summon")) and nextGear.cost or 0
 local free=math.max(0,(tonumber(data.gems) or 0)-awaken-gearReserve)
 return {missing=missing,awaken=awaken,rollCost=roll,gearReserve=gearReserve,nextGear=nextGear,free=free}
end
function GearBuild.refreshGemReserve(data)
 apl.gearGemReserve=data and Smart.resourceBudget(data).gearReserve or 0
end

local function autoGear(data)
	if not Modules.Equip or not canManageGear() then return false end
	apl.gearGemReserve=0
	local expected = table.clone(data.team or {})
	if #expected == 0 then return false end
	local curData = activeGearData(expected)
	if not curData then return false end
	if curData.smithPending then
		if not isEnabled("Reforge Gear") then return false end
		curData = GearBuild.resolvePending(curData, expected)
		if not curData then return false end
	end
	curData = syncGearForTeam(curData)
	if not curData then return false end
	if isEnabled("Upgrade Gear") or isEnabled("Limit Break Gear") then
		curData = GearBuild.upgrade(curData, expected)
		if not curData then return false end
	end
	if isEnabled("Reforge Gear") then
		curData = GearBuild.reforge(curData, expected)
		if not curData then return false end
	end
	GearBuild.refreshGemReserve(curData)
	-- No auto-salvage, trading, or selling equipment. Only explicit safe Limit Break duplicates.
	return true
end

-- Kitchen: use the same recipe limits and data source as the in-game UI.
function Smart.autoTaiyaki()
    local kitchen, state = Modules.Ramen, Modules.KitchenState
    local id = "taiyaki"
    if not kitchen or not state or not kitchen.MealById or not kitchen.MealById[id] then return end
    if type(state.IsLoaded) ~= "function" or not state.IsLoaded() then return end
    local duration, maxTime = tonumber(kitchen.Duration), tonumber(kitchen.MaxTime)
    if not duration or not maxTime or duration <= 0 or maxTime < duration then return end
    local function peek()
        local d = state.Peek()
        if type(d) == "table" and type(d.ingr) == "table" and type(d.foods) == "table" then return d end
    end
    -- Require the replicated inventory to acknowledge each action before issuing another.
    local function awaitChange(predicate)
        for _ = 1, 10 do
            if not apl.alive then return nil end
            local d = peek()
            if d and predicate(d) then return d end
            task.wait(0.25)
        end
        return nil
    end
    local data = peek()
    if not data or not apl.alive then return end
    local count = math.floor(tonumber(kitchen.MaxCook(data, id)) or 0)
    if count > 0 then
        local before = kitchen.Food(data, id)
        local result = invokeRemote("Ramen", "cook", id, count)
        if result and result.ok then
            log("cooked", count, "Taiyaki")
            data = awaitChange(function(d) return kitchen.Food(d, id) > before end)
            if not data then return end
        else
            data = peek()
            if not data then return end
        end
    end

    -- Each serving adds an hour. Use only whole servings that fit in the cap.
    -- Taiyaki supersedes other food buffs, as requested; no other recipe is used.
    local maxServings = math.ceil(maxTime / duration)
    local eaten = 0
    for _ = 1, maxServings do
        if not apl.alive then break end
        local meal, left = kitchen.Meal(data)
        local same = meal and meal.id == id
        local timeLeft = same and (tonumber(left) or 0) or 0
        local before = kitchen.Food(data, id)
        if before < 1 or maxTime - timeLeft < duration then break end
        local replace = meal ~= nil and meal.id ~= id
        local result = invokeRemote("Ramen", "eat", id, replace)
        if not (result and result.ok) then break end
        eaten = eaten + 1
        data = awaitChange(function(d)
            local current, remaining = kitchen.Meal(d)
            return current and current.id == id and kitchen.Food(d, id) < before
                and (tonumber(remaining) or 0) > timeLeft
        end)
        if not data then break end
    end
    if eaten > 0 then
        local meal, left = kitchen.Meal(data or peek())
        if meal and meal.id == id then
            log("Taiyaki", "+" .. tostring(eaten) .. " serving(s)", "buff " .. kitchen.TimeText(left))
        else
            log("Taiyaki", "+" .. tostring(eaten) .. " serving(s)")
        end
    end
end

-- Pet progression from the supplied guide (one equipped pet, including Beasts).
-- A higher star count always wins over shiny/roll quality for the same species.
Smart.petGuide = {
 pet_monkey=1,
 pet_bj_slug=2, pet_bj_horse=2,
 pet_bj_ten=3, aurora_wolf=3,
 pet_dragon=4, frost_chimera=4,
}
function Smart.choosePet(data)
 if type(data)~="table" or type(data.petBag)~="table" then return nil end
 local pets=Modules.Pets
 local bySpecies={}
 local function better(a,b,guide)
  if not b then return true end
  if guide and a.tier~=b.tier then return a.tier>b.tier end
  if not guide and a.rarity~=b.rarity then return a.rarity>b.rarity end
  if a.stars~=b.stars then return a.stars>b.stars end
  if a.shiny~=b.shiny then return a.shiny end
  if a.quality~=b.quality then return a.quality>b.quality end
  -- Prefer the already equipped copy on a tie. Stable ID as final tie-break.
  if a.id==data.petId then return b.id~=data.petId end
  if b.id==data.petId then return false end
  return a.id<b.id
 end
 for pid,pet in pairs(data.petBag) do
  if type(pid)=="string" and type(pet)=="table" and type(pet.k)=="string" then
   local okDef,def=pcall(pets.Def,pet.k)
   if okDef and type(def)=="table" and tonumber(def.rarity) then
    local okQ,q=pcall(pets.Quality,pet.k,pet.s)
    local row={id=pid,key=pet.k,name=def.name or pet.k,tier=Smart.petGuide[pet.k] or 0,
     rarity=tonumber(def.rarity),stars=math.max(0,math.floor(tonumber(pet.st) or 0)),
     shiny=pet.sh~=nil,quality=(okQ and tonumber(q)) or 0}
    if better(row,bySpecies[pet.k],false) then bySpecies[pet.k]=row end
   end
  end
 end
 local guided,fallback
 for _,row in pairs(bySpecies) do
  if row.tier>0 and better(row,guided,true) then guided=row end
  if better(row,fallback,false) then fallback=row end
 end
 local best=guided or fallback
 -- Don't downgrade an already equipped rarer, non-guide species just to
 -- jump back to the beginning of the guide. Its higher-star duplicate can still win.
 local current=data.petBag[data.petId or ""]
 local currentBest=type(current)=="table" and bySpecies[current.k] or nil
 if guided and currentBest and currentBest.tier==0 and currentBest.rarity>guided.rarity then
  best=currentBest
 end
 return best and best.id,best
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

	if not apl.alive then return end
 local bestPetId,best = Smart.choosePet(curData)
 if bestPetId and bestPetId ~= curData.petId then
  local res = invokeRemote("Pet", "equip", bestPetId)
  if not (res and res.ok) then return end
  log("pet ->",best.name,tostring(best.stars).." stars")
  -- Update equipped ID before the existing extras routine reads the bag.
  local confirmed
  for _=1,10 do
   if not apl.alive then return end
   local live=getData()
   if live and live.petId==bestPetId then confirmed=live;break end
   task.wait(.25)
  end
  if not confirmed then return end
  curData=confirmed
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
 local power=teamPower(data)
 local blocked
 for _,diff in ipairs(Modules.Story.Diffs or {}) do
  local okDiff,unlocked=pcall(Modules.Story.DiffUnlocked,data,diff.id)
  local okProg,prog=pcall(Modules.Story.Prog,data,diff.id)
  if okDiff and unlocked and okProg and type(prog)=="table" then
   for stage=1,(Modules.Story.Count or 0) do
    local okStage,open=pcall(Modules.Story.Unlocked,prog,stage)
    if okStage and open and (tonumber(prog[stage]) or 0)==0 then
     local okRec,rec=pcall(Modules.Story.RecPower,stage,diff.id)
     rec=okRec and tonumber(rec) or nil
     local need=Smart.storyNeed(stage,diff.id,rec)
     local pick={stage=stage,diff=diff.id,recommended=rec,need=need,power=power,
      retry=Smart.story.losses[Smart.storyKey(stage,diff.id)]~=nil}
     if need<math.huge and power>=need then return pick,pick end
     blocked=blocked or pick
     break
    end
   end
  end
 end
 return nil,blocked
end
function Smart.startStory(data,pick,kind)
 if Smart.story.active or not pick or not pick.stage or not pick.diff then return false end
 local okRec,rec=pcall(Modules.Story.RecPower,pick.stage,pick.diff)
 local power=teamPower(data)
 local need=Smart.storyNeed(pick.stage,pick.diff,okRec and tonumber(rec) or nil)
 if need>=math.huge or power<need or data.storyAuto==true or data.storyAuto=="repeat" then return false end
 local a={stage=pick.stage,diff=pick.diff,kind=kind,power=power,started=os.clock(),name=pick.name}
 Smart.story.active=a
 Smart.tickFarm()
 local res=invokeRemote("Story","start",pick.stage,pick.diff)
 if res and res.ok then
  if kind~="progress" then Smart.farm.nextReplayAt=os.clock()+600 end
  if Smart.story.active==a then setMode("story",20) end
  log("story",kind,pick.stage,"difficulty",pick.diff,kind=="gear" and pick.name or "")
  return true
 end
 if Smart.story.active==a then Smart.story.active=nil end
 Smart.tickFarm()
 lossTimes.story=os.clock()
 log("story start refused:",res and res.msg)
 return false
end
local function tryStory(data)
 local pick,goal=nextStoryStage(data)
 Smart.story.goal=goal
 if isInLossBackoff("story") then return false end
 if data.storyAuto==true or data.storyAuto=="repeat" then
  fireRemote("Setting","storyAuto",false)
  return false
 end
 if not pick then return false end
 return Smart.startStory(data,pick,"progress")
end

-- Craft or replay only a known Story map with guide-listed gear missing
-- from the current lineup. New Story and Raid still take priority.
function GearBuild.farmPick(data)
	local story, equip = Modules.Story, Modules.Equip
	if not equip or type(equip.Order) ~= "table" or type(story.Diffs) ~= "table" then return nil end
	local safe = {}
	local power = teamPower(data)
	for _, diff in ipairs(story.Diffs) do
		local ok, open = pcall(story.DiffUnlocked, data, diff.id)
		local okProg, prog = pcall(story.Prog, data, diff.id)
		if ok and open and okProg and type(prog) == "table" then
			for stage = 1, (tonumber(story.Count) or 0) do
				if (tonumber(prog[stage]) or 0) > 0 then
					local okStage, unlocked = pcall(story.Unlocked, prog, stage)
					local okRec, rec = pcall(story.RecPower, stage, diff.id)
					local st = type(story.Stages) == "table" and story.Stages[stage]
					if okStage and unlocked and okRec and tonumber(rec) and rec > 0 and power >= Smart.storyNeed(stage,diff.id,tonumber(rec)) and st then
						local okMap, map = pcall(story.GearMap, st.chapter)
						if okMap and type(map)=="string" then
							local old = safe[map]
							if not old or (diff.id == old.diff and st.boss and not old.boss) then
								safe[map] = {stage=stage, diff=diff.id, boss=st.boss==true, map=map}
							end
						end
					end
				end
			end
		end
	end
	local best, priority
	-- While recovering from a raid loss, target the raid lineup's projected build,
	-- even though the actual farming team stays on Infinite/Story.
	if raidProgress.loss then
		local found=targetRoster(data)
		if readyRaid(found) then
			local lineup=selectMetaTeam(data,true)
			if #lineup==4 then
				local simulation=setmetatable({team=lineup},{__index=data})
				simulation.equip=GearBuild.plan(simulation,gearSlotsCount())
				data=simulation
			end
		end
	end

 local desired,ranks = GearBuild.plan(data,gearSlotsCount())
 local planned=setmetatable({equip=desired},{__index=data})
 local owners=mapGearOwners(planned)
 for _,row in ipairs(GearBuild.order(data)) do
  local builds=GearBuild.pairsFor(row.hero)
  local currentRank=ranks[row.uid] or (#builds+1)
  local available={}
  for gid,item in pairs(data.gear) do
   if type(item)=="table" and GearBuild.compatible(item,row.hero) and (not owners[gid] or owners[gid]==row.uid) then
    available[item.t]=true
   end
  end
  for rank=1,currentRank-1 do
   local pair=builds[rank]
   local missing,canFinish={},true
   for _,key in ipairs(pair) do
    if not available[key] then
     local def=GearBuild.def({t=key})
     local pick=def and safe[def.map]
     -- Story/craft targets only; never start an extra Raid or Boss Rush here.
     -- Named late-game Story secrets are eligible only after a complete mid build.
     local storySecret=(key=="eq_n2_scythe" or key=="eq_s2_bat") and pick and pick.boss
      and Smart.guidePhase(planned,row.hero)>=2
     if pick and tonumber(def.r) and def.r>=3 and (def.r<=5 or storySecret) then
      missing[#missing+1]={key=key,def=def,pick=pick}
     else canFinish=false end
    end
   end
   if #missing>0 and (canFinish or (currentRank>#builds
     and (desired[row.uid][1] or "")=="" and (desired[row.uid][2] or "")=="")) then
    for _,m in ipairs(missing) do
     -- Prefer finishing a pair, then accessible Legendary/Epic upgrades before
     -- rarer Mythic drops. A later phase is eligible only when obtainable.
     local value=(canFinish and 100 or 0)+(#missing==1 and 30 or 0)
      + (m.def.r<=4 and 20 or 0) + (currentRank-rank)/math.max(1,#builds)
      + (row.hero.target and 5 or 0) + (row.hero.role=="dps" and 2 or 0)
     if not priority or value>priority then
      priority=value
      best={key=m.key,name=m.def.name,uid=row.uid,role=row.hero.role,
       stage=m.pick.stage,diff=m.pick.diff,map=m.pick.map}
     end
    end
   end
  end
 end
	if not best and isEnabled("Limit Break Gear") then
		for _, row in ipairs(GearBuild.activeItems(data)) do
			local item=data.gear[row.gid]
			local def=GearBuild.def(item)
			local pick=def and safe[def.map]
			local lv=tonumber(item.l) or 0
			if pick and def.r>=3 and def.r<=4 and lv >= (tonumber(Modules.Meta.GearMaxLevel) or 5)
				and lv < math.min(10,tonumber(Modules.Meta.GearBreakMax) or 10)
				and (GearBuild.quality(item) or 0)>=.7 and not GearBuild.spare(data,row.gid,item) then
				best={key=item.t,name=def.name,uid=row.uid,role=row.hero.role,stage=pick.stage,diff=pick.diff,map=pick.map}
				break
			end
		end
	end
	return best
end
function GearBuild.tryFarm(data)
	if not isEnabled("Gear") or not isEnabled("Farm Gear") or not isEnabled("Story") or not canManageGear()
		or type(data.gear)~="table" or type(data.equip)~="table" or data.smithPending
		or isInLossBackoff("story") then return false end
	if os.clock() < (gearState.nextFarmAt or 0) then return false end
	if data.storyAuto == true or data.storyAuto == "repeat" then return false end
	local okCap, cap = pcall(Modules.Meta.BagCap, data)
	local count=0
	for _ in pairs(data.gear) do count=count+1 end
	if not okCap or not tonumber(cap) or count >= cap-2 then return false end
	local pick = GearBuild.farmPick(data)
	if not pick then gearState.nextFarmAt=os.clock()+60; return false end
	-- Prefer guaranteed crafting using already-earned map fragments.
	local okC, cost = pcall(Modules.Meta.CraftCostOf, pick.key)
	local okM, reached = pcall(Modules.Meta.MapReached, data, pick.map)
	local okF, frags = pcall(Modules.Meta.Frags, data, pick.map)
	if okC and type(cost)=="table" and cost.map==pick.map and tonumber(cost.frags)
		and okM and reached and okF and tonumber(frags) and frags >= cost.frags then
		local res=invokeRemote("Gear","craft",pick.key)
		if res and res.ok then
			log("crafted build gear",pick.name,pick.role)
			gearState.lastTeam=nil
			gearState.nextFarmAt=os.clock()+60
			return true
		end
	end
	-- At most one targeted replay per interval; never repeat the next story stage automatically.
 gearState.nextFarmAt=os.clock()+math.max(600,tonumber(config.GearFarmInterval) or 600)
 return Smart.startStory(data,pick,"gear")
end


function Smart.bestReplay(data, requireEligible)
 local best,bestRate
 local power=data and teamPower(data) or 0
 for _,row in pairs(Smart.farm.replays) do
  local rate=Smart.replayRate(row)
  local eligible=true
  if requireEligible then
   local story=Modules.Story
   local okDiff,open=pcall(story.DiffUnlocked,data,row.diff)
   local okProg,prog=pcall(story.Prog,data,row.diff)
   local okStage,unlocked=pcall(story.Unlocked,prog,row.stage)
   local okRec,rec=pcall(story.RecPower,row.stage,row.diff)
   eligible=okDiff and open and okProg and type(prog)=="table"
    and (tonumber(prog[row.stage]) or 0)>0 and okStage and unlocked and okRec
    and power>=Smart.storyNeed(row.stage,row.diff,tonumber(rec))
   local latest=row.samples[#row.samples]
   -- Old battle timings stop being representative after major power changes.
   if not latest or latest.power<=0 or math.abs(power/latest.power-1)>.2 then eligible=false end
  end
  if rate and eligible and (not bestRate or rate>bestRate) then best,bestRate=row,rate end
 end
 return best,bestRate
end
function Smart.tryEfficiency(data)
 if not isEnabled("Farm Efficiency") or not isEnabled("Story") or not isIdle()
  or modeState.cur~="infinite" or raidProgress.loss or isInLossBackoff("story")
  or os.clock()<(Smart.farm.nextReplayAt or 0) then return false end
 if data.storyAuto==true or data.storyAuto=="repeat" then return false end
 local goal=Smart.story.goal
 if goal and goal.retry and teamPower(data)<goal.need then return false end
 local inf=Smart.infRate()
 local row,rate=Smart.bestReplay(data,true)
 -- Infinite remains the default: sample optional Story replays no more often
 -- than once per 10 min, after real data shows a clear 15% advantage.
 if not inf or not rate or not row or rate<=inf*1.15 then return false end
 Smart.farm.nextReplayAt=os.clock()+600
 return Smart.startStory(data,{stage=row.stage,diff=row.diff},"gems")
end

local function tryBossRush(data)
	-- The server's rest timer may apply only after clearing the rush.
	if os.clock() < apl.bossRushNextAt then
		return false
	end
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
		-- Start the local cooldown immediately; rushend extends it from the finish.
		apl.bossRushNextAt = math.max(apl.bossRushNextAt, os.clock() + TIMINGS.BossRushInterval)
		log("boss rush started:", rush.id)
		setMode("rush", 20)
		return true
	end
	lossTimes.rush = os.clock()
	return false
end

local function raidSnapshot(data, team)
	local snap = {}
	for _, uid in ipairs(team) do
		local hero = heroInfo(data, uid)
		local gear, slots = {}, (data.equip and data.equip[uid]) or {}
		for slot, gid in ipairs(slots) do
			local item = data.gear and data.gear[gid]
			gear[slot] = { id = gid, level = item and item.l or 0, kind = item and item.t or "" }
		end
		local crest = data.crests and data.crests[uid]
		local rank, suitable = crestScore(hero.role, crest)
		snap[uid] = { name = hero.name, level = levelOf(data, uid),
			stars = tonumber(data.owned and data.owned[uid]) or 0,
			trait = crest, traitScore = rank, traitSuitable = suitable,
			traitRarity = crestDef(crest) and tonumber(crestDef(crest).r) or 0, evolved = hero.evolved,
			gear = gear, gearScore = evalHeroWithGear(data, uid, slots), power = hero.p }
	end
	return snap
end
local function improvedTeam(old, current)
	local improved = false
	for uid, h in pairs(current) do
		local before = old[uid]
		if not before then return false end
		-- Do not retry merely because gear changed to a worse set.
		if h.level > before.level or h.stars > before.stars or (h.evolved and not before.evolved)
			or (h.traitSuitable and not before.traitSuitable)
			or (h.traitSuitable and (h.traitScore > before.traitScore or h.traitRarity > before.traitRarity))
			or h.gearScore > before.gearScore * 1.01 or h.power > before.power * 1.01 then
			improved = true
		end
	end
	return improved
end
-- Decide after each result: challenge the next difficulty first; after a
-- failure, compare the highest confirmed clear with actual Infinite income.
function Smart.raidChoice(data,lineup)
 local r=raidProgress
 local max=#(Modules.Raid.Diffs or {})
 if max==0 then return nil end
 r.nextDiff=r.bestCleared+1
 if r.nextDiff<=max then
  if not r.loss then return r.nextDiff,"challenge" end
  if os.clock()-r.loss.checkedAt>=3600 then
   -- Preview the raid lineup with planned gear without actually changing team.
   local preview=setmetatable({team=lineup},{__index=data})
   if isEnabled("Gear") and Modules.Equip and type(data.gear)=="table" and type(data.equip)=="table" then
    preview.equip=GearBuild.plan(preview,gearSlotsCount())
   end
   if improvedTeam(r.loss.snapshot,raidSnapshot(preview,lineup)) then
    return r.nextDiff,"challenge"
   end
   r.loss.checkedAt=os.clock()
   Smart.saveRaid()
  end
 end
 if r.bestCleared<1 or not isEnabled("Farm Efficiency") or os.clock()<(r.farmBackoffUntil or 0) then
  r.samplingInfinite=false
  return nil
 end
 local inf,sec,clears,gems=Smart.infRate()
 -- If waves are very slow, five minutes of actual time still gives a valid baseline.
 if not inf and sec>=300 then inf=(gems or 0)*3600/sec end
 if not inf then r.samplingInfinite=true;return nil end
 r.samplingInfinite=false
 local rate,n=Smart.raidRate(r.bestCleared)
 if not rate then
  -- Use actual reward samples, never a guessed 600/1500 reward. Bound probes
  -- if the reward event is missing or a server refuses the start.
  if r.probeDiff~=r.bestCleared or os.clock()-(r.probeAt or 0)>=600 then
   r.probeDiff=r.bestCleared;r.probeAt=os.clock();r.probes=0
  end
  if (r.probes or 0)<3 then return r.bestCleared,"sample" end
  return nil
 end
 -- Once all challenges are cleared, keep the existing optional Story-replay
 -- optimizer in the comparison too. After a challenge loss, only compare Raid/Infinite.
 if not r.loss and isEnabled("Story") and os.clock()>=(Smart.farm.nextReplayAt or 0)
  and not isInLossBackoff("story") then
  local normal=setmetatable({team=selectMetaTeam(data,false)},{__index=data})
  if isEnabled("Gear") and Modules.Equip and type(data.gear)=="table" and type(data.equip)=="table" then
   normal.equip=GearBuild.plan(normal,gearSlotsCount())
  end
  local _,storyRate=Smart.bestReplay(normal,true)
  if storyRate and storyRate>math.max(rate,inf)*1.15 then return nil end
 end
 if r.farmMode=="raid" then
  if inf>rate*1.10 then return nil end
 elseif rate<=inf*1.10 then return nil end
 return r.bestCleared,"farm"
end
function Smart.keepNativeRaid(attempt)
 if not apl.alive or not isEnabled("Raid") or not isEnabled("Farm Efficiency")
  or os.clock()>=(attempt.nativeUntil or 0) then return false end
 local data=getData()
 if not data or Smart.nativeSetting(data)~=true or not attempt.team or not readyRaid(targetRoster(data))
  or not sameTeam(data.team or {},attempt.team)
  or not sameTeam(selectMetaTeam(data,true),attempt.team) then return false end
 if isEnabled("Gear") then
  if not Modules.Equip or type(data.gear)~="table" or type(data.equip)~="table" or data.smithPending then return false end
  local slots,active=gearSlotsCount(),{}
  local desired=GearBuild.plan(data,slots)
  for _,uid in ipairs(attempt.team) do
   active[uid]=true
   for slot=1,slots do
    if ((data.equip[uid] or {})[slot] or "")~=((desired[uid] or {})[slot] or "") then return false end
   end
  end
  if hasBenchGear(data,active) then return false end
 end
 local diff,kind=Smart.raidChoice(data,attempt.team)
 return diff==attempt.diff and kind=="farm"
end

local function tryRaid(data)
 local r=raidProgress
 if r.active or r.needsLeave or r.awaitNative then return false end
 -- Disable any previously enabled repeat before changing lineup or equipment.
 if Smart.nativeSetting(data)==true or Smart.nativeDesired==true then
  data=Smart.setNativeRaid(false,data,true)
  if not data then return true end
 end
 local found=targetRoster(data)
 if not readyRaid(found) then r.farmMode="infinite";r.lastReadyAt=nil;r.samplingInfinite=false;return false end
 local lineup=selectMetaTeam(data,true)
 local diff,kind=Smart.raidChoice(data,lineup)
 if not diff then r.farmMode="infinite";r.lastReadyAt=nil;return false end
 if not cooldownReady("raidStart",15) then
  -- Retain the chosen raid lineup while waiting; no wasted equipment swaps.
  return r.farmMode=="raid"
 end
 -- Include any gap between leaving one raid and entering the next.
 local started=(r.farmMode=="raid" and r.lastReadyAt) or os.clock()
 r.lastReadyAt=nil
 r.preparing=true
 r.farmMode="raid"
 Smart.farm.infPaused=true
 Smart.tickFarm()
 local function abort()
  if Smart.nativeDesired then Smart.setNativeRaid(false,nil,false) end
  r.preparing=false
  r.farmMode="infinite"
  r.lastReadyAt=nil
  Smart.tickFarm()
  return false
 end
 if not sameTeam(data.team or {},lineup) then
  if not applyBestTeam(data,true) then return abort() end
  local verified
  for _=1,12 do
   if not apl.alive then return abort() end
   local live=getData()
   if live and sameTeam(live.team or {},lineup) then verified=live;break end
   task.wait(.25)
  end
  if not verified then return abort() end
  data=verified
 end
 if isEnabled("Gear") then
  data=syncGearForTeam(data)
  if not data or not sameTeam(data.team or {},lineup) then return abort() end
 end
 local snapshot=raidSnapshot(data,lineup)
 if kind=="challenge" and r.loss then
  if not improvedTeam(r.loss.snapshot,snapshot) then
   r.loss.checkedAt=os.clock();Smart.saveRaid();return abort()
  end
 end
 local boss=Modules.Raid.BossKey
 if not boss then return abort() end
 -- Turn ON the game's Auto Raid for EVERY Smart Farm Raid, including
 -- challenges and sampling. The result handler still decides whether the
 -- same difficulty may repeat or must stop before the next selection.
 -- Do not give up if the server only accepts the toggle once combat starts.
 local native=true
 if not Smart.setNativeRaid(true,data,true) then
  log("Auto Raid ON not yet acknowledged; retry during battle")
 end
 if kind=="sample" then r.probes=(r.probes or 0)+1 end
 local createRes=invokeRemote("Raid","create",diff,boss)
 if not (createRes and createRes.ok) then return abort() end
 task.wait(1)
 if not apl.alive then invokeRemote("Raid","leave");return abort() end
 local attempt={diff=diff,boss=boss,snapshot=snapshot,started=started,kind=kind,
  native=native,team=table.clone(lineup),nativeUntil=os.clock()+300}
 r.active=attempt
 r.preparing=false
 local startRes=invokeRemote("Raid","start")
 if startRes and startRes.ok then
  -- Keep any higher-level loss while farming a lower difficulty.
  if r.active==attempt then
   setMode("raid",20)
   -- Check again after the party is created and the fight has started.
   if Smart.nativeSetting(getData())~=true then
    Smart.setNativeRaid(true,nil,false)
   end
  end
  log("raid started:",boss,"difficulty",diff,kind)
  return true
 end
 if r.active==attempt then r.active=nil end
 r.needsLeave=true
 return abort()
end
local function runModes(data)
 local waiting=raidProgress.awaitNative
 if waiting and waiting.continue and os.clock()>=waiting.deadline then
  waiting.continue=false;raidProgress.needsLeave=true
  Smart.setNativeRaid(false,nil,false)
 end
 if Smart.story.active and os.clock()-Smart.story.active.started>MODE_TIMEOUTS.story then
  Smart.story.active=nil
  lossTimes.story=os.clock()
  storyNeedsLeave=modeState.cur=="story"
  Smart.tickFarm()
 end
 -- Never change team mid-raid. Treat missing end event as an unknown loss after timeout.
	if raidProgress.active and os.clock() - raidProgress.active.started > MODE_TIMEOUTS.raid then
		local attempt = raidProgress.active
  Smart.endRaid(attempt,false,0)
  Smart.setNativeRaid(false,nil,false)
	end
	if storyNeedsLeave and modeState.cur == "infinite" then
		storyNeedsLeave = false
	end
	if not isIdle() then return end
	if storyNeedsLeave then
		local res = invokeRemote("Story", "leave")
		if not (res and res.ok) then return end
		storyNeedsLeave = false
		modeState.cur = "infinite"
		task.wait(1)
		data = getData() or data
	end
	if raidProgress.needsLeave then
  if not Smart.setNativeRaid(false,getData() or data,true) then return end
  if raidProgress.active or not raidProgress.needsLeave then return end
  local res = invokeRemote("Raid", "leave")
		if not (res and res.ok) and modeState.cur ~= "infinite" then return end
  raidProgress.needsLeave=false
  raidProgress.awaitNative=nil
  modeState.cur="infinite"
  task.wait(1)
  data=getData() or data
  Smart.finishRaidSample()
 end
 if raidProgress.active or raidProgress.awaitNative then return end
 if isEnabled("Raid") and tryRaid(data) then return end
 if not isEnabled("Raid") then raidProgress.farmMode="infinite";raidProgress.lastReadyAt=nil;raidProgress.samplingInfinite=false end
 if raidProgress.needsLeave then return end
 -- Restore the ordinary team and fully acknowledged gear before measuring Infinite.
 local cur=getData() or data
 if isEnabled("Best Team") then
  local expected=selectMetaTeam(cur,false)
  if #expected>0 and not sameTeam(cur.team or {},expected) then
   Smart.farm.infPaused=true;Smart.tickFarm()
   if not applyBestTeam(cur,false) then return end
   task.wait(1)
   cur=getData()
   if not cur or not sameTeam(cur.team or {},expected) then return end
  end
 end
 if isEnabled("Gear") then
  cur=ensureTeamGear(cur)
  if not cur then return end
 end
 Smart.farm.infPaused=false
 Smart.tickFarm()
 -- Obtain a fair Infinite baseline before optional Story/gear replays.
 if raidProgress.samplingInfinite and isEnabled("Raid") and isEnabled("Farm Efficiency") then return end
 if isEnabled("Story") and tryStory(cur) then return end
	if GearBuild.tryFarm(cur) then return end
	if raidProgress.loss then return end
	if isEnabled("World Boss") and tryWorldBoss() then return end
	if isEnabled("Boss Rush") and tryBossRush(cur) then return end
	Smart.tryEfficiency(cur)
end

function Smart.resumeTrackedRaid(raidUI)
 local old=Smart.resumeCandidate
 Smart.resumeCandidate=nil
 if not old or not isEnabled("Raid") or raidProgress.active then return end
 if not raidUI then
  local ok,ui=pcall(function()
   return require(ReplicatedStorage.Client.Screens).Use("RaidUI")
  end)
  if not ok then return end
  raidUI=ui
 end
 local ok,party=pcall(function()
  if not raidUI.InRaid() or not raidUI.Leading() then return nil end
  return raidUI.Party()
 end)
 local data=getData()
 if not ok or type(party)~="table" or party.state~="fight"
  or tonumber(party.leader)~=LocalPlayer.UserId or party.boss~=old.boss
  or tonumber(party.diff)~=old.diff or not data or type(old.team)~="table"
  or not sameTeam(data.team or {},old.team)
  or type(old.started)~="number" or os.clock()-old.started>MODE_TIMEOUTS.raid then return end
 local attempt=table.clone(old)
 attempt.native=true;attempt.nativeUntil=os.clock()+300
 raidProgress.active=attempt;raidProgress.farmMode="raid"
 Smart.farm.infPaused=true
 setMode("raid",20)
 Smart.setNativeRaid(true,data,false)
 log("resumed tracked Raid; Auto Raid ON requested")
end

runChecked("resumeTrackedRaid",Smart.resumeTrackedRaid)
-- Anti-idle is opt-in via Todo and disconnected by STOP. No identity changes.
Smart.installAntiAfk()

log("started  (team power " .. tostring(teamPower(getData() or {})) .. ")")
while apl.alive do
	Smart.tickFarm()
	local data = getData()
	if data then
  runChecked("syncActiveRaidAuto", Smart.syncActiveRaidAuto, data)
		runChecked("finishTutorial", finishTutorial, data)
		if cooldownReady("settings", 30) then
			runChecked("syncSettings", syncSettings, data)
		end
		if isEnabled("Claim Rewards") and cooldownReady("claim", 120) then
			runChecked("claimRewards", claimRewards, getData() or data)
		end
		if cooldownReady("codes", 60) then
			runChecked("redeemCodes", redeemCodes, getData() or data)
		end
		if isEnabled("Auto Taiyaki") and cooldownReady("taiyaki", 30) then
			runChecked("autoTaiyaki", Smart.autoTaiyaki)
		end
		if not raidProgress.active and not (raidProgress.awaitNative and raidProgress.awaitNative.continue) and isEnabled("Upgrade Heroes") and cooldownReady("heroes", 30) then
			runChecked("upgradeHeroes", upgradeHeroes, getData() or data)
		end
		if isEnabled("Gear") and canManageGear() and cooldownReady("gear", 120) then
			runChecked("autoGear", autoGear, getData() or data)
		end
		if not raidProgress.active and not (raidProgress.awaitNative and raidProgress.awaitNative.continue) and isEnabled("Summon") and cooldownReady("summon", 20) then
			runChecked("autoSummon", autoSummon, getData() or data)
		end
		if not raidProgress.active and not (raidProgress.awaitNative and raidProgress.awaitNative.continue) and isEnabled("Traits") and cooldownReady("crests", 10) then
			runChecked("autoCrests", autoCrests, getData() or data)
		end
		if not raidProgress.active and not (raidProgress.awaitNative and raidProgress.awaitNative.continue) and isEnabled("Pets") and cooldownReady("pets", 60) then
			runChecked("autoPets", autoPets, getData() or data)
		end
		if isEnabled("Guild") and cooldownReady("guild", 300) then
			runChecked("autoGuild", autoGuild, getData() or data)
		end
		if isEnabled("Best Team") and isIdle() and not raidProgress.needsLeave
   and raidProgress.farmMode~="raid" and not raidProgress.preparing and cooldownReady("team", TIMINGS.TeamEvery) then
			runChecked("applyBestTeam", applyBestTeam, getData() or data)
			if isEnabled("Gear") and canManageGear() then
				task.wait(1)
				runChecked("ensureTeamGear", ensureTeamGear, getData() or data)
			end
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
