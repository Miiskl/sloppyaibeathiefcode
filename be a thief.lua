-- ╔══════════════════════════════════════════════════════╗
-- ║          Be a Thief Basic GUI  •  by neri            ║
-- ╚══════════════════════════════════════════════════════╝

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local player = Players.LocalPlayer
local folder = workspace:WaitForChild("EntitiesFolder")

-- ─── REMOTES & MODULES ──────────────────────────────────────────────────────
local RemoteBank      = require(ReplicatedStorage:WaitForChild("RemoteBank"))
local DataService     = require(ReplicatedStorage:WaitForChild("Utilities"):WaitForChild("DataService")).client
local RebirthsData    = require(ReplicatedStorage:WaitForChild("DataModules"):WaitForChild("Rebirths"))
local TryPurchaseBase = ReplicatedStorage:WaitForChild("Utilities"):WaitForChild("TypedRemote"):WaitForChild("TryPurchaseBase")
local RebirthRemote   = ReplicatedStorage:WaitForChild("Utilities"):WaitForChild("TypedRemote"):WaitForChild("Rebirth")

-- ─── RARITY DATA ────────────────────────────────────────────────────────────
local RarityColors = {
    Celestial = Color3.fromRGB(255, 215,   0),
    Godly     = Color3.fromRGB(200,  80, 255),
    Secret    = Color3.fromRGB(255,  60,  60),
    Mythical  = Color3.fromRGB( 60, 120, 255),
    Common    = Color3.fromRGB(100, 200, 100),
}

local RarityMap = {
    Celestial = {
        "Spirit of America","Gift Card","Private Jet","Cupid",
        "Fountain of Youth","Tiara","Grandpa","Loaded Dice",
        "Cyborg Clock","Bitcoin","Asteroid",
    },
    Godly = {
        "Microwave","Liberty Bell","Red Chip","Gold Bar","Gold Chain",
        "Shopping Cart","Stardust Vial","Angel Statue","Wallet","Safe",
        "The Constitution","Roulette Table","The Moon","Money Printer",
        "Hyperlaser","Pile of Money","Pandora's Box","Flatscreen TV",
        "Chariot","Lamp",
    },
    Secret = {
        "Refrigerator","Black Hole","Ace","Lamborghini","Hologram",
        "Poseidon's Trident","Zeus Bolt","Tank","Fruit Basket",
        "Diamond","Dinosaur Fossil","Credit Card",
    },
    Mythical = {
        "Teddy","Cash Register","Vault","Pocket Watch","Bowl of Candy",
        "Fighter Jet","Mount Bloxmore","Security Robot","Plasma Battery",
        "Dog","Teapot","Uncle Sam","Katana","Chips","Starry Night",
        "Diamond Ring","Atlas Statue",
    },
    Common = {
        "Alien","Brain Jar","Space Ship","UFO","Stuffed Animal",
        "Office Chair","Money Sack","Pharaoh's Head","Recliner",
        "Viking Helmet","Cat","Vault Key","Crown","Jewel",
        "Holographic Map","Hover Boots","Cookie Jar","Apollo's Golden Bow",
        "Centurion Helmet","Cupid's Arrow","Musket","Laptop","Pile of Gold",
        "Gold","Roman Shield","Mona Lisa","Dart Board","American Flag",
        "Top Secret","Dino Fossil","Pool Table","Tix","Minigun",
        "Pearl Necklace","Money","Plant","Gaming PC","Nuke","Bald Eagle",
        "Rocking Chair","Bloxy Cola","Battery","Weapon Shipment",
        "Slot Machine","Dice",
    },
}

local Rarities = { "Celestial", "Godly", "Secret", "Mythical", "Common" }

local RaritySets   = {}
local EntityToRarity = {}
for rarity, items in pairs(RarityMap) do
    RaritySets[rarity] = {}
    for _, item in ipairs(items) do
        RaritySets[rarity][item] = true
        EntityToRarity[item]     = rarity
    end
end

