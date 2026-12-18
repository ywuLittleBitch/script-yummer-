--========================================================
-- YUMMER ESP
-- EASY CONFIG
--========================================================
local YUMMER_CONFIG = {
    Name = "Yummer ESP",

    -- Put your image in the executor workspace and change only this path.
    -- Examples:
    --   "workspace/yummer.png"
    --   "workspace/yummer.jpg"
    CustomIconPath = "workspace/yummer.png",

    -- You can also put an RBX asset ID here if you don't want a local file.
    -- Example: "rbxassetid://123456789"
    CustomIconAsset = "",

    -- Set false to use the generated fallback icon instead.
    UseCustomIcon = true,

    -- Opacity tuning for the background / hub surfaces.
    BackgroundImageTransparency = 0,
    BackgroundOverlayTransparency = 0.88,
    MainPanelTransparency = 0.03,
    SidebarTransparency = 0.06,
    TopBarTransparency = 0.05,
    CardTransparency = 0.06,

    -- Background:
    -- "rbxassetid://123456789"
    -- "123456789"
    -- "workspace/background.png"
    Background = "",

    -- Delete key toggles the whole hub.
    ToggleKey = Enum.KeyCode.Delete,

    -- Launcher is intentionally icon-only.
    LauncherWidth = 58,
    LauncherHeight = 58,
}

local function TryGetCustomAsset(Path)
    local Functions = {
        (typeof(getcustomasset) == "function" and getcustomasset or nil),
        (typeof(getsynasset) == "function" and getsynasset or nil),
        (typeof(getcustomassetfromblob) == "function" and getcustomassetfromblob or nil),
    }

    if not Path or tostring(Path) == "" then
        return nil
    end

    local Candidates = {}
    local Input = tostring(Path)

    table.insert(Candidates, Input)

    -- Executors differ in how their workspace path is represented.
    if string.sub(Input, 1, 10) == "workspace/" then
        table.insert(
            Candidates,
            string.sub(Input, 11)
        )
    elseif not string.find(Input, "[\\/]") then
        table.insert(
            Candidates,
            "workspace/" .. Input
        )
    end

    for _, Candidate in ipairs(Candidates) do
        for _, Function in ipairs(Functions) do
            if typeof(Function) == "function" then
                local Success, Result =
                    pcall(
                        Function,
                        Candidate
                    )

                if Success
                    and typeof(Result) == "string"
                    and Result ~= "" then

                    return Result
                end
            end
        end
    end

    return nil
end

local function ResolveImageAsset(Value)
    if Value == nil then
        return nil
    end

    local Input = tostring(Value)

    if Input == ""
        or Input == "rbxassetid://0" then

        return nil
    end

    if string.sub(
        Input,
        1,
        13
    ) == "rbxassetid://" then

        return Input
    end

    if tonumber(Input) then
        return "rbxassetid://" .. Input
    end

    return TryGetCustomAsset(
        Input
    )
end

local function ApplyBackgroundAsset(
    ImageObject,
    Asset
)
    if not ImageObject then
        return
    end

    if Asset then
        ImageObject.Image = Asset
        ImageObject.Visible = true
    else
        ImageObject.Image = ""
        ImageObject.Visible = false
    end
end

local YUMMER_ICON_ASSET = nil

if YUMMER_CONFIG.UseCustomIcon then
    if YUMMER_CONFIG.CustomIconAsset
        and tostring(YUMMER_CONFIG.CustomIconAsset) ~= "" then

        YUMMER_ICON_ASSET =
            ResolveImageAsset(
                YUMMER_CONFIG.CustomIconAsset
            )
    end

    if not YUMMER_ICON_ASSET then
        YUMMER_ICON_ASSET =
            ResolveImageAsset(
                YUMMER_CONFIG.CustomIconPath
            )
    end
end

--========================================================
-- CLEAN HUB
-- LEGACY-STYLE FULL BUILD
-- WORKSPACE / GLOBAL SEARCH / PLAYERS / DETAILS / ESP
-- READ ONLY
--
-- IMPORTANT:
-- This is a single self-contained file.
-- The exact old ~3k-line source was not present in the
-- available files, so this build preserves the current
-- Clean Hub architecture while restoring the requested
-- Explorer behavior and adding the new features.
--========================================================

--========================================================
-- SERVICES
--========================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

--========================================================
-- LOCAL PLAYER
--========================================================

local LocalPlayer = Players.LocalPlayer

if not LocalPlayer then
    return
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

--========================================================
-- REMOVE PREVIOUS BUILD
--========================================================

local OldGui = PlayerGui:FindFirstChild("CleanHub")

if OldGui then
    OldGui:Destroy()
end

--========================================================
-- THEME
--========================================================

local Theme = {
    Background = Color3.fromRGB(18, 18, 22),
    Sidebar = Color3.fromRGB(14, 14, 17),
    TopBar = Color3.fromRGB(22, 22, 27),

    Card = Color3.fromRGB(27, 27, 33),
    CardHover = Color3.fromRGB(36, 36, 44),

    Accent = Color3.fromRGB(114, 96, 255),

    TextPrimary = Color3.fromRGB(240, 240, 245),
    TextSecond = Color3.fromRGB(150, 150, 160),

    Stroke = Color3.fromRGB(40, 40, 48),

    Danger = Color3.fromRGB(210, 70, 70),
    Success = Color3.fromRGB(80, 200, 120),
}

--========================================================
-- STATE
--========================================================

local CurrentPage = "Home"
local CurrentObject = workspace
local WorkspaceQuery = ""

local WorkspaceHistory = {}
local WorkspaceHistoryIndex = 0

local MainDragging = false
local MainDragStart = nil
local MainStartPosition = nil

local DetailDragging = false
local DetailDragStart = nil
local DetailStartPosition = nil

local MainResizing = false
local MainResizeStart = nil
local MainResizeStartSize = nil

local DetailResizing = false
local DetailResizeStart = nil
local DetailResizeStartSize = nil

local DetailVisible = false
local HubVisible = true
local LauncherVisible = false

-- Editable property overrides. Locked values are reapplied if the game changes them.
local LockedProperties = {}
local PropertyConnections = {}
local PropertyWriteGuard = false

local ESPObjects = {}
local GlobalESPParts = {}
local GlobalESPPlayers = false
local GlobalESPAll = false
local GlobalESPBusy = false

-- Very large practical render distance. Actual visibility is still subject
-- to Roblox streaming/networking and whether the instance exists client-side.
local ESP_RANGE = 1000000000
local ESP_FILL_TRANSPARENCY = 0.22
local ESP_OUTLINE_TRANSPARENCY = 0

local ESPColor = Color3.fromRGB(0, 255, 140)

--========================================================
-- SAFE HELPERS
--========================================================

local function SafeCall(Function)
    local Success, Result = pcall(Function)

    if Success then
        return true, Result
    end

    return false, nil
end

local function SafeProperty(Object, PropertyName)
    local Success, Value = pcall(function()
        return Object[PropertyName]
    end)

    if Success then
        return true, Value
    end

    return false, nil
end

local function SafeChildren(Object)
    local Success, Result = pcall(function()
        return Object:GetChildren()
    end)

    if Success and Result then
        return Result
    end

    return {}
end

local function SafeDescendants(Object)
    local Success, Result = pcall(function()
        return Object:GetDescendants()
    end)

    if Success and Result then
        return Result
    end

    return {}
end

local function SafeIsA(Object, ClassName)
    local Success, Result = pcall(function()
        return Object:IsA(ClassName)
    end)

    if Success then
        return Result
    end

    return false
end

local function GetFullPath(Object)
    local Success, Result = pcall(function()
        return Object:GetFullName()
    end)

    if Success then
        return Result
    end

    return tostring(Object.Name)
end

local function GetDebugId(Object)
    local Success, Result = pcall(function()
        return Object:GetDebugId()
    end)

    if Success then
        return tostring(Result)
    end

    return "Unavailable"
end

local function FormatValue(Value)
    if Value == nil then
        return "nil"
    end

    local ValueType = typeof(Value)

    if ValueType == "Instance" then
        return GetFullPath(Value)
    end

    if ValueType == "Color3" then
        return string.format(
            "RGB(%d, %d, %d)",
            math.round(Value.R * 255),
            math.round(Value.G * 255),
            math.round(Value.B * 255)
        )
    end

    if ValueType == "Vector2" then
        return string.format(
            "(%.3f, %.3f)",
            Value.X,
            Value.Y
        )
    end

    if ValueType == "Vector3" then
        return string.format(
            "(%.3f, %.3f, %.3f)",
            Value.X,
            Value.Y,
            Value.Z
        )
    end

    if ValueType == "CFrame" then
        local P = Value.Position

        return string.format(
            "CFrame(%.3f, %.3f, %.3f)",
            P.X,
            P.Y,
            P.Z
        )
    end

    return tostring(Value)
end

local function FindFirstRenderable(Object)
    if SafeIsA(Object, "BasePart") then
        return Object
    end

    if SafeIsA(Object, "Model") then
        return Object
    end

    for _, Descendant in ipairs(SafeDescendants(Object)) do
        if SafeIsA(Descendant, "BasePart") then
            return Descendant
        end

        if SafeIsA(Descendant, "Model") then
            return Descendant
        end
    end

    return nil
end

--========================================================
-- SCREEN GUI
--========================================================

local ScreenGui = Instance.new("ScreenGui")

ScreenGui.Name = "CleanHub"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true

-- Very high ordering inside PlayerGui.
ScreenGui.DisplayOrder = 999999

ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global

ScreenGui.Parent = PlayerGui

--========================================================
-- YUMMER LAUNCHER / ICON
--========================================================

local Launcher = Instance.new("TextButton")
Launcher.Name = "YummerLauncher"
Launcher.Size = UDim2.fromOffset(58, 58)
Launcher.Position = UDim2.fromOffset(16, 16)
Launcher.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
Launcher.BackgroundTransparency = 0.05
Launcher.BorderSizePixel = 0
Launcher.Text = ""
Launcher.AutoButtonColor = false
Launcher.Visible = false
Launcher.ZIndex = 5000
Launcher.Parent = ScreenGui

local LauncherCorner = Instance.new("UICorner")
LauncherCorner.CornerRadius = UDim.new(0, 16)
LauncherCorner.Parent = Launcher

local LauncherStroke = Instance.new("UIStroke")
LauncherStroke.Thickness = 2
LauncherStroke.Color = Theme.Accent
LauncherStroke.Transparency = 0.05
LauncherStroke.Parent = Launcher

local LauncherIcon = Instance.new("ImageLabel")
LauncherIcon.Name = "Icon"
LauncherIcon.Size = UDim2.fromOffset(42, 42)
LauncherIcon.Position = UDim2.fromOffset(12, 12)
LauncherIcon.BackgroundTransparency = 1
LauncherIcon.ScaleType = Enum.ScaleType.Fit
LauncherIcon.ZIndex = 5010
LauncherIcon.Parent = Launcher

if YUMMER_ICON_ASSET then
    LauncherIcon.Image = YUMMER_ICON_ASSET
    LauncherIcon.Visible = true
else
    -- Fallback if getcustomasset/getsynasset is unavailable.
    local IconFallback = Instance.new("Frame")
    IconFallback.Size = UDim2.fromOffset(34, 34)
    IconFallback.Position = UDim2.fromOffset(16, 16)
    IconFallback.BackgroundColor3 = Theme.Accent
    IconFallback.BorderSizePixel = 0
    IconFallback.ZIndex = 5010
    IconFallback.Parent = Launcher

    local FallbackCorner = Instance.new("UICorner")
    FallbackCorner.CornerRadius = UDim.new(0, 10)
    FallbackCorner.Parent = IconFallback

    local FallbackText = Instance.new("TextLabel")
    FallbackText.Size = UDim2.fromScale(1, 1)
    FallbackText.BackgroundTransparency = 1
    FallbackText.Text = "Y"
    FallbackText.TextColor3 = Color3.fromRGB(255, 255, 255)
    FallbackText.Font = Enum.Font.GothamBlack
    FallbackText.TextSize = 21
    FallbackText.ZIndex = 5011
    FallbackText.Parent = IconFallback
end

local LauncherTitle = Instance.new("TextLabel")
LauncherTitle.Size = UDim2.new(1, -125, 0, 24)
LauncherTitle.Position = UDim2.fromOffset(66, 10)
LauncherTitle.BackgroundTransparency = 1
LauncherTitle.Text = YUMMER_CONFIG.Name
LauncherTitle.TextColor3 = Color3.fromRGB(245, 245, 250)
LauncherTitle.TextXAlignment = Enum.TextXAlignment.Left
LauncherTitle.Font = Enum.Font.GothamBold
LauncherTitle.TextSize = 17
LauncherTitle.ZIndex = 5010
LauncherTitle.Parent = Launcher

local LauncherSub = Instance.new("TextLabel")
LauncherSub.Size = UDim2.new(1, -125, 0, 18)
LauncherSub.Position = UDim2.fromOffset(66, 34)
LauncherSub.BackgroundTransparency = 1
LauncherSub.Text = "ESP"
LauncherSub.TextColor3 = Theme.Accent
LauncherSub.TextXAlignment = Enum.TextXAlignment.Left
LauncherSub.Font = Enum.Font.GothamMedium
LauncherSub.TextSize = 10
LauncherSub.ZIndex = 5010
LauncherSub.Parent = Launcher

local LauncherCloseHint = Instance.new("TextLabel")
LauncherCloseHint.Size = UDim2.fromOffset(42, 40)
LauncherCloseHint.Position = UDim2.new(1, -52, 0, 13)
LauncherCloseHint.BackgroundTransparency = 1
LauncherCloseHint.Text = "DEL"
LauncherCloseHint.TextColor3 = Theme.TextSecond
LauncherCloseHint.Font = Enum.Font.GothamBold
LauncherCloseHint.TextSize = 10
LauncherCloseHint.ZIndex = 5010
LauncherCloseHint.Parent = Launcher

-- When the environment exposes a dedicated UI container,
-- prefer it so the Hub remains above ordinary PlayerGui UI.
pcall(function()
    if typeof(gethui) == "function" then
        local UIContainer = gethui()
        if UIContainer then
            ScreenGui.Parent = UIContainer
        end
    end
end)

--========================================================
-- MAIN WINDOW
--========================================================

local Main = Instance.new("Frame")

Main.Name = "Main"

Main.Size = UDim2.fromOffset(
    700,
    500
)

Main.Position = UDim2.new(
    0.5,
    -350,
    0.5,
    -250
)

Main.BackgroundColor3 = Theme.Background
Main.BorderSizePixel = 0
Main.ClipsDescendants = true

local HubBackground = Instance.new("ImageLabel")
HubBackground.Name = "HubBackground"
HubBackground.Size = UDim2.fromScale(1, 1)
HubBackground.Position = UDim2.fromScale(0, 0)
HubBackground.BackgroundTransparency = 1
HubBackground.BorderSizePixel = 0
HubBackground.ScaleType = Enum.ScaleType.Crop
HubBackground.ImageTransparency =
    YUMMER_CONFIG.BackgroundImageTransparency
