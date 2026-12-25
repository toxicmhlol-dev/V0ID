--[========================================================]--
--   V0ID 1.0 Beta  - BLACK UI / SLIM CONTROLS            --
--  (Integrated Fake WallHop & 10,000 WalkSpeed Support)   --
--[========================================================]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")
local _ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Camera = Workspace.CurrentCamera
local function getCamera()
    local cam = Workspace.CurrentCamera
    if cam then Camera = cam end
    return Camera
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    Camera = Workspace.CurrentCamera
end)

local function missing(t, f, fallback)
    if type(f) == t then return f end
    return fallback
end

-- Some executors print the boolean from isfile/isfolder (shows as "HH:MM:SS -- false")
local function silentCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local packed = table.pack(...)
    local ok, a, b, c
    do
        -- avoid writing built-in globals (Luau analyzer)
        ok, a, b, c = pcall(function()
            return fn(table.unpack(packed, 1, packed.n))
        end)
    end
    if not ok then return false end
    return a, b, c
end

local _writefile = missing("function", writefile, nil)
local _readfile = missing("function", readfile, nil)
local _isfile = missing("function", isfile, nil)
local _listfiles = missing("function", listfiles, nil)

local function safeWriteFile(file, data, safe)
    if not _writefile then return false end
    local ok = silentCall(_writefile, file, data)
    return ok and true or false
end

local function safeReadFile(file, safe)
    if not _readfile then return nil end
    local result = silentCall(_readfile, file)
    if result == false then return nil end
    return result
end

local function isfile(file)
    if type(file) ~= "string" or file == "" then return false end
    if _isfile then
        local result = silentCall(_isfile, file)
        if result == true then return true end
        if result == false then return false end
    end
    local data = safeReadFile(file, true)
    return data ~= nil and data ~= "" and data ~= false
end

local _makefolder = missing("function", makefolder, nil)
local _isfolder = missing("function", isfolder, nil)

local function makefolder(path)
    if not _makefolder then return false end
    return silentCall(_makefolder, path) and true or false
end

local function isfolder(path)
    if not _isfolder then return false end
    return silentCall(_isfolder, path) == true
end

local function listfilesQuiet(path)
    if not _listfiles then return nil end
    local result = silentCall(_listfiles, path)
    if type(result) == "table" then return result end
    return nil
end

-- UI Protection
local GUI_TARGET = missing("userdata", CoreGui, PlayerGui)
if GUI_TARGET:FindFirstChild("V0ID_V2") then
    GUI_TARGET.V0ID_V2:Destroy()
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "V0ID_V2"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = GUI_TARGET

local FOLDER_NAME = "v0id_engine"
local SETTINGS_FILE = FOLDER_NAME .. "/settings.json"

if makefolder and isfolder and not isfolder(FOLDER_NAME) then 
    makefolder(FOLDER_NAME) 
end

local EngineSettings = {
    Prefix = ";",
    Theme = {
        Shade1 = {8, 8, 8},
        Shade2 = {14, 14, 14},
        Shade3 = {30, 30, 30},
        Text1 = {255, 255, 255},
        Text2 = {0, 0, 0}
    }
}

local function saveSettings()
    if safeWriteFile then
        pcall(function() safeWriteFile(SETTINGS_FILE, HttpService:JSONEncode(EngineSettings), true) end)
    end
end

local function loadSettings()
    if isfile and isfile(SETTINGS_FILE) then
        local s, c = pcall(function() return safeReadFile(SETTINGS_FILE, true) end)
        if s and c then
            local ds, dec = pcall(function() return HttpService:JSONDecode(c) end)
            if ds and type(dec) == "table" then
                for k, v in pairs(dec) do EngineSettings[k] = v end
            end
        end
    else saveSettings() end
end
loadSettings()

-- Force pure dark theme + white text on startup (override old saved blue themes)
EngineSettings.Theme = EngineSettings.Theme or {}
EngineSettings.Theme.Shade1 = {8, 8, 8}
EngineSettings.Theme.Shade2 = {14, 14, 14}
EngineSettings.Theme.Shade3 = {22, 22, 22}
EngineSettings.Theme.Text1 = {255, 255, 255}
EngineSettings.Theme.Text2 = {0, 0, 0}
pcall(saveSettings)

-- Helper for Rounded Corners
local function addCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = radius or UDim.new(0, 6)
    corner.Parent = parent
    return corner
end

-- Theme System
local themeElements = { Shade1 = {}, Shade2 = {}, Shade3 = {}, Text1 = {} }

local toggleRegistry = {}
local savePlayerPosition, loadPlayerPosition

-- Typed helpers (silences Luau Instance? field errors; safe at runtime)
local function asPart(inst)
    if typeof(inst) == "Instance" and inst:IsA("BasePart") then
        return inst
    end
    return nil
end
local function asHum(inst)
    if typeof(inst) == "Instance" and inst:IsA("Humanoid") then
        return inst
    end
    return nil
end
local function asScript(inst)
    if typeof(inst) == "Instance" and (inst:IsA("Script") or inst:IsA("LocalScript")) then
        return inst
    end
    return nil
end

local function registerTheme(obj, prop, typeName, isToggle, getState)
    table.insert(themeElements[typeName], {Object = obj, Property = prop, IsToggle = isToggle, GetState = getState})
end

local MainFrame, TitleBar, CategoryBar, mainStroke
local activeTabBtn
local setActiveTab
local aimbot

local function applyTheme(shade1, shade2, shade3, text1)
    EngineSettings.Theme.Shade1 = shade1 or {8, 8, 8}
    EngineSettings.Theme.Shade2 = shade2 or {14, 14, 14}
    EngineSettings.Theme.Shade3 = shade3 or {22, 22, 22}
    if text1 then EngineSettings.Theme.Text1 = text1 end
    if not EngineSettings.Theme.Text1 then EngineSettings.Theme.Text1 = {255, 255, 255} end
    saveSettings()

    local s1 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade1))
    local s2 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade2))
    local s3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    local t1 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))

    for _, data in ipairs(themeElements.Shade1) do
        pcall(function() data.Object[data.Property] = s1 end)
    end
    for _, data in ipairs(themeElements.Shade2) do
        pcall(function() data.Object[data.Property] = s2 end)
    end
    for _, data in ipairs(themeElements.Shade3) do
        pcall(function()
            if data.IsToggle then
                local state = data.GetState and data.GetState() or false
                data.Object[data.Property] = state and Color3.fromRGB(255, 255, 255) or s3
            else
                data.Object[data.Property] = s3
            end
        end)
    end
    for _, data in ipairs(themeElements.Text1) do
        pcall(function() data.Object[data.Property] = t1 end)
    end
    -- Sync hard-coded chrome (category bar, strokes)
    pcall(function()
        if CategoryBar then CategoryBar.BackgroundColor3 = s2 end
        if MainFrame then MainFrame.BackgroundColor3 = s1 end
        if TitleBar then TitleBar.BackgroundColor3 = s2 end
        if mainStroke then
            mainStroke.Color = Color3.fromRGB(
                math.min(255, shade3[1] + 20),
                math.min(255, shade3[2] + 20),
                math.min(255, shade3[3] + 20)
            )
        end
    end)
    -- Refresh tab colors to match theme
    pcall(function()
        if activeTabBtn and setActiveTab then
            setActiveTab(activeTabBtn)
        end
    end)
end

-- UI Construction
local searchRegistry = {} -- { name, object, category }

MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 600, 0, 380)
MainFrame.Position = UDim2.new(0.5, -300, 0.5, -190)
-- Mobile / iPad (Tablet) / PC adaptive UI scale with rotation & camera-swap support
do
    local uiScale = Instance.new("UIScale")
    uiScale.Name = "V0ID_UIScale"
    uiScale.Parent = MainFrame
    local vpConn = nil
    local function refreshUIScale()
        local cam = Workspace.CurrentCamera
        local vx = (cam and cam.ViewportSize and cam.ViewportSize.X) or 1280
        local vy = (cam and cam.ViewportSize and cam.ViewportSize.Y) or 720
        local hasTouch = UserInputService.TouchEnabled == true
        local hasDesktopInput = UserInputService.KeyboardEnabled and UserInputService.MouseEnabled
        local isTablet = hasTouch and (vx >= 850 or vy >= 650) and (not hasDesktopInput or vx < 1200)
        local isPhone = hasTouch and not isTablet and (vx < 850 or vy < 650)

        if isPhone then
            local sx = (vx * 0.95) / 600
            local sy = (vy * 0.82) / 380
            local sc = math.clamp(math.min(sx, sy), 0.50, 0.92)
            uiScale.Scale = sc
            MainFrame.Position = UDim2.new(0.5, -300 * sc, 0.5, -190 * sc)
        elseif isTablet then
            local sx = (vx * 0.90) / 600
            local sy = (vy * 0.84) / 380
            local sc = math.clamp(math.min(sx, sy), 0.72, 1.15)
            uiScale.Scale = sc
            MainFrame.Position = UDim2.new(0.5, -300 * sc, 0.5, -190 * sc)
        else
            uiScale.Scale = 1
            MainFrame.Position = UDim2.new(0.5, -300, 0.5, -190)
        end
    end
    local function bindCameraViewport()
        if vpConn then
            pcall(function() vpConn:Disconnect() end)
            vpConn = nil
        end
        local cam = Workspace.CurrentCamera
        if cam then
            pcall(function()
                vpConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                    pcall(refreshUIScale)
                end)
            end)
        end
    end
    pcall(refreshUIScale)
    pcall(bindCameraViewport)
    pcall(function()
        Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
            pcall(bindCameraViewport)
            pcall(refreshUIScale)
        end)
    end)
end
MainFrame.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade1))
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
addCorner(MainFrame, UDim.new(0, 12))
registerTheme(MainFrame, "BackgroundColor3", "Shade1")

mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(40, 40, 40)
mainStroke.Thickness = 1
mainStroke.Transparency = 0.2
mainStroke.Parent = MainFrame

TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, -12, 0, 34)
TitleBar.Position = UDim2.new(0, 6, 0, 6)
TitleBar.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade2))
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame
addCorner(TitleBar, UDim.new(0, 10))
registerTheme(TitleBar, "BackgroundColor3", "Shade2")


local titleAccent = Instance.new("Frame")
titleAccent.Name = "Accent"
titleAccent.Size = UDim2.new(0, 2, 0, 14)
titleAccent.Position = UDim2.new(0, 8, 0.5, -8)
titleAccent.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
titleAccent.BorderSizePixel = 0
titleAccent.Parent = TitleBar
addCorner(titleAccent, UDim.new(1, 0))

local TitleText = Instance.new("TextLabel")
TitleText.Size = UDim2.new(0, 150, 1, 0)
TitleText.Position = UDim2.new(0, 16, 0, 0)
TitleText.BackgroundTransparency = 1
TitleText.Text = "V0ID 1.0 Beta"
TitleText.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
TitleText.TextXAlignment = Enum.TextXAlignment.Left
TitleText.Font = Enum.Font.GothamBold
TitleText.TextSize = 12
TitleText.Parent = TitleBar
registerTheme(TitleText, "TextColor3", "Text1")

-- Search bar in title
local SearchBox = Instance.new("TextBox")
SearchBox.Size = UDim2.new(1, -236, 0, 22)
SearchBox.Position = UDim2.new(0, 168, 0.5, -11)
SearchBox.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
SearchBox.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
SearchBox.PlaceholderText = "Search..."
SearchBox.PlaceholderColor3 = Color3.fromRGB(90, 90, 90)
SearchBox.Text = ""
SearchBox.Font = Enum.Font.Gotham
SearchBox.TextSize = 11
SearchBox.ClearTextOnFocus = false
SearchBox.TextXAlignment = Enum.TextXAlignment.Left
SearchBox.BorderSizePixel = 0
SearchBox.Parent = TitleBar
addCorner(SearchBox, UDim.new(0, 8))
local searchStroke = Instance.new("UIStroke")
searchStroke.Color = Color3.fromRGB(45, 45, 45)
searchStroke.Thickness = 1
searchStroke.Transparency = 0.35
searchStroke.Parent = SearchBox
registerTheme(SearchBox, "BackgroundColor3", "Shade3")
registerTheme(SearchBox, "TextColor3", "Text1")

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 10)
searchPad.PaddingRight = UDim.new(0, 10)
searchPad.Parent = SearchBox

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 20, 0, 18)
CloseBtn.Position = UDim2.new(1, -26, 0.5, -9)
CloseBtn.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
CloseBtn.BorderSizePixel = 0
CloseBtn.Text = "×"
CloseBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.Parent = TitleBar
addCorner(CloseBtn, UDim.new(0, 6))
local closeStroke = Instance.new("UIStroke")
closeStroke.Color = Color3.fromRGB(50, 50, 50)
closeStroke.Thickness = 1
closeStroke.Transparency = 0.4
closeStroke.Parent = CloseBtn
registerTheme(CloseBtn, "BackgroundColor3", "Shade3")
registerTheme(CloseBtn, "TextColor3", "Text1")

local MinimizeBtn = Instance.new("TextButton")
MinimizeBtn.Size = UDim2.new(0, 20, 0, 18)
MinimizeBtn.Position = UDim2.new(1, -50, 0.5, -9)
MinimizeBtn.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
MinimizeBtn.BorderSizePixel = 0
MinimizeBtn.Text = "–"
MinimizeBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
MinimizeBtn.Font = Enum.Font.GothamBold
MinimizeBtn.TextSize = 13
MinimizeBtn.Parent = TitleBar
addCorner(MinimizeBtn, UDim.new(0, 6))
local minStroke = Instance.new("UIStroke")
minStroke.Color = Color3.fromRGB(50, 50, 50)
minStroke.Thickness = 1
minStroke.Transparency = 0.4
minStroke.Parent = MinimizeBtn
registerTheme(MinimizeBtn, "BackgroundColor3", "Shade3")
registerTheme(MinimizeBtn, "TextColor3", "Text1")

-- Left vertical category sidebar
CategoryBar = Instance.new("Frame")
CategoryBar.Size = UDim2.new(0, 68, 1, -52)
CategoryBar.Position = UDim2.new(0, 6, 0, 46)
CategoryBar.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
CategoryBar.BorderSizePixel = 0
CategoryBar.Parent = MainFrame
addCorner(CategoryBar, UDim.new(0, 8))
registerTheme(CategoryBar, "BackgroundColor3", "Shade2")

local sidebarLayout = Instance.new("UIListLayout")
sidebarLayout.SortOrder = Enum.SortOrder.LayoutOrder
sidebarLayout.Padding = UDim.new(0, 4)
sidebarLayout.Parent = CategoryBar

local sidebarPad = Instance.new("UIPadding")
sidebarPad.PaddingTop = UDim.new(0, 6)
sidebarPad.PaddingBottom = UDim.new(0, 6)
sidebarPad.PaddingLeft = UDim.new(0, 5)
sidebarPad.PaddingRight = UDim.new(0, 5)
sidebarPad.Parent = CategoryBar

-- Content area to the right of sidebar
local ContentFrame = Instance.new("Frame")
ContentFrame.Size = UDim2.new(1, -88, 1, -56)
ContentFrame.Position = UDim2.new(0, 82, 0, 48)
ContentFrame.BackgroundTransparency = 1
ContentFrame.Parent = MainFrame

-- Category layout: "Left" (sidebar) or "Top" (horizontal tabs)
local categoryLayoutMode = "Left"
local applyCategoryLayout -- forward decl

local function createCategory(canvasHeight)
    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, 0, 1, 0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 3
    scroll.ScrollBarImageColor3 = Color3.fromRGB(100, 100, 110)
    scroll.CanvasSize = UDim2.new(0, 0, 0, canvasHeight or 380)
    scroll.ScrollingDirection = Enum.ScrollingDirection.Y
    scroll.ClipsDescendants = true
    scroll.Visible = false
    scroll.Parent = ContentFrame
    return scroll
end

local CatPlayer = createCategory(380)
local CatMovement = createCategory(420)
local CatAim = createCategory(420)
local CatVisuals = createCategory(900)
local CatTroll = createCategory(220)
local CatOther = createCategory(420) -- MISC
local CatSettings = createCategory(1000)
CatPlayer.Visible = true

local isMinimized = false
MinimizeBtn.MouseButton1Click:Connect(function()
    isMinimized = not isMinimized
    CategoryBar.Visible = not isMinimized
    ContentFrame.Visible = not isMinimized
    MainFrame.Size = isMinimized and UDim2.new(0, 600, 0, 36) or UDim2.new(0, 600, 0, 380)
    if not isMinimized then
        applyCategoryLayout(categoryLayoutMode)
    end
end)

-- Feature State & Floating Icon Setup
local icEnabled = (UserInputService.TouchEnabled == true) and not (UserInputService.KeyboardEnabled and UserInputService.MouseEnabled)
local tpIconEnabled = false
local fcIconEnabled = false
local whIconEnabled = false
local invIconEnabled = false
local flyIconEnabled = false
local aimIconEnabled = false

local floatingIcon = nil
local tpFloatingIcon = nil
local freecamFloatingIcon = nil
local flyFloatingPanel = nil
local aimFloatingIcon = nil
local wallHopFloatingIcon = nil
local invisFloatingIcon = nil

local function updateFloatingIconVisibility()
    if not icEnabled then
        if floatingIcon then floatingIcon.Visible = false end
        MainFrame.Visible = true
        return
    end
    if not floatingIcon then
        local cam = Workspace.CurrentCamera
        local isTabletIcon = UserInputService.TouchEnabled and cam and cam.ViewportSize.X >= 850
        local iconPx = isTabletIcon and 60 or 56
        floatingIcon = Instance.new("TextButton")
        floatingIcon.Size = UDim2.new(0, iconPx, 0, iconPx)
        floatingIcon.Position = UDim2.new(0, 20, 0.5, -math.floor(iconPx / 2))
        floatingIcon.BackgroundColor3 = Color3.fromRGB(18, 19, 24)
        floatingIcon.BorderSizePixel = 0
        floatingIcon.Text = "V0ID"
        floatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        floatingIcon.Font = Enum.Font.GothamBold
        floatingIcon.TextSize = isTabletIcon and 13 or 12
        floatingIcon.Visible = false
        floatingIcon.ZIndex = 999
        floatingIcon.Parent = ScreenGui
        addCorner(floatingIcon, UDim.new(1, 0))
        local fiStroke = Instance.new("UIStroke")
        fiStroke.Color = Color3.fromRGB(95, 102, 130)
        fiStroke.Thickness = 1.5
        fiStroke.Parent = floatingIcon

        local fDragging = false
        local fDragStart, fStartPos
        local _hasMoved = false

        floatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                fDragging = true
                _hasMoved = false
                fDragStart = input.Position
                fStartPos = floatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if fDragging and fDragStart and fStartPos and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - fDragStart
                if delta.Magnitude > 5 then _hasMoved = true end
                local camNow = Workspace.CurrentCamera
                local vp = (camNow and camNow.ViewportSize) or Vector2.new(1280, 720)
                local sz = floatingIcon.AbsoluteSize
                local nx = fStartPos.X.Offset + delta.X
                local ny = fStartPos.Y.Offset + delta.Y
                local minX = -(fStartPos.X.Scale * vp.X) + 4
                local maxX = (1 - fStartPos.X.Scale) * vp.X - sz.X - 4
                local minY = -(fStartPos.Y.Scale * vp.Y) + 4
                local maxY = (1 - fStartPos.Y.Scale) * vp.Y - sz.Y - 4
                floatingIcon.Position = UDim2.new(
                    fStartPos.X.Scale, math.clamp(nx, minX, maxX),
                    fStartPos.Y.Scale, math.clamp(ny, minY, maxY)
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if fDragging then
                    fDragging = false
                    if not _hasMoved then
                        MainFrame.Visible = true
                        floatingIcon.Visible = false
                    end
                end
            end
        end)
    end
end

local function updateTpIconVisibility()
    if not tpIconEnabled then
        if tpFloatingIcon then tpFloatingIcon.Visible = false end
        return
    end
    if not tpFloatingIcon then
        tpFloatingIcon = Instance.new("TextButton")
        tpFloatingIcon.Size = UDim2.new(0, 56, 0, 56)
        tpFloatingIcon.Position = UDim2.new(0, 100, 0, 200)
        tpFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
        tpFloatingIcon.BorderSizePixel = 0
        tpFloatingIcon.Text = "LOAD"
        tpFloatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        tpFloatingIcon.Font = Enum.Font.GothamBold
        tpFloatingIcon.TextSize = 16
        tpFloatingIcon.Visible = true
        tpFloatingIcon.ZIndex = 999
        tpFloatingIcon.Parent = ScreenGui
        addCorner(tpFloatingIcon, UDim.new(1, 0))

        local tpDragging = false
        local tpDragStart, tpStartPos
        local tpHasMoved = false

        tpFloatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                tpDragging = true
                tpHasMoved = false
                tpDragStart = input.Position
                tpStartPos = tpFloatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if tpDragging and tpDragStart and tpStartPos and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - tpDragStart
                if delta.Magnitude > 5 then tpHasMoved = true end
                tpFloatingIcon.Position = UDim2.new(
                    tpStartPos.X.Scale, tpStartPos.X.Offset + delta.X,
                    tpStartPos.Y.Scale, tpStartPos.Y.Offset + delta.Y
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if tpDragging then
                    tpDragging = false
                    if not tpHasMoved then
                        -- Load Pos (slot 1)
                        local ok = false
                        if type(S.loadPlayerPosition) == "function" then
                            local success, result = pcall(S.loadPlayerPosition, 1)
                            ok = success and result and true or false
                        end
                        if not ok then
                            local cf = S.savedPosCFrame or savedCF1 or _G.SavedPositionCFrame
                            if not cf then
                                warn("[V0ID] Load Pos: no saved position — use Save Position first")
                            else
                                local char = LocalPlayer.Character
                                local root = asPart(char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso")))
                                if root then
                                    for _ = 1, 12 do
                                        pcall(function()
                                            root.AssemblyLinearVelocity = Vector3.zero
                                            root.AssemblyAngularVelocity = Vector3.zero
                                            root.CFrame = cf
                                            if char:IsA("Model") then char:PivotTo(cf) end
                                        end)
                                        task.wait()
                                    end
                                    ok = true
                                end
                            end
                        end
                        if ok then
                            pcall(function()
                                tpFloatingIcon.BackgroundColor3 = Color3.fromRGB(50, 150, 50)
                                task.delay(0.4, function()
                                    if tpFloatingIcon then
                                        tpFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
                                    end
                                end)
                            end)
                        end
                    end
                end
            end
        end)

        -- Also wire Activated (more reliable than only InputEnded on some executors / mobile)
        tpFloatingIcon.MouseButton1Click:Connect(function()
            if tpHasMoved then return end
            local cf = S.savedPosCFrame or _G.SavedPositionCFrame
            if not cf then return end
            if type(S.loadPlayerPosition) == "function" then
                pcall(S.loadPlayerPosition, 1)
            else
                local char = LocalPlayer.Character
                local root = asPart(char and char:FindFirstChild("HumanoidRootPart"))
                if root then
                    task.spawn(function()
                        for _ = 1, 8 do
                            if not root.Parent then break end
                            pcall(function()
                                root.CFrame = cf
                                root.AssemblyLinearVelocity = Vector3.zero
                            end)
                            task.wait()
                        end
                    end)
                end
            end
        end)
        tpFloatingIcon.Active = true
        tpFloatingIcon.Selectable = true
    else
        tpFloatingIcon.Visible = true
    end
end

-- Fake WallHop State Variable
local fakeWallHopEnabled = false

local function updateWallHopIconVisibility()
    if not whIconEnabled then
        if wallHopFloatingIcon then wallHopFloatingIcon.Visible = false end
        return
    end
    if not wallHopFloatingIcon then
        wallHopFloatingIcon = Instance.new("TextButton")
        wallHopFloatingIcon.Size = UDim2.new(0, 56, 0, 56)
        wallHopFloatingIcon.Position = UDim2.new(0, 240, 0, 200)
        wallHopFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
        wallHopFloatingIcon.BorderSizePixel = 0
        wallHopFloatingIcon.Text = "WH"
        wallHopFloatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        wallHopFloatingIcon.Font = Enum.Font.GothamBold
        wallHopFloatingIcon.TextSize = 16
        wallHopFloatingIcon.Visible = true
        wallHopFloatingIcon.ZIndex = 999
        wallHopFloatingIcon.Parent = ScreenGui
        addCorner(wallHopFloatingIcon, UDim.new(1, 0))

        local whDragging = false
        local whDragStart, whStartPos
        local whHasMoved = false

        wallHopFloatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                whDragging = true
                whHasMoved = false
                whDragStart = input.Position
                whStartPos = wallHopFloatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if whDragging and whDragStart and whStartPos and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - whDragStart
                if delta.Magnitude > 5 then whHasMoved = true end
                wallHopFloatingIcon.Position = UDim2.new(
                    whStartPos.X.Scale, whStartPos.X.Offset + delta.X,
                    whStartPos.Y.Scale, whStartPos.Y.Offset + delta.Y
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if whDragging then
                    whDragging = false
                    if not whHasMoved then
                        fakeWallHopEnabled = not fakeWallHopEnabled
                        if fakeWallHopEnabled then
                            wallHopFloatingIcon.BackgroundColor3 = Color3.fromRGB(50, 150, 50)
                        else
                            wallHopFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
                        end
                    end
                end
            end
        end)
    else
        wallHopFloatingIcon.Visible = true
    end
end

-- Forward decls so icon handlers can call into FE invisible defined later
local S
local setInvisFull

local function updateInvisIconColor()
    if not invisFloatingIcon then return end
    local on = type(S) == "table" and S.invis_on == true
    invisFloatingIcon.BackgroundColor3 = on and Color3.fromRGB(50, 150, 50) or Color3.fromRGB(15, 15, 15)
    invisFloatingIcon.Text = on and "INV ON" or "INV"
end

local function setInvisibleState(on)
    on = on and true or false
    -- Yielding FE enable must not run inside raw input; spawn it
    task.spawn(function()
        if type(setInvisFull) == "function" then
            setInvisFull(on)
        elseif type(S) == "table" then
            S.invis_on = on
        end
        updateInvisIconColor()
        if toggleRegistry then
            local tog = toggleRegistry["Invisible (FE)"] or toggleRegistry["Invisible"]
            if tog then pcall(function() tog.set(on, false) end) end
        end
    end)
end

local function updateInvisIconVisibility()
    if not invIconEnabled then
        if invisFloatingIcon then invisFloatingIcon.Visible = false end
        return
    end
    if not invisFloatingIcon then
        invisFloatingIcon = Instance.new("TextButton")
        invisFloatingIcon.Name = "V0ID_InvisIcon"
        invisFloatingIcon.Size = UDim2.new(0, 56, 0, 56)
        invisFloatingIcon.Position = UDim2.new(0, 310, 0, 200)
        invisFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
        invisFloatingIcon.BorderSizePixel = 0
        invisFloatingIcon.Text = "INV"
        invisFloatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        invisFloatingIcon.Font = Enum.Font.GothamBold
        invisFloatingIcon.TextSize = 12
        invisFloatingIcon.Visible = true
        invisFloatingIcon.ZIndex = 999
        invisFloatingIcon.Active = true
        invisFloatingIcon.AutoButtonColor = true
        invisFloatingIcon.Selectable = true
        invisFloatingIcon.Parent = ScreenGui
        addCorner(invisFloatingIcon, UDim.new(1, 0))

        local invDragging = false
        local invDragStart, invStartPos
        local invHasMoved = false

        -- Same pattern as Wallhop icon (proven working in this UI)
        invisFloatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                invDragging = true
                invHasMoved = false
                invDragStart = input.Position
                invStartPos = invisFloatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if not invDragging or not invDragStart or not invStartPos or not input then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - invDragStart
                if delta.Magnitude > 12 then
                    invHasMoved = true
                    invisFloatingIcon.Position = UDim2.new(
                        invStartPos.X.Scale, invStartPos.X.Offset + delta.X,
                        invStartPos.Y.Scale, invStartPos.Y.Offset + delta.Y
                    )
                end
            end
        end)

        local invLastToggleAt = 0
        local function invDoToggle()
            local now = tick()
            if now - invLastToggleAt < 0.35 then return end
            invLastToggleAt = now
            local cur = (type(S) == "table" and S.invis_on) or false
            setInvisibleState(not cur)
        end

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if invDragging then
                    invDragging = false
                    if not invHasMoved then
                        invDoToggle()
                    end
                    invHasMoved = false
                end
            end
        end)

        -- Backup for executors that don't deliver InputEnded on GUI buttons
        invisFloatingIcon.MouseButton1Click:Connect(function()
            if invHasMoved then return end
            invDoToggle()
        end)
    else
        invisFloatingIcon.Visible = true
    end
    updateInvisIconColor()
end

-- Fly mini panel (black, rounded; no title / close / up / down)
local function setFlyFromPanel(on)
    on = on and true or false
    if toggleRegistry and toggleRegistry["Fly"] then
        toggleRegistry["Fly"].set(on, true)
    else
        S.flyActive = on
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if S.flyBv then pcall(function() S.flyBv:Destroy() end); S.flyBv = nil end
        if S.flyBg then pcall(function() S.flyBg:Destroy() end); S.flyBg = nil end
        if on and root and hum then
            hum.PlatformStand = true
            S.flyBv = Instance.new("BodyVelocity")
            S.flyBv.Name = "V0ID_FlyVelocity"
            S.flyBv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            S.flyBv.Velocity = Vector3.new(0, 0, 0)
            S.flyBv.Parent = root
            S.flyBg = Instance.new("BodyGyro")
            S.flyBg.Name = "V0ID_FlyGyro"
            S.flyBg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
            S.flyBg.P = 9e4
            local rp = asPart(root)
            if rp then S.flyBg.CFrame = rp.CFrame end
            S.flyBg.Parent = root
        elseif hum then
            hum.PlatformStand = false
        end
    end
end

local function updateFlyPanelVisuals()
    if not flyFloatingPanel then return end
    local flyBtn = flyFloatingPanel:FindFirstChild("FlyToggle")
    local spdLbl = flyFloatingPanel:FindFirstChild("SpeedLabel")
    if spdLbl then
        spdLbl.Text = tostring(math.floor(S.flySpeed or 100))
    end
    if flyBtn then
        local on = S.flyActive == true
        flyBtn.Text = on and "fly ON" or "fly"
        flyBtn.BackgroundColor3 = on and Color3.fromRGB(50, 150, 50) or Color3.fromRGB(30, 30, 30)
    end
end


local function updateAimIconColor()
    if not aimFloatingIcon then return end
    local ab = S.aimbot or aimbot
    local on = ab and ab.enabled
    aimFloatingIcon.BackgroundColor3 = on and Color3.fromRGB(50, 150, 50) or Color3.fromRGB(15, 15, 15)
    aimFloatingIcon.Text = on and "AIM ON" or "AIM"
end

local function updateAimIconVisibility()
    if not aimIconEnabled then
        if aimFloatingIcon then aimFloatingIcon.Visible = false end
        return
    end
    if not aimFloatingIcon then
        aimFloatingIcon = Instance.new("TextButton")
        aimFloatingIcon.Name = "V0ID_AimIcon"
        aimFloatingIcon.Size = UDim2.new(0, 56, 0, 56)
        aimFloatingIcon.Position = UDim2.new(0, 30, 0, 340)
        aimFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
        aimFloatingIcon.BorderSizePixel = 0
        aimFloatingIcon.Text = "AIM"
        aimFloatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        aimFloatingIcon.Font = Enum.Font.GothamBold
        aimFloatingIcon.TextSize = 14
        aimFloatingIcon.Visible = true
        aimFloatingIcon.ZIndex = 1000
        aimFloatingIcon.Active = true
        aimFloatingIcon.AutoButtonColor = true
        aimFloatingIcon.Parent = ScreenGui
        addCorner(aimFloatingIcon, UDim.new(1, 0))

        local dragging, dragStart, startPos, _hasMoved = false, nil, nil, false

        local function toggleAimFromIcon()
            local ab = S.aimbot or aimbot
            if not ab then
                return
            end
            S.aimbot = ab
            ab.enabled = not ab.enabled
            if not ab.enabled then
                ab.currentTarget = nil
                ab.currentPart = nil
                ab.keyHeld = false
                if ab.fovCircle then
                    pcall(function()
                        ab.fovCircle.Visible = ab.showFov and true or false
                    end)
                end
            end
            -- Sync Aim tab toggle if present
            local tog = toggleRegistry and (toggleRegistry["Enable Aimbot"] or toggleRegistry["Aimbot"])
            if tog and tog.set then
                pcall(function() tog.set(ab.enabled, false) end)
            end
            updateAimIconColor()
        end

        aimFloatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                _hasMoved = false
                dragStart = input.Position
                startPos = aimFloatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if not dragging or not dragStart or not startPos then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                if delta.Magnitude > 6 then _hasMoved = true end
                aimFloatingIcon.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if dragging then
                    dragging = false
                    if not _hasMoved then
                        toggleAimFromIcon()
                    end
                end
            end
        end)

        -- Backup click (some executors prefer MouseButton1Click)
        -- Only InputEnded toggles (MouseButton1Click would double-fire)
        updateAimIconColor()
    else
        aimFloatingIcon.Visible = true
        updateAimIconColor()
    end
end

local function updateFlyIconVisibility()
    if not flyIconEnabled then
        if flyFloatingPanel then flyFloatingPanel.Visible = false end
        return
    end
    if not flyFloatingPanel then
        flyFloatingPanel = Instance.new("Frame")
        flyFloatingPanel.Name = "V0ID_FlyPanel"
        flyFloatingPanel.Size = UDim2.new(0, 148, 0, 60)
        flyFloatingPanel.Position = UDim2.new(0, 24, 0, 280)
        flyFloatingPanel.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
        flyFloatingPanel.BorderSizePixel = 0
        flyFloatingPanel.Visible = true
        flyFloatingPanel.ZIndex = 999
        flyFloatingPanel.Active = true
        flyFloatingPanel.Parent = ScreenGui
        addCorner(flyFloatingPanel, UDim.new(0, 10))
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(40, 40, 40)
        stroke.Thickness = 1
        stroke.Parent = flyFloatingPanel

        local function mkBtn(name, text, x, y, w, h, cb)
            local b = Instance.new("TextButton")
            b.Name = name
            b.Size = UDim2.new(0, w, 0, h)
            b.Position = UDim2.new(0, x, 0, y)
            b.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
            b.BorderSizePixel = 0
            b.Text = text
            b.TextColor3 = Color3.fromRGB(255, 255, 255)
            b.Font = Enum.Font.GothamBold
            b.TextSize = 14
            b.ZIndex = 1000
            b.Parent = flyFloatingPanel
            addCorner(b, UDim.new(0, 8))
            b.MouseButton1Click:Connect(cb)
            return b
        end

        local flySpeedSteps = {100, 250, 400, 700, 1050, 1500}
        local function nearestFlyStepIndex()
            local cur = S.flySpeed or 100
            local best, bestDist = 1, math.huge
            for i, v in ipairs(flySpeedSteps) do
                local d = math.abs(v - cur)
                if d < bestDist then best, bestDist = i, d end
            end
            return best
        end
        mkBtn("PlusBtn", "+", 8, 6, 32, 22, function()
            local i = nearestFlyStepIndex()
            -- if already on a step, go next; else snap to nearest then next on next press
            if math.abs((S.flySpeed or 0) - flySpeedSteps[i]) < 1 then
                i = i % #flySpeedSteps + 1
            end
            S.flySpeed = flySpeedSteps[i]
            updateFlyPanelVisuals()
        end)
        local spd = Instance.new("TextLabel")
        spd.Name = "SpeedLabel"
        spd.Size = UDim2.new(0, 44, 0, 22)
        spd.Position = UDim2.new(0, 46, 0, 6)
        spd.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
        spd.BorderSizePixel = 0
        spd.Text = tostring(math.floor(S.flySpeed or 100))
        spd.TextColor3 = Color3.fromRGB(255, 255, 255)
        spd.Font = Enum.Font.GothamBold
        spd.TextSize = 13
        spd.ZIndex = 1000
        spd.Parent = flyFloatingPanel
        addCorner(spd, UDim.new(0, 8))
        mkBtn("MinusBtn", "-", 96, 6, 44, 22, function()
            local i = nearestFlyStepIndex()
            if math.abs((S.flySpeed or 0) - flySpeedSteps[i]) < 1 then
                i = i - 1
                if i < 1 then i = #flySpeedSteps end
            end
            S.flySpeed = flySpeedSteps[i]
            updateFlyPanelVisuals()
        end)
        mkBtn("FlyToggle", "fly", 8, 32, 132, 22, function()
            setFlyFromPanel(not S.flyActive)
            updateFlyPanelVisuals()
        end)

        -- Drag whole panel
        local dragging, dragStart, startPos, _hasMoved = false, nil, nil, false
        flyFloatingPanel.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                _hasMoved = false
                dragStart = input.Position
                startPos = flyFloatingPanel.Position
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if not dragging or not dragStart or not startPos then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                if delta.Magnitude > 8 then
                    _hasMoved = true
                    flyFloatingPanel.Position = UDim2.new(
                        startPos.X.Scale, startPos.X.Offset + delta.X,
                        startPos.Y.Scale, startPos.Y.Offset + delta.Y
                    )
                end
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
    else
        flyFloatingPanel.Visible = true
    end
    updateFlyPanelVisuals()
end

-- Freecam State & Mobile Controls
local freecamActive = false
local freecamPos = CFrame.new()
local freecamYaw, freecamPitch = 0, 0
local freecamSpeed = 5
local rightClickDown = false

local mobW, mobS, mobA, mobD, mobE, mobQ = false, false, false, false, false, false
local mobileControlGui = nil

UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        rightClickDown = true
        if freecamActive then
            UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        rightClickDown = false
        if freecamActive then
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        end
    end
end)

local function setupMobileFreecamControls(enabled)
    if enabled then
        if not mobileControlGui and UserInputService.TouchEnabled then
            mobileControlGui = Instance.new("ScreenGui")
            mobileControlGui.Name = "V0ID_MobileFreecam"
            mobileControlGui.ResetOnSpawn = false
            mobileControlGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
            mobileControlGui.Parent = ScreenGui

            local function createMobBtn(name, text, pos)
                local btn = Instance.new("TextButton")
                btn.Size = UDim2.new(0, 45, 0, 45)
                btn.Position = pos
                btn.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
                btn.BackgroundTransparency = 0.4
                btn.BorderSizePixel = 0
                btn.Text = text
                btn.TextColor3 = Color3.fromRGB(255, 255, 255)
                btn.Font = Enum.Font.GothamBold
                btn.TextSize = 16
                btn.ZIndex = 998
                btn.Parent = mobileControlGui
                addCorner(btn, UDim.new(0, 8))

                local function setVal(v)
                    if name == "W" then mobW = v
                    elseif name == "S" then mobS = v
                    elseif name == "A" then mobA = v
                    elseif name == "D" then mobD = v
                    elseif name == "E" then mobE = v
                    elseif name == "Q" then mobQ = v end
                end

                btn.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                        setVal(true)
                    end
                end)
                btn.InputEnded:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
                        setVal(false)
                    end
                end)
                return btn
            end

            createMobBtn("W", "W", UDim2.new(0, 60, 1, -145))
            createMobBtn("A", "A", UDim2.new(0, 15, 1, -100))
            createMobBtn("S", "S", UDim2.new(0, 60, 1, -100))
            createMobBtn("D", "D", UDim2.new(0, 105, 1, -100))
            createMobBtn("E", "Up", UDim2.new(0, 15, 1, -155))
            createMobBtn("Q", "Dn", UDim2.new(0, 105, 1, -155))
        elseif mobileControlGui then
            mobileControlGui.Enabled = true
        end
    else
        if mobileControlGui then
            mobileControlGui.Enabled = false
        end
        mobW, mobS, mobA, mobD, mobE, mobQ = false, false, false, false, false, false
    end