-- ─── STATE ──────────────────────────────────────────────────────────────────
local selectedRarity     = nil
local connections        = {}
local autoRebirthEnabled = false
local autoCollectEnabled = false
local autoFarmEnabled    = false
local refreshPending     = false
local requestRefresh     -- forward declaration

local function addConn(c)
    table.insert(connections, c)
    return c
end

-- ─── HELPERS ────────────────────────────────────────────────────────────────
local function getChar()
    return player.Character or player.CharacterAdded:Wait()
end

local function matchRarity(name)
    if not selectedRarity then return true end
    return RaritySets[selectedRarity] and RaritySets[selectedRarity][name] == true
end

local function getFilteredEntities()
    local out = {}
    for _, e in ipairs(folder:GetChildren()) do
        if matchRarity(e.Name) then
            table.insert(out, e)
        end
    end
    return out
end

-- Generic teleport to any entity's BasePart
local function teleportTo(entity)
    local char = getChar()
    local part = entity:FindFirstChildWhichIsA("BasePart", true)
    if part and char.PrimaryPart then
        char:PivotTo(part.CFrame + Vector3.new(0, 5, 0))
    end
end

-- Teleport directly to the prompt attachment so we're in range
local function teleportToPrompt(entity)
    local char = getChar()
    local base = entity:FindFirstChild("Base")
    if not base then return teleportTo(entity) end
    local attach = base:FindFirstChild("PromptAttachment")
    local anchor = attach or base:FindFirstChildWhichIsA("BasePart", true)
    if anchor and char.PrimaryPart then
        local pos = (anchor:IsA("Attachment") and anchor.WorldPosition)
                 or (anchor:IsA("BasePart")    and anchor.Position)
                 or nil
        if pos then
            char:PivotTo(CFrame.new(pos + Vector3.new(0, 5, 0)))
        end
    end
end

-- Returns the ProximityPrompt for an entity, or nil
local function getPrompt(entity)
    local base = entity:FindFirstChild("Base")
    if not base then return nil end
    local attach = base:FindFirstChild("PromptAttachment")
    if not attach then return nil end
    return attach:FindFirstChildOfClass("ProximityPrompt")
end

-- Teleport to the plot spawn (deposit happens on touch automatically)
local function teleportHome()
    local char = getChar()
    local ok, plot = pcall(function() return RemoteBank.GetPlot:InvokeServer() end)
    if not ok or not plot then return end
    local sp = plot:FindFirstChild("BillboardSpawnPart")
           or plot:FindFirstChild("SignSpawn")
           or plot.PrimaryPart
    if sp and char.PrimaryPart then
        char:PivotTo(sp.CFrame + Vector3.new(0, 5, 0))
    end
end

local function collectAllCash()
    local ok, plot = pcall(function() return RemoteBank.GetPlot:InvokeServer() end)
    if not ok or not plot then return end
    local char = player.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
    if not root then return end
    if firetouchinterest then
        for _, d in ipairs(plot:GetDescendants()) do
            if d.Name == "TouchPart" and d.Parent and d.Parent.Name == "CashModel" then
                firetouchinterest(root, d, 0)
                firetouchinterest(root, d, 1)
            end
        end
    end
end

-- ─── GUI SETUP ──────────────────────────────────────────────────────────────
local existing = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("BeAThiefGUI")
if existing then existing:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name           = "BeAThiefGUI"
gui.ResetOnSpawn   = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent         = player:WaitForChild("PlayerGui")

local MAIN_W, MAIN_H = 450, 670

local main = Instance.new("Frame")
main.Size             = UDim2.new(0, MAIN_W, 0, MAIN_H)
main.Position         = UDim2.new(0.08, 0, 0.08, 0)
main.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
main.BorderSizePixel  = 0
main.ClipsDescendants = false
main.Parent           = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local function makeBtn(parent, text, bgColor, x, y, w, h, zidx)
    local btn = Instance.new("TextButton")
    btn.Size             = UDim2.new(0, w, 0, h)
    btn.Position         = UDim2.new(0, x, 0, y)
    btn.Text             = text
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = 15
    btn.TextColor3       = Color3.fromRGB(255, 255, 255)
    btn.BackgroundColor3 = bgColor
    btn.BorderSizePixel  = 0
    btn.AutoButtonColor  = false
    btn.ZIndex           = zidx or 2
    btn.Parent           = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local lite = bgColor:Lerp(Color3.new(1, 1, 1), 0.13)
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = lite }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = bgColor }):Play()
    end)
    return btn