HubBackground.AnchorPoint = Vector2.new(0.5, 0.5)
HubBackground.Position = UDim2.fromScale(0.5, 0.5)
HubBackground.ZIndex = 0
HubBackground.Parent = Main

local HubBackgroundOverlay = Instance.new("Frame")
HubBackgroundOverlay.Name = "BackgroundOverlay"
HubBackgroundOverlay.Size = UDim2.fromScale(1, 1)
HubBackgroundOverlay.BackgroundColor3 = Theme.Background
HubBackgroundOverlay.BackgroundTransparency =
    YUMMER_CONFIG.BackgroundOverlayTransparency
HubBackgroundOverlay.BorderSizePixel = 0
HubBackgroundOverlay.ZIndex = 1
HubBackgroundOverlay.Active = false
HubBackgroundOverlay.Parent = Main

local InitialBackground = ResolveImageAsset(
    YUMMER_CONFIG.Background
)

ApplyBackgroundAsset(
    HubBackground,
    InitialBackground
)

Main.BackgroundTransparency =
    InitialBackground
    and YUMMER_CONFIG.MainPanelTransparency
    or 0

Main.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")

MainCorner.CornerRadius =
    UDim.new(
        0,
        10
    )

MainCorner.Parent = Main

local MainStroke = Instance.new("UIStroke")

MainStroke.Thickness = 1
MainStroke.Color = Theme.Stroke

MainStroke.Parent = Main

local MainResizeHandle = Instance.new("TextButton")
MainResizeHandle.Name = "ResizeHandle"
MainResizeHandle.Size = UDim2.fromOffset(18, 18)
MainResizeHandle.Position = UDim2.new(1, -18, 1, -18)
MainResizeHandle.BackgroundTransparency = 1
MainResizeHandle.Text = "↘"
MainResizeHandle.TextColor3 = Theme.TextSecond
MainResizeHandle.Font = Enum.Font.GothamBold
MainResizeHandle.TextSize = 15
MainResizeHandle.AutoButtonColor = false
MainResizeHandle.ZIndex = 250
MainResizeHandle.Parent = Main

--========================================================
-- TOP BAR
--========================================================

local TopBar = Instance.new("Frame")

TopBar.Name = "TopBar"

TopBar.Size =
    UDim2.new(
        1,
        0,
        0,
        40
    )

TopBar.BackgroundColor3 = Theme.TopBar
TopBar.BackgroundTransparency =
    YUMMER_CONFIG.TopBarTransparency
TopBar.BorderSizePixel = 0
TopBar.Active = true

TopBar.ZIndex = 50

TopBar.Parent = Main

local TopFix = Instance.new("Frame")

TopFix.Size =
    UDim2.new(
        1,
        0,
        0,
        10
    )

TopFix.Position =
    UDim2.new(
        0,
        0,
        1,
        -10
    )

TopFix.BackgroundColor3 = Theme.TopBar
TopFix.BorderSizePixel = 0

TopFix.ZIndex = 20

TopFix.Parent = TopBar

local Dot = Instance.new("Frame")

Dot.Size =
    UDim2.fromOffset(
        8,
        8
    )

Dot.Position =
    UDim2.fromOffset(
        16,
        16
    )

Dot.BackgroundColor3 = Theme.Accent
Dot.BorderSizePixel = 0

Dot.ZIndex = 30

Dot.Parent = TopBar

local DotCorner = Instance.new("UICorner")

DotCorner.CornerRadius =
    UDim.new(
        1,
        0
    )

DotCorner.Parent = Dot

local MainIcon = Instance.new("ImageLabel")
MainIcon.Name = "YummerIcon"
MainIcon.Size = UDim2.fromOffset(24, 24)
MainIcon.Position = UDim2.fromOffset(10, 8)
MainIcon.BackgroundTransparency = 1
MainIcon.ScaleType = Enum.ScaleType.Fit
MainIcon.ZIndex = 30
MainIcon.Parent = TopBar

if YUMMER_ICON_ASSET then
    MainIcon.Image = YUMMER_ICON_ASSET
    MainIcon.Visible = true
else
    MainIcon.Visible = true

    local MainIconFallback = Instance.new("Frame")
    MainIconFallback.Size = UDim2.fromOffset(20, 20)
    MainIconFallback.Position = UDim2.fromOffset(2, 2)
    MainIconFallback.BackgroundColor3 = Theme.Accent
    MainIconFallback.BorderSizePixel = 0
    MainIconFallback.ZIndex = 31
    MainIconFallback.Parent = MainIcon

    local MainIconFallbackCorner = Instance.new("UICorner")
    MainIconFallbackCorner.CornerRadius = UDim.new(0, 6)
    MainIconFallbackCorner.Parent = MainIconFallback

    local MainIconFallbackText = Instance.new("TextLabel")
    MainIconFallbackText.Size = UDim2.fromScale(1, 1)
    MainIconFallbackText.BackgroundTransparency = 1
    MainIconFallbackText.Text = "Y"
    MainIconFallbackText.TextColor3 = Color3.fromRGB(255, 255, 255)
    MainIconFallbackText.Font = Enum.Font.GothamBlack
    MainIconFallbackText.TextSize = 13
    MainIconFallbackText.ZIndex = 32
    MainIconFallbackText.Parent = MainIconFallback
end

local Title = Instance.new("TextLabel")

Title.Size =
    UDim2.new(
        1,
        -100,
        1,
        0
    )

Title.Position =
    UDim2.fromOffset(
        42,
        0
    )

Title.BackgroundTransparency = 1

Title.Text = YUMMER_CONFIG.Name
Title.TextColor3 = Theme.TextPrimary

Title.TextXAlignment =
    Enum.TextXAlignment.Left

Title.Font =
    Enum.Font.GothamBold

Title.TextSize = 15

Title.ZIndex = 30

Title.Parent = TopBar

local Close = Instance.new("TextButton")

Close.Size =
    UDim2.fromOffset(
        30,
        28
    )

Close.Position =
    UDim2.new(
        1,
        -37,
        0,
        6
    )

Close.BackgroundColor3 = Theme.TopBar
Close.BorderSizePixel = 0

Close.Text = "×"
Close.TextColor3 = Theme.TextSecond

Close.Font =
    Enum.Font.GothamBold

Close.TextSize = 18

Close.AutoButtonColor = false

Close.ZIndex = 30

Close.Parent = TopBar

local CloseCorner = Instance.new("UICorner")

CloseCorner.CornerRadius =
    UDim.new(
        0,
        6
    )

CloseCorner.Parent = Close

Close.MouseEnter:Connect(function()
    Close.BackgroundColor3 = Theme.Danger
end)

Close.MouseLeave:Connect(function()
    Close.BackgroundColor3 = Theme.TopBar
end)

Close.MouseButton1Click:Connect(function()
    SetHubVisible(false)
end)

--========================================================
-- SIDEBAR
--========================================================

local Sidebar = Instance.new("Frame")

Sidebar.Name = "Sidebar"

Sidebar.Size =
    UDim2.new(
        0,
        145,
        1,
        -40
    )

Sidebar.Position =
    UDim2.fromOffset(
        0,
        40
    )

Sidebar.BackgroundColor3 =
    Theme.Sidebar
Sidebar.BackgroundTransparency =
    YUMMER_CONFIG.SidebarTransparency

Sidebar.BorderSizePixel = 0
Sidebar.Active = true

Sidebar.ZIndex = 100

Sidebar.Parent = Main

local SidebarPadding =
    Instance.new("UIPadding")

SidebarPadding.PaddingTop =
    UDim.new(
        0,
        10
    )

SidebarPadding.PaddingLeft =
    UDim.new(
        0,
        8
    )

SidebarPadding.PaddingRight =
    UDim.new(
        0,
        8
    )

SidebarPadding.Parent = Sidebar

local SidebarLayout =
    Instance.new("UIListLayout")

SidebarLayout.Padding =
    UDim.new(
        0,
        4
    )

SidebarLayout.SortOrder =
    Enum.SortOrder.LayoutOrder

SidebarLayout.Parent = Sidebar

--========================================================
-- CONTENT
--========================================================

local Content = Instance.new("Frame")

Content.Name = "Content"

Content.Size =
    UDim2.new(
        1,
        -145,
        1,
        -40
    )

Content.Position =
    UDim2.fromOffset(
        145,
        40
    )

Content.BackgroundTransparency = 1
Content.ZIndex = 10

Content.Parent = Main

--========================================================
-- PAGE SYSTEM
--========================================================

local Pages = {}
local SidebarButtons = {}

-- Forward declarations prevent Luau from treating these as globals.
local BuildWorkspace
local BuildPlayers

local function CreatePage(Name)
    local Page =
        Instance.new("Frame")

    Page.Name =
        Name .. "Page"

    Page.Size =
        UDim2.new(
            1,
            0,
            1,
            0
        )

    Page.BackgroundTransparency = 1
    Page.ZIndex = 20

    Page.Visible = false

    Page.Parent = Content

    Pages[Name] =
        Page

    return Page
end

local function SelectPage(Name)
    if not Pages[Name] then
        return
    end

    CurrentPage =
        Name

    for PageName, Page in pairs(Pages) do
        Page.Visible =
            PageName == Name
    end

    for ButtonName, Button in
        pairs(SidebarButtons) do

        local Selected =
            ButtonName == Name

        Button.BackgroundColor3 =
            Selected
            and Theme.Accent
            or Theme.Sidebar

        Button.TextColor3 =
            Selected
            and Color3.fromRGB(
                255,
                255,
                255
            )
            or Theme.TextSecond
    end

    if Name == "Players" then
        task.defer(
            BuildPlayers
        )
    end
end

local function CreateSidebarButton(
    Name,
    Text,
    Order
)

    local Button =
        Instance.new("TextButton")

    Button.Name = Name
    Button.LayoutOrder = Order

    Button.Size =
        UDim2.new(
            1,
            0,
            0,
            35
        )

    Button.BackgroundColor3 =
        Theme.Sidebar
    Button.BackgroundTransparency = 0

    Button.BorderSizePixel = 0
    Button.ZIndex = 110

    Button.Text = Text

    Button.TextColor3 =
        Theme.TextSecond

    Button.Font =
        Enum.Font.GothamMedium

    Button.TextSize = 13

    Button.AutoButtonColor = false

    Button.Parent = Sidebar

    local Corner =
        Instance.new("UICorner")

    Corner.CornerRadius =
        UDim.new(
            0,
            6
        )

    Corner.Parent = Button

    Button.MouseEnter:Connect(
        function()

            if CurrentPage ~= Name then

                Button.BackgroundColor3 =
                    Theme.CardHover

            end
        end
    )

    Button.MouseLeave:Connect(
        function()

            if CurrentPage ~= Name then

                Button.BackgroundColor3 =
                    Theme.Sidebar

            end
        end
    )

    Button.MouseButton1Click:Connect(
        function()

            SelectPage(
                Name
            )

        end
    )

    SidebarButtons[Name] =
        Button

    return Button
end

--========================================================
-- DETAIL PANEL
--========================================================

local DetailPanel =
    Instance.new("Frame")

DetailPanel.Name =
    "ItemPanel"

DetailPanel.Size =
    UDim2.fromOffset(
        500,
        560
    )

DetailPanel.Position =
    UDim2.fromOffset(
        740,
        80
    )

DetailPanel.BackgroundColor3 =
    Theme.Background
DetailPanel.BackgroundTransparency =
    YUMMER_CONFIG.MainPanelTransparency

DetailPanel.BorderSizePixel = 0

DetailPanel.Visible = false

DetailPanel.ZIndex = 100

DetailPanel.ClipsDescendants = true

local DetailBackground = nil

local DetailOverlay = nil

DetailPanel.Parent =
    ScreenGui

local DetailCorner =
    Instance.new("UICorner")

DetailCorner.CornerRadius =
    UDim.new(
        0,
        9
    )

DetailCorner.Parent =
    DetailPanel

local DetailStroke =
    Instance.new("UIStroke")

DetailStroke.Thickness = 1
DetailStroke.Color = Theme.Stroke

DetailStroke.Parent =
    DetailPanel

local DetailResizeHandle = Instance.new("TextButton")
DetailResizeHandle.Name = "ResizeHandle"
DetailResizeHandle.Size = UDim2.fromOffset(20, 20)
DetailResizeHandle.Position = UDim2.new(1, -20, 1, -20)
DetailResizeHandle.BackgroundTransparency = 1
DetailResizeHandle.Text = "↘"
DetailResizeHandle.TextColor3 = Theme.TextSecond
DetailResizeHandle.Font = Enum.Font.GothamBold
DetailResizeHandle.TextSize = 16
DetailResizeHandle.AutoButtonColor = false
DetailResizeHandle.ZIndex = 1250
DetailResizeHandle.Parent = DetailPanel

--========================================================
-- DETAIL HEADER
--========================================================

local DetailHeader =
    Instance.new("Frame")

DetailHeader.Name =
    "Header"

DetailHeader.Size =
    UDim2.new(
        1,
        0,
        0,
        40
    )

DetailHeader.BackgroundColor3 =
    Theme.TopBar

DetailHeader.BorderSizePixel = 0

DetailHeader.ZIndex = 110

DetailHeader.Parent =
    DetailPanel

local DetailTitle =
    Instance.new("TextLabel")

DetailTitle.Size =
    UDim2.new(
        1,
        -55,
        1,
        0
    )

DetailTitle.Position =
    UDim2.fromOffset(
        14,
        0
    )

DetailTitle.BackgroundTransparency = 1

DetailTitle.Text =
    "Item Panel  •  EDIT + LOCK"

DetailTitle.TextColor3 =
    Theme.TextPrimary

DetailTitle.TextXAlignment =
    Enum.TextXAlignment.Left

DetailTitle.Font =
    Enum.Font.GothamBold

DetailTitle.TextSize = 15

DetailTitle.ZIndex = 115

DetailTitle.Parent =
    DetailHeader

local DetailClose =
    Instance.new("TextButton")

DetailClose.Size =
    UDim2.fromOffset(
        30,
        28
    )

DetailClose.Position =
    UDim2.new(
        1,
        -37,
        0,
        6
    )

DetailClose.BackgroundColor3 =
    Theme.TopBar

DetailClose.BorderSizePixel = 0

DetailClose.Text =
    "×"

DetailClose.TextColor3 =
    Theme.TextSecond

DetailClose.Font =
    Enum.Font.GothamBold

DetailClose.TextSize = 18

DetailClose.ZIndex = 115

DetailClose.Parent =
    DetailHeader

local DetailCloseCorner =
    Instance.new("UICorner")

DetailCloseCorner.CornerRadius =
    UDim.new(
        0,
        6
    )