end

local function updateFreecamIconVisibility()
    if not fcIconEnabled then
        if freecamFloatingIcon then freecamFloatingIcon.Visible = false end
        return
    end
    if not freecamFloatingIcon then
        freecamFloatingIcon = Instance.new("TextButton")
        freecamFloatingIcon.Size = UDim2.new(0, 56, 0, 56)
        freecamFloatingIcon.Position = UDim2.new(0, 170, 0, 200)
        freecamFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
        freecamFloatingIcon.BorderSizePixel = 0
        freecamFloatingIcon.Text = "FC"
        freecamFloatingIcon.TextColor3 = Color3.fromRGB(255, 255, 255)
        freecamFloatingIcon.Font = Enum.Font.GothamBold
        freecamFloatingIcon.TextSize = 16
        freecamFloatingIcon.Visible = true
        freecamFloatingIcon.ZIndex = 999
        freecamFloatingIcon.Parent = ScreenGui
        addCorner(freecamFloatingIcon, UDim.new(1, 0))

        local fcDragging = false
        local fcDragStart, fcStartPos
        local fcHasMoved = false

        freecamFloatingIcon.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                fcDragging = true
                fcHasMoved = false
                fcDragStart = input.Position
                fcStartPos = freecamFloatingIcon.Position
            end
        end)

        UserInputService.InputChanged:Connect(function(input)
            if fcDragging and fcDragStart and fcStartPos and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - fcDragStart
                if delta.Magnitude > 5 then fcHasMoved = true end
                freecamFloatingIcon.Position = UDim2.new(
                    fcStartPos.X.Scale, fcStartPos.X.Offset + delta.X,
                    fcStartPos.Y.Scale, fcStartPos.Y.Offset + delta.Y
                )
            end
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                if fcDragging then
                    fcDragging = false
                    if not fcHasMoved then
                        freecamActive = not freecamActive
                        setupMobileFreecamControls(freecamActive)
                        local char = LocalPlayer.Character
                        local root = char and char:FindFirstChild("HumanoidRootPart")
                        local hum = char and char:FindFirstChildOfClass("Humanoid")
                        if freecamActive then
                            local rx, ry, _ = Camera.CFrame:ToEulerAnglesYXZ()
                            freecamYaw = ry
                            freecamPitch = rx
                            freecamPos = Camera.CFrame.Position
                            Camera.CameraType = Enum.CameraType.Scriptable
                            -- Character stays normal (no anchor / platform stand)
                            freecamFloatingIcon.BackgroundColor3 = Color3.fromRGB(50, 150, 50)
                        else
                            Camera.CameraType = Enum.CameraType.Custom
                            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
                            local rp = asPart(root)
                            if rp then rp.Anchored = false end
                            if hum then
                                hum.PlatformStand = false
                            end
                            freecamFloatingIcon.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
                        end
                    end
                end
            end
        end)
    else
        freecamFloatingIcon.Visible = true
    end
end

UserInputService.InputChanged:Connect(function(input)
    if freecamActive then
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            if rightClickDown then
                local delta = input.Delta
                freecamYaw = freecamYaw - delta.X * 0.005
                freecamPitch = math.clamp(freecamPitch - delta.Y * 0.005, -math.rad(89), math.rad(89))
            end
        elseif input.UserInputType == Enum.UserInputType.Touch then
            if not input then return end
            local pos = input.Position
            if not pos then return end
            local touchingControl = false
            if mobileControlGui and mobileControlGui.Enabled then
                for _, child in ipairs(mobileControlGui:GetChildren()) do
                    if child:IsA("GuiObject") then
                        local absPos = child.AbsolutePosition
                        local absSize = child.AbsoluteSize
                        if pos.X >= absPos.X and pos.X <= absPos.X + absSize.X and pos.Y >= absPos.Y and pos.Y <= absPos.Y + absSize.Y then
                            touchingControl = true
                            break
                        end
                    end
                end
            end
            
            if not touchingControl then
                local delta = input.Delta
                freecamYaw = freecamYaw - delta.X * 0.005
                freecamPitch = math.clamp(freecamPitch - delta.Y * 0.005, -math.rad(89), math.rad(89))
            end
        end
    end
end)

CloseBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
    local touchOnly = (UserInputService.TouchEnabled == true) and not (UserInputService.KeyboardEnabled and UserInputService.MouseEnabled)
    if icEnabled or touchOnly then
        if not floatingIcon then
            local prev = icEnabled
            icEnabled = true
            updateFloatingIconVisibility()
            icEnabled = prev
        end
        if floatingIcon then
            floatingIcon.Visible = true
        end
    end
end)


-- PC only: menu keybind default Ctrl (LeftControl). Hidden on mobile/tablet.
local menuKeybind = Enum.KeyCode.LeftControl
local menuKeybindName = "LeftControl"
local listeningForMenuKey = false
local menuKeyBtnRef = nil

local function isMobileDevice()
    if type(S) == "table" and S.isMobile then return true end
    if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        return true
    end
    return false
end

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if isMobileDevice() then return end
    if type(S) == "table" then
        if S.menuKeybind ~= nil then menuKeybind = S.menuKeybind end
        if S.menuKeybindName ~= nil then menuKeybindName = S.menuKeybindName end
        if S.listeningForMenuKey ~= nil then listeningForMenuKey = S.listeningForMenuKey end
        if S._menuKeyBtn ~= nil then menuKeyBtnRef = S._menuKeyBtn end
    end
    if listeningForMenuKey then
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode then
            if input.KeyCode == Enum.KeyCode.Escape then
                listeningForMenuKey = false
                if type(S) == "table" then S.listeningForMenuKey = false end
                if menuKeyBtnRef then
                    menuKeyBtnRef.Text = menuKeybindName or "LeftControl"
                    menuKeyBtnRef.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
                end
                return
            end
            menuKeybind = input.KeyCode
            menuKeybindName = input.KeyCode.Name
            listeningForMenuKey = false
            if type(S) == "table" then
                S.menuKeybind = menuKeybind
                S.menuKeybindName = menuKeybindName
                S.listeningForMenuKey = false
            end
            if menuKeyBtnRef then
                menuKeyBtnRef.Text = menuKeybindName
                menuKeyBtnRef.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            end
        end
        return
    end
    if menuKeybind and input.KeyCode == menuKeybind then
        MainFrame.Visible = not MainFrame.Visible
        if floatingIcon and icEnabled then
            floatingIcon.Visible = not MainFrame.Visible
        end
    end
end)

local dragging, dragStart, startPos
TitleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and dragStart and startPos and input and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

local tabButtons = {}
activeTabBtn = nil
setActiveTab = function(activeBtn)
    activeTabBtn = activeBtn
    for _, b in ipairs(tabButtons) do
        local stroke = b:FindFirstChild("TabStroke")
        if b == activeBtn then
            -- Selected: soft black fill, pure white text
            b.BackgroundColor3 = Color3.fromRGB(32, 32, 32)
            b.TextColor3 = Color3.fromRGB(255, 255, 255)
            if stroke then
                stroke.Color = Color3.fromRGB(90, 90, 90)
                stroke.Transparency = 0
            end
        else
            -- Idle: pure black, muted text
            b.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
            b.TextColor3 = Color3.fromRGB(155, 155, 155)
            if stroke then
                stroke.Color = Color3.fromRGB(28, 28, 28)
                stroke.Transparency = 0.35
            end
        end
    end
end

local function makeTab(name, posIndex, frame)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 22)
    btn.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
    btn.TextColor3 = Color3.fromRGB(155, 155, 155)
    btn.BorderSizePixel = 0
    btn.Text = name
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 10
    btn.AutoButtonColor = false
    btn.LayoutOrder = posIndex
    btn.Parent = CategoryBar
    addCorner(btn, UDim.new(0, 8))
    local tabStroke = Instance.new("UIStroke")
    tabStroke.Name = "TabStroke"
    tabStroke.Color = Color3.fromRGB(36, 36, 36)
    tabStroke.Thickness = 1
    tabStroke.Transparency = 0.25
    tabStroke.Parent = btn
    registerTheme(btn, "TextColor3", "Text1")
    table.insert(tabButtons, btn)

    btn.MouseEnter:Connect(function()
        if frame.Visible == false then
            btn.BackgroundColor3 = Color3.fromRGB(
                math.min(255, (EngineSettings.Theme.Shade2[1] or 36) + 8),
                math.min(255, (EngineSettings.Theme.Shade2[2] or 36) + 8),
                math.min(255, (EngineSettings.Theme.Shade2[3] or 37) + 8)
            )
        end
    end)
    btn.MouseLeave:Connect(function()
        if frame.Visible == false then
            btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade2))
            btn.TextColor3 = Color3.fromRGB(180, 180, 185)
        end
    end)

    btn.MouseButton1Click:Connect(function()
        CatPlayer.Visible = false
        CatMovement.Visible = false
        CatAim.Visible = false
        CatVisuals.Visible = false
        CatTroll.Visible = false
        CatOther.Visible = false
        CatSettings.Visible = false
        frame.Visible = true
        setActiveTab(btn)
        if SearchBox and SearchBox.Text and SearchBox.Text ~= "" then
            runSearch(SearchBox.Text)
        else
            for _, entry in ipairs(searchRegistry) do
                if entry.object then
                    if entry.origPos then
                        entry.object.Position = entry.origPos
                    end
                    entry.object.Visible = true
                end
            end
        end
    end)
    return btn
end

local tabPlayer = makeTab("Player", 1, CatPlayer)
local tabMovement = makeTab("Movement", 2, CatMovement)
local tabAim = makeTab("Aim", 3, CatAim)
local tabVisuals = makeTab("Visuals", 4, CatVisuals)
local tabTroll = makeTab("Troll", 5, CatTroll)
local tabOther = makeTab("MISC", 6, CatOther)
local tabSettings = makeTab("Settings", 7, CatSettings)


setActiveTab(tabPlayer)

applyCategoryLayout = function(mode)
    categoryLayoutMode = mode or "Left"
    if categoryLayoutMode == "Top" then
        -- Slim top tab bar
        CategoryBar.Size = UDim2.new(1, -12, 0, 34)
        CategoryBar.Position = UDim2.new(0, 6, 0, 44)
        sidebarLayout.FillDirection = Enum.FillDirection.Horizontal
        sidebarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        sidebarLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        sidebarLayout.Padding = UDim.new(0, 5)
        sidebarPad.PaddingTop = UDim.new(0, 5)
        sidebarPad.PaddingBottom = UDim.new(0, 5)
        sidebarPad.PaddingLeft = UDim.new(0, 6)
        sidebarPad.PaddingRight = UDim.new(0, 6)
        local n = math.max(1, #tabButtons)
        local gap = 5
        for _, b in ipairs(tabButtons) do
            b.Size = UDim2.new(1 / n, -gap, 1, -8)
            b.TextSize = 10
            local corner = b:FindFirstChildOfClass("UICorner")
            if corner then corner.CornerRadius = UDim.new(0, 4) end
        end
        pcall(function()
            sidebarLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
        end)
        ContentFrame.Size = UDim2.new(1, -12, 1, -88)
        ContentFrame.Position = UDim2.new(0, 6, 0, 82)
    else
        -- Slim left sidebar
        CategoryBar.Size = UDim2.new(0, 72, 1, -52)
        CategoryBar.Position = UDim2.new(0, 6, 0, 46)
        sidebarLayout.FillDirection = Enum.FillDirection.Vertical
        sidebarLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        sidebarLayout.VerticalAlignment = Enum.VerticalAlignment.Top
        sidebarLayout.Padding = UDim.new(0, 3)
        sidebarPad.PaddingTop = UDim.new(0, 5)
        sidebarPad.PaddingBottom = UDim.new(0, 5)
        sidebarPad.PaddingLeft = UDim.new(0, 4)
        sidebarPad.PaddingRight = UDim.new(0, 4)
        pcall(function()
            sidebarLayout.HorizontalFlex = Enum.UIFlexAlignment.None
        end)
        for _, b in ipairs(tabButtons) do
            b.Size = UDim2.new(1, 0, 0, 24)
            b.TextSize = 11
            local corner = b:FindFirstChildOfClass("UICorner")
            if corner then corner.CornerRadius = UDim.new(0, 6) end
        end
        ContentFrame.Size = UDim2.new(1, -88, 1, -56)
        ContentFrame.Position = UDim2.new(0, 82, 0, 48)
    end
    if activeTabBtn then
        setActiveTab(activeTabBtn)
    end
end

applyCategoryLayout(categoryLayoutMode)

local function hideAllCats()
    CatPlayer.Visible = false
    CatMovement.Visible = false
    CatAim.Visible = false
    CatVisuals.Visible = false
    CatTroll.Visible = false
    CatOther.Visible = false
    CatSettings.Visible = false
end

local function restoreAllSearchItems()
    for _, entry in ipairs(searchRegistry) do
        if entry.object then
            if entry.origPos then
                entry.object.Position = entry.origPos
            end
            entry.object.Visible = true
        end
    end
end

function runSearch(query)
    query = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

    if query == "" then
        restoreAllSearchItems()
        return
    end

    -- Ensure original positions are stored once
    for _, entry in ipairs(searchRegistry) do
        if entry.object and not entry.origPos then
            entry.origPos = entry.object.Position
        end
    end

    local matchesByCat = {}
    for _, entry in ipairs(searchRegistry) do
        if entry.object then
            local name = (entry.name or ""):lower()
            local aliases = (entry.aliases or ""):lower()
            local hit = name:find(query, 1, true) ~= nil or aliases:find(query, 1, true) ~= nil
            entry.object.Visible = false
            if hit then
                matchesByCat[entry.category] = matchesByCat[entry.category] or {}
                table.insert(matchesByCat[entry.category], entry)
            end
        end
    end

    local order = {CatPlayer, CatMovement, CatAim, CatVisuals, CatTroll, CatOther, CatSettings}
    local tabOrder = {tabPlayer, tabMovement, tabAim, tabVisuals, tabTroll, tabOther, tabSettings}

    local shownCat = nil
    for i, cat in ipairs(order) do
        local list = matchesByCat[cat]
        if list and #list > 0 then
            if not shownCat then
                shownCat = cat
                hideAllCats()
                cat.Visible = true
                setActiveTab(tabOrder[i])
            end
            -- Pack matches tightly in two columns
            local leftY, rightY = 14, 14
            for _, entry in ipairs(list) do
                local obj = entry.object
                local origX = entry.origPos and entry.origPos.X.Offset or obj.Position.X.Offset
                local h = obj.Size.Y.Offset
                if h < 1 then h = 28 end
                if origX >= 200 then
                    obj.Position = UDim2.new(0, origX, 0, rightY)
                    obj.Visible = true
                    rightY = rightY + h + 10
                else
                    obj.Position = UDim2.new(0, origX, 0, leftY)
                    obj.Visible = true
                    leftY = leftY + h + 10
                end
            end
        end
    end
end

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    runSearch(SearchBox.Text)
end)
SearchBox.FocusLost:Connect(function()
    runSearch(SearchBox.Text)
end)

-- Platform detection (mobile vs PC)
local IS_MOBILE = (UserInputService.TouchEnabled == true) and (UserInputService.KeyboardEnabled == false or UserInputService.MouseEnabled == false)
-- Touch tablets with keyboard still count as mobile-ish for perf
if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
    IS_MOBILE = true
end
-- Prefer touch-first when both exist on small screens
pcall(function()
    local cam = Workspace.CurrentCamera
    if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.X < 900 and UserInputService.TouchEnabled then
        IS_MOBILE = true
    end
end)

S = {
    isMobile = IS_MOBILE or (UserInputService.TouchEnabled == true),
    flyActive = false, flySpeed = 100, flyBv = nil, flyBg = nil, flyTpWalking = false,
    noclipActive = false, antiFlingActive = false, infJumpActive = false,
    vehicleNoclipActive = false, vehicleFlyActive = false, vehicleFlySpeed = 80,
    vFlyBv = nil, vFlyBg = nil,
    speedEnabled = false, speedVal = 16, defaultGameSpeed = 16,
    jumpEnabled = false, jumpVal = 50, defaultJumpPower = 50,
    touchFlingActive = false, invis_on = false, fullbrightActive = false,
    selectedTargetPlayer = nil,
    espCustomColor = Color3.new(1, 1, 1), espCustomThickness = 1, espColorMode = "solid",
    espState = { Names = false, Boxes = false, Health = false, Distance = false, Tracers = false, Chams = false, Outline = false, TeamCheck = false },
    -- Per-feature ESP look (color mode + thickness)
    espSettings = {
        Names    = { mode = "solid", color = Color3.fromRGB(255, 255, 255), thickness = 1 },
        Boxes    = { mode = "solid", color = Color3.fromRGB(255, 255, 255), thickness = 1 },
        Health   = { mode = "solid", color = Color3.fromRGB(60, 255, 80), thickness = 2 },
        Distance = { mode = "solid", color = Color3.fromRGB(200, 200, 200), thickness = 1 },
        Tracers  = { mode = "solid", color = Color3.fromRGB(255, 255, 255), thickness = 1 },
        Chams    = { mode = "solid", color = Color3.fromRGB(120, 180, 255), thickness = 1 },
        Outline  = { mode = "solid", color = Color3.fromRGB(255, 255, 255), thickness = 2 },
    },
}
do
    local ih = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    S.defaultGameSpeed = ih and ih.WalkSpeed or 16
    S.speedVal = math.floor(S.defaultGameSpeed)
end
S.menuKeybind = menuKeybind or Enum.KeyCode.LeftControl
S.menuKeybindName = menuKeybindName or "LeftControl"
S.listeningForMenuKey = false

S.savedPosCFrame = nil
S.savedPosCFrame2 = nil
_G.SavedPositionCFrame = nil -- legacy alias
_G.SavedPositionCFrame2 = nil

-- Save/Load Position (simple CFrame locals — proven exploit pattern)
local savedCF1 = nil
local savedCF2 = nil

local function getHRP()
    local char = LocalPlayer.Character
    if type(FEInvis) == "table" and FEInvis.on and FEInvis.fake and FEInvis.fake.Parent then
        char = FEInvis.fake
    end
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("UpperTorso")
end

savePlayerPosition = function(slot)
    local hrp = getHRP()
    if not hrp then
        warn("[V0ID] Save failed: no character/HRP")
        return false
    end
    local cf = hrp.CFrame
    if slot == 2 then
        savedCF2 = cf
        S.savedPosCFrame2 = cf
        pcall(function()
            if getgenv then getgenv().V0ID_CF2 = cf end
            _G.SavedPositionCFrame2 = cf
        end)
    else
        savedCF1 = cf
        S.savedPosCFrame = cf
        pcall(function()
            if getgenv then getgenv().V0ID_CF1 = cf end
            _G.SavedPositionCFrame = cf
        end)
    end
    print("[V0ID] SAVED slot", slot, tostring(cf.Position))
    return true
end
S.savePlayerPosition = savePlayerPosition

loadPlayerPosition = function(slot)
    local cf = nil
    if slot == 2 then
        cf = savedCF2 or S.savedPosCFrame2
        pcall(function()
            if not cf and getgenv and getgenv().V0ID_CF2 then cf = getgenv().V0ID_CF2 end
            if not cf then cf = _G.SavedPositionCFrame2 end
        end)
    else
        cf = savedCF1 or S.savedPosCFrame
        pcall(function()
            if not cf and getgenv and getgenv().V0ID_CF1 then cf = getgenv().V0ID_CF1 end
            if not cf then cf = _G.SavedPositionCFrame end
        end)
    end
    if not cf then
        warn("[V0ID] Load failed: no saved position in slot", slot)
        return false
    end

    local function apply(hrp)
        if not hrp or not hrp.Parent then return end
        pcall(function()
            hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
            hrp.CFrame = cf
        end)
        local model = hrp.Parent
        if model and model.IsA and model:IsA("Model") then
            pcall(function() model:PivotTo(cf) end)
        end
    end

    apply(getHRP())
    -- also try real character if different
    local ch = LocalPlayer.Character
    if ch then
        apply(ch:FindFirstChild("HumanoidRootPart"))
    end
    if type(FEInvis) == "table" and FEInvis.fake then
        apply(FEInvis.fake:FindFirstChild("HumanoidRootPart"))
    end

    -- Hold position for several frames (anti-rubberband)
    task.spawn(function()
        for _ = 1, 15 do
            RunService.Heartbeat:Wait()
            apply(getHRP())
            local ch2 = LocalPlayer.Character
            if ch2 then apply(ch2:FindFirstChild("HumanoidRootPart")) end
        end
    end)
    print("[V0ID] LOADED slot", slot, tostring(cf.Position))
    return true
end
S.loadPlayerPosition = loadPlayerPosition






local originalLighting = {
    Ambient = Lighting.Ambient,
    ColorShift_Bottom = Lighting.ColorShift_Bottom,
    ColorShift_Top = Lighting.ColorShift_Top,
    Brightness = Lighting.Brightness,
    GlobalShadows = Lighting.GlobalShadows,
    FogEnd = Lighting.FogEnd,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    ClockTime = Lighting.ClockTime
}

-- Section headers completely removed as requested

-- Forward decls for auto-save (used inside createToggle before full define)
local autoSaveEnabled = false
local autoLoadEnabled = false
local doAutoSave

-- Registry so configs can sync toggle UI + state

local function createToggle(parent, text, xPos, yPos, callback)
    local frame = Instance.new("Frame")
    -- Larger hit target on mobile
    local h = (S.isMobile or UserInputService.TouchEnabled) and 22 or 18
    frame.Size = UDim2.new(0, 190, 0, h)
    frame.Position = UDim2.new(0, xPos, 0, yPos)
    frame.BackgroundTransparency = 1
    frame.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    label.Font = Enum.Font.Gotham
    label.TextSize = 10
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.Parent = frame
    registerTheme(label, "TextColor3", "Text1")

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 14, 0, 14)
    btn.Position = UDim2.new(1, -14, 0.5, -7)
    btn.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.Parent = frame
    addCorner(btn, UDim.new(0, 4))
    local tStroke = Instance.new("UIStroke")
    tStroke.Color = Color3.fromRGB(55, 55, 55)
    tStroke.Thickness = 1
    tStroke.Parent = btn

    local state = false
    registerTheme(btn, "BackgroundColor3", "Shade3", true, function() return state end)

    local function setState(newState, fireCallback)
        state = newState and true or false
        btn.BackgroundColor3 = state and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(16, 16, 16)
        tStroke.Color = state and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(55, 55, 55)
        if fireCallback ~= false and callback then
            callback(state)
            -- Debounced auto-save on any toggle change
            if autoSaveEnabled then
                task.defer(function()
                    task.wait(0.35)
                    if autoSaveEnabled then
                        doAutoSave()
                    end
                end)
            end
        end
    end

    btn.MouseButton1Click:Connect(function()
        setState(not state, true)
    end)

    table.insert(searchRegistry, {
        name = text,
        object = frame,
        category = parent,
        origPos = frame.Position,
    })

    local api = {
        set = setState,
        get = function() return state end,
        button = btn,
        frame = frame,
        name = text,
    }
    toggleRegistry[text] = api
    return api
end

local function createButton(parent, text, xPos, yPos, callback, customWidth, customHeight)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, customWidth or 190, 0, customHeight or 18)
    btn.Position = UDim2.new(0, xPos, 0, yPos)
    btn.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
    btn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    btn.BorderSizePixel = 0
    btn.Text = text
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 10
    btn.TextTruncate = Enum.TextTruncate.AtEnd
    btn.AutoButtonColor = false
    btn.Parent = parent
    addCorner(btn, UDim.new(0, 8))
    local bStroke = Instance.new("UIStroke")
    bStroke.Color = Color3.fromRGB(42, 42, 42)
    bStroke.Thickness = 1
    bStroke.Transparency = 0.3
    bStroke.Parent = btn
    registerTheme(btn, "BackgroundColor3", "Shade3")
    registerTheme(btn, "TextColor3", "Text1")

    btn.MouseEnter:Connect(function()
        local s = EngineSettings.Theme.Shade3 or {22, 22, 22}
        btn.BackgroundColor3 = Color3.fromRGB(
            math.min(255, s[1] + 14),
            math.min(255, s[2] + 14),
            math.min(255, s[3] + 14)
        )
    end)
    btn.MouseLeave:Connect(function()
        btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3 or {22, 22, 22}))
    end)
    btn.MouseButton1Click:Connect(callback)

    table.insert(searchRegistry, {
        name = text,
        object = btn,
        category = parent,
        origPos = btn.Position,
    })

    return btn
end

local function createSlider(parent, text, xPos, yPos, minVal, maxVal, defaultVal, callback, inputMax, numbersOnly)
    -- inputMax: optional higher limit for typed values (slider still uses maxVal)
    -- numbersOnly: if true, focus shows only the number so you can type freely (used for WalkSpeed)
    local typeMax = inputMax or maxVal
    if type(defaultVal) ~= "number" then defaultVal = minVal end
    if maxVal <= minVal then maxVal = minVal + 1 end

    local container = Instance.new("Frame")
    container.Size = UDim2.new(0, 200, 0, 36)
    container.Position = UDim2.new(0, xPos, 0, yPos)
    container.BackgroundTransparency = 1
    container.Active = true
    container.Parent = parent

    local currentVal = math.floor(defaultVal)
    local textBox = Instance.new("TextBox")
    textBox.Size = UDim2.new(1, 0, 0, 14)
    textBox.BackgroundTransparency = 1
    textBox.Text = text .. ": " .. tostring(currentVal)
    textBox.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    textBox.Font = Enum.Font.Gotham
    textBox.TextSize = 10
    textBox.TextXAlignment = Enum.TextXAlignment.Left
    textBox.ClearTextOnFocus = false
    -- Only WalkSpeed (numbersOnly) allows typing; others are display-only
    if not numbersOnly then
        textBox.TextEditable = false
    end
    textBox.Parent = container
    registerTheme(textBox, "TextColor3", "Text1")

    -- Large invisible hit area (easy drag on PC + mobile)
    local hit = Instance.new("TextButton")
    hit.Name = "SliderHit"
    hit.Size = UDim2.new(1, 0, 0, 20)
    hit.Position = UDim2.new(0, 0, 0, 14)
    hit.BackgroundTransparency = 1
    hit.Text = ""
    hit.AutoButtonColor = false
    hit.Active = true
    hit.Parent = container

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 8)
    track.Position = UDim2.new(0, 0, 0.5, -4)
    track.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
    track.BorderSizePixel = 0
    track.Active = false
    track.Parent = hit
    addCorner(track, UDim.new(1, 0))
    registerTheme(track, "BackgroundColor3", "Shade3")

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
    fill.BorderSizePixel = 0
    fill.Parent = track
    addCorner(fill, UDim.new(1, 0))

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
    knob.BorderSizePixel = 0
    knob.ZIndex = 2
    knob.Parent = track
    addCorner(knob, UDim.new(1, 0))

    local function updateKnob()
        if not knob or not track then return end
        local range = maxVal - minVal
        if range <= 0 then range = 1 end
        local posPct = math.clamp((math.min(currentVal, maxVal) - minVal) / range, 0, 1)
        knob.Position = UDim2.new(posPct, -7, 0.5, -7)
        fill.Size = UDim2.new(posPct, 0, 1, 0)
    end
    updateKnob()

    local function setLabel()
        textBox.Text = text .. ": " .. tostring(currentVal)
    end

    local function applyFromX(x)
        if not hit or not hit.Parent then return end
        local absPos = hit.AbsolutePosition
        local absSize = hit.AbsoluteSize
        if not absPos or not absSize or absSize.X <= 0 then return end
        local posPct = math.clamp((x - absPos.X) / absSize.X, 0, 1)
        currentVal = math.floor(minVal + (maxVal - minVal) * posPct + 0.5)
        updateKnob()
        setLabel()
        if callback then callback(currentVal) end
    end

    local sliding = false
    local function beginSlide(input)
        if not input then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = true
            applyFromX(input.Position.X)
        end
    end
    hit.InputBegan:Connect(beginSlide)
    track.InputBegan:Connect(beginSlide)
    knob.InputBegan:Connect(beginSlide)
    UserInputService.InputEnded:Connect(function(input)
        if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            sliding = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not sliding or not input then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
        applyFromX(input.Position.X)
    end)

    if numbersOnly then
        -- Click to edit ONLY the number (not the label text)
        textBox.Focused:Connect(function()
            textBox.Text = tostring(currentVal)
            textBox.CursorPosition = #textBox.Text + 1
        end)
        textBox:GetPropertyChangedSignal("Text"):Connect(function()
            if textBox:IsFocused() then
                local cleaned = textBox.Text:gsub("%D", "") -- digits only
                if cleaned ~= textBox.Text then
                    textBox.Text = cleaned
                    textBox.CursorPosition = #cleaned + 1
                end
            end
        end)
    end

    textBox.FocusLost:Connect(function()
        local rawVal = textBox.Text:match(":%s*(%-?%d+)") or textBox.Text:match("(%d+)") or textBox.Text
        local num = tonumber(rawVal)
        if num then
            currentVal = math.clamp(math.floor(num), minVal, typeMax)
            updateKnob()
            setLabel()
            if callback then callback(currentVal) end
        else
            setLabel()
        end
    end)

    table.insert(searchRegistry, {
        name = text,
        object = container,
        category = parent,
        origPos = container.Position,
    })
end

-- Populate Player Tab (Noclip + Select Player + TP tools)
createToggle(CatPlayer, "Noclip", 8, 14, function(s) S.noclipActive = s end)

local function getOccupiedSeat()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    local seat = hum.SeatPart
    if seat and (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then
        return seat
    end
    return nil
end

local function getVehicleRoot(seat)
    if not seat then return nil end
    -- Prefer PrimaryPart of containing model, else the seat itself
    local model = seat:FindFirstAncestorOfClass("Model")
    if model and model.PrimaryPart then
        return model.PrimaryPart, model
    end
    if model then
        local base = model:FindFirstChild("Chassis") or model:FindFirstChild("Body") or model:FindFirstChildWhichIsA("BasePart")
        if base then return base, model end
    end
    return seat, model
end

S._restoreVNoclipParts = function()
    if S._vNoclipSaved then
        for part, orig in pairs(S._vNoclipSaved) do
            if part and part.Parent then
                pcall(function() part.CanCollide = orig end)
            end
        end
    end
    S._vNoclipSaved = {}
    S._vNoclipSeat = nil
    S._vNoclipParts = nil
end

createToggle(CatPlayer, "VNoclip", 8, 40, function(s)
    S.vehicleNoclipActive = s and true or false
    if not S.vehicleNoclipActive then
        S._restoreVNoclipParts()
    end
end)



-- Character trails (Rainbow / Galaxy)
S._trailParts = S._trailParts or {}
local function destroyPlayerTrail()
    for _, obj in ipairs(S._trailParts or {}) do
        pcall(function() obj:Destroy() end)
    end
    S._trailParts = {}
end

function updatePlayerTrail()
    destroyPlayerTrail()
    if not (S.rainbowTrail or S.galaxyTrail) then return end
    local char = LocalPlayer.Character
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local function makeAttach(name, y)
        local a = Instance.new("Attachment")
        a.Name = name
        a.Position = Vector3.new(0, y, 0)
        a.Parent = hrp
        return a
    end

    local parts = {}
    if S.galaxyTrail then
        -- Wide dark nebula, mid dust band, thin star core
        local layers = {
            {
                name = "Nebula", y0 = 0.55, y1 = -1.35, life = 1.7, light = 0.25,
                width = {4.2, 2.6, 0.15},
                trans = {0.62, 0.78, 1},
                cols = {
                    Color3.fromRGB(6, 4, 22),
                    Color3.fromRGB(28, 12, 70),
                    Color3.fromRGB(18, 28, 90),
                    Color3.fromRGB(48, 18, 110),
                },
            },
            {
                name = "Dust", y0 = 0.25, y1 = -0.95, life = 1.05, light = 0.55,
                width = {1.5, 0.7, 0},
                trans = {0.35, 0.6, 1},
                cols = {
                    Color3.fromRGB(40, 20, 110),
                    Color3.fromRGB(20, 60, 160),
                    Color3.fromRGB(90, 40, 180),
                    Color3.fromRGB(15, 20, 60),
                },
            },
            {
                name = "Stars", y0 = 0.05, y1 = -0.45, life = 0.45, light = 1,
                width = {0.28, 0.12, 0},
                trans = {0.05, 0.25, 1},
                cols = {
                    Color3.fromRGB(255, 255, 255),
                    Color3.fromRGB(190, 220, 255),
                    Color3.fromRGB(220, 180, 255),
                    Color3.fromRGB(255, 245, 220),
                },
            },
        }
        local trails = {}
        for _, L in ipairs(layers) do
            local a0 = makeAttach("V0ID_" .. L.name .. "A", L.y0)
            local a1 = makeAttach("V0ID_" .. L.name .. "B", L.y1)
            local trail = Instance.new("Trail")
            trail.Name = "V0ID_Galaxy_" .. L.name
            trail.Attachment0 = a0
            trail.Attachment1 = a1
            trail.Lifetime = L.life
            trail.MinLength = 0.02
            trail.LightEmission = L.light
            trail.LightInfluence = 0
            trail.FaceCamera = true
            trail.WidthScale = NumberSequence.new({
                NumberSequenceKeypoint.new(0, L.width[1]),
                NumberSequenceKeypoint.new(0.4, L.width[2]),
                NumberSequenceKeypoint.new(1, L.width[3]),
            })
            trail.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, L.trans[1]),
                NumberSequenceKeypoint.new(0.55, L.trans[2]),
                NumberSequenceKeypoint.new(1, L.trans[3]),
            })
            trail.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, L.cols[1]),
                ColorSequenceKeypoint.new(0.35, L.cols[2]),
                ColorSequenceKeypoint.new(0.7, L.cols[3]),
                ColorSequenceKeypoint.new(1, L.cols[4]),
            })
            trail.Parent = hrp
            table.insert(parts, a0)
            table.insert(parts, a1)
            table.insert(parts, trail)
            table.insert(trails, trail)
        end

        local stars = Instance.new("ParticleEmitter")
        stars.Name = "V0ID_GalaxyStars"
        stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        stars.Rate = 22
        stars.Lifetime = NumberRange.new(0.35, 0.85)
        stars.Speed = NumberRange.new(0.15, 1.4)
        stars.SpreadAngle = Vector2.new(180, 180)
        stars.Rotation = NumberRange.new(0, 360)
        stars.RotSpeed = NumberRange.new(-40, 40)
        stars.LightEmission = 1
        stars.LightInfluence = 0
        stars.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.22),
            NumberSequenceKeypoint.new(0.4, 0.12),
            NumberSequenceKeypoint.new(1, 0),
        })
        stars.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.15),
            NumberSequenceKeypoint.new(1, 1),
        })
        stars.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(180, 210, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 90, 255)),
        })
        stars.Parent = hrp
        table.insert(parts, stars)

        local dust = Instance.new("ParticleEmitter")
        dust.Name = "V0ID_GalaxyDust"
        dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
        dust.Rate = 8
        dust.Lifetime = NumberRange.new(0.6, 1.2)
        dust.Speed = NumberRange.new(0.05, 0.45)
        dust.SpreadAngle = Vector2.new(180, 180)
        dust.LightEmission = 0.15
        dust.LightInfluence = 0
        dust.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.8),
            NumberSequenceKeypoint.new(1, 1.8),
        })
        dust.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.72),
            NumberSequenceKeypoint.new(1, 1),
        })
        dust.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 16, 70)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(18, 40, 110)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 6, 24)),
        })
        dust.Parent = hrp
        table.insert(parts, dust)

        S._trailParts = parts
        S._trailLayers = trails
        S._trailInstance = trails[2]
        return
    end

    local a0 = makeAttach("V0ID_TrailA0", 0.1)
    local a1 = makeAttach("V0ID_TrailA1", -0.9)
    local trail = Instance.new("Trail")
    trail.Name = "V0ID_Trail"
    trail.Attachment0 = a0
    trail.Attachment1 = a1
    trail.Lifetime = 0.65
        trail.MinLength = 0.1
        trail.LightEmission = 0.7
        trail.LightInfluence = 0
        trail.WidthScale = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1.2),
            NumberSequenceKeypoint.new(1, 0),
        })
        trail.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.12),
            NumberSequenceKeypoint.new(1, 1),
        })
        trail.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 50, 50)),
            ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 200, 40)),
            ColorSequenceKeypoint.new(0.4, Color3.fromRGB(50, 255, 80)),
            ColorSequenceKeypoint.new(0.6, Color3.fromRGB(50, 180, 255)),
            ColorSequenceKeypoint.new(0.8, Color3.fromRGB(150, 60, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 50, 180)),
        })
    trail.Parent = hrp
    S._trailParts = { a0, a1, trail }
    S._trailInstance = trail
end



local function resolveEspColor(key)
    local st = S.espSettings and S.espSettings[key]
    if not st then
        return S.espCustomColor or Color3.new(1, 1, 1), S.espCustomThickness or 1
    end
    local mode = st.mode or "solid"
    local thick = st.thickness or 1
    if mode == "rainbow" then
        local hue = (os.clock() * 0.35) % 1
        return Color3.fromHSV(hue, 1, 1), thick
    elseif mode == "galaxy" then
        local t = os.clock() * 0.25
        local hue = (0.7 + math.sin(t) * 0.12) % 1
        return Color3.fromHSV(hue, 0.55, 1), thick
    end
    return st.color or Color3.new(1, 1, 1), thick
end