end

-- ─── TOP BAR ────────────────────────────────────────────────────────────────
local top = Instance.new("Frame")
top.Size             = UDim2.new(1, 0, 0, 52)
top.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
top.BorderSizePixel  = 0
top.ZIndex           = 2
top.Parent           = main
Instance.new("UICorner", top).CornerRadius = UDim.new(0, 12)

local topFill = Instance.new("Frame")
topFill.Size             = UDim2.new(1, 0, 0, 14)
topFill.Position         = UDim2.new(0, 0, 1, -14)
topFill.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
topFill.BorderSizePixel  = 0
topFill.ZIndex           = 2
topFill.Parent           = top

local dragging, dragStart, startPos = false, nil, nil
top.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging, dragStart, startPos = true, i.Position, main.Position
    end
end)
addConn(UserInputService.InputChanged:Connect(function(i)
    if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
        local d = i.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + d.X,
            startPos.Y.Scale, startPos.Y.Offset + d.Y
        )
    end
end))
addConn(UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end))

local titleLbl = Instance.new("TextLabel")
titleLbl.Size                  = UDim2.new(0.55, 0, 1, 0)
titleLbl.Position              = UDim2.new(0, 14, 0, 0)
titleLbl.Text                  = "Be a Thief Basic"
titleLbl.TextColor3            = Color3.fromRGB(255, 255, 255)
titleLbl.BackgroundTransparency = 1
titleLbl.Font                  = Enum.Font.GothamBold
titleLbl.TextSize              = 18
titleLbl.TextXAlignment        = Enum.TextXAlignment.Left
titleLbl.ZIndex                = 3
titleLbl.Parent                = top

local credits = Instance.new("TextLabel")
credits.Size                  = UDim2.new(0.28, 0, 1, 0)
credits.Position              = UDim2.new(0.58, 0, 0, 0)
credits.Text                  = "neri"
credits.TextColor3            = Color3.fromRGB(255, 255, 255)
credits.BackgroundTransparency = 1
credits.Font                  = Enum.Font.GothamBold
credits.TextSize              = 14
credits.TextXAlignment        = Enum.TextXAlignment.Right
credits.ZIndex                = 3
credits.Parent                = top

local grad = Instance.new("UIGradient")
grad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0,   Color3.fromRGB(250,  93, 219)),
    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(240, 170, 225)),
    ColorSequenceKeypoint.new(1,   Color3.fromRGB(255,   0, 200)),
})
grad.Parent = credits

local gt = 0
addConn(RunService.RenderStepped:Connect(function(dt)
    gt += dt * 2
    grad.Offset = Vector2.new(math.sin(gt) * 0.3, 0)
end))

local closeBtn = Instance.new("TextButton")
closeBtn.Size             = UDim2.new(0, 32, 0, 32)
closeBtn.Position         = UDim2.new(1, -42, 0, 10)
closeBtn.Text             = "✕"
closeBtn.Font             = Enum.Font.GothamBold
closeBtn.TextSize         = 15
closeBtn.TextColor3       = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundColor3 = Color3.fromRGB(180, 55, 55)
closeBtn.AutoButtonColor  = false
closeBtn.ZIndex           = 4
closeBtn.Parent           = top
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 7)

closeBtn.MouseButton1Click:Connect(function()
    autoRebirthEnabled = false
    autoCollectEnabled = false
    autoFarmEnabled    = false
    for _, c in ipairs(connections) do c:Disconnect() end
    gui:Destroy()
end)