DetailCloseCorner.Parent =
    DetailClose

DetailClose.MouseButton1Click:Connect(
    function()

        DetailVisible =
            false

        DetailPanel.Visible =
            false

    end
)

local DetailActions = Instance.new("Frame")
DetailActions.Size = UDim2.new(1, -20, 0, 30)
DetailActions.Position = UDim2.fromOffset(10, 44)
DetailActions.BackgroundTransparency = 1
DetailActions.ZIndex = 120
DetailActions.Parent = DetailPanel

local RefreshDetailsButton = Instance.new("TextButton")
RefreshDetailsButton.Size = UDim2.fromOffset(92, 28)
RefreshDetailsButton.Position = UDim2.fromOffset(0, 0)
RefreshDetailsButton.BackgroundColor3 = Theme.Card
RefreshDetailsButton.BorderSizePixel = 0
RefreshDetailsButton.Text = "↻ Refresh"
RefreshDetailsButton.TextColor3 = Theme.TextPrimary
RefreshDetailsButton.Font = Enum.Font.GothamMedium
RefreshDetailsButton.TextSize = 10
RefreshDetailsButton.AutoButtonColor = false
RefreshDetailsButton.ZIndex = 125
RefreshDetailsButton.Parent = DetailActions

local RefreshCorner = Instance.new("UICorner")
RefreshCorner.CornerRadius = UDim.new(0, 5)
RefreshCorner.Parent = RefreshDetailsButton

local LockAllButton = Instance.new("TextButton")
LockAllButton.Size = UDim2.fromOffset(92, 28)
LockAllButton.Position = UDim2.fromOffset(98, 0)
LockAllButton.BackgroundColor3 = Theme.Card
LockAllButton.BorderSizePixel = 0
LockAllButton.Text = "🔒 Lock all"
LockAllButton.TextColor3 = Theme.TextPrimary
LockAllButton.Font = Enum.Font.GothamMedium
LockAllButton.TextSize = 10
LockAllButton.AutoButtonColor = false
LockAllButton.ZIndex = 125
LockAllButton.Parent = DetailActions

local LockAllCorner = Instance.new("UICorner")
LockAllCorner.CornerRadius = UDim.new(0, 5)
LockAllCorner.Parent = LockAllButton

local DetailStatus = Instance.new("TextLabel")
DetailStatus.Size = UDim2.new(1, -200, 0, 28)
DetailStatus.Position = UDim2.fromOffset(198, 0)
DetailStatus.BackgroundTransparency = 1
DetailStatus.Text = "Clique em ✓ para aplicar • 🔒 para congelar"
DetailStatus.TextColor3 = Theme.TextSecond
DetailStatus.TextXAlignment = Enum.TextXAlignment.Right
DetailStatus.Font = Enum.Font.Gotham
DetailStatus.TextSize = 9
DetailStatus.ZIndex = 125
DetailStatus.Parent = DetailActions

local DetailScroll =
    Instance.new("ScrollingFrame")

DetailScroll.Size =
    UDim2.new(
        1,
        -20,
        1,
        -84
    )

DetailScroll.Position =
    UDim2.fromOffset(
        10,
        79
    )

DetailScroll.BackgroundTransparency = 1
DetailScroll.BorderSizePixel = 0

DetailScroll.ScrollBarThickness = 5
DetailScroll.AutomaticCanvasSize =
    Enum.AutomaticSize.Y

DetailScroll.ZIndex = 105

DetailScroll.Parent =
    DetailPanel

DetailScroll.ScrollBarImageColor3 =
    Theme.Accent

local DetailLayout =
    Instance.new("UIListLayout")

DetailLayout.Padding =
    UDim.new(
        0,
        4
    )

DetailLayout.SortOrder =
    Enum.SortOrder.LayoutOrder

DetailLayout.Parent =
    DetailScroll

local DetailBottomPadding =
    Instance.new("UIPadding")

DetailBottomPadding.PaddingBottom =
    UDim.new(
        0,
        8
    )

DetailBottomPadding.Parent =
    DetailScroll

--========================================================
-- DETAIL HELPERS
--========================================================

local function ClearDetails()

    for _, Child in
        ipairs(
            DetailScroll:GetChildren()
        ) do

        if Child:IsA(
            "GuiObject"
        ) then

            Child:Destroy()

        end
    end
end

local function CreateDetailSection(
    Text
)

    local Label =
        Instance.new("TextLabel")

    Label.Size =
        UDim2.new(
            1,
            0,
            0,
            24
        )

    Label.BackgroundTransparency = 1

    Label.Text =
        Text

    Label.TextColor3 =
        Theme.TextSecond

    Label.TextXAlignment =
        Enum.TextXAlignment.Left

    Label.Font =
        Enum.Font.GothamBold

    Label.TextSize = 12
    Label.ZIndex = 106

    Label.Parent =
        DetailScroll

    return Label
end

local function IsEditableValue(Value)
    local ValueType = typeof(Value)

    return ValueType == "string"
        or ValueType == "number"
        or ValueType == "boolean"
        or ValueType == "Color3"
        or ValueType == "Vector2"
        or ValueType == "Vector3"
        or ValueType == "CFrame"
        or ValueType == "BrickColor"
        or ValueType == "EnumItem"
        or ValueType == "UDim"
        or ValueType == "UDim2"
        or ValueType == "Rect"
end

local function ParseNumberList(Input)
    local Values = {}
    for Number in string.gmatch(Input, "[%+%-]?%d*%.?%d+") do
        table.insert(Values, tonumber(Number))
    end
    return Values
end

local function ParsePropertyValue(Original, Input)
    local ValueType = typeof(Original)
    local Trimmed = tostring(Input):match("^%s*(.-)%s*$")

    if ValueType == "string" then
        return true, Trimmed
    elseif ValueType == "number" then
        local Number = tonumber(Trimmed)
        return Number ~= nil, Number
    elseif ValueType == "boolean" then
        local Lower = string.lower(Trimmed)
        if Lower == "true" or Lower == "1" or Lower == "yes" then
            return true, true
        elseif Lower == "false" or Lower == "0" or Lower == "no" then
            return true, false
        end
        return false, nil
    elseif ValueType == "Color3" then
        local V = ParseNumberList(Trimmed)
        if #V >= 3 then
            if math.max(V[1], V[2], V[3]) > 1 then
                return true, Color3.fromRGB(
                    math.clamp(math.round(V[1]), 0, 255),
                    math.clamp(math.round(V[2]), 0, 255),
                    math.clamp(math.round(V[3]), 0, 255)
                )
            end
            return true, Color3.new(
                math.clamp(V[1], 0, 1),
                math.clamp(V[2], 0, 1),
                math.clamp(V[3], 0, 1)
            )
        end
    elseif ValueType == "Vector2" then
        local V = ParseNumberList(Trimmed)
        if #V >= 2 then
            return true, Vector2.new(V[1], V[2])
        end
    elseif ValueType == "Vector3" then
        local V = ParseNumberList(Trimmed)
        if #V >= 3 then
            return true, Vector3.new(V[1], V[2], V[3])
        end
    elseif ValueType == "CFrame" then
        local V = ParseNumberList(Trimmed)
        if #V >= 3 then
            return true, CFrame.new(V[1], V[2], V[3])
        end
    elseif ValueType == "BrickColor" then
        local Success, Result = pcall(function()
            return BrickColor.new(Trimmed)
        end)
        if Success and Result then
            return true, Result
        end
    elseif ValueType == "EnumItem" then
        local Success, Result = pcall(function()
            return Original.EnumType[tostring(Trimmed)]
        end)
        if Success and Result then
            return true, Result
        end
    elseif ValueType == "UDim" then
        local V = ParseNumberList(Trimmed)
        if #V >= 2 then
            return true, UDim.new(V[1], math.round(V[2]))
        end
    elseif ValueType == "UDim2" then
        local V = ParseNumberList(Trimmed)
        if #V >= 4 then
            return true, UDim2.new(V[1], math.round(V[2]), V[3], math.round(V[4]))
        end
    elseif ValueType == "Rect" then
        local V = ParseNumberList(Trimmed)
        if #V >= 4 then
            return true, Rect.new(V[1], V[2], V[3], V[4])
        end
    end

    return false, nil
end

local function DisconnectPropertyLocks(Object)
    local Connections = PropertyConnections[Object]
    if Connections then
        for _, Connection in pairs(Connections) do
            pcall(function()
                Connection:Disconnect()
            end)
        end
    end
    PropertyConnections[Object] = nil
end

local function UnlockProperty(Object, PropertyName)
    local Locked = LockedProperties[Object]
    if Locked then
        Locked[PropertyName] = nil
        if next(Locked) == nil then
            LockedProperties[Object] = nil
            DisconnectPropertyLocks(Object)
        end
    end
end

local function LockProperty(Object, PropertyName, Value)
    if not Object or not PropertyName then
        return
    end

    LockedProperties[Object] = LockedProperties[Object] or {}
    LockedProperties[Object][PropertyName] = Value
    PropertyConnections[Object] = PropertyConnections[Object] or {}

    if not PropertyConnections[Object][PropertyName] then
        local Success, Signal = pcall(function()
            return Object:GetPropertyChangedSignal(PropertyName)
        end)

        if Success and Signal then
            PropertyConnections[Object][PropertyName] = Signal:Connect(function()
                if PropertyWriteGuard then
                    return
                end

                local CurrentLocks = LockedProperties[Object]
                local LockedValue = CurrentLocks and CurrentLocks[PropertyName]
                if LockedValue == nil then
                    return
                end

                PropertyWriteGuard = true
                pcall(function()
                    Object[PropertyName] = LockedValue
                end)
                PropertyWriteGuard = false
            end)
        end
    end
end

local function CreateDetailRow(Name, Value, Object, PropertyName, Editable)
    local Row = Instance.new("Frame")
    Row.Size = UDim2.new(1, -4, 0, Editable and 42 or 34)
    Row.BackgroundColor3 = Theme.Card
    Row.BorderSizePixel = 0
    Row.ZIndex = 106
    Row.Parent = DetailScroll

    local Corner = Instance.new("UICorner")
    Corner.CornerRadius = UDim.new(0, 6)
    Corner.Parent = Row

    local NameLabel = Instance.new("TextLabel")
    NameLabel.Size = UDim2.new(Editable and 0.27 or 0.37, 0, 1, 0)
    NameLabel.Position = UDim2.fromOffset(10, 0)
    NameLabel.BackgroundTransparency = 1
    NameLabel.Text = tostring(Name)
    NameLabel.TextColor3 = Theme.TextSecond
    NameLabel.TextXAlignment = Enum.TextXAlignment.Left
    NameLabel.Font = Enum.Font.Gotham
    NameLabel.TextSize = 11
    NameLabel.ZIndex = 107
    NameLabel.Parent = Row

    if not Editable then
        local ValueLabel = Instance.new("TextLabel")
        ValueLabel.Size = UDim2.new(0.59, -8, 1, 0)
        ValueLabel.Position = UDim2.new(0.39, 0, 0, 0)
        ValueLabel.BackgroundColor3 = Theme.CardHover
        ValueLabel.BorderSizePixel = 0
        ValueLabel.Text = FormatValue(Value)
        ValueLabel.TextColor3 = Theme.TextPrimary
        ValueLabel.TextXAlignment = Enum.TextXAlignment.Left
        ValueLabel.TextTruncate = Enum.TextTruncate.AtEnd
        ValueLabel.Font = Enum.Font.Gotham
        ValueLabel.TextSize = 10
        ValueLabel.ZIndex = 107
        ValueLabel.Parent = Row

        local Padding = Instance.new("UIPadding")
        Padding.PaddingLeft = UDim.new(0, 7)
        Padding.Parent = ValueLabel
        return Row
    end

    local InputBox = Instance.new("TextBox")
    InputBox.Size = UDim2.new(0.49, -4, 0, 28)
    InputBox.Position = UDim2.new(0.27, 0, 0.5, -14)
    InputBox.BackgroundColor3 = Theme.CardHover
    InputBox.BorderSizePixel = 0
    InputBox.ClearTextOnFocus = false
    InputBox.Text = FormatValue(Value)
    InputBox.TextColor3 = Theme.TextPrimary
    InputBox.PlaceholderColor3 = Theme.TextSecond
    InputBox.TextXAlignment = Enum.TextXAlignment.Left
    InputBox.TextTruncate = Enum.TextTruncate.AtEnd
    InputBox.Font = Enum.Font.Gotham
    InputBox.TextSize = 10
    InputBox.ZIndex = 107
    InputBox.Parent = Row

    local InputPadding = Instance.new("UIPadding")
    InputPadding.PaddingLeft = UDim.new(0, 7)
    InputPadding.PaddingRight = UDim.new(0, 5)
    InputPadding.Parent = InputBox

    local InputCorner = Instance.new("UICorner")
    InputCorner.CornerRadius = UDim.new(0, 5)
    InputCorner.Parent = InputBox

    local ApplyButton = Instance.new("TextButton")
    ApplyButton.Size = UDim2.fromOffset(32, 28)
    ApplyButton.Position = UDim2.new(0.76, 2, 0.5, -14)
    ApplyButton.BackgroundColor3 = Theme.Accent
    ApplyButton.BorderSizePixel = 0
    ApplyButton.Text = "✓"
    ApplyButton.TextColor3 = Color3.fromRGB(255, 255, 255)
    ApplyButton.Font = Enum.Font.GothamBold
    ApplyButton.TextSize = 13
    ApplyButton.AutoButtonColor = false
    ApplyButton.ZIndex = 108
    ApplyButton.Parent = Row

    local ApplyCorner = Instance.new("UICorner")
    ApplyCorner.CornerRadius = UDim.new(0, 5)
    ApplyCorner.Parent = ApplyButton

    local LockButton = Instance.new("TextButton")
    LockButton.Size = UDim2.fromOffset(38, 28)
    LockButton.Position = UDim2.new(1, -42, 0.5, -14)
    LockButton.BackgroundColor3 = Theme.CardHover
    LockButton.BorderSizePixel = 0
    LockButton.TextColor3 = Theme.TextSecond
    LockButton.Font = Enum.Font.GothamBold
    LockButton.TextSize = 13
    LockButton.AutoButtonColor = false
    LockButton.ZIndex = 108
    LockButton.Parent = Row

    local LockCorner = Instance.new("UICorner")
    LockCorner.CornerRadius = UDim.new(0, 5)
    LockCorner.Parent = LockButton

    local function UpdateLockButton()
        local IsLocked = LockedProperties[Object]
            and LockedProperties[Object][PropertyName] ~= nil

        if IsLocked then
            LockButton.Text = "🔒"
            LockButton.BackgroundColor3 = Theme.Accent
            LockButton.TextColor3 = Color3.fromRGB(255, 255, 255)
        else
            LockButton.Text = "🔓"
            LockButton.BackgroundColor3 = Theme.CardHover
            LockButton.TextColor3 = Theme.TextSecond
        end
    end

    local function ApplyValue()
        local Success, Parsed = ParsePropertyValue(Value, InputBox.Text)
        if not Success then
            InputBox.Text = FormatValue(Value)
            return
        end

        local SetSuccess = pcall(function()
            Object[PropertyName] = Parsed
        end)

        if SetSuccess then
            Value = Parsed
            InputBox.Text = FormatValue(Parsed)

            if LockedProperties[Object]
                and LockedProperties[Object][PropertyName] ~= nil then
                LockProperty(Object, PropertyName, Parsed)
            end
        else
            InputBox.Text = FormatValue(Value)
        end
    end

    ApplyButton.MouseButton1Click:Connect(ApplyValue)

    InputBox.FocusLost:Connect(function(EnterPressed)
        if EnterPressed then
            ApplyValue()
        end
    end)

    LockButton.MouseButton1Click:Connect(function()
        local IsLocked = LockedProperties[Object]
            and LockedProperties[Object][PropertyName] ~= nil

        if IsLocked then
            UnlockProperty(Object, PropertyName)
        else
            local Success, Current = SafeProperty(Object, PropertyName)
            if Success then
                LockProperty(Object, PropertyName, Current)
            end
        end

        UpdateLockButton()
    end)

    UpdateLockButton()
    return Row