-- Visuals / ESP toggles (after UI helpers exist)
do
    if not S.espSettings then S.espSettings = {} end

    local COLOR_PRESETS = {
        { name = "White",   mode = "solid", color = Color3.fromRGB(255, 255, 255) },
        { name = "Red",     mode = "solid", color = Color3.fromRGB(255, 75, 75) },
        { name = "Green",   mode = "solid", color = Color3.fromRGB(80, 255, 120) },
        { name = "Blue",    mode = "solid", color = Color3.fromRGB(80, 160, 255) },
        { name = "Yellow",  mode = "solid", color = Color3.fromRGB(255, 220, 70) },
        { name = "Rainbow", mode = "rainbow", color = Color3.fromRGB(255, 120, 200) },
        { name = "Galaxy",  mode = "galaxy", color = Color3.fromRGB(150, 110, 255) },
    }

    local rows = {}
    local teamFrame = nil

    local function ensureSetting(key, defaults)
        if not S.espSettings[key] then
            S.espSettings[key] = {
                mode = defaults.mode or "solid",
                color = defaults.color or Color3.new(1, 1, 1),
                thickness = defaults.thickness or 1,
            }
        end
        return S.espSettings[key]
    end

    local function reflowEspRows()
        local y = 10
        for _, row in ipairs(rows) do
            if row.header then
                row.header.Visible = true
                row.header.Position = UDim2.new(0, 8, 0, y)
                if row.searchEntry then
                    row.searchEntry.origPos = row.header.Position
                end
            end
            y = y + 30
            if row.open and row.panel then
                row.panel.Visible = true
                row.panel.Position = UDim2.new(0, 8, 0, y)
                y = y + (row.panelH or 52) + 6
            elseif row.panel then
                row.panel.Visible = false
            end
        end
        if teamFrame then
            teamFrame.Visible = true
            teamFrame.Position = UDim2.new(0, 8, 0, y + 4)
            y = y + 34
        end
        pcall(function()
            CatVisuals.CanvasSize = UDim2.new(0, 0, 0, math.max(y + 50, 420))
            CatVisuals.CanvasPosition = Vector2.new(0, 0)
        end)
    end

    local function createEspRow(label, key, opts)
        opts = opts or {}
        local hasThick = opts.thickness ~= false
        local st = ensureSetting(key, {
            mode = "solid",
            color = opts.color or Color3.new(1, 1, 1),
            thickness = opts.defaultThickness or 1,
        })

        local y0 = 10 + #rows * 30

        local header = Instance.new("Frame")
        header.Name = "EspRow_" .. key
        header.Size = UDim2.new(0, 232, 0, 26)
        header.Position = UDim2.new(0, 8, 0, y0)
        header.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
        header.BorderSizePixel = 0
        header.Visible = true
        header.Parent = CatVisuals
        addCorner(header, UDim.new(0, 6))
        local hs = Instance.new("UIStroke")
        hs.Color = Color3.fromRGB(38, 38, 42)
        hs.Thickness = 1
        hs.Transparency = 0.4
        hs.Parent = header

        local nameLbl = Instance.new("TextLabel")
        nameLbl.Size = UDim2.new(1, -56, 1, 0)
        nameLbl.Position = UDim2.new(0, 10, 0, 0)
        nameLbl.BackgroundTransparency = 1
        nameLbl.Text = label
        nameLbl.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        nameLbl.Font = Enum.Font.Gotham
        nameLbl.TextSize = 11
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.Parent = header
        registerTheme(nameLbl, "TextColor3", "Text1")

        local check = Instance.new("TextButton")
        check.Size = UDim2.new(0, 16, 0, 16)
        check.Position = UDim2.new(1, -48, 0.5, -8)
        check.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
        check.BorderSizePixel = 0
        check.Text = ""
        check.AutoButtonColor = false
        check.Parent = header
        addCorner(check, UDim.new(0, 4))
        local ckStroke = Instance.new("UIStroke")
        ckStroke.Color = Color3.fromRGB(55, 55, 55)
        ckStroke.Thickness = 1
        ckStroke.Parent = check

        local enabled = false
        local function setEnabled(on)
            enabled = on and true or false
            S.espState[key] = enabled
            check.BackgroundColor3 = enabled and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(16, 16, 16)
            ckStroke.Color = enabled and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(55, 55, 55)
        end
        check.MouseButton1Click:Connect(function()
            setEnabled(not enabled)
        end)
        toggleRegistry[label] = {
            set = function(v) setEnabled(v) end,
            get = function() return enabled end,
            button = check,
            frame = header,
            name = label,
        }

        local searchEntry = {
            name = label,
            object = header,
            category = CatVisuals,
            origPos = header.Position,
        }
        table.insert(searchRegistry, searchEntry)

        -- ··· dropdown button (KEEP)
        local gear = Instance.new("TextButton")
        gear.Size = UDim2.new(0, 22, 0, 18)
        gear.Position = UDim2.new(1, -26, 0.5, -9)
        gear.BackgroundColor3 = Color3.fromRGB(30, 30, 34)
        gear.Text = "···"
        gear.TextColor3 = Color3.fromRGB(170, 170, 175)
        gear.Font = Enum.Font.GothamBold
        gear.TextSize = 10
        gear.BorderSizePixel = 0
        gear.AutoButtonColor = false
        gear.Parent = header
        addCorner(gear, UDim.new(0, 5))

        local panelH = hasThick and 78 or 48
        local panel = Instance.new("Frame")
        panel.Name = "EspPanel_" .. key
        panel.Size = UDim2.new(0, 232, 0, panelH)
        panel.Position = UDim2.new(0, 8, 0, y0 + 30)
        panel.BackgroundColor3 = Color3.fromRGB(16, 16, 18)
        panel.BorderSizePixel = 0
        panel.Visible = false
        panel.ClipsDescendants = true
        panel.Parent = CatVisuals
        addCorner(panel, UDim.new(0, 7))
        local ps = Instance.new("UIStroke")
        ps.Color = Color3.fromRGB(40, 40, 44)
        ps.Thickness = 1
        ps.Transparency = 0.35
        ps.Parent = panel

        local selectedChip = nil
        local chipX = 10
        for _, preset in ipairs(COLOR_PRESETS) do
            local chip = Instance.new("TextButton")
            chip.Size = UDim2.new(0, 26, 0, 16)
            chip.Position = UDim2.new(0, chipX, 0, 10)
            chip.BackgroundColor3 = preset.color
            chip.Text = ""
            chip.BorderSizePixel = 0
            chip.AutoButtonColor = false
            chip.Parent = panel
            addCorner(chip, UDim.new(0, 4))
            local chipStroke = Instance.new("UIStroke")
            chipStroke.Thickness = 1.5
            chipStroke.Color = Color3.fromRGB(255, 255, 255)
            chipStroke.Transparency = 1
            chipStroke.Parent = chip
            chip.MouseButton1Click:Connect(function()
                st.mode = preset.mode
                st.color = preset.color
                if selectedChip then selectedChip.Transparency = 1 end
                chipStroke.Transparency = 0
                selectedChip = chipStroke
            end)
            if st.mode == preset.mode then
                if preset.mode ~= "solid" or (typeof(st.color) == "Color3" and math.abs(st.color.R - preset.color.R) < 0.08) then
                    chipStroke.Transparency = 0
                    selectedChip = chipStroke
                end
            end
            chipX = chipX + 30
        end

        if hasThick then
            local tTitle = Instance.new("TextLabel")
            tTitle.Size = UDim2.new(0, 58, 0, 14)
            tTitle.Position = UDim2.new(0, 10, 0, 36)
            tTitle.BackgroundTransparency = 1
            tTitle.Text = "Thick"
            tTitle.TextColor3 = Color3.fromRGB(130, 130, 140)
            tTitle.Font = Enum.Font.Gotham
            tTitle.TextSize = 10
            tTitle.TextXAlignment = Enum.TextXAlignment.Left
            tTitle.Parent = panel

            local valLbl = Instance.new("TextLabel")
            valLbl.Size = UDim2.new(0, 16, 0, 14)
            valLbl.Position = UDim2.new(1, -22, 0, 36)
            valLbl.BackgroundTransparency = 1
            valLbl.Text = tostring(st.thickness or 1)
            valLbl.TextColor3 = Color3.fromRGB(220, 220, 220)
            valLbl.Font = Enum.Font.GothamMedium
            valLbl.TextSize = 10
            valLbl.Parent = panel

            local track = Instance.new("TextButton")
            track.Size = UDim2.new(0, 120, 0, 16)
            track.Position = UDim2.new(0, 64, 0, 34)
            track.BackgroundTransparency = 1
            track.Text = ""
            track.AutoButtonColor = false
            track.Parent = panel

            local trackBar = Instance.new("Frame")
            trackBar.Size = UDim2.new(1, 0, 0, 4)
            trackBar.Position = UDim2.new(0, 0, 0.5, -2)
            trackBar.BackgroundColor3 = Color3.fromRGB(32, 32, 36)
            trackBar.BorderSizePixel = 0
            trackBar.Parent = track
            addCorner(trackBar, UDim.new(1, 0))

            local pct0 = math.clamp(((st.thickness or 1) - 1) / 4, 0, 1)
            local fill = Instance.new("Frame")
            fill.Size = UDim2.new(pct0, 0, 1, 0)
            fill.BackgroundColor3 = Color3.fromRGB(210, 210, 220)
            fill.BorderSizePixel = 0
            fill.Parent = trackBar
            addCorner(fill, UDim.new(1, 0))

            local knob = Instance.new("Frame")
            knob.Size = UDim2.new(0, 10, 0, 10)
            knob.Position = UDim2.new(pct0, -5, 0.5, -5)
            knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            knob.BorderSizePixel = 0
            knob.Parent = trackBar
            addCorner(knob, UDim.new(1, 0))

            local sliding = false
            local function applyThick(x)
                local ap = track.AbsolutePosition
                local asz = track.AbsoluteSize
                if asz.X <= 0 then return end
                local pct = math.clamp((x - ap.X) / asz.X, 0, 1)
                local val = math.clamp(math.floor(1 + pct * 4 + 0.5), 1, 5)
                st.thickness = val
                valLbl.Text = tostring(val)
                fill.Size = UDim2.new(pct, 0, 1, 0)
                knob.Position = UDim2.new(pct, -5, 0.5, -5)
            end
            track.InputBegan:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    sliding = true
                    applyThick(input.Position.X)
                end
            end)
            UserInputService.InputEnded:Connect(function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    sliding = false
                end
            end)
            UserInputService.InputChanged:Connect(function(input)
                if not sliding then return end
                if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                    applyThick(input.Position.X)
                end
            end)
        end

        local row = {
            key = key,
            header = header,
            panel = panel,
            panelH = panelH,
            open = false,
            gear = gear,
            searchEntry = searchEntry,
        }
        table.insert(rows, row)

        gear.MouseButton1Click:Connect(function()
            local willOpen = not row.open
            for _, r in ipairs(rows) do
                if r ~= row then
                    r.open = false
                    if r.gear then
                        r.gear.Text = "···"
                        r.gear.BackgroundColor3 = Color3.fromRGB(30, 30, 34)
                    end
                end
            end
            row.open = willOpen
            gear.Text = willOpen and "v" or "..."
            gear.BackgroundColor3 = willOpen and Color3.fromRGB(55, 55, 62) or Color3.fromRGB(30, 30, 34)
            reflowEspRows()
        end)

        return row
    end

    createEspRow("Names ESP", "Names", { color = Color3.fromRGB(255, 255, 255), defaultThickness = 1 })
    createEspRow("Box ESP", "Boxes", { color = Color3.fromRGB(255, 255, 255), defaultThickness = 1 })
    createEspRow("Health ESP", "Health", { color = Color3.fromRGB(60, 255, 80), defaultThickness = 2 })
    createEspRow("Distance ESP", "Distance", { color = Color3.fromRGB(200, 200, 200), defaultThickness = 1 })
    createEspRow("Tracers ESP", "Tracers", { color = Color3.fromRGB(255, 255, 255), defaultThickness = 1 })
    createEspRow("Chams ESP", "Chams", { color = Color3.fromRGB(120, 180, 255), thickness = false })
    createEspRow("Outline ESP", "Outline", { color = Color3.fromRGB(255, 255, 255), defaultThickness = 2 })

    teamFrame = Instance.new("Frame")
    teamFrame.Size = UDim2.new(0, 232, 0, 26)
    teamFrame.Position = UDim2.new(0, 8, 0, 10 + 7 * 30 + 4)
    teamFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
    teamFrame.BorderSizePixel = 0
    teamFrame.Visible = true
    teamFrame.Parent = CatVisuals
    addCorner(teamFrame, UDim.new(0, 6))
    do
        local hs = Instance.new("UIStroke")
        hs.Color = Color3.fromRGB(38, 38, 42)
        hs.Thickness = 1
        hs.Transparency = 0.4
        hs.Parent = teamFrame
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, -40, 1, 0)
        lbl.Position = UDim2.new(0, 10, 0, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = "ESP Team Check"
        lbl.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        lbl.Font = Enum.Font.Gotham
        lbl.TextSize = 11
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = teamFrame
        local check = Instance.new("TextButton")
        check.Size = UDim2.new(0, 16, 0, 16)
        check.Position = UDim2.new(1, -26, 0.5, -8)
        check.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
        check.BorderSizePixel = 0
        check.Text = ""
        check.AutoButtonColor = false
        check.Parent = teamFrame
        addCorner(check, UDim.new(0, 4))
        local ckStroke = Instance.new("UIStroke")
        ckStroke.Color = Color3.fromRGB(55, 55, 55)
        ckStroke.Thickness = 1
        ckStroke.Parent = check
        local on = false
        local function setOn(v)
            on = v and true or false
            S.espState.TeamCheck = on
            check.BackgroundColor3 = on and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(16, 16, 16)
            ckStroke.Color = on and Color3.fromRGB(235, 235, 235) or Color3.fromRGB(55, 55, 55)
        end
        check.MouseButton1Click:Connect(function() setOn(not on) end)
        toggleRegistry["ESP Team Check"] = {
            set = function(v) setOn(v) end,
            get = function() return on end,
            button = check,
            frame = teamFrame,
            name = "ESP Team Check",
        }
    end

    reflowEspRows()

    local ry = 10
    createToggle(CatVisuals, "Fullbright", 250, ry, function(s)
        S.fullbrightActive = s and true or false
        if s then
            S._fbAmbient = Lighting.Ambient
            S._fbBrightness = Lighting.Brightness
            S._fbClock = Lighting.ClockTime
            S._fbFog = Lighting.FogEnd
            Lighting.Ambient = Color3.fromRGB(180, 180, 180)
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 100000
        else
            if S._fbAmbient then Lighting.Ambient = S._fbAmbient end
            if S._fbBrightness then Lighting.Brightness = S._fbBrightness end
            if S._fbClock then Lighting.ClockTime = S._fbClock end
            if S._fbFog then Lighting.FogEnd = S._fbFog end
        end
    end)
    ry = ry + 28

    S.rainbowAvatar = false
    S.galaxyAvatar = false
    createToggle(CatVisuals, "Rainbow Avatar", 250, ry, function(s)
        S.rainbowAvatar = s and true or false
        if s then S.galaxyAvatar = false end
        if not s and not S.galaxyAvatar then
            if S._avatarColorBackup then
                for part, col in pairs(S._avatarColorBackup) do
                    if part and part.Parent then
                        pcall(function()
                            part.Color = col
                            if S._avatarMaterialBackup and S._avatarMaterialBackup[part] then
                                part.Material = S._avatarMaterialBackup[part]
                            end
                        end)
                    end
                end
            end
            S._avatarColorBackup = nil
            S._avatarMaterialBackup = nil
        end
    end)
    ry = ry + 28

    createToggle(CatVisuals, "Galaxy Avatar", 250, ry, function(s)
        S.galaxyAvatar = s and true or false
        if s then S.rainbowAvatar = false end
        if not s and not S.rainbowAvatar then
            if S._avatarColorBackup then
                for part, col in pairs(S._avatarColorBackup) do
                    if part and part.Parent then
                        pcall(function()
                            part.Color = col
                            if S._avatarMaterialBackup and S._avatarMaterialBackup[part] then
                                part.Material = S._avatarMaterialBackup[part]
                            end
                        end)
                    end
                end
            end
            S._avatarColorBackup = nil
            S._avatarMaterialBackup = nil
        end
    end)
    ry = ry + 28

    S.rainbowTrail = false
    S.galaxyTrail = false
    createToggle(CatVisuals, "Rainbow Trail", 250, ry, function(s)
        S.rainbowTrail = s and true or false
        if s then S.galaxyTrail = false end
        updatePlayerTrail()
    end)
    ry = ry + 28

    createToggle(CatVisuals, "Galaxy Trail", 250, ry, function(s)
        S.galaxyTrail = s and true or false
        if s then S.rainbowTrail = false end
        updatePlayerTrail()
    end)
end


createButton(CatPlayer, "Goto", 8, 70, function()
    if S.selectedTargetPlayer then
        local target = Players:FindFirstChild(S.selectedTargetPlayer)
        if target and target.Character and target.Character:FindFirstChild("HumanoidRootPart") then
            local char = LocalPlayer.Character
            local root = asPart(char and char:FindFirstChild("HumanoidRootPart"))
            local tRoot = asPart(target.Character:FindFirstChild("HumanoidRootPart"))
            if root and tRoot then
                root.CFrame = tRoot.CFrame + Vector3.new(0, 3, 0)
            end
        end
    else
        warn("V0ID: Select a player first")
    end
end, 110, 24)

createButton(CatPlayer, "Tween Goto", 126, 70, function()
    if S.selectedTargetPlayer then
        local target = Players:FindFirstChild(S.selectedTargetPlayer)
        if target and target.Character and target.Character:FindFirstChild("HumanoidRootPart") then
            local char = LocalPlayer.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local tRoot = asPart(target.Character:FindFirstChild("HumanoidRootPart"))
                local rPart = asPart(root)
                if not tRoot or not rPart then return end
                local targetPos = tRoot.CFrame + Vector3.new(0, 3, 0)
                local distance = (rPart.Position - targetPos.Position).Magnitude
                local duration = math.clamp(distance / 150, 0.5, 3)
                local tween = TweenService:Create(rPart, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetPos})
                tween:Play()
            end
        end
    else
        warn("V0ID: Select a player first")
    end
end, 110, 24)

local function getClosestPlayerRoot()
    local char = LocalPlayer.Character
    local myRoot = asPart(char and char:FindFirstChild("HumanoidRootPart"))
    if not myRoot then return nil, nil end
    local bestRoot, bestDist = nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local hum = plr.Character:FindFirstChildOfClass("Humanoid")
            local pRoot = asPart(plr.Character:FindFirstChild("HumanoidRootPart"))
            if pRoot and hum and hum.Health > 0 then
                local d = (pRoot.Position - myRoot.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestRoot = pRoot
                end
            end
        end
    end
    return myRoot, bestRoot
end

createButton(CatPlayer, "TP Closest", 8, 260, function()
    local myRoot, tRoot = getClosestPlayerRoot()
    if myRoot and tRoot then
        myRoot.CFrame = tRoot.CFrame + Vector3.new(0, 3, 0)
    else
        warn("V0ID: No nearby player found")
    end
end, 110, 24)

createButton(CatPlayer, "Tween Closest", 126, 260, function()
    local myRoot, tRoot = getClosestPlayerRoot()
    if myRoot and tRoot then
        local targetPos = tRoot.CFrame + Vector3.new(0, 3, 0)
        local distance = (myRoot.Position - targetPos.Position).Magnitude
        local duration = math.clamp(distance / 150, 0.5, 3)
        TweenService:Create(myRoot, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetPos}):Play()
    else
        warn("V0ID: No nearby player found")
    end
end, 110, 24)

local function giveClickTpTool(toolName, tween)
    local mouse = LocalPlayer:GetMouse()
    local function findExisting()
        local bp = LocalPlayer:FindFirstChild("Backpack")
        local ch = LocalPlayer.Character
        return (bp and bp:FindFirstChild(toolName)) or (ch and ch:FindFirstChild(toolName))
    end
    local old = findExisting()
    if old then
        pcall(function() old:Destroy() end)
    end
    local tool = Instance.new("Tool")
    tool.RequiresHandle = false
    tool.CanBeDropped = false
    tool.Name = toolName
    tool.ToolTip = tween and "Tween Teleport" or "Click to Teleport"
    tool.Activated:Connect(function()
        local ok, hit = pcall(function() return mouse.Hit end)
        if not ok or not hit then return end
        local char = LocalPlayer.Character
        local root = asPart(char and char:FindFirstChild("HumanoidRootPart"))
        if not root then return end
        local targetPos = CFrame.new(hit.Position + Vector3.new(0, 5, 0))
        if tween then
            local distance = (root.Position - targetPos.Position).Magnitude
            local duration = math.clamp(distance / 100, 0.5, 3)
            TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetPos}):Play()
        else
            root.CFrame = targetPos
        end
    end)
    tool.Parent = LocalPlayer:FindFirstChild("Backpack") or LocalPlayer.Backpack
end

createButton(CatPlayer, "Click TP", 8, 100, function()
    giveClickTpTool("ClickTPTool", false)
end, 110, 24)

createButton(CatPlayer, "Tween Click TP", 126, 100, function()
    giveClickTpTool("TweenTool", true)
end, 110, 24)

local savePosBtn1, loadPosBtn1, savePosBtn2, loadPosBtn2
savePosBtn1 = createButton(CatPlayer, "Save Position", 8, 130, function()
    local ok = savePlayerPosition(1)
    if savePosBtn1 then
        savePosBtn1.Text = ok and "Saved!" or "Fail"
        task.delay(0.7, function()
            if savePosBtn1 then savePosBtn1.Text = "Save Position" end
        end)
    end
end, 110, 20)

loadPosBtn1 = createButton(CatPlayer, "Load Position", 126, 130, function()
    local ok = loadPlayerPosition(1)
    if loadPosBtn1 then
        loadPosBtn1.Text = ok and "Loaded!" or "Empty"
        task.delay(0.7, function()
            if loadPosBtn1 then loadPosBtn1.Text = "Load Position" end
        end)
    end
end, 110, 20)

savePosBtn2 = createButton(CatPlayer, "Save Position 2", 8, 160, function()
    local ok = savePlayerPosition(2)
    if savePosBtn2 then
        savePosBtn2.Text = ok and "Saved!" or "Fail"
        task.delay(0.7, function()
            if savePosBtn2 then savePosBtn2.Text = "Save Position 2" end
        end)
    end
end, 110, 20)

loadPosBtn2 = createButton(CatPlayer, "Load Position 2", 126, 160, function()
    local ok = loadPlayerPosition(2)
    if loadPosBtn2 then
        loadPosBtn2.Text = ok and "Loaded!" or "Empty"
        task.delay(0.7, function()
            if loadPosBtn2 then loadPosBtn2.Text = "Load Position 2" end
        end)
    end
end, 110, 20)

-- HipHeight (supports negative; re-applied each frame while enabled)
S.hipHeightEnabled = false
S.hipHeightVal = 2
createSlider(CatPlayer, "HipHeight Slider", 8, 190, -5, 50, 2, function(v)
    S.hipHeightVal = math.clamp(v, -5, 50)
    if S.hipHeightEnabled then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then pcall(function() hum.HipHeight = v end) end
    end
end)

createToggle(CatPlayer, "HipHeight", 8, 230, function(s)
    S.hipHeightEnabled = s and true or false
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if s then
        if S._defaultHipHeight == nil then
            -- Capture real default (R15 ~2, R6 ~0) — never invent 0 for R15
            local d = hum.HipHeight
            if d ~= d or d < -50 then d = 2 end
            S._defaultHipHeight = d
        end
        pcall(function() hum.HipHeight = S.hipHeightVal or S._defaultHipHeight or 2 end)
    else
        local restore = S._defaultHipHeight
        if restore == nil then
            restore = (hum.RigType == Enum.HumanoidRigType.R6) and 0 or 2
        end
        pcall(function() hum.HipHeight = restore end)
        S._defaultHipHeight = nil
    end
end)



-- Select Player dropdown (moved from MISC to Player)
local dropBtn = Instance.new("TextButton")
dropBtn.Size = UDim2.new(0, 180, 0, 20)
dropBtn.Position = UDim2.new(0, 250, 0, 14)
dropBtn.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
dropBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
dropBtn.BorderSizePixel = 0
dropBtn.Text = "Select Player"
dropBtn.Font = Enum.Font.Gotham
dropBtn.TextSize = 10
dropBtn.TextTruncate = Enum.TextTruncate.AtEnd
dropBtn.AutoButtonColor = false
dropBtn.ZIndex = 5
dropBtn.Parent = CatPlayer
addCorner(dropBtn, UDim.new(0, 8))
local dropStroke = Instance.new("UIStroke")
dropStroke.Color = Color3.fromRGB(42, 42, 42)
dropStroke.Thickness = 1
dropStroke.Transparency = 0.25
dropStroke.Parent = dropBtn
registerTheme(dropBtn, "BackgroundColor3", "Shade3")
registerTheme(dropBtn, "TextColor3", "Text1")

local listFrame = Instance.new("ScrollingFrame")
listFrame.Size = UDim2.new(0, 180, 0, 96)
listFrame.Position = UDim2.new(0, 250, 0, 48)
listFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 3
listFrame.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 100)
listFrame.Visible = false
listFrame.ZIndex = 20
listFrame.ClipsDescendants = true
listFrame.Parent = CatPlayer
addCorner(listFrame, UDim.new(0, 8))

local playerListStroke = Instance.new("UIStroke")
playerListStroke.Color = Color3.fromRGB(55, 55, 62)
playerListStroke.Thickness = 1
playerListStroke.Transparency = 0.25
playerListStroke.Parent = listFrame

local isOpen = false

dropBtn.MouseEnter:Connect(function()
    if not isOpen then
        dropBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
    end
end)
dropBtn.MouseLeave:Connect(function()
    if not isOpen then
        dropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end
end)

local function refreshPlayerDropdown()
    local children = listFrame:GetChildren()
    for i = 1, #children do
        local child = children[i]
        if child:IsA("TextButton") or child:IsA("UIListLayout") or child:IsA("UIPadding") or child:IsA("TextLabel") then
            child:Destroy()
        end
    end

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingBottom = UDim.new(0, 6)
    padding.PaddingLeft = UDim.new(0, 6)
    padding.PaddingRight = UDim.new(0, 6)
    padding.Parent = listFrame

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = listFrame

    local list = {}
    local playersList = Players:GetPlayers()
    for i = 1, #playersList do
        local p = playersList[i]
        if p ~= LocalPlayer then table.insert(list, p.Name) end
    end
    table.sort(list)

    if #list == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size = UDim2.new(1, -4, 0, 28)
        empty.BackgroundTransparency = 1
        empty.Text = "No players found"
        empty.TextColor3 = Color3.fromRGB(140, 140, 145)
        empty.Font = Enum.Font.Gotham
        empty.TextSize = 12
        empty.ZIndex = 16
        empty.Parent = listFrame
        listFrame.CanvasSize = UDim2.new(0, 0, 0, 40)
        return
    end

    for i = 1, #list do
        local item = list[i]
        local itemBtn = Instance.new("TextButton")
        itemBtn.Size = UDim2.new(1, -4, 0, 28)
        itemBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        itemBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        itemBtn.BorderSizePixel = 0
        itemBtn.Text = "  " .. item
        itemBtn.Font = Enum.Font.GothamBold
        itemBtn.TextSize = 13
        itemBtn.TextXAlignment = Enum.TextXAlignment.Left
        itemBtn.TextTruncate = Enum.TextTruncate.AtEnd
        itemBtn.ZIndex = 16
        itemBtn.AutoButtonColor = false
        itemBtn.Parent = listFrame
        addCorner(itemBtn, UDim.new(0, 8))

        if S.selectedTargetPlayer == item then
            itemBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
        end

        itemBtn.MouseEnter:Connect(function()
            itemBtn.BackgroundColor3 = Color3.fromRGB(65, 65, 72)
        end)
        itemBtn.MouseLeave:Connect(function()
            if S.selectedTargetPlayer == item then
                itemBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
            else
                itemBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            end
        end)

        itemBtn.MouseButton1Click:Connect(function()
            dropBtn.Text = item
            S.selectedTargetPlayer = item
            isOpen = false
            listFrame.Visible = false
            dropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        end)
    end

    listFrame.CanvasSize = UDim2.new(0, 0, 0, #list * 32 + 12)
end

dropBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    listFrame.Visible = isOpen
    if isOpen then
        dropBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
        refreshPlayerDropdown()
    else
        dropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end
end)

table.insert(searchRegistry, {
    name = "Select Player",
    object = dropBtn,
    category = CatPlayer,
    origPos = dropBtn.Position,
})

task.spawn(function()
    while true do
        task.wait(15)
        if S.selectedTargetPlayer then
            if not Players:FindFirstChild(S.selectedTargetPlayer) then
                S.selectedTargetPlayer = nil
                dropBtn.Text = "Select Player"
            end
        end
        if isOpen then
            refreshPlayerDropdown()
        end
    end
end)

-- Movement category (same features as original Player movement controls)

-- Fly GUI V3-style helpers (scoped to free main registers)
local flyEnable, flyDisable
do
    -- Exact Fly GUI V3 method
    local FLY_STATES = {
        Enum.HumanoidStateType.Climbing,
        Enum.HumanoidStateType.FallingDown,
        Enum.HumanoidStateType.Flying,
        Enum.HumanoidStateType.Freefall,
        Enum.HumanoidStateType.GettingUp,
        Enum.HumanoidStateType.Jumping,
        Enum.HumanoidStateType.Landed,
        Enum.HumanoidStateType.Physics,
        Enum.HumanoidStateType.PlatformStanding,
        Enum.HumanoidStateType.Ragdoll,
        Enum.HumanoidStateType.Running,
        Enum.HumanoidStateType.RunningNoPhysics,
        Enum.HumanoidStateType.Seated,
        Enum.HumanoidStateType.StrafingNoPhysics,
        Enum.HumanoidStateType.Swimming,
    }

    local function flySetStates(hum, enabled)
        if not hum then return end
        for _, st in ipairs(FLY_STATES) do
            pcall(function() hum:SetStateEnabled(st, enabled) end)
        end
    end

    local function flyDestroyMovers()
        if S.flyBv then pcall(function() S.flyBv:Destroy() end); S.flyBv = nil end
        if S.flyBg then pcall(function() S.flyBg:Destroy() end); S.flyBg = nil end
    end

    local function flyGetPart(char)
        if not char then return nil end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum.RigType == Enum.HumanoidRigType.R6 then
            return char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
        end
        return char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")
    end

    local function flyStackCount()
        local n = math.floor((tonumber(S.flySpeed) or 100) / 100)
        if n < 1 then n = 1 end
        if n > 12 then n = 12 end
        return n
    end

    local function flyStartTranslateLoops()
        S.flyTpWalking = false
        task.defer(function()
            task.wait()
            if not S.flyActive then return end
            S.flyTpWalking = true
            local stacks = flyStackCount()
            for _ = 1, stacks do
                task.spawn(function()
                    local hb = RunService.Heartbeat
                    while S.flyTpWalking and S.flyActive and hb:Wait() do
                        local chr = LocalPlayer.Character
                        local h = chr and chr:FindFirstChildWhichIsA("Humanoid")
                        if not chr or not h or not h.Parent then break end
                        if h.MoveDirection.Magnitude > 0 then
                            pcall(function() chr:TranslateBy(h.MoveDirection) end)
                        end
                    end
                end)
            end
        end)
    end

    flyEnable = function()
        local char = LocalPlayer.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local part = flyGetPart(char)
        if not hum or not part then return end

        flyDestroyMovers()

        pcall(function()
            local anim = asScript(char:FindFirstChild("Animate"))
            if anim then anim.Disabled = true end
            local animator = hum:FindFirstChildOfClass("Animator")
            if animator then
                for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                    pcall(function() t:AdjustSpeed(0) end)
                end
            end
        end)

        flySetStates(hum, false)
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Swimming)
            hum.PlatformStand = true
        end)

        local bg = Instance.new("BodyGyro")
        bg.Name = "V0ID_FlyGyro"
        bg.P = 9e4
        bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        bg.CFrame = part.CFrame
        bg.Parent = part
        S.flyBg = bg

        local bv = Instance.new("BodyVelocity")
        bv.Name = "V0ID_FlyVelocity"
        bv.Velocity = Vector3.new(0, 0.1, 0)
        bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        bv.Parent = part
        S.flyBv = bv

        S.flyCtrl = { f = 0, b = 0, l = 0, r = 0 }
        S.flyLastCtrl = { f = 0, b = 0, l = 0, r = 0 }
        S.flyBuildSpeed = 0
        S.flyPart = part

        flyStartTranslateLoops()
    end

    flyDisable = function()
        S.flyActive = false
        S.flyTpWalking = false
        flyDestroyMovers()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            flySetStates(hum, true)
            pcall(function()
                hum.PlatformStand = false
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
                hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics)
            end)
        end
        pcall(function()
            if char then
                local anim = asScript(char:FindFirstChild("Animate"))
                if anim then anim.Disabled = false end
            end
        end)
        S.flyCtrl = { f = 0, b = 0, l = 0, r = 0 }
        S.flyLastCtrl = { f = 0, b = 0, l = 0, r = 0 }
        S.flyBuildSpeed = 0
        S.flyPart = nil
        pcall(function()
            if type(updateFlyPanelVisuals) == "function" then updateFlyPanelVisuals() end
        end)
    end

    UserInputService.InputBegan:Connect(function(input, gp)
        if not S.flyActive or not S.flyCtrl then return end
        if UserInputService:GetFocusedTextBox() then return end
        local k = input.KeyCode
        if k == Enum.KeyCode.W then S.flyCtrl.f = 1
        elseif k == Enum.KeyCode.S then S.flyCtrl.b = -1
        elseif k == Enum.KeyCode.A then S.flyCtrl.l = -1
        elseif k == Enum.KeyCode.D then S.flyCtrl.r = 1
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not S.flyCtrl then return end
        local k = input.KeyCode
        if k == Enum.KeyCode.W then S.flyCtrl.f = 0
        elseif k == Enum.KeyCode.S then S.flyCtrl.b = 0
        elseif k == Enum.KeyCode.A then S.flyCtrl.l = 0
        elseif k == Enum.KeyCode.D then S.flyCtrl.r = 0
        end
    end)
end

createToggle(CatMovement, "Fly", 8, 14, function(s) 
    if s then
        S.flyActive = true
        flyEnable()
    else
        S.flyActive = false
        flyDisable()
    end
    if type(updateFlyPanelVisuals) == "function" then
        pcall(updateFlyPanelVisuals)
    end
end)

createToggle(CatMovement, "VFly", 8, 44, function(s)
    S.vehicleFlyActive = s
    if not s then
        if S.vFlyBv then pcall(function() S.vFlyBv:Destroy() end); S.vFlyBv = nil end
        if S.vFlyBg then pcall(function() S.vFlyBg:Destroy() end); S.vFlyBg = nil end
    end
end)

createToggle(CatMovement, "Infinite Jump", 8, 74, function(s) S.infJumpActive = s end)
local speedToggle = createToggle(CatMovement, "Speed", 8, 104, function(s) 
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if s then
        if not S.speedEnabled and hum then
            S.defaultGameSpeed = hum.WalkSpeed
        end
        S.speedEnabled = true
        if hum then hum.WalkSpeed = S.speedVal end
    else
        S.speedEnabled = false
        if hum then hum.WalkSpeed = S.defaultGameSpeed or 16 end
    end
end)
S._speedToggle = speedToggle
createToggle(CatMovement, "Jump Power", 8, 134, function(s) 
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if s then
        if not S.jumpEnabled and hum then
            S.defaultJumpPower = hum.JumpPower > 0 and hum.JumpPower or 50
        end
        S.jumpEnabled = true
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = S.jumpVal
        end
    else
        S.jumpEnabled = false
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = S.defaultJumpPower or 50
        end
    end
end)

createSlider(CatMovement, "Fly Speed", 250, 14, 10, 300, 100, function(v) S.flySpeed = v end)
createSlider(CatMovement, "VFly Speed", 250, 60, 10, 300, 80, function(v) S.vehicleFlySpeed = v end)
createSlider(CatMovement, "WalkSpeed", 250, 106, 16, 500, S.speedVal, function(v) 
    S.speedVal = v 
    if S.speedEnabled then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then hum.WalkSpeed = S.speedVal end
    end
end, 10000, true)
createSlider(CatMovement, "JumpPower", 250, 152, 50, 400, 50, function(v) 
    S.jumpVal = v 
    if S.jumpEnabled then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = S.jumpVal
        end
    end
end)


-- ===================== AIMBOT =====================
aimbot = {
    enabled = false,
    targetPart = "Head", -- Head, Torso, Nearest, Random
    fov = 120,
    smoothness = 1, -- 1-2 = ScriptBlox hard lock, 3+ = smooth
    prediction = 0,
    teamCheck = false,
    visCheck = false,
    maxDistance = 800,
    priority = "Crosshair", -- Nearest, LowestHP, Crosshair
    aimKey = nil, -- nil = Always On
    aimKeyMode = "Hold", -- "Hold" or "Toggle"
    showFov = false,
    fovSize = 120,
    fovThickness = 2,
    fovColor = Color3.fromRGB(255, 255, 255),
    ignoreFriends = true,
    ignoreDead = true,
}

aimbot.currentTarget = nil
aimbot.currentPart = nil
aimbot.keyHeld = false
aimbot.keyToggled = false
S.aimbot = aimbot
aimbot.randomPartName = nil
aimbot.fovCircle = nil
pcall(function()
    if Drawing then
        aimbot.fovCircle = Drawing.new("Circle")
        aimbot.fovCircle.Thickness = aimbot.fovThickness or 1
        aimbot.fovCircle.NumSides = 64
        aimbot.fovCircle.Radius = aimbot.fovSize or aimbot.fov or 100
        aimbot.fovCircle.Filled = false
        aimbot.fovCircle.Visible = false
        aimbot.fovCircle.Color = aimbot.fovColor or Color3.fromRGB(255, 255, 0)
        aimbot.fovCircle.Transparency = 0.6
        aimbot.fovCircle.ZIndex = 2
    end
end)
-- Mobile FOV circle fallback (Drawing often missing on mobile)
aimbot.fovUiCircle = nil
pcall(function()
    if aimbot.fovCircle then return end
    local f = Instance.new("Frame")
    f.Name = "V0ID_FOVCircle"
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.Position = UDim2.new(0.5, 0, 0.5, 0)
    local r = aimbot.fovSize or aimbot.fov or 100
    f.Size = UDim2.new(0, r * 2, 0, r * 2)
    f.BackgroundTransparency = 1
    f.Visible = false
    f.ZIndex = 50
    f.Parent = ScreenGui
    local stroke = Instance.new("UIStroke")
    stroke.Name = "Stroke"
    stroke.Thickness = aimbot.fovThickness or 2
    stroke.Color = aimbot.fovColor or Color3.fromRGB(255, 255, 0)
    stroke.Transparency = 0.35
    stroke.Parent = f
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = f
    aimbot.fovUiCircle = f
end)