-- ─── STATUS LABEL ───────────────────────────────────────────────────────────
local statusLbl = Instance.new("TextLabel")
statusLbl.Size                  = UDim2.new(1, -30, 0, 20)
statusLbl.Position              = UDim2.new(0, 15, 0, 56)
statusLbl.Text                  = ""
statusLbl.Font                  = Enum.Font.Gotham
statusLbl.TextSize              = 12
statusLbl.TextColor3            = Color3.fromRGB(150, 150, 170)
statusLbl.TextXAlignment        = Enum.TextXAlignment.Left
statusLbl.BackgroundTransparency = 1
statusLbl.ZIndex                = 2
statusLbl.Parent                = main

local activeFade
local function setStatus(msg, color, permanent)
    if activeFade then activeFade:Cancel() end
    statusLbl.Text             = msg
    statusLbl.TextTransparency = 0
    statusLbl.TextColor3       = color or Color3.fromRGB(150, 150, 170)
    if not permanent then
        activeFade = TweenService:Create(
            statusLbl,
            TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2),
            { TextTransparency = 1 }
        )
        activeFade:Play()
    end
end

-- ─── BUTTONS ────────────────────────────────────────────────────────────────
local BX, BW, BH, GAP = 15, MAIN_W - 30, 44, 7
local yOff = 82

local function nextY()
    local y = yOff
    yOff += BH + GAP
    return y
end

-- Teleport Home
local homeBtn = makeBtn(main, "🏠  Teleport Home", Color3.fromRGB(45, 125, 75), BX, nextY(), BW, BH)
homeBtn.MouseButton1Click:Connect(function()
    teleportHome()
    setStatus("Teleported home!", Color3.fromRGB(100, 220, 130))
end)

-- Purchase Bases
local basesBtn = makeBtn(main, "💰  Purchase Bases (1–11)", Color3.fromRGB(175, 95, 20), BX, nextY(), BW, BH)
basesBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        basesBtn.Text       = "Purchasing…"
        basesBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
        for i = 1, 11 do
            pcall(function() TryPurchaseBase:InvokeServer(i) end)
            task.wait(0.1)
        end
        basesBtn.Text       = "💰  Purchase Bases (1–11)"
        basesBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        setStatus("All bases purchased!", Color3.fromRGB(100, 220, 130))
    end)
end)

-- Auto Rebirth
local rebirthBtn = makeBtn(main, "♻️  Auto Rebirth: OFF", Color3.fromRGB(135, 38, 38), BX, nextY(), BW, BH)
rebirthBtn.MouseButton1Click:Connect(function()
    autoRebirthEnabled = not autoRebirthEnabled
    if autoRebirthEnabled then
        rebirthBtn.Text             = "♻️  Auto Rebirth: ON"
        rebirthBtn.BackgroundColor3 = Color3.fromRGB(38, 145, 58)
        setStatus("Auto Rebirth enabled", Color3.fromRGB(100, 220, 130))
    else
        rebirthBtn.Text             = "♻️  Auto Rebirth: OFF"
        rebirthBtn.BackgroundColor3 = Color3.fromRGB(135, 38, 38)
        setStatus("Auto Rebirth disabled", Color3.fromRGB(220, 100, 100))
    end
end)

-- Auto Collect Cash
local collectBtn = makeBtn(main, "💵  Auto Collect Cash: OFF", Color3.fromRGB(28, 85, 165), BX, nextY(), BW, BH)
collectBtn.MouseButton1Click:Connect(function()
    autoCollectEnabled = not autoCollectEnabled
    if autoCollectEnabled then
        collectBtn.Text             = "💵  Auto Collect Cash: ON"
        collectBtn.BackgroundColor3 = Color3.fromRGB(38, 145, 58)
        setStatus("Auto Collect enabled", Color3.fromRGB(100, 220, 130))
    else
        collectBtn.Text             = "💵  Auto Collect Cash: OFF"
        collectBtn.BackgroundColor3 = Color3.fromRGB(28, 85, 165)
        setStatus("Auto Collect disabled", Color3.fromRGB(220, 100, 100))
    end
end)