end

--========================================================
-- PROPERTY CANDIDATES
--========================================================

local PropertyCandidates = {
    "Name",
    "ClassName",
    "Parent",
    "Archivable",

    "CFrame",
    "Position",
    "Orientation",
    "Rotation",
    "Size",

    "Color",
    "BrickColor",
    "Material",
    "MaterialVariant",

    "Transparency",
    "Reflectance",
    "CastShadow",

    "Anchored",
    "CanCollide",
    "CanTouch",
    "CanQuery",

    "Massless",
    "AssemblyLinearVelocity",
    "AssemblyAngularVelocity",

    "Velocity",
    "RotVelocity",

    "CollisionGroup",
    "RootPriority",

    "CustomPhysicalProperties",

    "TopSurface",
    "BottomSurface",
    "LeftSurface",
    "RightSurface",
    "FrontSurface",
    "BackSurface",

    "MeshId",
    "TextureId",
    "Texture",

    "Scale",
    "Offset",
    "VertexColor",
    "DoubleSided",

    "Brightness",
    "Range",
    "Shadows",
    "Angle",

    "Enabled",

    "Rate",
    "Lifetime",
    "Speed",
    "SpreadAngle",
    "EmissionDirection",
    "Acceleration",
    "Drag",

    "LightEmission",
    "LightInfluence",
    "LockedToPart",

    "RotSpeed",
    "Width0",
    "Width1",

    "TextureLength",
    "TextureSpeed",
    "TextureMode",

    "Attachment0",
    "Attachment1",

    "Part0",
    "Part1",

    "C0",
    "C1",
    "Transform",

    "WorldCFrame",
    "WorldPosition",
    "WorldOrientation",

    "SoundId",
    "Volume",
    "PlaybackSpeed",
    "TimePosition",
    "Looped",
    "Playing",

    "RollOffMaxDistance",
    "RollOffMinDistance",
    "RollOffMode",
    "EmitterSize",

    "AnimationId",

    "Health",
    "MaxHealth",
    "WalkSpeed",
    "JumpPower",
    "HipHeight",

    "AutoRotate",
    "PlatformStand",
    "Sit",

    "RigType",
    "DisplayName",

    "Text",
    "TextColor3",
    "TextSize",
    "TextTransparency",
    "Font",

    "TextScaled",
    "TextWrapped",
    "TextXAlignment",
    "TextYAlignment",
    "RichText",

    "Image",
    "ImageColor3",
    "ImageTransparency",

    "ImageRectOffset",
    "ImageRectSize",

    "ScaleType",

    "Visible",
    "Active",
    "Selectable",

    "BackgroundColor3",
    "BackgroundTransparency",

    "BorderColor3",
    "BorderSizePixel",

    "LayoutOrder",
    "ZIndex",

    "ActionText",
    "ObjectText",

    "HoldDuration",
    "MaxActivationDistance",

    "RequiresLineOfSight",

    "KeyboardKeyCode",
    "GamepadKeyCode",

    "Occupant",
    "PrimaryPart",

    "Value",

    "UserId",
    "AccountAge",

    "TeamColor",
    "Neutral",

    "Throttle",
    "Steer",

    "RequiresHandle",
    "CanBeDropped",

    "Grip",
    "GripPos",
    "GripForward",
    "GripRight",
    "GripUp",

    "PantsTemplate",
    "ShirtTemplate",

    "WaterColor",
    "WaterReflectance",
    "WaterTransparency",

    "WaterWaveSize",
    "WaterWaveSpeed",

    "Gravity",

    "CurrentCamera",

    "CameraSubject",
    "CameraType",
    "FieldOfView",

    "CelestialBodiesShown",
    "MoonAngularSize",
    "MoonTextureId",

    "SkyboxBk",
    "SkyboxDn",
    "SkyboxFt",
    "SkyboxLf",
    "SkyboxRt",
    "SkyboxUp",

    "StarCount",
    "SunAngularSize",
    "SunTextureId",

    "Density",
    "Decay",
    "Glare",
    "Haze",

    "Contrast",
    "Saturation",
    "TintColor",

    "Intensity",
    "Threshold",

    "FocusDistance",
    "InFocusRadius",
    "FarIntensity",
    "NearIntensity",
}

--========================================================
-- SHOW DETAILS
--========================================================

local function ShowDetails(Object)

    if not Object then
        return
    end

    CurrentObject =
        Object

    ClearDetails()

    DetailTitle.Text =
        Object.Name
        .. " ["
        .. Object.ClassName
        .. "]"

    --====================================================
    -- IDENTITY
    --====================================================

    CreateDetailSection(
        "IDENTITY"
    )

    CreateDetailRow(
        "Name",
        Object.Name
    )

    CreateDetailRow(
        "ClassName",
        Object.ClassName
    )

    CreateDetailRow(
        "FullName",
        GetFullPath(
            Object
        )
    )

    CreateDetailRow(
        "DebugId",
        GetDebugId(
            Object
        )
    )

    CreateDetailRow(
        "Children",
        #SafeChildren(
            Object
        )
    )

    CreateDetailRow(
        "Descendants",
        #SafeDescendants(
            Object
        )
    )

    --====================================================
    -- TAGS
    --====================================================

    local TagSuccess, Tags =
        SafeCall(function()
            return CollectionService:GetTags(
                Object
            )
        end)

    if TagSuccess
        and Tags
        and #Tags > 0 then

        table.sort(Tags)

        CreateDetailSection(
            "TAGS"
        )

        CreateDetailRow(
            "CollectionTags",
            table.concat(
                Tags,
                ", "
            )
        )
    end

    --====================================================
    -- ATTRIBUTES
    --====================================================

    local AttributeSuccess,
        Attributes =
        SafeCall(function()
            return Object:GetAttributes()
        end)

    if AttributeSuccess
        and Attributes then

        local Names = {}

        for Name in pairs(
            Attributes
        ) do

            table.insert(
                Names,
                Name
            )

        end

        table.sort(
            Names
        )

        if #Names > 0 then

            CreateDetailSection(
                "ATTRIBUTES"
            )

            for _, Name in
                ipairs(
                    Names
                ) do

                CreateDetailRow(
                    Name,
                    Attributes[Name]
                )

            end
        end
    end

    --====================================================
    -- PLAYER
    --====================================================

    if SafeIsA(
        Object,
        "Player"
    ) then

        CreateDetailSection(
            "PLAYER"
        )

        CreateDetailRow(
            "UserId",
            Object.UserId
        )

        CreateDetailRow(
            "DisplayName",
            Object.DisplayName
        )

        CreateDetailRow(
            "AccountAge",
            Object.AccountAge
        )

        if Object.Character then

            CreateDetailRow(
                "Character",
                Object.Character
            )
        end
    end

    --====================================================
    -- MODEL
    --====================================================

    if SafeIsA(
        Object,
        "Model"
    ) then

        CreateDetailSection(
            "MODEL"
        )

        if Object.PrimaryPart then

            CreateDetailRow(
                "PrimaryPart",
                Object.PrimaryPart
            )

        else

            CreateDetailRow(
                "PrimaryPart",
                "nil"
            )
        end

        local PivotSuccess,
            Pivot =
            SafeCall(function()
                return Object:GetPivot()
            end)

        if PivotSuccess then

            CreateDetailRow(
                "Pivot",
                Pivot
            )
        end

        local Humanoid =
            Object:FindFirstChildOfClass(
                "Humanoid"
            )

        if Humanoid then

            CreateDetailRow(
                "Humanoid",
                Humanoid
            )

            local RootPart =
                Object:FindFirstChild(
                    "HumanoidRootPart"
                )

            if RootPart then

                CreateDetailRow(
                    "RootPart",
                    RootPart
                )
            end
        end
    end

    --====================================================
    -- HUMANOID
    --====================================================

    if SafeIsA(
        Object,
        "Humanoid"
    ) then

        CreateDetailSection(
            "HUMANOID"
        )

        CreateDetailRow(
            "Health",
            Object.Health
        )

        CreateDetailRow(
            "MaxHealth",
            Object.MaxHealth
        )

        CreateDetailRow(
            "WalkSpeed",
            Object.WalkSpeed
        )

        CreateDetailRow(
            "JumpPower",
            Object.JumpPower
        )

        CreateDetailRow(
            "HipHeight",
            Object.HipHeight
        )

        CreateDetailRow(
            "RigType",
            Object.RigType
        )
    end

    --====================================================
    -- BASE PART
    --====================================================

    if SafeIsA(
        Object,
        "BasePart"
    ) then

        CreateDetailSection(
            "PHYSICS"
        )

        local MassSuccess,
            Mass =
            SafeCall(function()
                return Object:GetMass()
            end)

        if MassSuccess then

            CreateDetailRow(
                "Mass",
                Mass
            )
        end

        CreateDetailRow(
            "Position",
            Object.Position
        )

        CreateDetailRow(
            "Size",
            Object.Size
        )

        CreateDetailRow(
            "CFrame",
            Object.CFrame
        )

        CreateDetailRow(
            "AssemblyLinearVelocity",
            Object.AssemblyLinearVelocity
        )

        CreateDetailRow(
            "AssemblyAngularVelocity",
            Object.AssemblyAngularVelocity
        )
    end

    --====================================================
    -- PROPERTIES
    --====================================================

    CreateDetailSection(
        "PROPERTIES"
    )

    local Seen = {}

    for _, PropertyName in
        ipairs(
            PropertyCandidates
        ) do

        if not Seen[
            PropertyName
        ] then

            Seen[
                PropertyName
            ] = true

            local Success,
                Value =
                SafeProperty(
                    Object,
                    PropertyName
                )

            if Success then

                local Editable =
                    PropertyName ~= "ClassName"
                    and PropertyName ~= "Parent"
                    and IsEditableValue(Value)

                CreateDetailRow(
                    PropertyName,
                    Value,
                    Object,
                    PropertyName,
                    Editable
                )
            end
        end
    end

    --====================================================
    -- PANEL
    --====================================================

    -- Only auto-place the detail panel the first time it is opened.
    -- After that it stays where the user moved it.
    if not DetailVisible then
        local MainPosition = Main.AbsolutePosition
        local MainSize = Main.AbsoluteSize

        local Camera = workspace.CurrentCamera
        local Viewport = Camera
            and Camera.ViewportSize
            or Vector2.new(1920, 1080)

        local PanelSize = DetailPanel.AbsoluteSize
        local RightX = MainPosition.X + MainSize.X + 10
        local LeftX = MainPosition.X - PanelSize.X - 10
        local PanelX = RightX

        if PanelX + PanelSize.X > Viewport.X - 8 then
            PanelX = LeftX
        end

        if PanelX < 8 then
            PanelX = math.max(8, (Viewport.X - PanelSize.X) / 2)
        end

        local PanelY = math.clamp(
            MainPosition.Y,
            8,
            math.max(8, Viewport.Y - PanelSize.Y - 8)
        )

        DetailPanel.Position = UDim2.fromOffset(
            math.floor(PanelX),
            math.floor(PanelY)
        )
    end

    DetailVisible = true

    DetailPanel.Visible =
        true

    -- Keep the panel below its own children because this ScreenGui uses
    -- ZIndexBehavior.Global. The children are intentionally 105+.
    DetailPanel.ZIndex = 100
end

RefreshDetailsButton.MouseButton1Click:Connect(function()
    if CurrentObject then
        ShowDetails(CurrentObject)
        DetailStatus.Text = "Informações atualizadas"
    end
end)

LockAllButton.MouseButton1Click:Connect(function()
    local Object = CurrentObject
    if not Object then
        return
    end

    for _, PropertyName in ipairs(PropertyCandidates) do
        local Success, Value = SafeProperty(Object, PropertyName)

        if Success
            and PropertyName ~= "ClassName"
            and PropertyName ~= "Parent"
            and IsEditableValue(Value)
            and not (
                LockedProperties[Object]
                and LockedProperties[Object][PropertyName] ~= nil
            ) then

            LockProperty(Object, PropertyName, Value)
        end
    end

    ShowDetails(Object)
    DetailStatus.Text = "Propriedades atuais congeladas"
end)

--========================================================
-- ESP SYSTEM
-- Robust BasePart/Model/player ESP using BoxHandleAdornment
-- with optional Highlight + Billboard labels.
--========================================================

local function IsCharacterModel(Object)
    return Object
        and SafeIsA(Object, "Model")
        and Object:FindFirstChildOfClass("Humanoid") ~= nil
end

local function IsUsefulESPPart(Part)
    if not Part or not SafeIsA(Part, "BasePart") then
        return false
    end

    local Success, Transparency = SafeProperty(Part, "Transparency")
    if Success and typeof(Transparency) == "number" and Transparency >= 0.98 then
        return false
    end

    return true
end

local function DestroyESP(Object)
    local Existing = ESPObjects[Object]

    if not Existing then
        return
    end

    if typeof(Existing) == "Instance" then
        pcall(function()
            Existing:Destroy()
        end)
    elseif typeof(Existing) == "table" then
        for _, Item in ipairs(Existing) do
            pcall(function()
                Item:Destroy()
            end)
        end
    end

    ESPObjects[Object] = nil
end

local function CreateESPBox(Part, FillTransparency)
    if not IsUsefulESPPart(Part) then
        return nil
    end

    local Box = Instance.new("BoxHandleAdornment")
    Box.Name = "CleanHubESPBox"
    Box.Adornee = Part
    Box.AlwaysOnTop = true
    Box.ZIndex = 20
    Box.Size = Part.Size
    Box.CFrame = CFrame.new()
    Box.Color3 = ESPColor
    Box.Transparency = math.min(FillTransparency, ESP_FILL_TRANSPARENCY)
    Box.Visible = true

    -- Keep the adornment alive as a client-side visual whenever possible.
    pcall(function()
        Box.AdornCullingMode = Enum.AdornCullingMode.Never
    end)

    Box.Parent = Part

    return Box