-- Aim category UI
do
    createToggle(CatAim, "Enable Aimbot", 8, 14, function(s)
        aimbot.enabled = s and true or false
        S.aimbot = aimbot
        if not aimbot.enabled then
            aimbot.currentTarget = nil
            aimbot.currentPart = nil
            aimbot.keyHeld = false
            aimbot.keyToggled = false
            if aimbot.fovCircle and not aimbot.showFov then
                pcall(function() aimbot.fovCircle.Visible = false end)
            end
        end
        pcall(updateAimIconColor)
    end)

    -- Target Part dropdown
    local targetParts = { "Head", "Torso", "Nearest", "Random" }
    local targetIdx = 1
    for i, n in ipairs(targetParts) do
        if aimbot.targetPart == n then targetIdx = i break end
    end
    local targetPartBtn = Instance.new("TextButton")
    targetPartBtn.Size = UDim2.new(0, 190, 0, 20)
    targetPartBtn.Position = UDim2.new(0, 8, 0, 42)
    targetPartBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    targetPartBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    targetPartBtn.BorderSizePixel = 0
    targetPartBtn.Text = "Target Part: " .. (aimbot.targetPart or "Head")
    targetPartBtn.Font = Enum.Font.Gotham
    targetPartBtn.TextSize = 12
    targetPartBtn.Parent = CatAim
    addCorner(targetPartBtn, UDim.new(0, 6))
    registerTheme(targetPartBtn, "BackgroundColor3", "Shade3")
    registerTheme(targetPartBtn, "TextColor3", "Text1")
    targetPartBtn.MouseButton1Click:Connect(function()
        targetIdx = targetIdx % #targetParts + 1
        aimbot.targetPart = targetParts[targetIdx]
        targetPartBtn.Text = "Target Part: " .. aimbot.targetPart
        aimbot.randomPartName = nil
    end)

    createSlider(CatAim, "FOV", 8, 68, 10, 500, aimbot.fov or 120, function(v)
        aimbot.fov = v
        aimbot.fovSize = v
        if aimbot.fovCircle then
            pcall(function()
                aimbot.fovCircle.Radius = v
                aimbot.fovCircle.Visible = aimbot.showFov and true or false
            end)
        end
    end)

    createSlider(CatAim, "Smoothness", 8, 100, 1, 25, aimbot.smoothness or 1, function(v)
        aimbot.smoothness = v
    end)

    createSlider(CatAim, "Prediction", 8, 132, 0, 40, math.floor((aimbot.prediction or 0.15) * 100), function(v)
        aimbot.prediction = v / 100
    end)

    local teamTog = createToggle(CatAim, "Team Check", 8, 164, function(s)
        aimbot.teamCheck = s and true or false
        if S.aimbot then S.aimbot.teamCheck = aimbot.teamCheck end
    end)
    if teamTog and teamTog.set then teamTog.set(aimbot.teamCheck and true or false, false) end

    local visTog = createToggle(CatAim, "Visibility Check", 8, 192, function(s)
        aimbot.visCheck = s and true or false
    end)
    if visTog and visTog.set then visTog.set(aimbot.visCheck and true or false, false) end

    createSlider(CatAim, "Distance Limit", 8, 220, 50, 2000, aimbot.maxDistance or 800, function(v)
        aimbot.maxDistance = tonumber(v) or 800
        if S.aimbot then S.aimbot.maxDistance = aimbot.maxDistance end
    end)

    local priorities = { "Nearest", "LowestHP", "Crosshair" }
    local priIdx = 1
    for i, n in ipairs(priorities) do
        if aimbot.priority == n then priIdx = i break end
    end
    local priorityBtn = Instance.new("TextButton")
    priorityBtn.Size = UDim2.new(0, 190, 0, 20)
    priorityBtn.Position = UDim2.new(0, 8, 0, 254)
    priorityBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    priorityBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    priorityBtn.BorderSizePixel = 0
    priorityBtn.Text = "Priority: " .. (aimbot.priority or "Crosshair")
    priorityBtn.Font = Enum.Font.Gotham
    priorityBtn.TextSize = 12
    priorityBtn.Parent = CatAim
    addCorner(priorityBtn, UDim.new(0, 6))
    registerTheme(priorityBtn, "BackgroundColor3", "Shade3")
    registerTheme(priorityBtn, "TextColor3", "Text1")
    priorityBtn.MouseButton1Click:Connect(function()
        priIdx = priIdx % #priorities + 1
        aimbot.priority = priorities[priIdx]
        priorityBtn.Text = "Priority: " .. aimbot.priority
    end)

    -- Aim Key real openable drop-down menu
    local aimKeyOptions = {
        { label = "Always On", key = nil },
        { label = "RMB", key = Enum.UserInputType.MouseButton2 },
        { label = "LMB", key = Enum.UserInputType.MouseButton1 },
        { label = "MMB", key = Enum.UserInputType.MouseButton3 },
        { label = "Q", key = Enum.KeyCode.Q },
        { label = "E", key = Enum.KeyCode.E },
        { label = "F", key = Enum.KeyCode.F },
        { label = "C", key = Enum.KeyCode.C },
        { label = "V", key = Enum.KeyCode.V },
        { label = "LeftShift", key = Enum.KeyCode.LeftShift },
        { label = "LeftAlt", key = Enum.KeyCode.LeftAlt },
        { label = "LeftControl", key = Enum.KeyCode.LeftControl },
    }
    local aimKeyIdx = 1
    for i, opt in ipairs(aimKeyOptions) do
        if aimbot.aimKey == opt.key then aimKeyIdx = i break end
    end
    local aimKeyDropOpen = false
    local aimKeyBtn = Instance.new("TextButton")
    aimKeyBtn.Size = UDim2.new(0, 190, 0, 22)
    aimKeyBtn.Position = UDim2.new(0, 8, 0, 286)
    aimKeyBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    aimKeyBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    aimKeyBtn.BorderSizePixel = 0
    aimKeyBtn.Text = "  Aim Key: " .. aimKeyOptions[aimKeyIdx].label
    aimKeyBtn.TextXAlignment = Enum.TextXAlignment.Left
    aimKeyBtn.Font = Enum.Font.GothamMedium
    aimKeyBtn.TextSize = 11
    aimKeyBtn.AutoButtonColor = false
    aimKeyBtn.ZIndex = 10
    aimKeyBtn.Parent = CatAim
    addCorner(aimKeyBtn, UDim.new(0, 6))
    local akBtnStroke = Instance.new("UIStroke")
    akBtnStroke.Color = Color3.fromRGB(58, 60, 72)
    akBtnStroke.Thickness = 1
    akBtnStroke.Transparency = 0.25
    akBtnStroke.Parent = aimKeyBtn
    registerTheme(aimKeyBtn, "BackgroundColor3", "Shade3")
    registerTheme(aimKeyBtn, "TextColor3", "Text1")

    local akArrow = Instance.new("TextLabel")
    akArrow.Size = UDim2.new(0, 18, 1, 0)
    akArrow.Position = UDim2.new(1, -20, 0, 0)
    akArrow.BackgroundTransparency = 1
    akArrow.Text = "v"
    akArrow.TextColor3 = Color3.fromRGB(170, 175, 190)
    akArrow.Font = Enum.Font.GothamBold
    akArrow.TextSize = 10
    akArrow.ZIndex = 11
    akArrow.Parent = aimKeyBtn

    local aimKeyDropFrame = Instance.new("ScrollingFrame")
    aimKeyDropFrame.Size = UDim2.new(0, 190, 0, 116)
    aimKeyDropFrame.Position = UDim2.new(0, 8, 0, 311)
    aimKeyDropFrame.BackgroundColor3 = Color3.fromRGB(20, 21, 27)
    aimKeyDropFrame.BorderSizePixel = 0
    aimKeyDropFrame.ScrollBarThickness = 3
    aimKeyDropFrame.ScrollBarImageColor3 = Color3.fromRGB(110, 115, 135)
    aimKeyDropFrame.Visible = false
    aimKeyDropFrame.ZIndex = 100
    aimKeyDropFrame.ClipsDescendants = true
    aimKeyDropFrame.Parent = CatAim
    addCorner(aimKeyDropFrame, UDim.new(0, 6))
    local akStroke = Instance.new("UIStroke")
    akStroke.Color = Color3.fromRGB(72, 76, 94)
    akStroke.Thickness = 1
    akStroke.Transparency = 0.15
    akStroke.Parent = aimKeyDropFrame

    local akPad = Instance.new("UIPadding")
    akPad.PaddingTop = UDim.new(0, 4)
    akPad.PaddingBottom = UDim.new(0, 4)
    akPad.PaddingLeft = UDim.new(0, 4)
    akPad.PaddingRight = UDim.new(0, 4)
    akPad.Parent = aimKeyDropFrame

    local akList = Instance.new("UIListLayout")
    akList.Padding = UDim.new(0, 2)
    akList.SortOrder = Enum.SortOrder.LayoutOrder
    akList.Parent = aimKeyDropFrame

    local aimKeyRows = {}
    local function refreshAimKeyRows()
        for idx, r in ipairs(aimKeyRows) do
            if idx == aimKeyIdx then
                r.BackgroundColor3 = Color3.fromRGB(58, 64, 86)
                r.TextColor3 = Color3.fromRGB(255, 255, 255)
            else
                r.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
                r.TextColor3 = Color3.fromRGB(210, 214, 226)
            end
        end
    end

    for i, opt in ipairs(aimKeyOptions) do
        local row = Instance.new("TextButton")
        row.Size = UDim2.new(1, -4, 0, 21)
        row.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
        row.TextColor3 = Color3.fromRGB(210, 214, 226)
        row.BorderSizePixel = 0
        row.Text = "  " .. opt.label
        row.TextXAlignment = Enum.TextXAlignment.Left
        row.Font = Enum.Font.Gotham
        row.TextSize = 11
        row.AutoButtonColor = false
        row.LayoutOrder = i
        row.ZIndex = 101
        row.Parent = aimKeyDropFrame
        addCorner(row, UDim.new(0, 4))
        row.MouseEnter:Connect(function()
            if i ~= aimKeyIdx then
                row.BackgroundColor3 = Color3.fromRGB(44, 48, 62)
            end
        end)
        row.MouseLeave:Connect(function()
            if i ~= aimKeyIdx then
                row.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
            end
        end)
        row.MouseButton1Click:Connect(function()
            aimKeyIdx = i
            aimbot.aimKey = opt.key
            aimbot.keyHeld = false
            aimbot.keyToggled = false
            aimKeyBtn.Text = "  Aim Key: " .. opt.label
            akArrow.Text = "v"
            aimKeyDropOpen = false
            aimKeyDropFrame.Visible = false
            refreshAimKeyRows()
        end)
        aimKeyRows[i] = row
    end
    refreshAimKeyRows()
    aimKeyDropFrame.CanvasSize = UDim2.new(0, 0, 0, #aimKeyOptions * 23 + 8)

    aimKeyBtn.MouseEnter:Connect(function()
        if not aimKeyDropOpen then
            aimKeyBtn.BackgroundColor3 = Color3.fromRGB(46, 48, 58)
        end
    end)
    aimKeyBtn.MouseLeave:Connect(function()
        if not aimKeyDropOpen then
            aimKeyBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        end
    end)
    aimKeyBtn.MouseButton1Click:Connect(function()
        aimKeyDropOpen = not aimKeyDropOpen
        aimKeyDropFrame.Visible = aimKeyDropOpen
        akArrow.Text = aimKeyDropOpen and "^" or "v"
    end)

    -- Aim Mode button (Always On / Hold / Toggle)
    local aimModes = { "Always On", "Hold", "Toggle" }
    local aimModeIdx = 2
    for i, m in ipairs(aimModes) do
        if aimbot.aimKeyMode == m then aimModeIdx = i break end
    end
    local aimKeyModeBtn = Instance.new("TextButton")
    aimKeyModeBtn.Size = UDim2.new(0, 190, 0, 20)
    aimKeyModeBtn.Position = UDim2.new(0, 8, 0, 314)
    aimKeyModeBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    aimKeyModeBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    aimKeyModeBtn.BorderSizePixel = 0
    aimKeyModeBtn.Text = "Aim Mode: " .. aimModes[aimModeIdx]
    aimKeyModeBtn.Font = Enum.Font.Gotham
    aimKeyModeBtn.TextSize = 12
    aimKeyModeBtn.ZIndex = 10
    aimKeyModeBtn.Parent = CatAim
    addCorner(aimKeyModeBtn, UDim.new(0, 6))
    registerTheme(aimKeyModeBtn, "BackgroundColor3", "Shade3")
    registerTheme(aimKeyModeBtn, "TextColor3", "Text1")
    aimKeyModeBtn.MouseButton1Click:Connect(function()
        aimModeIdx = aimModeIdx % #aimModes + 1
        aimbot.aimKeyMode = aimModes[aimModeIdx]
        aimbot.keyHeld = false
        aimbot.keyToggled = false
        aimKeyModeBtn.Text = "Aim Mode: " .. aimbot.aimKeyMode
    end)

    createToggle(CatAim, "FOV Circle", 250, 14, function(s)
        aimbot.showFov = s and true or false
        if aimbot.fovCircle then
            pcall(function()
                aimbot.fovCircle.Visible = s and true or false
                aimbot.fovCircle.Radius = aimbot.fovSize or aimbot.fov or 120
            end)
        end
    end)

    createSlider(CatAim, "FOV Fatness", 250, 40, 1, 10, aimbot.fovThickness or 2, function(v)
        aimbot.fovThickness = v
        if aimbot.fovCircle then pcall(function() aimbot.fovCircle.Thickness = v end) end
    end)

    aimbot.fovRainbow = false
    local fovColorModes = { "White", "Red", "Green", "Blue", "Yellow", "Purple", "Rainbow" }
    local fovColorVals = {
        Color3.fromRGB(255, 255, 255),
        Color3.fromRGB(255, 60, 60),
        Color3.fromRGB(60, 255, 60),
        Color3.fromRGB(60, 120, 255),
        Color3.fromRGB(255, 200, 40),
        Color3.fromRGB(200, 60, 255),
        Color3.fromRGB(255, 255, 255),
    }
    local fovColIdx = 1
    local fovColorBtn = Instance.new("TextButton")
    fovColorBtn.Size = UDim2.new(0, 190, 0, 20)
    fovColorBtn.Position = UDim2.new(0, 250, 0, 72)
    fovColorBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    fovColorBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    fovColorBtn.BorderSizePixel = 0
    fovColorBtn.Text = "FOV Color: White"
    fovColorBtn.Font = Enum.Font.GothamBold
    fovColorBtn.TextSize = 12
    fovColorBtn.Parent = CatAim
    addCorner(fovColorBtn, UDim.new(0, 6))
    registerTheme(fovColorBtn, "BackgroundColor3", "Shade3")
    registerTheme(fovColorBtn, "TextColor3", "Text1")
    fovColorBtn.MouseButton1Click:Connect(function()
        fovColIdx = fovColIdx % #fovColorModes + 1
        local mode = fovColorModes[fovColIdx]
        aimbot.fovRainbow = (mode == "Rainbow")
        if not aimbot.fovRainbow then
            aimbot.fovColor = fovColorVals[fovColIdx]
            if aimbot.fovCircle then pcall(function() aimbot.fovCircle.Color = aimbot.fovColor end) end
            fovColorBtn.TextColor3 = aimbot.fovColor
        else
            fovColorBtn.TextColor3 = Color3.fromRGB(255, 120, 255)
        end
        fovColorBtn.Text = "FOV Color: " .. mode
    end)

    local ignFriendsTog = createToggle(CatAim, "Ignore Friends", 250, 100, function(s)
        aimbot.ignoreFriends = s and true or false
    end)
    if ignFriendsTog and ignFriendsTog.set then
        ignFriendsTog.set(aimbot.ignoreFriends and true or false, false)
    end

    local ignDeadTog = createToggle(CatAim, "Ignore Dead Players", 250, 128, function(s)
        aimbot.ignoreDead = s and true or false
    end)
    if ignDeadTog and ignDeadTog.set then
        ignDeadTog.set(aimbot.ignoreDead and true or false, false)
    end


end

aimbot.AIM_BONES = {"Head", "HumanoidRootPart", "UpperTorso", "Torso", "LowerTorso"}

local function _getPartVelocity(part)
    if not part then return Vector3.new(0, 0, 0) end
    local ok, vel = pcall(function()
        return part.AssemblyLinearVelocity
    end)
    if ok and vel then return vel end
    ok, vel = pcall(function() return part.Velocity end)
    if ok and vel then return vel end
    return Vector3.new(0, 0, 0)
end

local function getAimPart(character)
    if not character then return nil end
    local mode = aimbot.targetPart

    if mode == "Head" then
        return character:FindFirstChild("Head")
    elseif mode == "Torso" then
        return character:FindFirstChild("HumanoidRootPart")
            or character:FindFirstChild("UpperTorso")
            or character:FindFirstChild("Torso")
    elseif mode == "Nearest" then
        local camPos = Camera.CFrame.Position
        local best, bestDist = nil, math.huge
        for _, name in ipairs(aimbot.AIM_BONES) do
            local p = character:FindFirstChild(name)
            if p and p:IsA("BasePart") then
                local d = (p.Position - camPos).Magnitude
                if d < bestDist then
                    bestDist = d
                    best = p
                end
            end
        end
        return best
    elseif mode == "Random" then
        -- Sticky random bone per target until target changes
        if aimbot.randomPartName then
            local p = character:FindFirstChild(aimbot.randomPartName)
            if p and p:IsA("BasePart") then return p end
        end
        local available = {}
        for _, name in ipairs(aimbot.AIM_BONES) do
            local p = character:FindFirstChild(name)
            if p and p:IsA("BasePart") then
                table.insert(available, p)
            end
        end
        if #available == 0 then return nil end
        local pick = available[math.random(1, #available)]
        aimbot.randomPartName = pick.Name
        return pick
    end
    return character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
end

-- Friend cache (GetFriendStatus; refresh every few seconds)
S._aimFriendCache = S._aimFriendCache or {}
local function refreshAimFriend(player)
    if not player or player == LocalPlayer then return false end
    local isFriend = false
    local ok2, status = pcall(function()
        return LocalPlayer:GetFriendStatus(player)
    end)
    if ok2 and status == Enum.FriendStatus.Friend then
        isFriend = true
    end
    -- Prefer GetFriendStatus (not deprecated).
    if not isFriend then
        local ok3, status3 = pcall(function()
            return player:GetFriendStatus(LocalPlayer)
        end)
        if ok3 and status3 == Enum.FriendStatus.Friend then
            isFriend = true
        end
    end
    S._aimFriendCache[player.UserId] = { v = isFriend, t = os.clock() }
    return isFriend
end

local function isAimFriend(player)
    if not player or player == LocalPlayer then return false end
    if not aimbot.ignoreFriends then return false end
    local now = os.clock()
    local entry = S._aimFriendCache[player.UserId]
    if entry and (now - entry.t) < 10 then
        return entry.v == true
    end
    return refreshAimFriend(player)
end

-- Warm friend cache for everyone in server
task.spawn(function()
    task.wait(1)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            pcall(refreshAimFriend, plr)
            task.wait(0.15)
        end
    end
end)
Players.PlayerAdded:Connect(function(plr)
    task.delay(1, function()
        pcall(refreshAimFriend, plr)
    end)
end)

local function _isAimDeadPlayer(v, char, hum)
    if not aimbot.ignoreDead then return false end
    if not char then return true end
    hum = hum or char:FindFirstChildOfClass("Humanoid")
    if not hum or not hum.Parent then return true end
    if hum.Health <= 0 then return true end
    local ok, state = pcall(function() return hum:GetState() end)
    if ok and state == Enum.HumanoidStateType.Dead then return true end
    -- Downed / broken ragdoll common in FPS
    if hum.Health <= 1 and hum.WalkSpeed <= 0 then return true end
    return false
end

local function isVisible(part)
    if not part or not part.Parent then return false end
    local cam = Workspace.CurrentCamera or Camera
    if not cam then return true end
    local origin = cam.CFrame.Position
    local target = part.Position
    local dir = target - origin
    local mag = dir.Magnitude
    if mag < 0.15 then return true end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local filter = {}
    if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
    -- Exclude target character so the ray only fails on walls/world, not their body
    if part.Parent then
        local model = part:FindFirstAncestorOfClass("Model") or part.Parent
        table.insert(filter, model)
    end
    params.FilterDescendantsInstances = filter
    params.IgnoreWater = true

    local result = Workspace:Raycast(origin, dir.Unit * (mag - 0.5), params)
    if not result then return true end
    -- Anything hit between us and them = blocked
    return false
end

local function isAimTeammate(v)
    if not aimbot or not aimbot.teamCheck or not v then return false end
    local lp = LocalPlayer
    -- FFA / Neutral: never treat as teammates
    local n1, n2 = false, false
    pcall(function() n1 = lp.Neutral == true end)
    pcall(function() n2 = v.Neutral == true end)
    if n1 or n2 then
        return false
    end
    -- Primary: same Team instance
    local t1, t2 = nil, nil
    pcall(function() t1 = lp.Team end)
    pcall(function() t2 = v.Team end)
    if t1 ~= nil and t2 ~= nil then
        if t1 == t2 then return true end
        -- Some games clone teams; compare Name
        local ok, same = pcall(function() return t1.Name == t2.Name end)
        if ok and same then return true end
        return false
    end
    -- Fallback: TeamColor (common in older / custom games)
    local okc, sameColor = pcall(function()
        local c1, c2 = lp.TeamColor, v.TeamColor
        if c1 and c2 then
            return c1 == c2 or c1.Name == c2.Name
        end
        return false
    end)
    if okc and sameColor then
        return true
    end
    return false
end
-- keep old name as alias so any leftover calls still work
local _isAimTeammate = isAimTeammate

local function _getPingSeconds()
    local ok, ping = pcall(function()
        return LocalPlayer:GetNetworkPing()
    end)
    if ok and type(ping) == "number" then
        return math.clamp(ping, 0, 0.5)
    end
    return 0.05
end

local function _getAimTargets()
    local results = {}
    local cam = getCamera() or Camera or Workspace.CurrentCamera
    if not cam then return results end
    local camPos = cam.CFrame.Position
    local center = cam.ViewportSize / 2

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local skip = false
            if isAimTeammate(player) then
                skip = true
            end
            if not skip and aimbot.ignoreFriends and isAimFriend(player) then
                skip = true
            end

            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not skip and _isAimDeadPlayer(player, char, hum) then
                skip = true
            end

            if not skip and char and hum then
                    local part = getAimPart(char)
                    if part then
                        local dist = (part.Position - camPos).Magnitude
                        if dist <= aimbot.maxDistance and isVisible(part) then
                            local screenPos, onScreen = cam:WorldToViewportPoint(part.Position)
                            if onScreen and screenPos.Z > 0 then
                                local crossDist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                                local fovR = aimbot.fov or aimbot.fovSize or 120
                                if crossDist <= fovR then
                                    table.insert(results, {
                                        player = player,
                                        part = part,
                                        hum = hum,
                                        dist = dist,
                                        crossDist = crossDist,
                                        health = hum.Health,
                                    })
                                end
                            end
                        end
                    end
            end
        end
    end
    return results
end

local function _pickAimTarget(targets)
    if #targets == 0 then return nil end

    table.sort(targets, function(a, b)
        if aimbot.priority == "Nearest" then
            return a.dist < b.dist
        elseif aimbot.priority == "LowestHP" then
            if a.health == b.health then return a.crossDist < b.crossDist end
            return a.health < b.health
        end
        -- Closest to crosshair
        return a.crossDist < b.crossDist
    end)
    return targets[1]
end

local function _aimAt(part, dt)
    if not part or not part.Parent then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    cam.CFrame = CFrame.new(cam.CFrame.Position, part.Position)
end


-- Mobile touch: hold finger = keyHeld (also works with Always On)
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.UserInputType == Enum.UserInputType.Touch then
        aimbot.keyHeld = true
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        -- only clear when no touches left
        local ok, touches = pcall(function() return UserInputService:GetTouches() end)
        if not ok or not touches or #touches == 0 then
            aimbot.keyHeld = false
        end
    end
end)

-- Aimbot input (supports Hold and Toggle key modes)
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if not aimbot.enabled then return end
    if aimbot.aimKeyMode == "Always On" then return end
    if aimbot.aimKey == nil then return end
    if input.KeyCode == aimbot.aimKey or input.UserInputType == aimbot.aimKey then
        if aimbot.aimKeyMode == "Toggle" then
            aimbot.keyToggled = not aimbot.keyToggled
        else
            aimbot.keyHeld = true
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if aimbot.aimKey == nil then return end
    if aimbot.aimKeyMode == "Always On" or aimbot.aimKeyMode == "Toggle" then return end
    if input.KeyCode == aimbot.aimKey or input.UserInputType == aimbot.aimKey then
        aimbot.keyHeld = false
    end
end)

-- Aimbot + FOV circle loop — STRONG ScriptBlox hard lock
pcall(function()
    RunService:UnbindFromRenderStep("V0ID_Aimbot")
end)
RunService:BindToRenderStep("V0ID_Aimbot", Enum.RenderPriority.Camera.Value + 1, function(dt)
    local cam = Workspace.CurrentCamera
    if not cam then return end
    -- Mobile: skip heavy FOV circle math when aimbot fully off and circle hidden
    if (S.isMobile or UserInputService.TouchEnabled) and not aimbot.enabled and not aimbot.showFov then
        return
    end

    local fovR = tonumber(aimbot.fov) or tonumber(aimbot.fovSize) or 120
    if fovR < 1 then fovR = 120 end
    aimbot.fov = fovR
    aimbot.fovSize = fovR

    local center = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)

    if aimbot.fovCircle then
        pcall(function()
            aimbot.fovCircle.Position = center
            aimbot.fovCircle.Radius = fovR
            aimbot.fovCircle.Thickness = aimbot.fovThickness or 1
            aimbot.fovCircle.Color = aimbot.fovColor or Color3.fromRGB(255, 255, 0)
            aimbot.fovCircle.Filled = false
            aimbot.fovCircle.Visible = aimbot.showFov == true
            aimbot.fovCircle.Transparency = 0.6
        end)
    elseif aimbot.fovUiCircle then
        pcall(function()
            local f = aimbot.fovUiCircle
            f.Position = UDim2.new(0.5, 0, 0.5, 0)
            f.Size = UDim2.new(0, fovR * 2, 0, fovR * 2)
            f.Visible = aimbot.showFov == true
            local stroke = f:FindFirstChild("Stroke")
            if stroke then
                stroke.Thickness = aimbot.fovThickness or 2
                stroke.Color = aimbot.fovColor or Color3.fromRGB(255, 255, 0)
            end
        end)
    end

    if not aimbot.enabled then
        aimbot.currentTarget = nil
        aimbot.currentPart = nil
        aimbot.keyHeld = false
        aimbot.keyToggled = false
        aimbot._aimingLast = false
        return
    end
    if freecamActive then return end

    local mobile = (S and S.isMobile) or UserInputService.TouchEnabled
    -- Mobile: always aim when enabled (no keyboard hold). PC: Always On / lock / key hold
    local keyActive = (aimbot.aimKeyMode == "Toggle") and (aimbot.keyToggled == true) or (aimbot.keyHeld == true)
    local aiming = (aimbot.aimKeyMode == "Always On")
        or (aimbot.aimKey == nil)
        or keyActive
        or (mobile == true)
    if not aiming then
        -- Clean unlock: stop holding target so camera returns to player control
        aimbot.currentTarget = nil
        aimbot.currentPart = nil
        aimbot._aimingLast = false
        return
    end
    -- Rising edge: just started aiming
    if not aimbot._aimingLast then
        aimbot.currentTarget = nil
        aimbot.currentPart = nil
    end
    aimbot._aimingLast = true

    local closest = nil
    local shortest = math.huge
    local myChar = LocalPlayer.Character
    local myHead = myChar and myChar:FindFirstChild("Head")
    local myPos = (myHead and myHead.Position) or cam.CFrame.Position

    for _, v in pairs(Players:GetPlayers()) do
        if v ~= LocalPlayer and v.Character then
            local hum = v.Character:FindFirstChildOfClass("Humanoid")
            if hum and (not aimbot.ignoreDead or not _isAimDeadPlayer(v, v.Character, hum)) then
                local skip = false
                if isAimTeammate(v) then
                    skip = true
                end
                if not skip and aimbot.ignoreFriends and isAimFriend(v) then
                    skip = true
                end
                if not skip then
                    local head = asPart(v.Character:FindFirstChild("Head"))
                    if head then
                        local screenPos, onScreen = cam:WorldToViewportPoint(head.Position)
                        if onScreen and screenPos.Z > 0 then
                            local distFromCenter = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                            local dist3D = (head.Position - myPos).Magnitude
                            local maxDist = tonumber(aimbot.maxDistance) or 800
                            -- Distance Limit (Aim category slider)
                            if dist3D > maxDist then
                                -- out of range
                            elseif distFromCenter <= fovR and dist3D < shortest then
                                if not aimbot.visCheck or not isVisible or isVisible(head) then
                                    shortest = dist3D
                                    closest = head
                                    aimbot.currentTarget = v
                                    aimbot.currentPart = head
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Drop sticky lock if current target became a teammate
    if aimbot.currentTarget and isAimTeammate(aimbot.currentTarget) then
        aimbot.currentTarget = nil
        aimbot.currentPart = nil
        closest = nil
    end

    if closest then
        -- Lock EXACTLY on head center (closer / tighter to head)
        local camPos = cam.CFrame.Position
        -- Head.Position is the center of the head part
        local targetPos = closest.Position
        -- Tiny upward bias into skull center (helps headshots on R15)
        pcall(function()
            local size = closest.Size
            if size then
                targetPos = targetPos + Vector3.new(0, size.Y * 0.15, 0)
            end
        end)
        -- Prediction: lead target using HRP velocity (falls back to legacy Velocity, clamps spikes)
        local pred = tonumber(aimbot.prediction) or 0
        if pred > 0.001 then
            local charModel = closest.Parent
            local hrp = charModel and (charModel:FindFirstChild("HumanoidRootPart") or closest) or closest
            local vel = _getPartVelocity(hrp)
            if typeof(vel) == "Vector3" and vel.Magnitude > 0.5 and vel.Magnitude < 500 then
                local dist = (targetPos - camPos).Magnitude
                local lead = pred * (1 + math.clamp(dist / 300, 0, 1.0))
                targetPos = targetPos + vel * lead
            end
        end
        -- Smoothness: frame-rate independent exponential smoothing (1 = instant snap, higher = smoother)
        local smooth = math.clamp(tonumber(aimbot.smoothness) or 1, 1, 30)
        local dir = (targetPos - camPos)
        if dir.Magnitude > 0.01 then
            if smooth <= 1 then
                cam.CFrame = CFrame.new(camPos, targetPos)
            else
                local frameDt = math.clamp(tonumber(dt) or (1/60), 1/240, 0.1)
                local speed = math.clamp(30 / smooth, 1.5, 30)
                local alpha = 1 - math.exp(-speed * frameDt)
                local look = cam.CFrame.LookVector:Lerp(dir.Unit, alpha)
                cam.CFrame = CFrame.new(camPos, camPos + look)
            end
        end
    else
        aimbot.currentTarget = nil
        aimbot.currentPart = nil
    end
end)

local function _feGhost(model, t)
    if not model then return end
    for _, obj in ipairs(model:GetDescendants()) do
        if obj:IsA("BasePart") then
            obj.Transparency = (obj.Name == "HumanoidRootPart") and 1 or t
        elseif obj:IsA("Decal") or obj:IsA("Texture") then
            obj.Transparency = t
        end
    end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum.NameDisplayDistance = 0
            hum.HealthDisplayDistance = 0
            hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end)
    end
end

local function _feStopLoop()
    if FEInvis.conn then pcall(function() FEInvis.conn:Disconnect() end) FEInvis.conn = nil end
    if FEInvis.diedConn then pcall(function() FEInvis.diedConn:Disconnect() end) FEInvis.diedConn = nil end
end

local function _feRestoreControls()
    pcall(function()
        local ps = LocalPlayer:FindFirstChild("PlayerScripts")
        local pm = ps and ps:FindFirstChild("PlayerModule")
        if not pm then return end
        local ok, module = pcall(require, pm)
        if ok and module and module.GetControls then
            local controls = module:GetControls()
            if controls then
                pcall(function() controls:Disable() end)
                task.wait()
                pcall(function() controls:Enable() end)
            end
        end
    end)
end

local function _feRestoreHumanoid(hum)
    if not hum then return end
    pcall(function()
        hum.PlatformStand = false
        hum.AutoRotate = true
        hum.Sit = false
        local spd = (S.speedEnabled and S.speedVal) or (S.defaultGameSpeed or 16)
        hum.WalkSpeed = spd
        if S.jumpEnabled then
            hum.UseJumpPower = true
            hum.JumpPower = S.jumpVal or 50
        else
            hum.UseJumpPower = true
            hum.JumpPower = 50
            hum.JumpHeight = 7.2
        end
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        task.defer(function()
            pcall(function()
                if hum.Parent then
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end)
        end)
    end)
end

local function feOff()
    -- Infinite Yield TurnVisible
    FEInvis = FEInvis or {}
    if not FEInvis.on then
        FEInvis.on = false
        return
    end
    pcall(function()
        if FEInvis.diedConn then FEInvis.diedConn:Disconnect() end
    end)
    local Player = LocalPlayer
    local Character = FEInvis.real
    local InvisibleCharacter = FEInvis.fake
    local cam = Workspace.CurrentCamera

    local CF_1 = nil
    if InvisibleCharacter and InvisibleCharacter.Parent then
        local r = InvisibleCharacter:FindFirstChild("HumanoidRootPart")
        if r then CF_1 = r.CFrame end
    end
    CF_1 = CF_1 or FEInvis.savedCF

    if Character then
        pcall(function()
            local r = Character:FindFirstChild("HumanoidRootPart")
            if r and CF_1 then r.CFrame = CF_1 end
        end)
        Player.Character = Character
        Character.Parent = Workspace
        pcall(function()
            local anim = asScript(Character:FindFirstChild("Animate"))
            if anim then
                anim.Disabled = true
                anim.Disabled = false
            end
        end)
        if cam then
            cam.CameraSubject = Character:FindFirstChildWhichIsA("Humanoid") or Character:FindFirstChild("HumanoidRootPart")
            cam.CameraType = Enum.CameraType.Custom
        end
    end
    if InvisibleCharacter then
        pcall(function() InvisibleCharacter:Destroy() end)
    end
    FEInvis.on = false
    FEInvis.real = nil
    FEInvis.fake = nil
    FEInvis.fakeHrp = nil
end


function feOn()
    -- Exact Infinite Yield "invisible" method (AmokahFox / IY source)
    if FEInvis and FEInvis.on then
        pcall(feOff)
    end
    local Player = LocalPlayer
    local Character = Player.Character
    if not Character then return false end
    local hum = Character:FindFirstChildWhichIsA("Humanoid")
    local root = Character:FindFirstChild("HumanoidRootPart") or (hum and hum.RootPart)
    if not hum or not root then return false end

    Character.Archivable = true
    local InvisibleCharacter = Character:Clone()
    InvisibleCharacter.Name = ""
    InvisibleCharacter.Parent = Lighting

    for _, v in pairs(InvisibleCharacter:GetDescendants()) do
        if v:IsA("BasePart") then
            if v.Name == "HumanoidRootPart" then
                v.Transparency = 1
            else
                v.Transparency = 0.5
            end
        end
    end

    local CF_1 = root.CFrame
    local cam = Workspace.CurrentCamera
    local camCF = cam and cam.CFrame

    -- Move real character into the void
    pcall(function()
        Character:MoveTo(Vector3.new(0, math.pi * 1000000, 0))
    end)
    if cam then
        cam.CameraType = Enum.CameraType.Scriptable
    end
    task.wait(0.2)
    if cam then
        cam.CameraType = Enum.CameraType.Custom
    end

    Character.Parent = Lighting
    InvisibleCharacter.Parent = Workspace
    local invRoot = asPart(InvisibleCharacter:FindFirstChild("HumanoidRootPart"))
    if not invRoot then
        local invHum = asHum(InvisibleCharacter:FindFirstChildWhichIsA("Humanoid"))
        if invHum then
            invRoot = asPart(invHum.RootPart)
        end
    end
    if invRoot then
        invRoot.CFrame = CF_1
    end
    Player.Character = InvisibleCharacter
    pcall(function()
        local anim = asScript(InvisibleCharacter:FindFirstChild("Animate"))
        if anim then
            anim.Disabled = true
            anim.Disabled = false
        end
    end)
    if cam and invRoot then
        cam.CameraSubject = InvisibleCharacter:FindFirstChildWhichIsA("Humanoid") or invRoot
        if camCF then cam.CFrame = camCF end
    end

    FEInvis = FEInvis or {}
    FEInvis.on = true
    FEInvis.real = Character
    FEInvis.fake = InvisibleCharacter
    FEInvis.savedCF = CF_1

    local invHum = InvisibleCharacter:FindFirstChildOfClass("Humanoid")
    if invHum then
        FEInvis.diedConn = invHum.Died:Connect(function()
            pcall(feOff)
        end)
    end
    return true
end


setInvisFull = function(on)
    if on then
        local ok = feOn()
        S.invis_on = ok and true or false
        if not ok then
            warn("V0ID: FE Invisible failed")
        end
    else
        if FEInvis and FEInvis.on then
            feOff()
        end
        S.invis_on = false
    end
    updateInvisIconColor()
    if toggleRegistry then
        local tog = toggleRegistry["Invisible (FE)"] or toggleRegistry["Invisible"]
        if tog then pcall(function() tog.set(S.invis_on, false) end) end
    end
end



-- Touch Fling: classic velocity-pulse (hiddenfling / ScriptBlox universal style)
-- Pulse extreme velocity then restore — flings others on contact without BodyAngularVelocity spin
S._touchFlingConn = nil
local function setTouchFlingEnabled(on)
    S.touchFlingActive = on and true or false
    if S._touchFlingConn then
        pcall(function() S._touchFlingConn:Disconnect() end)
        S._touchFlingConn = nil
    end
    if not on then return end
    S._touchFlingConn = RunService.Heartbeat:Connect(function()
        if not S.touchFlingActive then return end
        local char = LocalPlayer.Character
        local hrp = asPart(char and char:FindFirstChild("HumanoidRootPart"))
        if not hrp or not hrp.Parent then return end
        local old = hrp.AssemblyLinearVelocity
        pcall(function()
            local pulse = old * 12000 + Vector3.new(0, 14000, 0)
            hrp.AssemblyLinearVelocity = pulse
        end)
        RunService.RenderStepped:Wait()
        if hrp.Parent then
            pcall(function()
                hrp.AssemblyLinearVelocity = old
            end)
        end
        RunService.Stepped:Wait()
    end)
end

createToggle(CatTroll, "Invisible (FE)", 8, 8, function(state)
    task.spawn(function()
        setInvisFull(state)
    end)
end)

createToggle(CatTroll, "Wallhop", 8, 32, function(s)
    fakeWallHopEnabled = s
end)

createToggle(CatTroll, "Touch Fling", 8, 56, function(s)
    setTouchFlingEnabled(s and true or false)
end)