-- ── AUTO FARM ───────────────────────────────────────────────────────────────
--  ON  → teleport to entity → fire prompt → teleport home (deposit on touch)
--  Cycles through every filtered entity then repeats from the top.
-- ────────────────────────────────────────────────────────────────────────────
local farmBtn = makeBtn(main, "🎯  Auto Farm: OFF", Color3.fromRGB(130, 40, 40), BX, nextY(), BW, BH)

-- Progress sub-label shown while farming (replaced by setStatus in idle)
local farmStatus = Instance.new("TextLabel")
farmStatus.Size                  = UDim2.new(1, -30, 0, 18)
farmStatus.Position              = UDim2.new(0, 15, 0, yOff - GAP + 1)   -- just below farm btn
farmStatus.Text                  = ""
farmStatus.Font                  = Enum.Font.Gotham
farmStatus.TextSize              = 11
farmStatus.TextColor3            = Color3.fromRGB(120, 200, 255)
farmStatus.TextXAlignment        = Enum.TextXAlignment.Left
farmStatus.BackgroundTransparency = 1
farmStatus.ZIndex                = 2
farmStatus.Parent                = main

yOff += 22  -- account for the sub-label height

farmBtn.MouseButton1Click:Connect(function()
    autoFarmEnabled = not autoFarmEnabled
    if autoFarmEnabled then
        farmBtn.Text             = "🎯  Auto Farm: ON"
        farmBtn.BackgroundColor3 = Color3.fromRGB(38, 145, 58)
        farmStatus.Text          = "Starting…"
    else
        farmBtn.Text             = "🎯  Auto Farm: OFF"
        farmBtn.BackgroundColor3 = Color3.fromRGB(130, 40, 40)
        farmStatus.Text          = ""
        setStatus("Auto Farm stopped", Color3.fromRGB(220, 100, 100))
    end
end)

-- ─── DROPDOWN ───────────────────────────────────────────────────────────────
local dropY   = nextY()
local dropBtn = makeBtn(main, "🔽  Filter by Rarity: All", Color3.fromRGB(42, 42, 58), BX, dropY, BW, BH)

local countLbl = Instance.new("TextLabel")
countLbl.Size                  = UDim2.new(1, -30, 0, 20)
countLbl.Position              = UDim2.new(0, 15, 0, dropY + BH + 5)
countLbl.Text                  = "Loading entities…"
countLbl.Font                  = Enum.Font.Gotham
countLbl.TextSize              = 12
countLbl.TextColor3            = Color3.fromRGB(130, 130, 155)
countLbl.TextXAlignment        = Enum.TextXAlignment.Left
countLbl.BackgroundTransparency = 1
countLbl.ZIndex                = 2
countLbl.Parent                = main

local scrollY = dropY + BH + 28
local scroll  = Instance.new("ScrollingFrame")
scroll.Size                 = UDim2.new(1, -30, 0, MAIN_H - scrollY - 10)
scroll.Position             = UDim2.new(0, 15, 0, scrollY)
scroll.BackgroundColor3     = Color3.fromRGB(22, 22, 30)
scroll.BorderSizePixel      = 0
scroll.ScrollBarThickness   = 5
scroll.ScrollBarImageColor3 = Color3.fromRGB(75, 75, 100)
scroll.ZIndex               = 1
scroll.AutomaticCanvasSize  = Enum.AutomaticSize.Y
scroll.Parent               = main
Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 8)

local scrollLayout = Instance.new("UIListLayout")
scrollLayout.Padding   = UDim.new(0, 4)
scrollLayout.SortOrder = Enum.SortOrder.Name
scrollLayout.Parent    = scroll