end

local function CreateESPHighlight(Adornee, FillTransparency)
    local Success = pcall(function()
        local Highlight = Instance.new("Highlight")
        Highlight.Name = "CleanHubESP"
        Highlight.Adornee = Adornee
        Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        Highlight.FillColor = ESPColor
        Highlight.FillTransparency = math.min(FillTransparency, ESP_FILL_TRANSPARENCY)
        Highlight.OutlineColor = ESPColor
        Highlight.OutlineTransparency = ESP_OUTLINE_TRANSPARENCY
        Highlight.Parent = Adornee
    end)

    return Success
end

local function CreateESPLabel(Object)
    local Adornee = Object

    if SafeIsA(Object, "BasePart") then
        Adornee = Object
    elseif SafeIsA(Object, "Model") then
        local Root = Object:FindFirstChild("HumanoidRootPart")
            or Object.PrimaryPart
            or FindFirstRenderable(Object)

        if Root then
            Adornee = Root
        else
            return nil
        end
    else
        return nil
    end

    local Billboard = Instance.new("BillboardGui")
    Billboard.Name = "CleanHubESPLabel"
    Billboard.Adornee = Adornee
    Billboard.Size = UDim2.fromOffset(220, 34)
    Billboard.StudsOffset = Vector3.new(0, 3.2, 0)
    Billboard.AlwaysOnTop = true
    Billboard.MaxDistance = ESP_RANGE
    Billboard.Parent = Adornee

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.fromScale(1, 1)
    Label.BackgroundTransparency = 1
    Label.Text = tostring(Object.Name)
    Label.TextColor3 = ESPColor
    Label.TextStrokeTransparency = 0
    Label.Font = Enum.Font.GothamBlack
    Label.TextSize = 14
    Label.Parent = Billboard

    return Billboard
end

local function CreateESP(Object)
    DestroyESP(Object)

    local Items = {}

    if SafeIsA(Object, "BasePart") then
        local Box = CreateESPBox(Object, ESP_FILL_TRANSPARENCY)
        if Box then
            table.insert(Items, Box)
        end

        local Label = CreateESPLabel(Object)
        if Label then
            table.insert(Items, Label)
        end
    elseif SafeIsA(Object, "Model") then
        -- Use Highlight for a solid model silhouette when possible.
        if CreateESPHighlight(Object, ESP_FILL_TRANSPARENCY) then
            local Highlight = Object:FindFirstChild("CleanHubESP")
            if Highlight then
                table.insert(Items, Highlight)
            end
        end

        for _, Descendant in ipairs(SafeDescendants(Object)) do
            if IsUsefulESPPart(Descendant) then
                local Box = CreateESPBox(Descendant, ESP_FILL_TRANSPARENCY)
                if Box then
                    table.insert(Items, Box)
                end
            end
        end

        local Label = CreateESPLabel(Object)
        if Label then
            table.insert(Items, Label)
        end
    else
        -- Folders, workspace containers, tools, etc.
        for _, Descendant in ipairs(SafeDescendants(Object)) do
            if IsUsefulESPPart(Descendant) then
                local Box = CreateESPBox(Descendant, ESP_FILL_TRANSPARENCY)
                if Box then
                    table.insert(Items, Box)
                end
            end
        end
    end

    if #Items == 0 then
        return false
    end

    ESPObjects[Object] = Items
    return true
end

local function ToggleESP(Object)
    if ESPObjects[Object] then
        DestroyESP(Object)
        return false
    end

    return CreateESP(Object)
end

local function ClearAllESP()
    local Objects = {}

    for Object in pairs(ESPObjects) do
        table.insert(Objects, Object)
    end

    for _, Object in ipairs(Objects) do
        DestroyESP(Object)
    end

    GlobalESPParts = {}
end

local function ClearGlobalESP()
    for Object in pairs(GlobalESPParts) do
        if ESPObjects[Object] then
            DestroyESP(Object)
        end
    end

    GlobalESPParts = {}
end

local function GetPlayerCharacter(Player)
    if not Player then
        return nil
    end

    local Character = Player.Character
    if Character and Character.Parent then
        return Character
    end

    return nil
end

local function RefreshPlayerESP()
    if not GlobalESPPlayers then
        return
    end

    for _, Player in ipairs(Players:GetPlayers()) do
        local Character = GetPlayerCharacter(Player)
        if Character then
            CreateESP(Character)
            GlobalESPParts[Character] = true
        end
    end
end

local GLOBAL_ESP_PART_LIMIT = 5000

local function RefreshAllESP()
    if GlobalESPBusy or not GlobalESPAll then
        return
    end

    GlobalESPBusy = true

    ClearGlobalESP()

    local Count = 0

    for _, Object in ipairs(SafeDescendants(workspace)) do
        if Count >= GLOBAL_ESP_PART_LIMIT then
            break
        end

        if IsUsefulESPPart(Object) then
            -- Skip character parts here; player ESP handles them.
            local ParentModel = Object:FindFirstAncestorOfClass("Model")
            if not (ParentModel and IsCharacterModel(ParentModel)) then
                if CreateESP(Object) then
                    GlobalESPParts[Object] = true
                    Count += 1
                end
            end
        end
    end

    GlobalESPBusy = false
end

local function SetAllESPEnabled(Enabled)
    GlobalESPAll = Enabled

    if Enabled then
        RefreshAllESP()
    else
        ClearGlobalESP()
    end
end

local function SetPlayerESPEnabled(Enabled)
    GlobalESPPlayers = Enabled

    if Enabled then
        RefreshPlayerESP()
    else
        for _, Player in ipairs(Players:GetPlayers()) do
            local Character = GetPlayerCharacter(Player)
            if Character then
                DestroyESP(Character)
            end
        end
    end
end

Players.PlayerAdded:Connect(function(Player)
    Player.CharacterAdded:Connect(function()
        task.wait(0.25)

        if GlobalESPPlayers then
            local Character = GetPlayerCharacter(Player)
            if Character then
                CreateESP(Character)
                GlobalESPParts[Character] = true
            end
        end
    end)
end)

for _, Player in ipairs(Players:GetPlayers()) do
    Player.CharacterAdded:Connect(function()
        task.wait(0.25)

        if GlobalESPPlayers then
            local Character = GetPlayerCharacter(Player)
            if Character then
                CreateESP(Character)
                GlobalESPParts[Character] = true
            end
        end
    end)
end

--========================================================
-- WORKSPACE PAGE
--========================================================

local WorkspacePage =
    CreatePage(
        "Workspace"
    )

local WorkspaceTitle =
    Instance.new(
        "TextLabel"
    )

WorkspaceTitle.Size =
    UDim2.new(
        1,
        -10,
        0,
        26
    )

WorkspaceTitle.BackgroundTransparency =
    1

WorkspaceTitle.Text =
    "Workspace"

WorkspaceTitle.TextColor3 =
    Theme.TextPrimary

WorkspaceTitle.TextXAlignment =
    Enum.TextXAlignment.Left

WorkspaceTitle.Font =
    Enum.Font.GothamBold

WorkspaceTitle.TextSize =
    18

WorkspaceTitle.Parent =
    WorkspacePage

local WorkspacePath =
    Instance.new(
        "TextLabel"
    )

WorkspacePath.Size =
    UDim2.new(
        1,
        -160,
        0,
        18
    )

WorkspacePath.Position =
    UDim2.fromOffset(
        0,
        27
    )

WorkspacePath.BackgroundTransparency =
    1

WorkspacePath.TextColor3 =
    Theme.TextSecond

WorkspacePath.TextXAlignment =
    Enum.TextXAlignment.Left

WorkspacePath.TextTruncate =
    Enum.TextTruncate.AtEnd

WorkspacePath.TextXAlignment =
    Enum.TextXAlignment.Left

WorkspacePath.Font =
    Enum.Font.Gotham

WorkspacePath.TextSize =
    10

WorkspacePath.Parent =
    WorkspacePage

local WorkspaceBreadcrumb = Instance.new("TextLabel")
WorkspaceBreadcrumb.Size = UDim2.new(1, -160, 0, 18)
WorkspaceBreadcrumb.Position = UDim2.fromOffset(0, 48)
WorkspaceBreadcrumb.BackgroundTransparency = 1
WorkspaceBreadcrumb.TextColor3 = Theme.TextSecond
WorkspaceBreadcrumb.TextXAlignment = Enum.TextXAlignment.Left
WorkspaceBreadcrumb.TextTruncate = Enum.TextTruncate.AtEnd
WorkspaceBreadcrumb.Font = Enum.Font.Gotham
WorkspaceBreadcrumb.TextSize = 9
WorkspaceBreadcrumb.Parent = WorkspacePage

local WorkspaceHint =
    Instance.new(
        "TextLabel"
    )

WorkspaceHint.Size =
    UDim2.new(
        1,
        -110,
        0,
        20
    )

WorkspaceHint.Position =
    UDim2.fromOffset(
        0,
        45
    )

WorkspaceHint.BackgroundTransparency = 1
WorkspaceHint.Text =
    ""
WorkspaceHint.TextColor3 =
    Theme.TextSecond
WorkspaceHint.TextXAlignment =
    Enum.TextXAlignment.Left
WorkspaceHint.Font =
    Enum.Font.GothamMedium
WorkspaceHint.TextSize = 10
WorkspaceHint.Parent =
    WorkspacePage

local WorkspaceSearchBox =
    Instance.new(
        "TextBox"
    )

WorkspaceSearchBox.Size =
    UDim2.new(
        1,
        -145,
        0,
        32
    )

WorkspaceSearchBox.Position =
    UDim2.fromOffset(
        0,
        72
    )

WorkspaceSearchBox.BackgroundColor3 =
    Theme.Card
WorkspaceSearchBox.BackgroundTransparency =
    YUMMER_CONFIG.CardTransparency

WorkspaceSearchBox.BorderSizePixel =
    0

WorkspaceSearchBox.PlaceholderText =
    "Search current folder..."

WorkspaceSearchBox.Text =
    ""

WorkspaceSearchBox.ClearTextOnFocus =
    false

WorkspaceSearchBox.TextColor3 =
    Theme.TextPrimary

WorkspaceSearchBox.PlaceholderColor3 =
    Theme.TextSecond

WorkspaceSearchBox.Font =
    Enum.Font.Gotham

WorkspaceSearchBox.TextSize =
    12

WorkspaceSearchBox.Parent =
    WorkspacePage

local WorkspaceSearchCorner =
    Instance.new(
        "UICorner"
    )

WorkspaceSearchCorner.CornerRadius =
    UDim.new(
        0,
        6
    )

WorkspaceSearchCorner.Parent =
    WorkspaceSearchBox

local SearchPadding =
    Instance.new(
        "UIPadding"
    )

SearchPadding.PaddingLeft =
    UDim.new(
        0,
        10
    )

SearchPadding.Parent =
    WorkspaceSearchBox

local BackButton = Instance.new("TextButton")
BackButton.Size = UDim2.fromOffset(36, 32)
BackButton.Position = UDim2.new(1, -128, 0, 72)
BackButton.BackgroundColor3 = Theme.Card
BackButton.BorderSizePixel = 0
BackButton.Text = "←"
BackButton.TextColor3 = Theme.TextPrimary
BackButton.Font = Enum.Font.GothamBold
BackButton.TextSize = 15
BackButton.AutoButtonColor = false
BackButton.Parent = WorkspacePage

local BackCorner = Instance.new("UICorner")
BackCorner.CornerRadius = UDim.new(0, 6)
BackCorner.Parent = BackButton

local ForwardButton = Instance.new("TextButton")
ForwardButton.Size = UDim2.fromOffset(36, 32)
ForwardButton.Position = UDim2.new(1, -88, 0, 72)
ForwardButton.BackgroundColor3 = Theme.Card
ForwardButton.BorderSizePixel = 0
ForwardButton.Text = "→"
ForwardButton.TextColor3 = Theme.TextPrimary
ForwardButton.Font = Enum.Font.GothamBold
ForwardButton.TextSize = 15
ForwardButton.AutoButtonColor = false
ForwardButton.Parent = WorkspacePage

local ForwardCorner = Instance.new("UICorner")
ForwardCorner.CornerRadius = UDim.new(0, 6)
ForwardCorner.Parent = ForwardButton

local RootButton = Instance.new("TextButton")
RootButton.Size = UDim2.fromOffset(48, 32)
RootButton.Position = UDim2.new(1, -48, 0, 72)
RootButton.BackgroundColor3 = Theme.Card
RootButton.BorderSizePixel = 0
RootButton.Text = "Root"
RootButton.TextColor3 = Theme.TextPrimary
RootButton.Font = Enum.Font.GothamMedium
RootButton.TextSize = 10
RootButton.AutoButtonColor = false
RootButton.Parent = WorkspacePage

local RootCorner = Instance.new("UICorner")
RootCorner.CornerRadius = UDim.new(0, 6)
RootCorner.Parent = RootButton

local WorkspaceList =
    Instance.new(
        "ScrollingFrame"
    )

WorkspaceList.Name =
    "WorkspaceList"

WorkspaceList.Size =
    UDim2.new(
        1,
        0,
        1,
        -114
    )

WorkspaceList.Position =
    UDim2.fromOffset(
        0,
        114
    )

WorkspaceList.BackgroundTransparency =
    1

WorkspaceList.BorderSizePixel =
    0

WorkspaceList.ScrollBarThickness =
    5

WorkspaceList.AutomaticCanvasSize =
    Enum.AutomaticSize.Y

WorkspaceList.Parent =
    WorkspacePage

WorkspaceList.ScrollBarImageColor3 =
    Theme.Accent

local WorkspaceLayout =
    Instance.new(
        "UIListLayout"
    )

WorkspaceLayout.Padding =
    UDim.new(
        0,
        3
    )

WorkspaceLayout.SortOrder =
    Enum.SortOrder.LayoutOrder

WorkspaceLayout.Parent =
    WorkspaceList

--========================================================
-- FILE MANAGER NAVIGATION
--========================================================

local function SetNavigationButtons()
    local CanGoBack = WorkspaceHistoryIndex > 1
    local CanGoForward =
        WorkspaceHistoryIndex > 0
        and WorkspaceHistoryIndex < #WorkspaceHistory

    BackButton.TextColor3 =
        CanGoBack
        and Theme.TextPrimary
        or Theme.TextSecond

    ForwardButton.TextColor3 =
        CanGoForward
        and Theme.TextPrimary
        or Theme.TextSecond
end