-- Draw Me (place-gated, no external UI library)
do
local DRAW_ME_PLACES = {
    [80898524797320] = true,
    [112580881028662] = true,
    [110049944770817] = true,
}
if DRAW_ME_PLACES[game.PlaceId] then
    local drawUrl = ""
    local drawFromUrlFn = nil
    local DRAW_PAYLOAD = [=[
local modules = {}
local cache = {}
local function drequire(name)
	if cache[name] ~= nil then return cache[name] end
	local module_func = modules[name]
	if not module_func then error("module '" .. name .. "' not found in bundle", 2) end
	cache[name] = true
	local result = module_func()
	if result ~= nil then cache[name] = result end
	return cache[name]
end

modules["PNGLib\\Chunks\\bKGD.lua"] = function()
	local function bKGD(file, chunk)
		local data = chunk.Data
		local bitDepth = file.BitDepth
		local colorType = file.ColorType
		bitDepth = (2 ^ bitDepth) - 1
		if colorType == 3 then
			local index = data:ReadByte()
			file.BackgroundColor = file.Palette[index]
		elseif colorType == 0 or colorType == 4 then
			local gray = data:ReadUInt16() / bitDepth
			file.BackgroundColor = Color3.fromHSV(0, 0, gray)
		elseif colorType == 2 or colorType == 6 then
			local r = data:ReadUInt16() / bitDepth
			local g = data:ReadUInt16() / bitDepth
			local b = data:ReadUInt16() / bitDepth
			file.BackgroundColor = Color3.new(r, g, b)
		end
	end
	return bKGD
end

modules["PNGLib\\Chunks\\cHRM.lua"] = function()
	local colors = {"White", "Red", "Green", "Blue"}
	local function cHRM(file, chunk)
		local chrome = {}
		local data = chunk.Data
		for i = 1, 4 do
			local color = colors[i]
			chrome[color] = { [1] = data:ReadUInt32() / 10e4; [2] = data:ReadUInt32() / 10e4; }
		end
		file.Chromaticity = chrome
	end
	return cHRM
end

modules["PNGLib\\Chunks\\gAMA.lua"] = function()
	local function gAMA(file, chunk)
		local data = chunk.Data
		local value = data:ReadUInt32()
		file.Gamma = value / 10e4
	end
	return gAMA
end

modules["PNGLib\\Chunks\\IDAT.lua"] = function()
	local function IDAT(file, chunk)
		local crc = chunk.CRC
		local hash = file.Hash or 0
		local data = chunk.Data
		local buffer = data.Buffer
		file.Hash = bit32.bxor(hash, crc)
		file.ZlibStream = file.ZlibStream .. buffer
	end
	return IDAT
end

modules["PNGLib\\Chunks\\IEND.lua"] = function()
	local function IEND(file) file.Reading = nil end
	return IEND
end

modules["PNGLib\\Chunks\\IHDR.lua"] = function()
	local function IHDR(file, chunk)
		local data = chunk.Data
		file.Width = data:ReadInt32()
		file.Height = data:ReadInt32()
		file.BitDepth = data:ReadByte()
		file.ColorType = data:ReadByte()
		file.Methods = {
			Compression = data:ReadByte();
			Filtering   = data:ReadByte();
			Interlace   = data:ReadByte();
		}
	end
	return IHDR
end

modules["PNGLib\\Chunks\\PLTE.lua"] = function()
	local function PLTE(file, chunk)
		if not file.Palette then file.Palette = {} end
		local data = chunk.Data
		local palette = data:ReadAllBytes()
		if #palette % 3 ~= 0 then error("PNG - Invalid PLTE chunk.") end
		for i = 1, #palette, 3 do
			local r = palette[i]
			local g = palette[i + 1]
			local b = palette[i + 2]
			local color = Color3.fromRGB(r, g, b)
			local index = #file.Palette + 1
			file.Palette[index] = color
		end
	end
	return PLTE
end

modules["PNGLib\\Chunks\\sRGB.lua"] = function()
	local function sRGB(file, chunk)
		local data = chunk.Data
		file.RenderIntent = data:ReadByte()
	end
	return sRGB
end

modules["PNGLib\\Chunks\\tEXt.lua"] = function()
	local function tEXt(file, chunk)
		local data = chunk.Data
		local key, value = "", ""
		for byte in data:IterateBytes() do
			local char = string.char(byte)
			if char == '\0' then
				key = value
				value = ""
			else
				value = value .. char
			end
		end
		file.Metadata[key] = value
	end
	return tEXt
end

modules["PNGLib\\Chunks\\tIME.lua"] = function()
	local function tIME(file, chunk)
		local data = chunk.Data
		local timeStamp = {
			Year   = data:ReadUInt16();
			Month  = data:ReadByte();
			Day    = data:ReadByte();
			Hour   = data:ReadByte();
			Minute = data:ReadByte();
			Second = data:ReadByte();
		}
		file.TimeStamp = timeStamp
	end
	return tIME
end

modules["PNGLib\\Chunks\\tRNS.lua"] = function()
	local function tRNS(file, chunk)
		local data = chunk.Data
		local bitDepth = file.BitDepth
		local colorType = file.ColorType
		bitDepth = (2 ^ bitDepth) - 1
		if colorType == 3 then
			local palette = file.Palette
			local alphaMap = {}
			for i = 1, #palette do
				local alpha = data:ReadByte()
				if not alpha then alpha = 255 end
				alphaMap[i] = alpha
			end
			file.AlphaData = alphaMap
		elseif colorType == 0 then
			local grayAlpha = data:ReadUInt16()
			file.Alpha = grayAlpha / bitDepth
		elseif colorType == 2 then
			local r = data:ReadUInt16() / bitDepth
			local g = data:ReadUInt16() / bitDepth
			local b = data:ReadUInt16() / bitDepth
			file.Alpha = Color3.new(r, g, b)
		else
			error("PNG - Invalid tRNS chunk")
		end
	end
	return tRNS
end

modules["PNGLib\\Modules\\BinaryReader.lua"] = function()
	local BinaryReader = {}
	BinaryReader.__index = BinaryReader
	function BinaryReader.new(buffer)
		local reader = { Position = 1; Buffer = buffer; Length = #buffer; }
		return setmetatable(reader, BinaryReader)
	end
	function BinaryReader:ReadByte()
		local buffer = self.Buffer
		local pos = self.Position
		if pos <= self.Length then
			local result = buffer:sub(pos, pos)
			self.Position = pos + 1
			return result:byte()
		end
	end
	function BinaryReader:ReadBytes(count, asArray)
		local values = {}
		for i = 1, count do values[i] = self:ReadByte() end
		if asArray then return values end
		return unpack(values)
	end
	function BinaryReader:ReadAllBytes()
		return self:ReadBytes(self.Length, true)
	end
	function BinaryReader:IterateBytes()
		return function() return self:ReadByte() end
	end
	function BinaryReader:TwosComplementOf(value, numBits)
		if value >= (2 ^ (numBits - 1)) then value = value - (2 ^ numBits) end
		return value
	end
	function BinaryReader:ReadUInt16()
		local upper, lower = self:ReadBytes(2)
		return (upper * 256) + lower
	end
	function BinaryReader:ReadInt16()
		local unsigned = self:ReadUInt16()
		return self:TwosComplementOf(unsigned, 16)
	end
	function BinaryReader:ReadUInt32()
		local upper = self:ReadUInt16()
		local lower = self:ReadUInt16()
		return (upper * 65536) + lower
	end
	function BinaryReader:ReadInt32()
		local unsigned = self:ReadUInt32()
		return self:TwosComplementOf(unsigned, 32)
	end
	function BinaryReader:ReadString(length)
		if length == nil then length = self:ReadByte() end
		local pos = self.Position
		local nextPos = math.min(self.Length, pos + length)
		local result = self.Buffer:sub(pos, nextPos - 1)
		self.Position = nextPos
		return result
	end
	function BinaryReader:ForkReader(length)
		local chunk = self:ReadString(length)
		return BinaryReader.new(chunk)
	end
	return BinaryReader
end

modules["PNGLib\\Modules\\Deflate.lua"] = function()
	local Deflate = {}
	local band = bit32.band
	local lshift = bit32.lshift
	local rshift = bit32.rshift
	local BTYPE_NO_COMPRESSION = 0
	local BTYPE_FIXED_HUFFMAN = 1
	local BTYPE_DYNAMIC_HUFFMAN = 2
	local lens = { [0] = 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
	local lext = { [0] = 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
	local dists = { [0] = 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }
	local dext = { [0] = 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
	local order = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }
	local fixedLit = {0, 8, 144, 9, 256, 7, 280, 8, 288}
	local fixedDist = {0, 5, 32}
	local function createState(bitStream)
		local state = { Output = bitStream; Window = {}; Pos = 1; }
		return state
	end
	local function write(state, byte)
		local pos = state.Pos
		state.Output(byte)
		state.Window[pos] = byte
		state.Pos = pos % 32768 + 1
	end
	local function memoize(fn)
		local meta = {}
		local memoizer = setmetatable({}, meta)
		function meta:__index(k)
			local v = fn(k)
			memoizer[k] = v
			return v
		end
		return memoizer
	end
	local pow2 = memoize(function(n) return 2 ^ n end)
	local isBitStream = setmetatable({}, { __mode = 'k' })
	local function createBitStream(reader)
		local buffer = 0
		local bitsLeft = 0
		local stream = {}
		isBitStream[stream] = true
		function stream:GetBitsLeft() return bitsLeft end
		function stream:Read(count)
			count = count or 1
			while bitsLeft < count do
				local byte = reader:ReadByte()
				if not byte then return end
				buffer = buffer + lshift(byte, bitsLeft)
				bitsLeft = bitsLeft + 8
			end
			local bits
			if count == 0 then
				bits = 0
			elseif count == 32 then
				bits = buffer
				buffer = 0
			else
				bits = band(buffer, rshift(2^32 - 1, 32 - count))
				buffer = rshift(buffer, count)
			end
			bitsLeft = bitsLeft - count
			return bits
		end
		return stream
	end
	local function getBitStream(obj)
		if isBitStream[obj] then return obj end
		return createBitStream(obj)
	end
	local function sortHuffman(a, b)
		return a.NumBits == b.NumBits and a.Value < b.Value or a.NumBits < b.NumBits
	end
	local function msb(bits, numBits)
		local res = 0
		for i = 1, numBits do
			res = lshift(res, 1) + band(bits, 1)
			bits = rshift(bits, 1)
		end
		return res
	end
	local function createHuffmanTable(init, isFull)
		local hTable = {}
		if isFull then
			for val, numBits in pairs(init) do
				if numBits ~= 0 then
					hTable[#hTable + 1] = { Value = val; NumBits = numBits; }
				end
			end
		else
			for i = 1, #init - 2, 2 do
				local firstVal = init[i]
				local numBits = init[i + 1]
				local nextVal = init[i + 2]
				if numBits ~= 0 then
					for val = firstVal, nextVal - 1 do
						hTable[#hTable + 1] = { Value = val; NumBits = numBits; }
					end
				end
			end
		end
		table.sort(hTable, sortHuffman)
		local code = 1
		local numBits = 0
		for i, slide in ipairs(hTable) do
			if slide.NumBits ~= numBits then
				code = code * pow2[slide.NumBits - numBits]
				numBits = slide.NumBits
			end
			slide.Code = code
			code = code + 1
		end
		local minBits = math.huge
		local look = {}
		for i, slide in ipairs(hTable) do
			minBits = math.min(minBits, slide.NumBits)
			look[slide.Code] = slide.Value
		end
		local firstCode = memoize(function(bits) return pow2[minBits] + msb(bits, minBits) end)
		function hTable:Read(bitStream)
			local code = 1
			local numBits = 0
			while true do
				if numBits == 0 then
					local index = bitStream:Read(minBits)
					numBits = numBits + minBits
					code = firstCode[index]
				else
					local bit = bitStream:Read()
					numBits = numBits + 1
					code = code * 2 + bit
				end
				local val = look[code]
				if val then return val end
			end
		end
		return hTable
	end
	local function parseZlibHeader(bitStream)
		local cm = bitStream:Read(4)
		local cinfo = bitStream:Read(4)
		local fcheck = bitStream:Read(5)
		local fdict = bitStream:Read(1)
		local flevel = bitStream:Read(2)
		local cmf = cinfo * 16 + cm
		local flg = fcheck + fdict * 32 + flevel * 64
		if cm ~= 8 then error("unrecognized zlib compression method: " .. cm) end
		if cinfo > 7 then error("invalid zlib window size: cinfo=" .. cinfo) end
		local windowSize = 2 ^ (cinfo + 8)
		if (cmf * 256 + flg) % 31 ~= 0 then error("invalid zlib header (bad fcheck sum)") end
		if fdict == 1 then error("FIX:TODO - FDICT not currently implemented") end
		return windowSize
	end
	local function parseHuffmanTables(bitStream)
		local numLits  = bitStream:Read(5)
		local numDists = bitStream:Read(5)
		local numCodes = bitStream:Read(4)
		local codeLens = {}
		for i = 1, numCodes + 4 do
			local index = order[i]
			codeLens[index] = bitStream:Read(3)
		end
		codeLens = createHuffmanTable(codeLens, true)
		local function decode(numCodes)
			local init = {}
			local numBits
			local val = 0
			while val < numCodes do
				local codeLen = codeLens:Read(bitStream)
				local numRepeats
				if codeLen <= 15 then
					numRepeats = 1
					numBits = codeLen
				elseif codeLen == 16 then
					numRepeats = 3 + bitStream:Read(2)
				elseif codeLen == 17 then
					numRepeats = 3 + bitStream:Read(3)
					numBits = 0
				elseif codeLen == 18 then
					numRepeats = 11 + bitStream:Read(7)
					numBits = 0
				end
				for i = 1, numRepeats do
					init[val] = numBits
					val = val + 1
				end
			end
			return createHuffmanTable(init, true)
		end
		local numLitCodes = numLits + 257
		local numDistCodes = numDists + 1
		local litTable = decode(numLitCodes)
		local distTable = decode(numDistCodes)
		return litTable, distTable
	end
	local function parseCompressedItem(bitStream, state, litTable, distTable)
		local val = litTable:Read(bitStream)
		if val < 256 then
			write(state, val)
		elseif val == 256 then
			return true
		else
			local lenBase = lens[val - 257]
			local numExtraBits = lext[val - 257]
			local extraBits = bitStream:Read(numExtraBits)
			local len = lenBase + extraBits
			local distVal = distTable:Read(bitStream)
			local distBase = dists[distVal]
			local distNumExtraBits = dext[distVal]
			local distExtraBits = bitStream:Read(distNumExtraBits)
			local dist = distBase + distExtraBits
			for i = 1, len do
				local pos = (state.Pos - 1 - dist) % 32768 + 1
				local byte = assert(state.Window[pos], "invalid distance")
				write(state, byte)
			end
		end
		return false
	end
	local function parseBlock(bitStream, state)
		local bFinal = bitStream:Read(1)
		local bType = bitStream:Read(2)
		if bType == BTYPE_NO_COMPRESSION then
			local left = bitStream:GetBitsLeft()
			bitStream:Read(left)
			local len = bitStream:Read(16)
			local nlen = bitStream:Read(16)
			for i = 1, len do
				local byte = bitStream:Read(8)
				write(state, byte)
			end
		elseif bType == BTYPE_FIXED_HUFFMAN or bType == BTYPE_DYNAMIC_HUFFMAN then
			local litTable, distTable
			if bType == BTYPE_DYNAMIC_HUFFMAN then
				litTable, distTable = parseHuffmanTables(bitStream)
			else
				litTable = createHuffmanTable(fixedLit)
				distTable = createHuffmanTable(fixedDist)
			end
			repeat until parseCompressedItem(bitStream, state, litTable, distTable)
		else
			error("unrecognized compression type")
		end
		return bFinal ~= 0
	end
	function Deflate:Inflate(io)
		local state = createState(io.Output)
		local bitStream = getBitStream(io.Input)
		repeat until parseBlock(bitStream, state)
	end
	function Deflate:InflateZlib(io)
		local bitStream = getBitStream(io.Input)
		local windowSize = parseZlibHeader(bitStream)
		self:Inflate { Input = bitStream; Output = io.Output; }
		local bitsLeft = bitStream:GetBitsLeft()
		bitStream:Read(bitsLeft)
	end
	return Deflate
end

modules["PNGLib\\Modules\\Unfilter.lua"] = function()
	local Unfilter = {}
	function Unfilter:None(scanline, pixels, bpp, row)
		for i = 1, #scanline do pixels[row][i] = scanline[i] end
	end
	function Unfilter:Sub(scanline, pixels, bpp, row)
		for i = 1, bpp do pixels[row][i] = scanline[i] end
		for i = bpp + 1, #scanline do
			local x = scanline[i]
			local a = pixels[row][i - bpp]
			pixels[row][i] = bit32.band(x + a, 0xFF)
		end
	end
	function Unfilter:Up(scanline, pixels, bpp, row)
		if row > 1 then
			local upperRow = pixels[row - 1]
			for i = 1, #scanline do
				local x = scanline[i]
				local b = upperRow[i]
				pixels[row][i] = bit32.band(x + b, 0xFF)
			end
		else
			self:None(scanline, pixels, bpp, row)
		end
	end
	function Unfilter:Average(scanline, pixels, bpp, row)
		if row > 1 then
			for i = 1, bpp do
				local x = scanline[i]
				local b = pixels[row - 1][i]
				b = bit32.rshift(b, 1)
				pixels[row][i] = bit32.band(x + b, 0xFF)
			end
			for i = bpp + 1, #scanline do
				local x = scanline[i]
				local b = pixels[row - 1][i]
				local a = pixels[row][i - bpp]
				local ab = bit32.rshift(a + b, 1)
				pixels[row][i] = bit32.band(x + ab, 0xFF)
			end
		else
			for i = 1, bpp do pixels[row][i] = scanline[i] end
			for i = bpp + 1, #scanline do
				local x = scanline[i]
				local b = pixels[row - 1][i]
				b = bit32.rshift(b, 1)
				pixels[row][i] = bit32.band(x + b, 0xFF)
			end
		end
	end
	function Unfilter:Paeth(scanline, pixels, bpp, row)
		if row > 1 then
			local pr
			for i = 1, bpp do
				local x = scanline[i]
				local b = pixels[row - 1][i]
				pixels[row][i] = bit32.band(x + b, 0xFF)
			end
			for i = bpp + 1, #scanline do
				local a = pixels[row][i - bpp]
				local b = pixels[row - 1][i]
				local c = pixels[row - 1][i - bpp]
				local x = scanline[i]
				local p = a + b - c
				local pa = math.abs(p - a)
				local pb = math.abs(p - b)
				local pc = math.abs(p - c)
				if pa <= pb and pa <= pc then pr = a
				elseif pb <= pc then pr = b
				else pr = c end
				pixels[row][i] = bit32.band(x + pr, 0xFF)
			end
		else
			self:Sub(scanline, pixels, bpp, row)
		end
	end
	return Unfilter
end

modules["modules.standard.png"] = function()
	local sub, format, split, loadstring, spawn = string.sub, string.format, string.split, loadstring, task.spawn
	local PNG = {}
	PNG.__index = PNG
	local chunks = {}
	local modules = {}
	local chunk_modules = { "PNGLib\\Chunks\\bKGD.lua", "PNGLib\\Chunks\\cHRM.lua", "PNGLib\\Chunks\\gAMA.lua", "PNGLib\\Chunks\\IDAT.lua", "PNGLib\\Chunks\\IEND.lua", "PNGLib\\Chunks\\IHDR.lua", "PNGLib\\Chunks\\PLTE.lua", "PNGLib\\Chunks\\sRGB.lua", "PNGLib\\Chunks\\tEXt.lua", "PNGLib\\Chunks\\tIME.lua", "PNGLib\\Chunks\\tRNS.lua" }
	local module_modules = { "PNGLib\\Modules\\BinaryReader.lua", "PNGLib\\Modules\\Deflate.lua", "PNGLib\\Modules\\Unfilter.lua" }
	function fetch(module_list)
		local r = {}
		for i, module_name in ipairs(module_list) do
			local ChunkName = sub(split(module_name, "\\")[3], 1, #split(module_name, "\\")[3] - 4)
			r[ChunkName] = drequire(module_name)
		end
		return r
	end
	for n, v in next, fetch(chunk_modules) do chunks[n] = v end
	for n, v in next, fetch(module_modules) do modules[n] = v end
	local Deflate = modules.Deflate
	local Unfilter = modules.Unfilter
	local BinaryReader = modules.BinaryReader
	local function getBytesPerPixel(colorType)
		if colorType == 0 or colorType == 3 then return 1
		elseif colorType == 4 then return 2
		elseif colorType == 2 then return 3
		elseif colorType == 6 then return 4
		else return 0 end
	end
	local function clampInt(value, min, max)
		local num = tonumber(value) or 0
		num = math.floor(num + .5)
		return math.clamp(num, min, max)
	end
	local function indexBitmap(file, x, y)
		local width = file.Width
		local height = file.Height
		x = clampInt(x, 1, width)
		y = clampInt(y, 1, height)
		local bitmap = file.Bitmap
		local bpp = file.BytesPerPixel
		local i0 = ((x - 1) * bpp) + 1
		local i1 = i0 + bpp
		return bitmap[y], i0, i1
	end
	function PNG:GetPixel(x, y)
		local row, i0, i1 = indexBitmap(self, x, y)
		local colorType = self.ColorType
		local color, alpha do
			if colorType == 0 then
				local gray = unpack(row, i0, i1)
				color = Color3.fromHSV(0, 0, gray)
				alpha = 255
			elseif colorType == 2 then
				local r, g, b = unpack(row, i0, i1)
				color = Color3.fromRGB(r, g, b)
				alpha = 255
			elseif colorType == 3 then
				local palette = self.Palette
				local alphaData = self.AlphaData
				local index = unpack(row, i0, i1)
				index = index + 1
				if palette then color = palette[index] end
				if alphaData then alpha = alphaData[index] end
			elseif colorType == 4 then
				local gray, a = unpack(row, i0, i1)
				color = Color3.fromHSV(0, 0, gray)
				alpha = a
			elseif colorType == 6 then
				local r, g, b, a = unpack(row, i0, i1)
				color = Color3.fromRGB(r, g, b, a)
				alpha = a
			end
		end
		if not color then color = Color3.new() end
		if not alpha then alpha = 255 end
		return color, alpha
	end
	function PNG.new(buffer)
		local reader = BinaryReader.new(buffer)
		local file = { Chunks = {}; Metadata = {}; Reading = true; ZlibStream = ""; }
		local header = reader:ReadString(8)
		if header ~= "\137PNG\r\n\26\n" then error("PNG - Input data is not a PNG file.", 2) end
		while file.Reading do
			local length = reader:ReadInt32()
			local chunkType = reader:ReadString(4)
			local data, crc
			if length > 0 then
				data = reader:ForkReader(length)
				crc = reader:ReadUInt32()
			end
			local chunk = { Length = length; Type = chunkType; Data = data; CRC = crc; }
			local handler = chunks[chunkType]
			if handler then handler(file, chunk) end
			table.insert(file.Chunks, chunk)
		end
		local success, response = pcall(function()
			local result = {}
			local index = 0
			Deflate:InflateZlib {
				Input = BinaryReader.new(file.ZlibStream);
				Output = function(byte)
					index = index + 1
					result[index] = string.char(byte)
				end
			}
			return table.concat(result)
		end)
		if not success then error("PNG - Unable to unpack PNG data. " .. tostring(response), 2) end
		local width = file.Width
		local height = file.Height
		local bitDepth = file.BitDepth
		local colorType = file.ColorType
		local buffer = BinaryReader.new(response)
		file.ZlibStream = nil
		local bitmap = {}
		file.Bitmap = bitmap
		local channels = getBytesPerPixel(colorType)
		file.NumChannels = channels
		local bpp = math.max(1, channels * (bitDepth / 8))
		file.BytesPerPixel = bpp
		for row = 1, height do
			local filterType = buffer:ReadByte()
			local scanline = buffer:ReadBytes(width * bpp, true)
			bitmap[row] = {}
			if filterType == 0 then Unfilter:None(scanline, bitmap, bpp, row)
			elseif filterType == 1 then Unfilter:Sub(scanline, bitmap, bpp, row)
			elseif filterType == 2 then Unfilter:Up(scanline, bitmap, bpp, row)
			elseif filterType == 3 then Unfilter:Average(scanline, bitmap, bpp, row)
			elseif filterType == 4 then Unfilter:Paeth(scanline, bitmap, bpp, row) end
		end
		return setmetatable(file, PNG)
	end
	return PNG
end

modules["modules.standard.jpeg.BitBuffer"] = function()
	local BitBuffer = { Bytes = "", Size = 0, ByteIndex = 0, CurrentByte = 0, Bit = 0 }
	BitBuffer.__index = BitBuffer
	function BitBuffer.New(Data)
		local Buffer = setmetatable({}, BitBuffer)
		Buffer.Bytes = Data
		Buffer.Size = #Buffer.Bytes
		return Buffer
	end
	function BitBuffer:ReadBit()
		if (self.Bit == 0) then
			self.ByteIndex = self.ByteIndex + 1
			self.Bit = 0
			local NextByte = string.unpack(">I1", self.Bytes, self.ByteIndex)
			if (NextByte == 0x00 and self.CurrentByte == 0xFF) then
				self.ByteIndex = self.ByteIndex + 1
				NextByte = string.unpack(">I1", self.Bytes, self.ByteIndex)
			elseif (self.CurrentByte == 0xFF) then
				error("Unexpected marker in entropy stream: "..tostring(self.CurrentByte), 1)
			end
			self.CurrentByte = NextByte
		end
		local Bit = bit32.band(bit32.rshift(self.CurrentByte, 7 - self.Bit), 1)
		self.Bit = bit32.band(self.Bit + 1, 0x7)
		return Bit
	end
	function BitBuffer:ReadBits(NumBits)
		local Bits = 0
		for i = 1, NumBits, 1 do Bits = bit32.bor((bit32.lshift(Bits, 1)), self:ReadBit()) end
		return Bits
	end
	function BitBuffer:ReadBytes(NumBytes)
		if (self.Bit ~= 0) then self:Align() end
		local Bytes = 0
		for i = 1, NumBytes, 1 do
			self.ByteIndex = self.ByteIndex + 1
			self.CurrentByte = string.unpack(">I1", self.Bytes, self.ByteIndex)
			Bytes = bit32.bor(bit32.lshift(Bytes, 8), self.CurrentByte)
		end
		return Bytes
	end
	function BitBuffer:Align() self.Bit = 0 end
	function BitBuffer:IsEmpty() return self.Size <= self.ByteIndex end
	return BitBuffer
end

modules["modules.standard.jpeg.HuffmanTree"] = function()
	local HuffmanTree = { Root = {} }
	HuffmanTree.__index = HuffmanTree
	function HuffmanTree.New()
		local NewTree = setmetatable({}, HuffmanTree)
		NewTree.Root = {}
		return NewTree
	end
	function HuffmanTree:AddCode(Code, Bits, Value)
		local CurrentTable = self.Root
		for i = 1, Bits, 1 do
			local Bit = bit32.band(bit32.rshift(Code, Bits - i), 1)
			if (CurrentTable[Bit] == nil) then CurrentTable[Bit] = {} end
			CurrentTable = CurrentTable[Bit]
		end
		if (CurrentTable[0] ~= nil or CurrentTable[1] ~= nil or CurrentTable.Value ~= nil) then
			error("Attempt to add code that is a prefix of an already existing code", 1)
		end
		CurrentTable.Value = Value
	end
	function HuffmanTree:Index(Code, Bits)
		local CurrentTable = self.Root
		for i = 1, Bits, 1 do
			CurrentTable = CurrentTable[bit32.band(bit32.rshift(Code, Bits - i), 1)]
		end
		return CurrentTable.Value
	end
	return HuffmanTree
end

modules["modules.standard.jpeg.IDCT"] = function()
	local c1 = math.cos(math.pi / 16) / 2
	local c2 = math.cos(2 * math.pi / 16) / 2
	local c3 = math.cos(3 * math.pi / 16) / 2
	local c4 = math.cos(4 * math.pi / 16) / 2
	local c5 = math.cos(5 * math.pi / 16) / 2
	local c6 = math.cos(6 * math.pi / 16) / 2
	local c7 = math.cos(7 * math.pi / 16) / 2
	function IDCT(Data)
		for j = 1, 8, 1 do
			local k11 = (Data[j] + Data[32 + j]) * c4 + c2 * Data[16 + j] + c6 * Data[48 + j]
			local k21 = (Data[j] - Data[32 + j]) * c4 + c6 * Data[16 + j] - c2 * Data[48 + j]
			local k31 = (Data[j] - Data[32 + j]) * c4 - c6 * Data[16 + j] + c2 * Data[48 + j]
			local k41 = (Data[j] + Data[32 + j]) * c4 - c2 * Data[16 + j] - c6 * Data[48 + j]
			local k12 = c1 * Data[8 + j] + c3 * Data[24 + j] + c5 * Data[40 + j] + c7 * Data[56 + j]
			local k22 = c3 * Data[8 + j] - c7 * Data[24 + j] - c1 * Data[40 + j] - c5 * Data[56 + j]
			local k32 = c5 * Data[8 + j] - c1 * Data[24 + j] + c7 * Data[40 + j] + c3 * Data[56 + j]
			local k42 = c7 * Data[8 + j] - c5 * Data[24 + j] + c3 * Data[40 + j] - c1 * Data[56 + j]
			Data[j] = k11 + k12
			Data[8 + j] = k21 + k22
			Data[16 + j] = k31 + k32
			Data[24 + j] = k41 + k42
			Data[56 + j] = k11 - k12
			Data[48 + j] = k21 - k22
			Data[40 + j] = k31 - k32
			Data[32 + j] = k41 - k42
		end
		for i = 0, 56, 8 do
			local k11 = (Data[i + 1] + Data[i + 5]) * c4 + c2 * Data[i + 3] + c6 * Data[i + 7]
			local k21 = (Data[i + 1] - Data[i + 5]) * c4 + c6 * Data[i + 3] - c2 * Data[i + 7]
			local k31 = (Data[i + 1] - Data[i + 5]) * c4 - c6 * Data[i + 3] + c2 * Data[i + 7]
			local k41 = (Data[i + 1] + Data[i + 5]) * c4 - c2 * Data[i + 3] - c6 * Data[i + 7]
			local k12 = c1 * Data[i + 2] + c3 * Data[i + 4] + c5 * Data[i + 6] + c7 * Data[i + 8]
			local k22 = c3 * Data[i + 2] - c7 * Data[i + 4] - c1 * Data[i + 6] - c5 * Data[i + 8]
			local k32 = c5 * Data[i + 2] - c1 * Data[i + 4] + c7 * Data[i + 6] + c3 * Data[i + 8]
			local k42 = c7 * Data[i + 2] - c5 * Data[i + 4] + c3 * Data[i + 6] - c1 * Data[i + 8]
			Data[i + 1] = k11 + k12
			Data[i + 2] = k21 + k22
			Data[i + 3] = k31 + k32
			Data[i + 4] = k41 + k42
			Data[i + 8] = k11 - k12
			Data[i + 7] = k21 - k22
			Data[i + 6] = k31 - k32
			Data[i + 5] = k41 - k42
		end
	end
	return IDCT
end

modules["modules.standard.jpeg"] = function()
	local Buffer = drequire("modules.standard.jpeg.BitBuffer")
	local HuffmanTree = drequire("modules.standard.jpeg.HuffmanTree")
	local IDCT = drequire("modules.standard.jpeg.IDCT")
	local SOI = 0xD8
	local EOI = 0xD9
	local SOF0 = 0xC0
	local SOF1 = 0xC1
	local SOF2 = 0xC2
	local SOF3 = 0xC3
	local DHT = 0xC4
	local DQT = 0xDB
	local DAC = 0xCC
	local DRI = 0xDD
	local SOS = 0xDA
	local DNL = 0xDC
	local RSTnMin = 0xD0
	local RSTnMax = 0xD8
	local APPn = 0xE0
	local Comment = 0xFE
	local JFIFHeader = 0xE0
	local ZigZag = {
		1, 2, 6, 7, 15, 16, 28, 29,
		3, 5, 8, 14, 17, 27, 30, 43,
		4, 9, 13, 18, 26, 31, 42, 44,
		10, 12, 19, 25, 32, 41, 45, 54,
		11, 20, 24, 33, 40, 46, 53, 55,
		21, 23, 34, 39, 47, 52, 56, 61,
		22, 35, 38, 48, 51, 57, 60, 62,
		36, 37, 49, 50, 58, 59, 63, 64
	}
	function YCbCrToRGB(ImageInfo)
		local Pixels = ImageInfo.Pixels
		local Offset = ImageInfo.SamplePrecision > 0 and bit32.lshift(1, (ImageInfo.SamplePrecision - 1)) or 0
		local Max = Offset * 2 - 1
		local function Clamp(x)
			if (x > Max) then return Max end
			if (x < 0) then return 0 end
			return x
		end
		local Index = 1
		for i = 1, ImageInfo.Y, 1 do
			for j = 1, ImageInfo.X, 1 do
				local y = Pixels[1][Index]
				local Cb = Pixels[2][Index] - Offset
				local Cr = Pixels[3][Index] - Offset
				local R = Clamp(y + 1.402 * Cr)
				local G = Clamp(y - 0.34414 * Cb - 0.71414 * Cr)
				local B = Clamp(y + 1.772 * Cb)
				Pixels[1][Index] = math.floor(R + 0.5)
				Pixels[2][Index] = math.floor(G + 0.5)
				Pixels[3][Index] = math.floor(B + 0.5)
				Index = Index + 1
			end
		end
	end
	function ReadQuantizationTables(Buff, ImageInfo)
		local Length = Buff:ReadBytes(2) - 2
		while (Length > 0) do
			local Precision = Buff:ReadBits(4) == 0 and 1 or 2
			local Tq = Buff:ReadBits(4)
			local QuantizationTable = {}
			Length = Length - 1
			for v = 1, 64, 1 do QuantizationTable[v] = Buff:ReadBytes(Precision) end
			Length = Length - Precision * 64
			ImageInfo.QuantizationTables[Tq + 1] = QuantizationTable
		end
	end
	function ReadHuffmanTable(Buff, ImageInfo)
		local Length = Buff:ReadBytes(2) - 2
		while (Length > 0) do
			local TableClass = Buff:ReadBits(4)
			local Dest = Buff:ReadBits(4)
			local CodeLengths = {}
			local GeneratedHuffmanCodes = HuffmanTree.New()
			local CurrentCode = 0
			for i = 1, 16, 1 do CodeLengths[i] = Buff:ReadBytes(1) end
			Length = Length - 17
			for i = 1, 16, 1 do
				for j = 1, CodeLengths[i], 1 do
					local Value = Buff:ReadBytes(1)
					GeneratedHuffmanCodes:AddCode(CurrentCode, i, Value)
					CurrentCode = CurrentCode + 1
				end
				Length = Length - CodeLengths[i]
				CurrentCode = bit32.lshift(CurrentCode, 1)
			end
			if (TableClass == 1) then
				ImageInfo.ACHuffmanCodes[Dest + 1] = GeneratedHuffmanCodes
			else
				ImageInfo.DCHuffmanCodes[Dest + 1] = GeneratedHuffmanCodes
			end
		end
	end
	function ReadJFIFHeader(Buff)
		local Length = Buff:ReadBytes(2)
		local Identfier = Buff:ReadBytes(5)
		if (Identfier ~= 0x4A46494600) then
			Buff:ReadBytes(Length - 7)
			return
		end
		local Version = Buff:ReadBytes(2)
		local Density = Buff:ReadBytes(1)
		local XDensity = Buff:ReadBytes(2)
		local YDensity = Buff:ReadBytes(2)
		local XThumbnail = Buff:ReadBytes(1)
		local YThumbnail = Buff:ReadBytes(1)
		Buff:ReadBytes(XThumbnail * YThumbnail)
	end
	function ReadFrame(Buff, ImageInfo)
		local Length = Buff:ReadBytes(2)
		local Precision = Buff:ReadBytes(1)
		ImageInfo.SamplePrecision = Precision
		ImageInfo.Y = Buff:ReadBytes(2)
		ImageInfo.X = Buff:ReadBytes(2)
		ImageInfo.HMax = 1
		ImageInfo.VMax = 1
		local ComponantsInFrame = Buff:ReadBytes(1)
		for i = 1, ComponantsInFrame, 1 do
			local Identifier = Buff:ReadBytes(1)
			local Componant = {
				HorizontalSamplingFactor = Buff:ReadBits(4),
				VerticalSamplingFactor = Buff:ReadBits(4),
				QuantizationTableDestination = Buff:ReadBytes(1)
			}
			if (Componant.HorizontalSamplingFactor > ImageInfo.HMax) then ImageInfo.HMax = Componant.HorizontalSamplingFactor end
			if (Componant.VerticalSamplingFactor > ImageInfo.VMax) then ImageInfo.VMax = Componant.VerticalSamplingFactor end
			ImageInfo.ComponantsInfo[Identifier] = Componant
			ImageInfo.Pixels[i] = {}
		end
		for p, c in pairs(ImageInfo.ComponantsInfo) do
			local BlocksXDim = math.ceil(math.ceil(ImageInfo.X / 8) * (c.HorizontalSamplingFactor / ImageInfo.HMax))
			local BlocksYDim = math.ceil(math.ceil(ImageInfo.Y / 8) * (c.VerticalSamplingFactor / ImageInfo.VMax))
			ImageInfo.Blocks[p] = {}
			ImageInfo.Blocks[p].X = BlocksXDim
			ImageInfo.Blocks[p].Y = BlocksYDim
			local NumComponantBlocks = BlocksXDim * BlocksYDim
			for i = 1, NumComponantBlocks, 1 do
				local Block = {}
				for v = 1, 64, 1 do Block[v] = 0 end
				ImageInfo.Blocks[p][i] = Block
			end
		end
		print("Size:", ImageInfo.X, ImageInfo.Y, ComponantsInFrame)
	end
	function IndexHuffmanTree(Tree, Buff)
		local Current = Tree.Root
		while (Current.Value == nil) do Current = Current[Buff:ReadBit()] end
		return Current.Value
	end
	function Extend(V, T)
		if (T == 0) then return 0 end
		return V < bit32.lshift(1, (T - 1)) and V - bit32.lshift(1, T) + 1 or V
	end
	function ScanDimensions(ComponantsInScan, ComponantParameters, ImageInfo)
		local ScanHMax = 1
		local ScanVMax = 1
		for i = 1, ComponantsInScan, 1 do
			local ComponantParams = ComponantParameters[1]
			local ComponantInfo = ImageInfo.ComponantsInfo[ComponantParams.ScanComponantIndex]
			if (ComponantInfo.HorizontalSamplingFactor > ScanHMax) then ScanHMax = ComponantInfo.HorizontalSamplingFactor end
			if (ComponantInfo.VerticalSamplingFactor > ScanVMax) then ScanVMax = ComponantInfo.VerticalSamplingFactor end
		end
		local MCUXDim = math.ceil(ImageInfo.X / (8 * ScanHMax))
		local MCUYDim = math.ceil(ImageInfo.Y / (8 * ScanVMax))
		local TotalMCUs
		if (ComponantsInScan > 1) then
			TotalMCUs = MCUXDim * MCUYDim
		else
			local CInfo = ImageInfo.ComponantsInfo[ComponantParameters[1].ScanComponantIndex]
			TotalMCUs = math.max(CInfo.HorizontalSamplingFactor, math.ceil(math.ceil(ImageInfo.X * CInfo.HorizontalSamplingFactor / ImageInfo.HMax) / 8)) *
				math.max(CInfo.VerticalSamplingFactor, math.ceil(math.ceil(ImageInfo.Y * CInfo.VerticalSamplingFactor / ImageInfo.VMax) / 8))
		end
		return MCUXDim, TotalMCUs
	end
	function ReadSpectralScan(Buff, Ss, Se, Al, Ah, ComponantsInScan, ComponantParameters, ImageInfo)
		local MCUXDim, TotalMCUs = ScanDimensions(ComponantsInScan, ComponantParameters, ImageInfo)
		local RestartInterval = ImageInfo.RestartInterval
		local PreviousDCCoefficients = {}
		local EndOfBandRun = 0
		for i = 1, ComponantsInScan, 1 do PreviousDCCoefficients[i] = 0 end
		for MCU = 1, TotalMCUs, 1 do
			for i = 1, ComponantsInScan, 1 do
				local ComponantParams = ComponantParameters[i]
				local ComponantInfo = ImageInfo.ComponantsInfo[ComponantParams.ScanComponantIndex]
				local ACHuffmanTree = ImageInfo.ACHuffmanCodes[ComponantParams.ACTableIndex + 1]
				local DCHuffmanTree = ImageInfo.DCHuffmanCodes[ComponantParams.DCTableIndex + 1]
				local NumComponantBlocks = ComponantsInScan > 1 and ComponantInfo.HorizontalSamplingFactor * ComponantInfo.VerticalSamplingFactor or 1
				for c = 1, NumComponantBlocks, 1 do
					if (EndOfBandRun > 0 and EndOfBandRun - (NumComponantBlocks - c + 1) >= 0) then
						EndOfBandRun = EndOfBandRun - (NumComponantBlocks - c + 1)
						break
					else
						c = c + EndOfBandRun
						EndOfBandRun = 0
					end
					local BlockData
					local K = Ss + 1
					local BlocksXDim = ImageInfo.Blocks[ComponantParams.ScanComponantIndex].X
					local BlocksYDim = ImageInfo.Blocks[ComponantParams.ScanComponantIndex].Y
					if (ComponantsInScan > 1) then
						local MCUYIndex = (MCU-1) // MCUXDim
						local MCUXIndex = (MCU-1) - MCUYIndex * MCUXDim
						local BlockY = MCUYIndex * ComponantInfo.VerticalSamplingFactor + (c-1) // ComponantInfo.HorizontalSamplingFactor
						local BlockX = MCUXIndex * ComponantInfo.HorizontalSamplingFactor + ((c-1) % ComponantInfo.HorizontalSamplingFactor) + 1
						if (BlockX <= BlocksXDim and BlockY <= BlocksYDim) then
							BlockData = ImageInfo.Blocks[ComponantParams.ScanComponantIndex][BlockY * BlocksXDim + BlockX]
						end
					else
						local MCUYIndex = (MCU-1) // BlocksXDim
						local MCUXIndex = (MCU-1) - MCUYIndex * BlocksXDim
						if (MCUXIndex <= BlocksXDim and MCUYIndex <= BlocksYDim) then
							BlockData = ImageInfo.Blocks[ComponantParams.ScanComponantIndex][MCU]
						end
					end
					if (BlockData == nil) then
						BlockData = {}
						for l = 1, 64, 1 do BlockData[l] = 0 end
					end
					if (Ss == 0) then
						local T = IndexHuffmanTree(DCHuffmanTree, Buff)
						local DIFF = Extend(Buff:ReadBits(T), T) + PreviousDCCoefficients[i]
						PreviousDCCoefficients[i] = DIFF
						BlockData[K] = BlockData[K] + DIFF * bit32.lshift(1, Al)
						K = K + 1
					end
					while (K <= Se + 1) do
						local RS = IndexHuffmanTree(ACHuffmanTree, Buff)
						local LowerNibble = bit32.band(RS, 0xF)
						local HigherNibble = bit32.rshift(RS, 4)
						if (LowerNibble == 0) then
							if (HigherNibble == 15) then
								K = K + 16
							else
								EndOfBandRun = bit32.lshift(1, HigherNibble) + Buff:ReadBits(HigherNibble) - 1
								break
							end
						else
							K = K + HigherNibble
							BlockData[K] = BlockData[K] + Extend(Buff:ReadBits(LowerNibble), LowerNibble) * bit32.lshift(1, Al)
							K = K + 1
						end
					end
				end
			end
			if (RestartInterval ~= 0 and MCU % RestartInterval == 0 and MCU ~= TotalMCUs) then
				Buff:Align()
				local ExpextedMarker = 0xFF00 + RSTnMin + (((MCU - RestartInterval) // RestartInterval) % 8)
				local Marker = Buff:ReadBytes(2)
				if (Marker ~= ExpextedMarker) then
					print("Restart Marker error, got marker", Marker, "expected", ExpextedMarker)
					return
				end
				EndOfBandRun = 0
				for i = 1, ComponantsInScan, 1 do PreviousDCCoefficients[i] = 0 end
			end
		end
	end
	function ReadRefinementScan(Buff, Ss, Se, Al, Ah, ComponantsInScan, ComponantParameters, ImageInfo)
		local EndOfBandRun = 0
		local RestartInterval = ImageInfo.RestartInterval
		local Positive = bit32.lshift(1, Al)
		local Negative = -1 * Positive
		local MCUXDim, TotalMCUs = ScanDimensions(ComponantsInScan, ComponantParameters, ImageInfo)
		for MCU = 1, TotalMCUs, 1 do
			for i = 1, ComponantsInScan, 1 do
				local ComponantParams = ComponantParameters[i]
				local ComponantInfo = ImageInfo.ComponantsInfo[ComponantParams.ScanComponantIndex]
				local ACHuffmanTree = ImageInfo.ACHuffmanCodes[ComponantParams.ACTableIndex + 1]
				local NumComponantBlocks = ComponantsInScan > 1 and ComponantInfo.HorizontalSamplingFactor * ComponantInfo.VerticalSamplingFactor or 1
				for c = 1, NumComponantBlocks, 1 do
					local BlockData
					local K = Ss + 1
					local BlocksXDim = ImageInfo.Blocks[ComponantParams.ScanComponantIndex].X
					local BlocksYDim = ImageInfo.Blocks[ComponantParams.ScanComponantIndex].Y
					if (ComponantsInScan > 1) then
						local MCUYIndex = (MCU-1) // MCUXDim
						local MCUXIndex = (MCU-1) - MCUYIndex * MCUXDim
						local BlockY = MCUYIndex * ComponantInfo.VerticalSamplingFactor + (c-1) // ComponantInfo.HorizontalSamplingFactor
						local BlockX = MCUXIndex * ComponantInfo.HorizontalSamplingFactor + ((c-1) % ComponantInfo.HorizontalSamplingFactor) + 1
						if (BlockX <= BlocksXDim and BlockY <= BlocksYDim) then
							BlockData = ImageInfo.Blocks[ComponantParams.ScanComponantIndex][BlockY * BlocksXDim + BlockX]
						end
					else
						local MCUYIndex = (MCU-1) // BlocksXDim
						local MCUXIndex = (MCU-1) - MCUYIndex * BlocksXDim
						if (MCUXIndex <= BlocksXDim and MCUYIndex <= BlocksYDim) then
							BlockData = ImageInfo.Blocks[ComponantParams.ScanComponantIndex][MCU]
						end
					end
					if (BlockData == nil) then
						BlockData = {}
						for l = 1, 64, 1 do BlockData[l] = 0 end
					end
					if (Ss == 0 and EndOfBandRun == 0) then
						local Bit = Buff:ReadBit()
						if (BlockData[K] == 0) then
							BlockData[K] = (Bit == 0 and Negative or Positive)
						else
							BlockData[K] = BlockData[K] + (BlockData[K] < 0 and Negative or Positive)
						end
						K = K + 1
						if (Se ~= 0) then error("invalid refinement scan, DC and AC coeffecients are mixed") end
					end
					while (K <= Se + 1 and EndOfBandRun == 0) do
						local RS = IndexHuffmanTree(ACHuffmanTree, Buff)
						local LowerNibble = bit32.band(RS, 0xF)
						local HigherNibble = bit32.rshift(RS, 4)
						if (LowerNibble == 0) then
							if (HigherNibble == 15) then
								local Skip = 16
								while (Skip > 0 and K <= Se+1) do
									if (BlockData[K] ~= 0) then
										BlockData[K] = BlockData[K] + Buff:ReadBit() * (BlockData[K] < 0 and Negative or Positive)
									else
										Skip = Skip - 1
									end
									K = K + 1
								end
							else
								EndOfBandRun = bit32.lshift(1, HigherNibble) + Buff:ReadBits(HigherNibble)
								break
							end
						else
							local Skip = HigherNibble
							local Sign = Buff:ReadBits(LowerNibble) == 1 and 1 or -1
							while ((Skip > 0 or BlockData[K] ~= 0) and K <= Se+1) do
								if (BlockData[K] ~= 0) then
									BlockData[K] = BlockData[K] + Buff:ReadBit() * (BlockData[K] < 0 and Negative or Positive)
								else
									Skip = Skip - 1
								end
								K = K + 1
							end
							if (K > Se + 1) then break end
							BlockData[K] = BlockData[K] + Sign * bit32.lshift(1, Al)
							K = K + 1
						end
					end
					if (EndOfBandRun > 0) then
						while (K <= Se + 1) do
							if (BlockData[K] ~= 0) then
								BlockData[K] = BlockData[K] + bit32.lshift(Buff:ReadBit(), Al) * (BlockData[K] < 0 and -1 or 1)
							end
							K = K + 1
						end
						EndOfBandRun = EndOfBandRun - 1
					end
				end
			end
			if (ImageInfo.RestartInterval ~= 0 and MCU % ImageInfo.RestartInterval == 0 and MCU ~= TotalMCUs) then
				Buff:Align()
				local ExpextedMarker = 0xFF00 + RSTnMin + (((MCU - RestartInterval) // RestartInterval) % 8)
				local Marker = Buff:ReadBytes(2)
				if (Marker ~= ExpextedMarker) then
					print("Restart Marker error, got marker", Marker, "expected", ExpextedMarker)
					return
				end
				EndOfBandRun = 0
			end
		end
	end
	function ReadScan(Buff, ImageInfo)
		local Length = Buff:ReadBytes(2)
		local ComponantsInScan = Buff:ReadBytes(1)
		local ComponantParameters = {}
		for i = 1, ComponantsInScan, 1 do
			local Parameters = {
				ScanComponantIndex = Buff:ReadBytes(1),
				DCTableIndex = Buff:ReadBits(4),
				ACTableIndex = Buff:ReadBits(4)
			}
			ComponantParameters[i] = Parameters
		end
		local Ss = Buff:ReadBytes(1)
		local Se = Buff:ReadBytes(1)
		local Ah = Buff:ReadBits(4)
		local Al = Buff:ReadBits(4)
		if (Ah == 0) then
			ReadSpectralScan(Buff, Ss, Se, Al, Ah, ComponantsInScan, ComponantParameters, ImageInfo)
		else
			ReadRefinementScan(Buff, Ss, Se, Al, Ah, ComponantsInScan, ComponantParameters, ImageInfo)
		end
		task.wait()
	end
	function ReadRestartInterval(Buff, ImageInfo)
		local Length = Buff:ReadBytes(2)
		ImageInfo.RestartInterval = Buff:ReadBytes(2)
	end
	function ReadDNL(Buff)
		local Length = Buff:ReadBytes(2)
		local NumLines = Buff:ReadBytes(2)
	end
	function InterpretMarker(Buff, ImageInfo)
		local Marker = Buff:ReadBytes(1)
		if (Marker == DQT) then
			ReadQuantizationTables(Buff, ImageInfo)
		elseif (Marker == DHT) then
			ReadHuffmanTable(Buff, ImageInfo)
		elseif (Marker == JFIFHeader) then
			ReadJFIFHeader(Buff)
		elseif (Marker == SOF0 or Marker == SOF1 or Marker == SOF2) then
			ReadFrame(Buff, ImageInfo)
		elseif (Marker == SOS) then
			ReadScan(Buff, ImageInfo)
			Buff:Align()
		elseif (Marker == DRI) then
			ReadRestartInterval(Buff, ImageInfo)
		elseif (Marker == EOI) then
			return -1
		elseif (Marker == DAC) then
			error("Arithmetic encoding is not supported")
		elseif (Marker == DNL) then
			ReadDNL(Buff)
			error("DNL currently unsupported")
		elseif (Marker ~= 0) then
			local Len = Buff:ReadBytes(2) - 2
			if (SOF2 < Marker and Marker <= 0xCF) then error("Unsupported frame:", Marker) end
			Buff:ReadBytes(Len)
		end
	end
	function TransformBlocks(ImageInfo)
		local Blocks = ImageInfo.Blocks
		local Pixels = ImageInfo.Pixels
		local X = ImageInfo.X
		local Y = ImageInfo.Y
		for c, info in pairs(ImageInfo.ComponantsInfo) do
			local QuantizationTable = ImageInfo.QuantizationTables[info.QuantizationTableDestination+1]
			local XScale = ImageInfo.HMax // info.HorizontalSamplingFactor
			local YScale = ImageInfo.VMax // info.VerticalSamplingFactor
			local SubImageX = XScale * 8
			local SubImageY = YScale * 8
			for yb = 1, Blocks[c].Y, 1 do
				for xb = 1, Blocks[c].X, 1 do
					local BlockIndex = (yb - 1) * Blocks[c].X + xb
					local DecodedBlock = Blocks[c][BlockIndex]
					local Block = {}
					for v = 1, 64, 1 do Block[v] = DecodedBlock[ZigZag[v]] * QuantizationTable[ZigZag[v]] end
					IDCT(Block)
					local Offset = ImageInfo.SamplePrecision > 0 and bit32.lshift(1, (ImageInfo.SamplePrecision - 1)) or 0
					for v = 1, 64, 1 do Block[v] = Block[v] + Offset end
					local HorizontalEdge = math.min(SubImageY, (Y - ((yb - 1) * SubImageY)))
					local VerticalEdge = math.min(SubImageX, (X - ((xb - 1) * SubImageX)))
					local ImageYIndex = (yb - 1) * SubImageY * X
					local ImageXIndex = (xb - 1) * SubImageX
					for y = 1, HorizontalEdge, 1 do
						local BlockYIndex = (y - 1) // YScale
						for x = 1, VerticalEdge, 1 do
							local BlockXIndex = (x - 1) // XScale
							Pixels[c][ImageYIndex + ImageXIndex + 1] = Block[BlockYIndex * 8 + BlockXIndex + 1]
							ImageXIndex = ImageXIndex + 1
						end
						ImageXIndex = ImageXIndex - VerticalEdge
						ImageYIndex = ImageYIndex + X
					end
				end
			end
		end
	end
	function DecodeJpeg(BString)
		local Buff = Buffer.New(BString)
		if (Buff:ReadBytes(2) ~= 0xFF00 + SOI) then print("inavlid jpg file") return end
		local ImageInfo = {
			X = 0, Y = 0, Pixels = {},
			QuantizationTables = {{}, {}, {}, {}},
			DCHuffmanCodes = {{}, {}, {}, {}},
			ACHuffmanCodes = {{}, {}, {}, {}},
			ComponantsInfo = {}, HMax = 0, VMax = 0,
			SamplePrecision = 0, RestartInterval = 0, Blocks = {}
		}
		while (not Buff:IsEmpty()) do
			local Byte = Buff:ReadBytes(1)
			if (Byte == 0xFF) then
				local R = InterpretMarker(Buff, ImageInfo)
				if (R == -1) then break end
			end
		end
		TransformBlocks(ImageInfo)
		YCbCrToRGB(ImageInfo)
		ImageInfo.Blocks = nil
		return ImageInfo
	end
	return {decode=DecodeJpeg}
end

modules["modules.standard.universal_image_loader"] = function()
	local PNG = drequire("modules.standard.png")
	local JPEG = drequire("modules.standard.jpeg")
	local UniversalImage = {}
	UniversalImage.__index = UniversalImage
	local function createPNGWrapper(pngImage)
		local wrapper = { Width = pngImage.Width, Height = pngImage.Height, _type = "PNG", _pngImage = pngImage }
		function wrapper:GetPixel(x, y)
			local color, alpha = self._pngImage:GetPixel(x, y)
			return color, (alpha or 255) / 255
		end
		return setmetatable(wrapper, UniversalImage)
	end
	local function createJPEGWrapper(jpegImage)
		local wrapper = { Width = jpegImage.X, Height = jpegImage.Y, _type = "JPEG", _jpegImage = jpegImage }
		function wrapper:GetPixel(x, y)
			local index = (y - 1) * self.Width + x
			local r = self._jpegImage.Pixels[1][index] or 0
			local g = self._jpegImage.Pixels[2][index] or 0
			local b = self._jpegImage.Pixels[3][index] or 0
			local color = Color3.fromRGB(r, g, b)
			return color, 1
		end
		return setmetatable(wrapper, UniversalImage)
	end
	function UniversalImage.load(fileData, formatHint)
		local isPNG = string.sub(fileData, 1, 8) == "\137PNG\r\n\26\n"
		local isJPEG = string.sub(fileData, 1, 2) == "\255\216"
		if not isPNG and not isJPEG then
			if formatHint == "PNG" then isPNG = true
			elseif formatHint == "JPEG" or formatHint == "JPG" then isJPEG = true
			else error("UniversalImageLoader: Cannot detect image format", 2) end
		end
		if isPNG then
			local pngImage = PNG.new(fileData)
			return createPNGWrapper(pngImage)
		elseif isJPEG then
			local jpegImage = JPEG.decode(fileData)
			return createJPEGWrapper(jpegImage)
		else
			error("UniversalImageLoader: Unsupported image format", 2)
		end
	end
	return UniversalImage
end

modules["modules.drawme.canvas"] = function()
	local Players = game:GetService("Players")
	local canvas = {}
	canvas.get_canvas_from_gc = function()
		if not (getgc and debug and debug.getupvalues and getfenv) then return nil end
		for i, func in pairs(getgc()) do
			if type(func) == "function" then
				local success, fenv = pcall(getfenv, func)
				if success and fenv then
					local scriptRef = rawget(fenv, "script")
					if scriptRef and tostring(scriptRef) == "DM_Drawing" then
						local upvalues = debug.getupvalues(func)
						for index, upval in ipairs(upvalues) do
							if type(upval) == "table" and rawget(upval, "Internal") and upval.Internal.RenderEditableImage then
								return upval.Internal.RenderEditableImage.EditableImage
							end
						end
					end
				end
			end
		end
		return nil
	end
	canvas.get_canvas_from_instance = function()
		local localPlayer = Players.LocalPlayer
		if not localPlayer then return nil end
		local playerGui = localPlayer:FindFirstChild("PlayerGui")
		if not playerGui then return nil end
		local container = playerGui:FindFirstChild("ScreenGui")
			and playerGui.ScreenGui:FindFirstChild("DrawingCanvasGuis")
		local searchRoot = container or playerGui
		for _, v in ipairs(searchRoot:GetDescendants()) do
			if v:IsA("ImageLabel") and v.Name == "RenderImageLabel" then
				if v.ImageContent and v.ImageContent.SourceType == Enum.ContentSourceType.Object then
					local editableImage = v.ImageContent.Object
					if editableImage and editableImage:IsA("EditableImage") then
						return editableImage
					end
				end
			end
		end
		return nil
	end
	canvas.get_canvas = function()
		local result = nil
		if type(getgc) == "function" then result = canvas.get_canvas_from_gc() end
		if not result then result = canvas.get_canvas_from_instance() end
		return result
	end
	return canvas
end

local function http_get(url)
	local request_func = (syn and syn.request) or (http and http.request) or http_request or (fluxus and fluxus.request) or request
	if request_func then
		local response = request_func({Url = url, Method = "GET"})
		if response.StatusCode == 200 then return response.Body end
	else
		return game:HttpGet(url)
	end
	return nil
end

local function validate_image_data(data)
	if not data or #data < 4 then return false, "Empty or too small" end
	if data:sub(1, 8) == "\137PNG\r\n\26\n" then return true, "PNG" end
	if data:sub(1, 3) == "\255\216\255" then return true, "JPG" end
	return false, "Unknown Header"
end

local image_loader = drequire("modules.standard.universal_image_loader")
local canvas_mod   = drequire("modules.drawme.canvas")

local function log(msg, isWarn)
	local text = string.format("[auto draw]: %s", msg)
	if isWarn then warn(text) else print(text) end
end

local function draw_from_url(url)
	if not url or url == "" then
		log("url is empty", true)
		return
	end

	local targetImage = canvas_mod.get_canvas()
	if not targetImage then
		log("canvas not found", true)
		return
	end

	log("fetching image...")
	local success, result = pcall(function() return http_get(url) end)
	if not success or not result then
		log("http request failed", true)
		return
	end

	local isValid, fileType = validate_image_data(result)
	if not isValid then
		log("invalid image data: " .. tostring(fileType), true)
		return
	end

	if fileType ~= "PNG" and fileType ~= "JPG" then
		log("unsupported format: " .. tostring(fileType), true)
		return
	end

	local canvasSize = targetImage.Size

	setthreadidentity(8)
	log("parsing " .. fileType .. "...")

	local image = image_loader.load(result, fileType)
	local srcWidth, srcHeight = image.Width, image.Height

	log(string.format("resizing (%dx%d) -> canvas (%dx%d)", srcWidth, srcHeight, canvasSize.X, canvasSize.Y))

	local dstWidth  = canvasSize.X
	local dstHeight = canvasSize.Y
	local bufferSize = dstWidth * dstHeight * 4
	local pixelBuffer = buffer.create(bufferSize)
	local ratioX = srcWidth / dstWidth
	local ratioY = srcHeight / dstHeight

	log("decoding and scaling pixels...")

	local pointer = 0
	for y = 1, dstHeight do
		local sampleY = math.floor((y - 1) * ratioY) + 1
		if sampleY > srcHeight then sampleY = srcHeight end
		for x = 1, dstWidth do
			local sampleX = math.floor((x - 1) * ratioX) + 1
			if sampleX > srcWidth then sampleX = srcWidth end
			local color, alpha = image:GetPixel(sampleX, sampleY)
			local aVal = alpha or 1
			buffer.writeu8(pixelBuffer, pointer,     math.floor(color.R * 255))
			buffer.writeu8(pixelBuffer, pointer + 1, math.floor(color.G * 255))
			buffer.writeu8(pixelBuffer, pointer + 2, math.floor(color.B * 255))
			buffer.writeu8(pixelBuffer, pointer + 3, math.floor(aVal * 255))
			pointer = pointer + 4
		end
	end

	log("writing to canvas...")
	local writeSuccess, writeErr = pcall(function()
		targetImage:WritePixelsBuffer(Vector2.zero, canvasSize, pixelBuffer)
	end)

	if not writeSuccess then
		log("write error: " .. tostring(writeErr), true)
	else
		log("done.")
	end
end


return draw_from_url

]=]

    local function ensureDrawFn()
        if drawFromUrlFn then return drawFromUrlFn end
        local loader = loadstring or rawget(_G, "load")
        if type(loader) ~= "function" then
            warn("V0ID: loadstring not available for Draw")
            return nil
        end
        local ok, fn = pcall(loader, DRAW_PAYLOAD)
        if not ok or type(fn) ~= "function" then
            warn("V0ID: Draw payload compile failed — " .. tostring(fn))
            return nil
        end
        local ok2, result = pcall(fn)
        if not ok2 or type(result) ~= "function" then
            warn("V0ID: Draw payload run failed — " .. tostring(result))
            return nil
        end
        drawFromUrlFn = result
        return drawFromUrlFn
    end

    -- Top right: Image URL + Draw button
    local urlLabel = Instance.new("TextLabel")
    urlLabel.Size = UDim2.new(0, 220, 0, 16)
    urlLabel.Position = UDim2.new(0, 250, 0, 8)
    urlLabel.BackgroundTransparency = 1
    urlLabel.Text = "Image URL"
    urlLabel.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    urlLabel.Font = Enum.Font.GothamBold
    urlLabel.TextSize = 12
    urlLabel.TextXAlignment = Enum.TextXAlignment.Left
    urlLabel.Parent = CatTroll
    registerTheme(urlLabel, "TextColor3", "Text1")

    local urlBox = Instance.new("TextBox")
    urlBox.Name = "V0ID_DrawUrl"
    urlBox.Size = UDim2.new(0, 220, 0, 26)
    urlBox.Position = UDim2.new(0, 250, 0, 26)
    urlBox.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    urlBox.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    urlBox.PlaceholderText = "https://example.com/image.png"
    urlBox.PlaceholderColor3 = Color3.fromRGB(140, 140, 140)
    urlBox.Text = ""
    urlBox.Font = Enum.Font.Gotham
    urlBox.TextSize = 12
    urlBox.TextXAlignment = Enum.TextXAlignment.Left
    urlBox.ClearTextOnFocus = false
    urlBox.BorderSizePixel = 0
    urlBox.ClipsDescendants = true
    urlBox.Parent = CatTroll
    addCorner(urlBox, UDim.new(0, 6))
    registerTheme(urlBox, "BackgroundColor3", "Shade3")
    registerTheme(urlBox, "TextColor3", "Text1")
    local urlPad = Instance.new("UIPadding")
    urlPad.PaddingLeft = UDim.new(0, 8)
    urlPad.PaddingRight = UDim.new(0, 8)
    urlPad.Parent = urlBox
    urlBox:GetPropertyChangedSignal("Text"):Connect(function()
        drawUrl = urlBox.Text
    end)
    urlBox.FocusLost:Connect(function()
        drawUrl = urlBox.Text
    end)

    local drawBtn = createButton(CatTroll, "Draw", 250, 58, function()
        task.spawn(function()
            local url = tostring(urlBox.Text or drawUrl or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if url == "" then
                warn("V0ID: Enter an image URL first")
                return
            end
            drawUrl = url
            local fn = ensureDrawFn()
            if not fn then return end
            local ok, err = pcall(fn, url)
            if not ok then
                warn("V0ID: Draw failed — " .. tostring(err))
            end
        end)
    end, 220, 26)

    table.insert(searchRegistry, {
        name = "Draw URL",
        object = urlBox,
        category = CatTroll,
        origPos = urlBox.Position,
    })
    table.insert(searchRegistry, {
        name = "Draw",
        object = drawBtn or urlBox,
        category = CatTroll,
        origPos = UDim2.new(0, 250, 0, 58),
    })
end


end

-- CAR CRASH / related subplaces only
local function setupAbuseCar()
local CAR_CRASH_PLACES = {
    [18999790816] = true,
    [90950228931932] = true,
    [104572826322337] = true,
    [123251655592716] = true,
    [139261144820064] = true,
    [18990946175] = true,
    [16692928771] = true,
    [121089177002210] = true,
    [138449116406095] = true,
    [19001726324] = true,
    [105150979087646] = true,
    [19003137395] = true,
    [119779087279077] = true,
    [19004214414] = true,
    [16501421966] = true,
}

if CAR_CRASH_PLACES[game.PlaceId] then
    local abuseTarget = nil
    local abusingCar = false
    local abuseConn = nil

    -- Right-top dropdown
    local abuseDrop = Instance.new("TextButton")
    abuseDrop.Size = UDim2.new(0, 180, 0, 20)
    abuseDrop.Position = UDim2.new(0, 8, 0, 136)
    abuseDrop.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    abuseDrop.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    abuseDrop.BorderSizePixel = 0
    abuseDrop.Text = "Select Player"
    abuseDrop.Font = Enum.Font.GothamBold
    abuseDrop.TextSize = 12
    abuseDrop.AutoButtonColor = false
    abuseDrop.Parent = CatTroll
    addCorner(abuseDrop, UDim.new(0, 6))
    registerTheme(abuseDrop, "BackgroundColor3", "Shade3")
    registerTheme(abuseDrop, "TextColor3", "Text1")

    local abuseList = Instance.new("ScrollingFrame")
    abuseList.Size = UDim2.new(0, 210, 0, 100)
    abuseList.Position = UDim2.new(0, 8, 0, 166)
    abuseList.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    abuseList.BorderSizePixel = 0
    abuseList.Visible = false
    abuseList.ZIndex = 20
    abuseList.ScrollBarThickness = 3
    abuseList.ClipsDescendants = true
    abuseList.Parent = CatTroll
    addCorner(abuseList, UDim.new(0, 8))

    local abuseOpen = false
    local function refreshAbuseList()
        for _, c in ipairs(abuseList:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("UIListLayout") or c:IsA("UIPadding") then
                c:Destroy()
            end
        end
        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 4)
        pad.PaddingRight = UDim.new(0, 4)
        pad.Parent = abuseList
        local lay = Instance.new("UIListLayout")
        lay.Padding = UDim.new(0, 3)
        lay.Parent = abuseList

        local names = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                table.insert(names, p.Name)
            end
        end
        table.sort(names)

        for _, name in ipairs(names) do
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, -4, 0, 24)
            b.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            b.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
            b.BorderSizePixel = 0
            b.Text = "  " .. name
            b.Font = Enum.Font.GothamBold
            b.TextSize = 12
            b.TextXAlignment = Enum.TextXAlignment.Left
            b.ZIndex = 21
            b.AutoButtonColor = false
            b.Parent = abuseList
            addCorner(b, UDim.new(0, 5))
            b.MouseButton1Click:Connect(function()
                abuseTarget = name
                abuseDrop.Text = name
                abuseList.Visible = false
                abuseOpen = false
            end)
        end
        abuseList.CanvasSize = UDim2.new(0, 0, 0, #names * 28 + 8)
    end

    abuseDrop.MouseButton1Click:Connect(function()
        abuseOpen = not abuseOpen
        abuseList.Visible = abuseOpen
        if abuseOpen then refreshAbuseList() end
    end)

    local stopAbuse
    -- Auto-refresh player list every 15 seconds
    task.spawn(function()
        while true do
            task.wait(15)
            if abuseTarget then
                local stillHere = Players:FindFirstChild(abuseTarget)
                if not stillHere then
                    abuseTarget = nil
                    abuseDrop.Text = "Select Player"
                    if abusingCar then
                        stopAbuse()
                    end
                end
            end
            if abuseOpen then
                refreshAbuseList()
            end
        end
    end)

    stopAbuse = function()
        abusingCar = false
        if abuseConn then
            abuseConn:Disconnect()
            abuseConn = nil
        end
    end

    local function startAbuse()
        if not abuseTarget then
            warn("V0ID: Select a player first")
            return false
        end
        local target = Players:FindFirstChild(abuseTarget)
        if not target or not target.Character then
            warn("V0ID: Target not found")
            return false
        end
        local tRoot = target.Character:FindFirstChild("HumanoidRootPart")
        local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not tRoot or not myRoot then
            warn("V0ID: Missing HumanoidRootPart")
            return false
        end

        abusingCar = true
        warn("V0ID: Abuse Car ON")

        local vim = game:GetService("VirtualInputManager")
        abuseConn = RunService.Heartbeat:Connect(function()
            if not abusingCar then return end
            local t = Players:FindFirstChild(abuseTarget)
            local tr = t and t.Character and t.Character:FindFirstChild("HumanoidRootPart")
            local mr = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if not tr or not mr then return end
            local mrp, trp = asPart(mr), asPart(tr)
            if mrp and trp then
                mrp.CFrame = trp.CFrame * CFrame.new(0, 0, -5.5) -- a bit more in front
            end
            pcall(function()
                vim:SendKeyEvent(true, Enum.KeyCode.Y, false, game)
                vim:SendKeyEvent(false, Enum.KeyCode.Y, false, game)
            end)
        end)
        return true
    end

    -- Check-style toggle (same as other toggles)
    local abuseToggle
    abuseToggle = createToggle(CatTroll, "Abuse Car", 8, 108, function(s)
        if s then
            local ok = startAbuse()
            if not ok then
                abusingCar = false
                if abuseToggle then abuseToggle.set(false, false) end -- uncheck without re-firing
            end
        else
            stopAbuse()
            warn("V0ID: Abuse Car OFF")
        end
    end)

    table.insert(searchRegistry, {
        name = "Select Player (Abuse)",
        object = abuseDrop,
        category = CatTroll,
        origPos = abuseDrop.Position,
    })
end

end
setupAbuseCar()

-- Populate Other Tab (Adjusted positions cleanly without headers)
createButton(CatOther, "Rejoin", 8, 14, function()
    TeleportService:Teleport(game.PlaceId, LocalPlayer)
end)

createButton(CatOther, "Server Hop", 8, 38, function()
    task.spawn(function()
        local placeId = game.PlaceId
        local currentJobId = game.JobId

        local function httpGet(url)
            -- Try executor HTTP APIs first (most reliable for Roblox API)
            local attempts = {
                function()
                    local synLib = rawget(_G, "syn")
                    if type(synLib) == "table" and synLib.request then
                        local r = synLib.request({Url = url, Method = "GET"})
                        return r and r.Body
                    end
                end,
                function()
                    if request then
                        local r = request({Url = url, Method = "GET"})
                        return r and r.Body
                    end
                end,
                function()
                    if http_request then
                        local r = http_request({Url = url, Method = "GET"})
                        return r and r.Body
                    end
                end,
                function()
                    local flux = rawget(_G, "fluxus")
                    if type(flux) == "table" and flux.request then
                        local r = flux.request({Url = url, Method = "GET"})
                        return r and r.Body
                    end
                end,
                function()
                    if http and http.request then
                        local r = http.request({Url = url, Method = "GET"})
                        return r and r.Body
                    end
                end,
                function()
                    return game:HttpGet(url)
                end,
            }
            for i = 1, #attempts do
                local ok, body = pcall(attempts[i])
                if ok and type(body) == "string" and #body > 0 then
                    return body
                end
            end
            return nil
        end

        local servers = {}
        local cursor = nil
        local pages = 0

        while pages < 8 do
            pages = pages + 1
            -- Simple proven URL (no excludeFullGames — that param can empty results on some games)
            local url = "https://games.roblox.com/v1/games/" .. tostring(placeId) .. "/servers/Public?sortOrder=Asc&limit=100"
            if cursor and cursor ~= "" and cursor ~= "null" then
                url = url .. "&cursor=" .. tostring(cursor)
            end

            local body = httpGet(url)
            if not body then
                if pages == 1 then
                    warn("V0ID: Server Hop — HTTP failed. Does your executor allow HTTP requests?")
                    return
                end
                break
            end

            local ok, data = pcall(function()
                return HttpService:JSONDecode(body)
            end)
            if not ok or type(data) ~= "table" or type(data.data) ~= "table" then
                if pages == 1 then
                    warn("V0ID: Server Hop — bad JSON from Roblox API")
                    return
                end
                break
            end

            for _, server in ipairs(data.data) do
                local id = server.id and tostring(server.id) or nil
                local playing = tonumber(server.playing) or 0
                local maxP = tonumber(server.maxPlayers) or 0
                if id and id ~= tostring(currentJobId) and maxP > 0 and playing < maxP then
                    table.insert(servers, id)
                end
            end

            local nextC = data.nextPageCursor
            if nextC and nextC ~= "" and nextC ~= "null" then
                cursor = nextC
                task.wait(0.25)
            else
                break
            end
        end

        if #servers == 0 then
            -- Fallback: teleport to same place (new random public server)
            warn("V0ID: No other servers listed — trying Teleport to same place...")
            pcall(function()
                TeleportService:Teleport(placeId, LocalPlayer)
            end)
            return
        end

        local targetId = servers[math.random(1, #servers)]
        warn("V0ID: Hopping to server " .. tostring(targetId) .. " (" .. #servers .. " found)")

        local ok, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(placeId, targetId, LocalPlayer)
        end)
        if not ok then
            -- Retry without player arg
            ok, err = pcall(function()
                TeleportService:TeleportToPlaceInstance(placeId, targetId)
            end)
        end
        if not ok then
            warn("V0ID: Teleport failed — " .. tostring(err))
        end
    end)
end)

createButton(CatOther, "Respawn", 8, 62, function()
    local char = LocalPlayer.Character
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hum.Health = 0 end
    end
end)

createToggle(CatOther, "Freecam", 8, 92, function(s)
    freecamActive = s
    setupMobileFreecamControls(s)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if s then
        local rx, ry, _ = Camera.CFrame:ToEulerAnglesYXZ()
        freecamYaw = ry
        freecamPitch = rx
        freecamPos = Camera.CFrame.Position
        Camera.CameraType = Enum.CameraType.Scriptable
        -- Do NOT anchor / PlatformStand — character stays normal (idle/walk)
    else
        Camera.CameraType = Enum.CameraType.Custom
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        -- Ensure character not left frozen if older builds anchored it
        local rp = asPart(root)
        if rp then rp.Anchored = false end
        if hum then
            hum.PlatformStand = false
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
        end
    end
end)

createToggle(CatOther, "Low Graphics", 8, 120, function(s)
    local descendants = Workspace:GetDescendants()
    for i = 1, #descendants do
        local v = descendants[i]
        if v:IsA("BasePart") then
            v.Material = s and Enum.Material.SmoothPlastic or Enum.Material.Plastic
            if s then v.Reflectance = 0 end
        end
    end
end)

createToggle(CatOther, "Anti Fling", 8, 148, function(s)
    S.antiFlingActive = s and true or false
    if not S.antiFlingActive and S._antiFlingSaved then
        for part, orig in pairs(S._antiFlingSaved) do
            if part and part.Parent then
                pcall(function() part.CanCollide = orig end)
            end
        end
        S._antiFlingSaved = {}
    end
end)

createSlider(CatOther, "Freecam Speed", 250, 14, 1, 50, 5, function(v) 
    freecamSpeed = v 
end)

createButton(CatOther, "Dex", 250, 60, function()
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet("https://github.com/AZYsGithub/DexPlusPlus/releases/latest/download/out.lua"))()
        end)
        if not ok then warn("V0ID: Dex failed — " .. tostring(err)) end
    end)
end, 110, 24)

createButton(CatOther, "Audio Logger", 250, 90, function()
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet("https://raw.githubusercontent.com/infyiff/backup/main/audiologger.lua", true))()
        end)
        if not ok then warn("V0ID: Audio Logger failed — " .. tostring(err)) end
    end)
end, 110, 24)

createButton(CatOther, "Remote Spy", 250, 120, function()
    task.spawn(function()
        local ok, err = pcall(function()
            loadstring(game:HttpGet("https://gitlab.com/upio/cobalt/-/releases/permalink/latest/downloads/Cobalt.luau"))()
        end)
        if not ok then warn("V0ID: Remote Spy failed — " .. tostring(err)) end
    end)
end, 110, 24)

-- Populate Settings Tab (Shifted cleanly up without labels)
createButton(CatSettings, "Theme: Dark (Default)", 8, 14, function() applyTheme({8, 8, 8}, {14, 14, 14}, {24, 24, 24}, {255, 255, 255}) end)
createButton(CatSettings, "Theme: Cyber Blue", 8, 42, function() applyTheme({10, 14, 22}, {16, 24, 36}, {28, 40, 58}, {220, 235, 255}) end)
createButton(CatSettings, "Theme: Blood Red", 8, 70, function() applyTheme({14, 8, 8}, {24, 12, 12}, {40, 18, 18}, {255, 230, 230}) end)

createButton(CatSettings, "Text: White", 8, 108, function()
    EngineSettings.Theme.Text1 = {255, 255, 255}
    saveSettings()
    local t1 = themeElements.Text1
    for i = 1, #t1 do
        local data = t1[i]
        data.Object[data.Property] = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    end
end)
createButton(CatSettings, "Text: Yellow", 8, 136, function()
    EngineSettings.Theme.Text1 = {255, 255, 100}
    saveSettings()
    local t1 = themeElements.Text1
    for i = 1, #t1 do
        local data = t1[i]
        data.Object[data.Property] = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    end
end)
createButton(CatSettings, "Text: Green", 8, 164, function()
    EngineSettings.Theme.Text1 = {100, 255, 100}
    saveSettings()
    local t1 = themeElements.Text1
    for i = 1, #t1 do
        local data = t1[i]
        data.Object[data.Property] = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    end
end)

-- Category layout dropdown
do
local layoutDropBtn = Instance.new("TextButton")
layoutDropBtn.Size = UDim2.new(0, 190, 0, 20)
layoutDropBtn.Position = UDim2.new(0, 8, 0, 200)
layoutDropBtn.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
layoutDropBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
layoutDropBtn.BorderSizePixel = 0
layoutDropBtn.Text = "Categories: Left"
layoutDropBtn.Font = Enum.Font.Gotham
layoutDropBtn.TextSize = 10
layoutDropBtn.AutoButtonColor = false
layoutDropBtn.Parent = CatSettings
addCorner(layoutDropBtn, UDim.new(0, 8))
registerTheme(layoutDropBtn, "BackgroundColor3", "Shade3")
registerTheme(layoutDropBtn, "TextColor3", "Text1")

local layoutList = Instance.new("Frame")
layoutList.Size = UDim2.new(0, 230, 0, 64)
layoutList.Position = UDim2.new(0, 8, 0, 230)
layoutList.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
layoutList.BorderSizePixel = 0
layoutList.Visible = false
layoutList.ZIndex = 25
layoutList.Parent = CatSettings
addCorner(layoutList, UDim.new(0, 8))

local layoutListOpen = false
local function addLayoutOption(label, mode, y)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 26)
    b.Position = UDim2.new(0, 4, 0, y)
    b.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    b.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    b.BorderSizePixel = 0
    b.Text = label
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.ZIndex = 26
    b.Parent = layoutList
    addCorner(b, UDim.new(0, 6))
    b.MouseButton1Click:Connect(function()
        applyCategoryLayout(mode)
        layoutDropBtn.Text = "Categories: " .. label
        layoutList.Visible = false
        layoutListOpen = false
    end)
end
addLayoutOption("Left", "Left", 4)
addLayoutOption("Top", "Top", 34)

layoutDropBtn.MouseButton1Click:Connect(function()
    layoutListOpen = not layoutListOpen
    layoutList.Visible = layoutListOpen
end)

table.insert(searchRegistry, {
    name = "Categories Layout",
    object = layoutDropBtn,
    category = CatSettings,
    origPos = layoutDropBtn.Position,
})
end

do
local _menuIconTog = createToggle(CatSettings, "Menu Icon", 8, 272, function(s) 
    icEnabled = s 
    updateFloatingIconVisibility() 
end)
if _menuIconTog and _menuIconTog.set then
    _menuIconTog.set(icEnabled and true or false, false)
end
end
createToggle(CatSettings, "Load Pos Icon", 8, 298, function(s) 
    tpIconEnabled = s 
    updateTpIconVisibility() 
end)
createToggle(CatSettings, "Freecam Icon", 8, 324, function(s) 
    fcIconEnabled = s 
    updateFreecamIconVisibility() 
end)
createToggle(CatSettings, "Wallhop Icon", 8, 350, function(s) 
    whIconEnabled = s 
    updateWallHopIconVisibility() 
end)
createToggle(CatSettings, "Invisible Icon", 8, 376, function(s) 
    invIconEnabled = s 
    updateInvisIconVisibility() 
end)
createToggle(CatSettings, "Fly Icon", 8, 402, function(s) 
    flyIconEnabled = s 
    updateFlyIconVisibility() 
end)
createToggle(CatSettings, "AIM Icon", 8, 428, function(s) 
    aimIconEnabled = s 
    updateAimIconVisibility() 
end)


-- Speed Keybind (visible)
do
    S.speedKeybind = nil
    S.speedKeybindName = nil
    S.listeningForSpeedKey = false

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 100, 0, 22)
    lbl.Position = UDim2.new(0, 250, 0, 208)
    lbl.BackgroundTransparency = 1
    lbl.Text = "Speed Keybind"
    lbl.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = CatSettings
    registerTheme(lbl, "TextColor3", "Text1")

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 80, 0, 24)
    btn.Position = UDim2.new(0, 360, 0, 206)
    btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    btn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    btn.BorderSizePixel = 0
    btn.Text = "None"
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = CatSettings
    addCorner(btn, UDim.new(0, 8))
    registerTheme(btn, "BackgroundColor3", "Shade3")
    registerTheme(btn, "TextColor3", "Text1")
    S._speedKeyBtn = btn

    btn.MouseButton1Click:Connect(function()
        if S.listeningForSpeedKey then
            S.listeningForSpeedKey = false
            btn.Text = S.speedKeybindName or "None"
            btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            return
        end
        S.listeningForLoadPosKey = false
        S.listeningForSpeedKey = true
        btn.Text = "..."
        btn.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
    end)

    btn.MouseButton2Click:Connect(function()
        S.speedKeybind = nil
        S.speedKeybindName = nil
        S.listeningForSpeedKey = false
        btn.Text = "None"
        btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end)
end

-- Load Pos Keybind (visible in Settings — right column)
do
    S.loadPosKeybind = nil
    S.loadPosKeybindName = nil
    S.listeningForLoadPosKey = false
    S._loadPosKeyWasDown = false

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 110, 0, 22)
    lbl.Position = UDim2.new(0, 250, 0, 238)
    lbl.BackgroundTransparency = 1
    lbl.Text = "Load Pos Keybind"
    lbl.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = CatSettings
    registerTheme(lbl, "TextColor3", "Text1")

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 80, 0, 24)
    btn.Position = UDim2.new(0, 360, 0, 236)
    btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    btn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
    btn.BorderSizePixel = 0
    btn.Text = "None"
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = CatSettings
    addCorner(btn, UDim.new(0, 8))
    registerTheme(btn, "BackgroundColor3", "Shade3")
    registerTheme(btn, "TextColor3", "Text1")
    S._loadPosKeyBtn = btn

    btn.MouseButton1Click:Connect(function()
        if S.listeningForLoadPosKey then
            S.listeningForLoadPosKey = false
            btn.Text = (S.loadPosKeybindName and S.loadPosKeybindName ~= "") and S.loadPosKeybindName or "None"
            btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            return
        end
        S.listeningForSpeedKey = false
        S.listeningForLoadPosKey = true
        btn.Text = "Press key..."
        btn.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
    end)

    btn.MouseButton2Click:Connect(function()
        S.loadPosKeybind = nil
        S.loadPosKeybindName = nil
        S.listeningForLoadPosKey = false
        btn.Text = "None"
        btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end)
end




-- Menu Keybind (PC only)
do
    local mobile = (type(S) == "table" and S.isMobile == true)
        or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
    if not mobile then
        if S.menuKeybind == nil then
            S.menuKeybind = Enum.KeyCode.LeftControl
            S.menuKeybindName = "LeftControl"
        end
        S.listeningForMenuKey = false
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(0, 110, 0, 22)
        lbl.Position = UDim2.new(0, 250, 0, 268)
        lbl.BackgroundTransparency = 1
        lbl.Text = "Menu Keybind"
        lbl.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 12
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Parent = CatSettings
        registerTheme(lbl, "TextColor3", "Text1")
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 80, 0, 24)
        btn.Position = UDim2.new(0, 360, 0, 266)
        btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        btn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        btn.BorderSizePixel = 0
        btn.Text = S.menuKeybindName or "LeftControl"
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 12
        btn.Parent = CatSettings
        addCorner(btn, UDim.new(0, 8))
        registerTheme(btn, "BackgroundColor3", "Shade3")
        registerTheme(btn, "TextColor3", "Text1")
        S._menuKeyBtn = btn
        menuKeyBtnRef = btn
        btn.MouseButton1Click:Connect(function()
            if S.listeningForMenuKey then
                S.listeningForMenuKey = false
                listeningForMenuKey = false
                btn.Text = S.menuKeybindName or "LeftControl"
                btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
                return
            end
            S.listeningForSpeedKey = false
            S.listeningForLoadPosKey = false
            S.listeningForMenuKey = true
            listeningForMenuKey = true
            btn.Text = "Press key..."
            btn.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
        end)
        btn.MouseButton2Click:Connect(function()
            S.menuKeybind = Enum.KeyCode.LeftControl
            S.menuKeybindName = "LeftControl"
            S.listeningForMenuKey = false
            menuKeybind = Enum.KeyCode.LeftControl
            menuKeybindName = "LeftControl"
            listeningForMenuKey = false
            btn.Text = "LeftControl"
            btn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        end)
    end
end

-- ==================== CONFIG SYSTEM ====================
-- Config paths (must be outer scope for auto-load / auto-save loops)
local CONFIGS_FOLDER = "V0IDConfigs529"
local AUTOLOAD_FILE = "V0IDConfigs529/autoload.txt"
local SESSION_FILE = "V0IDConfigs529/_session.json"
local selectedConfigName = nil
local configNameInput = ""
local configDropBtn = nil
local configNameBox = nil

local getCurrentConfigData, applyConfigData, saveSessionSilent
local function setupConfigSystem()

-- Session restore: keeps settings when you re-execute the script
do
    saveSessionSilent = function()
        if not safeWriteFile or not getCurrentConfigData then return end
        pcall(function()
            if makefolder and (not isfolder or not isfolder(CONFIGS_FOLDER)) then
                pcall(makefolder, CONFIGS_FOLDER)
            end
            local data = getCurrentConfigData()
            local enc = HttpService:JSONEncode(data)
            safeWriteFile(SESSION_FILE, enc, true)
        end)
    end
    task.defer(function()
        task.wait(0.2)
        if isfile and isfile(SESSION_FILE) and applyConfigData then
            local ok, raw = pcall(function() return safeReadFile(SESSION_FILE, true) end)
            if ok and type(raw) == "string" and #raw > 2 then
                local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
                if ok2 and type(data) == "table" then
                    pcall(function() applyConfigData(data) end)
                    -- Hard-reset physics toggles that bury the character under the map
                    S.noclipActive = false
                    S.vehicleNoclipActive = false
                    S.hipHeightEnabled = false
                    S.flyActive = false
                    S.vehicleFlyActive = false
                    pcall(function()
                        local char = LocalPlayer.Character
                        local hum = char and char:FindFirstChildOfClass("Humanoid")
                        if hum then
                            local d = S._defaultHipHeight
                            if d == nil then
                                d = (hum.RigType == Enum.HumanoidRigType.R6) and 0 or 2
                            end
                            hum.HipHeight = d
                        end
                        local hrp = char and char:FindFirstChild("HumanoidRootPart")
                        if hrp and hrp:IsA("BasePart") then
                            hrp.AssemblyLinearVelocity = Vector3.zero
                            -- If somehow under map after load, nudge up slightly when falling forever
                        end
                    end)
                    warn("[V0ID] Restored previous session settings")
                end
            end
        end
    end)
    task.spawn(function()
        while ScreenGui and ScreenGui.Parent do
            task.wait(2)
            if saveSessionSilent then saveSessionSilent() end
        end
    end)
    pcall(function()
        ScreenGui.Destroying:Connect(function()
            if saveSessionSilent then saveSessionSilent() end
        end)
    end)
end



-- autoLoadEnabled / autoSaveEnabled declared earlier (forward)

if makefolder and isfolder and not isfolder(CONFIGS_FOLDER) then
    pcall(function() makefolder(CONFIGS_FOLDER) end)
end

local function listConfigs()
    local configs = {}
    if listfilesQuiet then
        local files = listfilesQuiet(CONFIGS_FOLDER)
        if type(files) == "table" then
            for _, path in ipairs(files) do
                local name = path:match("([^/\\]+)%.json$")
                if name then
                    table.insert(configs, name)
                end
            end
        end
    elseif isfile then
        -- fallback: try common names (limited)
        for i = 1, 20 do
            local n = "config" .. i
            if isfile(CONFIGS_FOLDER .. "/" .. n .. ".json") then
                table.insert(configs, n)
            end
        end
    end
    table.sort(configs)
    return configs
end

getCurrentConfigData = function()
    local toggles = {}
    for name, tog in pairs(toggleRegistry) do
        toggles[name] = tog.get()
    end
    return {
        Theme = EngineSettings.Theme,
        Prefix = EngineSettings.Prefix,
        flySpeed = S.flySpeed,
        speedVal = S.speedVal,
        jumpVal = S.jumpVal,
        freecamSpeed = freecamSpeed,
        espCustomColor = {S.espCustomColor.R, S.espCustomColor.G, S.espCustomColor.B},
        espCustomThickness = S.espCustomThickness,
        espState = {
            Names = S.espState.Names,
            Boxes = S.espState.Boxes,
            Health = S.espState.Health,
            Distance = S.espState.Distance,
            Tracers = S.espState.Tracers,
            Chams = S.espState.Chams,
            Outline = S.espState.Outline,
            TeamCheck = S.espState.TeamCheck
        },
        espSettings = (function()
            local out = {}
            if type(S.espSettings) == "table" then
                for k, v in pairs(S.espSettings) do
                    if type(v) == "table" then
                        local col = v.color
                        local colT = nil
                        if typeof(col) == "Color3" then
                            colT = {col.R, col.G, col.B}
                        elseif type(col) == "table" then
                            colT = col
                        end
                        out[k] = { mode = v.mode, thickness = v.thickness, color = colT }
                    end
                end
            end
            return out
        end)(),
        toggles = toggles,
        fullbrightActive = S.fullbrightActive,
        speedEnabled = S.speedEnabled,
        jumpEnabled = S.jumpEnabled,
        noclipActive = S.noclipActive,
        infJumpActive = S.infJumpActive,
        flyActive = S.flyActive,
        vehicleFlySpeed = S.vehicleFlySpeed,
        icEnabled = icEnabled,
        tpIconEnabled = tpIconEnabled,
        fcIconEnabled = fcIconEnabled,
        whIconEnabled = whIconEnabled,
        invIconEnabled = invIconEnabled,
        flyIconEnabled = flyIconEnabled, aimIconEnabled = aimIconEnabled,
        autoLoadEnabled = autoLoadEnabled,
        autoSaveEnabled = autoSaveEnabled
    }
end

applyConfigData = function(data)
    if type(data) ~= "table" then return end

    if data.Theme then
        EngineSettings.Theme = data.Theme
        applyTheme(
            data.Theme.Shade1 or {10,10,10},
            data.Theme.Shade2 or {18,18,18},
            data.Theme.Shade3 or {30,30,30},
            data.Theme.Text1
        )
    end
    if data.Prefix then EngineSettings.Prefix = data.Prefix end
    if data.flySpeed then S.flySpeed = data.flySpeed end
    if data.vehicleFlySpeed then S.vehicleFlySpeed = data.vehicleFlySpeed end
    if data.speedVal then S.speedVal = data.speedVal end
    if data.jumpVal then S.jumpVal = data.jumpVal end
    if data.freecamSpeed then freecamSpeed = data.freecamSpeed end
    if data.espCustomThickness then S.espCustomThickness = data.espCustomThickness end
    if data.espCustomColor and type(data.espCustomColor) == "table" then
        S.espCustomColor = Color3.new(
            data.espCustomColor[1] or 1,
            data.espCustomColor[2] or 1,
            data.espCustomColor[3] or 1
        )
    end
    if data.espState and type(data.espState) == "table" then
        for k, v in pairs(data.espState) do
            if S.espState[k] ~= nil then S.espState[k] = v and true or false end
        end
    end
    if data.espSettings and type(data.espSettings) == "table" then
        S.espSettings = S.espSettings or {}
        for k, v in pairs(data.espSettings) do
            if type(v) == "table" then
                S.espSettings[k] = S.espSettings[k] or {}
                for kk, vv in pairs(v) do
                    if kk == "color" and type(vv) == "table" then
                        S.espSettings[k].color = Color3.new(vv[1] or vv.R or 1, vv[2] or vv.G or 1, vv[3] or vv.B or 1)
                    else
                        S.espSettings[k][kk] = vv
                    end
                end
            end
        end
    end

    -- Apply every saved toggle to both UI checkbox AND feature callback
    if data.toggles and type(data.toggles) == "table" then
        -- Skip one-shot / destructive toggles so load doesn't fling, invis, or abuse
        -- Never auto-enable these on inject/session restore (causes fall-through / under map)
        local skipLoad = {
            ["Invisible (FE)"] = true,
            ["Invisible"] = true,
            ["Touch Fling"] = true,
            ["Abuse Car"] = true,
            ["Noclip"] = true,
            ["VNoclip"] = true,
            ["HipHeight"] = true,
            ["Fly"] = true,
            ["VFly"] = true,
            ["Freecam"] = true,
            ["Speed"] = true,
            ["Inf Jump"] = true,
            ["Infinite Jump"] = true,
        }
        for name, state in pairs(data.toggles) do
            if not skipLoad[name] then
                local tog = toggleRegistry[name]
                if tog and tog.set then
                    tog.set(state and true or false, true)
                end
            end
        end
    else
        -- Legacy configs without toggles table: map known ESP toggles
        if data.espState then
            local map = {
                Names = "Name ESP",
                Boxes = "Box ESP",
                Health = "Health Bar",
                Distance = "Distance ESP",
                Tracers = "Tracers",
                Chams = "Chams",
                TeamCheck = "ESP Team Check",
            }
            for key, label in pairs(map) do
                if data.espState[key] ~= nil and toggleRegistry[label] then
                    toggleRegistry[label].set(data.espState[key] and true or false, true)
                end
            end
        end
        if data.fullbrightActive ~= nil and toggleRegistry["Fullbright"] then
            toggleRegistry["Fullbright"].set(data.fullbrightActive and true or false, true)
        end
    end

    if data.icEnabled ~= nil then
        icEnabled = data.icEnabled
        updateFloatingIconVisibility()
        if toggleRegistry["Menu Icon"] then toggleRegistry["Menu Icon"].set(icEnabled, false) end
    end
    if data.tpIconEnabled ~= nil then
        tpIconEnabled = data.tpIconEnabled
        updateTpIconVisibility()
        if toggleRegistry["Load Pos Icon"] then toggleRegistry["Load Pos Icon"].set(tpIconEnabled, false) end
    end
    if data.fcIconEnabled ~= nil then
        fcIconEnabled = data.fcIconEnabled
        updateFreecamIconVisibility()
        if toggleRegistry["Freecam Icon"] then toggleRegistry["Freecam Icon"].set(fcIconEnabled, false) end
    end
    if data.whIconEnabled ~= nil then
        whIconEnabled = data.whIconEnabled
        updateWallHopIconVisibility()
        if toggleRegistry["Wallhop Icon"] then toggleRegistry["Wallhop Icon"].set(whIconEnabled, false) end
    end
    if data.invIconEnabled ~= nil then
        invIconEnabled = data.invIconEnabled
        updateInvisIconVisibility()
        if toggleRegistry["Invisible Icon"] then toggleRegistry["Invisible Icon"].set(invIconEnabled, false) end
    end
    if data.flyIconEnabled ~= nil then
        flyIconEnabled = data.flyIconEnabled
        if data.aimIconEnabled ~= nil then aimIconEnabled = data.aimIconEnabled end
        updateFlyIconVisibility()
        if toggleRegistry["Fly Icon"] then toggleRegistry["Fly Icon"].set(flyIconEnabled, false) end
    end
    if data.autoLoadEnabled ~= nil then
        autoLoadEnabled = data.autoLoadEnabled
        if toggleRegistry["Auto Load"] then toggleRegistry["Auto Load"].set(autoLoadEnabled, false) end
    end
    if data.autoSaveEnabled ~= nil then
        autoSaveEnabled = data.autoSaveEnabled
        if toggleRegistry["Auto Save"] then toggleRegistry["Auto Save"].set(autoSaveEnabled, false) end
    end
    saveSettings()
end

local function saveConfig(name, silent)
    if not name or name == "" then
        if not silent then warn("V0ID: Enter a config name (max 10 letters)") end
        return false
    end
    name = tostring(name):gsub("%s+", ""):sub(1, 10):gsub("[^%w_]", "")
    if name == "" then
        if not silent then warn("V0ID: Invalid config name") end
        return false
    end
    if not safeWriteFile then
        if not silent then warn("V0ID: writefile not available") end
        return false
    end
    if makefolder then
        pcall(function()
            if isfolder then
                if not isfolder(CONFIGS_FOLDER) then makefolder(CONFIGS_FOLDER) end
            else
                makefolder(CONFIGS_FOLDER)
            end
        end)
    end
    local path = CONFIGS_FOLDER .. "/" .. name .. ".json"
    local data = getCurrentConfigData()
    local encoded
    local okEncode, encOrErr = pcall(function()
        return HttpService:JSONEncode(data)
    end)
    if not okEncode or not encOrErr then
        if not silent then warn("V0ID: Failed to encode config") end
        return false
    end
    encoded = encOrErr
    local ok = pcall(function()
        safeWriteFile(path, encoded, true)
    end)
    if not ok then
        -- fallback to raw writefile
        ok = pcall(function()
            if writefile then writefile(path, encoded) end
        end)
    end
    if ok then
        selectedConfigName = name
        if configDropBtn then configDropBtn.Text = name end
        if configNameBox then configNameBox.Text = name end
        configNameInput = name
        -- Always mirror latest state so re-inject restores settings
        pcall(function()
            local sess = HttpService:JSONEncode(getCurrentConfigData())
            safeWriteFile(SESSION_FILE, sess, true)
        end)
        if not silent then
            warn("V0ID: Config saved -> " .. name)
        end
        return true
    end
    if not silent then warn("V0ID: Failed to save config") end
    return false
end

local function getAutoSaveName()
    local name = selectedConfigName
    if (not name or name == "") and configNameInput and configNameInput ~= "" then
        name = configNameInput
    end
    if (not name or name == "") and configNameBox and configNameBox.Text and configNameBox.Text ~= "" then
        name = configNameBox.Text
    end
    if name then
        name = tostring(name):gsub("%s+", ""):sub(1, 10):gsub("[^%w_]", "")
    end
    if name == "" then name = nil end
    return name
end

doAutoSave = function()
    if not autoSaveEnabled then return false end
    local name = getAutoSaveName()
    if not name then return false end
    return saveConfig(name, true)
end

local function loadConfig(name)
    if not name or name == "" then
        warn("V0ID: No config selected")
        return false
    end
    local path = CONFIGS_FOLDER .. "/" .. name .. ".json"
    if not (isfile and isfile(path)) then
        warn("V0ID: Config not found -> " .. name)
        return false
    end
    local ok, raw = pcall(function() return safeReadFile(path, true) end)
    if not ok or not raw then
        warn("V0ID: Failed to read config")
        return false
    end
    local ds, data = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ds or type(data) ~= "table" then
        warn("V0ID: Invalid config data")
        return false
    end
    applyConfigData(data)
    selectedConfigName = name
    warn("V0ID: Config loaded -> " .. name)
    return true
end


local function deleteConfig(name)
    if not name or name == "" then
        warn("V0ID: No config selected to delete")
        return false
    end
    local path = CONFIGS_FOLDER .. "/" .. name .. ".json"
    if not (isfile and isfile(path)) then
        warn("V0ID: Config not found -> " .. name)
        return false
    end
    local ok = false
    if delfile then
        ok = pcall(delfile, path)
    elseif writefile then
        -- fallback: overwrite with empty then try remove
        ok = pcall(function()
            writefile(path, "")
            if delfile then delfile(path) end
        end)
    end
    if ok then
        if selectedConfigName == name then
            selectedConfigName = nil
        end
        -- clear autoload if it pointed to this config
        if isfile and isfile(AUTOLOAD_FILE) then
            local s, autoloadName = pcall(function() return safeReadFile(AUTOLOAD_FILE, true) end)
            if s and autoloadName and autoloadName:gsub("%s+", "") == name then
                if delfile then pcall(delfile, AUTOLOAD_FILE) end
            end
        end
        warn("V0ID: Config deleted -> " .. name)
        return true
    end
    warn("V0ID: Failed to delete config (delfile not available?)")
    return false
end

local configDropOpen = false

local function refreshConfigDropdown(cfgDropBtn, cfgListFrame)
    local configs = listConfigs()
    local children = cfgListFrame:GetChildren()
    for i = 1, #children do
        local c = children[i]
        if c:IsA("TextButton") or c:IsA("UIListLayout") or c:IsA("UIPadding") then
            c:Destroy()
        end
    end

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 6)
    padding.PaddingBottom = UDim.new(0, 6)
    padding.PaddingLeft = UDim.new(0, 6)
    padding.PaddingRight = UDim.new(0, 6)
    padding.Parent = cfgListFrame

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout.Parent = cfgListFrame

    if #configs == 0 then
        local empty = Instance.new("TextLabel")
        empty.Size = UDim2.new(1, -4, 0, 28)
        empty.BackgroundTransparency = 1
        empty.Text = "No configs saved"
        empty.TextColor3 = Color3.fromRGB(140, 140, 145)
        empty.Font = Enum.Font.Gotham
        empty.TextSize = 12
        empty.ZIndex = 16
        empty.Parent = cfgListFrame
        cfgListFrame.CanvasSize = UDim2.new(0, 0, 0, 40)
        return
    end

    for i, name in ipairs(configs) do
        local itemBtn = Instance.new("TextButton")
        itemBtn.Size = UDim2.new(1, -4, 0, 28)
        itemBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        itemBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
        itemBtn.BorderSizePixel = 0
        itemBtn.Text = "  " .. name
        itemBtn.Font = Enum.Font.GothamBold
        itemBtn.TextSize = 13
        itemBtn.TextXAlignment = Enum.TextXAlignment.Left
        itemBtn.ZIndex = 16
        itemBtn.AutoButtonColor = false
        itemBtn.Parent = cfgListFrame
        addCorner(itemBtn, UDim.new(0, 8))

        -- highlight selected
        if selectedConfigName == name then
            itemBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
        end

        itemBtn.MouseEnter:Connect(function()
            itemBtn.BackgroundColor3 = Color3.fromRGB(65, 65, 72)
        end)
        itemBtn.MouseLeave:Connect(function()
            if selectedConfigName == name then
                itemBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
            else
                itemBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            end
        end)

        itemBtn.MouseButton1Click:Connect(function()
            cfgDropBtn.Text = name
            selectedConfigName = name
            configNameInput = name
            if configNameBox then configNameBox.Text = name end
            cfgListFrame.Visible = false
            configDropOpen = false
            cfgDropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
        end)
    end

    cfgListFrame.CanvasSize = UDim2.new(0, 0, 0, #configs * 32 + 12)
end

-- Config UI (right side of Settings) - improved rounded dropdown
configDropBtn = Instance.new("TextButton")
configDropBtn.Size = UDim2.new(0, 230, 0, 20)
configDropBtn.Position = UDim2.new(0, 250, 0, 14)
configDropBtn.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
configDropBtn.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
configDropBtn.BorderSizePixel = 0
configDropBtn.Text = "Configs"
configDropBtn.Font = Enum.Font.Gotham
configDropBtn.TextSize = 10
configDropBtn.AutoButtonColor = false
configDropBtn.ZIndex = 5
configDropBtn.Parent = CatSettings
addCorner(configDropBtn, UDim.new(0, 8))
do
local cfgStroke = Instance.new("UIStroke")
cfgStroke.Color = Color3.fromRGB(42, 42, 42)
cfgStroke.Thickness = 1
cfgStroke.Transparency = 0.25
cfgStroke.Parent = configDropBtn
end
registerTheme(configDropBtn, "BackgroundColor3", "Shade3")
registerTheme(configDropBtn, "TextColor3", "Text1")

local configListFrame = Instance.new("ScrollingFrame")
configListFrame.Size = UDim2.new(0, 230, 0, 96)
configListFrame.Position = UDim2.new(0, 250, 0, 36)
configListFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
configListFrame.BorderSizePixel = 0
configListFrame.ScrollBarThickness = 3
configListFrame.ScrollBarImageColor3 = Color3.fromRGB(90, 90, 100)
configListFrame.Visible = false
configListFrame.ZIndex = 100
configListFrame.ClipsDescendants = true
configListFrame.Parent = CatSettings
addCorner(configListFrame, UDim.new(0, 8))

do
local listStroke = Instance.new("UIStroke")
listStroke.Color = Color3.fromRGB(55, 55, 62)
listStroke.Thickness = 1
listStroke.Transparency = 0.25
listStroke.Parent = configListFrame
end

configDropBtn.MouseEnter:Connect(function()
    if not configDropOpen then
        configDropBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 60)
    end
end)
configDropBtn.MouseLeave:Connect(function()
    if not configDropOpen then
        configDropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end
end)

