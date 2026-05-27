--[[
    Neverlor
    Silent Aim + Target HUD with Backpack Scanner + Fixed Drawing ESP + Chams + No Recoil
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- 1. ПОДГРУЖАЕМ БИБЛИОТЕКУ ИНТЕРФЕЙСА LINORIA
local repo = 'https://raw.githubusercontent.com/alper213/lianardo-ui-libary-mobil-support/main/'
local Library = loadstring(game:HttpGet(repo .. 'LinoriaModded.lua'))()

local Window = Library:CreateWindow({Title = 'Neverlor', Center = true, AutoShow = true, TabPadding = 8, MenuFadeTime = 0.2})

local Tabs = {
    Combat = Window:AddTab('Combat'),
    Visuals = Window:AddTab('Visuals'),
    Settings = Window:AddTab('Settings')
}

local Cache = {CurrentSilentTarget = nil, HookedTables = {}}
local UI_Elements = {
    FovCircle = Drawing.new("Circle"),
    TargetDot = Drawing.new("Circle")
}
UI_Elements.FovCircle.Thickness = 1.5
UI_Elements.FovCircle.NumSides = 64
UI_Elements.FovCircle.Color = Color3.fromRGB(0, 255, 150)
UI_Elements.FovCircle.Filled = false
UI_Elements.TargetDot.Radius = 5
UI_Elements.TargetDot.Thickness = 1
UI_Elements.TargetDot.NumSides = 20
UI_Elements.TargetDot.Color = Color3.fromRGB(255, 0, 50)
UI_Elements.TargetDot.Filled = true

local HUD_Settings = { Enabled = true }

--------------------------------------------------------------------------------
-- НАПОЛНЕНИЕ ВКЛАДОК СЕКЦИЯМИ
--------------------------------------------------------------------------------

local CombatAimGroup = Tabs.Combat:AddLeftGroupbox('Silent Aim Pro')
CombatAimGroup:AddToggle('SilentAim', {Text = 'Enable Silent Aim', Default = true})
CombatAimGroup:AddToggle('WallCheck', {Text = 'Wall Check', Default = true})
CombatAimGroup:AddDropdown('HitboxPart', {Values = {'Head', 'HumanoidRootPart', 'Randomize'}, Default = 1, Multi = false, Text = 'Target Hitbox'})

local CombatFovGroup = Tabs.Combat:AddLeftGroupbox('FOV Settings')
CombatFovGroup:AddToggle('DrawFov', {Text = 'Draw FOV Circle', Default = true})
CombatFovGroup:AddToggle('DynamicFov', {Text = 'Dynamic FOV'})
CombatFovGroup:AddSlider('FovRadius', {Text = 'FOV Radius', Default = 150, Min = 10, Max = 1000, Rounding = 0})

local EspGroup = Tabs.Visuals:AddLeftGroupbox('Player ESP')
EspGroup:AddToggle('MasterEsp', {Text = 'Master ESP Enable', Default = true})
EspGroup:AddToggle('EspBox', {Text = 'Show Box', Default = true})
EspGroup:AddToggle('EspName', {Text = 'Show Name', Default = true})
EspGroup:AddToggle('EspDist', {Text = 'Show Distance', Default = true})
EspGroup:AddToggle('EspHealth', {Text = 'Show Health Bar', Default = true})
EspGroup:AddToggle('EspHighlight', {Text = 'Enable Highlight (Chams)', Default = false})

local TargetBox = Tabs.Visuals:AddRightGroupbox('Target HUD Settings')
TargetBox:AddToggle('TargetHUD_Enabled', {
    Text = 'Enable Target HUD',
    Default = true,
    Callback = function(Value) HUD_Settings.Enabled = Value end
})

local MenuGrp = Tabs.Settings:AddLeftGroupbox('Menu Settings')
MenuGrp:AddButton('Unload UI', function() Library:Unload() end)
MenuGrp:AddLabel('Menu Bind'):AddKeyPicker('MenuBind', {Default = 'RightShift', NoUI = true, Text = 'Menu Bind'})
Library.ToggleKeybind = Options.MenuBind

--------------------------------------------------------------------------------
-- ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ И ПРОВЕРКИ
--------------------------------------------------------------------------------
local function IsAliveAndValid(player)
    if not player or not player.Character then return false end
    local hum = player.Character:FindFirstChildOfClass("Humanoid")
    local root = player.Character:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then return false end
    return true, hum, root
end

local function IsVisibleOnScreen(targetPart)
    if not Toggles.WallCheck.Value then return true end
    local myChar = LocalPlayer.Character
    if not myChar then return false end
    
    local castPoints = {targetPart.Position}
    local ignoreList = {myChar, targetPart.Parent}
    local obscured = Camera:GetPartsObscuringTarget(castPoints, ignoreList)
    
    for _, part in ipairs(obscured) do
        if part.Transparency < 0.5 and part.CanCollide and not part:IsDescendantOf(targetPart.Parent) then
            return false
        end
    end
    return true
end

local currentRandomPart = "Head"
task.spawn(function()
    while task.wait(1) do
        if Options.HitboxPart.Value == "Randomize" then 
            currentRandomPart = (currentRandomPart == "Head" and "HumanoidRootPart" or "Head") 
        else 
            currentRandomPart = Options.HitboxPart.Value 
        end
    end
end)

local function GetPlayerInventory(player)
    local items = {}
    if not player or not player.Character then return "None" end
    local tool = player.Character:FindFirstChildOfClass("Tool")
    if tool then table.insert(items, tool.Name .. " (Eq)") end
    local backpack = player:FindFirstChild("Backpack")
    if backpack then
        for _, child in ipairs(backpack:GetChildren()) do
            if child:IsA("Tool") then table.insert(items, child.Name) end
        end
    end
    return #items == 0 and "Empty" or table.concat(items, ", ")
end

--------------------------------------------------------------------------------
-- ТАРГЕТ ХУД
--------------------------------------------------------------------------------
local oldHud = CoreGui:FindFirstChild("LinoriaTargetHUD") or LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("LinoriaTargetHUD")
if oldHud then oldHud:Destroy() end

local ScreenGui = Instance.new("ScreenGui", CoreGui)
ScreenGui.Name = "LinoriaTargetHUD"
ScreenGui.ResetOnSpawn = false

local MainFrame = Instance.new("Frame", ScreenGui)
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 300, 0, 100)
MainFrame.Position = UDim2.new(0.5, -150, 0.72, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(11, 11, 14)
MainFrame.BackgroundTransparency = 0.2
MainFrame.BorderSizePixel = 0
MainFrame.Visible = false

local MainCorner = Instance.new("UICorner", MainFrame)
MainCorner.CornerRadius = UDim.new(0, 10)

local FrameStroke = Instance.new("UIStroke", MainFrame)
FrameStroke.Thickness = 1.5
FrameStroke.Color = Color3.fromRGB(55, 55, 65)

local AvatarImage = Instance.new("ImageLabel", MainFrame)
AvatarImage.Size = UDim2.new(0, 55, 0, 55)
AvatarImage.Position = UDim2.new(0, 10, 0, 10)
AvatarImage.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
AvatarImage.BorderSizePixel = 0
Instance.new("UICorner", AvatarImage).CornerRadius = UDim.new(0, 8)

local NameLabel = Instance.new("TextLabel", MainFrame)
NameLabel.Size = UDim2.new(0, 150, 0, 20)
NameLabel.Position = UDim2.new(0, 75, 0, 10)
NameLabel.BackgroundTransparency = 1
NameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
NameLabel.TextSize = 14
NameLabel.Font = Enum.Font.GothamBold
NameLabel.TextXAlignment = Enum.TextXAlignment.Left

local DistLabel = Instance.new("TextLabel", MainFrame)
DistLabel.Size = UDim2.new(0, 50, 0, 20)
DistLabel.Position = UDim2.new(0, 240, 0, 10)
DistLabel.BackgroundTransparency = 1
DistLabel.TextColor3 = Color3.fromRGB(140, 145, 155)
DistLabel.TextSize = 12
DistLabel.Font = Enum.Font.GothamSemibold
DistLabel.TextXAlignment = Enum.TextXAlignment.Right

local HealthBarBg = Instance.new("Frame", MainFrame)
HealthBarBg.Size = UDim2.new(0, 215, 0, 8)
HealthBarBg.Position = UDim2.new(0, 75, 0, 36)
HealthBarBg.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
Instance.new("UICorner", HealthBarBg).CornerRadius = UDim.new(0, 4)

local HealthBar = Instance.new("Frame", HealthBarBg)
HealthBar.Size = UDim2.new(1, 0, 1, 0)
HealthBar.BackgroundColor3 = Color3.fromRGB(0, 230, 120)
Instance.new("UICorner", HealthBar).CornerRadius = UDim.new(0, 4)

local HealthText = Instance.new("TextLabel", MainFrame)
HealthText.Size = UDim2.new(0, 215, 0, 15)
HealthText.Position = UDim2.new(0, 75, 0, 48)
HealthText.BackgroundTransparency = 1
HealthText.TextColor3 = Color3.fromRGB(185, 190, 200)
HealthText.TextSize = 11
HealthText.Font = Enum.Font.Gotham
HealthText.TextXAlignment = Enum.TextXAlignment.Center

local InvLabel = Instance.new("TextLabel", MainFrame)
InvLabel.Size = UDim2.new(0, 280, 0, 20)
InvLabel.Position = UDim2.new(0, 10, 0, 72)
InvLabel.BackgroundTransparency = 1
InvLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
InvLabel.TextSize = 11
InvLabel.Font = Enum.Font.Code
InvLabel.TextXAlignment = Enum.TextXAlignment.Left
InvLabel.TextTruncate = Enum.TextTruncate.AtEnd

--------------------------------------------------------------------------------
-- СТАБИЛЬНЫЙ DRAWING ESP ДВИЖОК
--------------------------------------------------------------------------------
local espObjects = {}
local chamsObjects = {}

local function createESP(player)
    local esp = {
        Box = Drawing.new("Square"),
        Name = Drawing.new("Text"),
        Dist = Drawing.new("Text"),
        HealthBg = Drawing.new("Square"),
        HealthBar = Drawing.new("Square")
    }
    esp.Box.Thickness = 1; esp.Box.Color = Color3.fromRGB(255, 255, 255); esp.Box.Filled = false; esp.Box.Visible = false
    esp.Name.Size = 14; esp.Name.Center = true; esp.Name.Outline = true; esp.Name.Color = Color3.fromRGB(255, 255, 255); esp.Name.Font = 2; esp.Name.Visible = false
    esp.Dist.Size = 12; esp.Dist.Center = true; esp.Dist.Outline = true; esp.Dist.Color = Color3.fromRGB(200, 200, 200); esp.Dist.Font = 2; esp.Dist.Visible = false
    esp.HealthBg.Thickness = 1; esp.HealthBg.Color = Color3.fromRGB(0, 0, 0); esp.HealthBg.Filled = true; esp.HealthBg.Visible = false
    esp.HealthBar.Thickness = 1; esp.HealthBar.Color = Color3.fromRGB(255, 105, 180); esp.HealthBar.Filled = true; esp.HealthBar.Visible = false
    espObjects[player] = esp

    local highlight = Instance.new("Highlight")
    highlight.Name = "E_Highlight"
    highlight.FillColor = Color3.fromRGB(255, 105, 180)
    highlight.FillTransparency = 0.6
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Enabled = false
    highlight.Parent = ScreenGui
    chamsObjects[player] = highlight
end

local function removeESP(player)
    if espObjects[player] then for _, obj in pairs(espObjects[player]) do obj:Remove() end espObjects[player] = nil end
    if chamsObjects[player] then chamsObjects[player]:Destroy() chamsObjects[player] = nil end
end

for _, p in pairs(Players:GetPlayers()) do if p ~= LocalPlayer then createESP(p) end end
Players.PlayerAdded:Connect(createESP)
Players.PlayerRemoving:Connect(removeESP)

--------------------------------------------------------------------------------
-- УЛУЧШЕННЫЙ АЛГОРИТМ ФОКУСИРОВКИ АИМА (УПОР / ДАЛЬ)
--------------------------------------------------------------------------------
local function GetTargetFromFOV()
    local best, cRad = nil, Options.FovRadius.Value
    if Toggles.DynamicFov.Value then cRad = (Options.FovRadius.Value / Camera.FieldOfView) * 70 end
    UI_Elements.FovCircle.Radius = cRad
    UI_Elements.FovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    UI_Elements.FovCircle.Visible = Toggles.DrawFov.Value
    
    local sDist = cRad
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local alive, hum, root = IsAliveAndValid(p)
            if alive then
                local hitb = p.Character:FindFirstChild(currentRandomPart)
                if hitb then
                    local sp, onS = Camera:WorldToViewportPoint(hitb.Position)
                    if onS and IsVisibleOnScreen(hitb) then
                        local dC = (Vector2.new(sp.X, sp.Y) - UI_Elements.FovCircle.Position).Magnitude
                        
                        local realDist = (root.Position - Camera.CFrame.Position).Magnitude
                        if realDist < 15 then dC = dC * 0.5 end

                        if dC < sDist then sDist = dC; best = hitb end
                    end
                end
            end
        end
    end
    return best
end

--------------------------------------------------------------------------------
-- РАСШИРЕННЫЙ ХУК ДВИЖКА (МЕТАТАБЛИЦЫ RAYCAST + GETGC)
--------------------------------------------------------------------------------
local OldNamecall
OldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
    local args = {...}
    local method = getnamecallmethod()
    
    if Toggles.SilentAim.Value and Cache.CurrentSilentTarget and not checkcaller() then
        if method == "Raycast" and self == Workspace then
            local targetPos = Cache.CurrentSilentTarget.Position
            args[2] = (targetPos - args[1]).Unit * args[2].Magnitude
            return OldNamecall(self, unpack(args))
        end
        if method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" then
            local targetPos = Cache.CurrentSilentTarget.Position
            args[1] = Ray.new(args[1].Origin, (targetPos - args[1].Origin).Unit * 9999)
            return OldNamecall(self, unpack(args))
        end
    end
    return OldNamecall(self, ...)
end)

local function ProcessToolMods()
    pcall(function()
        for _, v in pairs(getgc(true)) do
            if type(v) == "table" then
                if rawget(v, "getfireDirection") or rawget(v, "GetFireDirection") then
                    local oldFunc = rawget(v, "getfireDirection") or rawget(v, "GetFireDirection")
                    local key = rawget(v, "getfireDirection") and "getfireDirection" or "GetFireDirection"
                    v[key] = function(self, origin, ...)
                        if Toggles.SilentAim.Value and Cache.CurrentSilentTarget then 
                            local targetPos = Cache.CurrentSilentTarget.Position
                            return (targetPos - origin).Unit 
                        end
                        return Camera.CFrame.LookVector
                    end
                end
                
                if rawget(v, "BaseBulletVelocity") or rawget(v, "Velocity") then
                    rawset(v, "BaseBulletVelocity", Toggles.SilentAim.Value and 999999 or 200)
                    rawset(v, "Velocity", Toggles.SilentAim.Value and 999999 or 200)
                end

                if Toggles.SilentAim.Value then
                    if rawget(v, "Recoil") or rawget(v, "recoil") then rawset(v, "Recoil", 0); rawset(v, "recoil", 0) end
                    if rawget(v, "Spread") or rawget(v, "spread") then rawset(v, "Spread", 0); rawset(v, "spread", 0) end
                    if rawget(v, "KickUp") or rawget(v, "kickUp") then rawset(v, "KickUp", 0); rawset(v, "kickUp", 0) end
                end
            end
        end
    end)
end

task.spawn(function()
    while task.wait(1) do if Toggles.SilentAim.Value then ProcessToolMods() end end
end)

LocalPlayer.CharacterAdded:Connect(function(char)
    char.ChildAdded:Connect(function(c) if c:IsA("Tool") then task.spawn(ProcessToolMods) end end)
end)

--------------------------------------------------------------------------------
-- ЕДИНЫЙ ЦИКЛ ОБНОВЛЕНИЯ (RENDER STEPPED)
--------------------------------------------------------------------------------
local lastTargetPlr = nil

RunService.RenderStepped:Connect(function()
    if Toggles.SilentAim.Value then
        Cache.CurrentSilentTarget = GetTargetFromFOV()
        if Cache.CurrentSilentTarget then
            local p, o = Camera:WorldToViewportPoint(Cache.CurrentSilentTarget.Position)
            UI_Elements.TargetDot.Position = Vector2.new(p.X, p.Y)
            UI_Elements.TargetDot.Visible = o
        else UI_Elements.TargetDot.Visible = false end
    else 
        UI_Elements.FovCircle.Visible = false; UI_Elements.TargetDot.Visible = false; Cache.CurrentSilentTarget = nil 
    end

    -- Рендеринг Drawing ESP и Chams
    for p, esp in pairs(espObjects) do
        local alive, hum, root = IsAliveAndValid(p)
        local chams = chamsObjects[p]

        if Toggles.MasterEsp.Value and alive then
            if chams then chams.Adornee = Toggles.EspHighlight.Value and p.Character or nil; chams.Enabled = Toggles.EspHighlight.Value end

            local head = p.Character:FindFirstChild("Head")
            local pos, onS = Camera:WorldToViewportPoint(root.Position)
            
            if onS and head then
                local hp = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
                local lp = Camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
                local h = math.abs(hp.Y - lp.Y)
                local w = h * 0.55
                
                if Toggles.EspBox.Value then
                    esp.Box.Size = Vector2.new(w, h); esp.Box.Position = Vector2.new(pos.X - w/2, hp.Y); esp.Box.Visible = true
                else esp.Box.Visible = false end

                if Toggles.EspName.Value then
                    esp.Name.Text = p.Name; esp.Name.Position = Vector2.new(pos.X, hp.Y - 18); esp.Name.Visible = true
                else esp.Name.Visible = false end
                
                if Toggles.EspDist.Value then
                    local dist = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and math.floor((LocalPlayer.Character.HumanoidRootPart.Position - root.Position).Magnitude) or 0
                    esp.Dist.Text = "[" .. dist .. "m]"; esp.Dist.Position = Vector2.new(pos.X, lp.Y + 2); esp.Dist.Visible = true
                else esp.Dist.Visible = false end
                
                if Toggles.EspHealth.Value then
                    local hPct = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                    esp.HealthBg.Size = Vector2.new(4, h); esp.HealthBg.Position = Vector2.new((pos.X - w/2) - 6, hp.Y); esp.HealthBg.Visible = true
                    esp.HealthBar.Size = Vector2.new(4, h * hPct); esp.HealthBar.Position = Vector2.new((pos.X - w/2) - 6, hp.Y + (h * (1 - hPct))); esp.HealthBar.Visible = true
                else esp.HealthBg.Visible = false; esp.HealthBar.Visible = false end
            else for _, obj in pairs(esp) do obj.Visible = false end end
        else
            for _, obj in pairs(esp) do obj.Visible = false end
            if chams then chams.Enabled = false end
        end
    end

    -- Логика Target HUD + Inventory Check
    if not HUD_Settings.Enabled then MainFrame.Visible = false; lastTargetPlr = nil; return end

    if Cache.CurrentSilentTarget and Cache.CurrentSilentTarget.Parent then
        local targetPlr = Players:GetPlayerFromCharacter(Cache.CurrentSilentTarget.Parent)
        local myChar = LocalPlayer.Character
        local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")

        if targetPlr and myRoot then
            local alive, hum, root = IsAliveAndValid(targetPlr)
            if alive then
                local distance = (myRoot.Position - root.Position).Magnitude
                NameLabel.Text = targetPlr.DisplayName
                DistLabel.Text = math.floor(distance) .. "m"
                HealthText.Text = math.floor(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
                InvLabel.Text = "Inv: " .. GetPlayerInventory(targetPlr)

                if lastTargetPlr ~= targetPlr then
                    lastTargetPlr = targetPlr
                    AvatarImage.Image = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. targetPlr.UserId .. "&width=150&height=150&format=png"
                end

                local healthPercent = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                TweenService:Create(HealthBar, TweenInfo.new(0.1), {
                    Size = UDim2.new(healthPercent, 0, 1, 0),
                