local function NavigateTo(Object, AddHistory)
    if not Object then
        return
    end

    CurrentObject = Object
    WorkspaceQuery = ""
    WorkspaceSearchBox.Text = ""

    if AddHistory then
        if WorkspaceHistoryIndex > 0
            and WorkspaceHistory[WorkspaceHistoryIndex] == Object then

            SetNavigationButtons()
            BuildWorkspace()
            return
        end

        while #WorkspaceHistory > WorkspaceHistoryIndex do
            table.remove(WorkspaceHistory)
        end

        table.insert(WorkspaceHistory, Object)
        WorkspaceHistoryIndex = #WorkspaceHistory
    end

    BuildWorkspace()
    SetNavigationButtons()
end

local function GoBack()
    if WorkspaceHistoryIndex <= 1 then
        return
    end

    WorkspaceHistoryIndex -= 1
    CurrentObject = WorkspaceHistory[WorkspaceHistoryIndex]
    WorkspaceQuery = ""
    WorkspaceSearchBox.Text = ""

    BuildWorkspace()
    SetNavigationButtons()
end

local function GoForward()
    if WorkspaceHistoryIndex >= #WorkspaceHistory then
        return
    end

    WorkspaceHistoryIndex += 1
    CurrentObject = WorkspaceHistory[WorkspaceHistoryIndex]
    WorkspaceQuery = ""
    WorkspaceSearchBox.Text = ""

    BuildWorkspace()
    SetNavigationButtons()
end

BackButton.MouseButton1Click:Connect(GoBack)
ForwardButton.MouseButton1Click:Connect(GoForward)

RootButton.MouseButton1Click:Connect(function()
    NavigateTo(workspace, true)
end)

--========================================================
-- BUILD WORKSPACE
--========================================================

BuildWorkspace = function()

    for _, Child in
        ipairs(
            WorkspaceList:GetChildren()
        ) do

        if Child:IsA(
            "GuiObject"
        ) then

            Child:Destroy()

        end
    end

    local CurrentPath = GetFullPath(CurrentObject)

    WorkspacePath.Text =
        CurrentPath

    WorkspaceBreadcrumb.Text =
        "Path: " .. CurrentPath

    local Children =
        SafeChildren(
            CurrentObject
        )

    table.sort(
        Children,
        function(A, B)

            local AN =
                string.lower(
                    A.Name
                )

            local BN =
                string.lower(
                    B.Name
                )

            if AN == BN then

                return A.ClassName
                    < B.ClassName

            end

            return AN < BN
        end
    )

    local ResultCount =
        0

    local Query =
        string.lower(
            WorkspaceQuery
        )

    for _, Object in
        ipairs(
            Children
        ) do

        local Matches =
            Query == ""

        if not Matches then

            Matches =
                string.find(
                    string.lower(
                        Object.Name
                    ),
                    Query,
                    1,
                    true
                ) ~= nil

                or

                string.find(
                    string.lower(
                        Object.ClassName
                    ),
                    Query,
                    1,
                    true
                ) ~= nil
        end

        if Matches then

            ResultCount += 1

            local Row =
                Instance.new(
                    "Frame"
                )

            Row.Size =
                UDim2.new(
                    1,
                    0,
                    0,
                    38
                )

            Row.BackgroundColor3 =
                Theme.Card

            Row.BorderSizePixel =
                0

            Row.LayoutOrder =
                ResultCount

            Row.Parent =
                WorkspaceList

            local Corner =
                Instance.new(
                    "UICorner"
                )

            Corner.CornerRadius =
                UDim.new(
                    0,
                    6
                )

            Corner.Parent =
                Row

            local ObjectButton =
                Instance.new(
                    "TextButton"
                )

            ObjectButton.Size =
                UDim2.new(
                    1,
                    -78,
                    1,
                    0
                )

            ObjectButton.BackgroundTransparency =
                1

            ObjectButton.BorderSizePixel =
                0

            ObjectButton.Text =
                ""

            ObjectButton.AutoButtonColor =
                false

            ObjectButton.Parent =
                Row

            local Arrow =
                Instance.new(
                    "TextLabel"
                )

            Arrow.Size =
                UDim2.fromOffset(
                    20,
                    38
                )

            Arrow.Position =
                UDim2.fromOffset(
                    4,
                    0
                )

            Arrow.BackgroundTransparency =
                1

            Arrow.Text =
                #SafeChildren(
                    Object
                ) > 0
                and "›"
                or ""

            Arrow.TextColor3 =
                Theme.Accent

            Arrow.Font =
                Enum.Font.GothamBold

            Arrow.TextSize =
                15

            Arrow.Parent =
                ObjectButton

            local NameLabel =
                Instance.new(
                    "TextLabel"
                )

            NameLabel.Size =
                UDim2.new(
                    0.56,
                    0,
                    1,
                    0
                )

            NameLabel.Position =
                UDim2.fromOffset(
                    28,
                    0
                )

            NameLabel.BackgroundTransparency =
                1

            NameLabel.Text =
                Object.Name

            NameLabel.TextColor3 =
                Theme.TextPrimary

            NameLabel.TextXAlignment =
                Enum.TextXAlignment.Left

            NameLabel.TextTruncate =
                Enum.TextTruncate.AtEnd

            NameLabel.Font =
                Enum.Font.GothamMedium

            NameLabel.TextSize =
                12

            NameLabel.Parent =
                ObjectButton

            local ClassLabel =
                Instance.new(
                    "TextLabel"
                )

            ClassLabel.Size =
                UDim2.new(
                    0.30,
                    0,
                    1,
                    0
                )

            ClassLabel.Position =
                UDim2.new(
                    0.60,
                    0,
                    0,
                    0
                )

            ClassLabel.BackgroundTransparency =
                1

            ClassLabel.Text =
                Object.ClassName

            ClassLabel.TextColor3 =
                Theme.TextSecond

            ClassLabel.TextXAlignment =
                Enum.TextXAlignment.Right

            ClassLabel.TextTruncate =
                Enum.TextTruncate.AtEnd

            ClassLabel.Font =
                Enum.Font.Gotham

            ClassLabel.TextSize =
                10

            ClassLabel.Parent =
                ObjectButton

            --============================================
            -- ESP BUTTON
            --============================================

            local ESPButton =
                Instance.new(
                    "TextButton"
                )

            ESPButton.Size =
                UDim2.fromOffset(
                    28,
                    28
                )

            ESPButton.Position =
                UDim2.new(
                    1,
                    -70,
                    0.5,
                    -14
                )

            ESPButton.BackgroundColor3 =
                Theme.CardHover

            ESPButton.BorderSizePixel =
                0

            ESPButton.Text =
                "○"

            ESPButton.TextColor3 =
                Theme.TextSecond

            ESPButton.Font =
                Enum.Font.GothamBold

            ESPButton.TextSize =
                14

            ESPButton.AutoButtonColor =
                false

            ESPButton.Parent =
                Row

            local ESPCorner =
                Instance.new(
                    "UICorner"
                )

            ESPCorner.CornerRadius =
                UDim.new(
                    0,
                    5
                )

            ESPCorner.Parent =
                ESPButton

            local function UpdateESPButton()

                local Active =
                    ESPObjects[
                        Object
                    ] ~= nil

                if Active then

                    ESPButton.Text =
                        "●"

                    ESPButton.BackgroundColor3 =
                        Theme.Accent

                    ESPButton.TextColor3 =
                        Color3.fromRGB(
                            255,
                            255,
                            255
                        )

                else

                    ESPButton.Text =
                        "○"

                    ESPButton.BackgroundColor3 =
                        Theme.CardHover

                    ESPButton.TextColor3 =
                        Theme.TextSecond

                end
            end

            UpdateESPButton()

            ESPButton.MouseButton1Click:Connect(
                function()

                    ToggleESP(
                        Object
                    )

                    UpdateESPButton()

                end
            )

            --============================================
            -- INFO BUTTON
            --============================================

            local InfoButton =
                Instance.new(
                    "TextButton"
                )

            InfoButton.Size =
                UDim2.fromOffset(
                    32,
                    28
                )

            InfoButton.Position =
                UDim2.new(
                    1,
                    -36,
                    0.5,
                    -14
                )

            InfoButton.BackgroundColor3 =
                Theme.CardHover

            InfoButton.BorderSizePixel =
                0

            InfoButton.Text =
                "i"

            InfoButton.TextColor3 =
                Theme.TextPrimary

            InfoButton.Font =
                Enum.Font.GothamBold

            InfoButton.TextSize =
                12

            InfoButton.AutoButtonColor =
                false

            InfoButton.Parent =
                Row

            local InfoCorner =
                Instance.new(
                    "UICorner"
                )

            InfoCorner.CornerRadius =
                UDim.new(
                    0,
                    5
                )

            InfoCorner.Parent =
                InfoButton

            InfoButton.MouseButton1Click:Connect(
                function()

                    ShowDetails(
                        Object
                    )

                end
            )

            --============================================
            -- OPEN / SELECT
            --============================================

            ObjectButton.MouseEnter:Connect(
                function()

                    Row.BackgroundColor3 =
                        Theme.CardHover

                end
            )

            ObjectButton.MouseLeave:Connect(
                function()

                    Row.BackgroundColor3 =
                        Theme.Card

                end
            )

            ObjectButton.MouseButton1Click:Connect(
                function()

                    ShowDetails(
                        Object
                    )

                end
            )

            -- File-manager behavior: one click on a folder/model with
            -- children opens it immediately. Leaf objects simply select
            -- their details.
            ObjectButton.MouseButton1Click:Connect(
                function()

                    if #SafeChildren(Object) > 0 then
                        NavigateTo(Object, true)
                    else
                        ShowDetails(Object)
                    end

                end
            )
        end
    end

    if ResultCount == 0 then

        local Empty =
            Instance.new(
                "TextLabel"
            )

        Empty.Size =
            UDim2.new(
                1,
                0,
                0,
                30
            )

        Empty.BackgroundTransparency =
            1

        Empty.Text =
            Query == ""
            and "No children."
            or "No results."

        Empty.TextColor3 =
            Theme.TextSecond

        Empty.Font =
            Enum.Font.Gotham

        Empty.TextSize =
            12

        Empty.Parent =
            WorkspaceList
    end
end

--========================================================
-- WORKSPACE EVENTS
--========================================================

-- The Workspace tab is intentionally not rebuilt while typing.
-- Press ROOT to perform a fresh Workspace scan using the current query.
WorkspaceSearchBox:GetPropertyChangedSignal(
    "Text"
):Connect(
    function()
        WorkspaceQuery =
            WorkspaceSearchBox.Text
    end
)

RootButton.MouseButton1Click:Connect(
    function()

        CurrentObject =
            workspace

        WorkspaceQuery =
            ""

        WorkspaceSearchBox.Text =
            ""

        BuildWorkspace()

    end
)

BackButton.MouseButton1Click:Connect(
    function()

        if CurrentObject ==
            workspace then

            return

        end

        local Parent =
            CurrentObject.Parent

        if Parent
            and Parent:IsDescendantOf(
                workspace
            ) then

            CurrentObject =
                Parent

        else

            CurrentObject =
                workspace

        end

        WorkspaceQuery =
            ""

        WorkspaceSearchBox.Text =
            ""

        BuildWorkspace()

    end
)

--========================================================
-- GLOBAL SEARCH PAGE
--========================================================

local SearchPage =
    CreatePage(
        "Search"
    )

local GlobalSearchBox =
    Instance.new(
        "TextBox"
    )

GlobalSearchBox.Size =
    UDim2.new(
        1,
        0,
        0,
        34
    )

GlobalSearchBox.BackgroundColor3 =
    Theme.Card

GlobalSearchBox.BorderSizePixel =
    0

GlobalSearchBox.PlaceholderText =
    "Search entire Workspace..."

GlobalSearchBox.Text =
    ""

GlobalSearchBox.ClearTextOnFocus =
    false

GlobalSearchBox.TextColor3 =
    Theme.TextPrimary

GlobalSearchBox.PlaceholderColor3 =
    Theme.TextSecond

GlobalSearchBox.Font =
    Enum.Font.Gotham

GlobalSearchBox.TextSize =
    12

GlobalSearchBox.Parent =
    SearchPage

local GSCorner =
    Instance.new(
        "UICorner"
    )

GSCorner.CornerRadius =
    UDim.new(
        0,
        6
    )

GSCorner.Parent =
    GlobalSearchBox

local GSPadding =
    Instance.new(
        "UIPadding"
    )

GSPadding.PaddingLeft =
    UDim.new(
        0,
        10
    )

GSPadding.Parent =
    GlobalSearchBox

local GlobalResults =
    Instance.new(
        "ScrollingFrame"
    )

GlobalResults.Size =
    UDim2.new(
        1,
        0,
        1,
        -42
    )

GlobalResults.Position =
    UDim2.fromOffset(
        0,
        42
    )

GlobalResults.BackgroundTransparency =
    1

GlobalResults.BorderSizePixel =
    0

GlobalResults.ScrollBarThickness =
    5

GlobalResults.AutomaticCanvasSize =
    Enum.AutomaticSize.Y

GlobalResults.Parent =
    SearchPage

local GlobalLayout =
    Instance.new(
        "UIListLayout"
    )

GlobalLayout.Padding =
    UDim.new(
        0,
        3
    )

GlobalLayout.Parent =
    GlobalResults

local function ClearGlobalResults()

    for _, Child in
        ipairs(
            GlobalResults:GetChildren()
        ) do

        if Child:IsA(
            "GuiObject"
        ) then

            Child:Destroy()

        end
    end
end