configDropBtn.MouseButton1Click:Connect(function()
    configDropOpen = not configDropOpen
    if configDropOpen then
        configDropBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
        refreshConfigDropdown(configDropBtn, configListFrame)
        configListFrame.Visible = true
        configListFrame.ZIndex = 100
    else
        configListFrame.Visible = false
        configDropBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
    end
end)
-- Always start closed (prevents Aimbot/config overlay bug)
configDropOpen = false
configListFrame.Visible = false


-- Name input (max 10 letters)
configNameBox = Instance.new("TextBox")
configNameBox.Size = UDim2.new(0, 230, 0, 20)
configNameBox.Position = UDim2.new(0, 250, 0, 40)
configNameBox.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
configNameBox.TextColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Text1))
configNameBox.BorderSizePixel = 0
configNameBox.Text = ""
configNameBox.PlaceholderText = "Config name (max 10)"
configNameBox.Font = Enum.Font.Gotham
configNameBox.TextSize = 12
configNameBox.ClearTextOnFocus = false
configNameBox.Parent = CatSettings
addCorner(configNameBox, UDim.new(0, 8))
configNameBox.TextXAlignment = Enum.TextXAlignment.Left
do
local namePad = Instance.new("UIPadding")
namePad.PaddingLeft = UDim.new(0, 10)
namePad.Parent = configNameBox
end
registerTheme(configNameBox, "BackgroundColor3", "Shade3")
registerTheme(configNameBox, "TextColor3", "Text1")