-- Dropdown overlay
local DROPH  = (#Rarities + 1) * 36
local dropList = Instance.new("Frame")
dropList.Size             = UDim2.new(0, BW, 0, DROPH)
dropList.Position         = UDim2.new(0, BX, 0, dropY + BH + 2)
dropList.BackgroundColor3 = Color3.fromRGB(30, 30, 44)
dropList.BorderSizePixel  = 0
dropList.Visible          = false
dropList.ZIndex           = 20
dropList.ClipsDescendants = true
dropList.Parent           = main
Instance.new("UICorner", dropList).CornerRadius = UDim.new(0, 8)
Instance.new("UIListLayout", dropList).Padding  = UDim.new(0, 0)

local function addDropItem(label, color, callback)
    local item = Instance.new("TextButton")
    item.Size                  = UDim2.new(1, 0, 0, 36)
    item.Text                  = label
    item.Font                  = Enum.Font.Gotham
    item.TextSize              = 14
    item.TextColor3            = color or Color3.fromRGB(215, 215, 215)
    item.BackgroundTransparency = 1
    item.AutoButtonColor       = false
    item.ZIndex                = 21
    item.TextXAlignment        = Enum.TextXAlignment.Left
    item.Parent                = dropList
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 14)
    pad.Parent      = item
    item.MouseEnter:Connect(function() item.BackgroundTransparency = 0.75 end)
    item.MouseLeave:Connect(function() item.BackgroundTransparency = 1    end)
    item.MouseButton1Click:Connect(callback)
end

addDropItem("⬜  All Rarities", Color3.fromRGB(200, 200, 200), function()
    selectedRarity   = nil
    dropBtn.Text     = "🔽  Filter by Rarity: All"
    dropList.Visible = false
    requestRefresh()
end)

for _, r in ipairs(Rarities) do
    addDropItem("●  " .. r, RarityColors[r], function()
        selectedRarity   = r
        dropBtn.Text     = "🔽  Rarity: " .. r
        dropList.Visible = false
        requestRefresh()
    end)
end

dropBtn.MouseButton1Click:Connect(function()
    dropList.Visible = not dropList.Visible
end)

-- ─── ENTITY LIST REFRESH ────────────────────────────────────────────────────
local function refresh()
    for _, v in ipairs(scroll:GetChildren()) do
        if v:IsA("TextButton") then v:Destroy() end
    end

    local count = 0
    for _, entity in ipairs(folder:GetChildren()) do
        if matchRarity(entity.Name) then
            count += 1
            local rarityKey  = selectedRarity or EntityToRarity[entity.Name]
            local stripeColor = rarityKey and RarityColors[rarityKey] or Color3.fromRGB(90, 90, 90)

            local btn = Instance.new("TextButton")
            btn.Size             = UDim2.new(1, -6, 0, 40)
            btn.Text             = ""
            btn.BackgroundColor3 = Color3.fromRGB(36, 36, 50)
            btn.BorderSizePixel  = 0
            btn.AutoButtonColor  = false
            btn.ZIndex           = 2
            btn.Parent           = scroll
            Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

            local stripe = Instance.new("Frame")
            stripe.Size             = UDim2.new(0, 3, 1, -10)
            stripe.Position         = UDim2.new(0, 5, 0, 5)
            stripe.BackgroundColor3 = stripeColor
            stripe.BorderSizePixel  = 0
            stripe.ZIndex           = 3
            stripe.Parent           = btn
            Instance.new("UICorner", stripe).CornerRadius = UDim.new(1, 0)

            local lbl = Instance.new("TextLabel")
            lbl.Size                  = UDim2.new(1, -20, 1, 0)
            lbl.Position              = UDim2.new(0, 16, 0, 0)
            lbl.Text                  = entity.Name
            lbl.Font                  = Enum.Font.Gotham
            lbl.TextSize              = 14
            lbl.TextColor3            = Color3.fromRGB(235, 235, 235)
            lbl.BackgroundTransparency = 1
            lbl.TextXAlignment        = Enum.TextXAlignment.Left
            lbl.ZIndex                = 3
            lbl.Parent                = btn

            local base   = Color3.fromRGB(36, 36, 50)
            local hover  = base:Lerp(Color3.new(1,1,1), 0.09)
            btn.MouseEnter:Connect(function()
                TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = hover }):Play()
            end)
            btn.MouseLeave:Connect(function()
                TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = base  }):Play()
            end)

            btn.MouseButton1Click:Connect(function()
                teleportTo(entity)
                setStatus("→ " .. entity.Name, stripeColor)
            end)
        end
    end

    local suffix = count == 1 and "entity" or "entities"
    local filter = selectedRarity and (" [" .. selectedRarity .. "]") or ""
    countLbl.Text = count .. " " .. suffix .. " found" .. filter