local function BuildGlobalSearch(
    Query
)

    ClearGlobalResults()

    Query =
        string.lower(
            Query
        )

    if Query == "" then
        return
    end

    local Descendants =
        SafeDescendants(
            workspace
        )

    local Results =
        {}

    for _, Object in
        ipairs(
            Descendants
        ) do

        local NameMatch =
            string.find(
                string.lower(
                    Object.Name
                ),
                Query,
                1,
                true
            )

        local ClassMatch =
            string.find(
                string.lower(
                    Object.ClassName
                ),
                Query,
                1,
                true
            )

        local PathMatch =
            string.find(
                string.lower(
                    GetFullPath(
                        Object
                    )
                ),
                Query,
                1,
                true
            )

        if NameMatch
            or ClassMatch
            or PathMatch then

            table.insert(
                Results,
                Object
            )

            if #Results >= 500 then
                break
            end
        end
    end

    table.sort(
        Results,
        function(A, B)

            return GetFullPath(A)
                < GetFullPath(B)

        end
    )

    for Index, Object in
        ipairs(
            Results
        ) do

        local Row =
            Instance.new(
                "Frame"
            )

        Row.Size =
            UDim2.new(
                1,
                0,
                0,
                44
            )

        Row.BackgroundColor3 =
            Theme.Card

        Row.BorderSizePixel =
            0

        Row.LayoutOrder =
            Index

        Row.Parent =
            GlobalResults

        local Corner =
            Instance.new(
                "UICorner"
            )

        Corner.CornerRadius =
            UDim.new(
                0,
                6
            )

        Corner.Parent =
            Row

        local Button =
            Instance.new(
                "TextButton"
            )

        Button.Size =
            UDim2.new(
                1,
                -75,
                1,
                0
            )

        Button.BackgroundTransparency =
            1

        Button.BorderSizePixel =
            0

        Button.Text =
            ""

        Button.AutoButtonColor =
            false

        Button.Parent =
            Row

        local Name =
            Instance.new(
                "TextLabel"
            )

        Name.Size =
            UDim2.new(
                1,
                -20,
                0,
                19
            )

        Name.Position =
            UDim2.fromOffset(
                10,
                3
            )

        Name.BackgroundTransparency =
            1

        Name.Text =
            Object.Name
            .. " ["
            .. Object.ClassName
            .. "]"

        Name.TextColor3 =
            Theme.TextPrimary

        Name.TextXAlignment =
            Enum.TextXAlignment.Left

        Name.TextTruncate =
            Enum.TextTruncate.AtEnd

        Name.Font =
            Enum.Font.GothamMedium

        Name.TextSize =
            11

        Name.Parent =
            Button

        local Path =
            Instance.new(
                "TextLabel"
            )

        Path.Size =
            UDim2.new(
                1,
                -20,
                0,
                16
            )

        Path.Position =
            UDim2.fromOffset(
                10,
                23
            )

        Path.BackgroundTransparency =
            1

        Path.Text =
            GetFullPath(
                Object
            )

        Path.TextColor3 =
            Theme.TextSecond

        Path.TextXAlignment =
            Enum.TextXAlignment.Left

        Path.TextTruncate =
            Enum.TextTruncate.AtEnd

        Path.Font =
            Enum.Font.Gotham

        Path.TextSize =
            9

        Path.Parent =
            Button

        local SearchInfo =
            Instance.new(
                "TextButton"
            )

        SearchInfo.Size =
            UDim2.fromOffset(
                32,
                28
            )

        SearchInfo.Position =
            UDim2.new(
                1,
                -36,
                0.5,
                -14
            )

        SearchInfo.BackgroundColor3 =
            Theme.CardHover

        SearchInfo.BorderSizePixel =
            0

        SearchInfo.Text =
            "i"

        SearchInfo.TextColor3 =
            Theme.TextPrimary

        SearchInfo.Font =
            Enum.Font.GothamBold

        SearchInfo.TextSize =
            12

        SearchInfo.AutoButtonColor =
            false

        SearchInfo.Parent =
            Row

        local SearchInfoCorner =
            Instance.new(
                "UICorner"
            )

        SearchInfoCorner.CornerRadius =
            UDim.new(
                0,
                5
            )

        SearchInfoCorner.Parent =
            SearchInfo

        Button.MouseEnter:Connect(
            function()

                Row.BackgroundColor3 =
                    Theme.CardHover

            end
        )

        Button.MouseLeave:Connect(
            function()

                Row.BackgroundColor3 =
                    Theme.Card

            end
        )

        Button.MouseButton1Click:Connect(
            function()

                ShowDetails(
                    Object
                )

            end
        )

        SearchInfo.MouseButton1Click:Connect(
            function()

                ShowDetails(
                    Object
                )

            end
        )
    end

    if #Results == 0 then

        local Empty =
            Instance.new(
                "TextLabel"
            )

        Empty.Size =
            UDim2.new(
                1,
                0,
                0,
                30
            )

        Empty.BackgroundTransparency =
            1

        Empty.Text =
            "No results."

        Empty.TextColor3 =
            Theme.TextSecond

        Empty.Font =
            Enum.Font.Gotham

        Empty.TextSize =
            12

        Empty.Parent =
            GlobalResults
    end
end

GlobalSearchBox:GetPropertyChangedSignal(
    "Text"
):Connect(
    function()

        BuildGlobalSearch(
            GlobalSearchBox.Text
        )

    end
)

--========================================================
-- PLAYERS PAGE
--========================================================

local PlayersPage =
    CreatePage(
        "Players"
    )

local PlayersTitle =
    Instance.new(
        "TextLabel"
    )

PlayersTitle.Size =
    UDim2.new(
        1,
        0,
        0,
        30
    )

PlayersTitle.BackgroundTransparency =
    1

PlayersTitle.Text =
    "Players"

PlayersTitle.TextColor3 =
    Theme.TextPrimary

PlayersTitle.Font =
    Enum.Font.GothamBold

PlayersTitle.TextSize =
    18

PlayersTitle.TextXAlignment =
    Enum.TextXAlignment.Left

PlayersTitle.Parent =
    PlayersPage

local PlayersList =
    Instance.new(
        "ScrollingFrame"
    )

PlayersList.Size =
    UDim2.new(
        1,
        0,
        1,
        -38
    )

PlayersList.Position =
    UDim2.fromOffset(
        0,
        38
    )

PlayersList.BackgroundTransparency =
    1

PlayersList.BorderSizePixel =
    0

PlayersList.ScrollBarThickness =
    5

PlayersList.AutomaticCanvasSize =
    Enum.AutomaticSize.Y

PlayersList.Parent =
    PlayersPage

local PlayersLayout =
    Instance.new(
        "UIListLayout"
    )

PlayersLayout.Padding =
    UDim.new(
        0,
        4
    )

PlayersLayout.Parent =
    PlayersList

BuildPlayers = function()

    for _, Child in
        ipairs(
            PlayersList:GetChildren()
        ) do

        if Child:IsA(
            "GuiObject"
        ) then

            Child:Destroy()

        end
    end

    for Index, Player in
        ipairs(
            Players:GetPlayers()
        ) do

        local Row =
            Instance.new(
                "TextButton"
            )

        Row.Size =
            UDim2.new(
                1,
                0,
                0,
                55
            )

        Row.LayoutOrder =
            Index

        Row.BackgroundColor3 =
            Theme.Card

        Row.BorderSizePixel =
            0

        Row.Text =
            ""

        Row.AutoButtonColor =
            false

        Row.Parent =
            PlayersList

        local Corner =
            Instance.new(
                "UICorner"
            )

        Corner.CornerRadius =
            UDim.new(
                0,
                7
            )

        Corner.Parent =
            Row

        local Name =
            Instance.new(
                "TextLabel"
            )

        Name.Size =
            UDim2.new(
                1,
                -20,
                0,
                21
            )

        Name.Position =
            UDim2.fromOffset(
                10,
                6
            )

        Name.BackgroundTransparency =
            1

        Name.Text =
            Player.DisplayName

        Name.TextColor3 =
            Theme.TextPrimary

        Name.TextXAlignment =
            Enum.TextXAlignment.Left

        Name.Font =
            Enum.Font.GothamBold

        Name.TextSize =
            13

        Name.Parent =
            Row

        local Info =
            Instance.new(
                "TextLabel"
            )

        Info.Size =
            UDim2.new(
                1,
                -20,
                0,
                18
            )

        Info.Position =
            UDim2.fromOffset(
                10,
                29
            )

        Info.BackgroundTransparency =
            1

        Info.Text =
            "@"
            .. Player.Name
            .. "  •  UserId: "
            .. tostring(
                Player.UserId
            )

        Info.TextColor3 =
            Theme.TextSecond

        Info.TextXAlignment =
            Enum.TextXAlignment.Left

        Info.Font =
            Enum.Font.Gotham

        Info.TextSize =
            10

        Info.Parent =
            Row

        Row.MouseEnter:Connect(
            function()

                Row.BackgroundColor3 =
                    Theme.CardHover

            end
        )

        Row.MouseLeave:Connect(
            function()

                Row.BackgroundColor3 =
                    Theme.Card

            end
        )

        Row.MouseButton1Click:Connect(
            function()

                ShowDetails(
                    Player
                )

            end
        )

    end
end

Players.PlayerAdded:Connect(
    BuildPlayers
)

Players.PlayerRemoving:Connect(
    BuildPlayers
)

--========================================================
-- VISUAL PAGE
--========================================================

local VisualPage =
    CreatePage(
        "Visual"
    )

local VisualTitle =
    Instance.new(
        "TextLabel"
    )

VisualTitle.Size =
    UDim2.new(
        1,
        0,
        0,
        30
    )

VisualTitle.BackgroundTransparency =
    1

VisualTitle.Text =
    "Visual"

VisualTitle.TextColor3 =
    Theme.TextPrimary

VisualTitle.Font =
    Enum.Font.GothamBold

VisualTitle.TextSize =
    18

VisualTitle.TextXAlignment =
    Enum.TextXAlignment.Left

VisualTitle.Parent =
    VisualPage

local PlayersESPButton
local WorldESPButton

local ESPRangeHint = Instance.new("TextLabel")
ESPRangeHint.Size = UDim2.new(1, 0, 0, 30)
ESPRangeHint.BackgroundTransparency = 1
ESPRangeHint.Text = "ESP RANGE: MAX • NEON: ON • Through walls"
ESPRangeHint.TextColor3 = Color3.fromRGB(0, 255, 140)
ESPRangeHint.Font = Enum.Font.GothamBold
ESPRangeHint.TextSize = 11
ESPRangeHint.TextXAlignment = Enum.TextXAlignment.Left
ESPRangeHint.LayoutOrder = 1
ESPRangeHint.Parent = VisualPage

local ClearESPButton = Instance.new("TextButton")

ClearESPButton.Size = UDim2.new(1, 0, 0, 38)
ClearESPButton.BackgroundColor3 = Theme.Card
ClearESPButton.BorderSizePixel = 0
ClearESPButton.Text = "Clear All ESP"
ClearESPButton.TextColor3 = Theme.TextPrimary
ClearESPButton.Font = Enum.Font.GothamMedium
ClearESPButton.TextSize = 12
ClearESPButton.AutoButtonColor = false
ClearESPButton.LayoutOrder = 2
ClearESPButton.Parent = VisualPage

local ClearESPCorner = Instance.new("UICorner")
ClearESPCorner.CornerRadius = UDim.new(0, 7)
ClearESPCorner.Parent = ClearESPButton

ClearESPButton.MouseButton1Click:Connect(function()
    ClearAllESP()
    GlobalESPPlayers = false
    GlobalESPAll = false
    if PlayersESPButton then
        PlayersESPButton.Text = "ESP People: OFF"
    end
    if WorldESPButton then
        WorldESPButton.Text = "ESP World: OFF"
    end
end)

PlayersESPButton = Instance.new("TextButton")
PlayersESPButton.Size = UDim2.new(1, 0, 0, 38)
PlayersESPButton.BackgroundColor3 = Theme.Card
PlayersESPButton.BorderSizePixel = 0
PlayersESPButton.Text = "ESP People: OFF"
PlayersESPButton.TextColor3 = Theme.TextPrimary
PlayersESPButton.Font = Enum.Font.GothamMedium
PlayersESPButton.TextSize = 12
PlayersESPButton.AutoButtonColor = false
PlayersESPButton.LayoutOrder = 3
PlayersESPButton.Parent = VisualPage

local PlayersESPCorner = Instance.new("UICorner")
PlayersESPCorner.CornerRadius = UDim.new(0, 7)
PlayersESPCorner.Parent = PlayersESPButton

PlayersESPButton.MouseButton1Click:Connect(function()
    SetPlayerESPEnabled(not GlobalESPPlayers)

    if GlobalESPPlayers then
        PlayersESPButton.Text = "ESP People: ON"
        PlayersESPButton.BackgroundColor3 = Theme.Accent
    else
        PlayersESPButton.Text = "ESP People: OFF"
        PlayersESPButton.BackgroundColor3 = Theme.Card
    end
end)

WorldESPButton = Instance.new("TextButton")
WorldESPButton.Size = UDim2.new(1, 0, 0, 38)
WorldESPButton.BackgroundColor3 = Theme.Card
WorldESPButton.BorderSizePixel = 0
WorldESPButton.Text = "ESP World: OFF"
WorldESPButton.TextColor3 = Theme.TextPrimary
WorldESPButton.Font = Enum.Font.GothamMedium
WorldESPButton.TextSize = 12
WorldESPButton.AutoButtonColor = false
WorldESPButton.LayoutOrder = 4
WorldESPButton.Parent = VisualPage

local WorldESPCorner = Instance.new("UICorner")
WorldESPCorner.CornerRadius = UDim.new(0, 7)
WorldESPCorner.Parent = WorldESPButton

WorldESPButton.MouseButton1Click:Connect(function()
    SetAllESPEnabled(not GlobalESPAll)

    if GlobalESPAll then
        WorldESPButton.Text = "ESP World: ON"
        WorldESPButton.BackgroundColor3 = Theme.Accent
    else
        WorldESPButton.Text = "ESP World: OFF"
        WorldESPButton.BackgroundColor3 = Theme.Card
    end
end)

local BackgroundSection = Instance.new("TextLabel")
BackgroundSection.Size = UDim2.new(1, 0, 0, 24)
BackgroundSection.BackgroundTransparency = 1
BackgroundSection.Text = "BACKGROUND"
BackgroundSection.TextColor3 = Theme.TextSecond
BackgroundSection.TextXAlignment = Enum.TextXAlignment.Left
BackgroundSection.Font = Enum.Font.GothamBold
BackgroundSection.TextSize = 11
BackgroundSection.LayoutOrder = 5
BackgroundSection.Parent = VisualPage

local BackgroundRow = Instance.new("Frame")
BackgroundRow.Size = UDim2.new(1, 0, 0, 36)
BackgroundRow.BackgroundTransparency = 1
BackgroundRow.LayoutOrder = 6
BackgroundRow.Parent = VisualPage

local BackgroundInput = Instance.new("TextBox")
BackgroundInput.Size = UDim2.new(1, -102, 1, 0)
BackgroundInput.Position = UDim2.fromOffset(0, 0)
BackgroundInput.BackgroundColor3 = Theme.Card
BackgroundInput.BorderSizePixel = 0
BackgroundInput.ClearTextOnFocus = false
BackgroundInput.PlaceholderText = "PNG path or rbxassetid / ID..."
BackgroundInput.TextColor3 = Theme.TextPrimary
BackgroundInput.PlaceholderColor3 = Theme.TextSecond
BackgroundInput.Font = Enum.Font.Gotham
BackgroundInput.TextSize = 11
BackgroundInput.Text = tostring(YUMMER_CONFIG.Background or "")
BackgroundInput.Parent = BackgroundRow

local BackgroundInputCorner = Instance.new("UICorner")
BackgroundInputCorner.CornerRadius = UDim.new(0, 7)
BackgroundInputCorner.Parent = BackgroundInput

local BackgroundApply = Instance.new("TextButton")
BackgroundApply.Size = UDim2.fromOffset(94, 36)
BackgroundApply.Position = UDim2.new(1, -94, 0, 0)
BackgroundApply.BackgroundColor3 = Theme.Accent
BackgroundApply.BorderSizePixel = 0
BackgroundApply.Text = "Apply"
BackgroundApply.TextColor3 = Color3.fromRGB(255, 255, 255)
BackgroundApply.Font = Enum.Font.GothamBold
BackgroundApply.TextSize = 11
BackgroundApply.AutoButtonColor = false
BackgroundApply.Parent = BackgroundRow