configNameBox:GetPropertyChangedSignal("Text"):Connect(function()
    local t = configNameBox.Text
    if #t > 10 then
        configNameBox.Text = t:sub(1, 10)
    end
    configNameInput = configNameBox.Text
end)

createButton(CatSettings, "Save Config", 250, 66, function()
    local name = configNameInput
    if (not name or name == "") and selectedConfigName then
        name = selectedConfigName
    end
    if saveConfig(name) then
        configDropBtn.Text = name
        selectedConfigName = name
        refreshConfigDropdown(configDropBtn, configListFrame)
    end
end, 110, 24)

createButton(CatSettings, "Load Config", 370, 66, function()
    local name = selectedConfigName or configNameInput
    if loadConfig(name) then
        configDropBtn.Text = name
        configNameBox.Text = name
        configNameInput = name
    end
end, 110, 24)

createButton(CatSettings, "Delete Config", 250, 92, function()
    local name = selectedConfigName or configNameInput
    if deleteConfig(name) then
        configDropBtn.Text = "Configs"
        configNameBox.Text = ""
        configNameInput = ""
        selectedConfigName = nil
        refreshConfigDropdown(configDropBtn, configListFrame)
    end
end, 230, 24)

createToggle(CatSettings, "Auto Load", 250, 122, function(s)
    autoLoadEnabled = s
    if s and selectedConfigName then
        if safeWriteFile then
            pcall(function()
                safeWriteFile(AUTOLOAD_FILE, selectedConfigName, true)
            end)
        end
    elseif not s then
        if isfile and isfile(AUTOLOAD_FILE) and delfile then
            pcall(delfile, AUTOLOAD_FILE)
        end
    end
end)

createToggle(CatSettings, "Auto Save", 250, 148, function(s)
    autoSaveEnabled = s
    if s then
        local name = getAutoSaveName()
        if not name then
            warn("V0ID: Auto Save ON — select or type a config name first")
        else
            if saveConfig(name, true) then
                warn("V0ID: Auto Save ON — saving to '" .. name .. "'")
            else
                warn("V0ID: Auto Save ON — failed first save to '" .. name .. "'")
            end
        end
        -- Persist auto-save preference
        if safeWriteFile then
            pcall(function()
                safeWriteFile(CONFIGS_FOLDER .. "/autosave.txt", name or "", true)
            end)
        end
    else
        warn("V0ID: Auto Save OFF")
        if delfile and isfile and isfile(CONFIGS_FOLDER .. "/autosave.txt") then
            pcall(delfile, CONFIGS_FOLDER .. "/autosave.txt")
        end
    end
end)

-- ========== Auto re-execute on teleport (same settings) ==========
    local TELEPORT_FLAG = CONFIGS_FOLDER .. "/teleport_autoload.txt"
    local reexecuteOnTeleport = false

    local function getQueueOnTeleport()
        local candidates = {
            rawget(_G, "queue_on_teleport"),
            (type(rawget(_G, "syn")) == "table" and rawget(_G, "syn").queue_on_teleport) or nil,
            (type(rawget(_G, "fluxus")) == "table" and rawget(_G, "fluxus").queue_on_teleport) or nil,
        }
        if getgenv then
            local g = getgenv()
            if type(g) == "table" and type(g.queue_on_teleport) == "function" then
                table.insert(candidates, 1, g.queue_on_teleport)
            end
        end
        for _, fn in ipairs(candidates) do
            if type(fn) == "function" then return fn end
        end
        return nil
    end

    local function buildTeleportBootstrap()
        return [[
task.spawn(function()
    if getgenv and getgenv().V0ID_TELEPORT_BOOT then return end
    if getgenv then getgenv().V0ID_TELEPORT_BOOT = true end
    pcall(function()
        if not game:IsLoaded() then game.Loaded:Wait() end
    end)
    task.wait(1.25)
    local paths = {
        "V0IDConfigs529/V0ID_autorun.lua",
        "V0ID_1.0_Beta.lua",
        "V0ID.lua",
        "scripts/V0ID_1.0_Beta.lua",
        "autoexec/V0ID_1.0_Beta.lua",
        "autoexec/V0ID.lua",
    }
    local rf = readfile
    local isf = isfile
    local ls = loadstring or rawget(_G, "load")
    if type(rf) ~= "function" or type(ls) ~= "function" then
        warn("[V0ID] Teleport load failed: readfile/loadstring missing")
        return
    end
    if getgenv then getgenv().V0ID_FORCE_AUTOLOAD = true end
    for _, path in ipairs(paths) do
        local exists = true
        if type(isf) == "function" then
            local ok, e = pcall(isf, path)
            exists = ok and e and true or false
        end
        if exists then
            local okR, src = pcall(rf, path)
            if okR and type(src) == "string" and #src > 50 then
                local okL, fn = pcall(ls, src)
                if okL and type(fn) == "function" then
                    local okE, err = pcall(fn)
                    if okE then
                        warn("[V0ID] Re-executed after teleport from " .. path)
                        return
                    else
                        warn("[V0ID] Run error: " .. tostring(err))
                    end
                end
            end
        end
    end
    warn("[V0ID] Teleport auto-load: save this script as V0IDConfigs529/V0ID_autorun.lua")
end)
]]
    end

    local function queueTeleportReload()
        local q = getQueueOnTeleport()
        if not q then
            warn("V0ID: queue_on_teleport not available on this executor")
            return false
        end
        local name = selectedConfigName or configNameInput or "last"
        if type(name) == "string" then
            name = name:gsub("%s+", "")
        end
        if not name or name == "" then name = "last" end
        pcall(function()
            saveConfig(name, true)
        end)
        pcall(function()
            if safeWriteFile then
                safeWriteFile(AUTOLOAD_FILE, name, true)
                safeWriteFile(TELEPORT_FLAG, name, true)
                safeWriteFile(CONFIGS_FOLDER .. "/last.txt", name, true)
            end
        end)
        local ok, err = pcall(function()
            q(buildTeleportBootstrap())
        end)
        if ok then
            warn("V0ID: Teleport re-execute queued (config: " .. tostring(name) .. ")")
            return true
        end
        warn("V0ID: queue_on_teleport failed — " .. tostring(err))
        return false
    end

    createToggle(CatSettings, "Load on Teleport", 250, 174, function(s)
        reexecuteOnTeleport = s and true or false
        if s then
            pcall(function()
                if safeWriteFile then
                    safeWriteFile(CONFIGS_FOLDER .. "/teleport_on.txt", "1", true)
                end
            end)
            queueTeleportReload()
            warn("V0ID: Load on Teleport ON — will re-run after place change with your settings")
            warn("V0ID: Tip: save this script as V0IDConfigs529/V0ID_autorun.lua for best results")
        else
            pcall(function()
                if delfile and isfile and isfile(CONFIGS_FOLDER .. "/teleport_on.txt") then
                    delfile(CONFIGS_FOLDER .. "/teleport_on.txt")
                end
            end)
            warn("V0ID: Load on Teleport OFF")
        end
    end)

    task.spawn(function()
        task.wait(0.8)
        if isfile and isfile(CONFIGS_FOLDER .. "/teleport_on.txt") then
            reexecuteOnTeleport = true
            if toggleRegistry["Load on Teleport"] then
                toggleRegistry["Load on Teleport"].set(true, false)
            end
            queueTeleportReload()
        end
    end)

    pcall(function()
        LocalPlayer.OnTeleport:Connect(function(state)
            if not reexecuteOnTeleport then return end
            if state == Enum.TeleportState.Started
                or state == Enum.TeleportState.RequestedFromServer
                or state == Enum.TeleportState.InProgress then
                queueTeleportReload()
            end
        end)
    end)

-- Auto-load on startup (also restores settings after teleport)
task.spawn(function()
    task.wait(0.5)
    local force = false
    pcall(function()
        force = getgenv and getgenv().V0ID_FORCE_AUTOLOAD and true or false
    end)
    local name = nil
    if isfile and isfile(AUTOLOAD_FILE) then
        local ok, n = pcall(function() return safeReadFile(AUTOLOAD_FILE, true) end)
        if ok and n and n ~= "" then name = n:gsub("%s+", "") end
    end
    if (not name or name == "") and isfile and isfile(CONFIGS_FOLDER .. "/last.txt") then
        local ok, n = pcall(function() return safeReadFile(CONFIGS_FOLDER .. "/last.txt", true) end)
        if ok and n and n ~= "" then name = n:gsub("%s+", "") end
    end
    if (not name or name == "") and isfile and isfile(CONFIGS_FOLDER .. "/teleport_autoload.txt") then
        local ok, n = pcall(function() return safeReadFile(CONFIGS_FOLDER .. "/teleport_autoload.txt", true) end)
        if ok and n and n ~= "" then name = n:gsub("%s+", "") end
    end
    if name and name ~= "" then
        if loadConfig(name) then
            selectedConfigName = name
            if configDropBtn then configDropBtn.Text = name end
            if configNameBox then configNameBox.Text = name end
            configNameInput = name
            autoLoadEnabled = true
            if force then
                warn("V0ID: Settings restored after teleport -> " .. name)
            end
        end
    end
    pcall(function()
        if getgenv then getgenv().V0ID_FORCE_AUTOLOAD = nil end
    end)
end)

-- Auto-save loop (every 8s) + restore autosave preference
task.spawn(function()
    task.wait(1)
    -- Restore auto-save flag if file exists
    local autosaveFlag = CONFIGS_FOLDER .. "/autosave.txt"
    if isfile and isfile(autosaveFlag) then
        local ok, n = pcall(function() return safeReadFile(autosaveFlag, true) end)
        if ok and n and n ~= "" then
            n = n:gsub("%s+", "")
            selectedConfigName = n
            configNameInput = n
            autoSaveEnabled = true
            if configDropBtn then configDropBtn.Text = n end
            if configNameBox then configNameBox.Text = n end
            if toggleRegistry["Auto Save"] then
                toggleRegistry["Auto Save"].set(true, false)
            end
        end
    end

    while true do
        task.wait(8)
        if autoSaveEnabled then
            doAutoSave()
        end
    end
end)


end
setupConfigSystem()


-- Expose refs for deferred keybind UI (avoids upvalue/register limit)
S._catSettings = CatSettings
S._engineSettings = EngineSettings
S._registerTheme = registerTheme
S._addCorner = addCorner