end

requestRefresh = function()
    if refreshPending then return end
    refreshPending = true
    task.defer(function()
        refresh()
        refreshPending = false
    end)
end

addConn(folder.ChildAdded:Connect(requestRefresh))
addConn(folder.ChildRemoved:Connect(requestRefresh))
requestRefresh()

-- ─── BACKGROUND LOOPS ────────────────────────────────────────────────────────

-- Auto Rebirth
task.spawn(function()
    while task.wait(1) do
        if autoRebirthEnabled then
            pcall(function()
                local rebirths = DataService:get("rebirths") or 0
                local cash = DataService:get("cash")
                    or (player:FindFirstChild("leaderstats")
                        and player.leaderstats:FindFirstChild("Cash")
                        and player.leaderstats.Cash.Value)
                    or 0
                local nextCost = RebirthsData[rebirths + 1]
                if nextCost and cash >= nextCost then
                    RebirthRemote:InvokeServer()
                end
            end)
        end
    end
end)

-- Auto Collect Cash
task.spawn(function()
    while task.wait(3) do
        if autoCollectEnabled then
            pcall(collectAllCash)
        end
    end
end)

-- ── AUTO FARM LOOP ──────────────────────────────────────────────────────────
--
--  Steps per entity:
--    1. Teleport to entity's PromptAttachment (guarantee proximity range)
--    2. Wait a tick so the server registers the character's position
--    3. fireproximityprompt() on the ProximityPrompt
--    4. Yield until the entity is removed from the folder OR timeout (5 s)
--    5. Teleport home — the plot's touch deposit fires automatically
--    6. Wait 1.5 s for the deposit to register, then pick the next entity
--
--  If an entity has no valid prompt it is skipped silently.
--  If the entire filtered list is empty the loop sleeps 2 s before retrying.
-- ────────────────────────────────────────────────────────────────────────────
task.spawn(function()
    while true do
        if not autoFarmEnabled then
            task.wait(0.5)
            continue
        end

        local entities = getFilteredEntities()

        if #entities == 0 then
            farmStatus.Text = "No entities found — waiting…"
            task.wait(2)
            continue
        end

        for i, entity in ipairs(entities) do
            if not autoFarmEnabled then break end   -- stop mid-cycle if toggled off

            -- Guard: entity may have been taken by someone else already
            if not entity or not entity.Parent then continue end

            local prompt = getPrompt(entity)
            if not prompt then
                -- No prompt on this entity; skip it
                continue
            end

            -- ── Step 1: teleport directly to the prompt ──────────────────
            farmStatus.Text = string.format("[%d/%d] Stealing: %s", i, #entities, entity.Name)
            pcall(function() teleportToPrompt(entity) end)

            -- ── Step 2: brief yield so the server sees our new position ──
            task.wait(0.25)

            -- ── Step 3: fire the proximity prompt ────────────────────────
            if not entity.Parent then continue end   -- gone while we waited
            pcall(function()
                if fireproximityprompt then
                    fireproximityprompt(prompt)
                else
                    -- Fallback: trigger via ProximityPromptService if executor lacks the function
                    local pps = game:GetService("ProximityPromptService")
                    pps:TriggerPrompt(prompt)
                end
            end)

            -- ── Step 4: wait for the entity to be removed (or timeout) ───
            -- ── Step 5: return home — touch deposit fires automatically ──
            farmStatus.Text = "Depositing…"
            pcall(teleportHome)

            -- ── Step 6: wait for deposit + small cooldown ────────────────
            task.wait(1.2)
        end

        -- Tiny pause at the end of a full cycle before starting over
        if autoFarmEnabled then
            farmStatus.Text = "Cycle complete — restarting…"
            task.wait(0.5)
        end
    end
end)