local BackgroundApplyCorner = Instance.new("UICorner")
BackgroundApplyCorner.CornerRadius = UDim.new(0, 7)
BackgroundApplyCorner.Parent = BackgroundApply

local BackgroundClear = Instance.new("TextButton")
BackgroundClear.Size = UDim2.new(1, 0, 0, 32)
BackgroundClear.BackgroundColor3 = Theme.Card
BackgroundClear.BorderSizePixel = 0
BackgroundClear.Text = "Clear background"
BackgroundClear.TextColor3 = Theme.TextPrimary
BackgroundClear.Font = Enum.Font.GothamMedium
BackgroundClear.TextSize = 11
BackgroundClear.AutoButtonColor = false
BackgroundClear.LayoutOrder = 7
BackgroundClear.Parent = VisualPage

local BackgroundClearCorner = Instance.new("UICorner")
BackgroundClearCorner.CornerRadius = UDim.new(0, 7)
BackgroundClearCorner.Parent = BackgroundClear

local function SetHubBackground(Value)
    local Asset = ResolveImageAsset(Value)

    if Asset then
        ApplyBackgroundAsset(
            HubBackground,
            Asset
        )

        HubBackground.ImageTransparency =
            YUMMER_CONFIG.BackgroundImageTransparency

        HubBackground.AnchorPoint =
            Vector2.new(0.5, 0.5)

        HubBackground.Position =
            UDim2.fromScale(0.5, 0.5)

        Main.BackgroundTransparency =
            YUMMER_CONFIG.MainPanelTransparency

        -- The info panel stays separate and does not receive the hub image.

        YUMMER_CONFIG.Background =
            tostring(Value)
    else
        HubBackground.Image = ""
        HubBackground.Visible = false

        Main.BackgroundTransparency = 0
        DetailPanel.BackgroundTransparency = 0

        YUMMER_CONFIG.Background = ""
    end
end

BackgroundApply.MouseButton1Click:Connect(function()
    SetHubBackground(BackgroundInput.Text)
end)

BackgroundInput.FocusLost:Connect(function(EnterPressed)
    if EnterPressed then
        SetHubBackground(BackgroundInput.Text)
    end
end)

BackgroundClear.MouseButton1Click:Connect(function()
    BackgroundInput.Text = ""
    SetHubBackground("")
end)

local VisualLayout =
    Instance.new(
        "UIListLayout"
    )

VisualLayout.Padding =
    UDim.new(
        0,
        7
    )

VisualLayout.Parent =
    VisualPage

local Presets = {
    Purple =
        Color3.fromRGB(
            114,
            96,
            255
        ),

    Blue =
        Color3.fromRGB(
            70,
            150,
            240
        ),

    Green =
        Color3.fromRGB(
            75,
            190,
            115
        ),

    Red =
        Color3.fromRGB(
            220,
            75,
            75
        ),

    Orange =
        Color3.fromRGB(
            240,
            160,
            55
        ),
}

for Name, Color in
    pairs(
        Presets
    ) do

    local Button =
        Instance.new(
            "TextButton"
        )

    Button.Size =
        UDim2.new(
            1,
            0,
            0,
            38
        )

    Button.BackgroundColor3 =
        Color

    Button.BorderSizePixel =
        0

    Button.Text =
        Name

    Button.TextColor3 =
        Color3.fromRGB(
            255,
            255,
            255
        )

    Button.Font =
        Enum.Font.GothamMedium

    Button.TextSize =
        12

    Button.AutoButtonColor =
        false

    Button.Parent =
        VisualPage

    local Corner =
        Instance.new(
            "UICorner"
        )

    Corner.CornerRadius =
        UDim.new(
            0,
            7
        )

    Corner.Parent =
        Button

    Button.MouseButton1Click:Connect(
        function()

            Theme.Accent =
                Color

            ESPColor =
                Color

            Dot.BackgroundColor3 =
                Color

            for ButtonName, SidebarButton in
                pairs(
                    SidebarButtons
                ) do

                if ButtonName ==
                    CurrentPage then

                    SidebarButton.BackgroundColor3 =
                        Color

                end
            end

            for Object, Data in
                pairs(
                    ESPObjects
                ) do

                if typeof(Data) ==
                    "Instance" then

                    if Data:IsA(
                        "Highlight"
                    ) then

                        Data.FillColor =
                            Color

                        Data.OutlineColor =
                            Color

                    end

                elseif typeof(Data) ==
                    "table" then

                    for _, Highlight in
                        ipairs(
                            Data
                        ) do

                        if Highlight
                            and Highlight.Parent then

                            Highlight.FillColor =
                                Color

                            Highlight.OutlineColor =
                                Color

                        end
                    end
                end
            end
        end
    )
end

--========================================================
-- SIDEBAR
--========================================================

CreateSidebarButton(
    "Home",
    "Início",
    1
)

CreateSidebarButton(
    "Workspace",
    "Workspace",
    2
)

CreateSidebarButton(
    "Players",
    "Players",
    3
)

CreateSidebarButton(
    "Search",
    "Global Search",
    4
)

CreateSidebarButton(
    "Visual",
    "Visual",
    5
)

--========================================================
-- MAIN WINDOW DRAG + RESIZE
--========================================================

local function BeginMainDrag(Input)
    MainDragging = true
    MainDragStart = Input.Position
    MainStartPosition = Main.Position
end

local function EndMainDrag()
    MainDragging = false
    MainDragStart = nil
    MainStartPosition = nil
end

local function BeginMainResize(Input)
    MainResizing = true
    MainResizeStart = Input.Position
    MainResizeStartSize = Main.AbsoluteSize
end

local function EndMainResize()
    MainResizing = false
    MainResizeStart = nil
    MainResizeStartSize = nil
end

TopBar.InputBegan:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1
        or Input.UserInputType == Enum.UserInputType.Touch then

        BeginMainDrag(Input)

        Input.Changed:Connect(function()
            if Input.UserInputState == Enum.UserInputState.End then
                EndMainDrag()
            end
        end)
    end
end)

MainResizeHandle.InputBegan:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1
        or Input.UserInputType == Enum.UserInputType.Touch then

        BeginMainResize(Input)

        Input.Changed:Connect(function()
            if Input.UserInputState == Enum.UserInputState.End then
                EndMainResize()
            end
        end)
    end
end)

--========================================================
-- DETAIL PANEL DRAG + RESIZE
--========================================================

local function BeginDetailDrag(Input)
    DetailDragging = true
    DetailDragStart = Input.Position
    DetailStartPosition = DetailPanel.Position
end

local function EndDetailDrag()
    DetailDragging = false
    DetailDragStart = nil
    DetailStartPosition = nil
end

local function BeginDetailResize(Input)
    DetailResizing = true
    DetailResizeStart = Input.Position
    DetailResizeStartSize = DetailPanel.AbsoluteSize
end

local function EndDetailResize()
    DetailResizing = false
    DetailResizeStart = nil
    DetailResizeStartSize = nil
end

DetailHeader.InputBegan:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1
        or Input.UserInputType == Enum.UserInputType.Touch then

        -- Buttons in the header remain clickable.
        if Input.Target and Input.Target:IsA("GuiButton") then
            return
        end

        BeginDetailDrag(Input)

        Input.Changed:Connect(function()
            if Input.UserInputState == Enum.UserInputState.End then
                EndDetailDrag()
            end
        end)
    end
end)

DetailResizeHandle.InputBegan:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1
        or Input.UserInputType == Enum.UserInputType.Touch then

        BeginDetailResize(Input)

        Input.Changed:Connect(function()
            if Input.UserInputState == Enum.UserInputState.End then
                EndDetailResize()
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(Input)
    if Input.UserInputType ~= Enum.UserInputType.MouseMovement
        and Input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    local Delta = Input.Position

    if MainDragging and MainDragStart and MainStartPosition then
        local Offset = Delta - MainDragStart

        Main.Position = UDim2.new(
            MainStartPosition.X.Scale,
            MainStartPosition.X.Offset + Offset.X,
            MainStartPosition.Y.Scale,
            MainStartPosition.Y.Offset + Offset.Y
        )
    end

    if DetailDragging and DetailDragStart and DetailStartPosition then
        local Offset = Delta - DetailDragStart

        DetailPanel.Position = UDim2.new(
            DetailStartPosition.X.Scale,
            DetailStartPosition.X.Offset + Offset.X,
            DetailStartPosition.Y.Scale,
            DetailStartPosition.Y.Offset + Offset.Y
        )
    end

    if MainResizing and MainResizeStart and MainResizeStartSize then
        local Offset = Delta - MainResizeStart

        local NewWidth = math.clamp(
            MainResizeStartSize.X + Offset.X,
            520,
            math.max(520, (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 1000) - 30)
        )

        local NewHeight = math.clamp(
            MainResizeStartSize.Y + Offset.Y,
            360,
            math.max(360, (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 700) - 30)
        )

        Main.Size = UDim2.fromOffset(
            math.floor(NewWidth),
            math.floor(NewHeight)
        )

        if DetailVisible then
            -- Keep the detail panel independent after it has been opened.
            -- Only its own resize handle moves its size.
        end
    end

    if DetailResizing and DetailResizeStart and DetailResizeStartSize then
        local Offset = Delta - DetailResizeStart

        local NewWidth = math.clamp(
            DetailResizeStartSize.X + Offset.X,
            380,
            math.max(380, (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X or 1000) - 16)
        )

        local NewHeight = math.clamp(
            DetailResizeStartSize.Y + Offset.Y,
            360,
            math.max(360, (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 700) - 16)
        )

        DetailPanel.Size = UDim2.fromOffset(
            math.floor(NewWidth),
            math.floor(NewHeight)
        )
    end
end)

--========================================================
-- DELETE KEY TOGGLE
--========================================================

local function SetHubVisible(Visible)
    HubVisible = Visible

    if HubVisible then
        ScreenGui.Enabled = true
        Main.Visible = true

        if DetailVisible then
            DetailPanel.Visible = true
        end

        LauncherVisible = false
        Launcher.Visible = false
    else
        Main.Visible = false
        DetailPanel.Visible = false

        LauncherVisible = true
        Launcher.Visible = true
    end
end

Launcher.MouseButton1Click:Connect(function()
    SetHubVisible(true)
end)

UserInputService.InputBegan:Connect(function(Input, GameProcessed)
    if GameProcessed then
        return
    end

    if Input.KeyCode == YUMMER_CONFIG.ToggleKey then
        SetHubVisible(not HubVisible)
    end
end)

--========================================================
-- TOGGLE
--========================================================

UserInputService.InputBegan:Connect(
    function(
        Input,
        GameProcessed
    )

        if GameProcessed then
            return
        end

        if Input.KeyCode ==
            Enum.KeyCode.RightShift then

            ScreenGui.Enabled =
                not ScreenGui.Enabled

        end
    end
)

--========================================================
-- CLEANUP IF OBJECTS DISAPPEAR
--========================================================

workspace.DescendantRemoving:Connect(
    function(Object)

        if ESPObjects[
            Object
        ] then

            DestroyESP(
                Object
            )

        end

        DisconnectPropertyLocks(Object)
        LockedProperties[Object] = nil

        if CurrentObject ==
            Object then

            CurrentObject =
                workspace
        end
    end
)

-- No automatic Workspace rebuilds here.
-- This is deliberate: large maps can contain thousands of instances,
-- and rebuilding the Explorer every time an instance is added/removed
-- can freeze or crash the client. Use ROOT to refresh manually.

--========================================================
-- HOME
--========================================================

local HomePage =
    CreatePage(
        "Home"
    )

local HomeTitle =
    Instance.new(
        "TextLabel"
    )

HomeTitle.Size =
    UDim2.new(
        1,
        0,
        0,
        30
    )

HomeTitle.BackgroundTransparency =
    1

HomeTitle.Text =
    "Workspace Inspector"

HomeTitle.TextColor3 =
    Theme.TextPrimary

HomeTitle.Font =
    Enum.Font.GothamBold

HomeTitle.TextSize =
    18

HomeTitle.TextXAlignment =
    Enum.TextXAlignment.Left

HomeTitle.Parent =
    HomePage

local HomeInfo =
    Instance.new(
        "TextLabel"
    )

HomeInfo.Size =
    UDim2.new(
        1,
        -10,
        0,
        120
    )

HomeInfo.Position =
    UDim2.fromOffset(
        0,
        40
    )

HomeInfo.BackgroundColor3 =
    Theme.Card

HomeInfo.BorderSizePixel =
    0

HomeInfo.Text =
    "CLEAN HUB\n"
    .. "Workspace Inspector\n\n"
    .. "Player: "
    .. LocalPlayer.DisplayName
    .. "\nUsername: @"
    .. LocalPlayer.Name
    .. "\nUserId: "
    .. tostring(
        LocalPlayer.UserId
    )

HomeInfo.TextColor3 =
    Theme.TextPrimary

HomeInfo.TextXAlignment =
    Enum.TextXAlignment.Left

HomeInfo.TextYAlignment =
    Enum.TextYAlignment.Top

HomeInfo.Font =
    Enum.Font.Gotham

HomeInfo.TextSize =
    12

HomeInfo.Parent =
    HomePage

local HomeCorner =
    Instance.new(
        "UICorner"
    )

HomeCorner.CornerRadius =
    UDim.new(
        0,
        8
    )

HomeCorner.Parent =
    HomeInfo

local HomePadding =
    Instance.new(
        "UIPadding"
    )

HomePadding.PaddingLeft =
    UDim.new(
        0,
        12
    )

HomePadding.PaddingTop =
    UDim.new(
        0,
        10
    )

HomePadding.Parent =
    HomeInfo

--========================================================
-- INITIAL STATE
--========================================================

CurrentObject =
    workspace

-- Workspace is lazy-loaded on demand.
-- This avoids scanning/rendering a large map during startup.
BuildPlayers()

SelectPage(
    "Home"
)

--========================================================
-- FINAL LOG
--========================================================

print(
    "[CleanHub] Legacy-style full build loaded."
)

print(
    "[CleanHub] Workspace:",
    #SafeDescendants(
        workspace
    ),
    "descendants"
)


-- Start with the full hub visible.
SetHubVisible(true)


do
    local Asset = ResolveImageAsset(YUMMER_CONFIG.Background)
    if Asset then
        ApplyBackgroundAsset(
            HubBackground,
            Asset
        )
        Main.BackgroundTransparency =
            YUMMER_CONFIG.MainPanelTransparency

        DetailPanel.BackgroundTransparency = 0
    else
        HubBackground.Visible = false
        Main.BackgroundTransparency = 0
        DetailPanel.BackgroundTransparency = 0
    end
end