-- Keybind listeners (UI created in Settings; this only binds keys)
task.defer(function()
    local UIS = game:GetService("UserInputService")
    local RS = game:GetService("RunService")
    local LP = game:GetService("Players").LocalPlayer
    local engSettings = S._engineSettings or EngineSettings

    local function loadBtn()
        return S._loadPosKeyBtn
    end

    local function setLoadIdle()
        local btn = loadBtn()
        if not btn then return end
        btn.Text = (S.loadPosKeybindName and S.loadPosKeybindName ~= "") and S.loadPosKeybindName or "None"
        if engSettings and engSettings.Theme then
            btn.BackgroundColor3 = Color3.fromRGB(unpack(engSettings.Theme.Shade3))
        end
    end

    local function fireLoadPos()
        local ok = false
        if type(S.loadPlayerPosition) == "function" then
            ok = S.loadPlayerPosition(1) and true or false
        else
            local cf = S.savedPosCFrame
            local char = LP.Character
            local hrp = asPart(char and char:FindFirstChild("HumanoidRootPart"))
            if cf and hrp then
                pcall(function()
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.CFrame = cf
                end)
                ok = true
            end
        end
        local btn = loadBtn()
        if btn then
            if ok then
                btn.Text = "LOADED"
                btn.BackgroundColor3 = Color3.fromRGB(40, 120, 40)
            else
                btn.Text = "EMPTY"
                btn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
            end
            task.delay(0.4, function()
                if btn.Parent then setLoadIdle() end
            end)
        end
        return ok
    end

    UIS.InputBegan:Connect(function(input, gp)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        local key = input.KeyCode
        if key == Enum.KeyCode.Unknown then return end

        if S.listeningForSpeedKey then
            local speedKeyBtn = S._speedKeyBtn
            if key == Enum.KeyCode.Escape then
                S.speedKeybind = nil
                S.speedKeybindName = nil
                if speedKeyBtn then speedKeyBtn.Text = "None" end
            else
                S.speedKeybind = key
                S.speedKeybindName = key.Name
                if speedKeyBtn then speedKeyBtn.Text = key.Name end
            end
            S.listeningForSpeedKey = false
            if speedKeyBtn and EngineSettings and EngineSettings.Theme then
                speedKeyBtn.BackgroundColor3 = Color3.fromRGB(unpack(EngineSettings.Theme.Shade3))
            end
            return
        end

        if S.listeningForLoadPosKey then
            if key == Enum.KeyCode.Escape then
                S.loadPosKeybind = nil
                S.loadPosKeybindName = nil
            else
                S.loadPosKeybind = key
                S.loadPosKeybindName = key.Name
            end
            S.listeningForLoadPosKey = false
            setLoadIdle()
            return
        end

        if UIS:GetFocusedTextBox() then return end

        if S.speedKeybindName and key.Name == S.speedKeybindName then
            if S._speedToggle and S._speedToggle.set then
                pcall(function()
                    S._speedToggle.set(not S._speedToggle.get(), true)
                end)
            end
        end

        if S.loadPosKeybindName and key.Name == S.loadPosKeybindName then
            fireLoadPos()
        end
    end)

    RS.Heartbeat:Connect(function()
        local name = S.loadPosKeybindName
        if not name or name == "" or S.listeningForLoadPosKey then
            S._loadPosKeyWasDown = false
            return
        end
        if UIS:GetFocusedTextBox() then return end
        local code = Enum.KeyCode[name]
        if not code then return end
        local down = UIS:IsKeyDown(code)
        if down and not S._loadPosKeyWasDown then
            fireLoadPos()
        end
        S._loadPosKeyWasDown = down
    end)
end)


-- Fake WallHop & Infinite Jump + ESP/Physics (own register pool)

-- Wallhop / InfJump / ESP / Physics (no new main locals for jump flags)

S.InfiniteJumpEnabled = true
S.lastInfJump = 0
UserInputService.JumpRequest:Connect(function()
    if fakeWallHopEnabled then
        if S.InfiniteJumpEnabled then
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if hum then
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end
            S.InfiniteJumpEnabled = false
            if root and root.Parent then
                task.spawn(function()
                    local r = asPart(root)
                    if r and r.Parent then
                        pcall(function()
                            r.CFrame = r.CFrame * CFrame.Angles(0, -1, 0)
                        end)
                    end
                    task.wait(0.15)
                    if r and r.Parent then
                        pcall(function()
                            r.CFrame = r.CFrame * CFrame.Angles(0, 1, 0)
                        end)
                    end
                    S.InfiniteJumpEnabled = true
                end)
            else
                S.InfiniteJumpEnabled = true
            end
        end
    end
    if S.infJumpActive then
        local now = tick()
        if now - S.lastInfJump < 0.05 then return end
        S.lastInfJump = now
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            -- Don't force Jumping while freecam/fly is locking the character
            if not freecamActive and not S.flyActive then
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end
    end
end)


-- Re-apply movement states after respawn
local function onCharacterAdded(char)
    task.defer(function()
        task.wait(0.35)
        if S.rainbowTrail or S.galaxyTrail then
            pcall(updatePlayerTrail)
        end
    end)
    task.defer(function()
        local hum = char:WaitForChild("Humanoid", 5)
        local _root = char:WaitForChild("HumanoidRootPart", 5)
        if not hum then return end
        if S.speedEnabled then
            hum.WalkSpeed = S.speedVal
        end
        if S.jumpEnabled then
            hum.UseJumpPower = true
            hum.JumpPower = S.jumpVal
        end
        -- Rebuild fly (V3-style) if still on
        if S.flyActive == true then
            task.defer(function()
                if S.flyActive == true then flyEnable() end
            end)
        end
    end)
end
if LocalPlayer.Character then
    task.spawn(onCharacterAdded, LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(onCharacterAdded)

-- Dedicated Anti Fling loop (turns off collision with other players)
do
    S._antiFlingSaved = S._antiFlingSaved or {}
    local afConn
    local function ensureAntiFlingLoop()
        if afConn then return end
        afConn = RunService.Stepped:Connect(function()
            if not S.antiFlingActive then return end
            local saved = S._antiFlingSaved
            if not saved then
                saved = {}
                S._antiFlingSaved = saved
            end
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer then
                    local char = plr.Character
                    if char then
                        for _, part in ipairs(char:GetDescendants()) do
                            if part:IsA("BasePart") then
                                if saved[part] == nil then
                                    saved[part] = part.CanCollide
                                end
                                if part.CanCollide then
                                    part.CanCollide = false
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
    ensureAntiFlingLoop()
end

-- ESP system scoped to avoid Luau 200-local register limit
local function setupESPSystem()
    local espCache = {}

    local function tryDrawingNew(className)
        local ok, obj = pcall(function()
            return Drawing.new(className)
        end)
        if ok and obj then return obj end
        ok, obj = pcall(function()
            if getgenv and getgenv().Drawing and getgenv().Drawing.new then
                return getgenv().Drawing.new(className)
            end
        end)
        if ok and obj then return obj end
        return nil
    end

    local function hideEspEntry(esp)
        if not esp then return end
        pcall(function()
            if esp.Box then esp.Box.Visible = false end
            if esp.HealthBarBg then esp.HealthBarBg.Visible = false end
            if esp.HealthBarFill then esp.HealthBarFill.Visible = false end
            if esp.Tracer then esp.Tracer.Visible = false end
            if esp.Text then esp.Text.Visible = false end
            if esp.Billboard then esp.Billboard.Enabled = false end
            if esp.Cham then
                esp.Cham.Enabled = false
                esp.Cham.Adornee = nil
            end
            if esp.Outline then
                esp.Outline.Enabled = false
                esp.Outline.Adornee = nil
            end
        end)
    end

    local function ensureEsp(player)
        if espCache[player] then return espCache[player] end

        local box = tryDrawingNew("Square")
        if box then
            pcall(function()
                box.Visible = false
                box.Filled = false
                box.Thickness = 1
                box.Color = Color3.new(1, 1, 1)
                box.ZIndex = 2
            end)
        end

        local hbBg = tryDrawingNew("Square")
        if hbBg then
            pcall(function()
                hbBg.Visible = false
                hbBg.Filled = true
                hbBg.Color = Color3.new(0, 0, 0)
                hbBg.ZIndex = 2
            end)
        end

        local hbFill = tryDrawingNew("Square")
        if hbFill then
            pcall(function()
                hbFill.Visible = false
                hbFill.Filled = true
                hbFill.Color = Color3.new(0, 1, 0)
                hbFill.ZIndex = 3
            end)
        end

        local tracer = tryDrawingNew("Line")
        if tracer then
            pcall(function()
                tracer.Visible = false
                tracer.Thickness = 1
                tracer.Color = Color3.new(1, 1, 1)
                tracer.ZIndex = 1
            end)
        end

        local text = tryDrawingNew("Text")
        if text then
            pcall(function()
                text.Visible = false
                text.Center = true
                text.Outline = true
                text.Size = 14
                text.Color = Color3.new(1, 1, 1)
                text.ZIndex = 4
            end)
        end

        -- BillboardGui fallback for names (works without Drawing)
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "V0ID_ESP_Billboard"
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.new(0, 200, 0, 40)
        billboard.StudsOffset = Vector3.new(0, 3.2, 0)
        billboard.MaxDistance = (aimbot and tonumber(aimbot.maxDistance)) or 800
        billboard.Enabled = false
        billboard.Parent = ScreenGui

        local billText = Instance.new("TextLabel")
        billText.BackgroundTransparency = 1
        billText.Size = UDim2.new(1, 0, 1, 0)
        billText.Font = Enum.Font.GothamBold
        billText.TextSize = 14
        billText.TextColor3 = Color3.new(1, 1, 1)
        billText.TextStrokeTransparency = 0.4
        billText.Text = ""
        billText.Parent = billboard

        local cham = Instance.new("Highlight")
        cham.Name = "V0ID_ESP_Cham"
        cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        cham.FillTransparency = 0.45
        cham.OutlineTransparency = 0
        cham.Enabled = false
        cham.Parent = ScreenGui

        local outline = Instance.new("Highlight")
        outline.Name = "V0ID_ESP_Outline"
        outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        outline.FillTransparency = 1
        outline.OutlineTransparency = 0
        outline.OutlineColor = Color3.new(1, 1, 1)
        outline.FillColor = Color3.new(1, 1, 1)
        outline.Enabled = false
        outline.Parent = ScreenGui

        espCache[player] = {
            Box = box,
            HealthBarBg = hbBg,
            HealthBarFill = hbFill,
            Tracer = tracer,
            Text = text,
            Billboard = billboard,
            BillText = billText,
            Cham = cham,
            Outline = outline,
        }
        return espCache[player]
    end

    local function destroyEsp(player)
        local esp = espCache[player]
        if not esp then return end
        pcall(function()
            if esp.Box then esp.Box:Remove() end
            if esp.HealthBarBg then esp.HealthBarBg:Remove() end
            if esp.HealthBarFill then esp.HealthBarFill:Remove() end
            if esp.Tracer then esp.Tracer:Remove() end
            if esp.Text then esp.Text:Remove() end
            if esp.Billboard then esp.Billboard:Destroy() end
            if esp.Cham then esp.Cham:Destroy() end
            if esp.Outline then esp.Outline:Destroy() end
        end)
        espCache[player] = nil
    end

    RunService.RenderStepped:Connect(function(dt)
        getCamera()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            if S.isMobile then
                S._statAccum = (S._statAccum or 0) + dt
                if S._statAccum >= 0.1 then
                    S._statAccum = 0
                    if S.speedEnabled and hum.WalkSpeed ~= S.speedVal then
                        hum.WalkSpeed = S.speedVal
                    end
                    if S.jumpEnabled then
                        hum.UseJumpPower = true
                        if hum.JumpPower ~= S.jumpVal then
                            hum.JumpPower = S.jumpVal
                        end
                    end
                end
            else
                -- PC: check ~20Hz instead of every frame
                S._statAccum = (S._statAccum or 0) + dt
                if S._statAccum >= 0.05 then
                    S._statAccum = 0
                    if S.speedEnabled and hum.WalkSpeed ~= S.speedVal then
                        hum.WalkSpeed = S.speedVal
                    end
                    if S.jumpEnabled then
                        hum.UseJumpPower = true
                        if hum.JumpPower ~= S.jumpVal then
                            hum.JumpPower = S.jumpVal
                        end
                    end
                end
            end
        end

        if S.flyActive and char then
            local cam = Camera or Workspace.CurrentCamera
            local part = S.flyPart
            if not part or not part.Parent then
                part = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
                S.flyPart = part
            end
            if cam and part then
                if S.flyActive and (not S.flyBv or S.flyBv.Parent ~= part or not S.flyBg or S.flyBg.Parent ~= part) then
                    flyEnable()
                    part = S.flyPart or part
                end
                if S.flyBv and S.flyBg and S.flyCtrl then
                    -- Fly GUI V3 velocity (camera CoordinateFrame formula)
                    local ctrl = S.flyCtrl
                    -- Keep IsKeyDown as backup (mobile/gamepad still uses MoveDirection via TranslateBy)
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then ctrl.f = 1 end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then ctrl.b = -1 end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then ctrl.l = -1 end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then ctrl.r = 1 end
                    -- Sync released keys via IsKeyDown
                    if not UserInputService:IsKeyDown(Enum.KeyCode.W) then ctrl.f = 0 end
                    if not UserInputService:IsKeyDown(Enum.KeyCode.S) then ctrl.b = 0 end
                    if not UserInputService:IsKeyDown(Enum.KeyCode.A) then ctrl.l = 0 end
                    if not UserInputService:IsKeyDown(Enum.KeyCode.D) then ctrl.r = 0 end

                    local maxspeed = math.clamp((tonumber(S.flySpeed) or 100) / 10, 10, 200)
                    local speed = S.flyBuildSpeed or 0
                    if ctrl.l + ctrl.r ~= 0 or ctrl.f + ctrl.b ~= 0 then
                        speed = speed + 0.5 + (speed / maxspeed)
                        if speed > maxspeed then speed = maxspeed end
                    elseif speed ~= 0 then
                        speed = speed - 1
                        if speed < 0 then speed = 0 end
                    end
                    S.flyBuildSpeed = speed

                    local camCF = cam.CFrame
                    local bvVel
                    if (ctrl.l + ctrl.r) ~= 0 or (ctrl.f + ctrl.b) ~= 0 then
                        bvVel = ((camCF.LookVector * (ctrl.f + ctrl.b)) + ((camCF * CFrame.new(ctrl.l + ctrl.r, (ctrl.f + ctrl.b) * 0.2, 0)).Position - camCF.Position)) * speed
                        S.flyLastCtrl = { f = ctrl.f, b = ctrl.b, l = ctrl.l, r = ctrl.r }
                    elseif speed ~= 0 and S.flyLastCtrl then
                        local lc = S.flyLastCtrl
                        bvVel = ((camCF.LookVector * (lc.f + lc.b)) + ((camCF * CFrame.new(lc.l + lc.r, (lc.f + lc.b) * 0.2, 0)).Position - camCF.Position)) * speed
                    else
                        bvVel = Vector3.new(0, 0, 0)
                    end

                    -- Space / Ctrl vertical boost (V0ID addition on top of V3)
                    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
                        bvVel = bvVel + Vector3.new(0, math.max(speed, 20), 0)
                    end
                    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
                        bvVel = bvVel - Vector3.new(0, math.max(speed, 20), 0)
                    end

                    pcall(function()
                        S.flyBv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
                        S.flyBv.Velocity = bvVel
                        S.flyBg.CFrame = camCF * CFrame.Angles(-math.rad((ctrl.f + ctrl.b) * 50 * speed / maxspeed), 0, 0)
                    end)
                end
            end
        elseif S.flyBv or S.flyBg then
            -- cleaned when fly toggled off
        end

        -- Freecam (restored)
        if freecamActive then
            S._wasFreecam = true
            local cam = Camera or Workspace.CurrentCamera
            if cam then
                cam.CameraType = Enum.CameraType.Scriptable
                local rotCFrame = CFrame.Angles(0, freecamYaw, 0) * CFrame.Angles(freecamPitch, 0, 0)
                local moveDir = Vector3.new(0, 0, 0)
                if UserInputService:IsKeyDown(Enum.KeyCode.W) or mobW then
                    moveDir = moveDir + Vector3.new(0, 0, -1)
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) or mobS then
                    moveDir = moveDir + Vector3.new(0, 0, 1)
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) or mobA then
                    moveDir = moveDir + Vector3.new(-1, 0, 0)
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) or mobD then
                    moveDir = moveDir + Vector3.new(1, 0, 0)
                end
                moveDir = rotCFrame:VectorToWorldSpace(moveDir)
                if UserInputService:IsKeyDown(Enum.KeyCode.E) or mobE then
                    moveDir = moveDir + Vector3.new(0, 1, 0)
                end
                if UserInputService:IsKeyDown(Enum.KeyCode.Q) or mobQ then
                    moveDir = moveDir + Vector3.new(0, -1, 0)
                end
                if moveDir.Magnitude > 0 then
                    moveDir = moveDir.Unit
                end
                freecamPos = freecamPos + (moveDir * freecamSpeed * dt * 60)
                cam.CFrame = CFrame.new(freecamPos) * rotCFrame
            end
        elseif S._wasFreecam then
            S._wasFreecam = false
            local cam = Camera or Workspace.CurrentCamera
            if cam and not S.flyActive then
                cam.CameraType = Enum.CameraType.Custom
            end
        end

        if S.fullbrightActive then
            if not S._fullbrightWasOn then
                Lighting.Brightness = 2
                Lighting.ClockTime = 14
                Lighting.FogEnd = 100000
                Lighting.GlobalShadows = false
                Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 128)
                Lighting.Ambient = Color3.fromRGB(178, 178, 178)
                pcall(function()
                    Lighting.ExposureCompensation = 0.2
                end)
                S._fullbrightWasOn = true
            end
        elseif S._fullbrightWasOn then
            -- Restore once when toggled off (don't fight game lighting every frame)
            Lighting.Brightness = originalLighting.Brightness
            Lighting.GlobalShadows = originalLighting.GlobalShadows
            Lighting.OutdoorAmbient = originalLighting.OutdoorAmbient or Color3.fromRGB(0, 0, 0)
            Lighting.Ambient = originalLighting.Ambient
            Lighting.FogEnd = originalLighting.FogEnd
            if originalLighting.ClockTime then Lighting.ClockTime = originalLighting.ClockTime end
            S._fullbrightWasOn = false
        end

        -- Mobile: throttle ESP (fly/speed still run every frame above)
        local anyEspOn = S.espState.Names or S.espState.Boxes or S.espState.Health
            or S.espState.Distance or S.espState.Tracers or S.espState.Chams or S.espState.Outline

        if not anyEspOn then
            -- Hide everything once when all ESP off (cheap)
            if S._espWasOn then
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer then
                        hideEspEntry(espCache[plr])
                    end
                end
                S._espWasOn = false
            end
            return
        end
        S._espWasOn = true

        local isMobile = S.isMobile or UserInputService.TouchEnabled
        S._espAccum = (S._espAccum or 0) + dt
        -- PC: 30–45 Hz (smooth, less waste). Mobile: 12 Hz
        local nPlr = #Players:GetPlayers()
        local espHz = isMobile and (nPlr > 10 and 8 or 10) or (nPlr > 16 and 25 or 40)
        if S._espAccum < (1 / espHz) then
            return
        end
        S._espAccum = 0

        local cam = Camera or Workspace.CurrentCamera
        if not cam then return end

        local camPos = cam.CFrame.Position
        local vs = cam.ViewportSize
        local vsX, vsY = vs.X, vs.Y
        local maxDist = (aimbot and tonumber(aimbot.maxDistance)) or (isMobile and 450 or 3500)
        local teamCheck = S.espState.TeamCheck
        local wantBox = S.espState.Boxes
        local wantHp = S.espState.Health
        local wantTr = S.espState.Tracers
        local wantNames = S.espState.Names
        local wantDist = S.espState.Distance
        local wantCham = S.espState.Chams
        local wantOutline = S.espState.Outline
        local colNames, _thickNames = resolveEspColor("Names")
        local colBoxes, thickBoxes = resolveEspColor("Boxes")
        local colHealth, thickHealth = resolveEspColor("Health")
        local colDist, _thickDist = resolveEspColor("Distance")
        local colTrace, thickTrace = resolveEspColor("Tracers")
        local colCham = select(1, resolveEspColor("Chams"))
        local colOutline, _thickOutline = resolveEspColor("Outline")

        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer then
                local pChar = player.Character
                local pRoot = asPart(pChar and pChar:FindFirstChild("HumanoidRootPart"))
                local pHum = pChar and pChar:FindFirstChildOfClass("Humanoid")
                local esp = espCache[player]
                if not esp then
                    esp = ensureEsp(player)
                end

                local isAlive = pRoot ~= nil and pHum ~= nil and pHum.Health > 0
                local sameTeam = teamCheck and LocalPlayer.Team ~= nil and player.Team ~= nil and LocalPlayer.Team == player.Team

                if not isAlive or sameTeam then
                    hideEspEntry(esp)
                else
                    local worldPos = pRoot.Position
                    local dist = (camPos - worldPos).Magnitude
                    if dist > maxDist then
                        hideEspEntry(esp)
                    else
                        -- Single viewport projection (mobile-friendly)
                        local pos, onScreen = cam:WorldToViewportPoint(worldPos)
                        onScreen = onScreen == true and pos.Z > 0
                        local distI = math.floor(dist)

                        -- Project real head + feet so the box matches the character on screen.
                        -- Far targets get a SMALL box. No distance formula that inflates them.
                        local head = asPart(pChar:FindFirstChild("Head"))
                        local topWorld = head and (head.Position + Vector3.new(0, head.Size.Y * 0.55, 0))
                            or (worldPos + Vector3.new(0, 2.4, 0))
                        local hip = (pHum and pHum.HipHeight) or 2
                        local botWorld = worldPos - Vector3.new(0, hip + (head and 1.6 or 2.2), 0)
                        local top2, topOn = cam:WorldToViewportPoint(topWorld)
                        local bot2, botOn = cam:WorldToViewportPoint(botWorld)
                        local cx, topY, botY, boxWidth, boxHeight
                        if topOn and botOn and top2.Z > 0 and bot2.Z > 0 then
                            local y0 = math.min(top2.Y, bot2.Y)
                            local y1 = math.max(top2.Y, bot2.Y)
                            boxHeight = math.clamp(y1 - y0, 2, 280)
                            boxWidth = math.clamp(boxHeight * 0.48, 2, 140)
                            topY = y0
                            botY = y1
                            cx = (top2.X + bot2.X) * 0.5
                        else
                            -- Off-screen / failed projection: tiny fallback, never a giant box
                            local px = math.clamp(900 / math.max(dist, 1), 2, 36)
                            boxHeight = px
                            boxWidth = px * 0.48
                            topY = pos.Y - boxHeight * 0.55
                            botY = pos.Y + boxHeight * 0.45
                            cx = pos.X
                        end

                        if esp.Box then
                            local show = wantBox and onScreen
                            esp.Box.Visible = show
                            if show then
                                esp.Box.Size = Vector2.new(boxWidth, boxHeight)
                                esp.Box.Position = Vector2.new(cx - boxWidth * 0.5, topY)
                                esp.Box.Color = colBoxes
                                esp.Box.Thickness = math.clamp(thickBoxes * math.clamp(boxHeight / 36, 0.35, 1), 1, thickBoxes)
                            end
                        end

                        if esp.HealthBarBg and esp.HealthBarFill then
                            local showHb = wantHp and onScreen
                            esp.HealthBarBg.Visible = showHb
                            esp.HealthBarFill.Visible = showHb
                            if showHb then
                                local healthPct = math.clamp(pHum.Health / math.max(pHum.MaxHealth, 1), 0, 1)
                                local hbHeight = math.max(1, boxHeight * healthPct)
                                local barW = math.clamp(boxHeight * 0.07 * thickHealth, 1, 6)
                                local hbX = cx - boxWidth * 0.5 - (barW + 2)
                                esp.HealthBarBg.Size = Vector2.new(barW, boxHeight)
                                esp.HealthBarBg.Position = Vector2.new(hbX, topY)
                                esp.HealthBarFill.Size = Vector2.new(barW, hbHeight)
                                esp.HealthBarFill.Position = Vector2.new(hbX, topY + (boxHeight - hbHeight))
                                -- Blend health gradient with chosen Health ESP color
                                local r = colHealth.R * 255
                                local g = colHealth.G * 255
                                local b = colHealth.B * 255
                                esp.HealthBarFill.Color = Color3.fromRGB(
                                    math.floor(r * (1 - healthPct) + 255 * healthPct * 0.15),
                                    math.floor(g * healthPct + (1 - healthPct) * 40),
                                    math.floor(b * 0.35 + 40)
                                )
                            end
                        end

                        if esp.Tracer then
                            local showTr = wantTr and onScreen
                            esp.Tracer.Visible = showTr
                            if showTr then
                                esp.Tracer.From = Vector2.new(vsX * 0.5, vsY)
                                esp.Tracer.To = Vector2.new(cx, botY)
                                esp.Tracer.Color = colTrace
                                esp.Tracer.Thickness = math.clamp(thickTrace * math.clamp(boxHeight / 40, 0.4, 1), 1, thickTrace)
                            end
                        end

                        if esp.Billboard and esp.BillText then
                            local showBill = wantNames or wantDist
                            esp.Billboard.Enabled = showBill
                            if showBill then
                                esp.Billboard.MaxDistance = maxDist
                                esp.Billboard.Adornee = pRoot
                                local nameScale = math.clamp((boxHeight or 20) / 52, 0.32, 1)
                                esp.Billboard.Size = UDim2.new(0, math.floor(150 * nameScale), 0, math.floor(26 * nameScale))
                                esp.BillText.TextSize = math.clamp(math.floor(13 * nameScale), 8, 14)
                                local nameStr = wantNames and player.Name or ""
                                if wantDist then
                                    if nameStr ~= "" then nameStr = nameStr .. " " end
                                    nameStr = nameStr .. "[" .. distI .. "m]"
                                end
                                esp.BillText.Text = nameStr
                                esp.BillText.TextColor3 = (wantNames and colNames) or colDist or colBoxes
                            else
                                esp.Billboard.Adornee = nil
                            end
                        end

                        if esp.Cham then
                            if wantCham and pChar then
                                if not esp.Cham.Enabled or esp.Cham.Adornee ~= pChar then
                                    esp.Cham.Enabled = true
                                    esp.Cham.Adornee = pChar
                                end
                                esp.Cham.FillColor = colCham
                                esp.Cham.OutlineColor = colCham
                            else
                                if esp.Cham.Enabled then
                                    esp.Cham.Enabled = false
                                    esp.Cham.Adornee = nil
                                end
                            end
                            if esp.Outline then
                                if wantOutline and pChar then
                                    if not esp.Outline.Enabled or esp.Outline.Adornee ~= pChar then
                                        esp.Outline.Enabled = true
                                        esp.Outline.Adornee = pChar
                                    end
                                    esp.Outline.OutlineColor = colOutline
                                    esp.Outline.FillTransparency = 1
                                    esp.Outline.OutlineTransparency = 0
                                else
                                    if esp.Outline.Enabled then
                                        esp.Outline.Enabled = false
                                        esp.Outline.Adornee = nil
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end)

    Players.PlayerRemoving:Connect(function(player)
        destroyEsp(player)
    end)


end
setupESPSystem()

-- Prevent character stuck under map after inject / respawn
LocalPlayer.CharacterAdded:Connect(function(char)
    task.defer(function()
        task.wait(0.35)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and not S.hipHeightEnabled then
            local d = S._defaultHipHeight
            if d == nil then
                d = (hum.RigType == Enum.HumanoidRigType.R6) and 0 or 2
            end
            -- Only correct clearly broken values
            if hum.HipHeight < -1 or hum.HipHeight > 100 then
                pcall(function() hum.HipHeight = d end)
            end
        end
    end)
end)

local function setupPhysicsLoops()
    local function rebuildNoclipCache(char)
        S._noclipParts = {}
        if not char then return end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                table.insert(S._noclipParts, part)
            end
        end
    end
    if LocalPlayer.Character then
        rebuildNoclipCache(LocalPlayer.Character)
    end
    LocalPlayer.CharacterAdded:Connect(function(char)
        task.defer(function()
            task.wait(0.3)
            rebuildNoclipCache(char)
        end)
    end)

    RunService.Stepped:Connect(function()
        -- Mobile: run collision disable every other step
        if S.isMobile then
            S._stepCtr = (S._stepCtr or 0) + 1
            local needEvery = S.flyActive or S.touchFlingActive
            if not needEvery and (S._stepCtr % 3) ~= 0 then
                return
            end
            if not needEvery and not S.noclipActive and not S.hipHeightEnabled and not S.speedEnabled then
                if (S._stepCtr % 6) ~= 0 then return end
            end
        end

        if S.noclipActive then
            local parts = S._noclipParts
            if parts then
                for i = 1, #parts do
                    local part = parts[i]
                    if part and part.Parent then
                        part.CanCollide = false
                    end
                end
            else
                local char = LocalPlayer.Character
                if char then rebuildNoclipCache(char) end
            end
        end

        -- HipHeight maintain (works with Anti Fling)
        if S.hipHeightEnabled then
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                pcall(function()
                    -- Clamp: extreme negatives glitch R15 (Bugs.png)
                    local v = math.clamp(tonumber(S.hipHeightVal) or 0, -5, 50)
                    if math.abs(hum.HipHeight - v) > 0.05 then
                        hum.HipHeight = v
                    end
                end)
            end
        end

        -- Vehicle Noclip (keeps wheels/ground contact intact & restores collision on disable)
        if S.vehicleNoclipActive then
            local seat = getOccupiedSeat()
            if seat then
                local root, model = getVehicleRoot(seat)
                if S._vNoclipSeat ~= seat then
                    if S._vNoclipSaved then
                        for p, orig in pairs(S._vNoclipSaved) do
                            if p and p.Parent then pcall(function() p.CanCollide = orig end) end
                        end
                    end
                    S._vNoclipSeat = seat
                    S._vNoclipSaved = {}
                    S._vNoclipParts = {}
                    local target = model or seat.Parent
                    local function registerPart(part)
                        if not part or not part:IsA("BasePart") then return end
                        if S._vNoclipSaved[part] ~= nil then return end
                        local lname = string.lower(part.Name or "")
                        -- Keep wheels/tires collidable so the car stays on top of the road
                        if string.find(lname, "wheel", 1, true)
                            or string.find(lname, "tire", 1, true)
                            or string.find(lname, "tyre", 1, true) then
                            return
                        end
                        S._vNoclipSaved[part] = part.CanCollide
                        table.insert(S._vNoclipParts, part)
                    end
                    if target then
                        if target:IsA("BasePart") then registerPart(target) end
                        for _, part in ipairs(target:GetDescendants()) do
                            registerPart(part)
                        end
                    end
                    registerPart(seat)
                end
                local parts = S._vNoclipParts
                if parts then
                    for i = 1, #parts do
                        local part = parts[i]
                        if part and part.Parent and part.CanCollide then
                            part.CanCollide = false
                        end
                    end
                end
                -- Safety floor check: prevent vehicles without named wheels from falling under the ground
                if root and root:IsA("BasePart") and not S.vehicleFlyActive then
                    local vel = root.AssemblyLinearVelocity
                    if vel.Y < -1 then
                        local params = RaycastParams.new()
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        local ignore = {}
                        if model then table.insert(ignore, model) end
                        if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
                        params.FilterDescendantsInstances = ignore
                        local hit = Workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -10, 0), params)
                        if hit and (root.Position.Y - hit.Position.Y) < 2.2 then
                            pcall(function()
                                root.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
                            end)
                        end
                    end
                end
            else
                if S._vNoclipSaved then
                    for p, orig in pairs(S._vNoclipSaved) do
                        if p and p.Parent then pcall(function() p.CanCollide = orig end) end
                    end
                    S._vNoclipSaved = {}
                end
                S._vNoclipSeat = nil
                S._vNoclipParts = nil
            end
        elseif S._vNoclipSeat or (S._vNoclipSaved and next(S._vNoclipSaved) ~= nil) then
            if S._vNoclipSaved then
                for p, orig in pairs(S._vNoclipSaved) do
                    if p and p.Parent then pcall(function() p.CanCollide = orig end) end
                end
                S._vNoclipSaved = {}
            end
            S._vNoclipSeat = nil
            S._vNoclipParts = nil
        end
    end)

    -- Vehicle Fly loop
    RunService.Heartbeat:Connect(function()
        if not S.vehicleFlyActive then
            if S.vFlyBv then pcall(function() S.vFlyBv:Destroy() end); S.vFlyBv = nil end
            if S.vFlyBg then pcall(function() S.vFlyBg:Destroy() end); S.vFlyBg = nil end
            return
        end

        local seat = getOccupiedSeat()
        if not seat then
            if S.vFlyBv then pcall(function() S.vFlyBv:Destroy() end); S.vFlyBv = nil end
            if S.vFlyBg then pcall(function() S.vFlyBg:Destroy() end); S.vFlyBg = nil end
            return
        end

        local root = getVehicleRoot(seat)
        if not root then root = seat end

        if not S.vFlyBv or S.vFlyBv.Parent ~= root then
            if S.vFlyBv then pcall(function() S.vFlyBv:Destroy() end) end
            if S.vFlyBg then pcall(function() S.vFlyBg:Destroy() end) end
            S.vFlyBv = Instance.new("BodyVelocity")
            S.vFlyBv.Name = "V0ID_VFlyVel"
            S.vFlyBv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            S.vFlyBv.Velocity = Vector3.new(0, 0, 0)
            S.vFlyBv.Parent = root
            S.vFlyBg = Instance.new("BodyGyro")
            S.vFlyBg.Name = "V0ID_VFlyGyro"
            S.vFlyBg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
            S.vFlyBg.P = 3e4
            S.vFlyBg.Parent = root
        end

        local cam = getCamera() or Workspace.CurrentCamera
        if not cam then return end

        local moveDir = Vector3.new(0, 0, 0)
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir = moveDir + cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir = moveDir - cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir = moveDir - cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir = moveDir + cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir = moveDir + Vector3.new(0, 1, 0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
            moveDir = moveDir - Vector3.new(0, 1, 0)
        end
        local myHum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if myHum and myHum.MoveDirection.Magnitude > 0.05 then
            moveDir = moveDir + myHum.MoveDirection
        end

        if moveDir.Magnitude > 0 then
            moveDir = moveDir.Unit
        end

        S.vFlyBv.Velocity = moveDir * S.vehicleFlySpeed
        S.vFlyBg.CFrame = CFrame.new(root.Position, root.Position + cam.CFrame.LookVector)

        -- Kill native vehicle physics so fly is smooth
        pcall(function()
            root.AssemblyLinearVelocity = S.vFlyBv.Velocity
            root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        end)
    end)
end

-- Rainbow / Galaxy color animations (FOV + ESP + Avatar)
task.spawn(function()
    local hue = 0
    while true do
        local dt = task.wait(0.03)
        hue = (hue + dt * 0.35) % 1

        -- FOV rainbow
        if aimbot and aimbot.fovRainbow and aimbot.fovCircle then
            local col = Color3.fromHSV(hue, 1, 1)
            aimbot.fovColor = col
            pcall(function() aimbot.fovCircle.Color = col end)
        end

        -- ESP color modes
        if S.espColorMode == "rainbow" then
            S.espCustomColor = Color3.fromHSV(hue, 1, 1)
        elseif S.espColorMode == "galaxy" then
            local pal = {
                Color3.fromRGB(18, 10, 48),
                Color3.fromRGB(40, 18, 110),
                Color3.fromRGB(16, 48, 140),
                Color3.fromRGB(110, 40, 190),
                Color3.fromRGB(210, 220, 255),
            }
            local t = (hue * #pal)
            local i0 = math.floor(t) % #pal
            local f = t - math.floor(t)
            S.espCustomColor = pal[i0 + 1]:Lerp(pal[(i0 + 1) % #pal + 1], f)
        end

        -- Trail live color update
        if S._trailInstance and S._trailInstance.Parent then
            if S.rainbowTrail then
                local c0 = Color3.fromHSV(hue, 1, 1)
                local c1 = Color3.fromHSV((hue + 0.2) % 1, 1, 1)
                local c2 = Color3.fromHSV((hue + 0.4) % 1, 1, 1)
                pcall(function()
                    S._trailInstance.Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, c0),
                        ColorSequenceKeypoint.new(0.5, c1),
                        ColorSequenceKeypoint.new(1, c2),
                    })
                end)
            elseif S.galaxyTrail and S._trailLayers then
                local pal = {
                    Color3.fromRGB(8, 6, 28),
                    Color3.fromRGB(36, 16, 90),
                    Color3.fromRGB(16, 40, 120),
                    Color3.fromRGB(90, 36, 170),
                    Color3.fromRGB(220, 230, 255),
                    Color3.fromRGB(20, 14, 50),
                }
                local function shift(i, phase)
                    local t = (hue * 2 + phase) % #pal
                    local i0 = math.floor(t)
                    local f = t - i0
                    local a = pal[(i0 + i) % #pal + 1]
                    local b = pal[(i0 + i + 1) % #pal + 1]
                    return a:Lerp(b, f)
                end
                for li, tr in ipairs(S._trailLayers) do
                    if tr and tr.Parent then
                        pcall(function()
                            tr.Color = ColorSequence.new({
                                ColorSequenceKeypoint.new(0, shift(li, 0)),
                                ColorSequenceKeypoint.new(0.5, shift(li + 1, 0.4)),
                                ColorSequenceKeypoint.new(1, shift(li + 2, 0.8)),
                            })
                        end)
                    end
                end
            end
        end

        -- Avatar rainbow / galaxy (all BaseParts)
        if S.rainbowAvatar or S.galaxyAvatar then
            local doAv = true
            if S.isMobile then
                S._avAccum = (S._avAccum or 0) + 1
                doAv = (S._avAccum % 3) == 0
            end
            local char = doAv and LocalPlayer.Character
            if char then
                if not S._avatarColorBackup then
                    S._avatarColorBackup = {}
                    S._avatarMaterialBackup = {}
                    for _, d in ipairs(char:GetDescendants()) do
                        if d:IsA("BasePart") then
                            S._avatarColorBackup[d] = d.Color
                            S._avatarMaterialBackup[d] = d.Material
                        end
                    end
                end
                if S.rainbowAvatar then
                    local col = Color3.fromHSV(hue, 1, 1)
                    for _, d in ipairs(char:GetDescendants()) do
                        if d:IsA("BasePart") then
                            pcall(function()
                                d.Color = col
                                d.Material = Enum.Material.Neon
                            end)
                        end
                    end
                else
                    -- Galaxy: deep space palette, per-part nebula colors (not full rainbow)
                    local galaxyPalette = {
                        Color3.fromRGB(8, 6, 28),
                        Color3.fromRGB(20, 12, 55),
                        Color3.fromRGB(45, 20, 100),
                        Color3.fromRGB(70, 30, 140),
                        Color3.fromRGB(25, 50, 120),
                        Color3.fromRGB(15, 80, 160),
                        Color3.fromRGB(90, 40, 180),
                        Color3.fromRGB(160, 60, 220),
                        Color3.fromRGB(40, 20, 90),
                        Color3.fromRGB(10, 30, 70),
                        Color3.fromRGB(120, 50, 200),
                        Color3.fromRGB(30, 100, 180),
                    }
                    local n = #galaxyPalette
                    local t = hue * n
                    local parts = {}
                    for _, d in ipairs(char:GetDescendants()) do
                        if d:IsA("BasePart") then
                            table.insert(parts, d)
                        end
                    end
                    for idx, d in ipairs(parts) do
                        local phase = t + (idx - 1) * 0.37
                        local i0 = math.floor(phase) % n
                        local i1 = (i0 + 1) % n
                        local f = phase - math.floor(phase)
                        local a, b = galaxyPalette[i0 + 1], galaxyPalette[i1 + 1]
                        local col = a:Lerp(b, f)
                        pcall(function()
                            d.Color = col
                            d.Material = Enum.Material.Neon
                        end)
                    end
                end
            end
        end
    end
end)

setupPhysicsLoops()

