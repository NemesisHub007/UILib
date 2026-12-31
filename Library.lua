local GetEnv = (type(getgenv) == "function" and getgenv) or function()
    return _G
end

local Env = GetEnv()

if Env.Nemesis and Env.Nemesis.Unload then
    local Ok, Report = pcall(function() return Env.Nemesis:Unload() end)
    if not Ok or (type(Report) == "table" and Report.Completed == false) then
        local Old = Env.Nemesis
        if Old.NativeActions then pcall(Old.NativeActions.Fail, Old.NativeActions, "unload.incomplete: retry Unload", 30) end
        return Old -- keep the recovery UI; never initialize a second controller over failed hooks
    end
end

local Library = { } do
    local clonefunction = (type(clonefunction) == "function" and clonefunction) or function(Fn)
        return Fn
    end

    local function SafeClone(Fn)
        if type(Fn) ~= "function" then return nil end
        local Ok, Cloned = pcall(clonefunction, Fn)
        return (Ok and type(Cloned) == "function") and Cloned or Fn
    end

    local cloneref = SafeClone(cloneref) or function(Object)
        return Object
    end

    local HttpRequest = SafeClone(
        (type(request) == "function" and request)
        or (type(http_request) == "function" and http_request)
        or (type(http) == "table" and type(http.request) == "function" and http.request)
        or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
    )

    local SetClipboard = SafeClone(
        (type(setclipboard) == "function" and setclipboard)
        or (type(toclipboard) == "function" and toclipboard)
        or (type(set_clipboard) == "function" and set_clipboard)
    )

    local ProtectGuiFn = SafeClone(
        (type(protectgui) == "function" and protectgui)
        or (type(protect_gui) == "function" and protect_gui)
        or (type(syn) == "table" and type(syn.protect_gui) == "function" and syn.protect_gui)
    )

    local Players = cloneref(game:GetService("Players"))
    local Workspace = cloneref(game:GetService("Workspace"))
    local UserInputService = cloneref(game:GetService("UserInputService"))
    local RunService = cloneref(game:GetService("RunService"))
    local TweenService = cloneref(game:GetService("TweenService"))
    local ContextActionService = cloneref(game:GetService("ContextActionService"))
    local HttpService = cloneref(game:GetService("HttpService"))
    local GuiService = cloneref(game:GetService("GuiService"))
    local TextService = cloneref(game:GetService("TextService"))
    local StatsService = cloneref(game:GetService("Stats"))
    local MarketplaceService = cloneref(game:GetService("MarketplaceService"))
    local ContentProvider = cloneref(game:GetService("ContentProvider"))

    local LocalPlayer = cloneref(Players.LocalPlayer or Players.PlayerAdded:Wait())
    local GuiInset = GuiService:GetGuiInset().Y
    local IsMobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

    local function GenerateSafeName()
        local Ok, Guid = pcall(function()
            return HttpService:GenerateGUID(false)
        end)

        if Ok and type(Guid) == "string" then
            return string.gsub(Guid, "-", "")
        end

        return string.format("ui_%x_%x", math.random(0x1000, 0xFFFF), math.random(0x1000, 0xFFFF))
    end

    local function ProtectGui(Gui)
        if ProtectGuiFn and typeof(Gui) == "Instance" then
            pcall(ProtectGuiFn, Gui)
        end
    end

    local function GetSafeGui()
        local SafeProvider = SafeClone(gethui)
        if SafeProvider then
            local Ok, Container = pcall(SafeProvider)
            if Ok and typeof(Container) == "Instance" then
                return cloneref(Container), "gethui"
            end
        end

        error("[Nemesis] Strict mode: gethui() is required and must return a valid GUI container.")
    end

    local function SafeHttpGet(Url, Headers)
        if HttpRequest then
            local Ok, Response = pcall(HttpRequest, {
                Url = Url,
                Method = "GET",
                Headers = Headers
            })

            if Ok and type(Response) == "table" and Response.StatusCode == 200 and type(Response.Body) == "string" then
                return Response.Body
            end
        end

        return nil
    end

    local SafeGuiParent, SafeGuiProvider = GetSafeGui()

    Library.Directory = "Nemesis"
    Library.ConfigFolder = "Nemesis/Configs"
    Library.AssetsFolder = "Nemesis/Assets"

    if type(isfolder) == "function" and type(makefolder) == "function" then
        for _, Folder in { Library.Directory, Library.ConfigFolder, Library.AssetsFolder } do
            if not isfolder(Folder) then
                pcall(makefolder, Folder)
            end
        end
    end

    local UiFont
    local UiFontBold

    local CustomFont = { } do
        local FontMagics = {
            "\0\1\0\0",
            "OTTO",
            "true",
            "ttcf",
            "wOFF"
        }

        local function LooksLikeFont(Body)
            if type(Body) ~= "string" or #Body < 4096 then
                return false
            end

            local Head = string.sub(Body, 1, 4)

            for _, Magic in FontMagics do
                if Head == Magic then
                    return true
                end
            end

            return false
        end

        function CustomFont:New(Name, Weight, Style, Data)
            if type(isfile) ~= "function"
                or type(writefile) ~= "function"
                or type(readfile) ~= "function"
                or type(getcustomasset) ~= "function"
            then
                return nil
            end

            local JsonPath = Library.AssetsFolder .. "/" .. Name .. ".json"
            local FontPath = Library.AssetsFolder .. "/" .. Name .. ".ttf"

            if isfile(FontPath) and not LooksLikeFont(readfile(FontPath)) then
                if type(delfile) == "function" then
                    pcall(delfile, FontPath)
                end
            end

            if not isfile(FontPath) then
                local Body = SafeHttpGet(Data.Url)

                if not LooksLikeFont(Body) then
                    return nil
                end

                writefile(FontPath, Body)
            end

            local FontData = {
                name = Name,
                faces = {
                    {
                        name = Weight == 700 and "Bold" or "Regular",
                        weight = Weight,
                        style = Style,
                        assetId = getcustomasset(FontPath)
                    }
                }
            }

            writefile(JsonPath, HttpService:JSONEncode(FontData))

            local Asset = getcustomasset(JsonPath)
            return Font.new(Asset, Weight == 700 and Enum.FontWeight.Bold or Enum.FontWeight.Regular, Enum.FontStyle.Normal)
        end

        local MainOk, MainFont = pcall(function()
            return CustomFont:New("Inter", 400, "normal", {
                Url = "https://github.com/Da7mu/font/raw/refs/heads/main/Inter%20Medium%20500.ttf"
            })
        end)

        UiFont = (MainOk and MainFont) or Font.fromEnum(Enum.Font.GothamMedium)
        UiFontBold = UiFont
    end

    Library.Font = UiFont
    Library.TitleFont = UiFontBold

    local IconPack

    local function LoadIconPack()
        pcall(function()
            if type(loadstring) ~= "function" then return end

            local Url = "https://raw.githubusercontent.com/Footagesus/Icons/main/Main-v2.lua"
            local Source = SafeHttpGet(Url)
            if not Source then return end

            local Loader = loadstring(Source)
            if type(Loader) ~= "function" then return end

            IconPack = Loader()
            if IconPack and IconPack.SetIconsType then
                IconPack.SetIconsType("lucide")
            end
        end)
    end
    LoadIconPack()

    local function ResolveIcon(Icon)
        if type(Icon) == "number" then
            return "rbxassetid://" .. Icon
        end

        if type(Icon) ~= "string" then
            return "rbxassetid://0"
        end

        if string.match(Icon, "^rbxassetid://") or string.match(Icon, "^rbxasset://") then
            return Icon
        end

        if string.match(Icon, "^%d+$") then
            return "rbxassetid://" .. Icon
        end

        if IconPack then
            local Ok, Result, Offset, Size = pcall(function()
                return IconPack.GetIcon(Icon)
            end)

            if Ok and Result and Result ~= "rbxassetid://0" then
                return Result, Offset, Size
            end
        end

        return "rbxassetid://0"
    end

    local function ToVector2(Value)
        if typeof(Value) == "Vector2" then
            return Value
        end

        if type(Value) == "table" then
            return Vector2.new(Value[1] or Value.X or 0, Value[2] or Value.Y or 0)
        end

        return Vector2.new(0, 0)
    end

    local IconRequests = setmetatable({}, { __mode = "k" })
    local function ApplyIcon(Object, Icon)
        if not Icon or Icon == "" then return end
        IconRequests[Object] = Icon

        local Image, Offset, Size = ResolveIcon(Icon)

        Object.Image = Image
        Object.ImageRectOffset = ToVector2(Offset)
        Object.ImageRectSize = ToVector2(Size)
    end

    local function MeasureText(Text, Size, Width, FontFace)
        local Scale = Library.UIScale and Library.UIScale.Instance.Scale or 1
        Size, Width = math.max(1, math.floor(Size * Scale + 0.5)), Width * Scale
        local Params
        local Ok, Bounds = pcall(function()
            Params = Instance.new("GetTextBoundsParams")
            Library.ExternalInstances[Params] = true
            Params.Text = Text
            Params.Font = FontFace or UiFont
            Params.Size = Size
            Params.Width = Width
            return TextService:GetTextBoundsAsync(Params)
        end)
        if Params then
            Params:Destroy()
            Library.ExternalInstances[Params] = nil
        end

        if Ok and Bounds then return Bounds / Scale end
        local FallbackOk, Fallback = pcall(function()
            return TextService:GetTextSize(Text, Size, Enum.Font.GothamMedium, Vector2.new(Width, 100000))
        end)
        if FallbackOk then return Fallback / Scale end
        local Estimate = math.min((utf8.len(Text) or #Text) * Size * 0.52, Width)
        return Vector2.new(Estimate, Size * 1.25) / Scale
    end

    Library.__index = Library
    Library.Version = "1.2"
    Library.StyleVersion = 5
    Library.PageTabsVersion = 1
    Library.ButtonRowsVersion = 1
    Library.ControlDescriptionsVersion = 1
    Library.CapsuleUIVersion = 1
    Library.HotkeyVersion = 2
    Library.HUDLayoutVersion = 1
    Library.WindowLayout = { Inset = 16, ColumnGap = 12, Columns = 3, Border = 7 }
    Library.WindowWidth, Library.WindowHeight = 815, 704
    local Menu = {
        Edge = Color3.fromRGB(65, 81, 179), Outline = Color3.fromRGB(136, 59, 98),
        Bar = Color3.fromRGB(32, 30, 35), Selected = Color3.fromRGB(95, 95, 102),
        Ink = Color3.fromRGB(204, 250, 253), NavInk = Color3.fromRGB(170, 227, 234),
        Title = Color3.fromRGB(182, 75, 194), Green = Color3.fromRGB(76, 246, 74),
        Black = Color3.fromRGB(6, 5, 8), Paper = Color3.fromRGB(218, 216, 216),
        Code = Font.fromEnum(Enum.Font.Code), Round = Font.fromEnum(Enum.Font.Cartoon),
        Plain = Font.fromEnum(Enum.Font.SourceSans), FieldTextSize = 17,
    }

    -- Courier Prime Bold (SIL OFL 1.1). Use a bundled typewriter face on clients without custom fonts.
    Menu.FunctionFace = Font.fromEnum(Enum.Font.SpecialElite)
    function Menu.PrepareFunctionFont()
        if type(isfile) == "function" and type(readfile) == "function"
            and type(writefile) == "function" and type(getcustomasset) == "function" then
            Menu.FunctionFace = assert(CustomFont:New("CourierPrimeBold", 700, "normal", {
                Url = "https://raw.githubusercontent.com/google/fonts/main/ofl/courierprime/CourierPrime-Bold.ttf"
            }), "font.courier_prime_unavailable")
        end
        local Probe = Instance.new("GetTextBoundsParams")
        Probe.Font, Probe.Text, Probe.Size, Probe.Width = Menu.FunctionFace, "One Hit Kill", 24, 1000
        local Ok, Bounds = pcall(TextService.GetTextBoundsAsync, TextService, Probe)
        Probe:Destroy()
        assert(Ok and Bounds.X > 0 and Bounds.Y > 0, "font.unavailable")
        Menu.FunctionAdvance = Bounds.X / (24 * 12)
    end

    Menu.Outer, Menu.Gear, Menu.Cloud, Menu.Search = Menu.Edge, Menu.Paper, Menu.NavInk, Menu.NavInk
    Menu.Defaults = {}
    for _, Key in { "Edge", "Outline", "Selected", "Green", "Outer", "Gear", "Cloud", "Search" } do
        Menu.Defaults[Key] = Menu[Key]
    end
    Menu.Bindings = {}
    function Menu.Watch(Key, Object, Property)
        local Group = Menu.Bindings[Key]
        if not Group then
            Group = {}
            Menu.Bindings[Key] = Group
        end
        Group[Object] = Property
        Object[Property] = Menu[Key]
    end
    function Menu.ApplyColor(Key, Color)
        if not Menu.Defaults[Key] or typeof(Color) ~= "Color3" then return end
        Menu[Key] = Color
        for Object, Property in Menu.Bindings[Key] or {} do
            if Object.Parent then Object[Property] = Color else Menu.Bindings[Key][Object] = nil end
        end
    end

    local HudTheme = {
        Background = Color3.fromRGB(15, 17, 20),
        Section = Color3.fromRGB(18, 20, 23),
        Element = Color3.fromRGB(23, 26, 29),
        Light = Color3.fromRGB(27, 29, 32),
        Hover = Color3.fromRGB(34, 37, 41),
        Line = Color3.fromRGB(29, 32, 36),
        Text = Color3.fromRGB(233, 234, 236),
        DimText = Color3.fromRGB(139, 143, 150),
        DimIcon = Color3.fromRGB(153, 158, 166),
        Accent = Color3.fromRGB(210, 48, 53)
    }

    -- Neutral dark surfaces; rose is reserved for active controls and accents.
    Library.Theme = {
        Background = Color3.fromRGB(15, 17, 20),
        Section = Color3.fromRGB(18, 20, 23),
        Element = Color3.fromRGB(23, 26, 29),
        Light = Color3.fromRGB(27, 29, 32),
        Hover = Color3.fromRGB(34, 37, 41),
        Line = Color3.fromRGB(61, 66, 76),
        Text = Color3.fromRGB(244, 246, 249),
        DimText = Color3.fromRGB(184, 190, 201),
        DimIcon = Color3.fromRGB(200, 208, 220),
        Accent = Color3.fromRGB(255, 113, 151)
    }

    Library.AccentPresets = {
        Library.Theme.Accent,
        Color3.fromRGB(120, 132, 255),
        Color3.fromRGB(96, 170, 255),
        Color3.fromRGB(72, 214, 168),
        Color3.fromRGB(245, 130, 120)
    }

    local function MakePreset(Name, Colors)
        local Preset = {
            Name = Name,
            Swatch = Colors.Accent
        }

        for Key, Value in Colors do
            Preset[Key] = Value
        end

        return Preset
    end

    Library.ThemePresets = {
        MakePreset("Default", Library.Theme),
        MakePreset("Azure", {
            Background = Color3.fromRGB(16, 20, 30),
            Section = Color3.fromRGB(20, 25, 37),
            Element = Color3.fromRGB(25, 31, 46),
            Light = Color3.fromRGB(33, 41, 60),
            Hover = Color3.fromRGB(39, 48, 70),
            Line = Color3.fromRGB(25, 31, 46),
            Text = Color3.fromRGB(233, 239, 250),
            DimText = Color3.fromRGB(110, 120, 142),
            DimIcon = Color3.fromRGB(110, 120, 142),
            Accent = Color3.fromRGB(96, 150, 255)
        }),
        MakePreset("Emerald", {
            Background = Color3.fromRGB(14, 24, 20),
            Section = Color3.fromRGB(18, 30, 25),
            Element = Color3.fromRGB(23, 37, 31),
            Light = Color3.fromRGB(30, 48, 40),
            Hover = Color3.fromRGB(36, 56, 47),
            Line = Color3.fromRGB(23, 37, 31),
            Text = Color3.fromRGB(232, 244, 238),
            DimText = Color3.fromRGB(106, 128, 118),
            DimIcon = Color3.fromRGB(106, 128, 118),
            Accent = Color3.fromRGB(76, 214, 148)
        }),
        MakePreset("Ocean", {
            Background = Color3.fromRGB(14, 23, 28),
            Section = Color3.fromRGB(18, 28, 34),
            Element = Color3.fromRGB(23, 35, 42),
            Light = Color3.fromRGB(30, 45, 54),
            Hover = Color3.fromRGB(36, 53, 63),
            Line = Color3.fromRGB(23, 35, 42),
            Text = Color3.fromRGB(230, 240, 244),
            DimText = Color3.fromRGB(104, 122, 132),
            DimIcon = Color3.fromRGB(104, 122, 132),
            Accent = Color3.fromRGB(72, 200, 214)
        }),
        MakePreset("Rose", {
            Background = Color3.fromRGB(26, 17, 21),
            Section = Color3.fromRGB(32, 21, 26),
            Element = Color3.fromRGB(39, 26, 32),
            Light = Color3.fromRGB(50, 33, 41),
            Hover = Color3.fromRGB(58, 39, 48),
            Line = Color3.fromRGB(39, 26, 32),
            Text = Color3.fromRGB(245, 234, 238),
            DimText = Color3.fromRGB(132, 110, 118),
            DimIcon = Color3.fromRGB(132, 110, 118),
            Accent = Color3.fromRGB(240, 118, 150)
        })
    }

    local EmberTheme = {
        Background = Color3.fromHex("101011"),
        Section = Color3.fromHex("131314"),
        Element = Color3.fromHex("1C1C1E"),
        Light = Color3.fromHex("202022"),
        Hover = Color3.fromHex("2A2A2D"),
        Line = Color3.fromHex("363638"),
        Text = Color3.fromHex("F2F1EE"),
        DimText = Color3.fromHex("B9B7B3"),
        DimIcon = Color3.fromHex("92908D"),
        Accent = Color3.fromHex("D65206"),
    }
    table.insert(Library.ThemePresets, MakePreset("Ember", EmberTheme))
    table.insert(Library.AccentPresets, EmberTheme.Accent)

    Library.ThemeKeys = {
        "Background",
        "Section",
        "Element",
        "Light",
        "Line",
        "Text",
        "DimText",
        "DimIcon",
        "Hover"
    }

    local function DeriveTheme()
        local T = Library.Theme

        T.AccentText = T.Accent:Lerp(T.Text, 0.38)
        T.KnobOff = T.Hover:Lerp(T.DimIcon, 0.45)
        T.AccentDark = T.Accent:Lerp(Color3.new(0, 0, 0), 0.44)
        T.AccentDeep = T.Accent:Lerp(Color3.new(0, 0, 0), 0.24)
        T.Ripple = T.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
        T.AccentSoft = T.Accent:Lerp(T.Background, 0.78)
        T.Border = T.Line:Lerp(T.DimIcon, 0.18)
        T.Navigation = T.Section:Lerp(T.Light, 0.65)
    end

    DeriveTheme()

    Library.AutoSaveVisualFlags = { }
    Library.Flags = { }
    Library.Values = { }
    Library.SetFlags = { }
    Library.TextboxSetters = { }
    Library.Connections = { }
    Library.Threads = { }
    Library.RenderBindings = { }
    Library.LifecycleVersion = 1
    Library.MediaVersion = 8
    Library.CleanupTasks = { }
    Library.UICleanupTasks = { }
    Library.UIConnections, Library.UIThreads, Library.UIRenderBindings = {}, {}, {}
    -- Internal library callbacks keep the recovery UI alive; application callbacks stop.
    local LibrarySource = debug.info(1, "s")
    local function IsUICallback(Callback)
        local Ok, Source = pcall(debug.info, Callback, "s")
        return Ok and Source == LibrarySource
    end
    Library.ActiveTweens = { }
    Library.ExternalInstances = { }
    Library.ThemingStuff = { }
    Library.ThemeMap = { }
    Library.AccentGradients = { }
    Library.AccentShadows = { }
    Library.OpenFrames = { }
    Library.Windows = { }
    Library.ActionPanels = { }
    Library.KeybindSources = { }
    Library.KeybindPanels = { }
    Library.Notifs = { }
    Library.TouchButtons = { }
    Library.TouchShields = { }
    Library.Searchables = { }
    Library.MenuKeybind = Enum.KeyCode.LeftAlt
    Library.Binding = false
    Library.DefaultInterfaceScale = 0.9
    Library.UserScale = Library.DefaultInterfaceScale
    Library.Silent = false
    Library.IsRestoring = false
    Library.ThemeDirty = false
    Library.PreloadDirty = false
    Library.PreloadClock = 0
    Library.Preloaded = setmetatable({ }, { __mode = "k" })
    Library.Animation = {
        Time = 0.25,
        Style = Enum.EasingStyle.Quart,
        Direction = Enum.EasingDirection.Out
    }

    Library.VirtualInput = {
        Objects = setmetatable({}, { __mode = "k" }),
        Targets = setmetatable({}, { __mode = "k" }),
        Signals = setmetatable({}, { __mode = "k" }),
        Blocked = setmetatable({}, { __mode = "k" }),
        Pressed = {}, Hovered = setmetatable({}, { __mode = "k" })
    }

    -- Index only controls that can own a press. Entire closed popups and
    -- hidden pages can then be skipped with one visibility check per root.
    function Library.VirtualInput:Register(Object, Entry)
        local Group = self.Targets[Entry.Scope]
        if not Group then
            Group = setmetatable({}, { __mode = "k" })
            self.Targets[Entry.Scope] = Group
        end
        Group[Object] = Entry
    end

    Library.PixelTexts = setmetatable({}, { __mode = "k" })
    Library.Create = function(Self, Class, Properties)
        assert(not Library.Unloaded, "library.unloaded")
        local Inst = Instance.new(Class)
        local Data = {
            Class = Class,
            Instance = Inst
        }

        local TargetParent = nil

        if Properties then
            for Property, Value in Properties do
                if Property == "Parent" then
                    TargetParent = Value
                    continue
                end

                if Property == "Name" then
                    Inst.Name = GenerateSafeName()
                    continue
                end

                Inst[Property] = Value
            end
        end

        if not Properties or Properties.Name == nil then
            Inst.Name = GenerateSafeName()
        end

        if Class == "ImageLabel" or Class == "ImageButton" then
            Library.PreloadDirty = true
        end

        if Library.SeedBaseline then
            Library:SeedBaseline(Inst)
        end

        if Class == "ScreenGui" then
            ProtectGui(Inst)
        end

        if Class == "UIStroke" and TargetParent and TargetParent:GetAttribute("NemesisNoOutline") then
            Inst.Enabled = false
        end
        if TargetParent ~= nil then
            Inst.Parent = TargetParent
        end

        if Inst:IsA("GuiObject") then
            local Input = Library.VirtualInput
            local ParentEntry = TargetParent and Input.Objects[TargetParent]
            local Entry = { Events = {}, Scope = ParentEntry and ParentEntry.Scope or Inst }
            Input.Objects[Inst] = Entry
            if Inst:IsA("GuiButton") or Inst:IsA("TextBox") or Inst:IsA("ScrollingFrame") then
                Input:Register(Inst, Entry)
            end
            local Names = { "InputBegan", "InputEnded", "MouseEnter", "MouseLeave" }
            if Inst:IsA("GuiButton") then
                for _, Name in { "Activated", "MouseButton1Down", "MouseButton1Up", "MouseButton1Click" } do
                    table.insert(Names, Name)
                end
            end
            for _, Name in Names do
                Library.VirtualInput.Signals[Inst[Name]] = { Object = Inst, Name = Name, Entry = Entry }
            end
        end
        if Library.TrackPixelText and (Class == "TextLabel" or Class == "TextBox") then
            Library:TrackPixelText(Inst)
        end
        return setmetatable(Data, Library)
    end

    -- Startup waits for these same assets before showing the menu. Later images
    -- use background loading, and changed image sources can be loaded again.
    Library.PreloadAll = function(Self, WaitForAssets, AvatarsOnly)
        if WaitForAssets and not AvatarsOnly and not IconPack then LoadIconPack() end
        local Roots = { Library.Holder, Library.PopupHolder, Library.HUDHolder, Library.LauncherHolder, Library.UnusedHolder }
        local Assets, Seen, Images = {}, {}, {}
        for _, Root in Roots do
            if not Root or not Root.Instance then continue end
            for _, Child in Root.Instance:GetDescendants() do
                if not Child:IsA("ImageLabel") and not Child:IsA("ImageButton") then continue end
                -- The launcher handles its own texture and native hood as one unit.
                if Library.Launcher and Child == Library.Launcher.Hood.Instance then continue end
                local Image = Child.Image
                if WaitForAssets and not AvatarsOnly and IconRequests[Child]
                    and (not Image or Image == "" or Image == "rbxassetid://0") then
                    ApplyIcon(Child, IconRequests[Child])
                    Image = Child.Image
                    assert(Image and Image ~= "" and Image ~= "rbxassetid://0",
                        "ui.icon_missing: " .. tostring(IconRequests[Child]))
                end
                if type(Image) ~= "string" or Image == "" or Image == "rbxassetid://0" then continue end
                local IsAvatar = string.find(Image, "rbxthumb://type=AvatarHeadShot", 1, true) == 1
                if AvatarsOnly ~= nil and IsAvatar ~= AvatarsOnly then continue end
                if Library.Preloaded[Child] == Image then continue end
                Images[Child] = Image
                if not Seen[Image] then
                    Seen[Image] = true
                    -- Native ImageLabels let ContentProvider resolve the correct asset type.
                    table.insert(Assets, Child)
                end
            end
        end
        if #Assets == 0 then return 0 end
        local function Load()
            local Failed, Received = {}, 0
            ContentProvider:PreloadAsync(Assets, function(Asset, Status)
                Received += 1
                if Status ~= Enum.AssetFetchStatus.Success then table.insert(Failed, tostring(Asset)) end
            end)
            assert(not Library.Unloaded, "library.unloaded")
            assert(#Failed == 0, "ui.assets_failed: " .. table.concat(Failed, ", "))
            if Received < #Assets then
                -- Some clients consolidate duplicate or cached asset identifiers.
                for Id in Seen do
                    assert(ContentProvider:GetAssetFetchStatus(Id) == Enum.AssetFetchStatus.Success,
                        "ui.asset_pending: " .. tostring(Id))
                end
            end
            for Child, Image in Images do
                if Child.Parent and Child.Image == Image then
                    Library.Preloaded[Child] = Image
                elseif WaitForAssets and Child.Parent then
                    error("ui.asset_changed", 0)
                end
            end
            return #Assets
        end
        if WaitForAssets then return Load() end
        Library:Thread(function()
            local Ok = pcall(Load)
            if not Ok and not Library.Unloaded then warn("[Nemesis] background image preload failed") end
        end)
        return #Assets
    end

    local function OwnedCallback(Callback)
        local UI = IsUICallback(Callback)
        return function(...)
            if Library.Unloaded or (Library.Stopping and not UI) then return end
            local Thread = coroutine.running()
            local AlreadyOwned = Library.Threads[Thread]
            Library.Threads[Thread] = true
            -- Engine signals ignore return values; avoid an allocation on every event/frame.
            local Ok, Failure = pcall(Callback, ...)
            if not AlreadyOwned then Library.Threads[Thread] = nil end
            if not Ok and not Library.Unloaded then
                if Library.Stopping then
                    Library.LastCallbackError = tostring(Failure)
                    if Library.NativeActions then pcall(Library.NativeActions.Fail, Library.NativeActions, "unload.ui: " .. tostring(Failure), 30) end
                else error(Failure, 0) end
            end
        end
    end

    Library.Connect = function(Self, Signal, Callback)
        if Library.Unloaded then return nil end
        local UI = IsUICallback(Callback)
        if Library.Stopping and not UI then return nil end
        Callback = OwnedCallback(Callback)
        local VirtualSignal
        if type(Signal) == "string" and Self.Instance then
            -- RBXScriptSignal userdata need not retain identity across property
            -- reads/GC. Bind by the stable GUI instance and event name instead.
            local Entry = Library.VirtualInput.Objects[Self.Instance]
            local Supported = Signal == "InputBegan" or Signal == "InputEnded" or Signal == "MouseEnter"
                or Signal == "MouseLeave" or Signal == "Activated" or Signal == "MouseButton1Down"
                or Signal == "MouseButton1Up" or Signal == "MouseButton1Click"
            if Entry and Supported then VirtualSignal = { Object = Self.Instance, Name = Signal, Entry = Entry } end
        else
            VirtualSignal = Library.VirtualInput.Signals[Signal]
        end
        local VirtualCallback = Callback
        if VirtualSignal then
            Callback = function(...)
                if Library.VirtualInput:IsBlocked(VirtualSignal.Object) then return end
                local Cursor = Library.CursorSupport
                if Cursor and Cursor.Virtual and Cursor.Active then
                    local Input = ...
                    local PointerEvent = VirtualSignal.Name ~= "InputBegan" and VirtualSignal.Name ~= "InputEnded"
                    -- Hybrid devices can send a real touch activation while the mouse cursor is active.
                    local TouchActivation = VirtualSignal.Name == "Activated" and Input
                        and Input.UserInputType == Enum.UserInputType.Touch
                    if (PointerEvent and not TouchActivation) or (Input and (Input.UserInputType == Enum.UserInputType.MouseButton1
                        or Input.UserInputType == Enum.UserInputType.MouseButton2
                        or Input.UserInputType == Enum.UserInputType.MouseButton3
                        or Input.UserInputType == Enum.UserInputType.MouseMovement)) then return end
                end
                return VirtualCallback(...)
            end
        end
        local Connection

        if type(Signal) == "string" and Self.Instance then
            local IsClick = Signal == "MouseButton1Down" or Signal == "MouseButton1Click"

            if IsMobile and IsClick and Self.Instance:IsA("GuiButton") then
                local LastFire = 0

                local function Fire(Input)
                    local Now = os.clock()
                    if Now - LastFire < 0.25 then return end
                    LastFire = Now
                    Callback(Input)
                end

                table.insert(Library.TouchButtons, {
                    Instance = Self.Instance,
                    Fire = Fire
                })

                Connection = Self.Instance.Activated:Connect(function(Input)
                    Fire(Input)
                end)
            else
                Connection = Self.Instance[Signal]:Connect(Callback)
            end
        else
            Connection = Signal:Connect(Callback)
        end

        if VirtualSignal then
            if VirtualSignal.Name == "InputBegan" then
                Library.VirtualInput:Register(VirtualSignal.Object, VirtualSignal.Entry)
            end
            local Events = VirtualSignal.Entry.Events
            Events[VirtualSignal.Name] = Events[VirtualSignal.Name] or {}
            table.insert(Events[VirtualSignal.Name], { Callback = VirtualCallback, Connection = Connection })
        end
        table.insert(Library.Connections, Connection)
        Library.UIConnections[Connection] = UI
        return Connection
    end

    local function ScheduleOwned(Mode, Seconds, Function, ...)
        if Library.Unloaded or (Library.Stopping and not IsUICallback(Function)) then return nil end
        assert(type(Function) == "function", "Expected a task callback")
        local Thread
        Thread = coroutine.create(function(...)
            if not Library.Unloaded and (not Library.Stopping or IsUICallback(Function)) then
                local Ok, Failure = pcall(Function, ...)
                if not Ok and not Library.Unloaded then
                    Library.LastThreadError = tostring(Failure)
                    if not Library.Stopping then warn("[Nemesis] task: " .. tostring(Failure)) end
                end
            end
            Library.Threads[Thread], Library.UIThreads[Thread] = nil, nil
        end)
        Library.Threads[Thread] = true
        Library.UIThreads[Thread] = IsUICallback(Function)
        if Mode == "delay" then task.delay(Seconds, Thread, ...)
        elseif Mode == "defer" then task.defer(Thread, ...)
        else task.spawn(Thread, ...) end
        return Thread
    end

    Library.Thread = function(Self, Function, ...) return ScheduleOwned("spawn", 0, Function, ...) end
    Library.Defer = function(Self, Function, ...) return ScheduleOwned("defer", 0, Function, ...) end
    Library.Delay = function(Self, Seconds, Function, ...) return ScheduleOwned("delay", Seconds, Function, ...) end

    Library.RunOwned = function(Self, Function, ...)
        if Library.Unloaded or (Library.Stopping and not IsUICallback(Function)) then return nil end
        local Thread = coroutine.running()
        local AlreadyOwned = Library.Threads[Thread]
        Library.Threads[Thread] = true
        local Results = table.pack(pcall(Function, ...))
        if not AlreadyOwned then Library.Threads[Thread] = nil end
        if not Results[1] then error(Results[2], 0) end
        return table.unpack(Results, 2, Results.n)
    end

    Library.SafeCall = function(Self, Function, ...)
        if Library.Unloaded then return false, "library.unloaded" end
        if type(Function) ~= "function" then return end
        if Library.Stopping and not IsUICallback(Function) then return false, "library.stopping" end

        local Success, Result = pcall(Function, ...)
        if not Success then
            Library.LastCallbackError = Result
            local Session = Library.BootSession
            if Session and Session.UIBootRunning then
                Session.CallbackError = Session.CallbackError or tostring(Result)
            end
        end

        return Success, Result
    end

    Library.Round = function(Self, Number, Float)
        Float = Float or 1

        local Result = math.floor(Number / Float + 0.5) * Float
        local Places = math.max(0, math.ceil(-math.log(Float, 10)))

        return tonumber(string.format("%." .. Places .. "f", Result))
    end

    Library.Tween = function(Self, Properties, Info, RawItem)
        if Library.Unloaded then return nil end
        local Object = RawItem or Self.Instance

        Info = Info or TweenInfo.new(
            Library.Animation.Time,
            Library.Animation.Style,
            Library.Animation.Direction
        )

        local NewTween = TweenService:Create(Object, Info, Properties)
        if not Library.Unloaded then
            Library.ActiveTweens[NewTween] = true
            NewTween.Completed:Once(function()
                Library.ActiveTweens[NewTween] = nil
            end)
            NewTween:Play()
        else NewTween:Cancel() end

        return NewTween
    end

    Library.GetTweenProperty = function(Self, RawItem)
        local Object = RawItem or Self.Instance

        if Object:IsA("TextLabel") or Object:IsA("TextButton") or Object:IsA("TextBox") then
            return { "TextTransparency", "BackgroundTransparency" }
        elseif Object:IsA("ImageLabel") or Object:IsA("ImageButton") then
            return { "BackgroundTransparency", "ImageTransparency" }
        elseif Object:IsA("ScrollingFrame") then
            return { "BackgroundTransparency", "ScrollBarImageTransparency" }
        elseif Object:IsA("Frame") then
            return { "BackgroundTransparency" }
        elseif Object:IsA("UIStroke") then
            return { "Transparency" }
        elseif Object.ClassName == "UIShadow" then
            return { "Transparency" }
        end
    end

    Library.RestingValues = setmetatable({ }, { __mode = "k" })
    Library.Baselines = setmetatable({ }, { __mode = "k" })
    Library.FadeTokens = setmetatable({ }, { __mode = "k" })
    Library.FadeOwners = setmetatable({ }, { __mode = "k" })
    Library.ActiveMenuDrags = setmetatable({ }, { __mode = "k" })

    -- Moving the root preserves local geometry. Re-snap decorations once on release.
    Library.PendingDragGeometry = { }
    function Library:ConnectGeometryPosition(Object, Refresh)
        return self:Connect(Object:GetPropertyChangedSignal("AbsolutePosition"), function()
            if next(Library.ActiveMenuDrags) ~= nil then
                Library.PendingDragGeometry[Refresh] = Object
                return
            end
            Refresh()
        end)
    end

    function Library:FlushDragGeometry()
        if next(self.ActiveMenuDrags) ~= nil then return end
        local Pending = self.PendingDragGeometry
        self.PendingDragGeometry = { }
        for Refresh, Object in Pending do
            if Object.Parent then self:SafeCall(Refresh) end
        end
    end

    local function BumpFadeToken(Root)
        local Next = (Library.FadeTokens[Root] or 0) + 1
        Library.FadeTokens[Root] = Next
        return Next
    end

    local function CollectFadeable(Root)
        local Children = Root:GetDescendants()
        table.insert(Children, Root)
        return Children
    end

    local function ForEachFadeable(Children, Handler)
        for _, Child in Children do
            local Properties = Library:GetTweenProperty(Child)
            if not Properties then continue end

            for _, Property in Properties do
                Handler(Child, Property)
            end
        end
    end

    local function RestoreResting(Children, Owner)
        ForEachFadeable(Children, function(Child, Property)
            if Owner and Library.FadeOwners[Child] ~= Owner then return end
            local Resting = Library:ReleaseResting(Child, Property)

            if Resting ~= nil then
                Child[Property] = Resting
            end
        end)
    end

    Library.SetBaseline = function(Self, Object, Property, Value)
        local Store = Library.Baselines[Object]

        if not Store then
            Store = { }
            Library.Baselines[Object] = Store
        end

        Store[Property] = Value
    end

    Library.SeedBaseline = function(Self, Object)
        local Properties = Library:GetTweenProperty(Object)
        if not Properties then return end

        for _, Property in Properties do
            local Store = Library.Baselines[Object]

            if not Store or Store[Property] == nil then
                Library:SetBaseline(Object, Property, Object[Property])
            end
        end
    end

    Library.CaptureResting = function(Self, Object, Property)
        local Store = Library.RestingValues[Object]

        if not Store then
            Store = { }
            Library.RestingValues[Object] = Store
        end

        if Store[Property] == nil then
            local Base = Library.Baselines[Object]
            local Known = Base and Base[Property]

            Store[Property] = Known ~= nil and Known or Object[Property]

            if Known == nil then
                Library:SetBaseline(Object, Property, Store[Property])
            end
        end

        return Store[Property]
    end

    Library.ReleaseResting = function(Self, Object, Property)
        local Store = Library.RestingValues[Object]
        if not Store then return nil end

        local Value = Store[Property]
        Store[Property] = nil

        return Value
    end

    Library.StampResting = function(Self, Object, Property, Value)
        local Store = Library.RestingValues[Object]

        if not Store then
            Store = { }
            Library.RestingValues[Object] = Store
        end

        Store[Property] = Value
        Library:SetBaseline(Object, Property, Value)
    end

    Library.HardRestore = function(Self)
        local Root = Self.Instance
        BumpFadeToken(Root)

        ForEachFadeable(CollectFadeable(Root), function(Child, Property)
            local Base = Library.Baselines[Child]
            if not Base then return end

            Library:ReleaseResting(Child, Property)

            if Base[Property] ~= nil then
                pcall(function()
                    Child[Property] = Base[Property]
                end)
            end
        end)
    end

    Library.Fade = function(Self, Property, Visibility, RawItem, Info)
        local Object = RawItem or Self.Instance
        local Resting = Library:CaptureResting(Object, Property)
        local Target = Visibility and Resting or 1

        if Visibility then
            Object[Property] = 1
        end

        local Ok = pcall(function()
            Library:Tween({ [Property] = Target }, Info, Object)
        end)

        if not Ok then
            pcall(function()
                Object[Property] = Target
            end)
        end
    end

    Library.FadeDescendants = function(Self, Visibility, Callback, Info)
        local Root = Self.Instance
        local Token = BumpFadeToken(Root)

        if Visibility then
            Root.Visible = true
        end

        local Children = CollectFadeable(Root)
        local Owner = { }
        for _, Child in Children do Library.FadeOwners[Child] = Owner end

        ForEachFadeable(Children, function(Child, Property)
            -- A transparent hit surface, spacer or label background stays transparent.
            local Base = Library.Baselines[Child]
            if Base and Base[Property] == 1 and Child[Property] == 1 then return end
            Library:Fade(Property, Visibility, Child, Info)
        end)

        Library:Delay((Info and Info.Time or Library.Animation.Time) + 0.03, function()
            if Library.FadeTokens[Root] == Token then
                Root.Visible = Visibility
                RestoreResting(Children, Owner)
            end

            if Callback then Callback() end
        end)
    end

    Library.CancelFade = function(Self)
        BumpFadeToken(Self.Instance)
        -- A parent fade must not finish a newer row animation early.
        for _, Child in CollectFadeable(Self.Instance) do
            Library.FadeOwners[Child] = nil
        end
    end

    Library.ResetFade = function(Self)
        local Root = Self.Instance
        BumpFadeToken(Root)
        RestoreResting(CollectFadeable(Root))
    end

    -- These independent HUDs retain their original palette.
    local function ScopedThemeProperties(Object, Properties)
        local Root = Object
        while Root do
            if Root:GetAttribute("NemesisPreservePalette") then
                local Scoped = {}
                for Property, Value in Properties do
                    if type(Value) == "string" and HudTheme[Value] then
                        local Color = HudTheme[Value]
                        Scoped[Property] = function() return Color end
                    else
                        Scoped[Property] = Value
                    end
                end
                return Scoped
            end
            Root = Root.Parent
        end
        return Properties
    end

    Library.AddToTheme = function(Self, Properties)
        local Object = Self.Instance

        Properties = ScopedThemeProperties(Object, Properties)
        local ThemeData = {
            Item = Object,
            Properties = Properties
        }

        for Property, Value in Properties do
            if type(Value) == "string" then
                Object[Property] = Library.Theme[Value]
            else
                Object[Property] = Value()
            end
        end

        table.insert(Library.ThemingStuff, ThemeData)
        Library.ThemeMap[Object] = ThemeData

        return Self
    end

    Library.ChangeItemTheme = function(Self, Properties)
        local Object = Self.Instance
        if not Library.ThemeMap[Object] then return end
        Library.ThemeMap[Object].Properties = ScopedThemeProperties(Object, Properties)
    end

    local function AccentSequence()
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0, Library.Theme.Accent),
            ColorSequenceKeypoint.new(1, Library.Theme.AccentDark)
        })
    end

    Library.RegisterGradient = function(Self, Gradient)
        Gradient.Color = AccentSequence()
        table.insert(Library.AccentGradients, Gradient)
    end

    Library.ApplyThemeInstant = function(Self)
        for _, Item in Library.ThemingStuff do
            if not Item.Item or not Item.Item.Parent then continue end

            for Property, Value in Item.Properties do
                if type(Value) == "string" then
                    Item.Item[Property] = Library.Theme[Value]
                elseif type(Value) == "function" then
                    Item.Item[Property] = Value()
                end
            end
        end

        for _, Gradient in Library.AccentGradients do
            if Gradient and Gradient.Parent then
                Gradient.Color = AccentSequence()
            end
        end

        for _, Shadow in Library.AccentShadows do
            if Shadow and Shadow.Parent then
                pcall(function()
                    Shadow.Color = Library.Theme.Accent
                end)
            end
        end
    end

    Library.SetAccent = function(Self, Color)
        Library.Theme.Accent = Color
        DeriveTheme()
        Library.ThemeDirty = true
    end

    Library.SetThemeColor = function(Self, Key, Color)
        Library.Theme[Key] = Color
        DeriveTheme()
        Library.ThemeDirty = true
    end

    Library.SetTheme = function(Self, Preset)
        if type(Preset) == "string" then
            for _, Entry in Library.ThemePresets do
                if Entry.Name == Preset then
                    Preset = Entry
                    break
                end
            end
        end

        if type(Preset) ~= "table" then return end

        for Key, Value in Preset do
            if Key ~= "Name" and Key ~= "Swatch" and typeof(Value) == "Color3" then
                Library.Theme[Key] = Value
            end
        end

        DeriveTheme()
        Library.ThemeDirty = true
    end

    function Library:GetPointerLocation()
        local Cursor = self.CursorSupport
        if Cursor and Cursor.Active and Cursor.Virtual and Cursor.LatestPointer then
            return Cursor.LatestPointer
        end
        return UserInputService:GetMouseLocation()
    end

    -- GetMouseLocation/custom cursor use full-screen pixels. AbsolutePosition
    -- and native InputObject.Position use CoreUISafeInsets pixels, even for an
    -- IgnoreGuiInset ScreenGui. UIScale is already baked into absolute bounds.
    function Library:GetGuiPointerLocation()
        local Cursor = self.CursorSupport
        local Pointer = Cursor and Cursor.Pointer
        if Cursor and Cursor.Active and Cursor.Virtual and Pointer and Pointer.Parent and Pointer.Visible then
            -- Use the rendered zero-size hotspot itself. Its AbsolutePosition is
            -- in exactly the same space as every target's AbsolutePosition and
            -- already includes layout, safe insets and any ancestor scaling.
            return Pointer.AbsolutePosition
        end
        local Inset = GuiService:GetGuiInset()
        return self:GetPointerLocation() - Inset
    end

    function Library:GetPointerPosition(Input)
        local Cursor = self.CursorSupport
        local Kind = Input.UserInputType
        if Cursor and Cursor.Active and Cursor.Virtual and (Kind == Enum.UserInputType.MouseMovement
            or Kind == Enum.UserInputType.MouseButton1 or Kind == Enum.UserInputType.MouseButton2
            or Kind == Enum.UserInputType.MouseButton3) then
            local Point = self:GetGuiPointerLocation()

            return Vector3.new(Point.X, Point.Y, 0)
        end
        return Input.Position
    end

    function Library.VirtualInput:Bounds(Object, Point)
        local Pos, Size = Object.AbsolutePosition, Object.AbsoluteSize
        return Point.X >= Pos.X and Point.Y >= Pos.Y
            and Point.X < Pos.X + Size.X and Point.Y < Pos.Y + Size.Y
    end

    -- Closing surfaces may remain visible for the fade, but stop owning input immediately.
    function Library.VirtualInput:IsBlocked(Object)
        while Object do
            if self.Blocked[Object] then return true end
            Object = Object.Parent
        end
        return false
    end

    function Library.VirtualInput:ReleaseUnder(Root)
        self.HoverX = nil
        for Kind, Target in self.Pressed do
            if Target == Root or Target:IsDescendantOf(Root) then
                self.Pressed[Kind] = nil
                if Kind == Enum.UserInputType.MouseButton1 then self.TabPress = nil end
            end
        end
        for Target in self.Hovered do
            if Target == Root or Target:IsDescendantOf(Root) then
                self.Hovered[Target] = nil
                self:Fire(Target, "MouseLeave")
            end
        end
    end

    function Library.VirtualInput:Block(Root, Disabled)
        self.HoverX = nil
        if not Disabled then self.Blocked[Root] = nil return end
        if self.Blocked[Root] then return end
        self:ReleaseUnder(Root)
        self.Blocked[Root] = true
    end

    function Library.VirtualInput:Layer(Object, Point)
        if not Object.Parent or not self:Bounds(Object, Point) then return nil end
        local Current, Depth, Root = Object, 0, nil
        while Current do
            if Current:IsA("GuiObject") then
                if self.Blocked[Current] or not Current.Visible then return nil end
                if Current.ClipsDescendants and not self:Bounds(Current, Point) then return nil end
                Depth += 1
            elseif Current:IsA("ScreenGui") then
                if not Current.Enabled then return nil end
                Root = Current
            end
            Current = Current.Parent
        end
        if not Root then return nil end
        -- UnusedHolder has no live screen GUI and cannot receive virtual input.
        return Root.DisplayOrder, Object.ZIndex, Depth
    end

    function Library.VirtualInput:Hit(Point)
        local Best, Order, Z, Depth
        local Unused = Library.UnusedHolder.Instance
        local Shield = Library.InputShield and Library.InputShield.Instance
        for Root, Group in self.Targets do
            if not (self.Searching and self.Objects[Root].Page) and
                (not Root.Visible or Root.Parent == Unused or self.Blocked[Root]) then continue end
            for Object, Entry in Group do
                if Entry.Ignore or Object == Shield then continue end
                local A, B, C = self:Layer(Object, Point)
                local Prefer = A and (not Best or A > Order)
                if A and Best and A == Order then
                    -- A scrolling ancestor owns scrolling, not clicks on its
                    -- interactive descendants. Never let it swallow an option.
                    if Best:IsA("ScrollingFrame") and Object:IsDescendantOf(Best) then
                        Prefer = true
                    elseif Object:IsA("ScrollingFrame") and Best:IsDescendantOf(Object) then
                        Prefer = false
                    else
                        Prefer = B > Z or (B == Z and C > Depth)
                    end
                end
                if Prefer then Best, Order, Z, Depth = Object, A, B, C end
            end
        end
        local Launcher = Library.Launcher
        if Launcher and Launcher:Contains(Point) then
            -- Transparent structural frames do not cover the icon. Actual controls,
            -- notifications and popups still win even when the launcher is centered.
            for _, Window in Library.Windows do
                local Items = Window.Items
                if Window.IsOpen and (self:Layer(Items.TopBar.Instance, Point) or self:Layer(Items.Footer.Instance, Point)) then
                    return Best ~= Launcher.Instance and Best or nil
                end
            end
            -- A checkbox's label has a full-row invisible button. Leave the exposed
            -- red mark reachable through it, with the square and the gear still in front.
            local Label = Best and self.Objects[Best] and self.Objects[Best].ToggleLabel
            local Center = Launcher.Instance.AbsolutePosition + Launcher.Instance.AbsoluteSize / 2
            local Delta = Point - Center
            if Label and Delta:Dot(Delta) <= 16 * 16 and self:Layer(Label, Point)
                and not Launcher:CoveredByBackground(Point) then
                return Launcher.Instance
            end
            if Best and Best:IsDescendantOf(Library.Holder.Instance) and
                (Best:IsA("ScrollingFrame") or (Best:IsA("Frame") and Best.BackgroundTransparency == 1))
                and not Launcher:CoveredByBackground(Point) then
                return Launcher.Instance
            end
        end
        return Best
    end

    function Library.VirtualInput:Fire(Object, Name, ...)
        local Entry = self.Objects[Object]
        local List = Entry and Entry.Events[Name]
        if not List or self:IsBlocked(Object) then return end
        local Count = #List
        for Index = 1, Count do
            local Handler = List[Index]
            if Handler.Connection.Connected then Handler.Callback(...) end
        end
    end

    function Library.VirtualInput:Hover()
        -- Controls sweeping under a stationary pointer are not real hover events.
        -- Clicks, taps, drags and keyboard input still resolve synchronously.
        for _, Window in Library.Windows do
            if Window.ZoomMotion then self.HoverX = nil return end
        end
        local Dragging = next(Library.ActiveMenuDrags) ~= nil
        if Dragging and next(self.Hovered) == nil then return end
        local Point = Library:GetGuiPointerLocation()
        local Now = os.clock()
        if not Dragging and self.HoverX == Point.X and self.HoverY == Point.Y and Now < self.HoverUntil then return end
        self.HoverX, self.HoverY, self.HoverUntil = Point.X, Point.Y, Now + 0.12
        local Target = not Dragging and self:Hit(Point) or nil
        local ScreenPoint = Point + GuiService:GetGuiInset()
        local Next = self.HoverPool or {}
        table.clear(Next)
        -- Only the hit target and its ancestors can receive hover events.
        local Current = Target
        while Current do
            local Entry = self.Objects[Current]
            if Entry and (Entry.Events.MouseEnter or Entry.Events.MouseLeave)
                and self:Layer(Current, Point) then
                Next[Current] = true
            end
            Current = Current.Parent
        end
        local Previous = self.Hovered
        self.Hovered, self.HoverPool = Next, Previous
        for Object in Previous do
            if not Next[Object] then self:Fire(Object, "MouseLeave", ScreenPoint.X, ScreenPoint.Y) end
        end
        for Object in Next do
            if not Previous[Object] then self:Fire(Object, "MouseEnter", ScreenPoint.X, ScreenPoint.Y) end
        end
    end

    function Library.VirtualInput:Begin(Input)
        local Kind = Input.UserInputType
        if Kind ~= Enum.UserInputType.MouseButton1 and Kind ~= Enum.UserInputType.MouseButton2
            and Kind ~= Enum.UserInputType.MouseButton3 then return end
        local Point = Library:GetGuiPointerLocation()
        local ScreenPoint = Point + GuiService:GetGuiInset()
        local Target = self:Hit(Point)
        self.Pressed[Kind] = Target
        if Kind == Enum.UserInputType.MouseButton1 then
            local Entry = Target and self.Objects[Target]
            self.TabPress = Entry and Entry.TabStrip and not Entry.TabStrip.ScrollingEnabled and Point or nil
        end
        if not Target then return end
        if Kind == Enum.UserInputType.MouseButton1 then
            local Focused = UserInputService:GetFocusedTextBox()
            if Focused and Focused ~= Target then Focused:ReleaseFocus(false) end
            if Target:IsA("TextBox") then Target:CaptureFocus() end
        end
        local Current = Target
        while Current do
            self:Fire(Current, "InputBegan", Input)
            Current = Current.Parent
        end
        if Kind == Enum.UserInputType.MouseButton1 then
            self:Fire(Target, "MouseButton1Down", ScreenPoint.X, ScreenPoint.Y)
        end
    end

    function Library.VirtualInput:Finish(Input)
        local Kind = Input.UserInputType
        local Target = self.Pressed[Kind]
        self.Pressed[Kind] = nil
        local Down
        if Kind == Enum.UserInputType.MouseButton1 then
            Down, self.TabPress = self.TabPress, nil
        end
        if not Target or not Target.Parent then return end
        local Point = Library:GetGuiPointerLocation()
        local ScreenPoint = Point + GuiService:GetGuiInset()
        local Current = Target
        while Current do
            self:Fire(Current, "InputEnded", Input)
            Current = Current.Parent
        end
        if Kind == Enum.UserInputType.MouseButton1 then
            self:Fire(Target, "MouseButton1Up", ScreenPoint.X, ScreenPoint.Y)
            local Released = self:Hit(Point)
            local Activate = Released == Target
            if not Activate and Down then
                -- A slight drift across a tab edge still belongs to the pressed cell.
                -- Re-check the original hit so a hidden cell or a new popup cannot receive a stale click.
                local Delta = Point - Down
                Activate = Delta:Dot(Delta) <= 36 and self:Hit(Down) == Target
            end
            if Activate then
                self:Fire(Target, "MouseButton1Click", ScreenPoint.X, ScreenPoint.Y)
                self:Fire(Target, "Activated", Input, 1)
            end
        end
    end

    function Library.VirtualInput:Scroll(Input)
        if Input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
        self.HoverX = nil
        local Target = self:Hit(Library:GetGuiPointerLocation())
        -- Columns don't scroll independently. Bubble the wheel to the page.
        while Target and not (Target:IsA("ScrollingFrame") and Target.ScrollingEnabled) do
            Target = Target.Parent
        end
        if not Target then return end
        local Canvas, Size = Target.AbsoluteCanvasSize, Target.AbsoluteSize
        local Delta = Input.Position.Z * 36
        if Target.ScrollingDirection == Enum.ScrollingDirection.X then
            Target.CanvasPosition = Vector2.new(math.clamp(Target.CanvasPosition.X - Delta, 0,
                math.max(0, Canvas.X - Size.X)), Target.CanvasPosition.Y)
        else
            Target.CanvasPosition = Vector2.new(Target.CanvasPosition.X, math.clamp(Target.CanvasPosition.Y - Delta,
                0, math.max(0, Canvas.Y - Size.Y)))
        end
    end

    Library.OnHover = function(Self, OnEnter, OnLeave)
        Library.Connect({ Instance = Self.Instance }, "MouseEnter", OnEnter)
        Library.Connect({ Instance = Self.Instance }, "MouseLeave", OnLeave)
    end

    Library.GetScreenScale = function(Self)
        if Library.UIScale and Library.UIScale.Instance then
            return Library.UIScale.Instance.Scale
        end

        return 1
    end

    function Library:RefreshPixelText(Object)
        local Data = self.PixelTexts[Object]
        if not Data then return end
        local Current, InMenu, Preserve = Object, false, false
        while Current do
            if Current:GetAttribute("NemesisPreservePalette") then Preserve = true end
            if (self.Holder and Current == self.Holder.Instance)
                or (self.HUDHolder and Current == self.HUDHolder.Instance)
                or (self.PopupHolder and Current == self.PopupHolder.Instance) then InMenu = true end
            Current = Current.Parent
        end
        local Scale = InMenu and not Preserve and self:GetScreenScale() or 1
        local Size = InMenu and not Preserve and math.max(1, math.floor(Data.Base * Scale + 0.5)) / Scale or Data.Base
        Data.Applied = Size
        if math.abs(Object.TextSize - Size) > 0.0001 then
            Data.Writing = true
            Object.TextSize = Size
            Data.Applied = Object.TextSize
            Data.Writing = false
        end
    end

    function Library:TrackPixelText(Object)
        if self.PixelTexts[Object] then return end
        local Ancestor = Object
        while Ancestor do
            if Ancestor:GetAttribute("NemesisPreservePalette") then return end
            Ancestor = Ancestor.Parent
        end
        self.PixelTexts[Object] = { Base = Object.TextSize, Applied = Object.TextSize }
        self:Connect(Object:GetPropertyChangedSignal("TextSize"), function()
            local Data = self.PixelTexts[Object]
            if not Data or Data.Writing or math.abs(Object.TextSize - Data.Applied) < 0.0001 then return end
            Data.Base = Object.TextSize
            self:RefreshPixelText(Object)
        end)
        self:Connect(Object.AncestryChanged, function(Moved)
            -- Both page hosts share the same screen scale and text palette.
            local Entry = Library.VirtualInput.Objects[Moved]
            if Entry and Entry.Page then return end
            self:RefreshPixelText(Object)
        end)
        self:RefreshPixelText(Object)
    end

    function Library:RefreshPixelTexts()
        for Object in self.PixelTexts do
            if Object.Parent then self:RefreshPixelText(Object) end
        end
    end

    local function IsOverObject(Object)
        local Position = Library:GetGuiPointerLocation()
        local Corner = Object.AbsolutePosition
        local Size = Object.AbsoluteSize

        return Position.X >= Corner.X
            and Position.X <= Corner.X + Size.X
            and Position.Y >= Corner.Y
            and Position.Y <= Corner.Y + Size.Y
    end

    Library.IsMouseOverFrame = function(Self)
        return IsOverObject(Self.Instance)
    end

    local function IsOverAnyPopup()
        for Panel in Library.TouchShields do
            if not Panel.Parent then continue end
            if not Panel.Visible then continue end
            if IsOverObject(Panel) then return true end
        end

        return false
    end

    Library.MakeDraggable = function(Self, Handle, Instant, Surfaces, CanDrag, OnDrop)
        local Gui = Self.Instance
        local ClampDrag = rawget(Self, "ClampDrag")
        Handle = Handle or Gui
        Handle.Active = true

        local Dragging = false
        local DragStart
        local StartPosition
        local ActiveInput
        local LastBeginInput
        local PerFrame = Instant == "Render"
        local WindowDrag = PerFrame and Handle == Gui
        local GoalX, GoalY, CurrentX, CurrentY
        local Moving, VelocityX, VelocityY = false, 0, 0
        local Moved = false
        local function StopDrag()
            if not Dragging then return end
            local Changed = Moved
            Library.VirtualInput.HoverX = nil
            Dragging, Moved = false, false
            Moving, VelocityX, VelocityY = false, 0, 0
            ActiveInput = nil
            Library.ActiveMenuDrags[Gui] = nil
            Library:FlushDragGeometry()
            if Changed and OnDrop and Gui.Parent then OnDrop(Gui.Position) end
        end
        local DragScale, MinX, MinY, MaxX, MaxY
        local LastX, LastY
        local function Contains(Object, Point)
            local Pos, Size = Object.AbsolutePosition, Object.AbsoluteSize
            return Point.X >= Pos.X and Point.Y >= Pos.Y
                and Point.X <= Pos.X + Size.X and Point.Y <= Pos.Y + Size.Y
        end

        local function IsVisibleAt(Object, Point)
            if not Contains(Object, Point) then return false end
            local Current = Object
            while Current do
                if Current:IsA("GuiObject") then
                    if not Current.Visible then return false end
                    if Current.ClipsDescendants and not Contains(Current, Point) then return false end
                end
                Current = Current.Parent
            end
            return true
        end

        -- Exact critically damped motion for a stationary target. Carry speed
        -- across pointer samples, clipping it only to prevent overshoot.
        local FollowRate = 42
        local function FollowAxis(Current, Goal, Velocity, Seconds, Decay)
            local Offset = Current - Goal
            local Limit = -FollowRate * Offset
            if Velocity * Offset >= 0 then
                Velocity = 0
            elseif math.abs(Velocity) > math.abs(Limit) then
                Velocity = Limit
            end
            local Step = (Velocity - Limit) * Seconds
            return Goal + (Offset + Step) * Decay, (Velocity - FollowRate * Step) * Decay
        end

        local function AdvanceWindow(Seconds)
            local Decay = math.exp(-FollowRate * Seconds)
            CurrentX, VelocityX = FollowAxis(CurrentX, GoalX, VelocityX, Seconds, Decay)
            CurrentY, VelocityY = FollowAxis(CurrentY, GoalY, VelocityY, Seconds, Decay)
            -- Retain subpixel targets and momentum during slow movement.
            -- After release, stop as soon as the displayed pixels match.
            if (math.abs(CurrentX - GoalX) < 0.02 and math.abs(CurrentY - GoalY) < 0.02)
                or (not ActiveInput and math.round(CurrentX) == math.round(GoalX)
                    and math.round(CurrentY) == math.round(GoalY)) then
                CurrentX, CurrentY = GoalX, GoalY
                Moving, VelocityX, VelocityY = false, 0, 0
            end
            local X, Y = math.round(CurrentX), math.round(CurrentY)
            local Pos = Gui.Position
            if X ~= Pos.X.Offset or Y ~= Pos.Y.Offset then
                Gui.Position = UDim2.fromOffset(X, Y)
            end
            if not Moving and not ActiveInput then StopDrag() end
        end

        local function Set(Position)
            if CanDrag and not CanDrag(ActiveInput) then StopDrag() return end
            if Position.X == LastX and Position.Y == LastY then return end
            LastX, LastY = Position.X, Position.Y
            local Scale = DragScale
            local DX, DY = Position.X - DragStart.X, Position.Y - DragStart.Y
            if not Moved and DX * DX + DY * DY < 4 then return end
            Moved = true
            local NewX = StartPosition.X + DX / Scale
            local NewY = StartPosition.Y + DY / Scale

            if WindowDrag then
                NewX = math.clamp(NewX, MinX, MaxX)
                NewY = math.clamp(NewY, MinY, MaxY)
                if NewX ~= GoalX or NewY ~= GoalY then
                    GoalX, GoalY, Moving = NewX, NewY, true
                end
                return
            end
            if not ClampDrag then
                NewX = math.clamp(NewX, MinX, MaxX)
                NewY = math.clamp(NewY, MinY, MaxY)
            end

            if PerFrame then
                NewX = math.floor(NewX * Scale + 0.5) / Scale
                NewY = math.floor(NewY * Scale + 0.5) / Scale
            end
            if ClampDrag then NewX, NewY = ClampDrag(NewX, NewY) end
            local Position = UDim2.fromOffset(NewX, NewY)
            if Instant then
                if Gui.Position ~= Position then Gui.Position = Position end
            else
                local Info = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
                Self:Tween({ Position = Position }, Info)
            end
        end

        local function BeginDrag(Input)
            local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if not IsClick and not IsTouch then return end
            -- A fresh press takes control at the currently displayed position.
            if Dragging and not ActiveInput then StopDrag() end
            if CanDrag and not CanDrag(Input) then return end
            if Library.Binding then return end
            -- UIS and GUI surfaces can deliver the same press; hit-test it only once.
            if LastBeginInput == Input then return end
            LastBeginInput = Input
            if IsOverAnyPopup() then return end
            if Dragging then return end
            if PerFrame then
                -- Pointer and absolute GUI bounds are both in CoreUISafeInsets pixels.
                local Pointer = IsClick and Library:GetGuiPointerLocation() or Library:GetPointerPosition(Input)
                local Point = Vector2.new(Pointer.X, Pointer.Y)
                local Launcher = Library.Launcher
                if Launcher and (Launcher.Press == Input or Launcher:Owns(Point)) then return end
                if Library.VirtualInput:IsBlocked(Gui) or not IsVisibleAt(Gui, Point) then return end
                if Handle ~= Gui then
                    if not IsVisibleAt(Handle, Point) then return end
                else
                    -- A floating log can overlap the window. Only drag the front header.
                    local Status = Library.StatusPanel and Library.StatusPanel.DragHeader
                    if Status and Status.Active and IsVisibleAt(Status, Point) then return end
                    local Indicators = Library.IndicatorPanel
                    if Indicators and Indicators.Visible and IsVisibleAt(Indicators.Instance, Point) then return end
                    for _, Panel in Library.KeybindPanels do
                        local Header = Panel.DragHeader
                        if Header and Header.Active and IsVisibleAt(Header, Point) then return end
                        if Panel.Body and Panel.Body.Active and IsVisibleAt(Panel.Body, Point) then return end
                    end
                    for _, Panel in Library.ActionPanels do
                        local Header = Panel.DragHeader
                        if Header and Header.Active and IsVisibleAt(Header, Point) then return end
                    end
                end
                if Gui == Handle then
                    -- Resolve the same topmost control as pointer input. No extra
                    -- listeners or subtree rescans as search moves rows around.
                    local Target = Library.VirtualInput:Hit(Point)
                    if Target and (Target:IsA("GuiButton") or Target:IsA("TextBox")) then return end
                    while Target and Target ~= Gui do
                        if Target:IsA("ScrollingFrame") and Target.ScrollingEnabled then
                            if IsTouch then return end
                            local Pos, Size = Target.AbsolutePosition, Target.AbsoluteSize
                            local Thickness = Target.ScrollBarThickness
                            if Thickness > 0 and (Point.X >= Pos.X + Size.X - Thickness
                                or Point.Y >= Pos.Y + Size.Y - Thickness) then return end
                        end
                        Target = Target.Parent
                    end
                end
            end

            Dragging = true
            Moved = false
            if PerFrame then Library.ActiveMenuDrags[Gui] = true end
            ActiveInput = Input
            local Mouse = IsClick and Library:GetGuiPointerLocation() or Library:GetPointerPosition(Input)
            DragStart = Vector2.new(Mouse.X, Mouse.Y)
            LastX, LastY = Mouse.X, Mouse.Y

            local Scale = Library:GetScreenScale()
            local ParentSize = Gui.Parent.AbsoluteSize / Scale
            local GuiSize = Gui.AbsoluteSize / Scale
            local Anchor = Gui.AnchorPoint
            DragScale = Scale
            MinX, MinY = GuiSize.X * Anchor.X, GuiSize.Y * Anchor.Y
            MaxX = math.max(MinX, ParentSize.X - GuiSize.X * (1 - Anchor.X))
            MaxY = math.max(MinY, ParentSize.Y - GuiSize.Y * (1 - Anchor.Y))
            if WindowDrag then
                MaxX, MaxY = math.max(MinX, math.floor(MaxX)), math.max(MinY, math.floor(MaxY))
            end

            StartPosition = Vector2.new(
                Gui.Position.X.Scale * ParentSize.X + Gui.Position.X.Offset,
                Gui.Position.Y.Scale * ParentSize.Y + Gui.Position.Y.Offset
            )
            if WindowDrag then
                CurrentX, CurrentY = StartPosition.X, StartPosition.Y
                GoalX, GoalY = CurrentX, CurrentY
            end
        end

        -- One lifetime connection replaces allocations and tracked connections on every drag.
        Library:Connect(UserInputService.InputEnded, function(Input)
            if LastBeginInput == Input then LastBeginInput = nil end
            if not ActiveInput then return end
            local MouseReleased = Input.UserInputType == Enum.UserInputType.MouseButton1
                and ActiveInput.UserInputType == Enum.UserInputType.MouseButton1
            if MouseReleased or Input == ActiveInput then
                if Gui.Parent and Gui.Visible and Input.UserInputState ~= Enum.UserInputState.Cancel then
                    local Pointer = ActiveInput.UserInputType == Enum.UserInputType.Touch
                        and Library:GetPointerPosition(ActiveInput) or Library:GetGuiPointerLocation()
                    Set(Vector2.new(Pointer.X, Pointer.Y))
                    if WindowDrag and Moving and (math.round(GoalX) ~= Gui.Position.X.Offset
                        or math.round(GoalY) ~= Gui.Position.Y.Offset) then
                        ActiveInput = nil
                        return
                    end
                end
                StopDrag()
            end
        end)
        Library:Connect(UserInputService.WindowFocusReleased, StopDrag)

        Library.Connect({ Instance = Handle }, "InputBegan", BeginDrag)
        if WindowDrag then
            Library:Connect(UserInputService.InputBegan, BeginDrag)
            for _, Surface in Surfaces or { } do
                Surface.Active = true
                Library.Connect({ Instance = Surface }, "InputBegan", BeginDrag)
            end
        end

        if not PerFrame then
            Library:Connect(UserInputService.InputChanged, function(Input)
                if not Dragging or not ActiveInput then return end
                local IsMove = Input.UserInputType == Enum.UserInputType.MouseMovement
                local MouseDrag = ActiveInput.UserInputType == Enum.UserInputType.MouseButton1
                if not ((MouseDrag and IsMove) or (not MouseDrag and Input == ActiveInput)) then return end
                local Pointer = MouseDrag and Library:GetGuiPointerLocation() or Library:GetPointerPosition(ActiveInput)
                Set(Vector2.new(Pointer.X, Pointer.Y))
            end)
        end

        if PerFrame then
            -- Read the virtual pointer after its update in this same frame.
            local Priority = WindowDrag and Enum.RenderPriority.Last.Value + 2 or Enum.RenderPriority.Input.Value + 1
            Library:BindRenderStep(GenerateSafeName(), Priority, function(Seconds)
                if not Dragging then return end
                if not Gui.Parent or not Gui.Visible then StopDrag() return end
                if ActiveInput then
                    local Position = ActiveInput.UserInputType == Enum.UserInputType.Touch
                        and Library:GetPointerPosition(ActiveInput) or Library:GetGuiPointerLocation()
                    Set(Position)
                end
                if Moving then AdvanceWindow(Seconds) end
            end)
        end
        return StopDrag
    end

    Library.OnUnload = function(Self, Callback, Phase)
        assert(type(Callback) == "function", "OnUnload expects a function")
        if Library.Unloaded then
            local Ok, Failure = pcall(Callback)
            if not Ok then Library.LastCleanupError = tostring(Failure) end
        else
            table.insert(Phase == "ui" and Library.UICleanupTasks or Library.CleanupTasks, Callback)
        end
        return Callback
    end

    Library:OnUnload(function()
        table.clear(Menu.Bindings)
        table.clear(Menu.HUDFitters)
        Library.IndicatorPanel = nil
    end, "ui")

    Library.MountGui = function(Self, Gui)
        if Library.Unloaded then return false end
        local Ok, Failure = pcall(function()
            assert(Library.CursorSupport.Ready, Library.CursorSupport.LastError or "cursor.bootstrap_incomplete")
            assert(Library.CursorSupport:Ensure(), Library.CursorSupport.LastError or "cursor.container_unavailable")
            Library.CursorSupport:Update()
            ProtectGui(Gui)
            Gui.Parent = SafeGuiParent
            Library.ExternalInstances[Gui] = true
        end)
        return Ok, Failure
    end

    Library.BindRenderStep = function(Self, Name, Priority, Callback)
        if Library.Unloaded or (Library.Stopping and not IsUICallback(Callback)) then return false end
        RunService:BindToRenderStep(Name, Priority, OwnedCallback(Callback))
        Library.RenderBindings[Name] = true
        Library.UIRenderBindings[Name] = IsUICallback(Callback)
        return true
    end

    Library.UnbindRenderStep = function(Self, Name)
        RunService:UnbindFromRenderStep(Name)
        Library.RenderBindings[Name], Library.UIRenderBindings[Name] = nil, nil
    end

    Library.Unload = function(Self)
        if Library.UnloadReport and Library.UnloadReport.Completed then return Library.UnloadReport end
        if Library.Unloading then return Library.UnloadReport end
        Library.Unloading, Library.Stopping = true, true
        local Previous = Library.UnloadReport
        local Report = { Errors = {}, Completed = false, Attempts = (Previous and Previous.Attempts or 0) + 1,
            Stopped = { Threads = 0, Connections = 0, RenderBindings = 0, Tweens = 0, Instances = 0 }, Remaining = {} }
        Library.UnloadReport = Report
        local Actions = Library.NativeActions
        if Actions and Actions.OwnerWindow then Actions.OwnerWindow.ShowArrayList = true end
        local function Log(Name, Success)
            if Actions then
                pcall(Actions.SetVisible, Actions, true)
                pcall(Actions.Step, Actions, "unload." .. Name, Success, 30)
                task.wait(0.05) -- let the Actions list render before the next teardown stage
            end
        end
        local function Clean(Name, Callback)
            local Ok, Failure = pcall(Callback)
            if Ok and Failure == false then Ok, Failure = false, "Cleanup returned false" end
            if not Ok then
                table.insert(Report.Errors, { Name = Name, Error = tostring(Failure) })
                Log(Name .. ": " .. tostring(Failure), false)
            end
            return Ok
        end
        local function Callbacks(Store)
            -- Remove successful callbacks immediately; a retry runs only failures.
            for Index = #Store, 1, -1 do
                if Clean("callback-" .. Index, Store[Index]) then table.remove(Store, Index) end
            end
        end
        local function Connections(UI)
            for Index = #Library.Connections, 1, -1 do
                local Connection = Library.Connections[Index]
                if (Library.UIConnections[Connection] == true) == UI then
                    if Clean("connection", function() Connection:Disconnect() end) then
                        table.remove(Library.Connections, Index)
                        Library.UIConnections[Connection] = nil
                        Report.Stopped.Connections += 1
                    end
                end
            end
        end
        local Current = coroutine.running()
        local function Threads(UI)
            for Thread in Library.Threads do
                if Thread == Current or coroutine.status(Thread) == "dead" then
                    Library.Threads[Thread], Library.UIThreads[Thread] = nil, nil
                elseif (Library.UIThreads[Thread] == true) == UI then
                    if Clean("thread", function()
                        task.cancel(Thread)
                        assert(coroutine.status(Thread) == "dead", "Task remained alive after cancellation")
                    end) then
                        Library.Threads[Thread], Library.UIThreads[Thread] = nil, nil
                        Report.Stopped.Threads += 1
                    end
                end
            end
        end
        local RootNames = { "PopupHolder", "UnusedHolder", "InputShieldHolder", "AudioHolder", "LauncherHolder", "HUDHolder", "Holder" }
        local function IsUI(Object)
            if Library.CursorSupport and Object == Library.CursorSupport.Gui then return true end
            for _, Name in RootNames do
                local Root = rawget(Library, Name)
                if Root and Root.Instance and (Object == Root.Instance or Object:IsDescendantOf(Root.Instance)) then return true end
            end
            return false
        end
        local function External(UI)
            for Object in Library.ExternalInstances do
                local RootObject = false
                for _, Name in RootNames do
                    local Root = rawget(Library, Name)
                    if Root and Object == Root.Instance then RootObject = true break end
                end
                if not RootObject and IsUI(Object) == UI and Clean("external-instance", function() Object:Destroy() end) then
                    Library.ExternalInstances[Object] = nil
                    Report.Stopped.Instances += 1
                end
            end
        end
        local function Halt()
            Library.Unloading = false
            -- Stopping stays set: feature callbacks cannot restart while UI/retry stays live.
            Report.Remaining.CleanupTasks = #Library.CleanupTasks + #Library.UICleanupTasks
            Report.Remaining.Errors = #Report.Errors
            if Actions then pcall(Actions.SetTitle, Actions, "Unload failed - retry Unload") end
            Log("incomplete; retry Unload", false)
            return Report
        end
        Log("begin", true)
        -- Stop application workers and restore feature hooks/state before touching UI ownership.
        Threads(false)
        Connections(false)
        for Name in Library.RenderBindings do
            if not Library.UIRenderBindings[Name] and Clean("render-binding:" .. Name, function() Library:UnbindRenderStep(Name) end) then
                Report.Stopped.RenderBindings += 1
            end
        end
        Callbacks(Library.CleanupTasks)
        External(false)
        Log("features/hooks", #Report.Errors == 0)
        if #Report.Errors > 0 then return Halt() end
        if Library.AutoSave then Library.AutoSave.Busy = false end
        if Library.SaveAutoSettings and Library.AutoSave and Library.AutoSave.Ready
            and not (Library.BootSession and Library.BootSession.LastUIError) then
            Clean("autosave", function()
                if not Library.SettingsMatchSaved or not Library:SettingsMatchSaved() then
                    assert(Library:SaveAutoSettings(true) ~= false, "settings save failed")
                end
            end)
        end
        if Library.ReleaseInputCapture then
            Clean("input", function()
                local Ok, Failure = Library:ReleaseInputCapture()
                if Ok == false then error(Failure, 0) end
            end)
        end
        if Library.CancelKeyCapture then Clean("key-capture", function() Library:CancelKeyCapture() end) end
        if #Report.Errors > 0 then return Halt() end
        -- These callbacks own the GIF image and cursor, not application hooks.
        Callbacks(Library.UICleanupTasks)
        if #Report.Errors > 0 then return Halt() end
        Clean("input-state", function()
            local Guard, Cursor = Library.InputGuard, Library.CursorSupport
            assert(not Guard or not (Guard.Active or Guard.ActionBound or Guard.Mouse), "Input capture remains active")
            assert(not Cursor or not (Cursor.Active or Cursor.SavedMouse), "Cursor state was not restored")
        end)
        if #Report.Errors > 0 then return Halt() end
        Log("input/assets", true)
        Log("hui.mount: releasing", true)
        -- The existing menu Unload button retains its direct retry connection.
        Library.UnloadRecovery = true
        Threads(true)
        Connections(true)
        for Name in Library.RenderBindings do
            if Clean("render-binding:" .. Name, function() Library:UnbindRenderStep(Name) end) then
                Library.UIRenderBindings[Name] = nil
            end
        end
        for Tween in Library.ActiveTweens do
            if Clean("tween", function() Tween:Cancel(); Tween:Destroy() end) then
                Library.ActiveTweens[Tween] = nil
                Report.Stopped.Tweens += 1
            end
        end
        if #Report.Errors > 0 then return Halt() end
        if Library.PendingAuth and Clean("auth", function() Library.PendingAuth:Destroy() end) then Library.PendingAuth = nil end
        if Library.PendingBootBackdrop and Clean("pending-backdrop", function() Library.PendingBootBackdrop:Destroy() end) then Library.PendingBootBackdrop = nil end
        if Library.BootSession and Library.BootSession.Backdrop then
            if Clean("boot-backdrop", function() Library.BootSession.Backdrop:Destroy() end) then Library.BootSession.Backdrop = nil end
        end
        if #Report.Errors > 0 then return Halt() end
        -- Take the UI assets out of the generic registry before destroying the roots.
        External(true)
        if #Report.Errors > 0 then return Halt() end
        if next(Library.Threads) or #Library.Connections > 0 or next(Library.RenderBindings)
            or next(Library.ActiveTweens) or #Library.CleanupTasks > 0 or #Library.UICleanupTasks > 0 then
            Clean("remaining-resources", function() error("Owned resources remain; retry Unload", 0) end)
            return Halt()
        end
        -- Holder contains Actions list; it is always destroyed last.
        for _, Name in RootNames do
            local Root = rawget(Library, Name)
            if Root and Root.Instance then
                if not Clean("gui:" .. Name, function() Root.Instance:Destroy() end) then return Halt() end
                Library.ExternalInstances[Root.Instance] = nil
                Library[Name] = nil
                if Name == "AudioHolder" then Library.AudioFolder = nil end
                Report.Stopped.Instances += 1
            end
        end
        if Library.UnloadRetryConnection then
            pcall(function() Library.UnloadRetryConnection:Disconnect() end)
            Library.UnloadRetryConnection = nil
        end
        Library.Unloaded, Library.Unloading = true, false
        Report.Completed = true
        for _, Name in { "OpenFrames", "TouchButtons", "TouchShields", "Windows", "ActionPanels", "KeybindSources",
            "KeybindPanels", "SetFlags", "TextboxSetters", "Flags", "Values", "Searchables", "ThemingStuff", "ThemeMap", "AccentGradients",
            "AccentShadows", "Notifs", "PixelTexts", "AutoSaveVisualFlags", "AutoSaveControlSnapshots", "RestingValues", "Baselines",
            "FadeTokens", "FadeOwners", "ActiveMenuDrags", "PendingDragGeometry", "Preloaded", "ExperienceInfo", "StartupActions",
            "UIConnections", "UIThreads", "UIRenderBindings" } do
            local Store = rawget(Library, Name)
            if type(Store) == "table" then table.clear(Store) end
        end
        Library.PendingAuth, Library.PendingBootBackdrop, Library.BootSession, Library.NativeActions = nil, nil, nil, nil
        Library.Bootstrapping, Library.ExperienceNameLoading = false, false
        Library.ExperienceLabel, Library.WatermarkBar, Library.InputShield = nil, nil, nil
        Library.Launcher, Library.HUDScale = nil, nil
        local Cursor = Library.CursorSupport
        if Cursor then
            Cursor.Gui, Cursor.Pointer, Cursor.Visual, Cursor.MoveConnection = nil, nil, nil, nil
            Cursor.Ready = false
        end
        if Library.AutoSave then Library.AutoSave.Applied, Library.AutoSave.Seen, Library.AutoSave.Decode = {}, {}, nil end
        if Env.Nemesis == Library then Env.Nemesis = nil end
        return Report
    end


    local PerformUnload = Library.Unload
    Library.Unload = function(Self)
        local Ok, Report = pcall(PerformUnload, Self)
        if Ok then return Report end
        Library.Unloading, Library.Stopping = false, true
        local Failure = tostring(Report)
        Report = Library.UnloadReport or { Errors = {}, Remaining = {}, Attempts = 1 }
        Report.Completed = false
        table.insert(Report.Errors, { Name = "unexpected", Error = Failure })
        Report.Remaining.Unexpected = 1
        Library.UnloadReport = Report
        if Library.NativeActions then
            pcall(Library.NativeActions.Fail, Library.NativeActions, "unload.unexpected: " .. Failure, 30)
        end
        return Report
    end

    -- Define cursor support now; create its host only in the post-auth bootstrap stage.
    -- The auth screen and Actions scaffold use native input until cursor.init runs.
    Library.StartupActions = { }
    Library.RecordStartupAction = function(Self, Message, Success)
        local Actions = rawget(Library, "NativeActions")
        if Actions and Actions.Instance.Parent then
            pcall(Actions.Step, Actions, Message, Success, 8)
        else
            table.insert(Library.StartupActions, { Message = Message, Success = Success })
        end
    end

    Library.CursorSupport = { Active = false, Ready = false, Binding = GenerateSafeName(), RetryAt = 0 }
    function Library.CursorSupport:Draw()
        local Scale = Library:GetScreenScale() * 0.85
        local Width = math.max(6, math.floor(14 * Scale + 0.5))
        local Height = math.max(8, math.floor(20 * Scale + 0.5))
        if self.DrawWidth == Width and self.DrawHeight == Height then return end
        -- A single polygon keeps the diagonal, notch and tail straight at every size.
        local Points = { {0, 0}, {0, 16}, {4, 12}, {7, 19}, {10, 18}, {7, 11}, {13, 11} }
        for _, Point in Points do
            Point[1] *= Width / 14
            Point[2] *= Height / 20
        end
        local function Sample(X, Y)
            local Inside = false
            local Distance = math.huge
            local Previous = Points[#Points]
            for _, Point in Points do
                local AX, AY, BX, BY = Previous[1], Previous[2], Point[1], Point[2]
                if (AY > Y) ~= (BY > Y) and X < AX + (Y - AY) * (BX - AX) / (BY - AY) then
                    Inside = not Inside
                end
                local DX, DY = BX - AX, BY - AY
                local T = math.clamp(((X - AX) * DX + (Y - AY) * DY) / (DX * DX + DY * DY), 0, 1)
                local EX, EY = X - AX - T * DX, Y - AY - T * DY
                Distance = math.min(Distance, EX * EX + EY * EY)
                Previous = Point
            end
            return Inside, Distance >= 0.65 * 0.65
        end
        for _, Child in self.Visual:GetChildren() do Child:Destroy() end
        if self.Raster then self.Raster:Destroy() self.Raster = nil end
        local Pixels = buffer.create(Width * Height * 4)
        local FillColor = Color3.fromRGB(12, 13, 16)
        local OutlineColor = Color3.fromRGB(204, 208, 216)
        -- Coverage affects the contour only; pointer movement remains unsmoothed.
        for Y = 0, Height - 1 do
            for X = 0, Width - 1 do
                local Covered, Filled = 0, 0
                for SY = 0, 3 do
                    for SX = 0, 3 do
                        local Inside, Interior = Sample(X + (SX + 0.5) / 4, Y + (SY + 0.5) / 4)
                        if Inside then
                            Covered += 1
                            if Interior then Filled += 1 end
                        end
                    end
                end
                if Covered > 0 then
                    local Offset = (Y * Width + X) * 4
                    local Color = OutlineColor:Lerp(FillColor, Filled / Covered)
                    buffer.writeu8(Pixels, Offset, math.round(Color.R * 255))
                    buffer.writeu8(Pixels, Offset + 1, math.round(Color.G * 255))
                    buffer.writeu8(Pixels, Offset + 2, math.round(Color.B * 255))
                    buffer.writeu8(Pixels, Offset + 3, math.round(Covered * 255 / 16))
                end
            end
        end

        -- The arrow is static at a given screen scale. Moving it should only
        -- translate one small texture, even on high refresh rate displays.
        local Size, Raster, Label = Vector2.new(Width, Height), nil, nil
        local Ready = not self.NoRaster and pcall(function()
            Raster = game:GetService("AssetService"):CreateEditableImage({ Size = Size })
            if not Raster then error("cursor.image_unavailable") end
            Raster:WritePixelsBuffer(Vector2.zero, Size, Pixels)
            Label = Instance.new("ImageLabel")
            Label.Name = GenerateSafeName()
            Label.BackgroundTransparency = 1
            Label.Size = UDim2.fromScale(1, 1)
            Label.Active = false
            Label.ImageContent = Content.fromObject(Raster)
            Label.Parent = self.Visual
        end)
        if Ready then
            self.Raster = Raster
        else
            if Label then Label:Destroy() end
            if Raster then Raster:Destroy() end
            self.NoRaster = true
            -- Editable images are optional. Combine adjacent identical pixels.
            for Y = 0, Height - 1 do
                local X = 0
                while X < Width do
                    local Offset = (Y * Width + X) * 4
                    local Packed = buffer.readu32(Pixels, Offset)
                    local Right = X + 1
                    while Right < Width and buffer.readu32(Pixels, (Y * Width + Right) * 4) == Packed do
                        Right += 1
                    end
                    if Packed ~= 0 then
                        local Span = Instance.new("Frame")
                        Span.Name = GenerateSafeName()
                        Span.BorderSizePixel = 0
                        Span.BackgroundColor3 = Color3.fromRGB(buffer.readu8(Pixels, Offset),
                            buffer.readu8(Pixels, Offset + 1), buffer.readu8(Pixels, Offset + 2))
                        Span.BackgroundTransparency = 1 - buffer.readu8(Pixels, Offset + 3) / 255
                        Span.Position = UDim2.fromOffset(X, Y)
                        Span.Size = UDim2.fromOffset(Right - X, 1)
                        Span.Active = false
                        Span.Parent = self.Visual
                    end
                    X = Right
                end
            end
        end
        self.Visual.Size = UDim2.fromOffset(Width, Height)
        self.DrawWidth, self.DrawHeight = Width, Height
    end

    function Library.CursorSupport:Ensure()
        -- cloneref can return a different Lua wrapper for the same engine instance.
        if self.Created and self.Gui and self.Gui:IsDescendantOf(SafeGuiParent) and self.Pointer
            and self.Pointer:IsDescendantOf(self.Gui) and self.Visual
            and self.Visual:IsDescendantOf(self.Pointer) then return true end
        if os.clock() < self.RetryAt then return false end
        self.RetryAt = os.clock() + 0.5
        local Recovering = self.Created == true
        if self.Gui then
            Library.ExternalInstances[self.Gui] = nil
            pcall(function() self.Gui:Destroy() end)
            self.Gui, self.Pointer, self.Visual = nil, nil, nil
            self.DrawWidth, self.DrawHeight = nil, nil
        end
        local Ok, Failure = pcall(function()
            local Parent, Provider = GetSafeGui()
            SafeGuiParent, SafeGuiProvider = Parent, Provider
            local Gui = Instance.new("ScreenGui")
            self.Gui = Gui
            Library.ExternalInstances[Gui] = true
            Gui.Name = GenerateSafeName()
            Gui.IgnoreGuiInset = true
            Gui.ResetOnSpawn = false
            Gui.DisplayOrder = 1002
            Gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
            Gui.Enabled = false
            ProtectGui(Gui)
            local Pointer = Instance.new("Frame")
            self.Pointer = Pointer
            Pointer.Name = GenerateSafeName()
            Pointer.BackgroundTransparency = 1
            Pointer.BorderSizePixel = 0
            Pointer.Size = UDim2.fromOffset(0, 0)
            Pointer.Active = false
            Pointer.Parent = Gui
            -- Keep the hotspot unscaled and render the arrow on the physical pixel grid.
            local Visual = Instance.new("Frame")
            self.Visual = Visual
            Visual.Name = GenerateSafeName()
            Visual.BackgroundTransparency = 1
            Visual.BorderSizePixel = 0
            Visual.Size = UDim2.fromOffset(14, 20)
            Visual.Active = false
            Visual.Parent = Pointer
            self:Draw()
            Gui.Parent = Parent
            assert(Gui:IsDescendantOf(Parent), "cursor.mount_failed")
        end)
        if not Ok then
            self.LastError = tostring(Failure)
            if self.Gui then
                Library.ExternalInstances[self.Gui] = nil
                pcall(function() self.Gui:Destroy() end)
                self.Gui, self.Pointer, self.Visual = nil, nil, nil
                self.DrawWidth, self.DrawHeight = nil, nil
            end
            if not self.ReportedFailure then
                self.ReportedFailure = true
                Library:RecordStartupAction("cursor.container: " .. self.LastError, false)
            end
            return false
        end
        self.Created, self.ReportedFailure, self.LastError = true, false, nil
        Library:RecordStartupAction((Recovering and "Cursor container restored in " or "Cursor container ready in ") .. SafeGuiProvider, true)
        return true
    end

    -- Explicitly follow Roblox Settings > Camera Sensitivity.
    -- Cache updates rather than reading services for every mouse movement.
    Library.CursorSupport.CameraSensitivity = 1
    Library.CursorSupport.DefaultSpeed = UserInputService.MouseEnabled and 5.5 or 5
    Library.CursorSupport.UIMovementMultiplier = Library.CursorSupport.DefaultSpeed
    do
        local Cursor = Library.CursorSupport
        local Ok, Settings = pcall(function() return UserSettings():GetService("UserGameSettings") end)
        if Ok and Settings then
            local function RefreshCameraSensitivity()
                local Read, Value = pcall(function() return Settings.MouseSensitivity end)
                if Read and type(Value) == "number" and Value == Value then
                    Cursor.CameraSensitivity = math.clamp(Value, 0, 4)
                end
            end
            RefreshCameraSensitivity()
            Library:Connect(Settings:GetPropertyChangedSignal("MouseSensitivity"), RefreshCameraSensitivity)
        end
    end

    -- Preserve the original relative cursor gain. Roblox already scales the
    -- legacy mouse delta by camera sensitivity and MouseDeltaSensitivity.
    function Library.CursorSupport:ApplyMotion(DX, DY)
        local Camera = Workspace.CurrentCamera
        if not Camera or (DX == 0 and DY == 0) then return end
        local View = Camera.ViewportSize
        local Point = self.LatestPointer or self.MenuPointer or UserInputService:GetMouseLocation()
        local Gain = self.CameraSensitivity * self.UIMovementMultiplier
        self.LatestPointer = Vector2.new(
            math.clamp(Point.X + DX * Gain, 0, math.max(0, View.X - 1)),
            math.clamp(Point.Y + DY * Gain, 0, math.max(0, View.Y - 1)))
        self.MenuPointer = self.LatestPointer
        self:UpdatePosition()
    end

    -- An independent relative input action keeps the real pointer locked while
    -- the camera sees zero mouse delta. Create it once, only for mouse clients.
    function Library.CursorSupport:PrepareMotion()
        if self.MotionChecked or not UserInputService.MouseEnabled or IsMobile then return end
        self.MotionChecked = true
        local Context
        local Ok = pcall(function()
            Context = Instance.new("InputContext")
            Context.Enabled = false
            Context.Priority = Enum.ContextActionPriority.High.Value + 10001
            Context.Sink = true
            local Motion = Instance.new("InputAction")
            Motion.Type = Enum.InputActionType.Direction2D
            Motion.Parent = Context
            local Binding = Instance.new("InputBinding")
            Binding.KeyCode = Enum.KeyCode.MouseDelta
            Binding.Parent = Motion
            Context.Parent = Library.InputShieldHolder.Instance
            Motion:GetState()
            self.MotionContext, self.Motion = Context, Motion
        end)
        if not Ok and Context then Context:Destroy() end
    end

    function Library.CursorSupport:ReadMotion(Seconds)
        if not self.MotionPending or not self.Motion or not self.Virtual or not self.Active then return end
        self.MotionPending = nil
        local Velocity = self.Motion:GetState()
        if typeof(Velocity) == "Vector2" and (Velocity.X ~= 0 or Velocity.Y ~= 0) then
            self.MotionMisses = 0
            -- Convert the unscaled velocity to the input units used by the old slider.
            local Units = Seconds * self.CameraSensitivity
            self:ApplyMotion(Velocity.X * Units, Velocity.Y * Units)
        else
            -- Some clients expose the binding but never deliver relative motion.
            self.MotionMisses = (self.MotionMisses or 0) + 1
            if self.MotionMisses >= 4 then
                self.MotionContext:Destroy()
                self.MotionContext, self.Motion = nil, nil
            end
        end
    end

    function Library:SetCursorSpeed(Value)
        Value = tonumber(Value)
        if not Value or Value ~= Value or math.abs(Value) == math.huge then return false end
        self.CursorSupport.UIMovementMultiplier = math.clamp(math.floor(Value * 4 + 0.5) / 4, 0.25, 12)
        for _, Window in self.Windows do
            if Window.RefreshCursorSpeed then Window:RefreshCursorSpeed() end
        end
        return true
    end

    local MoveMouseRelative = SafeClone(mousemoverel)
    local MoveMouseAbsolute = SafeClone(mousemoveabs)

    function Library.CursorSupport:RestoreMenuPointer(Point)
        Point = Point or self.MenuPointer
        if not Point or not UserInputService.MouseEnabled then return false end
        local Camera = Workspace.CurrentCamera
        if Camera then
            local View = Camera.ViewportSize
            Point = Vector2.new(math.clamp(Point.X, 0, math.max(0, View.X - 1)),
                math.clamp(Point.Y, 0, math.max(0, View.Y - 1)))
        end
        local Current = UserInputService:GetMouseLocation()
        local Delta = Point - Current
        local Ok = math.abs(Delta.X) < 1 and math.abs(Delta.Y) < 1
        if not Ok and MoveMouseRelative then
            Ok = pcall(MoveMouseRelative, Delta.X, Delta.Y)
        end
        if not Ok and MoveMouseAbsolute then
            Ok = pcall(MoveMouseAbsolute, Point.X, Point.Y)
        end
        -- Follow the real pointer so visual position and UI hit testing agree.
        self.LatestPointer = UserInputService:GetMouseLocation()
        self.MenuPointerRestoreError = not Ok and "cursor.mouse_move_unavailable" or nil
        return Ok
    end

    function Library.CursorSupport:GetNativeMouseBehavior(Saved)
        -- A button gesture is not a persistent game mode. Never resurrect the pre-menu RMB drag lock.
        if Saved.Behavior == Enum.MouseBehavior.LockCurrentPosition and Saved.RightButtonDown then
            return Enum.MouseBehavior.Default
        end
        return Saved.Behavior
    end

    function Library.CursorSupport:RestoreNativeMouse(Saved)
        Saved = Saved or self.SavedMouse
        if not Saved then return true end
        return pcall(function()
            -- Preserve every native mode, including LockCenter/LockCurrentPosition and a hidden cursor.
            UserInputService.MouseBehavior = self:GetNativeMouseBehavior(Saved)
            UserInputService.MouseIconEnabled = Saved.Icon
        end)
    end

    function Library.CursorSupport:Release(RestoreNative)
        if not self.Active and not self.SavedMouse then return end
        if self.Gui then self.Gui.Enabled = false end
        Library.VirtualInput.HoverX = nil
        self.Active = false
        self.Virtual = false
        self.ResumeVirtual = nil
        table.clear(Library.VirtualInput.Pressed)
        table.clear(Library.VirtualInput.Hovered)
        self.LatestPointer, self.CameraGesture, self.MotionPending = nil, nil, nil
        local Saved = self.SavedMouse
        if Saved and RestoreNative ~= false then
            local Ok, Failure = self:RestoreNativeMouse(Saved)
            self.ReleaseError = not Ok and tostring(Failure) or nil
            if not Ok then return false, self.ReleaseError end
        end
        self.SavedMouse = nil
        return true
    end

    function Library.CursorSupport:UpdatePosition()
        if not self.Ready or not self.Active or not self.Pointer or not self.Pointer.Parent
            or not self.Pointer.Visible then return end
        local Point = self.LatestPointer or UserInputService:GetMouseLocation()
        local Position = self.Pointer.Position
        if Position.X.Offset ~= Point.X or Position.Y.Offset ~= Point.Y then
            self.Pointer.Position = UDim2.fromOffset(Point.X, Point.Y)
        end
    end

    function Library.CursorSupport:Update()
        if not self.Ready or self.WindowFocused == false then return end
        Library:UpdateMenuCamera()
        local Guard = rawget(Library, "InputGuard")
        local Auth = rawget(Library, "PendingAuth")
        local Open = not Library.Unloaded and ((Guard and Guard.Active)
            or (Auth and not Auth.Closed) or Library.Bootstrapping == true)
        if not Open then self:Release() return end
        if not self.Active then
            local Saved = Guard and Guard.Active and Guard.Mouse
            self.SavedMouse = Saved or {
                Position = UserInputService:GetMouseLocation(),
                Behavior = UserInputService.MouseBehavior,
                Icon = UserInputService.MouseIconEnabled,
                RightButtonDown = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            }
            if not self.Virtual then self.LatestPointer = UserInputService:GetMouseLocation() end
            self.Active = true
        end
        if (not self.Gui or not self.Gui.Parent or not self.Pointer or not self.Pointer.Parent
            or not self.NextHealthCheck or os.clock() >= self.NextHealthCheck) and not self:Ensure() then
            -- Leave a native fallback if the provider itself is temporarily unavailable.
            self.Virtual = false
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            UserInputService.MouseIconEnabled = true
            return
        end
        if not self.NextHealthCheck or os.clock() >= self.NextHealthCheck then
            self.NextHealthCheck = os.clock() + 0.5
        end
        local Scale = Library:GetScreenScale()
        if Scale ~= self.DrawScale then self.DrawScale = Scale self:Draw() end
        local Mouse = UserInputService.MouseEnabled
        local CameraGesture = Mouse and not (Guard and Guard.Active)
            and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        if self.CameraGesture and not CameraGesture then
            self.LatestPointer = UserInputService:GetMouseLocation()
        end
        self.CameraGesture = CameraGesture
        local Behavior = self.Virtual and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
        if Mouse and not CameraGesture and UserInputService.MouseBehavior ~= Behavior then
            UserInputService.MouseBehavior = Behavior
        end
        if self.Virtual then Library.VirtualInput:Hover() end
        -- Own the visible pointer only while the menu/authentication is active.
        if Mouse and UserInputService.MouseIconEnabled then UserInputService.MouseIconEnabled = false end
        if self.Gui.Enabled ~= Mouse then self.Gui.Enabled = Mouse end
        local Visible = Mouse and not CameraGesture
        if self.Pointer.Visible ~= Visible then self.Pointer.Visible = Visible end
        self:UpdatePosition()
    end

    do
        local Cursor = Library.CursorSupport
        Cursor.MoveConnection = Library:Connect(UserInputService.InputChanged, function(Input)
            if not Cursor.Ready or not Cursor.Active or Cursor.WindowFocused == false
                or Input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
            if Cursor.Virtual then
                if Cursor.Motion then
                    Cursor.MotionPending = true
                else
                    local Engine = UserInputService.MouseDeltaSensitivity
                    if Engine > 0 then
                        Cursor:ApplyMotion(Input.Delta.X / Engine, Input.Delta.Y / Engine)
                    end
                end
            elseif Library.InputGuard.Active or not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
                Cursor.LatestPointer = UserInputService:GetMouseLocation()
            end
        end)
    end

    Library.PrepareCursor = function(Self)
        local Cursor = Library.CursorSupport
        if Cursor.Ready then return true end
        assert(not Library.Unloaded, "library.unloaded")
        -- An explicit bootstrap retry should not be rejected by the recovery cooldown.
        Cursor.RetryAt = 0
        assert(Cursor:Ensure(), Cursor.LastError or "cursor.container_unavailable")
        local Bound, Failure = pcall(function()
            return Library:BindRenderStep(Cursor.Binding, Enum.RenderPriority.Last.Value + 1, function(Seconds)
                if Cursor.MotionPending then Cursor:ReadMotion(Seconds) end
                Cursor:Update()
            end)
        end)
        if not Bound or Failure == false then
            Cursor.LastError = tostring(not Bound and Failure or "cursor.render_binding_failed")
            error(Cursor.LastError, 0)
        end
        if not Cursor.DispatchReady then
            Cursor.DispatchReady = true
            Library:Connect(UserInputService.WindowFocusReleased, function()
                Cursor.WindowFocused = false
                Cursor.MotionPending = nil
                Cursor.ResumeVirtual = Cursor.Virtual
                Cursor.Virtual = false
                if Cursor.Active then
                    local Ok, Failure = Cursor:RestoreNativeMouse()
                    Cursor.ReleaseError = not Ok and tostring(Failure) or nil
                    if Cursor.Gui then Cursor.Gui.Enabled = false end
                end
                table.clear(Library.VirtualInput.Pressed)
                table.clear(Library.VirtualInput.Hovered)
            end)
            Library:Connect(UserInputService.WindowFocused, function()
                Cursor.WindowFocused = true
                Cursor.Virtual = Cursor.ResumeVirtual == true and Library.InputGuard.Active
                Cursor.ResumeVirtual = nil
                Cursor:Update()
            end)
            Library:Connect(UserInputService.InputBegan, function(Input)
                if Cursor.Active and Cursor.Virtual then Library.VirtualInput:Begin(Input) end
            end)
            Library:Connect(UserInputService.InputEnded, function(Input)
                if Cursor.Active and Cursor.Virtual then Library.VirtualInput:Finish(Input) end
            end)
            Library:Connect(UserInputService.InputChanged, function(Input)
                if Cursor.Active and Cursor.Virtual then Library.VirtualInput:Scroll(Input) end
            end)
        end
        Cursor.Ready = true
        Cursor:Update()
        return true
    end
    Library:OnUnload(function()
        Library.CursorSupport:Release()
        local Cursor = Library.CursorSupport
        if Cursor.Raster then Cursor.Raster:Destroy() Cursor.Raster = nil end
        if Cursor.MotionContext then Cursor.MotionContext:Destroy() end
        Cursor.MotionContext, Cursor.Motion = nil, nil
        Cursor.Ready = false
        Library.VirtualInput.HoverPool = nil
        for _, Name in { "Objects", "Targets", "Signals", "Pressed", "Hovered", "Blocked" } do
            table.clear(Library.VirtualInput[Name])
        end
    end, "ui")

    Library.Holder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent,
        ZIndexBehavior = Enum.ZIndexBehavior.Global,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 1000
    })

    -- HUD < fixed-size launcher < scaled window and notifications < popups < cursor.
    Library.HUDHolder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent, ZIndexBehavior = Enum.ZIndexBehavior.Global,
        ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = Library.Holder.Instance.DisplayOrder - 2
    })
    Library.LauncherHolder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
        DisplayOrder = Library.Holder.Instance.DisplayOrder - 1
    })

    Library.PopupHolder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent,
        ZIndexBehavior = Enum.ZIndexBehavior.Global,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 1001
    })

    Library.UnusedHolder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent,
        Enabled = false,
        ResetOnSpawn = false
    })

    -- An unscaled input-only layer sits below every owned interactive UI root.
    Library.InputShieldHolder = Library:Create("ScreenGui", {
        Parent = SafeGuiParent,
        Enabled = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Global,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = Library.HUDHolder.Instance.DisplayOrder - 1
    })

    Library.InputGuard = {
        Active = false,
        Action = GenerateSafeName(),
        RestoreBinding = GenerateSafeName()
    }

    Library.InputShield = Library:Create("TextButton", {
        Parent = Library.InputShieldHolder.Instance,
        Size = UDim2.fromScale(1, 1),
        Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Active = true,
        Selectable = false,
        Modal = false,
        Visible = false,
        ZIndex = 1
    })
    pcall(function() Library.InputShield.Instance.InputSink = Enum.InputSink.All end)

    -- Keep the opening orientation and distance, but translate the view and
    -- its focus together in world space. Never integrate camera input or the
    -- previous frame's displacement, which would introduce drift.
    function Library:ApplyMenuView(Saved)
        local Camera = Saved.Instance
        local Subject = Camera.CameraSubject
        local Root
        if Subject and Subject.Parent then
            if Subject:IsA("Humanoid") then
                Root = Subject.RootPart
            elseif Subject:IsA("BasePart") then
                Root = Subject
            end
        end
        if not Root then
            local Character = LocalPlayer.Character
            Root = Character and Character:FindFirstChild("HumanoidRootPart")
        end
        if Root and Root.Parent and Root:IsA("BasePart") then
            local Position = Root.Position
            if not Saved.Origin then
                Saved.Origin, Saved.LastPosition = Position, Position
            elseif Position ~= Saved.LastPosition then
                local Offset = Position - Saved.Origin
                Saved.View, Saved.Target = Saved.CFrame + Offset, Saved.Focus + Offset
                Saved.LastPosition = Position
            end
        end
        local View, Target = Saved.View or Saved.CFrame, Saved.Target or Saved.Focus
        if Camera.CFrame ~= View then Camera.CFrame = View end
        if Camera.Focus ~= Target then Camera.Focus = Target end
    end

    function Library:ReleaseMenuCamera()
        local Guard = self.InputGuard
        local Saved = Guard.Camera
        if not Saved then return true end
        local Ok, Failure = pcall(function()
            self:ApplyMenuView(Saved)
            Saved.Instance.CameraType = Saved.Type
        end)
        if Ok then Guard.Camera = nil end
        return Ok, Failure
    end

    function Library:UpdateMenuCamera()
        local Guard = self.InputGuard
        if not Guard or not Guard.Active then return end
        -- Stop rotation at the input source. Holding CFrame alone lets a camera
        -- controller accumulate yaw and pitch while the menu is visible.
        if UserInputService.MouseEnabled then
            local Sensitivity = UserInputService.MouseDeltaSensitivity
            -- Older clients share a delta stream. Use a tiny power-of-two
            -- scale there and undo it only for the virtual cursor.
            local Desired = (self.CursorSupport.Motion or IsMobile) and 0 or 2 ^ -32
            if Guard.MutedScale == nil or Sensitivity ~= Guard.MutedScale then
                Guard.MouseSensitivity = Sensitivity
            end
            if Sensitivity ~= Desired then UserInputService.MouseDeltaSensitivity = Desired end
            Guard.MutedScale = Desired
        end
        local Camera = Workspace.CurrentCamera
        local Saved = Guard.Camera
        if Saved and Saved.Instance ~= Camera then
            if not self:ReleaseMenuCamera() then return end
            Saved = nil
        end
        if not Camera then return end
        if not Saved then
            Saved = {
                Instance = Camera,
                Type = Camera.CameraType,
                CFrame = Camera.CFrame,
                Focus = Camera.Focus
            }
            Guard.Camera = Saved
        end
        if Camera.CameraType ~= Enum.CameraType.Scriptable then Camera.CameraType = Enum.CameraType.Scriptable end
        self:ApplyMenuView(Saved)
    end

    function Library:RestoreMenuSensitivity()
        local Guard = self.InputGuard
        if Guard.MouseSensitivity == nil then return end
        if UserInputService.MouseDeltaSensitivity == Guard.MutedScale then
            UserInputService.MouseDeltaSensitivity = Guard.MouseSensitivity
        end
        Guard.MouseSensitivity, Guard.MutedScale = nil, nil
    end

    function Library:QueueNativeMouseRestore(Saved, Generation)
        if not Saved or Library.Stopping or Library.Unloaded then
            self:RestoreMenuSensitivity()
            return
        end
        local Guard = self.InputGuard
        local Expected = self.CursorSupport:GetNativeMouseBehavior(Saved)
        local Bound = self:BindRenderStep(Guard.RestoreBinding, Enum.RenderPriority.Last.Value + 1102, function()
            if Library.Unloaded or Guard.Active or Guard.Generation ~= Generation then return end
            Library:UnbindRenderStep(Guard.RestoreBinding)
            -- Let the camera pass consume the last menu frame and the native
            -- lock recenter at zero delta. A rapid reopen retains the snapshot.
            Library:RestoreMenuSensitivity()
            local Cursor = Library.CursorSupport
            if Cursor.Active or Cursor.Virtual or Cursor.SavedMouse then return end
            if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
            -- One-time handoff only: clear a surviving menu lock, never run a gameplay override loop.
            if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition
                and Expected ~= Enum.MouseBehavior.LockCurrentPosition then
                UserInputService.MouseBehavior = Expected
            end
        end)
        if not Bound then self:RestoreMenuSensitivity() end
    end

    -- One lifetime listener follows the original press across menu opening/closing.
    Library:Connect(UserInputService.InputEnded, function(Input)
        if Input.UserInputType ~= Enum.UserInputType.MouseButton2 then return end
        local Guard, Cursor = Library.InputGuard, Library.CursorSupport
        local Saved = Guard.Active and Guard.Mouse or Guard.PendingRightMouse
        if not Saved or not Saved.RightButtonDown then return end
        Saved.RightButtonReleased = true
        if Guard.Active then return end
        Guard.PendingRightMouse = nil
        if Cursor.Active or Cursor.Virtual or Cursor.SavedMouse then return end
        if Saved.Behavior == Enum.MouseBehavior.LockCurrentPosition then
            if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
                UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            end
            Library:QueueNativeMouseRestore(Saved, Guard.Generation)
        end
    end)

    function Library:ReleaseInputCapture()
        local Guard = self.InputGuard
        if not Guard then return true end
        if not Guard.Active and not Guard.Mouse and not Guard.ActionBound and not Guard.Camera and not self.CursorSupport.Virtual then
            -- Unload can run between closing the menu and the handoff frame.
            if self.Stopping or self.Unloaded then self:RestoreMenuSensitivity() end
            return true
        end
        if Guard.Active and UserInputService.MouseEnabled then
            -- Save before restoring LockCenter, which may immediately recenter.
            self.CursorSupport.MenuPointer = self.CursorSupport.LatestPointer
                or UserInputService:GetMouseLocation()
        end
        Guard.Active = false
        if Guard.MutedScale and Guard.MutedScale ~= 0 then
            UserInputService.MouseDeltaSensitivity = 0
            Guard.MutedScale = 0
        end
        Guard.Generation = (Guard.Generation or 0) + 1
        local Generation = Guard.Generation
        local Unbound, UnbindFailure = pcall(function() ContextActionService:UnbindAction(Guard.Action) end)
        Guard.ActionBound = not Unbound
        if self.InputShield then self.InputShield.Instance.Visible = false end
        if self.InputShieldHolder then self.InputShieldHolder.Instance.Enabled = false end
        -- Retire virtual ownership first; no later cursor callback may restore
        -- the menu lock over the game's restored mouse state.
        local SavedMouse = Guard.Mouse or self.CursorSupport.SavedMouse
        if self.CursorSupport.MotionContext then self.CursorSupport.MotionContext.Enabled = false end
        self.CursorSupport:Release(false)
        -- Resume camera scripts first; return the native mouse after camera-mode callbacks.
        local CameraRestored, CameraFailure = self:ReleaseMenuCamera()
        -- Do not warp the OS pointer or synthesize mouse input on the game's behalf.
        local MouseRestored, MouseFailure = self.CursorSupport:RestoreNativeMouse(SavedMouse)
        Guard.PendingRightMouse = nil
        if SavedMouse and SavedMouse.RightButtonDown and SavedMouse.Behavior == Enum.MouseBehavior.LockCurrentPosition
            and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
            Guard.PendingRightMouse = SavedMouse
        end
        if MouseRestored then
            self:QueueNativeMouseRestore(SavedMouse, Generation)
            Guard.Mouse = nil
        else
            self:RestoreMenuSensitivity()
        end
        -- Mouse state is restored exactly once, before focus/animation callbacks.
        local Focused = UserInputService:GetFocusedTextBox()
        local Holder, PopupHolder = rawget(self, "Holder"), rawget(self, "PopupHolder")
        if Focused and ((Holder and Focused:IsDescendantOf(Holder.Instance))
            or (PopupHolder and Focused:IsDescendantOf(PopupHolder.Instance))) then
            Library:Defer(function()
                if Guard.Active or Guard.Generation ~= Generation then return end
                pcall(function() Focused:ReleaseFocus(false) end)
            end)
        end
        local Ok = Unbound and MouseRestored and CameraRestored
        Guard.ReleaseError = not Ok and tostring(UnbindFailure or MouseFailure or CameraFailure) or nil
        return Ok, Guard.ReleaseError
    end

    function Library:UpdateInputCapture()
        local Guard = self.InputGuard
        local Open = false
        for _, Window in self.Windows do
            if Window.IsOpen then Open = true break end
        end
        if Open == Guard.Active then return end
        if not Open then self:ReleaseInputCapture() return end

        local Cursor = self.CursorSupport
        -- Snapshot before Scriptable camera mode or any menu mouse overrides can change the game state.
        local Native = Cursor.Active and Cursor.SavedMouse or {
            Position = UserInputService:GetMouseLocation(),
            Behavior = UserInputService.MouseBehavior,
            Icon = UserInputService.MouseIconEnabled,
            RightButtonDown = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        }
        Guard.Mouse = {
            Position = Native.Position or UserInputService:GetMouseLocation(),
            Behavior = Native.Behavior,
            Icon = Native.Icon,
            RightButtonDown = Native.RightButtonDown == true
                or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        }
        self:UnbindRenderStep(Guard.RestoreBinding)
        Guard.PendingRightMouse = nil
        Guard.Active = true
        Cursor:PrepareMotion()
        Cursor.MotionPending, Cursor.MotionMisses = nil, 0
        if Cursor.MotionContext then Cursor.MotionContext.Enabled = UserInputService.MouseEnabled end
        self:UpdateMenuCamera()
        Guard.Generation = (Guard.Generation or 0) + 1
        self.InputShield.Instance.Visible = true
        self.InputShieldHolder.Instance.Enabled = true
        Cursor.SavedMouse = Guard.Mouse
        Cursor.MenuPointer = Cursor.MenuPointer or Guard.Mouse.Position
        Cursor.LatestPointer = Cursor.MenuPointer
        Cursor.Virtual = UserInputService.MouseEnabled and not IsMobile
        UserInputService.MouseBehavior = Cursor.Virtual and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = false
        local WalkingKeys = {
            [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true,
            [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true,
            [Enum.KeyCode.Up] = true, [Enum.KeyCode.Down] = true,
            [Enum.KeyCode.Left] = true, [Enum.KeyCode.Right] = true,
            [Enum.KeyCode.Thumbstick1] = true,
            [Enum.KeyCode.LeftShift] = true, [Enum.KeyCode.RightShift] = true
        }
        local PointerTypes = {
            [Enum.UserInputType.MouseButton1] = true,
            [Enum.UserInputType.MouseButton2] = true,
            [Enum.UserInputType.MouseButton3] = true,
            [Enum.UserInputType.Touch] = true
        }
        local BlockedPresses = { }
        local function Sink(_, State, Input)
            if not Guard.Active then return Enum.ContextActionResult.Pass end
            if Input and Input.UserInputType == Enum.UserInputType.MouseWheel then
                return Enum.ContextActionResult.Sink
            end
            if Input and PointerTypes[Input.UserInputType] then
                local Key = Input.UserInputType == Enum.UserInputType.Touch and Input or Input.UserInputType
                if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
                    if not BlockedPresses[Key] then return Enum.ContextActionResult.Pass end
                    BlockedPresses[Key] = nil
                    return Enum.ContextActionResult.Sink
                end
                if State == Enum.UserInputState.Begin then BlockedPresses[Key] = true end
                return Enum.ContextActionResult.Sink
            end
            if Input and WalkingKeys[Input.KeyCode] then return Enum.ContextActionResult.Pass end
            -- Let previous actions clear their held keys/buttons, even while their
            -- new Begin/Change events remain blocked by the menu.
            if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
                return Enum.ContextActionResult.Pass
            end
            return Guard.Active and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
        end
        local Ok, Failure = pcall(function()
            ContextActionService:BindActionAtPriority(
                Guard.Action, Sink, false, Enum.ContextActionPriority.High.Value + 10000,
                Enum.UserInputType.Keyboard,
                Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2,
                Enum.UserInputType.MouseButton3, Enum.UserInputType.MouseWheel, Enum.UserInputType.MouseMovement,
                Enum.UserInputType.Touch
            )
        end)
        Guard.ActionBound = Ok
        Guard.LastError = not Ok and tostring(Failure) or nil
        Library.CursorSupport:Update()
    end

    do
        local Probe = Library:Create("Frame", {
            Parent = Library.Holder.Instance,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(1, 1),
            BorderSizePixel = 0
        })

        Library:Defer(function()
            if Probe.Instance and Probe.Instance.Parent then
                GuiInset = -Probe.Instance.AbsolutePosition.Y
                Probe.Instance:Destroy()
            end
        end)
    end

    Library.UIScale = Library:Create("UIScale", {
        Parent = Library.Holder.Instance,
        Scale = 1
    })

    Library.HUDScale = Library:Create("UIScale", { Parent = Library.HUDHolder.Instance, Scale = 1 })
    Library.PopupScale = Library:Create("UIScale", {
        Parent = Library.PopupHolder.Instance,
        Scale = 1
    })
    local function Corner(Object, Radius)
        return Library:Create("UICorner", {
            Parent = Object,
            CornerRadius = UDim.new(0, Radius)
        })
    end

    local function SetRest(Object, Property, Value)
        Object[Property] = Value
        Library:StampResting(Object, Property, Value)
    end

    local function MakeFrame(Params)
        local Frame = Library:Create("Frame", {
            Parent = Params.Parent,
            Position = Params.Pos or UDim2.fromOffset(0, 0),
            Size = Params.Size or UDim2.fromOffset(0, 0),
            AnchorPoint = Params.Anchor or Vector2.new(0, 0),
            BackgroundTransparency = Params.Color and (Params.Alpha or 0) or 1,
            ZIndex = Params.Z or 1,
            ClipsDescendants = Params.Clip or false,
            BorderSizePixel = 0,
            BackgroundColor3 = Params.Color and Library.Theme[Params.Color] or Color3.new(1, 1, 1)
        })

        if Params.OutlineFree then Frame.Instance:SetAttribute("NemesisNoOutline", true) end
        if Params.PreservePalette then
            Frame.Instance:SetAttribute("NemesisPreservePalette", true)
        end

        if Params.Color then
            Frame:AddToTheme({ BackgroundColor3 = Params.Color })
        end

        if Params.Raw then
            Frame.Instance.BackgroundColor3 = Params.Raw
            Frame.Instance.BackgroundTransparency = Params.Alpha or 0
            Library:SetBaseline(Frame.Instance, "BackgroundTransparency", Params.Alpha or 0)
        end

        if Params.Round then
            Corner(Frame.Instance, Params.Round)
        end

        if Params.Stroke and not Params.OutlineFree then
            Frame.Stroke = Library:Create("UIStroke", {
                Parent = Frame.Instance,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                LineJoinMode = Enum.LineJoinMode.Round,
                Thickness = Params.StrokeThickness or 1,
                Transparency = Params.StrokeTransparency or 0.45,
                Color = Library.Theme[Params.Stroke]
            }):AddToTheme({ Color = Params.Stroke })
        end

        return Frame
    end

    local function MakeText(Params)
        return Library:Create("TextLabel", {
            Parent = Params.Parent,
            FontFace = Params.Bold and UiFontBold or UiFont,
            Text = Params.Text or "",
            TextSize = Params.TextSize or 15,
            TextColor3 = Library.Theme[Params.Color or "Text"],
            BackgroundTransparency = 1,
            Position = Params.Pos or UDim2.fromOffset(0, 0),
            Size = Params.Size or UDim2.fromOffset(0, 0),
            AnchorPoint = Params.Anchor or Vector2.new(0, 0),
            TextXAlignment = Params.Align or Enum.TextXAlignment.Left,
            TextTruncate = Params.Truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
            TextWrapped = Params.Wrap or false,
            ZIndex = Params.Z or 1,
            BorderSizePixel = 0
        }):AddToTheme({ TextColor3 = Params.Color or "Text" })
    end

    local function MakeImage(Params)
        local Tone = Params.Icon == "search" and "Search" or (Params.Icon == "settings" and "Gear" or nil)
        local Raw = Tone and Menu[Tone] or Params.Raw

        local Image = Library:Create("ImageLabel", {
            Parent = Params.Parent,
            BackgroundTransparency = 1,
            ImageColor3 = Raw or Library.Theme[Params.Color or "DimIcon"],
            Position = Params.Pos or UDim2.fromOffset(0, 0),
            Size = Params.Size or UDim2.fromOffset(16, 16),
            AnchorPoint = Params.Anchor or Vector2.new(0, 0),
            ScaleType = Params.Fit and Enum.ScaleType.Fit or Enum.ScaleType.Stretch,
            ZIndex = Params.Z or 1,
            BorderSizePixel = 0
        })

        if not Raw then
            Image:AddToTheme({ ImageColor3 = Params.Color or "DimIcon" })
        end

        if Tone then Menu.Watch(Tone, Image.Instance, "ImageColor3") end
        ApplyIcon(Image.Instance, Params.Icon)
        return Image
    end

    local function MakeButton(Params)
        return Library:Create("TextButton", {
            Parent = Params.Parent,
            Text = "",
            AutoButtonColor = false,
            BackgroundTransparency = 1,
            Position = Params.Pos or UDim2.fromOffset(0, 0),
            Size = Params.Size or UDim2.new(1, 0, 1, 0),
            AnchorPoint = Params.Anchor or Vector2.new(0, 0),
            ZIndex = Params.Z or 5,
            BorderSizePixel = 0
        })
    end

    local function MakeInput(Params)
        local Input = Library:Create("TextBox", {
            Parent = Params.Parent,
            FontFace = UiFont,
            TextColor3 = Library.Theme.Text,
            PlaceholderColor3 = Library.Theme.DimText,
            PlaceholderText = Params.Placeholder or "",
            Text = Params.Text or "",
            TextSize = Params.TextSize or 15,
            ClearTextOnFocus = false,
            TextTruncate = Params.Truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
            CursorPosition = -1,
            BackgroundTransparency = 1,
            Position = Params.Pos or UDim2.fromOffset(0, 0),
            Size = Params.Size or UDim2.new(1, 0, 1, 0),
            TextXAlignment = Params.Align or Enum.TextXAlignment.Left,
            AnchorPoint = Params.Anchor or Vector2.new(0, 0),
            ZIndex = Params.Z or 6,
            BorderSizePixel = 0
        }):AddToTheme({
            TextColor3 = "Text",
            PlaceholderColor3 = "DimText"
        })

        local FocusLine = MakeFrame({
            Parent = Input.Instance, Anchor = Vector2.new(0, 1), Pos = UDim2.fromScale(0, 1),
            Size = UDim2.new(1, 0, 0, 1), Raw = Menu.Edge, Z = (Params.Z or 6) + 1
        })
        Menu.Watch("Edge", FocusLine.Instance, "BackgroundColor3")
        Input.FocusLine = FocusLine
        FocusLine.Instance.Visible = false
        Input:Connect("Focused", function()
            if Params.Truncate then Input.Instance.TextTruncate = Enum.TextTruncate.None end
            FocusLine.Instance.Visible = true
        end)
        Input:Connect("FocusLost", function()
            if Params.Truncate then Input.Instance.TextTruncate = Enum.TextTruncate.AtEnd end
            FocusLine.Instance.Visible = false
        end)
        if IsMobile then
            local Focus = MakeButton({
                Parent = Params.Parent,
                Pos = Params.Pos,
                Size = Params.Size or UDim2.new(1, 0, 1, 0),
                Z = (Params.Z or 6) + 2,
                Anchor = Params.Anchor or Vector2.new(0, 0)
            })

            local function RefreshFocusTarget()
                Focus.Instance.Position = Input.Instance.Position
                Focus.Instance.Size = Input.Instance.Size
                Focus.Instance.AnchorPoint = Input.Instance.AnchorPoint
            end
            Library:Connect(Input.Instance:GetPropertyChangedSignal("Position"), RefreshFocusTarget)
            Library:Connect(Input.Instance:GetPropertyChangedSignal("Size"), RefreshFocusTarget)
            Library:Connect(Input.Instance:GetPropertyChangedSignal("AnchorPoint"), RefreshFocusTarget)
            RefreshFocusTarget()
            Focus:Connect("MouseButton1Down", function()
                Input.Instance:CaptureFocus()
            end)
        end

        return Input
    end

    local function MakeShadow(Parent, Color, Spread, Blur, Transparency, TextGlow)
        local Ok, Shadow = pcall(function()
            local S = Instance.new("UIShadow")
            S.Name = GenerateSafeName()
            S.Color = Color
            if TextGlow then
                S.Mode = Enum.ApplyShadowMode.Text
                S.Offset = UDim2.fromOffset(0, 0)
            else
                S.Spread = Spread
            end
            S.BlurRadius = Blur
            S.Transparency = Transparency
            S.Parent = Parent
            return S
        end)

        if Ok and Shadow then
            Library:SetBaseline(Shadow, "Transparency", Transparency)
            return Shadow
        end

        return nil
    end

    local function MakeAccentShadow(Parent, Spread, Blur, Transparency)
        local Shadow = MakeShadow(Parent, Library.Theme.Accent, Spread, Blur, Transparency)

        if Shadow then
            table.insert(Library.AccentShadows, Shadow)
        end

        return Shadow
    end

    Library.DimCount = 0
    Library.Dims = { }

    for Index = 1, 3 do
        local Dim = Library:Create("Frame", {
            Parent = Library.UnusedHolder.Instance,
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
            Visible = false,
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            ZIndex = Index == 3 and 28 or 15,
            BorderSizePixel = 0
        })

        Corner(Dim.Instance, 10)
        Library.Dims[Index] = Dim
    end

    Library.Dim = Library.Dims[1]

    Library.SetDim = function(Self, Bool)
        Library.DimCount = math.max(0, Library.DimCount + (Bool and 1 or -1))

        local Window = Library.Windows[1]
        if not Window then return end

        local Info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        local Shown = Library.DimCount > 0
        local Target = Shown and 0.55 or 1

        local Hosts = {
            Window.Items.Main.Instance,
            false, -- The main overlay already covers the sidebar.
            Window.Items.SubBar.Instance
        }

        for Index, Dim in Library.Dims do
            if not Hosts[Index] then continue end
            Library:StampResting(Dim.Instance, "BackgroundTransparency", Target)

            if Shown then
                Dim.Instance.Parent = Hosts[Index]
                Dim.Instance.Visible = true
            end

            Library:Tween({ BackgroundTransparency = Target }, Info, Dim.Instance)
        end

        if Shown then return end

        Library:Delay(0.28, function()
            if Library.DimCount > 0 then return end

            for _, Dim in Library.Dims do
                Dim.Instance.Visible = false
                Dim.Instance.Parent = Library.UnusedHolder.Instance
            end
        end)
    end

    Library.CloseAllPopups = function(Self)
        for _, Value in Library.OpenFrames do
            if Value.SetOpen then Value:SetOpen(false) end
        end
    end

    local function UpdateScale()
        local Scale = Library.UserScale

        -- Fit the entire frame on short desktop windows as well as phones.
        if Workspace.CurrentCamera then
            local Viewport = Workspace.CurrentCamera.ViewportSize
            if Viewport.X > 0 and Viewport.Y > 0 then
                Scale = math.min(Scale, Viewport.X * 0.96 / Library.WindowWidth,
                    Viewport.Y * 0.96 / Library.WindowHeight)
            end
        end

        local Old = Library.UIScale.Instance.Scale
        local Centers = { }

        for Index, Window in Library.Windows do
            local Root = Window.Items and Window.Items.Root
            if not Root then continue end
            if Window.StopDrag then Window.StopDrag() end

            local Pos = Root.Instance.Position
            local Size = Root.Instance.Size

            Centers[Index] = Vector2.new(
                (Pos.X.Offset + Size.X.Offset / 2) * Old,
                (Pos.Y.Offset + Size.Y.Offset / 2) * Old
            )
        end

        Library.UIScale.Instance.Scale = Scale
        Library.PopupScale.Instance.Scale = Scale
        Library.HUDScale.Instance.Scale = Scale
        Library:RefreshPixelTexts()

        if IsMobile then
            for _, Window in Library.Windows do
                if Window.Center then Window:Center() end
            end

            return
        end

        local Viewport = Workspace.CurrentCamera.ViewportSize

        for Index, Window in Library.Windows do
            local Root = Window.Items and Window.Items.Root
            local Center = Centers[Index]

            if not Root or not Center then continue end

            local Size = Root.Instance.Size
            local HalfX = Size.X.Offset / 2
            local HalfY = Size.Y.Offset / 2
            local LimitX = Viewport.X / Scale
            local LimitY = Viewport.Y / Scale

            local NewX = math.clamp(Center.X / Scale - HalfX, 0, math.max(LimitX - HalfX * 2, 0))
            local NewY = math.clamp(Center.Y / Scale - HalfY, 0, math.max(LimitY - HalfY * 2, 0))

            Root.Instance.Position = UDim2.fromOffset(NewX, NewY)
        end
    end

    Library.SetUIScale = function(Self, Multiplier)
        Multiplier = tonumber(Multiplier)
        if not Multiplier or Multiplier ~= Multiplier then return end
        Library.UserScale = math.clamp(Multiplier, 0.5, 1.5)
        Library:CloseAllPopups()
        UpdateScale()
    end

    UpdateScale()

    Library:Connect(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), function()
        task.wait()
        UpdateScale()
    end)

    local function PointInside(Position, Object)
        local Corner = Object.AbsolutePosition
        local Size = Object.AbsoluteSize

        return Position.X >= Corner.X
        and Position.X <= Corner.X + Size.X
        and Position.Y >= Corner.Y
        and Position.Y <= Corner.Y + Size.Y
    end

    do
        local TouchStart

        Library:Connect(UserInputService.InputBegan, function(Input)
            if Input.UserInputType == Enum.UserInputType.Touch then
                TouchStart = Library:GetPointerPosition(Input)
            end
        end)

        Library:Connect(UserInputService.InputEnded, function(Input)
            if not IsMobile then return end
            if Input.UserInputType ~= Enum.UserInputType.Touch then return end
            if not TouchStart then return end

            local Delta = Library:GetPointerPosition(Input) - TouchStart
            if math.abs(Delta.X) > 12 or math.abs(Delta.Y) > 12 then return end

            local Position = Library:GetPointerPosition(Input)
            if Library.Launcher and Library.Launcher.Claimed[Input] then return end
            local ShieldLevel = 0

            for Panel, Level in Library.TouchShields do
                local Live = Panel:IsDescendantOf(Library.Holder.Instance)
                or Panel:IsDescendantOf(Library.PopupHolder.Instance)

                if Live and PointInside(Position, Panel) then
                    ShieldLevel = math.max(ShieldLevel, Level)
                end
            end

            local Best

            for _, Data in Library.TouchButtons do
                local Object = Data.Instance
                if not Object or not Library.VirtualInput:Layer(Object, Position) then continue end
                if Object.ZIndex < ShieldLevel then continue end

                if not Best or Object.ZIndex >= Best.Instance.ZIndex then
                    Best = Data
                end
            end

            if Best then Best.Fire(Input) end
        end)
    end

    local function AxisFraction(Input, Object, Axis)
        local Base = Object.AbsolutePosition[Axis]
        local Span = Object.AbsoluteSize[Axis]

        if Span == 0 then return 0 end

        return math.clamp((Library:GetPointerPosition(Input)[Axis] - Base) / Span, 0, 1)
    end

    -- Dispatch movement only to grabbed controls, regardless of the number of sliders.
    local ActiveControlDrags = { }
    local function ReleaseControlDrag(Input)
        local Drag = ActiveControlDrags[Input]
        if not Drag then return end
        ActiveControlDrags[Input] = nil
        if Drag.Handlers.OnRelease then Drag.Handlers.OnRelease() end
    end

    Library:Connect(UserInputService.InputChanged, function(Input)
        if next(ActiveControlDrags) == nil then return end
        local MouseMove = Input.UserInputType == Enum.UserInputType.MouseMovement
        for Press, Drag in ActiveControlDrags do
            if not Drag.Hit.Parent then
                ReleaseControlDrag(Press)
            elseif (MouseMove and Press.UserInputType == Enum.UserInputType.MouseButton1)
                or Input == Press then
                Drag.Handlers.OnMove(Input)
            end
        end
    end)
    Library:Connect(UserInputService.InputEnded, ReleaseControlDrag)
    Library:Connect(UserInputService.WindowFocusReleased, function()
        for Input in ActiveControlDrags do ReleaseControlDrag(Input) end
    end)

    local function AttachDrag(Hit, Handlers)
        Hit:Connect("InputBegan", function(Input)
            local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch
            if not IsClick and not IsTouch then return end
            ActiveControlDrags[Input] = { Hit = Hit.Instance, Handlers = Handlers }
            Handlers.OnGrab(Input)
        end)
    end

    local function PlaceBelow(GetAnchor)
        return function(Extra)
            local Anchor = GetAnchor()
            local Scale = Library:GetScreenScale()
            local X = Anchor.AbsolutePosition.X / Scale
            local Y = Anchor.AbsolutePosition.Y + Anchor.AbsoluteSize.Y + GuiInset

            return UDim2.fromOffset(X, Y / Scale + (Extra or 0))
        end
    end

    local function PlaceBeside(GetAnchor)
        return function(Extra)
            local Anchor = GetAnchor()
            local Scale = Library:GetScreenScale()
            local Right = Anchor.AbsolutePosition.X + Anchor.AbsoluteSize.X
            local X = Right / Scale + 8
            local Y = (Anchor.AbsolutePosition.Y + GuiInset) / Scale

            return UDim2.fromOffset(X, Y + (Extra or 0))
        end
    end

    local function RetreatUp(Current)
        return UDim2.fromOffset(Current.X.Offset, Current.Y.Offset - 8)
    end

    local function RetreatLeft(Current)
        return UDim2.fromOffset(Current.X.Offset - 8, Current.Y.Offset)
    end

    -- One outside-press listener, regardless of the number of hidden pickers.
    Library:Connect(UserInputService.InputBegan, function(Input)
        local Kind = Input.UserInputType
        if not next(Library.OpenFrames) or (Kind ~= Enum.UserInputType.MouseButton1
            and Kind ~= Enum.UserInputType.Touch) then return end
        local Point = Library:GetPointerPosition(Input)
        for _, Popup in Library.OpenFrames do
            if Popup.OutsidePress then Popup.OutsidePress(Point) end
        end
    end)

    local function AttachPopup(Config)
        local Popup = Config.Popup
        local Frame = Config.Frame
        local Level = Config.Level
        local Place = Config.Place
        local GetAnchor = Config.GetAnchor
        local From = Config.From or -6
        local To = Config.To or 6
        local Retreat = Config.Retreat or RetreatUp

        local function ScreenPosition(Offset)
            local Position = Place(Offset)
            local Camera = Workspace.CurrentCamera
            if not Camera then return Position end
            local Scale = Library:GetScreenScale()
            local Bounds = Camera.ViewportSize / Scale
            local Size = Frame.Instance.Size
            local X, Y = Position.X.Offset, Position.Y.Offset
            local Width, Height = Size.X.Offset, Size.Y.Offset
            local Anchor = GetAnchor()
            if X + Width > Bounds.X - 4 then
                local Left = Anchor.AbsolutePosition.X / Scale - Width - 6
                if Left >= 4 then X = Left end
            end
            if Y + Height > Bounds.Y - 4 then
                local Above = (Anchor.AbsolutePosition.Y + GuiInset) / Scale - Height - 4
                if Above >= 4 then Y = Above end
            end
            return UDim2.fromOffset(math.clamp(X, 4, math.max(4, Bounds.X - Width - 4)),
                math.clamp(Y, 4, math.max(4, Bounds.Y - Height - 4)))
        end

        local KeepOpen = Config.KeepOpen or function(Value)
            return Value == Popup or Value == Popup.Host
        end

        local Revision = 0
        function Popup:SetOpen(Bool)
            if Popup.IsOpen == Bool then return end
            Revision += 1
            local Token = Revision
            Popup.IsOpen = Bool
            Popup.Debounce = true
            Library.VirtualInput:Block(Frame.Instance, not Bool)

            if Popup.OnState then Popup.OnState(Bool) end

            if Popup.Host and Popup.Host.SetChildDim then
                Popup.Host.SetChildDim(Bool)
            end

            if Bool then
                if Config.OnOpen then Config.OnOpen() end

                Frame.Instance.Parent = Library.PopupHolder.Instance
                Frame.Instance.Position = ScreenPosition(From)
                Frame.Instance.Visible = true
                Library.TouchShields[Frame.Instance] = Level
                Library:SetDim(true)
                Frame:Tween({ Position = ScreenPosition(To) })

                for _, Value in Library.OpenFrames do
                    if not KeepOpen(Value) then
                        Value:SetOpen(false)
                    end
                end

                Library.OpenFrames[Popup] = Popup

                Frame:FadeDescendants(true, function()
                    if Revision == Token then Popup.Debounce = false end
                end)
            else
                Library.TouchShields[Frame.Instance] = nil
                local Focus = UserInputService:GetFocusedTextBox()
                if Focus and Focus:IsDescendantOf(Frame.Instance) then Focus:ReleaseFocus(false) end
                if Config.OnClose then Config.OnClose() end

                Library.OpenFrames[Popup] = nil
                Library:SetDim(false)
                Frame:Tween({ Position = Retreat(Frame.Instance.Position) })

                Frame:FadeDescendants(false, function()
                    if Revision ~= Token or Popup.IsOpen then return end
                    Popup.Debounce = false
                    Frame.Instance.Parent = Library.UnusedHolder.Instance
                end)
            end
        end

        function Popup.OutsidePress(Position)
            if not Popup.IsOpen or (Config.HoldOpen and Config.HoldOpen()) then return end
            if PointInside(Position, Frame.Instance) or PointInside(Position, GetAnchor()) then return end
            Popup:SetOpen(false)
        end

        return Popup
    end

    -- Options use the same square and fill animation as the main toggles.

    local function MakeOptionPopup(GetAnchor, Level, WidthOverride)
        Level = Level or 40

        local Popup = {
            IsOpen = false,
            Debounce = false,
            Order = { },
            Host = nil,
            OnPick = function() end
        }

        local Items = { }
        local RowHeight = 30
        local SearchHeight = 28

        Items.Frame = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(124, 0),
            Raw = Menu.Bar, Alpha = 0.22,
            Round = 5,
            Clip = true,
            Z = Level
        })

        Items.Frame.Stroke = Menu.EdgeStroke(Items.Frame.Instance, "Edge", 1.5)
        Items.Frame.Instance.Visible = false

        Items.SearchHolder = MakeFrame({
            Parent = Items.Frame.Instance,
            Size = UDim2.new(1, 0, 0, SearchHeight),
            Raw = Menu.Black,
            Z = Level + 5
        })

        Items.SearchHolder.Instance.Visible = false

        Items.SearchGlyph = MakeImage({
            Parent = Items.SearchHolder.Instance,
            Icon = "search",
            Pos = UDim2.fromOffset(9, (SearchHeight - 13) / 2),
            Size = UDim2.fromOffset(13, 13),
            Raw = Menu.NavInk,
            Z = Level + 7
        })

        Items.Search = MakeInput({
            Parent = Items.SearchHolder.Instance,
            Placeholder = "Search...",
            Pos = UDim2.fromOffset(27, 0),
            Size = UDim2.new(1, -32, 1, 0),
            TextSize = 14,
            Z = Level + 6
        })

        Items.Search.Instance.FontFace = Menu.FunctionFace
        Items.Search.Instance.TextColor3 = Menu.Ink
        Items.Search:ChangeItemTheme({ TextColor3 = function() return Menu.Ink end })
        local Underline = Items.Search.FocusLine
        Underline.Instance.Parent = Items.SearchHolder.Instance
        Underline.Instance.Position = UDim2.new(0, 6, 1, -2)
        Underline.Instance.Size = UDim2.new(1, -12, 0, 2)
        Underline.Instance.Visible = true
        SetRest(Underline.Instance, "BackgroundTransparency", 0.35)
        local function TintLine(Alpha)
            Underline.Instance.Visible = true
            Library:StampResting(Underline.Instance, "BackgroundTransparency", Alpha)
            Underline:Tween({ BackgroundTransparency = Alpha }, TweenInfo.new(0.12))
        end
        Items.Search:Connect("Focused", function() TintLine(0) end)
        Items.Search:Connect("FocusLost", function() TintLine(0.35) end)

        Items.Scroll = Library:Create("ScrollingFrame", {
            Parent = Items.Frame.Instance,
            BackgroundTransparency = 1,
            ScrollBarThickness = 4,
            ScrollBarImageTransparency = 0.14,
            ScrollBarImageColor3 = Menu.Edge,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Right,
            ScrollingEnabled = true,
            ClipsDescendants = true,
            Selectable = false,
            Active = true,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            ZIndex = Level + 4,
            BorderSizePixel = 0
        })

        Menu.Watch("Edge", Items.Scroll.Instance, "ScrollBarImageColor3")
        Library:Create("UIListLayout", {
            Parent = Items.Scroll.Instance,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 3)
        })

        Library:Create("UIPadding", {
            Parent = Items.Scroll.Instance,
            PaddingTop = UDim.new(0, 4),
            PaddingBottom = UDim.new(0, 4),
            PaddingLeft = UDim.new(0, 4),
            PaddingRight = UDim.new(0, 8)
        })

        Popup.Items = Items

        local function ApplySearch(Query)
            Query = string.lower(Query)
            Items.Scroll.Instance.CanvasPosition = Vector2.zero

            for _, Data in Popup.Order do
                local Match = Query == ""
                or string.find(string.lower(Data.Name), Query, 1, true) ~= nil

                Data.Row.Instance.Visible = Match
            end
        end

        Library:Connect(Items.Search.Instance:GetPropertyChangedSignal("Text"), function()
            ApplySearch(Items.Search.Instance.Text)
        end)

        function Popup:AddRow(Text)
            local Row = MakeFrame({ Parent = Items.Scroll.Instance, Size = UDim2.new(1, 0, 0, RowHeight - 3),
                Raw = Menu.Selected, Alpha = 1, Round = 4, Z = Level + 5 })
            local Square = MakeFrame({ Parent = Row.Instance, Pos = UDim2.new(0, 6, 0.5, 0),
                Anchor = Vector2.new(0, 0.5), Size = UDim2.fromOffset(14, 14),
                Raw = Menu.Paper, Alpha = 1, Round = 3, Z = Level + 6 })
            Square.Stroke = Menu.EdgeStroke(Square.Instance, Menu.Black, 2)
            local Label = Menu.Text(Row.Instance, Text, Menu.FieldTextSize, Menu.Ink, UDim2.fromOffset(27, 0),
                UDim2.new(1, -30, 1, 0), Level + 6, Menu.FunctionFace, Enum.TextXAlignment.Left)
            local Hit = MakeButton({ Parent = Row.Instance, Z = Level + 7 })
            local Data = { Name = Text, Selected = false, Row = Row, Label = Label, Hit = Hit, Square = Square }
            function Data:Set(Active, Instant)
                self.Selected = Active
                local Fill = Active and 0 or 1
                Library:StampResting(Square.Instance, "BackgroundTransparency", Fill)
                if Popup.IsOpen and not Instant then
                    Square:Tween({ BackgroundTransparency = Fill }, TweenInfo.new(0.12, Enum.EasingStyle.Sine))
                elseif Popup.IsOpen or not Popup.Debounce then
                    Square.Instance.BackgroundTransparency = Fill
                end
            end
            local function Hover(Inside)
                if not Popup.IsOpen then return end
                local Back = Inside and 0.88 or 1
                Library:StampResting(Row.Instance, "BackgroundTransparency", Back)
                Row:Tween({ BackgroundTransparency = Back }, TweenInfo.new(0.12))
            end
            Hit:OnHover(function() Hover(true) end, function() Hover(false) end)
            Hit:Connect("Activated", function()
                if Popup.IsOpen and Row.Instance.Visible then Popup.OnPick(Data) end
            end)
            table.insert(Popup.Order, Data)
            return Data
        end

        function Popup:Clear()
            for _, Data in Popup.Order do
                Data.Row.Instance:Destroy()
            end

            Popup.Order = { }
        end

        return AttachPopup({
            Popup = Popup,
            Frame = Items.Frame,
            Level = Level,
            GetAnchor = GetAnchor,
            Place = PlaceBelow(GetAnchor),
            OnOpen = function()
                local Anchor = GetAnchor()
                local Scale = Library:GetScreenScale()
                local ShowSearch = #Popup.Order > 8
                local Width = WidthOverride or math.max(120, math.round(Anchor.AbsoluteSize.X / Scale))
                local ListHeight = math.min(#Popup.Order, 5) * RowHeight + 5

                Items.Scroll.Instance.CanvasPosition = Vector2.zero
                Items.Search.Instance.Text = ""
                ApplySearch("")

                Items.SearchHolder.Instance.Visible = ShowSearch

                if ShowSearch then
                    Items.Scroll.Instance.Position = UDim2.fromOffset(0, SearchHeight)
                    Items.Scroll.Instance.Size = UDim2.new(1, 0, 1, -SearchHeight)
                    Items.Frame.Instance.Size = UDim2.fromOffset(Width, ListHeight + SearchHeight)
                else
                    Items.Scroll.Instance.Position = UDim2.fromOffset(0, 0)
                    Items.Scroll.Instance.Size = UDim2.new(1, 0, 1, 0)
                    Items.Frame.Instance.Size = UDim2.fromOffset(Width, ListHeight)
                end
            end,
            OnClose = function()
                -- Keep filtering stable until the list disappears. Reset the query on the next open.
                for _, Data in Popup.Order do
                    Library:StampResting(Data.Row.Instance, "BackgroundTransparency", 1)
                end
            end
        })
    end

    local function MakeSwatch(Parent, RightOffset, Default, Z)
        local Swatch = { }
        local Base = Z or 3

        -- Keep the original layout and click target, with no tinted backing.
        Swatch.Halo = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, RightOffset, 0.5, 0),
            Size = UDim2.fromOffset(20, 20),
            Z = Base
        })

        Swatch.Core = MakeFrame({
            Parent = Swatch.Halo.Instance,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(16, 16),
            Raw = Default,
            Round = 3,
            Z = Base + 1
        })
        Swatch.Rim = Menu.EdgeStroke(Swatch.Core.Instance, Menu.Black, 2)
        -- Restrict the reflection to the top edge so the center shows the exact color.
        Swatch.Glint = MakeFrame({
            Parent = Swatch.Core.Instance,
            Anchor = Vector2.new(0.5, 0),
            Pos = UDim2.new(0.5, 0, 0, 1),
            Size = UDim2.fromOffset(12, 1),
            Raw = Color3.new(1, 1, 1), Alpha = 0.55,
            Z = Base + 2
        })
        Library:Create("UIGradient", {
            Parent = Swatch.Glint.Instance,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.32, 0),
                NumberSequenceKeypoint.new(1, 1)
            })
        })
        Swatch.Hit = MakeButton({ Parent = Swatch.Halo.Instance, Z = Base + 3 })

        function Swatch:SetColor(Color, Alpha)
            Alpha = Alpha or 0
            self.Core.Instance.BackgroundColor3 = Color
            SetRest(self.Core.Instance, "BackgroundTransparency", Alpha)
            SetRest(self.Glint.Instance, "BackgroundTransparency", 0.55 + 0.45 * Alpha)
        end

        function Swatch:BindPicker(Picker)
            local Hovered = false
            local Info = TweenInfo.new(0.13, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
            local function Refresh()
                local Color = Picker.IsOpen and Menu.Ink or (Hovered and Menu.NavInk or Menu.Black)
                self.Rim:Tween({ Color = Color }, Info)
            end
            Picker.OnState = Refresh
            self.Hit:OnHover(function() Hovered = true Refresh() end,
                function() Hovered = false Refresh() end)
            self.Hit:Connect("MouseButton1Down", function()
                Picker:SetOpen(not Picker.IsOpen)
            end)
        end
        return Swatch
    end

    local function MakeColorPopup(GetAnchor, Title, Default, DefaultAlpha, OnChanged)
        local Picker = {
            Hue = 0,
            Saturation = 0,
            Value = 1,
            Transparency = DefaultAlpha or 0,
            Color = Color3.new(1, 1, 1),
            IsOpen = false,
            Debounce = false
        }

        local Items = { Inputs = {}, Tabs = {}, Captions = {} }
        Picker.Items, Picker.Format = Items, "HEX"
        local Level, Pad, Width = 120, 12, 186
        local PanelW = Width + 2 * Pad
        local Face = Font.fromEnum(Enum.Font.SourceSansSemibold)
        local White = Color3.new(1, 1, 1)
        Items.Window = MakeFrame({
            Parent = Library.UnusedHolder.Instance, Size = UDim2.fromOffset(PanelW, 312),
            Raw = Menu.Bar, Round = 5, Z = Level
        })
        local Panel = Items.Window.Instance
        Items.Window.Stroke = Menu.EdgeStroke(Panel, "Edge", 2)
        Panel.Visible = false

        local Header = MakeFrame({ Parent = Panel, Raw = Menu.Black, Size = UDim2.new(1, 0, 0, 28),
            Round = 4, Z = Level + 1 })
        local Rule = MakeFrame({ Parent = Panel, Raw = Menu.Edge, Pos = UDim2.fromOffset(0, 27),
            Size = UDim2.new(1, 0, 0, 1), Z = Level + 2 })
        Menu.Watch("Edge", Rule.Instance, "BackgroundColor3")
        Items.Preview = MakeFrame({ Parent = Header.Instance, Pos = UDim2.fromOffset(Pad, 7),
            Size = UDim2.fromOffset(14, 14), Raw = White, Round = 3, Z = Level + 2 })
        Items.Title = Menu.Text(Header.Instance, Title or "Color", 16, Menu.Ink, UDim2.fromOffset(34, 0),
            UDim2.new(1, -65, 1, 0), Level + 2, Menu.Round, Enum.TextXAlignment.Left)
        Items.Close = MakeButton({ Parent = Header.Instance, Pos = UDim2.new(1, -30, 0, 0),
            Size = UDim2.fromOffset(30, 27), Z = Level + 3 })
        Menu.Text(Items.Close.Instance, "×", 22, Menu.Paper, UDim2.fromOffset(0, -1),
            UDim2.fromScale(1, 1), Level + 4, Face)
        Items.Close:Connect("Activated", function() Picker:SetOpen(false) end)

        Items.Field = Library:Create("ImageButton", {
            Parent = Panel, AutoButtonColor = false, BackgroundColor3 = White,
            Position = UDim2.fromOffset(Pad, 39), Size = UDim2.fromOffset(Width, 128),
            ZIndex = Level + 1, BorderSizePixel = 0
        })
        Corner(Items.Field.Instance, 4)
        Menu.EdgeStroke(Items.Field.Instance, Menu.Black, 1)
        local function Overlay(Color, Rotation, From, To, Z)
            local Layer = MakeFrame({ Parent = Items.Field.Instance, Raw = Color,
                Size = UDim2.fromScale(1, 1), Round = 4, Z = Z })
            Library:Create("UIGradient", { Parent = Layer.Instance, Rotation = Rotation,
                Transparency = NumberSequence.new(From, To) })
            return Layer
        end
        Items.Tint = Overlay(White, 0, 0, 1, Level + 2)
        Items.Shade = Overlay(Color3.new(0, 0, 0), 90, 1, 0, Level + 3)

        -- The selected pixel stays visible through the double-outline sight.
        local Center = Vector2.new(0.5, 0.5)
        Items.FieldCursor = MakeFrame({ Parent = Items.Field.Instance, Anchor = Center,
            Size = UDim2.fromOffset(13, 13), Round = 3, Z = Level + 4 })
        Menu.EdgeStroke(Items.FieldCursor.Instance, Menu.Black, 2)
        local Inner = MakeFrame({ Parent = Items.FieldCursor.Instance, Anchor = Center,
            Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(9, 9), Round = 2, Z = Level + 5 })
        Menu.EdgeStroke(Inner.Instance, Menu.Ink, 2)

        -- Narrow handles and a full-height hit target for touch and virtual input.
        local function MakeBar(Y)
            local Hit = MakeButton({ Parent = Panel, Pos = UDim2.fromOffset(Pad, Y - 12),
                Size = UDim2.fromOffset(Width, 24), Z = Level + 1 })
            local Track = MakeFrame({ Parent = Hit.Instance, Pos = UDim2.fromOffset(0, 8),
                Size = UDim2.fromOffset(Width, 8), Raw = Menu.Black, Round = 3, Z = Level + 2 })
            local Strip = MakeFrame({ Parent = Track.Instance, Size = UDim2.fromScale(1, 1),
                Raw = White, Round = 3, Z = Level + 4 })
            local Thumb = MakeFrame({ Parent = Hit.Instance, Anchor = Center, Size = UDim2.fromOffset(6, 15),
                Raw = Menu.Paper, Round = 2, Z = Level + 5 })
            Menu.EdgeStroke(Thumb.Instance, Menu.Black, 2)
            return Hit, Thumb, Strip.Instance, Track.Instance
        end
        local HueStrip, AlphaStrip, AlphaTrack
        Items.HueBar, Items.HueCursor, HueStrip = MakeBar(181)
        local Spectrum = {}
        for Index = 0, 6 do
            Spectrum[Index + 1] = ColorSequenceKeypoint.new(Index / 6, Color3.fromHSV(Index / 6, 1, 1))
        end
        Library:Create("UIGradient", { Parent = HueStrip, Color = ColorSequence.new(Spectrum) })
        Menu.Text(Panel, "Transparency", 15, Menu.NavInk, UDim2.fromOffset(Pad, 192),
            UDim2.fromOffset(126, 18), Level + 1, Face, Enum.TextXAlignment.Left)
        Items.AlphaValue = Menu.Text(Panel, "0%", 15, Menu.Ink, UDim2.fromOffset(Pad + 126, 192),
            UDim2.fromOffset(60, 18), Level + 1, Face, Enum.TextXAlignment.Right)
        Items.AlphaBar, Items.AlphaCursor, AlphaStrip, AlphaTrack = MakeBar(222)

        -- A small checker behind the transparency ramp, using only native gradients.
        local Light, Dark = Color3.fromRGB(166, 166, 172), Color3.fromRGB(84, 84, 92)
        local Stops = { ColorSequenceKeypoint.new(0, Light) }
        for Index = 1, 9 do
            table.insert(Stops, ColorSequenceKeypoint.new(Index / 10 - 0.001, Light))
            table.insert(Stops, ColorSequenceKeypoint.new(Index / 10 + 0.001, Dark))
            Light, Dark = Dark, Light
        end
        table.insert(Stops, ColorSequenceKeypoint.new(1, Light))
        local Checks = ColorSequence.new(Stops)
        for Row = 0, 1 do
            for Col = 0, 3 do
                local Tile = MakeFrame({ Parent = AlphaTrack, Pos = UDim2.fromScale(Col / 4, Row / 2),
                    Size = UDim2.fromScale(0.25, 0.5), Raw = White, Z = Level + 3 })
                Library:Create("UIGradient", { Parent = Tile.Instance, Color = Checks, Rotation = Row * 180 })
            end
        end
        Library:Create("UIGradient", { Parent = AlphaStrip, Transparency = NumberSequence.new(0, 1) })

        local Formats = { "HEX", "RGB", "HSV" }
        local Switch = MakeFrame({ Parent = Panel, Raw = Menu.Black, Pos = UDim2.fromOffset(Pad, 239),
            Size = UDim2.fromOffset(Width, 28), Round = 7, Z = Level + 1 })
        Items.Indicator = MakeFrame({ Parent = Switch.Instance, Pos = UDim2.fromOffset(2, 2),
            Size = UDim2.new(1 / 3, -4, 1, -4), Raw = Menu.Selected, Round = 5, Z = Level + 2 })
        Menu.Watch("Selected", Items.Indicator.Instance, "BackgroundColor3")
        for Index, Name in Formats do
            local Tab = MakeButton({ Parent = Switch.Instance, Pos = UDim2.fromScale((Index - 1) / 3, 0),
                Size = UDim2.fromScale(1 / 3, 1), Z = Level + 3 })
            Menu.Text(Tab.Instance, Name, 15, Menu.Ink, UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1),
                Level + 4, Face)
            Items.Tabs[Name] = Tab
            Tab:Connect("Activated", function() Picker:SetFormat(Name) end)
        end
        local function MakeEntry(Parent, X, W, Inset)
            local Box = MakeFrame({ Parent = Parent, Pos = UDim2.fromOffset(X, 0), Raw = Menu.Black,
                Size = UDim2.fromOffset(W, 28), Round = 5, Clip = true, Z = Level + 2 })
            local Input = MakeInput({ Parent = Box.Instance, Pos = UDim2.fromOffset(Inset, 0),
                Size = UDim2.new(1, -Inset - 2, 1, 0), TextSize = 15, Truncate = true,
                Align = Enum.TextXAlignment.Center, Z = Level + 3 })
            Input.Instance.FontFace = Face
            Input:ChangeItemTheme({ TextColor3 = function() return Menu.Ink end })
            Input.Instance.TextColor3 = Menu.Ink
            return Input, Box
        end
        Items.Hex = MakeFrame({ Parent = Panel, Pos = UDim2.fromOffset(Pad, 273),
            Size = UDim2.fromOffset(Width, 28), Z = Level + 1 })
        Items.HexInput = MakeEntry(Items.Hex.Instance, 0, Width, 2)
        Items.HexInput.Instance.FontFace = Menu.Code
        Items.Channels = MakeFrame({ Parent = Panel, Pos = UDim2.fromOffset(Pad, 273),
            Size = UDim2.fromOffset(Width, 28), Z = Level + 1 })
        Items.Channels.Instance.Visible = false
        for Index = 1, 3 do
            local Input, Box = MakeEntry(Items.Channels.Instance, (Index - 1) * 64, 58, 15)
            Items.Inputs[Index] = Input
            Items.Captions[Index] = Menu.Text(Box.Instance, "", 13, Menu.NavInk, UDim2.fromOffset(2, 0),
                UDim2.fromOffset(14, 28), Level + 3, Face)
        end

        local Editing, Grabbing
        local function Channel(Index)
            if Picker.Format == "RGB" then
                local C = Picker.Color
                return math.round((Index == 1 and C.R or Index == 2 and C.G or C.B) * 255)
            end
            if Index == 1 then return math.round(Picker.Hue * 360) end
            return math.round((Index == 2 and Picker.Saturation or Picker.Value) * 100)
        end

        local function DrawInputs()
            if Picker.Format == "HEX" then
                if not Editing then Items.HexInput.Instance.Text = "#" .. string.upper(Picker.Color:ToHex()) end
                return
            end
            for Index, Input in Items.Inputs do
                if not Editing or Editing.Input ~= Input then
                    local Unit = Picker.Format == "HSV" and (Index == 1 and "°" or "%") or ""
                    Input.Instance.Text = tostring(Channel(Index)) .. Unit
                end
            end
        end

        local function Draw()
            Items.Preview.Instance.BackgroundColor3 = Picker.Color
            Items.AlphaValue.Instance.Text = tostring(math.round(Picker.Transparency * 100)) .. "%"
            AlphaStrip.BackgroundColor3 = Picker.Color
            Items.Field.Instance.BackgroundColor3 = Color3.fromHSV(Picker.Hue, 1, 1)
            Items.FieldCursor.Instance.Position = UDim2.fromScale(Picker.Saturation, 1 - Picker.Value)
            Items.HueCursor.Instance.Position = UDim2.fromScale(Picker.Hue, 0.5)
            Items.AlphaCursor.Instance.Position = UDim2.fromScale(Picker.Transparency, 0.5)
            DrawInputs()
        end

        local function Refresh(Silent)
            Picker.Color = Color3.fromHSV(Picker.Hue, Picker.Saturation, Picker.Value)
            Draw()
            if not Silent then Library:SafeCall(OnChanged, Picker.Color, Picker.Transparency) end
        end

        function Picker:Set(Color, Alpha, Silent)
            if type(Color) == "table" then
                Color = Color3.fromRGB(Color[1], Color[2], Color[3])
            elseif type(Color) == "string" then
                Color = Color3.fromHex(Color)
            end
            self.Hue, self.Saturation, self.Value = Color:ToHSV()
            if Alpha ~= nil then
                assert(type(Alpha) == "number" and Alpha == Alpha, "colorpicker.invalid_transparency")
                self.Transparency = math.clamp(Alpha, 0, 1)
            end
            Refresh(Silent)
        end

        -- The numeric display is rounded. Never round-trip untouched channels
        -- through that display, especially when switching formats or editing gray.
        local function Commit(Cancelled)
            local Edit = Editing
            if not Edit then return end
            Editing = nil
            local Text = Edit.Input.Instance.Text:match("^%s*(.-)%s*$")
            if Cancelled or Text == Edit.Original then DrawInputs() return end
            if Edit.Index == 0 then
                local Digits = Text:match("^#?(%x+)$")
                if Digits and #Digits == 3 then Digits = Digits:gsub(".", "%0%0") end
                if Digits and #Digits == 6 then
                    Picker:Set(Color3.fromHex(Digits))
                else
                    DrawInputs()
                end
                return
            end
            local Index = Edit.Index
            if Picker.Format == "HSV" then
                Text = Text:gsub(Index == 1 and "°$" or "%%$", "")
            end
            local Number = tonumber((Text:gsub(",", ".")))
            if not Number or Number ~= Number or math.abs(Number) == math.huge then DrawInputs() return end
            if Picker.Format == "RGB" then
                local C = Picker.Color
                local V = math.clamp(math.round(Number), 0, 255) / 255
                Picker:Set(Color3.new(Index == 1 and V or C.R, Index == 2 and V or C.G, Index == 3 and V or C.B))
            else
                if Index == 1 then Picker.Hue = math.clamp(Number / 360, 0, 1)
                elseif Index == 2 then Picker.Saturation = math.clamp(Number / 100, 0, 1)
                else Picker.Value = math.clamp(Number / 100, 0, 1) end
                Refresh()
            end
        end
        local function EndEdit()
            if not Editing then return end
            local Object = Editing.Input.Instance
            Commit(false)
            if Object:IsFocused() then Object:ReleaseFocus(false) end
        end
        local function BindInput(Input, Index)
            local Object = Input.Instance
            Input:Connect("Focused", function()
                if Editing then Commit(false) end
                local Raw = Index == 0 and Object.Text or tostring(Channel(Index))
                Editing = { Input = Input, Index = Index, Original = Raw }
                Object.Text = Raw
                Object.CursorPosition, Object.SelectionStart = #Raw + 1, 1
            end)
            Input:Connect("InputBegan", function(Event)
                if Event.KeyCode == Enum.KeyCode.Escape and Editing and Editing.Input == Input then
                    Commit(true)
                    Object:ReleaseFocus(false)
                end
            end)
            Input:Connect("FocusLost", function(_, Event)
                if Editing and Editing.Input == Input then Commit(Event and Event.KeyCode == Enum.KeyCode.Escape) end
            end)
        end
        BindInput(Items.HexInput, 0)
        for Index, Input in Items.Inputs do BindInput(Input, Index) end

        function Picker:SetFormat(Name)
            local Index = table.find(Formats, Name)
            if not Index or Name == self.Format then return end
            EndEdit()
            self.Format = Name
            Items.Hex.Instance.Visible = Name == "HEX"
            Items.Channels.Instance.Visible = Name ~= "HEX"
            if Name ~= "HEX" then
                for I, Label in Items.Captions do Label.Instance.Text = Name:sub(I, I) end
            end
            DrawInputs()
            local Target = UDim2.new((Index - 1) / 3, 2, 0, 2)
            if self.FormatMotion then self.FormatMotion:Cancel() end
            if self.IsOpen then
                self.FormatMotion = Items.Indicator:Tween({ Position = Target },
                    TweenInfo.new(0.16, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out))
            else
                Items.Indicator.Instance.Position = Target
            end
        end

        local function Slide(Input)
            if not Picker.IsOpen then return end
            if Grabbing == "Field" then
                Picker.Saturation = AxisFraction(Input, Items.Field.Instance, "X")
                Picker.Value = 1 - AxisFraction(Input, Items.Field.Instance, "Y")
            elseif Grabbing == "Hue" then
                Picker.Hue = AxisFraction(Input, Items.HueBar.Instance, "X")
            elseif Grabbing == "Alpha" then
                Picker.Transparency = AxisFraction(Input, Items.AlphaBar.Instance, "X")
            else return end
            Refresh()
        end
        local function Grabber(Item, Mode)
            AttachDrag(Item, {
                OnGrab = function(Input) EndEdit() Grabbing = Mode Slide(Input) end,
                OnMove = function(Input) if Grabbing == Mode then Slide(Input) end end,
                OnRelease = function() if Grabbing == Mode then Grabbing = nil end end
            })
        end
        Grabber(Items.Field, "Field")
        Grabber(Items.HueBar, "Hue")
        Grabber(Items.AlphaBar, "Alpha")

        AttachPopup({
            Popup = Picker, Frame = Items.Window, Level = Level,
            GetAnchor = GetAnchor, Place = PlaceBeside(GetAnchor),
            OnClose = function() Grabbing = nil EndEdit() end
        })

        Picker:Set(Default or Library.Theme.Accent, Picker.Transparency)
        return Picker
    end

    local function KeyName(Key)
        if not Key then return "None" end

        local Text = tostring(Key)
        Text = string.gsub(Text, "Enum.KeyCode.", "")
        Text = string.gsub(Text, "Enum.UserInputType.", "")

        return Text
    end

    Menu.ShortKeys = {
        LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift",
        RightShift = "RShift", LeftAlt = "LAlt", RightAlt = "RAlt",
        MouseButton1 = "M1", MouseButton2 = "M2", MouseButton3 = "M3", None = "-"
    }

    local function ParseKey(Value)
        if type(Value) ~= "string" or Value == "None" then
            return nil
        end

        local Name = string.gsub(Value, "Enum.KeyCode.", "")
        Name = string.gsub(Name, "Enum.UserInputType.", "")

        local Ok, Key = pcall(function()
            if Name:match("^MouseButton[123]$") then return Enum.UserInputType[Name] end
            return Enum.KeyCode[Name]
        end)

        if Ok and Key then return Key end

        return nil
    end

    -- One owner per key. Both menu editors mirror Library.MenuKeybind.
    do
        local Hotkeys = { Overrides = {}, Owned = {} }
        Menu.Hotkeys = Hotkeys
        Library.Flags.UIKeyOverrides = {}
        Library.AutoSaveVisualFlags.UIKeyOverrides = true

        local function OwnerName(Owner)
            return Owner == Library and "Open Menu" or Owner.Name
        end
        local function OwnerId(Owner)
            return Owner == Library and "@menu" or Owner.Flag
        end
        local function Alive(Owner)
            return Owner == Library or (Owner.SourceInstance and Owner.SourceInstance.Parent ~= nil)
        end
        local function Keyboard(Key)
            return Key and Key ~= Enum.KeyCode.Unknown and Key ~= Enum.KeyCode.Escape
                and Key ~= Enum.KeyCode.Backspace and tostring(Key):match("^Enum%.KeyCode%.") ~= nil
        end
        local function Conflict(Owner, Key)
            if not Key then return end
            if Owner ~= Library and Library.MenuKeybind == Key then return Library end
            for _, Other in Library.KeybindSources do
                if Other ~= Owner and not rawget(Other, "MenuBinding") and Other.Key == Key and Alive(Other) then
                    return Other
                end
            end
        end

        local Movement = { W = "Move forward", A = "Move left", S = "Move back", D = "Move right",
            Up = "Move forward", Down = "Move back", Left = "Turn left", Right = "Turn right", Space = "Jump" }
        local function GameAction(Key)
            local Label, Priority = Movement[KeyName(Key)], Enum.ContextActionPriority.High.Value
            local Ok, Actions = pcall(function() return ContextActionService:GetAllBoundActionInfo() end)
            if Ok and type(Actions) == "table" then
                for Id, Info in Actions do
                    if Id == Library.InputGuard.Action or Hotkeys.Owned[Id] or type(Info) ~= "table" then continue end
                    local Inputs = Info.inputTypes or Info.InputTypes
                    if type(Inputs) ~= "table" or not table.find(Inputs, Key) then continue end
                    local Rank = tonumber(Info.priorityLevel or Info.PriorityLevel) or 0
                    if not Label or Rank >= Priority then
                        Label = (type(Info.title) == "string" and Info.title ~= "") and Info.title or tostring(Id)
                    end
                    Priority = math.max(Priority, Rank)
                end
            end
            return Label, Priority + 1
        end

        local function ReleaseOverride(Owner)
            local Old = Hotkeys.Overrides[Owner]
            if not Old then return end
            Hotkeys.Overrides[Owner], Hotkeys.Owned[Old.Id] = nil, nil
            Library.Flags.UIKeyOverrides[tostring(Old.Key)] = nil
            pcall(function() ContextActionService:UnbindAction(Old.Id) end)
        end

        local function Override(Owner, Key, Priority)
            local Old = Hotkeys.Overrides[Owner]
            if Old and Old.Key == Key then return true end
            local Id = Library.InputGuard.Action .. "_bind_" .. KeyName(Key)
            local function Consume(_, State, Input)
                if Library.Stopping or Library.Unloaded or not Alive(Owner) or Library.Binding
                    or (Library.BootSession and not Library.BootSession.Completed)
                    or UserInputService:GetFocusedTextBox() or (Input and Library.BlockedInput == Input) then
                    return Enum.ContextActionResult.Pass
                end
                if State == Enum.UserInputState.Begin then Hotkeys.Owned[Id] = "held"
                elseif State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
                    if Hotkeys.Owned[Id] ~= "held" then return Enum.ContextActionResult.Pass end
                    Hotkeys.Owned[Id] = true
                end
                return Enum.ContextActionResult.Sink
            end
            local Ok = pcall(function()
                ContextActionService:BindActionAtPriority(Id, Consume, false, Priority, Key)
            end)
            if not Ok then return false end
            ReleaseOverride(Owner)
            Hotkeys.Overrides[Owner], Hotkeys.Owned[Id] = { Id = Id, Key = Key }, true
            local Flag = OwnerId(Owner)
            if Flag then Library.Flags.UIKeyOverrides[tostring(Key)] = Flag end
            return true
        end

        local function ApplyMenuKey(Key)
            Library.MenuKeybind = Key
            for _, Window in Library.Windows do
                if Window.Settings then Window.Settings.MenuKeyText.Instance.Text = KeyName(Key) end
            end
            local HasEditor = false
            for _, Source in Library.KeybindSources do
                if rawget(Source, "MenuBinding") then
                    HasEditor = true
                    Source:ApplyKey(Key)
                end
            end
            if not HasEditor then Library:RefreshKeybinds() end
        end

        function Hotkeys:Decide(Yes)
            local Pending = self.Pending
            if not Pending then return end
            self.Pending = nil
            Library.Binding = false
            self.Modal.Instance.Visible = false
            if Yes then return self:Assign(Pending.Owner, Pending.Key, "confirmed") end
        end
        function Hotkeys:Ask(Owner, Key, Action)
            if not self.Modal then
                local Layer = MakeButton({ Parent = Library.PopupHolder.Instance, Z = 210 })
                self.Modal = Layer
                Layer.Instance.BackgroundColor3 = Menu.Black
                Layer.Instance.BackgroundTransparency = 0.45
                local Card = MakeFrame({ Parent = Layer.Instance, Raw = Menu.Bar, Z = 211,
                    Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(364, 172) })
                Card.Stroke = Menu.EdgeStroke(Card.Instance, "Edge", 2)
                MakeFrame({ Parent = Card.Instance, Raw = Menu.Black, Size = UDim2.new(1, 0, 0, 35), Z = 212 })
                Menu.Text(Card.Instance, "Game shortcut", 19, Menu.NavInk, UDim2.fromOffset(0, 0),
                    UDim2.new(1, 0, 0, 35), 213, Menu.Round)
                self.Reason = Menu.Text(Card.Instance, "", 17, Menu.Ink, UDim2.fromOffset(10, 42),
                    UDim2.new(1, -20, 0, 25), 213, Menu.Plain)
                self.Question = Menu.Text(Card.Instance, "", 17, Menu.Paper, UDim2.fromOffset(10, 68),
                    UDim2.new(1, -20, 0, 49), 213, Menu.Plain)
                self.Question.Instance.TextWrapped = true
                for Index, Label in { "Cancel", "Override" } do
                    local Button = MakeButton({ Parent = Card.Instance, Pos = UDim2.fromOffset(14 + (Index-1)*173, 123),
                        Size = UDim2.fromOffset(163, 35), Z = 214 })
                    Button.Instance.BackgroundColor3 = Index == 1 and Menu.Black or Menu.Selected
                    Button.Instance.BackgroundTransparency = 0
                    Corner(Button.Instance, 8)
                    Menu.EdgeStroke(Button.Instance, "Outline", 1)
                    Menu.Text(Button.Instance, Label, 17, Menu.NavInk, UDim2.fromOffset(0, 0),
                        UDim2.fromScale(1, 1), 215, Menu.Round)
                    Button:Connect("Activated", function() Hotkeys:Decide(Index == 2) end)
                    self[Label .. "Button"] = Button
                end
            end
            self.Pending = { Owner = Owner, Key = Key }
            Library.Binding = true
            self.Reason.Instance.Text = KeyName(Key) .. " is used by the game  •  " .. Action
            self.Question.Instance.Text = "Give " .. OwnerName(Owner) .. " priority over this game action?"
            self.Modal.Instance.Visible = true
        end

        function Hotkeys:Assign(Owner, Key, Mode)
            if not Alive(Owner) then return false end
            if type(Key) == "string" then Key = ParseKey(Key) end
            if Key == Enum.KeyCode.Unknown then Key = nil end
            if Owner == Library and not Keyboard(Key) then return false end
            local Used = Conflict(Owner, Key)
            if Used then
                Library:Notification({ Name = "Key already assigned", Icon = "keyboard",
                    Description = KeyName(Key) .. " is assigned to " .. OwnerName(Used) .. "." })
                return false
            end
            local Old = self.Overrides[Owner]
            if Key and Mode and (not Old or Old.Key ~= Key) then
                local Action, Priority = GameAction(Key)
                if Action and Mode == "picked" then
                    self:Ask(Owner, Key, Action)
                    return false
                end
                if (Mode == "confirmed" or Mode == "restore") and not Override(Owner, Key, Priority) then
                    Library:Notification({ Name = "Shortcut unavailable", Description = "The game binding could not be overridden." })
                    return false
                end
            end
            if Old and Old.Key ~= Key and self.Overrides[Owner] == Old then ReleaseOverride(Owner) end
            if Owner == Library then ApplyMenuKey(Key) else Owner:ApplyKey(Key) end
            return true
        end
        function Library:SetMenuKeybind(Key, Picked)
            return Hotkeys:Assign(Library, Key, Picked and "picked")
        end

        -- Migrate the old test's second menu shortcut. An explicit non-default key wins over stale Alt.
        function Hotkeys:Restore(Config, SavedMenu)
            local NewMenu = ParseKey(SavedMenu)
            local Overrides = type(Config.UIKeyOverrides) == "table" and Config.UIKeyOverrides or {}
            local Pending = {}
            for _, Bind in Library.KeybindSources do
                local Value = Bind.Flag and Config[Bind.Flag]
                if rawget(Bind, "MenuBinding") then
                    local OldKey = ParseKey(Value)
                    if Keyboard(OldKey) and (not Keyboard(NewMenu) or NewMenu == Enum.KeyCode.LeftAlt) then
                        NewMenu = OldKey
                    end
                    if Bind.Flag then Config[Bind.Flag] = nil end
                elseif Value ~= nil and Library.SetFlags[Bind.Flag] then
                    table.insert(Pending, { Bind, Value })
                    Config[Bind.Flag] = nil
                end
            end
            -- Release old defaults as a group so saved keys can legitimately swap places.
            for _, Pair in Pending do Pair[1]:Set(nil) end
            if Keyboard(NewMenu) then
                local Taken = Conflict(Library, NewMenu)
                if Taken then Taken:Set(nil) end
                Library:SetMenuKeybind(NewMenu)
            end
            for _, Pair in Pending do Library.SetFlags[Pair[1].Flag](Pair[2]) end
            for Owner, Entry in self.Overrides do
                if Overrides[tostring(Entry.Key)] ~= OwnerId(Owner) then ReleaseOverride(Owner) end
            end
            for Value, Flag in Overrides do
                local Key = ParseKey(Value)
                if Key and type(Flag) == "string" then
                    local Owner = Key == Library.MenuKeybind and Library or Conflict(Library, Key)
                    if Owner and OwnerId(Owner) == Flag then self:Assign(Owner, Key, "restore") end
                end
            end
        end

        Library:Connect(UserInputService.InputBegan, function(Input)
            if not Hotkeys.Pending or Input == Library.BlockedInput then return end
            if Input.KeyCode == Enum.KeyCode.Escape or Input.KeyCode == Enum.KeyCode.Return then
                Library.BlockedInput = Input
                Hotkeys:Decide(Input.KeyCode == Enum.KeyCode.Return)
            end
        end)
        Library:Connect(UserInputService.WindowFocusReleased, function() Hotkeys:Decide(false) end)
        Library:OnUnload(function()
            Hotkeys:Decide(false)
            for Owner in Hotkeys.Overrides do ReleaseOverride(Owner) end
        end, "ui")
    end

    Library.CancelKeyCapture = function(Self)
        local Session = rawget(Library, "KeyCapture")
        if not Session then return end
        Library.KeyCapture = nil
        Library.Binding = false
        Session.State.Picking = false
        if Session.Connection then Session.Connection:Disconnect() end
        if Session.Display.Parent then Session.Display.Text = Session.PreviousText end
    end

    local function CaptureKey(State, Display, OnPicked, KeyboardOnly)
        if State.Picking or Menu.Hotkeys.Pending then return end
        Library:CancelKeyCapture()
        local Session = {
            State = State, Display = Display, PreviousText = Display.Text,
            Deadline = os.clock() + 15
        }
        Library.KeyCapture = Session
        State.Picking = true
        Library.Binding = true
        Display.Text = ". . ."

        Session.Connection = Library:Connect(UserInputService.InputBegan, function(Input)
            if Library.KeyCapture ~= Session then return end
            local Keyboard = Input.UserInputType == Enum.UserInputType.Keyboard
            local Mouse = Input.UserInputType == Enum.UserInputType.MouseButton1
                or Input.UserInputType == Enum.UserInputType.MouseButton2
                or Input.UserInputType == Enum.UserInputType.MouseButton3
            if not Keyboard and (KeyboardOnly or not Mouse) then return end

            -- Release the capture BEFORE calling code which can fail or yield.
            -- Suppress this same input in other listeners for the current dispatch.
            Library:CancelKeyCapture()
            Library.BlockedInput = Input
            Library:Defer(function()
                if Library.BlockedInput == Input then Library.BlockedInput = nil end
            end)
            if Input.KeyCode == Enum.KeyCode.Escape then return end
            local Key = Keyboard and Input.KeyCode or Input.UserInputType
            if Input.KeyCode == Enum.KeyCode.Backspace then Key = nil end
            Library:SafeCall(OnPicked, Key)
        end)
    end

    Library:Connect(RunService.Heartbeat, function()
        local Session = rawget(Library, "KeyCapture")
        if Session and (not Session.Display.Parent or not Session.State.Picking
            or Session.State.IsOpen == false or os.clock() >= Session.Deadline) then
            Library:CancelKeyCapture()
        end
    end)


    local function MakeKeyButton(Params)
        local Box = MakeFrame({
            Parent = Params.Parent, Pos = Params.Pos, Anchor = Params.Anchor,
            Size = Params.Size or UDim2.fromOffset(40, 20),
            Color = "Element", Round = 4, Z = Params.Z
        })
        local Label = MakeText({
            Parent = Box.Instance, Text = KeyName(Params.Key), TextSize = 12,
            Size = UDim2.fromScale(1, 1), Align = Enum.TextXAlignment.Center,
            Truncate = true, Z = Params.Z + 1
        })
        local Hit = MakeButton({ Parent = Box.Instance, Z = Params.Z + 2 })
        return Box, Label, Hit
    end

    local function KeyMatches(Input, Key)
        return Input.KeyCode == Key or Input.UserInputType == Key
    end

    Library.RefreshKeybinds = function(Self)
        for _, Window in Library.Windows do
            if Window.RefreshArrayList then Window:RefreshArrayList() end
        end
        for Index = #Library.KeybindPanels, 1, -1 do
            local Panel = Library.KeybindPanels[Index]
            if Panel.Instance.Parent then
                local Ok, Result = pcall(Panel.Refresh, Panel)
                if not Ok then Library.LastKeybindError = Result end
            else
                table.remove(Library.KeybindPanels, Index)
            end
        end
    end

    do
        -- Gaussian nine-slice (radius 4, sigma 4/3) and a 96px white scythe.
        -- Eleven facets reshaped from the four outlines of the supplied Wexside glyph.
        local MIST = "\x89\x50\x4e\x47\x0d\x0a\x1a\x0a\x00\x00\x00\x0d\x49\x48\x44\x52\x00\x00\x00\x14\x00\x00\x00\x14\x08\x06\x00\x00\x00\x8d\x89\x1d\x0d\x00\x00\x00\xe3\x49\x44\x41\x54\x78\xda\xed\x95\xb1\x0d\x83\x30\x14\x44\x09\x42\x50\x50\xd3\x21\xc1\x1c\x0c\x41\x8b\xb2\x43\x96\x61\x84\x14\x30\x49\x96\xa0\x62\x86\x54\xd0\xc0\x4b\x1c\x1d\x11\xb1\x64\x45\x91\x4c\x17\xa4\xab\xee\xee\xf1\x0d\xc6\x04\x40\x60\xe9\xf4\xa3\x3e\xfa\x36\x28\x04\x22\x20\x06\x92\x2f\x8a\x95\x0d\xf7\xe0\x3d\xcc\x98\x29\x90\x01\x39\x50\x00\xa5\x43\x85\x32\x99\x3a\xd1\x06\xdd\x80\xa1\x0c\x13\xac\x80\x1a\x68\x80\xb3\x43\x8d\x32\x95\x3a\xa9\x18\xc1\x7e\xba\x4c\x81\x0b\xd0\x02\x57\xa0\x03\x7a\x4b\x9d\xbc\x56\xd9\x4a\xdd\xd7\x94\x1b\x30\xd6\x12\x6a\x05\x6f\xcf\x49\x06\x60\x74\x68\x50\xa6\x55\x27\x17\xe3\x0d\x4c\x34\x7a\xa3\xbb\x9b\xc2\x1d\x98\x80\xd9\xd2\x24\x6f\x50\xb6\x51\x37\xb1\x81\xa5\x9e\x4f\xa7\x29\x4c\x71\x01\x56\x4b\x8b\xbc\x51\xd9\xb3\xba\x4e\x60\xaf\xf0\x2c\x80\x7d\xad\xf2\x46\x65\xff\xc0\x03\x5f\x8a\xd7\x6d\xe3\x7d\x63\x7b\xfd\xf4\xbc\x1f\x0e\x87\x1c\x5f\xde\x0f\x58\x6f\xbf\x80\x07\x6d\x48\x3b\x10\x8b\xb1\x63\x5f\x00\x00\x00\x00\x49\x45\x4e\x44\xae\x42\x60\x82"
        local SCYTHE = "\x89\x50\x4e\x47\x0d\x0a\x1a\x0a\x00\x00\x00\x0d\x49\x48\x44\x52\x00\x00\x00\x60\x00\x00\x00\x60\x08\x06\x00\x00\x00\xe2\x98\x77\x38\x00\x00\x06\xcf\x49\x44\x41\x54\x78\xda\xed\x5d\x7f\x44\x65\x4f\x14\x7f\xe4\x71\x3d\xf2\x48\x2c\x59\xb2\xac\x48\x64\x89\x2c\x89\x44\xe2\x4b\xff\x24\x12\x89\x2c\x91\xc8\x92\x25\x11\x89\x2c\x79\x24\xf2\x25\xf2\x25\x8f\x15\x59\x22\xb1\x22\x91\x48\x2c\x59\xf2\x25\x4b\xe2\x4b\x96\x3c\x12\x89\x27\xce\xf7\x5d\x7b\x62\x8c\x99\x7b\xcf\x9d\xfb\xee\xdc\x99\xbb\x73\x38\xf4\xba\xf7\xdd\x99\x7b\x3e\x33\xe7\xd7\x9c\x99\x97\x03\x80\x9c\x63\x29\xe7\x01\xa0\x13\x00\xc6\x6a\x7f\xaf\x00\xc0\x0e\x00\x5c\x00\xc0\x3d\xfc\xa6\x27\x00\xe8\x8e\xd3\x86\x13\xb2\x98\x87\x01\xe0\x18\x05\x1c\x46\x47\x0e\x80\xfa\xf2\x1a\x44\xa7\x36\x07\x40\x7d\xf8\x23\xa8\xd1\xaa\x03\xa0\x3e\x7c\xab\x08\xc0\xb5\x03\x20\x3e\x17\x01\xe0\x19\xd4\xa9\xd9\x01\x10\xce\x85\x10\x41\x0d\x02\xc0\x89\x82\xf0\x7f\x02\x80\xe7\x00\xf8\x2d\xe0\x76\x14\xe4\x0c\xea\x66\xdf\x75\x3c\xab\x7d\xbe\x43\xe1\xb6\x12\x9e\xe3\x3f\xa3\x04\x00\x37\x04\xe1\xfb\x2e\x69\xd7\x9f\xa2\x82\xc2\x04\x2c\x23\xdf\x9d\x9c\x07\x80\x86\x88\xed\xf9\xf7\xf7\x01\xc0\x26\x00\x54\x24\x23\xff\x5d\xd6\xdd\xd0\x57\x00\x30\x07\x00\xa7\x00\x50\x55\x50\x0f\x17\x71\x85\xc4\x80\xd1\x03\x00\x8b\x35\x35\xb6\x51\x33\xbc\x13\x18\xa8\xe5\xb2\x02\x40\x81\xfb\xec\x4f\xeb\xaf\x8a\x42\x07\x34\xa8\xab\x12\xdd\xfc\xba\xe6\xbb\x7f\xe1\xda\xcc\xa3\x50\x77\x01\xe0\x1f\x9c\x65\xf9\xa4\xdf\x3b\x4d\x81\x37\xe2\x0b\xef\xa1\x1e\xfd\x9b\xbb\x7e\x19\xc3\x23\xf9\xaf\xa6\xef\xfb\x25\xed\x4e\x01\xc0\x03\x00\x6c\x73\xff\xdf\x12\x3c\xa7\x92\x34\x18\x69\x08\xbe\x13\x75\xea\x23\xf7\xb2\xfb\xdc\x7d\x77\x8a\xc2\xf7\x67\x4d\x93\xa0\x5d\xdf\xf8\x1e\x32\xf7\xf5\x32\xd7\x9a\x04\xfd\x11\x81\x31\x6a\x33\x00\x5d\x28\x64\x19\x9d\x70\xf7\x47\x25\xdf\xd0\xce\x86\x8c\x7a\xd6\x78\xb2\xd7\xe7\x09\xcf\x7f\x44\xd5\x65\x1d\x00\xcd\x38\xbd\x9f\x09\xc6\x52\x15\x80\x6b\x89\xa1\x6d\x91\x80\x3e\xcf\x19\x57\x8a\xbb\xb9\x64\xa3\x0a\x1a\x95\xb8\x6f\x22\xba\xe5\x40\xa3\xd2\x1e\x46\xb1\xd4\xb6\x9f\x11\x18\x36\xf3\xa9\x1a\x68\xf9\xea\x74\x19\xd5\xde\x90\x49\x00\x14\xd0\xcb\x88\x42\x8f\xdc\xc8\xa5\x78\x39\x0b\x02\xdf\xbe\x19\x3d\x19\x19\xf1\xb6\xe6\x98\xd0\xd6\xa0\x60\x66\x89\xbe\x77\x1e\x35\x28\x4b\x42\xf8\x6f\x00\xe0\x87\xa2\x01\x7d\x11\xa6\x47\x88\x3e\xff\x12\xb4\xed\x8f\xc2\x5f\x21\xdf\xed\xe3\x46\x70\x18\xf1\xde\x92\x87\x31\x49\xd0\xc0\xd8\x10\xb8\xd5\x5a\x00\xe8\x88\x91\x51\x04\x4e\x35\xc8\xe8\x0a\xa3\x61\x3e\x91\xb6\x4d\x78\x7e\x99\xe0\x7a\xb2\x74\x27\xc8\x1d\x6d\x12\xdf\xe5\x0a\x01\xd6\x0a\xc0\x2e\xc4\xa3\x30\x00\x8e\x05\xfa\x7e\x80\x68\x44\x2f\xb8\xef\x52\x5c\xcf\x11\x81\x37\x15\xd5\x33\x1b\xd1\x09\xc0\x7c\x0c\xe1\x3f\x73\xc1\x0e\x3f\x93\xb6\xb8\xeb\x05\x9c\xea\xd4\xd1\xd8\x12\xb1\xaf\xbc\xea\xe9\x21\x2e\x51\x8a\x68\x4e\x17\x00\xdd\x31\x00\x38\xe3\x9e\x75\xc5\x5c\x5b\xe4\xae\xf5\xa2\x67\x42\xa1\x53\x81\xf0\xc3\x5c\xcf\x73\xce\xeb\x69\x89\xa9\x5a\xa5\x20\xd4\x1b\x80\x06\x82\x11\xa4\x76\xf0\x18\x67\xc5\x24\x67\x00\x3f\x07\xc4\x14\x77\x28\xbc\x5d\x5c\xdb\x9d\x96\xb8\x8f\x1d\x82\x7e\x56\x70\x10\x7c\xe6\x54\x55\x98\xd1\x8d\x42\xd3\x3a\xbc\xa0\x0d\x85\x8e\x55\x05\xc6\x6e\x0d\xf5\xfb\xcb\xe7\xb7\xe8\xda\x1e\x61\x7e\x66\x09\xc1\xe9\xc7\x45\x71\x2f\x21\x97\x7a\x16\xea\x47\xcf\xbc\xf7\x96\x54\xae\x27\x2a\xed\x58\xb0\x5c\x39\x80\x71\xc7\x7e\x8c\x3c\xd5\xcb\x4c\x6b\xad\x17\x00\x6d\xb8\x30\x32\xab\x10\xdc\xb0\x01\x58\xb7\x85\xab\x6f\x1d\xf8\xee\x7b\x04\x6f\x4a\x14\xbd\xc7\x02\xe0\xb5\x20\xc7\x32\xca\x05\x44\x61\xf4\x80\x6a\xa4\xa8\x51\x68\x1e\xaa\x48\xca\x08\xf6\x6d\xc4\x7a\x84\xe7\x0e\xa2\x6a\xac\x10\x07\x5d\x2c\x00\x0e\x25\x39\x78\x36\xfa\x3b\x0b\x49\x07\xb4\xa4\x30\x6a\xbf\x2a\xa8\x8c\xa8\x03\x24\x8f\x83\xf1\x5b\x48\x02\xb2\x59\x15\x80\xf1\x80\x87\x2e\x33\xf7\xf5\x49\x8c\xd0\xa7\x94\x54\x46\xbb\xce\x7a\x1f\x26\x2d\x53\x62\x6a\x49\x63\x03\x50\x0c\x71\x33\x1f\xb1\xd1\x97\xfb\x0f\x38\xe1\x8f\xa7\xa8\xb3\xdf\x44\x0c\xa4\x7e\x71\x5e\x58\xdc\xd5\xbf\x19\x26\x76\xa9\xa8\xaa\xa0\x12\xa1\xe3\xbb\x9c\xeb\xf8\x24\xc8\xc1\xe7\x52\x9c\x05\x61\x3e\xfd\x1d\xda\xa6\x42\x02\xed\x37\xa0\xad\x18\x54\x01\xa0\x2d\xc2\x02\x39\xbb\x1e\xbb\x84\x33\xc1\x24\x0f\x66\x42\x10\x09\x5f\xa3\x37\x57\xd0\xd9\x97\xa4\x12\x6d\x97\x4c\x6a\x39\xaf\x5a\xb6\xa7\xa1\xf6\xff\x03\x7a\x45\x43\x0a\x35\x43\x5a\x01\xe8\x52\x30\x60\xb3\x06\x0a\xbd\x1f\xb3\xa2\xbb\x98\xa5\x6c\x48\xbb\x4f\xd4\x1b\xf7\x15\x00\x58\x32\x10\x80\xef\x82\x44\x9d\x67\x3a\x00\x5d\x0a\x79\x9d\x29\x03\x85\x2f\x0b\x0e\x47\x4d\x07\x20\xca\xe8\xbf\x0f\x28\x88\x4a\x9b\x65\xe9\x91\x1e\x93\x01\x88\x12\xbc\x5c\xc5\xd9\xaa\xa3\xa1\x26\x49\x56\xed\x60\xb4\x0d\xd8\x22\x0a\xff\x48\x73\x4e\x27\x2a\x97\x25\xfd\x5e\x30\x19\x80\x26\x62\xe4\xf8\x25\x6d\x43\x46\x48\x1c\x56\x09\xf5\x41\xc6\x01\x30\x47\x10\xfe\xba\x09\xae\x9c\x62\xf4\xbe\x6f\x42\xff\x82\x2e\x86\xad\xb9\x96\x2c\xd9\x5b\x20\xcb\xd5\x0f\x9b\x0c\x40\x6f\x06\x84\xdf\x84\x29\x61\x59\xbe\x27\x6f\x32\x00\x41\xc6\x77\xcd\x92\xfd\xbe\xf7\x49\xec\xeb\xd5\x01\x80\x17\xd0\xf9\xb2\x05\x3a\x7f\x94\x60\xbb\xda\x4d\x06\x60\x38\xc0\xd5\xf4\x0c\x17\xbe\x3f\x38\xfe\x25\xd4\x09\xe5\x4c\x06\xa0\x2c\x09\xb2\x8a\x16\xa8\x1e\x4a\xa9\xf9\xa4\xc9\x00\xe4\x05\x8b\xca\xf7\x26\x4d\x59\xc5\x74\x03\xfb\x2e\x8d\x26\x03\xd0\x47\x28\x50\x35\x95\x3b\x89\x71\x4b\xce\x64\x00\x56\x2d\xf4\x78\xa8\x65\xe3\x55\xe2\x2e\xf9\x54\x01\xb8\xe0\x56\xb5\x3c\x4b\x84\xdf\xc8\x6d\xc2\x13\xd1\xa6\x89\x7d\xcf\x49\xf6\x65\x55\xeb\xb4\xbb\x5c\x17\x8f\x11\x8a\xc0\x5a\x4c\x07\x80\xf5\x20\x56\x2c\x2b\x13\x2c\xd9\xe4\xf9\xc8\x00\x58\x8f\x7b\xf4\x4a\x8a\xfc\x16\xed\xd5\x31\x97\xfb\xa9\x06\x6d\x8e\x30\x0d\x80\x73\xec\xf4\x90\x65\xc2\x97\xa5\xa0\x3b\x75\x97\x98\xc4\x01\xc0\xc3\xdc\xff\xa1\x3b\x39\x2b\x1d\x00\x5e\xb6\x16\x75\x59\xfa\x22\xdb\x58\xf2\x3d\x87\x29\x68\xeb\x00\xf8\xc0\xd6\xac\x5b\xc6\x43\x02\x8f\xa7\xdf\x36\x00\xd6\x2d\x73\x3b\x59\x3e\x35\x3d\xe1\x46\x01\x60\xc1\x52\xe1\xbf\x97\xb8\x9d\x07\xb6\x01\x60\xeb\xe8\x97\x9d\x47\x31\x6e\x1b\x00\x79\x0b\x85\xff\x4a\x52\xed\xf0\x60\x5a\xc6\x33\xab\xc7\x56\x2e\x12\x77\xb8\x3b\x00\x12\x2a\x2d\xbf\x25\x9c\x86\xe2\x00\x48\x88\x27\x25\xc2\xbf\xb1\x60\xcd\xda\x7a\x00\xbc\x80\x9a\xa5\x65\x5b\x23\x61\x5b\xf8\x9d\xa0\xc6\x9f\xa5\x36\x07\x40\x72\x3c\x1f\xb2\xef\xf6\xd4\x46\x75\x6a\x4b\x47\x5b\x09\x1b\x04\xa7\x1d\x00\xc9\x71\xd8\xcf\x8a\x3c\x49\x0e\x6b\x75\x00\x68\x5a\xef\xdd\xb1\x35\x9e\xb1\xa1\x93\x33\x0a\xc7\x4a\x3a\x00\xea\xc8\x61\x47\x60\xfe\xb4\xcd\xf7\xb7\x09\x80\xf7\x84\xd1\x3f\x65\x71\x3a\xc5\x78\x00\xc2\x8a\xad\x6e\x2c\x4d\x24\x5a\x01\x40\x03\xe1\xf0\xa3\x89\xac\xac\x09\x9b\xc8\x6d\x84\xdf\x09\xc8\x39\x00\x92\x9d\x01\x0b\xb8\x56\x7d\xcd\xed\x6e\xdc\xb1\xa1\xe4\x24\x6b\xa9\x08\x0f\xcb\x0b\x33\x21\xf8\x2c\x2c\xc8\x38\x00\x34\x94\x9b\x7c\xd7\xf9\x8b\x46\x0e\x80\xe0\x6a\xe7\x0a\x1e\x2b\xec\x00\xd0\xc0\x97\x92\x84\x5b\x9f\x03\x20\x79\x1e\x90\x9c\xeb\x30\xe6\x54\x90\x1e\x3e\x10\x00\xf0\xd1\x19\x61\x7d\xc1\x17\xbf\xea\xb5\xe2\xbc\x20\x7d\xcc\x1f\x7d\xbf\xe1\xdc\x50\x7d\x5c\xe4\x76\xb7\x94\x6d\x4e\x33\xdb\x08\xc0\x27\x46\xf8\xdf\xb2\xea\xf7\x9b\x0a\x00\xfb\x9b\x2e\x27\x16\xee\x51\xb3\x1e\x80\x11\xe6\xc7\x73\x8a\x2e\x15\x91\xce\x26\x8b\x2b\x53\xf7\xf2\x66\x1d\x80\x6e\x2c\xb4\xfd\xe3\x84\x6f\x0a\x00\x25\x1b\x4b\x0a\xb3\x02\x40\xa3\xc5\xbb\x73\xdc\x7a\x40\x16\xf8\x7f\x04\x7f\x53\x76\xbc\x12\xf6\x4d\x00\x00\x00\x00\x49\x45\x4e\x44\xae\x42\x60\x82"
        local MistImage, ScytheImage
        local ScytheColor = Color3.new(1, 1, 1)
        local function LocalImage(Name, Bytes)
            local Register = getcustomasset or getsynasset
            if type(Register) ~= "function" or type(writefile) ~= "function" then return end
            local Ok, Uri = pcall(function()
                local Path = Library.AssetsFolder .. "/" .. Name .. ".png"
                local Cached, Existing = pcall(readfile, Path)
                if not Cached or Existing ~= Bytes then writefile(Path, Bytes) end
                local Id = Register(Path)
                if type(Id) ~= "string" or Id == "" then return end
                local Loaded = false
                ContentProvider:PreloadAsync({ Id }, function(_, Status)
                    Loaded = Status == Enum.AssetFetchStatus.Success
                end)
                if Loaded or ContentProvider:GetAssetFetchStatus(Id) == Enum.AssetFetchStatus.Success then return Id end
            end)
            if Ok then return Uri end
        end

        local Cards, Spare = Library.Notifs, {}
        local Limit, Margin, Gap = 3, 10, 2
        local BaseHeight, Left, Right, FontSize = 62, 58, 18, 18
        local MinWidth = 186
        local Face = Font.fromEnum(Enum.Font.GothamBold)
        local Dark = Color3.fromRGB(20, 20, 20)
        local TitleColor, DetailColor = Color3.fromRGB(200, 200, 200), Color3.fromRGB(170, 170, 170)
        local MistOpacity = 195 / 255
        Menu.StatusMistRadius = 9
        Menu.NoticeStyle = { Face = Face, Size = 17, Title = TitleColor, Detail = DetailColor }
        local Speed = 0.15 * 2 * 20 -- two increments per tick, integrated in seconds
        local Sequence = 0

        local function CanDismiss()
            if Library.Unloaded or Library.Stopping then return false end
            for _, Window in Library.Windows do
                if Window.IsOpen then return true end
            end
            return false
        end

        local function SetInteractive(Card, Open)
            local Hit = Card.Items.CloseHit.Instance
            local Enabled = Open and not Card.Dead
            Hit.Visible, Hit.Active, Hit.Selectable = Enabled, Enabled, Enabled
            local Virtual = Library.VirtualInput
            Virtual.Objects[Hit].Ignore = not Enabled
            if not Enabled then Virtual:ReleaseUnder(Hit) end
        end

        function Menu.RefreshNotifications()
            local Open = CanDismiss()
            for _, Card in Cards do SetInteractive(Card, Open) end
        end

        local function Curve(T)
            return math.sqrt(T * (2 - T))
        end
        local function RemainingLift(Card)
            return Card.Lift > 0 and Card.Lift * (1 - Curve(Card.Settle)) or 0
        end
        local function Release(Index, Shift)
            local Card = table.remove(Cards, Index)
            -- On overflow the surviving cards glide down into the vacated slot.
            if Shift then
                local Next = Cards[Index]
                if Next then
                    Next.Lift = (Card.Height + Gap) * Card.Progress + RemainingLift(Card) + RemainingLift(Next)
                    Next.Settle = 0
                end
            end
            Card.Dead = true
            SetInteractive(Card, false)
            Card.Items.Frame.Instance.Visible = false
            table.insert(Spare, Card)
        end

        local function Dismiss(Card)
            if Card.Dead or Library.Unloaded then return end
            Card.Dead = true
            SetInteractive(Card, false)
        end

        -- Both surfaces reuse the same preloaded texture and keep its soft edge outside the hit area.
        function Menu.NoticeSurface(Root, Level, Visibility)
            local Pad = Menu.StatusMistRadius
            local Alpha = 1 - Visibility * MistOpacity
            if MistImage then
                local Mist = Library:Create("ImageLabel", {
                    Parent = Root, BackgroundTransparency = 1, Image = MistImage,
                    ImageColor3 = Dark, ImageTransparency = Alpha, ScaleType = Enum.ScaleType.Slice,
                    SliceCenter = Rect.new(8, 8, 12, 12), SliceScale = Pad / 4,
                    Position = UDim2.fromOffset(-Pad, -Pad), Size = UDim2.new(1, 2 * Pad, 1, 2 * Pad),
                    BorderSizePixel = 0, Active = false, ZIndex = Level
                })
                Library.Preloaded[Mist.Instance] = MistImage
                return Mist
            end
            local Glass = MakeFrame({ Parent = Root, Raw = Dark, Alpha = Alpha, Round = 5,
                Size = UDim2.fromScale(1, 1), OutlineFree = true, Z = Level })
            local Shadow = MakeShadow(Glass.Instance, Dark, UDim.new(0, 1), UDim.new(0, Pad), 1 - 0.4 * Visibility)
            if Shadow then Shadow.Offset = UDim2.fromOffset(0, 0) end
            return nil, Glass, Shadow
        end

        function Menu.NoticeMark(Root, Level, Size, X, AnchorX)
            local Icon = MakeImage({ Parent = Root, Anchor = Vector2.new(AnchorX, 0.5),
                Pos = UDim2.new(0, X, 0.5, 0), Size = UDim2.fromOffset(Size, Size),
                Raw = ScytheColor, Fit = true, Z = Level })
            if ScytheImage then
                Icon.Instance.Image = ScytheImage
                Library.Preloaded[Icon.Instance] = ScytheImage
            end
            Icon.Instance.Active = false
            return Icon
        end

        local function NewCard()
            local Items = {}
            local Card = { Items = Items }
            Items.Frame = MakeFrame({ Parent = Library.Holder.Instance, OutlineFree = true, Z = 80 })
            local Root = Items.Frame.Instance
            Root.Visible, Root.Active = false, false
            Items.Zoom = Library:Create("UIScale", { Parent = Root, Scale = 0.001 })
            Items.Mist, Items.Glass, Card.Shadow = Menu.NoticeSurface(Root, 80, 0)
            Items.Icon = Menu.NoticeMark(Root, 81, 35, 12, 0)
            local function Label(Color)
                local Text = Menu.Text(Root, "", FontSize, Color, UDim2.fromOffset(Left, 0),
                    UDim2.new(1, -Left - Right, 0, 20), 82, Face, Enum.TextXAlignment.Left)
                local Obj = Text.Instance
                Obj.AutoLocalize, Obj.Active = false, false
                Obj.TextYAlignment = Enum.TextYAlignment.Center
                SetRest(Obj, "TextStrokeTransparency", 1)
                return Text
            end
            Items.Title, Items.Body = Label(TitleColor), Label(DetailColor)
            Items.Body.Instance.TextWrapped = true
            -- No decorative close button: the whole surface is a tap target only in the open UI.
            Items.CloseHit = MakeButton({ Parent = Root, Z = 83 })
            Items.CloseHit:Connect("Activated", function()
                if CanDismiss() and Items.CloseHit.Instance.Active then Dismiss(Card) end
            end)
            return Card
        end

        -- The bootstrap action log is mounted before the notification pool.
        function Menu.PrepareHUDArt()
            if not MistImage then MistImage = LocalImage("notice-mist-v1", MIST) end
            if not ScytheImage then ScytheImage = LocalImage("notice-scythe-v1", SCYTHE) end
        end

        function Menu.PrepareNoticeArt()
            Menu.PrepareHUDArt()
            -- Mount during startup, before the normal image preflight. A burst of
            -- messages never has to allocate new GUI trees while playing.
            while #Spare + #Cards < Limit and not Library.Unloaded do
                local Card = NewCard()
                SetInteractive(Card, false)
                table.insert(Spare, Card)
            end
        end
        local function Draw(Card, Stack)
            local Items = Card.Items
            local A = Curve(Card.Phase)
            local Swing = A * (1 - A) / 2
            -- Preserve the moving pivot of sizeAnimation(-textWidth*a, pitch*a, a).
            if Card.Progress ~= A or Card.Dirty then
                Card.Progress = A
                Card.X = math.round((Card.Width + Margin) * A + Card.TextWidth * Swing)
                Card.Y = Margin + Card.Height - (Card.Height + Gap) * Swing
                Items.Zoom.Instance.Scale = math.max(0.001, A)
                if Items.Mist then
                    Items.Mist.Instance.ImageTransparency = 1 - A * MistOpacity
                else
                    Items.Glass.Instance.BackgroundTransparency = 1 - A * MistOpacity
                    if Card.Shadow then Card.Shadow.Transparency = 1 - 0.4 * A end
                end
                Items.Icon.Instance.ImageTransparency = 1 - A
                Items.Title.Instance.TextTransparency = 1 - A
                Items.Body.Instance.TextTransparency = 1 - A
            end
            local Y = math.round(Stack + Card.Y)
            if Card.Dirty or Card.LastX ~= Card.X or Card.LastY ~= Y then
                Items.Frame.Instance.Position = UDim2.new(1, -Card.X, 1, -Y)
                Card.LastX, Card.LastY = Card.X, Y
            end
            Card.Dirty = false
        end

        -- Oldest at the bottom, newest immediately above. No independent timers
        -- or delayed callbacks survive a card being reused.
        function Menu.StepNotices(Delta)
            local Shift, Changed = 0, false
            for Index = #Cards, 1, -1 do
                local Card = Cards[Index]
                local Before = Card.Phase
                if Card.Dead then
                    Card.Phase = math.max(0, Before - Speed * Delta)
                else
                    Card.Age += Delta
                    if Card.Age >= Card.Duration then
                        Dismiss(Card)
                        Card.Phase = math.max(0, 1 - (Card.Age - Card.Duration) * Speed)
                    else
                        Card.Phase = math.min(1, Card.Age * Speed)
                    end
                end
                if Card.Dead and Card.Phase == 0 then
                    Release(Index)
                    Changed = true
                elseif Card.Dirty or Before ~= Card.Phase or Card.Lift > 0 then
                    Changed = true
                end
            end
            if not Changed then return end
            for _, Card in Cards do
                if Card.Lift > 0 then
                    Card.Settle = math.min(1, Card.Settle + Delta * Speed)
                    Shift += RemainingLift(Card)
                    if Card.Settle == 1 then Card.Lift = 0 end
                end
                Draw(Card, Shift)
                Shift += (Card.Height + Gap) * Card.Progress
            end
        end

        local function Fit()
            if #Cards == 0 or Library.Unloaded then return end
            local View = Library.Holder.Instance.AbsoluteSize / Library:GetScreenScale()
            local Used = Margin
            for Index = #Cards, 1, -1 do
                local Card = Cards[Index]
                if Index < #Cards and Used + Card.Height > View.Y / 3 then
                    for _ = 1, Index do Release(1) end
                    break
                end
                Used += Card.Height + Gap
                local Width = math.min(Card.NaturalWidth, math.max(Left + Right + 24, math.floor(View.X - Margin * 2)))
                if Card.Width ~= Width then
                    Card.Width, Card.TextWidth = Width, Width - Left - Right
                    Card.Items.Frame.Instance.Size = UDim2.fromOffset(Width, Card.Height)
                end
                Card.Dirty = true
            end
            Menu.StepNotices(0)
        end
        Library:Connect(Library.Holder.Instance:GetPropertyChangedSignal("AbsoluteSize"), Fit)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Fit)

        Library.Notification = function(Self, Params)
            if Library.Silent or Library.Unloaded or Library.Stopping then return end
            Params = Params or {}
            local Title = tostring(Params.Name or Params.Title or "")
            if not Title:find("%S") then Title = "Leontap" end
            local Content = tostring(Params.Description or Params.Content or "")
            local Duration = math.max(1 / Speed, tonumber(Params.Duration) or 5)
            Sequence += 1
            local Order = Sequence
            local W = math.ceil(MeasureText(Title, FontSize, 4096, Face).X)
            local BodyHeight = 0
            if Content ~= "" then
                local Bounds = MeasureText(Content, FontSize, 360, Face)
                W = math.max(W, math.ceil(Bounds.X))
                -- Leave one full line below the title even when the measured
                -- glyph height rounds up by a pixel at fractional interface scales.
                BodyHeight = math.clamp(math.ceil(Bounds.Y), 20, 60)
                if BodyHeight > 26 then W = math.max(W, 360) end
            end
            -- Measuring custom fonts may yield while newer calls complete.
            if Library.Unloaded or Library.Silent or Library.Stopping or Sequence - Order >= Limit then return end
            for Index = #Cards, 1, -1 do
                if Cards[Index].Dead then Release(Index, true) end
            end
            if #Cards == Limit then Release(1, true) end
            local Card = table.remove(Spare) or NewCard()
            Card.Age, Card.Duration, Card.Order = 0, Duration, Order
            Card.Dead, Card.Phase, Card.Progress, Card.Lift = false, 0, 0, 0
            Card.NaturalWidth = math.max(MinWidth, math.min(W + 3, 364) + Left + Right)
            Card.Height = BaseHeight + math.max(0, BodyHeight - 20)
            local Items = Card.Items
            Items.Title.Instance.Text = Title
            Items.Title.Instance.Position = UDim2.fromOffset(Left, Content == "" and 21 or 11)
            Items.Body.Instance.Text = Content
            Items.Body.Instance.Visible = Content ~= ""
            Items.Body.Instance.Position = UDim2.fromOffset(Left, 31)
            Items.Body.Instance.Size = UDim2.new(1, -Left - Right, 0, BodyHeight)
            if not ScytheImage then ApplyIcon(Items.Icon.Instance, Params.Icon or "bell") end
            Items.Icon.Instance.ImageColor3 = Params.Color or ScytheColor
            local Index = #Cards + 1
            while Index > 1 and Cards[Index - 1].Order > Order do Index -= 1 end
            table.insert(Cards, Index, Card)
            SetInteractive(Card, CanDismiss())
            Fit()
            Items.Frame.Instance.Visible = not Card.Dead
        end
    end

    -- Decode locally: external GIF URLs never go through a conversion service.
    local DecodeBackgroundGif, EncodeBackgroundPng
    do
        function DecodeBackgroundGif(Body, Alive, OnFrame)
            local Pos, Work = 7, 0
            local function Check()
                assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
            end
            local function Byte()
                assert(Pos <= #Body, "background.truncated_gif")
                local Value = string.byte(Body, Pos)
                Pos += 1
                return Value
            end
            local function Word() local Low = Byte() return Low + Byte() * 256 end
            local function Bytes(Count)
                assert(Pos + Count - 1 <= #Body, "background.truncated_gif")
                local Value = Body:sub(Pos, Pos + Count - 1)
                Pos += Count
                return Value
            end
            local function Blocks()
                local Parts = {}
                while true do
                    local Count = Byte()
                    if Count == 0 then return table.concat(Parts) end
                    Parts[#Parts + 1] = Bytes(Count)
                end
            end
            local function Palette(Count)
                local Colors = {}
                for Index = 0, Count - 1 do
                    local R, G, B = Byte(), Byte(), Byte()
                    Colors[Index] = R + G * 256 + B * 65536 + 4278190080
                end
                return Colors
            end
            local Width, Height = Word(), Word()
            assert(Width > 0 and Height > 0 and Width <= 1024 and Height <= 1024,
                "background.gif_dimensions_exceed_1024")
            local Packed, Background = Byte(), Byte()
            Byte() -- pixel aspect ratio
            local Global = bit32.band(Packed, 128) ~= 0 and Palette(2 ^ (bit32.band(Packed, 7) + 1)) or nil
            local Canvas = buffer.create(Width * Height * 4)
            local Frames, Duration, LoopCount = {}, 0, 1
            local Delay, Disposal, Transparent = 0.1, 0, nil
            local Previous, Restore
            local function Fill(Rect, Color)
                for Y = Rect.Y, Rect.Y + Rect.H - 1 do
                    for X = Rect.X, Rect.X + Rect.W - 1 do
                        buffer.writeu32(Canvas, (Y * Width + X) * 4, Color)
                    end
                end
            end
            local function Decode(Data, Minimum, Count)
                assert(Minimum >= 2 and Minimum <= 8, "background.invalid_gif_lzw")
                local Clear, Stop = 2 ^ Minimum, 2 ^ Minimum + 1
                local Size, Next, Bit, Old, First = Minimum + 1, Stop + 1, 0, nil, 0
                local Prefix, Suffix, Stack = {}, {}, {}
                local Out, Written = buffer.create(Count), 0
                local function Emit(Value)
                    assert(Written < Count, "background.invalid_gif_pixels")
                    buffer.writeu8(Out, Written, Value)
                    Written += 1
                    Work += 1
                    if Work >= 32768 then
                        Work = 0
                        Check()
                        task.wait()
                        Check()
                    end
                end
                while true do
                    assert(Bit + Size <= #Data * 8, "background.truncated_gif_lzw")
                    local Offset, Shift = math.floor(Bit / 8) + 1, Bit % 8
                    local A, B, C = string.byte(Data, Offset, Offset + 2)
                    local Code = bit32.band(bit32.rshift(A + (B or 0) * 256 + (C or 0) * 65536, Shift), 2 ^ Size - 1)
                    Bit += Size
                    if Code == Clear then
                        Size, Next, Old = Minimum + 1, Stop + 1, nil
                    elseif Code == Stop then
                        assert(Written == Count, "background.invalid_gif_pixels")
                        return Out
                    else
                        local Input, Top = Code, 0
                        if Old == nil then
                            assert(Code < Clear, "background.invalid_gif_lzw")
                            Emit(Code)
                            First = Code
                        else
                            assert(Code <= Next and Code < 4096, "background.invalid_gif_lzw")
                            if Code == Next then
                                Top += 1
                                Stack[Top] = First
                                Code = Old
                            end
                            while Code >= Clear do
                                assert(Code > Stop and Code < Next and Prefix[Code] ~= nil and Top < 4096,
                                    "background.invalid_gif_lzw")
                                Top += 1
                                Stack[Top] = Suffix[Code]
                                Code = Prefix[Code]
                            end
                            First = Code
                            Emit(First)
                            for Index = Top, 1, -1 do Emit(Stack[Index]) end
                            if Next < 4096 then
                                Prefix[Next], Suffix[Next] = Old, First
                                Next += 1
                                if Next == 2 ^ Size and Size < 12 then Size += 1 end
                            end
                        end
                        Old = Input
                    end
                end
            end
            while true do
                Check()
                local Marker = Byte()
                if Marker == 59 then break end
                if Marker == 33 then
                    local Label = Byte()
                    if Label == 249 then
                        assert(Byte() == 4, "background.invalid_gif_control")
                        local Flags = Byte()
                        Disposal = bit32.band(bit32.rshift(Flags, 2), 7)
                        assert(Disposal <= 3, "background.invalid_gif_disposal")
                        Delay = math.max(0.02, Word() / 100)
                        local Index = Byte()
                        Transparent = bit32.band(Flags, 1) ~= 0 and Index or nil
                        assert(Byte() == 0, "background.invalid_gif_control")
                    elseif Label == 255 then
                        local Application = Bytes(Byte())
                        local Data = Blocks()
                        if (Application == "NETSCAPE2.0" or Application == "ANIMEXTS1.0") and #Data >= 3
                            and string.byte(Data, 1) == 1 then
                            local Repeats = string.byte(Data, 2) + string.byte(Data, 3) * 256
                            LoopCount = Repeats == 0 and 0 or Repeats + 1
                        end
                    else
                        assert(Label ~= 1, "background.gif_plain_text_unsupported")
                        Blocks() -- comments and unknown extension sub-blocks
                    end
                else
                    assert(Marker == 44, "background.invalid_gif_block")
                    assert(#Frames < 1200, "background.gif_frame_limit")
                    assert(OnFrame or (#Frames + 1) * Width * Height * 4 <= 64 * 1024 * 1024,
                        "background.gif_memory_limit")
                    local X, Y, W, H = Word(), Word(), Word(), Word()
                    assert(W > 0 and H > 0 and X + W <= Width and Y + H <= Height,
                        "background.invalid_gif_frame")
                    local Flags = Byte()
                    local Colors = bit32.band(Flags, 128) ~= 0 and Palette(2 ^ (bit32.band(Flags, 7) + 1)) or Global
                    assert(Colors, "background.gif_palette_missing")
                    if Previous then
                        if Previous.Disposal == 2 then Fill(Previous, Previous.Background)
                        elseif Previous.Disposal == 3 and Restore then buffer.copy(Canvas, 0, Restore) end
                    else
                        Fill({ X = 0, Y = 0, W = Width, H = Height }, Transparent ~= nil and 0 or (Global and Global[Background] or 0))
                    end
                    Restore = nil
                    if Disposal == 3 then
                        Restore = buffer.create(buffer.len(Canvas))
                        buffer.copy(Restore, 0, Canvas)
                    end
                    local Minimum = Byte()
                    local Pixels = Decode(Blocks(), Minimum, W * H)
                    local Rows = {}
                    if bit32.band(Flags, 64) ~= 0 then
                        for _, Pass in { { 0, 8 }, { 4, 8 }, { 2, 4 }, { 1, 2 } } do
                            for Row = Pass[1], H - 1, Pass[2] do Rows[#Rows + 1] = Row end
                        end
                    else
                        for Row = 0, H - 1 do Rows[#Rows + 1] = Row end
                    end
                    for Row = 0, H - 1 do
                        for Column = 0, W - 1 do
                            local Index = buffer.readu8(Pixels, Row * W + Column)
                            if Index ~= Transparent then
                                assert(Colors[Index], "background.invalid_gif_palette_index")
                                buffer.writeu32(Canvas, ((Y + Rows[Row + 1]) * Width + X + Column) * 4, Colors[Index])
                            end
                        end
                    end
                    local Snapshot = buffer.create(buffer.len(Canvas))
                    buffer.copy(Snapshot, 0, Canvas)
                    Duration += Delay
                    local Frame = { Pixels = Snapshot, Delay = Delay, Ends = Duration }
                    Frames[#Frames + 1] = Frame
                    if OnFrame then OnFrame(Frame, Width, Height) end
                    Previous = { X = X, Y = Y, W = W, H = H, Disposal = Disposal,
                        Background = Transparent ~= nil and 0 or (Global and Global[Background] or 0) }
                    Delay, Disposal, Transparent = 0.1, 0, nil
                    task.wait()
                end
            end
            Check()
            assert(#Frames > 0, "background.gif_has_no_frames")
            return { Frames = Frames, Width = Width, Height = Height, Duration = Duration, LoopCount = LoopCount }
        end

        -- A lossless first-frame PNG preserves the existing string asset API/bootstrap.
        function EncodeBackgroundPng(Pixels, Width, Height, Alive)
            local function Yield()
                assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
                task.wait()
                assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
            end
            local function Big(Value)
                return string.char(bit32.band(bit32.rshift(Value, 24), 255), bit32.band(bit32.rshift(Value, 16), 255),
                    bit32.band(bit32.rshift(Value, 8), 255), bit32.band(Value, 255))
            end
            local CRC = {}
            for Index = 0, 255 do
                local Value = Index
                for _ = 1, 8 do Value = bit32.bxor(bit32.rshift(Value, 1), bit32.band(Value, 1) ~= 0 and 3988292384 or 0) end
                CRC[Index] = Value
            end
            local function Chunk(Kind, Data)
                local Value, Text = 4294967295, Kind .. Data
                for Offset = 1, #Text, 65535 do
                    for Index = Offset, math.min(Offset + 65534, #Text) do
                        Value = bit32.bxor(bit32.rshift(Value, 8), CRC[bit32.band(bit32.bxor(Value, string.byte(Text, Index)), 255)])
                    end
                    Yield()
                end
                return Big(#Data) .. Text .. Big(bit32.bnot(Value))
            end
            local Scanlines = buffer.create((Width * 4 + 1) * Height)
            for Row = 0, Height - 1 do buffer.copy(Scanlines, Row * (Width * 4 + 1) + 1, Pixels, Row * Width * 4, Width * 4) end
            local Raw = buffer.tostring(Scanlines)
            local Parts, A, B = { "\120\1" }, 1, 0
            for Offset = 1, #Raw, 65535 do
                local Block = Raw:sub(Offset, Offset + 65534)
                local Count = #Block
                Parts[#Parts + 1] = string.char(Offset + Count > #Raw and 1 or 0, Count % 256, math.floor(Count / 256),
                    (65535 - Count) % 256, math.floor((65535 - Count) / 256)) .. Block
                for Index = 1, Count do A = (A + string.byte(Block, Index)) % 65521 B = (B + A) % 65521 end
                Yield()
            end
            Parts[#Parts + 1] = Big(B * 65536 + A)
            return string.char(137, 80, 78, 71, 13, 10, 26, 10) .. Chunk("IHDR", Big(Width) .. Big(Height) .. "\8\6\0\0\0")
                .. Chunk("IDAT", table.concat(Parts)) .. Chunk("IEND", "")
        end
    end

    local function BuildBackgroundAtlas(Body, Alive)
        local Register = getcustomasset or getsynasset
        assert(Register and type(writefile) == "function", "background.assets_unavailable")
        local Pixels, Width, Height, Columns, Rows, Count, Pending
        local Sheets, Ready, Total = {}, {}, 0
        local function Flush()
            if not Pixels or Count == 0 then return end
            assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
            local SheetWidth = math.min(Columns, Count) * Width
            local SheetHeight = math.ceil(Count / Columns) * Height
            -- A short last row/sheet needs a tightly packed PNG buffer.
            local Packed = Pixels
            if SheetWidth ~= Columns * Width or SheetHeight ~= Rows * Height then
                Packed = buffer.create(SheetWidth * SheetHeight * 4)
                for Y = 0, SheetHeight - 1 do
                    buffer.copy(Packed, Y * SheetWidth * 4, Pixels, Y * Columns * Width * 4, SheetWidth * 4)
                end
            end
            local Path = Library.AssetsFolder .. "/gif-sheet-" .. HttpService:GenerateGUID(false) .. ".png"
            writefile(Path, EncodeBackgroundPng(Packed, SheetWidth, SheetHeight, Alive))
            local Asset = Register(Path)
            assert(type(Asset) == "string" and Asset ~= "", "background.invalid_sheet")
            Sheets[#Sheets + 1] = Asset
            local Loaded = false
            ContentProvider:PreloadAsync({ Asset }, function(_, Status)
                Loaded = Status == Enum.AssetFetchStatus.Success
            end)
            assert(Loaded, "background.gif_sheet_load_failed: " .. #Sheets)
            Ready[#Sheets] = true
            for _, Frame in Pending do Frame.Asset, Frame.Sheet = Asset, #Sheets end
            Pixels, Pending, Count = nil, nil, 0
        end
        local Animation = DecodeBackgroundGif(Body, Alive, function(Frame, W, H)
            Width, Height = W, H
            Total += W * H * 4
            assert(Total <= 256 * 1024 * 1024, "background.gif_texture_budget_exceeded")
            if not Pixels then
                Columns, Rows = math.floor(1024 / W), math.floor(1024 / H)
                Pixels, Pending, Count = buffer.create(Columns * W * Rows * H * 4), {}, 0
            end
            local X, Y = (Count % Columns) * W, math.floor(Count / Columns) * H
            for Row = 0, H - 1 do
                buffer.copy(Pixels, ((Y + Row) * Columns * W + X) * 4, Frame.Pixels, Row * W * 4, W * 4)
            end
            Frame.Offset, Frame.Pixels = Vector2.new(X, Y), nil
            Pending[#Pending + 1] = Frame
            Count += 1
            if Count == Columns * Rows then Flush() end
        end)
        Flush()
        Animation.Atlas, Animation.Sheets, Animation.ReadySheets = true, Sheets, Ready
        return Animation
    end

    local function ResolveBackgroundUrl(Url)
        local Host = string.lower(Url:match("^https?://([^/%?#]+)") or "")
        if Host ~= "pinterest.com" and not Host:match("%.pinterest%.com$") then return Url end
        local Pin = Url:match("^https?://[^/]+/pin/(%d+)/?[%?#]?")
        assert(Pin, "background.pinterest_invalid_pin")
        local Page = SafeHttpGet("https://www.pinterest.com/pin/" .. Pin .. "/", {
            ["User-Agent"] = "Mozilla/5.0",
            ["Accept"] = "text/html",
            ["Accept-Language"] = "en-US,en;q=0.9"
        })
        assert(not Library.Unloaded, "library.unloaded")
        assert(type(Page) == "string" and #Page > 0 and #Page <= 8 * 1024 * 1024,
            "background.pinterest_page_unavailable")
        local function ImageUrl(Value)
            if type(Value) ~= "string" then return nil end
            Value = Value:gsub("&amp;", "&"):gsub("&#38;", "&"):gsub("&#x26;", "&")
                :gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("\\u002[fF]", "/")
                :gsub("\\u0026", "&"):gsub("\\/", "/")
            if Value:sub(1, 2) == "//" then Value = "https:" .. Value end
            local ImageHost = string.lower(Value:match("^https?://([^/%?#]+)") or "")
            if #Value <= 2048 and not Value:find("%s")
                and (ImageHost == "pinimg.com" or ImageHost:match("%.pinimg%.com$")) then return Value end
            return nil
        end
        local TwitterImage
        for Attributes in Page:gmatch("<[mM][eE][tT][aA]%s+([^>]+)>") do
            local Values = {}
            for Name, _, Value in Attributes:gmatch("([%w_:%-]+)%s*=%s*([\"'])(.-)%2") do
                Values[string.lower(Name)] = Value
            end
            local Property = string.lower(Values.property or Values.name or "")
            if Property == "og:image" or Property == "og:image:secure_url" then
                local Image = ImageUrl(Values.content)
                if Image then
                    local Stem = Image:match("^https?://i%.pinimg%.com/[^/]+/(%x%x/%x%x/%x%x/%x+)%.%a+[%?#]?.*$")
                    if Stem and not Image:lower():match("%.gif[%?#]?") then
                        local Original = "https://i.pinimg.com/originals/" .. Stem .. ".gif"
                        local Ok, Gif = pcall(SafeHttpGet, Original, { ["User-Agent"] = "Mozilla/5.0", ["Accept"] = "image/gif" })
                        if Ok and type(Gif) == "string" and (Gif:sub(1, 6) == "GIF87a" or Gif:sub(1, 6) == "GIF89a") then
                            return Original, Gif
                        end
                    end
                    return Image
                end
            elseif Property == "twitter:image" or Property == "twitter:image:src" then
                TwitterImage = ImageUrl(Values.content) or TwitterImage
            end
        end
        assert(TwitterImage, "background.pinterest_image_not_found")
        return TwitterImage
    end

    function Library:LoadBackgroundAsset(Url, Alive)
        assert(Url:match("^https?://[^%s]+$") and #Url <= 2048, "background.invalid_url")
        assert(not Library.Unloaded and not Library.Stopping and (not Alive or Alive()), "background.cancelled")
        local ImageUrl, ResolvedBody = ResolveBackgroundUrl(Url)
        assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
        local Body = ResolvedBody or SafeHttpGet(ImageUrl, {
            ["User-Agent"] = "Mozilla/5.0",
            ["Accept"] = "image/gif,image/jpeg,image/png,*/*;q=0.5"
        })
        assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
        assert(type(Body) == "string", "background.image_download_failed")
        assert(type(Body) == "string" and #Body >= 24 and #Body <= 16 * 1024 * 1024,
            "background.invalid_image")
        local function Read16(Pos)
            assert(Pos > 0 and Pos + 1 <= #Body, "background.truncated_image")
            return string.byte(Body, Pos) * 256 + string.byte(Body, Pos + 1)
        end
        local function Read32(Pos)
            return Read16(Pos) * 65536 + Read16(Pos + 2)
        end
        local Extension, Width, Height, Animation
        if Body:sub(1, 6) == "GIF87a" or Body:sub(1, 6) == "GIF89a" then
            Animation = BuildBackgroundAtlas(Body, Alive)
            Width, Height = Animation.Width, Animation.Height
            local Asset = Animation.Frames[1].Asset
            assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
            return Asset, Width, Height, Animation
        elseif Body:sub(1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10) then
            assert(#Body >= 57 and Body:sub(9, 16) == "\0\0\0\13IHDR"
                and Body:sub(-8, -5) == "IEND", "background.invalid_png")
            Extension, Width, Height = ".png", Read32(17), Read32(21)
        elseif Body:sub(1, 3) == string.char(255, 216, 255) then
            Extension = ".jpg"
            local Pos = 3
            while Pos <= #Body do
                assert(string.byte(Body, Pos) == 255, "background.invalid_jpeg")
                repeat Pos += 1 until Pos > #Body or string.byte(Body, Pos) ~= 255
                assert(Pos <= #Body, "background.truncated_image")
                local Marker = string.byte(Body, Pos)
                Pos += 1
                if Marker == 218 or Marker == 217 then break end
                -- Standalone markers have no length; all other headers are length-prefixed.
                if Marker == 1 or (Marker >= 208 and Marker <= 216) then continue end
                local Length = Read16(Pos)
                assert(Length >= 2 and Pos + Length - 1 <= #Body, "background.truncated_image")
                if Marker >= 192 and Marker <= 207 and Marker ~= 196 and Marker ~= 200 and Marker ~= 204 then
                    assert(Length >= 8, "background.invalid_jpeg")
                    Height, Width = Read16(Pos + 3), Read16(Pos + 5)
                    break
                end
                Pos += Length
            end
            assert(Width and Height, "background.invalid_jpeg")
        else
            error("background.unsupported_format: use GIF, PNG or JPG/JPEG", 0)
        end
        assert(Width > 0 and Height > 0 and Width <= 8192 and Height <= 8192
            and Width * Height <= 16777216, "background.image_too_large")
        local Register = getcustomasset or getsynasset
        assert(type(Register) == "function" and type(writefile) == "function", "background.assets_unavailable")
        local Path = Library.AssetsFolder .. "/background-" .. HttpService:GenerateGUID(false) .. Extension
        assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
        writefile(Path, Body)
        local Asset = Register(Path)
        assert(type(Asset) == "string" and Asset ~= "", "background.invalid_asset")
        local Loaded = false
        ContentProvider:PreloadAsync({ Asset }, function(_, Status)
            Loaded = Status == Enum.AssetFetchStatus.Success
        end)
        assert(Loaded, "background.image_load_failed")
        assert(not Library.Unloaded and (not Alive or Alive()),
            "background.cancelled")
        return Asset, Width, Height, Animation
    end

    -- Run synchronously inside the visible bootstrap Actions queue.
    function Library:PreloadWallpaper(SkipSaved)
        self:InitAutoSave()
        local Config = self.AutoSave.Record and self.AutoSave.Record.Config
        local SavedUrl = Config and Config.UIBackgroundUrl
        if type(SavedUrl) == "string" then SavedUrl = SavedUrl:match("^%s*(.-)%s*$") end
        self.WallpaperRequestedUrl = type(SavedUrl) == "string" and SavedUrl:find("%S") and SavedUrl or nil
        if not SkipSaved and self.WallpaperRequestedUrl then
            if not self.WallpaperAsset or self.WallpaperUrl ~= SavedUrl then
                local Asset, Width, Height, Animation = self:LoadBackgroundAsset(SavedUrl)
                self.WallpaperAsset, self.WallpaperUrl, self.WallpaperAnimation = Asset, SavedUrl, Animation
                self.WallpaperDimensions = Vector2.new(Width, Height)
            end
            return self.WallpaperAsset
        end
        if self.WallpaperAsset then
            if self.BootSession then
                self.BootSession.WallpaperAsset = self.WallpaperAsset
                self.BootSession.WallpaperReady = true
            end
            return self.WallpaperAsset
        end
        local RegisterAsset = getcustomasset or getsynasset
        assert(type(RegisterAsset) == "function" and type(writefile) == "function",
            "wallpaper.custom_assets_unavailable")
        local Path = self.AssetsFolder .. "/menu-wallpaper-gOWofKz.png"
        local function IsPng(Body)
            return type(Body) == "string" and #Body > 8
                and string.sub(Body, 1, 8) == string.char(137, 80, 78, 71, 13, 10, 26, 10)
        end
        local Cached = type(isfile) == "function" and isfile(Path)
            and type(readfile) == "function" and IsPng(readfile(Path))
        if not Cached then
            local Body = SafeHttpGet("https://i.imgur.com/gOWofKz.png")
            assert(not self.Unloaded, "library.unloaded")
            assert(IsPng(Body), "wallpaper.invalid_download")
            writefile(Path, Body)
        end
        if type(readfile) == "function" then
            local HeaderOk, Header = pcall(readfile, Path)
            if HeaderOk and IsPng(Header) and #Header >= 24 then
                local function Read32(Pos)
                    local A, B, C, D = string.byte(Header, Pos, Pos + 3)
                    return ((A * 256 + B) * 256 + C) * 256 + D
                end
                self.WallpaperDimensions = Vector2.new(Read32(17), Read32(21))
            end
        end
        local Asset = RegisterAsset(Path)
        assert(type(Asset) == "string" and #Asset > 0, "wallpaper.invalid_asset")
        local Loaded = false
        ContentProvider:PreloadAsync({ Asset }, function(_, Status)
            Loaded = Status == Enum.AssetFetchStatus.Success
        end)
        assert(not self.Unloaded, "library.unloaded")
        assert(Loaded, "wallpaper.preload_failed")
        self.WallpaperAsset = Asset
        if self.BootSession then
            self.BootSession.WallpaperAsset = Asset
            self.BootSession.WallpaperReady = true
            self.BootSession.WallpaperError = nil
        end
        return Asset
    end
    -- Retry only idempotent asset work, never user callbacks or control construction.
    function Menu.RequireAsset(Load)
        local Error
        for Attempt = 1, 3 do
            assert(not Library.Unloaded and not Library.Stopping, "library.unloaded")
            local Ok, Result = pcall(Load)
            if Ok and Result ~= false then return Result end
            Error = Result
            if Attempt < 3 then task.wait(0.35 * Attempt) end
        end
        error(tostring(Error), 0)
    end

    function Library:PreloadBootstrapWallpaper(Actions)
        local Asset = Menu.RequireAsset(function()
            local Source = self:PreloadWallpaper()
            assert(type(Source) == "string" and Source ~= "", "wallpaper.invalid_asset")
            return Source
        end)
        if Actions then
            Actions:Step(self.WallpaperAnimation and "wallpaper.gif.loaded" or "wallpaper.image.loaded", true, 8)
        end
        return Asset
    end

    -- Image-only effects. Bounded sample pools are reused across slider changes.
    local function MakeWallpaperRenderer(Items, BaseWidth, BaseHeight)
        local Renderer = {
            State = { X = 0, Y = 0, Zoom = 100, Width = 100, Height = 100,
                Rotation = 0, Blur = 0, Pixel = 0, Opacity = 100,
                GifSpeed = 1, GifStart = 0, GifEnd = 100, GifFPS = 60 },
            SourceSize = Library.WallpaperDimensions or Vector2.new(BaseWidth, BaseHeight),
            Pool = {}, PixelPool = {}, Pending = false, Animation = nil, Paused = true
        }
        local Host = MakeFrame({ Parent = Items.WallpaperClip.Instance,
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1, 1), Z = 1 })
        Items.Wallpaper.Instance.Parent = Host.Instance
        Renderer.Pool[1] = Items.Wallpaper
        -- All wallpaper layers share one radius, including layers allocated
        -- later for blur and pixelation. Changing it never rebuilds the image.
        Renderer.Radius, Renderer.Corners = 0, {}
        function Renderer:AddCorner(Object)
            table.insert(self.Corners, Corner(Object, self.Radius).Instance)
        end
        function Renderer:SetRadius(Value)
            local Radius = math.clamp(math.round(Value), 0, 32)
            if Radius == self.Radius then return end
            self.Radius = Radius
            for _, Item in self.Corners do Item.CornerRadius = UDim.new(0, Radius) end
        end
        Renderer:AddCorner(Items.Wallpaper.Instance)
        function Renderer:Queue()
            if Library.Unloaded then return end
            self.Pending = true
            self.Revision = (self.Revision or 0) + 1
            if self.Running or self.Paused or self.Visible == false or self.Loading then return end
            self.Running = true
            Library:Defer(function()
                while self.Pending and not Library.Unloaded and not Library.Stopping
                    and not self.Paused and self.Visible ~= false and not self.Loading and Host.Instance.Parent do
                    self.Pending = false
                    local Ok, Failure = pcall(self.Render, self)
                    if not Ok then
                        warn("[Nemesis] wallpaper render: " .. tostring(Failure))
                        if Library.NativeActions then Library.NativeActions:Fail("background.render_failed", 12) end
                    end
                end
                self.Running = false
            end)
        end
        function Renderer:Set(Key, Value)
            local Ranges = {
                X = { -100, 100 }, Y = { -100, 100 }, Zoom = { 10, 300 },
                Width = { 10, 300 }, Height = { 10, 300 }, Rotation = { -180, 180 },
                Blur = { 0, 24 }, Pixel = { 0, 80 }, Opacity = { 0, 100 },
                GifSpeed = { 0, 4 }, GifStart = { 0, 99 }, GifEnd = { 1, 100 }, GifFPS = { 10, 60 }
            }
            local Range = Ranges[Key]
            if not Range or type(Value) ~= "number" or Value ~= Value then return end
            Value = math.clamp(Value, Range[1], Range[2])
            self.State[Key] = Value
            if Key == "GifStart" or Key == "GifEnd" then self.AnimationTime = 0 end
            self:Queue()
        end
        function Renderer:SetSource(Asset, Width, Height, Animation)
            if Animation and Animation.Atlas then
                if self.AnimatedImage then self.AnimatedImage:Destroy() self.AnimatedImage = nil end
                if self.EditableOutput then self.EditableOutput:Destroy() self.EditableOutput = nil end
                if self.EditableSource then self.EditableSource:Destroy() self.EditableSource = nil end
                self.EditableAsset, self.PixelKey, self.PixelOk = nil, nil, false
                self.AnimationContent, self.BlendPixels = nil, nil
                for _, Image in self.Pool do Image.Instance.Image = "" Image.SourceAsset = nil end
                for _, Image in self.PixelPool do Image.Instance.Image = "" Image.Instance.Visible = false end
                self.Asset, self.SourceSize = Asset, Vector2.new(Width, Height)
                self.AnimationTime, self.AnimationFrame, self.FrameClock = 0, 1, 0
                self.SourceRevision = (self.SourceRevision or 0) + 1
                self.Animation = Animation
                self:SetVisible(self.Visible ~= false)
                return
            end
            self.SourceRevision = (self.SourceRevision or 0) + 1
            self.BlendPixels, self.WasBlended = nil, false
            if self.EditableOutput then self.EditableOutput:Destroy() self.EditableOutput = nil end
            if self.EditableSource then self.EditableSource:Destroy() self.EditableSource = nil end
            self.EditableAsset, self.PixelKey, self.PixelOk = nil, nil, false
            local AnimatedImage = self.AnimatedImage
            local Reuse = Animation and AnimatedImage and AnimatedImage.Size == Vector2.new(Width, Height)
            if not Reuse and AnimatedImage then
                -- The old static first frame remains visible while GPU memory is recycled.
                for _, Image in self.Pool do Image.Instance.Image = self.Asset Image.SourceAsset = self.Asset end
                for _, Image in self.PixelPool do Image.Instance.Visible = false end
                self.AnimatedImage, self.AnimationContent, self.Animation = nil, nil, nil
                AnimatedImage:Destroy()
                AnimatedImage = nil
            end
            local AnimatedContent
            if Animation then
                if not Reuse then
                    AnimatedImage = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(Width, Height) })
                end
                assert(AnimatedImage, "background.gif_editable_image_unavailable")
                local Ok, Failure = pcall(function()
                    AnimatedImage:WritePixelsBuffer(Vector2.zero, Vector2.new(Width, Height), Animation.Frames[1].Pixels)
                    AnimatedContent = Content.fromObject(AnimatedImage)
                end)
                if not Ok then
                    if not Reuse then AnimatedImage:Destroy() end
                    error(Failure, 0)
                end
            end
            self.AnimatedImage, self.Animation = AnimatedImage, Animation
            self.AnimationFrame, self.AnimationTime, self.FrameClock = 1, 0, 0
            self.AnimationContent = AnimatedContent
            self.SmoothUnavailable = false
            self.Asset = Asset
            self.SourceSize = Vector2.new(Width, Height)
            self:SetVisible(self.Visible ~= false)
        end
        Renderer.Tick = function(Delta)
            if Renderer.Paused then return end
            local Animation = Renderer.Animation
            if Library.Unloaded or Library.Stopping or Renderer.Visible == false or Renderer.Loading
                or not Animation or not Host.Instance.Parent or #Animation.Frames < 2 then return end
            local State = Renderer.State
            Renderer.AnimationTime += Delta * State.GifSpeed
            Renderer.FrameClock = (Renderer.FrameClock or 0) + Delta
            if Renderer.FrameClock < 1 / State.GifFPS then return end
            Renderer.FrameClock %= 1 / State.GifFPS
            local Start = Animation.Duration * State.GifStart / 100
            local Finish = math.max(Start + Animation.Duration / 100, Animation.Duration * State.GifEnd / 100)
            local Duration = Finish - Start
            local Finished = Animation.LoopCount > 0 and Renderer.AnimationTime >= Duration * Animation.LoopCount
            local Time = Start + (Finished and (Duration - 0.000001) or Renderer.AnimationTime % Duration)
            local Frame = 1
            while Frame < #Animation.Frames and Time >= Animation.Frames[Frame].Ends do Frame += 1 end
            if Renderer.AnimationFrame == Frame then return end
            local Ok, Failure = pcall(function()
                -- Upload the original RGBA frame, once, only when its index changes.
                Renderer.AnimationFrame = Frame
                Renderer.PixelKey = nil
                if Animation.Atlas then Renderer:Queue()
                else
                    Renderer.AnimatedImage:WritePixelsBuffer(Vector2.zero, Renderer.SourceSize, Animation.Frames[Frame].Pixels)
                    if Renderer.State.Pixel > 1 then Renderer:Queue() end
                end
            end)
            if not Ok then
                Renderer.Animation = nil
                warn("[Nemesis] GIF playback: " .. tostring(Failure))
                if Library.NativeActions then Library.NativeActions:Fail("background.gif_playback_failed", 12) end
            end
        end
        function Renderer:SyncPlayback()
            local Play = self.Visible and not self.Paused and self.Animation and #self.Animation.Frames > 1
            if Play and not self.FrameConnection then
                self.FrameConnection = Library:Connect(RunService.Heartbeat, self.Tick)
            elseif not Play and self.FrameConnection then
                self.FrameConnection:Disconnect()
                local Index = table.find(Library.Connections, self.FrameConnection)
                if Index then table.remove(Library.Connections, Index) end
                Library.UIConnections[self.FrameConnection] = nil
                self.FrameConnection = nil
            end
        end

        -- Closing the window only stops the GIF clock. Keep the last frame,
        -- loaded texture and filter outputs for the next open.
        function Renderer:SetMenuOpen(Open)
            self.Paused = not Open
            self:SyncPlayback()
            if Open and self.Visible and self.Pending and not self.Running then self:Queue() end
        end

        -- Only disabling/replacing the wallpaper or unloading releases its buffers.
        function Renderer:SetVisible(Value)
            self.Visible = Value == true
            Host.Instance.Visible = self.Visible
            self:SyncPlayback()
            if self.Visible then self:Queue() return end
            self.Pending = false
            for _, Image in self.Pool do Image.Instance.Image = "" Image.SourceAsset = nil end
            for _, Image in self.PixelPool do Image.Instance.Image = "" Image.Instance.Visible = false end
            if self.EditableOutput then self.EditableOutput:Destroy() self.EditableOutput = nil end
            if self.EditableSource then self.EditableSource:Destroy() self.EditableSource = nil end
            self.EditableAsset, self.PixelKey = nil, nil
        end

        function Renderer:Render()
            if Library.Unloaded or Library.Stopping or self.Visible == false or self.Loading then return end
            local State = {}
            for Key, Value in self.State do State[Key] = Value end
            local Revision, SourceRevision = self.Revision, self.SourceRevision
            -- Stretch the complete source across the pane; never crop the texture.
            local Width = BaseWidth * State.Zoom * State.Width / 10000
            local Height = BaseHeight * State.Zoom * State.Height / 10000
            Host.Instance.Size = UDim2.fromOffset(Width, Height)
            Host.Instance.Position = UDim2.fromScale(0.5 + State.X / 100, 0.5 + State.Y / 100)
            Host.Instance.Rotation = State.Rotation
            local Pixelated = false
            local PixelContent
            local Columns, Rows = 1, 1
            local Asset = self.Asset or Items.Wallpaper.Instance.Image
            self.Asset = Asset
            local Frame = self.Animation and self.Animation.Atlas and self.Animation.Frames[self.AnimationFrame]
            if Frame then Asset = Frame.Asset end
            if State.Pixel > 1 and Asset ~= "" then
                local Key = Asset .. ":" .. tostring(self.AnimationFrame or 0) .. ":" .. tostring(Width) .. ":" .. tostring(Height) .. ":" .. tostring(State.Pixel)
                if self.PixelKey ~= Key then
                    local Ok, Failure = pcall(function()
                        local Assets = game:GetService("AssetService")
                        if not self.AnimatedImage and self.EditableAsset ~= Asset then
                            local SourceImage = Assets:CreateEditableImageAsync(Content.fromUri(Asset))
                            assert(SourceImage, "background.pixel_memory_unavailable")
                            if Library.Unloaded or Library.Stopping or self.Visible == false or self.Loading
                                or self.SourceRevision ~= SourceRevision then SourceImage:Destroy() return end
                            if self.EditableSource then self.EditableSource:Destroy() end
                            self.EditableSource, self.EditableAsset = SourceImage, Asset
                        end
                        local SourceImage = self.AnimatedImage or self.EditableSource
                        assert(SourceImage, "background.pixel_source_unavailable")
                        local SourceBounds = SourceImage.Size
                        local OutWidth = math.clamp(math.ceil(Width / State.Pixel), 1, 1024)
                        local OutHeight = math.clamp(math.ceil(Height / State.Pixel), 1, 1024)
                        local Output = self.EditableOutput
                        local Reuse = Output and Output.Size == Vector2.new(OutWidth, OutHeight)
                        if not Reuse then Output = Assets:CreateEditableImage({ Size = Vector2.new(OutWidth, OutHeight) }) end
                        assert(Output, "background.pixel_memory_unavailable")
                        local DrawOk, DrawError = pcall(function()
                            local Bounds = Frame and self.SourceSize or SourceBounds
                            local Offset = Frame and Frame.Offset or Vector2.new(0, 0)
                            Output:DrawImageTransformed(Vector2.new(-Offset.X * OutWidth / Bounds.X, -Offset.Y * OutHeight / Bounds.Y),
                                Vector2.new(OutWidth / Bounds.X, OutHeight / Bounds.Y), 0, SourceImage, {
                                    PivotPoint = Vector2.new(0, 0),
                                    CombineType = Enum.ImageCombineType.Overwrite,
                                    SamplingMode = Enum.ResamplerMode.Default
                                })
                            if Library.Unloaded then error("library.unloaded", 0) end
                        end)
                        if not DrawOk then
                            if not Reuse then Output:Destroy() end
                            error(DrawError, 0)
                        end
                        if self.EditableOutput and not Reuse then self.EditableOutput:Destroy() end
                        self.EditableOutput = Output
                    end)
                    if Library.Unloaded or Library.Stopping or self.Visible == false or self.Loading
                        or self.Revision ~= Revision or self.SourceRevision ~= SourceRevision then
                        self.PixelKey = nil
                        return
                    end
                    self.PixelKey, self.PixelOk = Key, Ok and not Library.Unloaded
                    if not Ok and not self.PixelWarned then
                        self.PixelWarned = true
                        if Library.NativeActions then
                            Library.NativeActions:Fail("background.pixel_unavailable", 12)
                        end
                        warn("[Nemesis] pixel blur: " .. tostring(Failure))
                    end
                end
                if self.PixelOk and self.EditableOutput then
                    Pixelated = true
                    PixelContent = Content.fromObject(self.EditableOutput)
                end
            end
            if Library.Unloaded or Library.Stopping or self.Visible == false or self.Loading or self.Revision ~= Revision then return end
            local Samples = { { X = 0, Y = 0, Weight = 1 } }
            local Weight = 1
            if State.Blur > 0 then
                local Radius = 2
                for Y = -Radius, Radius do
                    for X = -Radius, Radius do
                        if X == 0 and Y == 0 then continue end
                        local SampleWeight = math.exp(-(X * X + Y * Y) / 2)
                        table.insert(Samples, { X = X * State.Blur / Radius,
                            Y = Y * State.Blur / Radius, Weight = SampleWeight })
                        Weight += SampleWeight
                    end
                end
            end
            -- Keep URI images separate from EditableImage views. Switching off the
            -- effect restores untouched native image labels instead of rebinding content types.
            local Pool = Pixelated and self.PixelPool or self.Pool
            local InactivePool = Pixelated and self.Pool or self.PixelPool
            for _, Image in InactivePool do Image.Instance.Visible = false end
            local Index = 0
            local Opacity = State.Opacity / 100
            for Row = 0, Rows - 1 do
                for Column = 0, Columns - 1 do
                    local Remaining = Weight
                    for _, Sample in Samples do
                        Index += 1
                        local Image = Pool[Index]
                        if not Image then
                            Image = Library:Create("ImageLabel", {
                                Parent = Host.Instance, BackgroundTransparency = 1, BorderSizePixel = 0,
                                ImageColor3 = Color3.new(1, 1, 1), Active = false, ZIndex = 1
                            })
                            self:AddCorner(Image.Instance)
                            Pool[Index] = Image
                        end
                        local Object = Image.Instance
                        Object.Visible = true
                        Object.Rotation = 0
                        Object.ScaleType = Enum.ScaleType.Stretch
                        Object.ResampleMode = Pixelated and Enum.ResamplerMode.Pixelated or Enum.ResamplerMode.Default
                        Object.AnchorPoint = Vector2.new(0, 0)
                        Object.Position = UDim2.fromOffset(Sample.X, Sample.Y)
                        Object.Size = UDim2.fromScale(1, 1)
                        if Pixelated then
                            Object.ImageContent = PixelContent
                            Object.ImageRectOffset = Vector2.new(0, 0)
                            Object.ImageRectSize = Vector2.new(0, 0)
                        else
                            local Source = self.AnimatedImage or Asset
                            if Image.SourceAsset ~= Source then
                                if self.AnimationContent then Object.ImageContent = self.AnimationContent
                                else Object.Image = Asset end
                                Image.SourceAsset = Source
                            end
                            Object.ImageRectOffset = Frame and Frame.Offset or Vector2.new(0, 0)
                            Object.ImageRectSize = Frame and self.SourceSize or Vector2.new(0, 0)
                        end
                        Remaining -= Sample.Weight
                        -- Front-to-back alpha gives the requested total opacity and normalized kernel weights.
                        local Alpha = Opacity * Sample.Weight / math.max(0.000001, Weight - Opacity * Remaining)
                        SetRest(Object, "ImageTransparency", 1 - math.clamp(Alpha, 0, 1))
                    end
                end
            end
            for Extra = Index + 1, #Pool do Pool[Extra].Instance.Visible = false end
        end
        function Renderer:Prepare()
            assert(not self.Loading and self.Asset and self.Asset ~= "", "wallpaper.not_ready")
            local Animation = self.Animation
            if Animation and Animation.Atlas then
                assert(#Animation.Frames > 0 and #Animation.Sheets > 0, "background.gif_empty")
                for Index, Sheet in Animation.Sheets do
                    assert(Sheet ~= "" and Animation.ReadySheets[Index] == true, "background.gif_sheet_pending")
                end
                for _, Frame in Animation.Frames do
                    assert(Frame.Asset and Frame.Asset == Animation.Sheets[Frame.Sheet], "background.gif_frame_pending")
                end
                local Start = Animation.Duration * self.State.GifStart / 100
                self.AnimationFrame = 1
                while self.AnimationFrame < #Animation.Frames and Animation.Frames[self.AnimationFrame].Ends <= Start do
                    self.AnimationFrame += 1
                end
            end
            -- The window root stays hidden. Render the first frame before starting the GIF clock.
            self.Visible, Host.Instance.Visible, self.Pending = true, true, false
            local Revision = self.Revision
            self:Render()
            assert(Revision == self.Revision and not self.Loading, "wallpaper.render_pending")
            assert(self.State.Pixel <= 1 or self.PixelOk, "wallpaper.pixel_filter_failed")
        end
        Library:OnUnload(function()
            Renderer:SetVisible(false)
            Renderer.Animation, Renderer.BlendPixels = nil, nil
            Library.WallpaperAnimation = nil
            if Renderer.AnimatedImage then Renderer.AnimatedImage:Destroy() Renderer.AnimatedImage = nil end
            if Renderer.EditableOutput then Renderer.EditableOutput:Destroy() Renderer.EditableOutput = nil end
            if Renderer.EditableSource then Renderer.EditableSource:Destroy() Renderer.EditableSource = nil end
        end, "ui")
        return Renderer
    end


    -- A dedicated protected GUI root isolates our local sounds from game-owned
    -- SoundService containers/groups. Roblox master volume still applies.
    function Library:EnsureAudioContainer()
        assert(not self.Unloaded, "library.unloaded")
        local Parent, Provider = GetSafeGui()
        if not self.AudioHolder then
            self.AudioHolder = self:Create("ScreenGui", {
                Parent = Parent, ResetOnSpawn = false, IgnoreGuiInset = true,
                ZIndexBehavior = Enum.ZIndexBehavior.Global,
                DisplayOrder = self.PopupHolder.Instance.DisplayOrder + 1,
                Enabled = true
            })
            self.AudioFolder = self:Create("Folder", { Parent = self.AudioHolder.Instance })
        elseif self.AudioHolder.Instance.Parent ~= Parent then
            ProtectGui(self.AudioHolder.Instance)
            self.AudioHolder.Instance.Parent = Parent
        end
        self.AudioGuiProvider = Provider
        assert(self.AudioHolder.Instance:IsDescendantOf(Parent)
            and self.AudioFolder.Instance.Parent == self.AudioHolder.Instance, "audio.container_unavailable")
        return self.AudioFolder.Instance
    end

    -- Cached, quiet UI feedback owned by the dedicated HUI audio container.
    Library.UISounds = {}
    Library.UISoundDefinitions = {
        { Key = "Bootstrap", File = "ui-bootstrap-1796335803624.wav", Volume = 0.20,
            Url = "https://www.image2url.com/r2/default/audio/1796335803624-64c1b569-9a63-4bfc-a443-d9a9a7dabcfa.wav" },
        { Key = "Toggle", File = "ui-toggle-1796335424520.wav", Volume = 0.25,
            Url = "https://www.image2url.com/r2/default/audio/1796335424520-db3e35d2-9f6f-4dd8-99d0-facfd906c943.wav" }
    }
    function Library:PreloadUISounds(Actions)
        self.LastUISoundError = nil
        local Container
        local function Mount()
            Container = self:EnsureAudioContainer()
        end
        local Mounted, MountError
        if Actions then Mounted, MountError = Actions:Run("audio.mount", Mount, 8)
        else Mounted, MountError = pcall(Mount) end
        if not Mounted then self.LastUISoundError = tostring(MountError) return end
        local Register = getcustomasset or getsynasset
        local function IsWav(Body)
            return type(Body) == "string" and #Body >= 44 and #Body <= 16 * 1024 * 1024
                and Body:sub(1, 4) == "RIFF" and Body:sub(9, 12) == "WAVE"
        end
        for _, Definition in self.UISoundDefinitions do
            if self.Unloaded then return end
            if self.UISounds[Definition.Key] then continue end
            local function Load()
                assert(type(Register) == "function" and type(writefile) == "function", "audio.custom_assets_unavailable")
                local Path = self.AssetsFolder .. "/" .. Definition.File
                local Body
                if type(readfile) == "function" then
                    local Ok, Cached = pcall(readfile, Path)
                    if Ok and IsWav(Cached) then Body = Cached end
                end
                if not Body then
                    Body = SafeHttpGet(Definition.Url, {
                        ["User-Agent"] = "Mozilla/5.0",
                        ["Accept"] = "audio/wav,audio/*;q=0.9,*/*;q=0.5",
                        ["Referer"] = "https://www.image2url.com/"
                    })
                    assert(not self.Unloaded, "library.unloaded")
                    assert(IsWav(Body), "audio.invalid_download")
                    writefile(Path, Body)
                end
                local Asset = Register(Path)
                assert(type(Asset) == "string" and Asset ~= "", "audio.invalid_asset")
                local Sound = self:Create("Sound", {
                    Parent = Container, SoundId = Asset,
                    Volume = Definition.Volume, Looped = false, PlayOnRemove = false
                }).Instance
                Sound.SoundGroup = nil
                self.ExternalInstances[Sound] = true
                local Loaded = false
                local Ok, Failure = pcall(function()
                    ContentProvider:PreloadAsync({ Sound }, function(_, Status)
                        Loaded = Status == Enum.AssetFetchStatus.Success
                    end)
                    assert(not self.Unloaded, "library.unloaded")
                    assert(Loaded or Sound.IsLoaded, "audio.preload_failed")
                end)
                if not Ok then
                    self.ExternalInstances[Sound] = nil
                    Sound:Destroy()
                    error(Failure, 0)
                end
                self.UISounds[Definition.Key] = Sound
            end
            if Actions then
                local Ok, Failure = Actions:Run("audio.preload." .. string.lower(Definition.Key), function() Menu.RequireAsset(Load) end, 8)
                if not Ok then
                    self.LastUISoundError = tostring(Failure)
                    Actions:Fail("audio." .. string.lower(Definition.Key) .. ": preload failed", 12)
                end
            else
                local Ok, Failure = pcall(Load)
                if not Ok then warn("[Nemesis] UI audio: " .. tostring(Failure)) end
            end
        end
    end
    function Library:PlayUISound(Key)
        local Session = self.BootSession
        if self.Unloaded or not Session or not Session.UIBootCompleted then return false end
        local function Report(Reason)
            self.LastUISoundError = Reason
            if self.NativeActions then self.NativeActions:Fail("audio." .. string.lower(Key) .. ": " .. Reason, 12) end
            warn("[Nemesis] UI audio " .. Key .. ": " .. Reason)
        end
        local Sound = self.UISounds[Key]
        if not Sound or not Sound.Parent then Report("not loaded") return false end
        self.UISoundPlayRevisions = self.UISoundPlayRevisions or {}
        local Revision = (self.UISoundPlayRevisions[Key] or 0) + 1
        self.UISoundPlayRevisions[Key] = Revision
        local Ok, Failure = pcall(function()
            local Container = self:EnsureAudioContainer()
            if Sound.Parent ~= Container then Sound.Parent = Container end
            Sound.SoundGroup = nil
            assert(Sound.IsLoaded, "decoder not ready")
            Sound:Stop()
            Sound.TimePosition = 0
            Sound:Play()
        end)
        if not Ok then Report(tostring(Failure)) return false end
        self:Delay(0.1, function()
            if self.Unloaded or self.UISoundPlayRevisions[Key] ~= Revision or not Sound.Parent then return end
            if not Sound.IsPlaying then Report("playback did not start") end
        end)
        return true
    end
    local function AnimateResetIcon(Glyph)
        if Library.Unloaded or not Glyph or not Glyph.Instance.Parent then return end
        if Glyph.ResetTween then Glyph.ResetTween:Cancel() end
        Glyph.ResetRevision = (Glyph.ResetRevision or 0) + 1
        local Revision = Glyph.ResetRevision
        local Start = Glyph.Instance.Rotation % 360
        Glyph.Instance.Rotation = Start
        Glyph.ResetTween = Library:Tween({ Rotation = Start - 360 },
            TweenInfo.new(0.38, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), Glyph.Instance)
        Library:Delay(0.4, function()
            if Glyph.ResetRevision ~= Revision or not Glyph.Instance.Parent then return end
            Glyph.Instance.Rotation = 0
            Glyph.ResetTween = nil
        end)
    end


    local function FormatSliderNumber(Value)
        local Text = string.format("%.14g", Value)
        if not Text:find(".", 1, true) then
            local Mantissa, Exponent = Text:match("^(.-)([eE].+)$")
            Text = Mantissa and (Mantissa .. ".0" .. Exponent) or (Text .. ".0")
        end
        return Text
    end

    local function ParseSliderNumber(Text, Suffix)
        Text = tostring(Text):match("^%s*(.-)%s*$")
        Suffix = Suffix or ""
        if Suffix ~= "" and Text:sub(-#Suffix) == Suffix then
            Text = Text:sub(1, -#Suffix - 1):match("^%s*(.-)%s*$")
        end
        local Value = tonumber((Text:gsub(",", ".")))
        if not Value or Value ~= Value or Value == math.huge or Value == -math.huge then return nil end
        return Value
    end

    local function NormalizeSliderNumber(Value, Min, Max, Step)
        Value = tonumber(Value)
        if not Value or Value ~= Value or Value == math.huge or Value == -math.huge then return nil end
        Step = tonumber(Step) or 1
        if Step <= 0 or Step ~= Step or Step == math.huge then Step = 1 end
        local Clamped = math.clamp(Value, Min, Max)
        local Rounded = math.floor(Clamped / Step + 0.5) * Step
        if Rounded ~= Rounded or Rounded == math.huge or Rounded == -math.huge then return Clamped end
        return math.clamp(tonumber(string.format("%.14g", Rounded)), Min, Max)
    end

    local function BindSliderValueEditor(Input, Read, Commit, Display, Live)
        local Object = Input.Instance
        local Editing, Cancelled, Writing = false, false, false
        local Original
        Live = Live ~= false
        Object.MultiLine = false
        Object.TextEditable = true
        Object.TextTruncate = Enum.TextTruncate.AtEnd
        Object.TextColor3 = Menu.NavInk
        Object.TextStrokeColor3 = Menu.Black
        SetRest(Object, "TextStrokeTransparency", 0.45)
        Input:ChangeItemTheme({ TextColor3 = function() return Menu.NavInk end })
        if Input.FocusLine then
            Input.FocusLine:ChangeItemTheme({ BackgroundColor3 = function() return Menu.Edge end })
            Input.FocusLine.Instance.BackgroundColor3 = Menu.Edge
            Input.FocusLine.Instance.Size = UDim2.new(1, 0, 0, 2)
        end
        Input:Connect("Focused", function()
            Editing, Cancelled = true, false
            Object.TextTruncate = Enum.TextTruncate.None
            Original = Read()
            Writing = true
            Object.Text = Original
            Writing = false
            Library:Defer(function()
                if not Library.Unloaded and Object.Parent and Object:IsFocused() then
                    Object.CursorPosition = #Object.Text + 1
                    Object.SelectionStart = 1
                end
            end)
        end)
        Library:Connect(Object:GetPropertyChangedSignal("Text"), function()
            if Editing and not Writing and Live and not Library.Unloaded then Commit(Object.Text) end
        end)
        Input:Connect("InputBegan", function(Event)
            if Event.KeyCode == Enum.KeyCode.Escape then
                Cancelled = true
                Object:ReleaseFocus(false)
            end
        end)
        Input:Connect("FocusLost", function(_, Event)
            if not Editing or Library.Unloaded then return end
            local Text = Object.Text
            Editing = false
            local Escape = Cancelled or (Event and Event.KeyCode == Enum.KeyCode.Escape)
            if Escape then
                if Live and Original then Commit(Original) end
            else
                Commit(Text)
            end
            if Object.Parent then
                Object.Text = Display()
                Object.TextTruncate = Enum.TextTruncate.AtEnd
            end
        end)
        return function(Text)
            if not Editing then Object.Text = Text end
        end
    end


    -- Text on glass has a fine dark edge so bright scenes stay readable.
    function Menu.Text(Parent, Text, Size, Color, Pos, Bounds, Z, Face, Align)
        local Label = MakeText({
            Parent = Parent, Text = Text, TextSize = Size, Pos = Pos, Size = Bounds,
            Z = Z, Align = Align or Enum.TextXAlignment.Center, Truncate = true
        })
        Label:ChangeItemTheme({ TextColor3 = function() return Color end })
        local Object = Label.Instance
        Object.TextColor3, Object.FontFace = Color, Face or Menu.Plain
        Object.TextStrokeColor3 = Menu.Black
        if Face == Menu.FunctionFace then
            Object.TextStrokeColor3 = Color3.fromRGB(19, 15, 20)
            SetRest(Object, "TextStrokeTransparency", 0.35)
        else
            SetRest(Object, "TextStrokeTransparency", 0.48)
        end
        return Label
    end

    function Menu.EdgeStroke(Parent, Color, Thickness)
        local Key = type(Color) == "string" and Color
        local Stroke = Library:Create("UIStroke", {
            Parent = Parent, Color = Key and Menu[Key] or Color, Thickness = Thickness,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            LineJoinMode = Enum.LineJoinMode.Round, Transparency = 0
        })
        if Key then Menu.Watch(Key, Stroke.Instance, "Color") end
        return Stroke
    end

    -- Triangles use two gradient masks so they never depend on icon downloads or fallback glyphs.
    function Menu.Triangle(Parent, Direction, Z, Side, Color)
        local Left = Direction < 0
        local Mark = MakeFrame({ Parent = Parent, Z = Z + 1, Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(Side, Side) })
        local Parts = {}
        for Index = 1, 2 do
            local Half = MakeFrame({ Parent = Mark.Instance, Z = Z + 1, Raw = Color,
                Pos = UDim2.fromScale(0, (Index - 1) / 2), Size = UDim2.fromScale(1, 0.5) })
            Library:Create("UIGradient", {
                Parent = Half.Instance,
                Rotation = (Left and 180 or 0) + (Index == 1 and -1 or 1) * Direction * 63.435,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.475, 0),
                    NumberSequenceKeypoint.new(0.525, 1), NumberSequenceKeypoint.new(1, 1)
                })
            })
            Parts[Index] = Half
        end
        return Mark, Parts
    end

    function Menu.Arrow(Parent, Direction, Z, Action, Compact)
        local Left = Direction < 0
        local Color = Compact and Menu.NavInk or Menu.Black
        local Hit = MakeButton({ Parent = Parent, Z = Z,
            Anchor = Vector2.new(Left and 0 or 1, 0.5), Pos = UDim2.fromScale(Left and 0 or 1, 0.5),
            Size = UDim2.new(0, Compact and 26 or 36, 1, 0) })
        local Mark, Parts = Menu.Triangle(Hit.Instance, Direction, Z, Compact and 12 or 22, Color)
        local Arrow = { Hit = Hit, Mark = Mark }
        local Hovering = false
        local function Refresh()
            local Alpha = Arrow.Enabled and 0 or 0.82
            for _, Half in Parts do
                SetRest(Half.Instance, "BackgroundTransparency", Alpha)
                Half:Tween({ BackgroundColor3 = Hovering and Arrow.Enabled and Menu.Ink or Color })
            end
        end
        function Arrow:Enable(Enabled)
            if self.Enabled == Enabled then return end
            self.Enabled = Enabled
            Hit.Instance.Selectable = Enabled
            Refresh()
        end
        Hit:OnHover(function() Hovering = true Refresh() end, function() Hovering = false Refresh() end)
        Hit:Connect("Activated", function()
            if not Arrow.Enabled then return end
            Mark.Instance.Position = UDim2.new(0.5, 4 * Direction, 0.5, 0)
            Mark:Tween({ Position = UDim2.fromScale(0.5, 0.5) }, TweenInfo.new(0.16, Enum.EasingStyle.Quad))
            Action(Direction)
        end)
        return Arrow
    end

    function Menu.Strip(Parent, Y, BaseWidth)
        local Bar = MakeFrame({ Parent = Parent, Pos = UDim2.new(0.5, 0, 0, Y),
            Anchor = Vector2.new(0.5, 0), Size = UDim2.fromOffset(BaseWidth, 41),
            Raw = Menu.Bar, Round = 13, Z = 20 })
        Bar.Stroke = Menu.EdgeStroke(Bar.Instance, "Outline", 2)
        local Scroll = Library:Create("ScrollingFrame", {
            Parent = Bar.Instance, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
            ScrollingDirection = Enum.ScrollingDirection.X, ElasticBehavior = Enum.ElasticBehavior.Never,
            CanvasSize = UDim2.fromOffset(0, 0), Active = true, ClipsDescendants = true, ZIndex = 21
        })
        local Strip = { Bar = Bar, Scroll = Scroll, BaseWidth = BaseWidth }
        Strip.Indicator = MakeFrame({ Parent = Scroll.Instance, Raw = Menu.Selected,
            Round = 11, Z = 22, Size = UDim2.fromOffset(0, 37) })
        Menu.Watch("Selected", Strip.Indicator.Instance, "BackgroundColor3")
        local function Shift(Delta)
            Scroll.Instance.CanvasPosition = Vector2.new(math.clamp(
                Scroll.Instance.CanvasPosition.X + Delta * Strip.Step, 0, Strip.Limit), 0)
        end
        Strip.Left = Menu.Arrow(Bar.Instance, -1, 26, Shift)
        Strip.Right = Menu.Arrow(Bar.Instance, 1, 26, Shift)
        function Strip:Edges()
            local X = Scroll.Instance.CanvasPosition.X
            self.Left:Enable(X > 0)
            self.Right:Enable(X < (self.Limit or 0) - 0.5)
        end
        Library:Connect(Scroll.Instance:GetPropertyChangedSignal("CanvasPosition"), function() Strip:Edges() end)
        return Strip
    end

    function Menu.Cell(Strip, Caption, OnSelect, Status)
        local Holder = MakeFrame({ Parent = Strip.Scroll.Instance, Z = 22 })
        local Fill = MakeFrame({ Parent = Holder.Instance, Pos = UDim2.fromOffset(2, 0),
            Size = UDim2.new(1, -4, 1, 0), Raw = Menu.Selected, Alpha = 1, Round = 11, Z = 22 })
        local Rule = MakeFrame({ Parent = Holder.Instance, Pos = UDim2.new(0, 0, 0.5, -10),
            Size = UDim2.fromOffset(2, 20), Raw = Color3.fromRGB(69, 65, 69), Z = 23 })
        local Label = Menu.Text(Holder.Instance, Caption, 22, Menu.NavInk, UDim2.fromOffset(6, 0),
            UDim2.new(1, -12, 1, 0), 23, Menu.Round)
        local Hit = MakeButton({ Parent = Holder.Instance, Z = 25 })
        Library.VirtualInput.Objects[Hit.Instance].TabStrip = Strip.Scroll.Instance
        Hit:Connect("Activated", OnSelect)
        local Cell = { Holder = Holder, Fill = Fill, Label = Label, Rule = Rule, Hit = Hit }
        Cell.Width = math.clamp(math.ceil(MeasureText(Caption, 22, 2000, Menu.Round).X) + 34, 100, 260)
        function Cell:Select(Active, Instant)
            self.Selected = Active
            local Alpha = self.Hovering and not Active and 0.68 or 1
            if self.HoverAlpha == Alpha then return end
            self.HoverAlpha = Alpha
            if self.HoverTween then self.HoverTween:Cancel() self.HoverTween = nil end
            Library:StampResting(Fill.Instance, "BackgroundTransparency", Alpha)
            if Instant or Fill.Instance.BackgroundTransparency == Alpha then
                Fill.Instance.BackgroundTransparency = Alpha
            else
                self.HoverTween = Fill:Tween({ BackgroundTransparency = Alpha },
                    TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out))
            end
        end
        function Cell:Status(Preset)
            if Preset and not self.Icon then
                self.Icon = MakeImage({ Parent = Holder.Instance, Icon = Preset.Icon, Raw = Preset.Color,
                    Pos = UDim2.fromOffset(9, 10), Size = UDim2.fromOffset(17, 17), Z = 23 })
            end
            if self.Icon then
                self.Icon.Instance.Visible = Preset ~= nil
                if Preset then
                    ApplyIcon(self.Icon.Instance, Preset.Icon)
                    self.Icon.Instance.ImageColor3 = Preset.Color
                end
            end
            Label.Instance.Position = UDim2.fromOffset(Preset and 28 or 6, 0)
            Label.Instance.Size = UDim2.new(1, Preset and -36 or -12, 1, 0)
        end
        Cell:Status(Status)
        Hit:OnHover(function() Cell.Hovering = true Cell:Select(Cell.Selected) end,
            function() Cell.Hovering = false Cell:Select(Cell.Selected) end)
        return Cell
    end

    function Menu.Layout(Strip, Cells, Active, Main, Animate)
        local Count = #Cells
        Strip.Bar.Instance.Visible = Count > 0
        if Count == 0 then return end
        local Unit = 0
        for _, Cell in Cells do Unit = math.max(Unit, Cell.Width) end
        local Slots = math.max(Count, Main and 1 or 2)
        local Width = math.clamp(Unit * Slots + 4, Strip.BaseWidth, Library.WindowWidth - 104)
        local Overflow = Unit * Slots > Width - 4
        local Pad = Overflow and 36 or 2
        local View = Width - 2 * Pad
        local Step = Overflow and Unit or View / Slots
        local Scroll = Strip.Scroll.Instance
        Strip.Bar.Instance.Size = UDim2.fromOffset(Width, 41)
        Strip.Left.Hit.Instance.Visible, Strip.Right.Hit.Instance.Visible = Overflow, Overflow
        Scroll.Position, Scroll.Size = UDim2.fromOffset(Pad, 2), UDim2.fromOffset(View, 37)
        Scroll.ScrollingEnabled = Overflow
        local X = Scroll.CanvasPosition.X
        for Index, Cell in Cells do
            local Start, Finish = math.round((Index - 1) * Step), math.round(Index * Step)
            Cell.Holder.Instance.Visible = true
            Cell.Holder.Instance.Position = UDim2.fromOffset(Start, 0)
            Cell.Holder.Instance.Size = UDim2.fromOffset(Finish - Start, 37)
            Cell.Rule.Instance.Visible = Index > 1 and Cell ~= Active and Cells[Index-1] ~= Active
            Cell:Select(Cell == Active, not Animate)
            if Cell == Active then
                X = math.clamp(X, Finish - View, Start)
                local Position = UDim2.fromOffset(Start + 2, 0)
                local Size = UDim2.fromOffset(Finish - Start - 4, 37)
                if Strip.At ~= Position or Strip.Bounds ~= Size then
                    if Strip.Motion then Strip.Motion:Cancel() end
                    if Animate and Strip.At then
                        Strip.Motion = Strip.Indicator:Tween({ Position = Position, Size = Size },
                            TweenInfo.new(0.17, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut))
                    else
                        Strip.Indicator.Instance.Position, Strip.Indicator.Instance.Size = Position, Size
                    end
                    Strip.At, Strip.Bounds = Position, Size
                end
            end
        end
        local Canvas = math.max(View, math.round(Count * Step))
        Strip.Step, Strip.Limit = math.round(Step), Canvas - View
        Scroll.CanvasSize = UDim2.fromOffset(Canvas, 0)
        Scroll.CanvasPosition = Vector2.new(math.clamp(X, 0, Strip.Limit), 0)
        Strip:Edges()
    end

    -- Search destinations are independent of the visible page and its layout.
    do
        local Letters = { ["Ё"] = "ё" }
        for Code = 0x410, 0x42F do Letters[utf8.char(Code)] = utf8.char(Code + 32) end
        local function Fold(Text)
            local Value = string.lower(Text)
            if Value:find("[\208\209]") then Value = Value:gsub(utf8.charpattern, Letters) end
            return Value
        end
        local function Path(Section)
            local Page = Section.SubTab
            local Root = Page.ParentSub or Page
            local Names = { Page.Tab.Name }
            local function Add(Name)
                if Name and Name ~= "" and Name ~= Names[#Names] then table.insert(Names, Name) end
            end
            Add(Root.Name)
            Add(Page.PageName)
            if Section.Items.Header.Instance.Visible then Add(Section.Name) end
            return table.concat(Names, "  /  ")
        end
        function Menu.FindFunctions(Window, Text)
            local Query = Fold(Text:match("^%s*(.-)%s*$"))
            local Results, Groups = {}, {}
            if Query == "" then return Results, false end
            local function Add(Row, Name, Button)
                local Key = Fold(Name)
                local At = Key:find(Query, 1, true)
                if not At then return end
                -- Same-name toggle/slider pairs share one destination only within their section.
                local Section = Row.Section
                if not Button then
                    local Seen = Groups[Section]
                    if not Seen then Seen = {} Groups[Section] = Seen end
                    if Seen[Key] then
                        table.insert(Seen[Key].Rows, Row)
                        return
                    end
                end
                local Result = { Name = Name, Path = Path(Section), Row = Row, Rows = { Row }, Button = Button,
                    Rank = Key == Query and 1 or (At == 1 and 2 or 3), Order = #Results + 1 }
                if not Button then Groups[Section][Key] = Result end
                table.insert(Results, Result)
            end
            for _, Row in Library.Searchables do
                if Row.Window ~= Window or not Row.Section or Row.Visible == false or not Row.Frame.Instance.Parent then continue end
                if Row.SearchButtons then
                    for _, Button in Row.SearchButtons do Add(Row, Button.Name, Button) end
                elseif Row.SearchLabel then
                    Add(Row, Row.Name)
                end
            end
            table.sort(Results, function(A, B)
                if A.Rank == B.Rank then return A.Order < B.Order end
                return A.Rank < B.Rank
            end)
            return Results, true
        end
    end

    -- The search view lives in the same content rectangle as a tab. Move the
    -- real controls, keeping their callbacks, values and bindings in one place.
    function Menu.SearchGrid(Window, Items)
        local Gap = Library.WindowLayout.ColumnGap
        local Width = math.floor((Window.ContentW - 2 * Gap) / 3)
        local List = { Matches = {}, Mounted = {}, Index = 1, Open = false }
        local Scroll = Library:Create("ScrollingFrame", {
            Parent = Items.Content.Instance, Size = UDim2.fromOffset(Window.ContentW, Window.ContentH),
            Visible = false, Active = true, BackgroundTransparency = 1, BorderSizePixel = 0,
            ClipsDescendants = true, ScrollingDirection = Enum.ScrollingDirection.Y,
            ElasticBehavior = Enum.ElasticBehavior.Never, ScrollBarImageColor3 = Menu.Edge,
            ScrollBarImageTransparency = 0.68, ScrollBarThickness = 0,
            CanvasSize = UDim2.fromOffset(0, 0), ZIndex = 3
        })
        local View = Scroll.Instance
        Menu.Watch("Edge", View, "ScrollBarImageColor3")
        local Empty = Menu.Text(View, "No matches", 20, Menu.Ink, UDim2.fromOffset(0, 14),
            UDim2.new(1, 0, 0, 32), 5, Menu.Round)
        local Mark = MakeFrame({ Parent = View, Raw = Menu.NavInk, Round = 1, Z = 6 })
        List.Scroll, List.Empty, List.Mark = Scroll, Empty, Mark
        local function Restore(Object, Prior)
            if Object.Parent ~= View then return end
            Library.VirtualInput:ReleaseUnder(Object)
            if Prior.Parent.Parent then
                Object.Parent = Prior.Parent
                Object.Position, Object.Size = Prior.Position, Prior.Size
            end
        end
        function List:Hide()
            if not self.Open then return end
            self.Open, self.Matches, self.Index = false, {}, 1
            View.Visible = false
            Library.VirtualInput:Block(View, true)
            for Object, Prior in self.Mounted do Restore(Object, Prior) end
            table.clear(self.Mounted)
            Library.VirtualInput.Searching = nil
            if Window.Current then Window.Current.Items.Page.Instance.Visible = true end
        end
        function List:Select(Index, Reveal)
            if not self.Open or #self.Matches == 0 then return end
            self.Index = math.clamp(Index, 1, #self.Matches)
            local Match = self.Matches[self.Index]
            Mark.Instance.Position = UDim2.fromOffset(Match.X, Match.Y + 6)
            Mark.Instance.Size = UDim2.fromOffset(2, math.max(4, Match.Height - 12))
            Mark.Instance.Visible = true
            if Reveal then
                local Scale = Library:GetScreenScale()
                local Top = View.CanvasPosition.Y
                local Upper, Lower = Match.Y * Scale, (Match.Y + Match.Height - Window.ContentH) * Scale
                View.CanvasPosition = Vector2.new(0, math.max(0, math.min(Upper, math.max(Top, Lower))))
            end
        end
        function List:Show(Matches)
            local V = Library.VirtualInput
            V.Searching = true
            V:Block(View, false)
            if Window.Current then Window.Current.Items.Page.Instance.Visible = false end
            self.Open, self.Matches, self.Index = true, Matches, 1
            Mark.Instance.Visible = false
            Empty.Instance.Visible = #Matches == 0
            View.Visible = true
            local Keep = {}
            local function Mount(Object, X, Y, W, H)
                local Prior = self.Mounted[Object]
                if not Prior then
                    Prior = { Parent = Object.Parent, Position = Object.Position, Size = Object.Size }
                    Object.Parent = View
                end
                Keep[Object] = Prior
                Object.Position = UDim2.fromOffset(X, Y)
                Object.Size = UDim2.fromOffset(W, H)
            end
            -- Each group of three shares one baseline per control. For a
            -- toggle + slider result, the slider sits in the next slot below it.
            local Height, First = 2, 1
            while First <= #Matches do
                -- A page-wide result starts a new line and cannot share it.
                local Wide = Matches[First].Row.Section.FullWidth
                local Last = First
                while not Wide and Last < #Matches and Last < First + 2
                    and not Matches[Last + 1].Row.Section.FullWidth do
                    Last += 1
                end
                local Slots = {}
                for Index = First, Last do
                    local Match = Matches[Index]
                    local Button = Match.Button
                    if Button then
                        local H = (Button.TextOnly and 30 or 22) + Button.CaptionHeight + 10
                        Slots[1] = math.max(Slots[1] or 0, H)
                    else
                        for N, Row in Match.Rows do
                            Slots[N] = math.max(Slots[N] or 0, Row.Height)
                        end
                    end
                end
                local Bottom = Height
                for Index = First, Last do
                    local Match = Matches[Index]
                    local X = math.round((Index - First) * (Window.ContentW - Width) / 2)
                    local Y = Height
                    Match.X, Match.Y = X, Y
                    local Button = Match.Button
                    if Button then
                        local H = Button.TextOnly and 30 or 22
                        local Pad = math.floor((Slots[1] - H - Button.CaptionHeight) / 2)
                        local W = Width - 30
                        if Button.FitCaption then W = math.min(W, Button.Items.Frame.Instance.Size.X.Offset) end
                        Mount(Button.Items.Frame.Instance, X + math.round((Width - W) / 2), Y + Pad, W, H)
                        Y += Slots[1]
                    else
                        for N, Row in Match.Rows do
                            local Pad = math.floor((Slots[N] - Row.Height) / 2)
                            Mount(Row.Frame.Instance, X, Y + Pad, Wide and Window.ContentW or Width, Row.Height)
                            Y += Slots[N]
                        end
                    end
                    Match.Height = Y - Match.Y
                    Bottom = math.max(Bottom, Y)
                end
                Height = Bottom + 2
                First = Last + 1
            end
            for Object, Prior in self.Mounted do
                if not Keep[Object] then Restore(Object, Prior) end
            end
            self.Mounted = Keep
            View.CanvasSize = UDim2.fromOffset(0, Height)
            View.ScrollingEnabled = Height > Window.ContentH
            View.ScrollBarThickness = View.ScrollingEnabled and 3 or 0
            View.CanvasPosition = Vector2.zero
        end
        return List
    end

    -- A small native rendering of the same hood keeps the red face and eyes
    -- together when a client cannot display the original 96px texture.
    function Menu.DrawLocalHood(Mark, FaceColor, Level, HoodColor)
        Level = Level or 0
        local Ink = HoodColor or Color3.fromRGB(9, 10, 13)
        local Root = MakeFrame({ Parent = Mark, Size = UDim2.fromOffset(32, 32), Clip = true, Z = Level + 2 })
        local function Shape(X, Y, W, H, Radius, Color, Z, Rotation)
            local Piece = MakeFrame({ Parent = Root.Instance, Anchor = Vector2.new(0.5, 0.5),
                Pos = UDim2.fromOffset(X, Y), Size = UDim2.fromOffset(W, H),
                Raw = Color, Round = Radius, Z = Level + Z })
            if Rotation then Piece.Instance.Rotation = Rotation end
        end
        -- Cloak, pointed crown and the two sides of the cowl.
        Shape(18, 26, 22, 12, 2, Ink, 1)
        Shape(18, 11, 11, 11, 3, Ink, 1, 45)
        Shape(18, 17, 20, 20, 10, Ink, 1)
        Shape(10, 23, 5, 17, 2, Ink, 1, 7)
        Shape(26, 23, 5, 17, 2, Ink, 1, -7)
        -- Forehead, jaw, eye sockets and teeth.
        Shape(18, 16, 14, 14, 7, FaceColor, 2)
        Shape(18, 22, 10, 6, 1, FaceColor, 2)
        for _, Sign in { -1, 1 } do
            Shape(18 + 3.25 * Sign, 18, 4, 5, 2, Ink, 3, 22 * Sign)
            Shape(18 + 1.5 * Sign, 24.5, 1, 2, 0, Ink, 3)
        end
        return Root
    end

    function Menu.DrawScythe(Parent, Color, Level, Size)
        -- Path2D pixel offsets and thickness stay in screen pixels under UIScale.
        -- Express the curve AND both tangents in the hood's 32-unit coordinate space.
        local function At(X, Y) return UDim2.fromScale(X / 32, Y / 32) end
        local Blade = {}
        local function Segment(Width, Points, Z)
            local Weight = Width * Size / 32
            local Path = Library:Create("Path2D", {
                Parent = Parent, Thickness = Weight, ZIndex = Z or Level, Color3 = Color, Visible = true
            })
            Path.Instance:SetControlPoints(Points)
            table.insert(Blade, { Path = Path, Width = Weight })
        end
        local P = Path2DControlPoint.new
        -- The staff extends under the cloak so rounding cannot open a gap.
        Segment(1.6, { P(At(11, 22)), P(At(1, 5)) }, Level - 3)
        Segment(2.5, { P(At(1, 5), At(0, 0), At(6, -4)),
            P(At(30, 2), At(-9, -1), At(0, 0)) })
        Segment(3.5, { P(At(3, 6), At(0, 0), At(3, -3)),
            P(At(13, 2), At(-4, 1), At(0, 0)) })
        return Blade
    end

    -- Adapted from the ReaperLauncher mark and gesture in Stormxgen PVP.
    -- Keep a single button alive across both menu states, outside the menu scale.
    function Menu.CreateLauncher(Session)
        local Layer = Library.LauncherHolder.Instance
        assert(SafeGuiProvider == "gethui" and Layer.Parent and Layer:IsDescendantOf(SafeGuiParent),
            "hui.launcher_unmounted: gethui() is required")
        local Center, Middle = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
        local Offset, Red = UDim2.fromOffset, Color3.fromRGB(226, 20, 32)
        local RestScale, TargetSize = 42 / 32, 64
        local Hit = Library:Create("TextButton", {
            Parent = Layer, AnchorPoint = Center, Position = Middle, Size = Offset(TargetSize, TargetSize),
            BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0,
            Visible = false, Interactable = false, Active = false, Selectable = false, ZIndex = 1
        })
        local Button = Hit.Instance
        local Group = Library:Create("CanvasGroup", {
            Parent = Button, AnchorPoint = Center, Position = Middle, Size = Offset(112, 112),
            BorderSizePixel = 0, BackgroundTransparency = 1, GroupTransparency = 1, Active = false
        })
        local Mark = MakeFrame({ Parent = Group.Instance, Anchor = Center, Pos = Middle, Size = Offset(32, 32) })
        local Scale = Library:Create("UIScale", { Parent = Mark.Instance, Scale = RestScale })
        local Face = MakeFrame({ Parent = Mark.Instance, Pos = Offset(9, 8), Size = Offset(18, 20),
            Raw = Red, Round = 12, Z = 2 })
        local Hood = Library:Create("ImageLabel", {
            Parent = Mark.Instance, Position = Offset(7, 5), Size = Offset(25, 27),
            BackgroundTransparency = 1, Image = "rbxassetid://136628633825801",
            ImageRectOffset = Vector2.new(21, 15), ImageRectSize = Vector2.new(75, 81),
            BorderSizePixel = 0, Active = false, ZIndex = 3
        })
        Library:Create("UIGradient", {
            Parent = Hood.Instance, Rotation = 45,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.10, 1),
                NumberSequenceKeypoint.new(0.11, 0), NumberSequenceKeypoint.new(1, 0)
            })
        })
        local Blade = Menu.DrawScythe(Mark.Instance, Red, 4, 32 * RestScale)

        local Launcher = { Instance = Button, Group = Group, Hood = Hood, Face = Face, Blade = Blade,
            Anchor = Vector2.new(0.70, 0.56), Ready = false, Claimed = setmetatable({}, { __mode = "k" }) }
        Library.Launcher, Session.Launcher = Launcher, Launcher
        local Halos = {}
        for Index = 1, 2 do
            local Halo = MakeFrame({ Parent = Mark.Instance, Anchor = Center, Pos = Offset(14, 4),
                Size = Offset(25, 6), Raw = Color3.fromRGB(255, 10, 20), Alpha = 1, Round = 20, Z = 1 })
            Halo.Instance.Rotation = -8
            Halos[Index] = Halo
        end
        local function Animate(Item, Props, Time)
            if Item.Motion then Item.Motion:Cancel() end
            Item.Motion = Item:Tween(Props, TweenInfo.new(Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
        end
        function Launcher:Flash()
            for _, Part in Blade do
                local Path = Part.Path
                if Path.Motion then Path.Motion:Cancel() Path.Motion = nil end
                Path.Instance.Color3 = Color3.fromRGB(255, 59, 47)
                Path.Instance.Thickness = Part.Width + 1.25 * RestScale
                Animate(Path, { Color3 = Red, Thickness = Part.Width }, 0.32)
            end
            for Index, Halo in Halos do
                if Halo.Motion then Halo.Motion:Cancel() Halo.Motion = nil end
                Halo.Instance.Size = Offset(24, 6)
                Halo.Instance.BackgroundTransparency = Index == 1 and 0.55 or 0.77
                Animate(Halo, { Size = Index == 1 and Offset(38, 14) or Offset(53, 26),
                    BackgroundTransparency = 1 }, 0.32)
            end
        end
        function Launcher:Reflect(Opening)
            local Open = false
            for _, Window in Library.Windows do
                if Window.IsOpen then Open = true break end
            end
            if self.Open == Open then return end
            self.Open = Open
            if Opening and Open then self:Flash() end
            Animate(Group, { GroupTransparency = Open and 0.52 or 0 }, 0.25)
        end
        function Launcher:Activate()
            if not self.Ready or not Session.Completed or Library.Unloaded or Library.Stopping or Library.Binding then return end
            local Open = not self.Open
            for _, Window in Library.Windows do
                if Window.IsOpen ~= Open then Window:SetOpen(Open) end
            end
        end

        -- As in the Studio launcher, keep the whole hit area in the device safe area.
        -- The normalized anchor preserves placement through rotation, never across new sessions.
        local Margin = TargetSize / 2 + 4
        local function Place(Point)
            local Size = Layer.AbsoluteSize
            if Size.X < 2 * Margin or Size.Y < 2 * Margin then Button.Position = Middle return end
            local W, H = Size.X - Margin * 2, Size.Y - Margin * 2
            local X = math.clamp(Point and Point.X or Margin + Launcher.Anchor.X * W, Margin, Size.X - Margin)
            local Y = math.clamp(Point and Point.Y or Margin + Launcher.Anchor.Y * H, Margin, Size.Y - Margin)
            local Bar = GuiService.TopbarInset
            if Bar and Y < Bar.Max.Y + Margin and (X < Bar.Min.X + Margin or X > Bar.Max.X - Margin) then
                Y = math.min(Size.Y - Margin, Bar.Max.Y + Margin)
            end
            if Point then Launcher.Anchor = Vector2.new((X - Margin) / W, (Y - Margin) / H) end
            Button.Position = Offset(math.round(X), math.round(Y))
        end
        -- Preload only the original picture here. It has a complete local
        -- equivalent, so a failed or stalled request must not hold up the other assets.
        local Picture = Hood.Instance
        local function RefreshHood()
            if not Picture.Parent or Library.Stopping or Library.Unloaded then return end
            local Original = Picture.IsLoaded == true or Launcher.HoodImage ~= nil
            if not Original and not Launcher.LocalHood then
                Launcher.LocalHood = Menu.DrawLocalHood(Mark.Instance, Red)
            end
            if Launcher.LocalHood then Launcher.LocalHood.Instance.Visible = not Original end
            Face.Instance.Visible = Original
            Launcher.HoodSource = Launcher.HoodImage and "editable" or (Original and "original" or "native")
        end
        Library:Connect(Picture:GetPropertyChangedSignal("IsLoaded"), RefreshHood)
        Library:OnUnload(function()
            if Launcher.HoodImage then Launcher.HoodImage:Destroy() Launcher.HoodImage = nil end
        end, "ui")
        Library:Thread(function()
            local Uri = Picture.Image
            pcall(function() ContentProvider:PreloadAsync({ Picture }) end)
            if Library.Unloaded or Library.Stopping or not Picture.Parent or Picture.IsLoaded then return end
            -- Try the original via Roblox's image API when permitted by the experience.
            local Ok, Image = pcall(function()
                return game:GetService("AssetService"):CreateEditableImageAsync(Content.fromUri(Uri))
            end)
            if not Ok or not Image then return end
            if Library.Unloaded or Library.Stopping or not Picture.Parent or Picture.IsLoaded
                or Image.Size.X ~= 96 or Image.Size.Y ~= 96 then
                Image:Destroy()
                return
            end
            if not pcall(function() Picture.ImageContent = Content.fromObject(Image) end) then
                Image:Destroy()
                return
            end
            Launcher.HoodImage = Image
            RefreshHood()
        end)
        function Launcher:Prepare()
            assert(Layer.Parent and Layer:IsDescendantOf(SafeGuiParent), "hui.launcher_unmounted")
            Place()
            RefreshHood()
            assert(not Library.Unloaded and Layer.Parent and self.HoodSource, "hui.launcher_unmounted")
            self.Prepared = true
        end
        function Launcher:Show()
            Place()
            self.Ready = true
            Button.Interactable, Button.Active, Button.Visible = true, true, true
            self:Reflect(false)
        end

        local Press, Origin, Initial, Moved
        local Mouse, Touch = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch
        local function Position(Input)
            local Point = Library:GetPointerPosition(Input)
            return Vector2.new(Point.X, Point.Y)
        end
        function Launcher:Contains(Point)
            return self.Ready and Session.Completed and Layer.Enabled and Layer.Parent ~= nil and Button.Visible
                and Library.VirtualInput:Bounds(Button, Point)
        end
        function Launcher:CoveredByBackground(Point)
            for _, Window in Library.Windows do
                if Window.WallpaperEnabled and Window.IsOpen
                    and Library.VirtualInput:Layer(Window.Items.WallpaperClip.Instance, Point) then return true end
            end
            return false
        end
        function Launcher:Owns(Point)
            return self:Contains(Point) and Library.VirtualInput:Hit(Point) == Button
        end
        local function Cancel()
            if not Press then return end
            Press, Origin, Initial, Moved = nil, nil, nil, false
            Launcher.Press = nil
            Library.ActiveMenuDrags[Button] = nil
            Library:FlushDragGeometry()
            if not Library.Stopping and not Library.Unloaded then Animate(Scale, { Scale = RestScale }, 0.13) end
        end
        local function Locked()
            return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
                and not (Library.CursorSupport.Active and Library.CursorSupport.Virtual)
        end
        local function Begin(Input)
            local Kind = Input.UserInputType
            if (Kind ~= Mouse and Kind ~= Touch) or (Kind == Mouse and Locked()) then return end
            if Press or Library.Binding or Library.Stopping or Library.Unloaded or not Launcher.Ready then return end
            -- Roblox can reuse MouseButton1 across presses. A previous icon tap
            -- must never suppress the next control's Activated callback.
            Launcher.Claimed[Input] = nil
            local Point = Position(Input)
            if not Launcher:Owns(Point) then return end
            Press, Origin, Moved, Launcher.Press = Input, Point, false, Input
            Launcher.Claimed[Input] = true
            Initial = Button.AbsolutePosition + Button.AbsoluteSize / 2 - Layer.AbsolutePosition
            Animate(Scale, { Scale = RestScale * 0.90 }, 0.075)
        end
        local function Move(Point)
            local Delta = Point - Origin
            if not Moved then
                if Delta:Dot(Delta) < 49 then return end
                Moved = true
                Library.ActiveMenuDrags[Button] = true
                Animate(Scale, { Scale = RestScale }, 0.09)
            end
            Place(Initial + Delta)
        end
        local function IsPointer(Input)
            return Press and (Input == Press or (Press.UserInputType == Mouse and Input.UserInputType == Mouse))
        end
        local function Finish(Input)
            if not IsPointer(Input) then return end
            if Input.UserInputState == Enum.UserInputState.Cancel or (Press.UserInputType == Mouse and Locked()) then
                Cancel()
                return
            end
            Move(Position(Input))
            local Tap = not Moved
            Cancel()
            if Tap then Launcher:Activate() end
        end
        Hit:Connect("InputBegan", Begin)
        -- UIS also delivers releases outside the button and touches over empty menu glass.
        Library:Connect(UserInputService.InputBegan, Begin)
        Library:Connect(UserInputService.InputChanged, function(Input)
            if not Press then return end
            if Press.UserInputType == Mouse then
                if Locked() then Cancel() return end
                if Input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
            elseif Input ~= Press then return end
            if Input.UserInputState == Enum.UserInputState.Cancel then Cancel() return end
            Move(Position(Input))
        end)
        Library:Connect(UserInputService.InputEnded, Finish)
        Library:Connect(UserInputService.WindowFocusReleased, Cancel)
        Library:Connect(Button:GetPropertyChangedSignal("Visible"), function()
            if not Button.Visible then Cancel() end
        end)
        local function Resize() Cancel() Place() end
        Library:Connect(Layer:GetPropertyChangedSignal("AbsoluteSize"), Resize)
        Library:Connect(Layer:GetPropertyChangedSignal("AbsolutePosition"), Resize)
        Library:Connect(GuiService:GetPropertyChangedSignal("TopbarInset"), Resize)
        Library:OnUnload(function() Launcher.Ready = false Cancel() end, "ui")
        return Launcher
    end

    Library.Window = function(Self, Params)
        Params = Params or { }
        local Session, Reason = Library:Bootstrap()
        assert(Session, Reason or "auth.required")
        assert(not Session.LastUIError, Session.LastUIError)
        assert(Session.CursorReady, Session.CursorError or "cursor.bootstrap_incomplete")
        assert(Session.UIPreflightReady, Session.UIPreflightError or "ui.preflight_incomplete")
        assert(Session.WallpaperReady, Session.WallpaperError or "wallpaper.bootstrap_incomplete")
        Params.ActionsList = Session.Actions

        local W = Library.WindowWidth
        local H = Library.WindowHeight
        local Border, TopH, FootH = Library.WindowLayout.Border, 134, 37
        local Inset, ColumnGap = Library.WindowLayout.Inset, Library.WindowLayout.ColumnGap
        local SubX, SubW = Inset, W - 2 * Inset
        local ContentY = Border + TopH + 10
        local ContentH = H - ContentY - FootH - Border - 4
        local RootW, RootH = W, H
        local Count = Params.Columns == 2 and 2 or Library.WindowLayout.Columns
        local ColW = math.floor((SubW - ColumnGap * (Count - 1)) / Count)
        local Col2X = ColW + ColumnGap

        local Window = {
            Name = Params.Name or "Nemesis",
            ShowKeybinds = true,
            ShowArrayList = true,
            Icon = Params.Icon or "layers",
            IsOpen = false,
            Tabs = { },
            Current = nil,
            ColumnCount = Count,
            ContentW = SubW,
            ContentH = ContentH,
            ColW = ColW,
            Col2X = Col2X,
            Items = { }
        }

        if Params.Accent then
            local LegacyAccent = Color3.fromRGB(179, 165, 255)
            Library:SetAccent(Params.Accent == LegacyAccent and Color3.fromRGB(255, 113, 151) or Params.Accent)
        end

        local Items = { }
        local Viewport = Workspace.CurrentCamera.ViewportSize
        local Scale = Library:GetScreenScale()

        Items.Root = MakeFrame({
            Parent = Library.Holder.Instance,
            Pos = UDim2.fromOffset(
                Viewport.X / (2 * Scale) - RootW / 2,
                Viewport.Y / (2 * Scale) - RootH / 2
            ),
            Size = UDim2.fromOffset(RootW, RootH),
            Z = 1
        })

        Items.Root.Instance.Visible = Window.IsOpen

        Items.Main = MakeFrame({
            Parent = Items.Root.Instance,
            Size = UDim2.fromOffset(W, H),
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5),
            OutlineFree = true,
            Clip = true,
            Z = 1
        })

        -- Nothing opaque sits behind the controls. A wallpaper needs explicit opt-in.
        Items.WallpaperClip = MakeFrame({
            Parent = Items.Main.Instance, Pos = UDim2.fromOffset(Border, ContentY - 4),
            Size = UDim2.fromOffset(W - 2 * Border, ContentH + 8), Clip = true,
            OutlineFree = true, Z = 1
        })
        Window.WallpaperEnabled = Session.UseWallpaper == true
        Window.WallpaperHasImage = Window.WallpaperEnabled and Session.WallpaperAsset ~= ""
        Items.WallpaperClip.Instance.Visible = Window.WallpaperEnabled
        Items.Wallpaper = Library:Create("ImageLabel", {
            Parent = Items.WallpaperClip.Instance,
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Image = "", ImageTransparency = 0,
            ImageColor3 = Color3.new(1, 1, 1),
            ScaleType = Enum.ScaleType.Stretch, Active = false, ZIndex = 1
        })
        local WallpaperRenderer = MakeWallpaperRenderer(Items, W - Border * 2, ContentH + 8)
        function Window:PrepareWallpaper()
            assert(not WallpaperRenderer.Loading, "wallpaper.pending")
            if self.WallpaperEnabled and self.WallpaperHasImage then WallpaperRenderer:Prepare() end
        end
        function Window:SetWallpaperVisible(Value)
            self.WallpaperEnabled = Value == true
            Items.WallpaperClip.Instance.Visible = self.WallpaperEnabled
            WallpaperRenderer:SetVisible(self.WallpaperEnabled and self.WallpaperHasImage)
        end
        Window:SetWallpaperVisible(Window.WallpaperEnabled)
        Items.WallpaperTint = MakeFrame({
            Parent = Items.WallpaperClip.Instance, Size = UDim2.fromScale(1, 1),
            Raw = Color3.new(0, 0, 0), Alpha = 0.22, OutlineFree = true, Z = 2
        })
        WallpaperRenderer:AddCorner(Items.WallpaperTint.Instance)
        if Window.WallpaperHasImage then
            Items.Wallpaper.Instance.Image = Session.WallpaperAsset
            local Size = Library.WallpaperDimensions or Vector2.new(W, H)
            WallpaperRenderer:SetSource(Session.WallpaperAsset, Size.X, Size.Y, Library.WallpaperAnimation)
        end

        local function Line(X, Y, Width, Height, Key)
            local BorderLine = MakeFrame({ Parent = Items.Main.Instance, Pos = UDim2.fromOffset(X, Y),
                Size = UDim2.fromOffset(Width, Height), Raw = Menu.Edge, Z = 28 })
            Menu.Watch(Key or "Outer", BorderLine.Instance, "BackgroundColor3")
            return BorderLine
        end
        Items.Borders = {
            Line(0, 0, W, Border), Line(0, H - Border, W, Border),
            Line(0, Border, Border, H - Border * 2), Line(W - Border, Border, Border, H - Border * 2)
        }
        Items.TopLine = Line(Border, Border + TopH, W - 2 * Border, 6, "Edge")
        Items.TopBar = MakeFrame({ Parent = Items.Main.Instance, Raw = Menu.Black, Alpha = 0.035,
            Pos = UDim2.fromOffset(Border, Border), Size = UDim2.fromOffset(W - Border * 2, TopH), Z = 2 })
        Items.Brand = Menu.Text(Items.TopBar.Instance, Window.Name, 29, Menu.Title,
            UDim2.new(0.5, -200, 0, -3), UDim2.fromOffset(400, 33), 4)
        Items.MainStrip = Menu.Strip(Items.TopBar.Instance, 31, 574)
        Items.SubStrip = Menu.Strip(Items.TopBar.Instance, 80, 430)
        Items.RailScroll, Items.SubBar = Items.MainStrip.Scroll, Items.SubStrip.Bar
        Items.SubBar.Instance.Visible = false
        Items.Footer = MakeFrame({ Parent = Items.Main.Instance, Raw = Menu.Black, Alpha = 0.04,
            Pos = UDim2.fromOffset(Border, H - Border - FootH),
            Size = UDim2.fromOffset(W - Border * 2, FootH), Z = 12 })
        Items.FooterLabel = Menu.Text(Items.Footer.Instance, Params.Footer or "free download in discord.gg/leontap",
            27, Menu.Green, UDim2.fromOffset(12, 0), UDim2.new(1, -24, 1, 0), 13)
        Menu.Watch("Green", Items.FooterLabel.Instance, "TextColor3")
        Items.FooterLabel:ChangeItemTheme({ TextColor3 = function() return Menu.Green end })
        Items.Zoom = Library:Create("UIScale", { Parent = Items.Main.Instance, Scale = 1 })
        local Hue, Highlight = 0.33, nil
        local function RestingColor(Label, Fallback)
            local Entry = Library.ThemeMap[Label]
            local Source = Entry and Entry.Properties.TextColor3
            if type(Source) == "function" then return Source() end
            return Library.Theme[Source] or Fallback
        end
        local function ClearHighlight()
            if not Highlight then return end
            for Label, Color in Highlight.Labels do
                if Label.Parent then Label.TextColor3 = RestingColor(Label, Color) end
            end
            for Stroke, Original in Highlight.Strokes do
                if Stroke.Parent then Stroke.Color = Original end
            end
            Highlight = nil
        end
        -- Share the title's hue and frame connection with temporary search highlights.
        Library:Connect(RunService.RenderStepped, function(Delta)
            if not Items.Root.Instance.Visible then return end
            -- Title hue is decorative. The cursor and dragging still use every frame.
            Hue = (Hue + Delta / 5.5) % 1
            Window.HueElapsed = (Window.HueElapsed or 0) + Delta
            if Window.HueElapsed < 1 / 60 then return end
            Delta, Window.HueElapsed = Window.HueElapsed, 0
            if not Window.ZoomMotion and Window.RefreshHeaderHover then Window:RefreshHeaderHover() end
            if next(Library.ActiveMenuDrags) and not Highlight then return end
            local Color = Color3.fromHSV(Hue, 0.63, 0.88)
            if Params.AnimateTitle ~= false then Items.Brand.Instance.TextColor3 = Color end
            if not Highlight then return end
            Highlight.Elapsed += Delta
            local Time = Highlight.Elapsed
            if Time >= 2 or not Highlight.Page.Active then
                ClearHighlight()
                return
            end
            local Strength = math.min(1, Time / 0.1, (2 - Time) / 0.3)
            for Label, Original in Highlight.Labels do
                if Label.Parent then Label.TextColor3 = Original:Lerp(Color, Strength) end
            end
            for Stroke, Original in Highlight.Strokes do
                if Stroke.Parent then Stroke.Color = Original:Lerp(Color, Strength) end
            end
        end)
        if Params.Author and Params.Author ~= "" then
            Items.Author = Menu.Text(Items.Main.Instance, Params.Author, 27, Menu.Green,
                UDim2.fromOffset(Inset, H - Border - FootH - 44), UDim2.fromOffset(SubW, 36),
                12, Menu.Round, Enum.TextXAlignment.Left)
            Menu.Watch("Green", Items.Author.Instance, "TextColor3")
            Items.Author:ChangeItemTheme({ TextColor3 = function() return Menu.Green end })
            Window.ContentH -= 44
            ContentH = Window.ContentH
        end
        Items.HeaderTools = MakeFrame({ Parent = Items.TopBar.Instance, Size = UDim2.new(1, 0, 0, 31), Z = 3 })
        Items.SaveIcon = MakeFrame({
            Parent = Items.HeaderTools.Instance,
            Pos = UDim2.fromOffset(W - 83, 7),
            Size = UDim2.fromOffset(20, 20), Z = 4
        })
        local function SaveCloudColor()
            local Auto = Library.AutoSave
            local State = Auto and Auto.State or "loading"
            if State == "error" then return Color3.fromRGB(245, 178, 78) end
            return Menu.Cloud
        end
        Items.SaveCloudParts = {}
        for _, Shape in { { 0, 8, 9, 9 }, { 4, 3, 12, 12 }, { 12, 7, 8, 9 }, { 4, 11, 13, 6 } } do
            local Part = MakeFrame({
                Parent = Items.SaveIcon.Instance,
                Pos = UDim2.fromOffset(Shape[1], Shape[2]),
                Size = UDim2.fromOffset(Shape[3], Shape[4]),
                Raw = SaveCloudColor(), Round = math.floor(Shape[4] / 2), Z = 4
            }):AddToTheme({ BackgroundColor3 = SaveCloudColor })
            Menu.Watch("Cloud", Part.Instance, "BackgroundColor3")
            table.insert(Items.SaveCloudParts, Part)
        end
        Items.SaveCheck = MakeFrame({
            Parent = Items.SaveIcon.Instance, Pos = UDim2.fromOffset(10, 9),
            Size = UDim2.fromOffset(10, 10), Alpha = 1, OutlineFree = true, Z = 5
        })
        Items.SaveCheck.Instance.Visible = false
        -- Draw the rim behind BOTH strokes so it never cuts through the joint.
        for _, Rim in { true, false } do
            local Pad = Rim and 1 or 0
            for _, Stroke in { { 0, 5, 5, 45 }, { 2, 4, 8, -45 } } do
                local Part = MakeFrame({
                    Parent = Items.SaveCheck.Instance,
                    Pos = UDim2.fromOffset(Stroke[1] - Pad, Stroke[2] - Pad),
                    Size = UDim2.fromOffset(Stroke[3] + 2 * Pad, 2 + 2 * Pad),
                    Raw = Rim and Color3.fromRGB(9, 23, 32) or Color3.fromRGB(118, 255, 186),
                    Alpha = Rim and 0.16 or 0, Round = 1 + Pad, Z = Rim and 6 or 7
                })
                Part.Instance.Rotation = Stroke[4]
            end
        end
        Items.SaveLoader = MakeFrame({
            Parent = Items.SaveIcon.Instance, Size = UDim2.fromOffset(20, 20), Z = 5
        })
        Items.SaveLoader.Instance.Visible = false
        Items.SaveLoaderSegments = {}
        for Index = 0, 7 do
            local Angle = Index * math.pi / 4
            local Part = MakeFrame({
                Parent = Items.SaveLoader.Instance,
                Pos = UDim2.fromOffset(9 + math.cos(Angle) * 6, 8 + math.sin(Angle) * 6),
                Size = UDim2.fromOffset(2, 4), Round = 1,
                Raw = Menu.Cloud, Z = 5
            })
            Menu.Watch("Cloud", Part.Instance, "BackgroundColor3")
            Part.Instance.Rotation = Index * 45 + 90
            table.insert(Items.SaveLoaderSegments, Part)
        end
        function Window:UpdateSaveAnimation()
            if not Window.IsOpen then return end
            local Now = os.clock()
            local Auto = Library.AutoSave
            local State = Auto and Auto.State or "loading"
            local Busy = Auto and Auto.VisualActive and (State == "pending" or State == "saving")
            if Busy and not Items.SaveLoadingStarted then
                Items.SaveLoadingStarted = Now
                Items.SaveLoadingUntil = Now + 0.65
                Items.SaveSuccessUntil = nil
            end
            if Items.SaveLoadingStarted then
                if State == "error" or not Auto or not Auto.VisualActive then
                    Items.SaveLoadingStarted, Items.SaveLoadingUntil = nil, nil
                    Items.SaveSuccessUntil = nil
                elseif not Busy and Now >= Items.SaveLoadingUntil then
                    Items.SaveLoadingStarted, Items.SaveLoadingUntil = nil, nil
                    Items.SaveSuccessUntil = State == "saved" and (Now + 0.9) or nil
                end
            end
            local Loading = Items.SaveLoadingStarted ~= nil
            local Head = Loading and math.floor(Now * 10) % 8 or -1
            local Check = Auto ~= nil and Auto.VisualActive == true and State == "saved"
                and not Loading and Items.SaveSuccessUntil ~= nil and Now < Items.SaveSuccessUntil
            if Items.SaveDrawLoading == Loading and Items.SaveDrawHead == Head and Items.SaveDrawCheck == Check then return end
            Items.SaveDrawLoading, Items.SaveDrawHead, Items.SaveDrawCheck = Loading, Head, Check
            Items.SaveIcon.Instance.Rotation = 0
            Items.SaveLoader.Instance.Visible = Loading
            for _, Part in Items.SaveCloudParts do Part.Instance.Visible = not Loading end
            if Loading then
                for Index, Part in Items.SaveLoaderSegments do
                    Part.Instance.BackgroundTransparency = 0.18 + ((Head - Index + 1) % 8) * 0.09
                end
            end
            Items.SaveCheck.Instance.Visible = Check
        end
        function Window:RefreshSaveIndicator()
            local Color = SaveCloudColor()
            for _, Part in Items.SaveCloudParts do Part.Instance.BackgroundColor3 = Color end
            self:UpdateSaveAnimation()
        end
        Items.SaveHit = MakeButton({
            Parent = Items.HeaderTools.Instance,
            Pos = UDim2.fromOffset(W - 89, 1),
            Size = UDim2.fromOffset(32, 34), Z = 6
        })
        Items.SaveHit:Connect("MouseButton1Down", function()
            Library:SaveAutoSettings()
        end)

        Items.Search = MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.new(0.5, -148, 0, 2),
            Size = UDim2.fromOffset(296, 26),
            Color = "Element",
            Round = 4,
            OutlineFree = true,
            Z = 3
        })

        Items.SearchIcon = MakeImage({
            Parent = Items.Search.Instance,
            Icon = "search",
            Pos = UDim2.fromOffset(7, 5),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimText",
            Z = 4
        })

        Items.SearchBox = MakeInput({
            Parent = Items.Search.Instance,
            Placeholder = "Search",
            Pos = UDim2.fromOffset(30, 0),
            Size = UDim2.new(1, -38, 1, 0),
            TextSize = 15,
            Z = 4
        })

        Items.Search.Instance.Visible = false
        Items.SearchButton = MakeButton({ Parent = Items.HeaderTools.Instance, Pos = UDim2.new(1, -39, 0, 1),
            Size = UDim2.fromOffset(32, 30), Z = 7 })
        Items.SearchGlyph = MakeImage({ Parent = Items.SearchButton.Instance, Icon = "search", Size = UDim2.fromOffset(17, 17),
            Pos = UDim2.fromOffset(7, 6), Color = "DimIcon", Z = 8 })
        local function MakeAvatar(Parent, Props)
            return Library:Create("ImageLabel", {
                Parent = Parent,
                AnchorPoint = Props.Anchor or Vector2.new(0, 0),
                Position = Props.Pos,
                Size = UDim2.fromOffset(Props.Size, Props.Size),
                BackgroundTransparency = 1,
                ZIndex = Props.Z,
                BorderSizePixel = 0,
                Image = "rbxthumb://type=AvatarHeadShot&id="
                .. LocalPlayer.UserId
                .. "&w=" .. Props.Res .. "&h=" .. Props.Res
            })
        end

        Items.Avatar = MakeAvatar(Items.HeaderTools.Instance, {
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromOffset(20, 17),
            Size = 24, Res = 60, Z = 3
        })
        Items.ProfileHit = MakeButton({ Parent = Items.HeaderTools.Instance,
            Anchor = Items.Avatar.Instance.AnchorPoint, Pos = Items.Avatar.Instance.Position,
            Size = UDim2.fromOffset(36, 32), Z = 5 })

        local HeaderFade = TweenInfo.new(0.15, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
        local function ShowTools(Visible)
            if Window.ToolsVisible == Visible then return end
            local Initial = Window.ToolsVisible == nil
            Window.ToolsVisible = Visible
            Items.ProfileHit.Instance.Visible = Visible
            Items.SaveHit.Instance.Visible = Visible
            if Initial then
                Items.HeaderTools.Instance.Visible = Visible
            else
                Items.HeaderTools:FadeDescendants(Visible, nil, HeaderFade)
            end
        end
        function Window:RefreshHeaderHover()
            local Cursor = Library.CursorSupport
            local Pointer = Cursor and Cursor.Active and Cursor.Virtual
            local CanHover = Pointer or (UserInputService.MouseEnabled and not IsMobile)
            local Inside = self.IsOpen and CanHover and next(Library.ActiveMenuDrags) == nil
                and PointInside(Library:GetGuiPointerLocation(), Items.HeaderTools.Instance) or false
            self.HeaderHovered = Inside
            if not Inside then self.SuppressHeaderHover = false end
            ShowTools(self.HeaderPinned or self.SearchOpen == true or (self.Settings and self.Settings.Popup.IsOpen)
                or (Inside and not self.SuppressHeaderHover))
        end
        function Window:SetHeaderTools(Visible)
            self.HeaderPinned = Visible == true
            self.SuppressHeaderHover = not self.HeaderPinned and self.HeaderHovered
            if not self.HeaderPinned and self.SearchOpen then self:CloseSearch() end
            ShowTools(self.HeaderPinned)
        end
        Items.BrandHit = MakeButton({ Parent = Items.Brand.Instance, Z = 5 })
        Items.BrandHit:Connect("Activated", function()
            Window:SetHeaderTools(not Window.HeaderPinned)
        end)
        Window:SetHeaderTools(Params.HeaderTools == true)

        local Profile = {
            IsOpen = false,
            Debounce = false
        }

        local ProfileW = 240

        local ProfilePanel = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(ProfileW, 272),
            Raw = Menu.Bar,
            Z = 45
        })

        ProfilePanel.Stroke = Menu.EdgeStroke(ProfilePanel.Instance, "Edge", 2)
        ProfilePanel.Instance.Visible = false

        MakeAvatar(ProfilePanel.Instance, {
            Pos = UDim2.fromOffset(14, 14),
            Size = 42,
            Res = 100,
            Z = 46
        })

        MakeText({
            Parent = ProfilePanel.Instance,
            Text = LocalPlayer.DisplayName,
            TextSize = 15,
            Pos = UDim2.fromOffset(68, 16),
            Size = UDim2.fromOffset(ProfileW - 82, 20),
            Color = "Text",
            Truncate = true,
            Z = 46
        })

        MakeText({
            Parent = ProfilePanel.Instance,
            Text = "@" .. LocalPlayer.Name,
            TextSize = 13,
            Pos = UDim2.fromOffset(68, 37),
            Size = UDim2.fromOffset(ProfileW - 82, 16),
            Color = "DimText",
            Truncate = true,
            Z = 46
        })

        local function ProfileDivider(Y)
            MakeFrame({
                Parent = ProfilePanel.Instance,
                Pos = UDim2.fromOffset(14, Y),
                Size = UDim2.fromOffset(ProfileW - 28, 1),
                Color = "Element",
                Z = 46
            })
        end

        local function ProfileStat(Y, Label, Value)
            MakeText({
                Parent = ProfilePanel.Instance,
                Text = Label,
                TextSize = 14,
                Pos = UDim2.fromOffset(14, Y),
                Size = UDim2.fromOffset(100, 18),
                Color = "DimText",
                Z = 46
            })

            MakeText({
                Parent = ProfilePanel.Instance,
                Text = Value,
                TextSize = 14,
                Anchor = Vector2.new(1, 0),
                Pos = UDim2.new(1, -14, 0, Y),
                Size = UDim2.fromOffset(120, 18),
                Color = "Text",
                Align = Enum.TextXAlignment.Right,
                Truncate = true,
                Z = 46
            })
        end

        ProfileDivider(68)
        ProfileStat(79, "User ID", tostring(LocalPlayer.UserId))
        ProfileStat(105, "Account age", tostring(LocalPlayer.AccountAge) .. " days")

        local IdHit = MakeButton({
            Parent = ProfilePanel.Instance,
            Pos = UDim2.fromOffset(10, 76),
            Size = UDim2.fromOffset(ProfileW - 20, 24),
            Z = 47
        })

        IdHit:Connect("MouseButton1Down", function()
            if SetClipboard then
                pcall(SetClipboard, tostring(LocalPlayer.UserId))
            end

            Library:Notification({
                Name = "User ID copied",
                Description = "Your user id is now in the clipboard.",
                Icon = "copy",
                Duration = 3
            })
        end)

        local RefreshProfilePos

        ProfileDivider(134)

        MakeText({
            Parent = ProfilePanel.Instance,
            Text = "Interface scale",
            TextSize = 14,
            Pos = UDim2.fromOffset(14, 146),
            Size = UDim2.fromOffset(140, 18),
            Color = "DimText",
            Z = 46
        })

        local ScaleValue = MakeInput({
            Parent = ProfilePanel.Instance,
            Text = FormatSliderNumber(Library.UserScale * 100) .. "%",
            TextSize = 14,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, -14, 0, 146),
            Size = UDim2.fromOffset(60, 18),
            Color = "Text",
            Align = Enum.TextXAlignment.Right,
            Z = 46
        })

        local ScaleTrack = MakeFrame({
            Parent = ProfilePanel.Instance,
            Pos = UDim2.fromOffset(14, 172),
            Size = UDim2.fromOffset(ProfileW - 28, 8),
            Color = "Light",
            Round = 20,
            Z = 46
        })

        local ScaleFill = MakeFrame({
            Parent = ScaleTrack.Instance,
            Size = UDim2.new((Library.UserScale - 0.5), 0, 1, 0),
            Raw = Menu.Paper,
            Round = 20,
            Z = 47
        })


        local ScaleKnob = MakeFrame({
            Parent = ScaleTrack.Instance,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new((Library.UserScale - 0.5), 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Raw = Menu.Paper:Lerp(Color3.new(1, 1, 1), 0.75),
            Round = 20,
            Z = 48
        })

        local ScaleHit = MakeButton({
            Parent = ProfilePanel.Instance,
            Pos = UDim2.fromOffset(8, 166),
            Size = UDim2.fromOffset(ProfileW - 16, 22),
            Z = 49
        })

        local ScaleGrab = false
        local ScaleReset = MakeImage({ Parent = ProfilePanel.Instance, Icon = "rotate-ccw",
            Pos = UDim2.new(1, -29, 0, 148), Size = UDim2.fromOffset(13, 13), Color = "DimText", Z = 48 })
        local ScaleResetHit = MakeButton({ Parent = ProfilePanel.Instance,
            Pos = UDim2.new(1, -34, 0, 143), Size = UDim2.fromOffset(24, 24), Z = 49 })
        ScaleResetHit:Connect("Activated", function()
            AnimateResetIcon(ScaleReset)
            Library:SetUIScale(Library.DefaultInterfaceScale)
            Window:RefreshPreferenceControls()
        end)
        ScaleValue.Instance.Position = UDim2.new(1, -42, 0, 146)
        local ScalePercent = Library.UserScale * 100
        local SetScaleValueText = BindSliderValueEditor(ScaleValue,
            function() return FormatSliderNumber(Library.UserScale * 100) end,
            function(Text)
                local Value = ParseSliderNumber(Text, "%")
                Value = Value and NormalizeSliderNumber(Value, 50, 150, 0.1)
                if Value then
                    Library:SetUIScale(Value / 100)
                    Window:RefreshPreferenceControls()
                end
            end,
            function() return FormatSliderNumber(Library.UserScale * 100) .. "%" end, false)

        local function ApplyScale(Input)
            local Base = ScaleTrack.Instance
            local Span = (Library:GetPointerPosition(Input).X - Base.AbsolutePosition.X) / Base.AbsoluteSize.X

            ScalePercent = NormalizeSliderNumber(50 + math.clamp(Span, 0, 1) * 100, 50, 150, 0.1)

            local Normal = (ScalePercent - 50) / 100

            SetScaleValueText(FormatSliderNumber(ScalePercent) .. "%")
            ScaleFill.Instance.Size = UDim2.new(Normal, 0, 1, 0)
            ScaleKnob.Instance.Position = UDim2.new(Normal, 0, 0.5, 0)
        end

        ScaleHit:Connect("InputBegan", function(Input)
            local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if not IsClick and not IsTouch then return end

            ScaleGrab = true
            ApplyScale(Input)
        end)

        Library:Connect(UserInputService.InputEnded, function(Input)
            local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if (IsClick or IsTouch) and ScaleGrab then
                ScaleGrab = false
                Library.UserScale = ScalePercent / 100
                UpdateScale()

                if RefreshProfilePos then RefreshProfilePos() end
            end
        end)

        Library:Connect(UserInputService.InputChanged, function(Input)
            local IsMove = Input.UserInputType == Enum.UserInputType.MouseMovement
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if (IsMove or IsTouch) and ScaleGrab then
                ApplyScale(Input)
            end
        end)

        MakeText({
            Parent = ProfilePanel.Instance,
            Text = "Menu settings",
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0, 205),
            Size = UDim2.fromOffset(110, 20),
            Color = "DimText",
            Z = 46
        })

        local KeyIcon = MakeImage({
            Parent = ProfilePanel.Instance,
            Icon = "settings",
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -14, 0, 205),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimText",
            Z = 46
        })

        local KeyIconHit = MakeButton({
            Parent = ProfilePanel.Instance,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -8, 0, 205),
            Size = UDim2.fromOffset(26, 26),
            Z = 48
        })

        KeyIconHit:OnHover(function()
            KeyIcon:Tween({ ImageColor3 = Library.Theme.Text })
        end, function()
            KeyIcon:Tween({ ImageColor3 = Menu.Gear })
        end)

        local KeyPanelW, KeyPanelH = 330, 440
        local KeyPanel = MakeFrame({ Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(KeyPanelW, KeyPanelH), Raw = Menu.Bar, Z = 46 })
        KeyPanel.Stroke = Menu.EdgeStroke(KeyPanel.Instance, "Edge", 2)
        KeyPanel.Instance.Visible = false
        local Settings = { Panel = KeyPanel, Pages = {}, Buttons = {}, Colors = {}, ActivePage = "Menu" }
        Window.Settings = Settings
        Items.SettingsHit = MakeButton({ Parent = Items.HeaderTools.Instance,
            Anchor = Items.Avatar.Instance.AnchorPoint, Pos = Items.Avatar.Instance.Position + UDim2.fromOffset(34, 0),
            Size = UDim2.fromOffset(32, 30), Z = 7 })
        Items.SettingsIcon = MakeImage({ Parent = Items.SettingsHit.Instance, Icon = "settings", Raw = Menu.Gear,
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), Z = 8 })
        MakeFrame({ Parent = KeyPanel.Instance, Size = UDim2.new(1, 0, 0, 65), Raw = Menu.Black, Z = 47 })
        Menu.Text(KeyPanel.Instance, Window.Name .. " settings", 18, Menu.NavInk, UDim2.fromOffset(30, 0),
            UDim2.new(1, -60, 0, 27), 48, Menu.Round)
        Settings.CloseHit = MakeButton({ Parent = KeyPanel.Instance, Pos = UDim2.new(1, -30, 0, 0),
            Size = UDim2.fromOffset(30, 27), Z = 49 })
        MakeImage({ Parent = Settings.CloseHit.Instance, Pos = UDim2.fromOffset(7, 6),
            Size = UDim2.fromOffset(15, 15), Icon = "x", Raw = Menu.Paper, Z = 50 })
        local KeyState = { IsOpen = false, Debounce = false, Picking = false }
        Settings.Popup = KeyState
        Settings.Nav = MakeFrame({ Parent = KeyPanel.Instance, Pos = UDim2.fromOffset(9, 28),
            Size = UDim2.new(1, -18, 0, 30), Raw = Menu.Bar, Round = 9, Z = 48 })
        Settings.Nav.Stroke = Menu.EdgeStroke(Settings.Nav.Instance, "Outline", 2)
        Settings.Indicator = MakeFrame({ Parent = Settings.Nav.Instance, Pos = UDim2.fromOffset(2, 2),
            Size = UDim2.new(1/3, -4, 1, -4), Raw = Menu.Selected, Round = 7, Z = 49 })
        Menu.Watch("Selected", Settings.Indicator.Instance, "BackgroundColor3")
        local KeyScroll = Library:Create("ScrollingFrame", {
            Parent = KeyPanel.Instance, Position = UDim2.fromOffset(0, 68),
            Size = UDim2.new(1, 0, 1, -74), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Menu.NavInk,
            ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.fromOffset(0, 0),
            Active = true, ZIndex = 47, ClipsDescendants = true
        })
        Settings.Scroll = KeyScroll
        for Index, Page in { "Menu", "Background", "Colors" } do
            local Body = MakeFrame({ Parent = KeyScroll.Instance, Pos = UDim2.fromOffset(0, Page == "Menu" and -32 or 0),
                Size = UDim2.fromOffset(KeyPanelW - 6, 260), Z = 47 })
            Body.Instance.Visible = Index == 1
            Body.Index, Body.Height = Index, 220
            Settings.Pages[Page] = Body
            local Button = MakeButton({ Parent = Settings.Nav.Instance, Pos = UDim2.fromScale((Index-1)/3, 0),
                Size = UDim2.fromScale(1/3, 1), Z = 51 })
            Menu.Text(Button.Instance, Page, 15, Menu.NavInk, UDim2.fromOffset(0, 0),
                UDim2.fromScale(1, 1), 52, Menu.Round)
            Button:Connect("Activated", function() Settings:Select(Page) end)
            Settings.Buttons[Page] = Button
        end
        local KeyBody = Settings.Pages.Menu
        Menu.Text(KeyBody.Instance, "Menu bind", 16, Menu.Ink, UDim2.fromOffset(15, 35),
            UDim2.fromOffset(120, 20), 48, Menu.Code, Enum.TextXAlignment.Left)
        local KeyBox, KeyText, KeyBoxHit = MakeKeyButton({
            Parent = KeyBody.Instance, Pos = UDim2.fromOffset(KeyPanelW - 108, 35),
            Key = Library.MenuKeybind, Size = UDim2.fromOffset(87, 23), Z = 47
        })
        KeyBox.Stroke = Menu.EdgeStroke(KeyBox.Instance, "Outline", 1)
        Settings.MenuKeyText, Settings.MenuKeyHit = KeyText, KeyBoxHit
        local SettingsSwitches = {}
        local function SettingsSwitch(Name, Y, Get, Set, Container)
            local Parent = Container or KeyBody.Instance
            local Hit = MakeButton({ Parent = Parent, Pos = UDim2.fromOffset(7, Y),
                Size = UDim2.fromOffset(KeyPanelW - 20, 26), Z = 53 })
            local Square = MakeFrame({ Parent = Hit.Instance, Pos = UDim2.new(0, 8, 0.5, 0),
                Anchor = Vector2.new(0, 0.5), Size = UDim2.fromOffset(18, 18), Z = 54,
                Raw = Menu.Paper, Alpha = 1, Round = 3 })
            Square.Stroke = Menu.EdgeStroke(Square.Instance, Menu.Black, 2)
            Menu.Text(Hit.Instance, Name, 17, Menu.Ink, UDim2.fromOffset(36, 0),
                UDim2.new(1, -38, 1, 0), 54, Menu.Code, Enum.TextXAlignment.Left)
            local function Refresh()
                local Alpha = Get() and 0 or 1
                Library:StampResting(Square.Instance, "BackgroundTransparency", Alpha)
                Square:Tween({ BackgroundTransparency = Alpha }, TweenInfo.new(0.12, Enum.EasingStyle.Sine))
            end
            Hit:Connect("Activated", function()
                local Value = not Get()
                local Success, Result = Library:SafeCall(Set, Value)
                Refresh()
                if Success and Result ~= false and Value and Get() == true then Library:PlayUISound("Toggle") end
            end)
            table.insert(SettingsSwitches, Refresh)
            Refresh()
            return Hit, Refresh
        end
        SettingsSwitch("Keybinds", 64, function() return Window.ShowKeybinds end, function(Value)
            Window.ShowKeybinds = Value
            for _, Panel in Library.KeybindPanels do
                if Panel.OwnerWindow == Window then Panel:SetVisible(Value) end
            end
        end)
        SettingsSwitch("ArrayList", 92, function() return Window.ShowArrayList end, function(Value)
            Window.ShowArrayList = Value
            Window:RefreshArrayList()
        end)
        SettingsSwitch("Status bar", 120, function()
            return Library.StatusBarVisible == true
        end, function(Value)
            Library.StatusBarVisible = Value
            if Library.StatusPanel then Library.StatusPanel:SetVisible(Value) end
            Library:SetControlFlag("UIStatusBar", Value)
        end)
        Library.AutoSaveVisualFlags.UIStatusBar = true
        Library.Flags.UIStatusBar = Library.StatusBarVisible == true
        Library.SetFlags.UIStatusBar = function(Value)
            Library.StatusBarVisible = Value == true
            Library.Flags.UIStatusBar = Library.StatusBarVisible
            if Library.StatusPanel then Library.StatusPanel:SetVisible(Library.StatusBarVisible) end
        end
        -- Reuse the library slider and its virtual-pointer drag handling.
        local CursorSpeedSection = { Width = KeyPanelW - 6 }
        function CursorSpeedSection:AddRow(Height)
            return MakeFrame({ Parent = KeyBody.Instance,
                Pos = UDim2.fromOffset(0, 150), Size = UDim2.fromOffset(self.Width, Height), Z = 46 })
        end
        local CursorSpeedSlider
        local SyncingCursorSpeed = false
        function Window:RefreshCursorSpeed()
            if not CursorSpeedSlider then return end
            local Value = Library.CursorSupport.UIMovementMultiplier
            if CursorSpeedSlider:Get() == Value then return end
            SyncingCursorSpeed = true
            CursorSpeedSlider:Set(Value, true)
            SyncingCursorSpeed = false
        end
        CursorSpeedSlider = Library.Slider(CursorSpeedSection, {
            Name = "Cursor speed", Min = 0.25, Max = 12, Decimals = 0.25,
            Default = Library.CursorSupport.UIMovementMultiplier, Suffix = "×",
            ApplyUI = function(Value)
                if not SyncingCursorSpeed then Library:SetCursorSpeed(Value) end
            end
        })
        -- Native section layers are lifted into the settings popup.
        for _, Child in CursorSpeedSlider.Items.Row.Instance:GetDescendants() do
            if Child:IsA("GuiObject") then Child.ZIndex += 42 end
        end
        CursorSpeedSlider.Items.Label.Instance.TextSize = 12
        CursorSpeedSlider.Items.Label.Instance.Size = UDim2.fromOffset(110, 20)
        CursorSpeedSlider.Items.Value.Instance.TextSize = 12
        CursorSpeedSlider.Items.Value.Instance.Size = UDim2.fromOffset(42, 20)
        table.insert(SettingsSwitches, function() Window:RefreshCursorSpeed() end)
        Window:RefreshCursorSpeed()

        local BackgroundY = 38
        local BackgroundHost = { Width = KeyPanelW - 6, Page = Settings.Pages.Background }
        function BackgroundHost:AddRow(Height)
            local Row = MakeFrame({ Parent = self.Page.Instance, Pos = UDim2.fromOffset(0, BackgroundY),
                Size = UDim2.fromOffset(self.Width, Height), Z = 48 })
            BackgroundY += Height + 4
            return Row
        end
        local function LiftControl(Control)
            for _, Child in Control.Items.Row.Instance:GetDescendants() do
                if Child:IsA("GuiObject") then Child.ZIndex += 44 end
            end
            if Control.Items.Label then
                Control.Items.Label.Instance.TextColor3 = Menu.Ink
                Control.Items.Label:ChangeItemTheme({ TextColor3 = function() return Menu.Ink end })
            end
            if rawget(Control, "Picker") then Control.Picker.Host = KeyState end
        end
        do
            local ScaleHost = { Width = KeyPanelW - 6 }
            function ScaleHost:AddRow(Height)
                return MakeFrame({ Parent = KeyBody.Instance, Pos = UDim2.fromOffset(0, 198),
                    Size = UDim2.fromOffset(self.Width, Height), Z = 48 })
            end
            local function SetScale(Value)
                if not Settings.Scale or Settings.Syncing or Settings.Scale.Sliding then return end
                Library.UserScale = Value / 100
                UpdateScale()
                Window:RefreshPreferenceControls()
            end
            Settings.Scale = Library.Slider(ScaleHost, { Name = "Interface scale", Min = 50, Max = 150,
                Default = Library.DefaultInterfaceScale * 100, Decimals = 0.1, Suffix = "%",
                ApplyUI = SetScale, OnRelease = SetScale })
            LiftControl(Settings.Scale)
            table.insert(SettingsSwitches, function()
                Settings.Syncing = true
                Settings.Scale:Set(Library.UserScale * 100, true)
                Settings.Syncing = false
            end)
        end
        do
            local UrlRequest = 0
            local Url = Library.WallpaperRequestedUrl or Library.WallpaperUrl or ""
            local ActiveUrl = Window.WallpaperHasImage and Url or nil
            local Row = BackgroundHost:AddRow(35)
            local Field = MakeFrame({ Parent = Row.Instance, Pos = UDim2.fromOffset(13, 1),
                Size = UDim2.new(1, -92, 0, 31), Raw = Menu.Black, Round = 7, Z = 49 })
            Field.Stroke = Menu.EdgeStroke(Field.Instance, "Outline", 1)
            local UrlClip = MakeFrame({ Parent = Field.Instance, Clip = true, Z = 50,
                Pos = UDim2.fromOffset(7, 1), Size = UDim2.new(1, -14, 1, -2) })
            Settings.Url = MakeInput({ Parent = UrlClip.Instance, Text = Url, Placeholder = "Pinterest or image / GIF URL",
                Size = UDim2.fromScale(1, 1), TextSize = 14, Truncate = true, Z = 50 })
            Settings.Apply = MakeButton({ Parent = Row.Instance, Pos = UDim2.new(1, -76, 0, 0),
                Size = UDim2.fromOffset(67, 33), Z = 51 })
            Menu.Text(Settings.Apply.Instance, "Apply", 17, Menu.NavInk, UDim2.fromOffset(0, 0),
                UDim2.fromScale(1, 1), 52, Menu.Round)
            local State = Menu.Text(BackgroundHost:AddRow(23).Instance, "", 15, Menu.Paper, UDim2.fromOffset(14, 0),
                UDim2.new(1, -28, 1, 0), 50, Menu.Plain, Enum.TextXAlignment.Left)
            Settings.Status = State
            local function Status()
                State.Instance.Text = not Window.WallpaperEnabled and "Transparent"
                    or (WallpaperRenderer.Loading and "Loading image…")
                    or (Window.WallpaperHasImage and "Image enabled" or "Solid background")
            end
            local function Remember(NewUrl)
                Url = NewUrl
                Library.WallpaperRequestedUrl = Url
                Settings.Url.Instance.Text = Url
                Library:SetControlFlag("UIBackgroundUrl", Url)
            end
            local function Enable(Value)
                Window:SetWallpaperVisible(Value)
                Library:SetControlFlag("UIBackgroundEnabled", Window.WallpaperEnabled)
                if Settings.RefreshBackground then Settings.RefreshBackground() end
                Status()
            end
            local function Apply(Enabled, Requested)
                UrlRequest += 1
                local Request = UrlRequest
                WallpaperRenderer.Loading = false
                local Target = Requested:match("^%s*(.-)%s*$")
                if not Enabled then
                    Enable(false)
                    return
                end
                if Target == "" or Target == ActiveUrl then
                    Window.WallpaperHasImage = Target ~= ""
                    Remember(Target)
                    Enable(true)
                    return
                end
                WallpaperRenderer.Loading = true
                State.Instance.Text = "Loading image…"
                local function Alive()
                    return Request == UrlRequest and not Library.Stopping and not Library.Unloaded
                        and Items.Wallpaper.Instance.Parent ~= nil
                end
                local function Load()
                    local Ok, Failure = pcall(function()
                        local Asset, Width, Height, Animation = Library:LoadBackgroundAsset(Target, Alive)
                        if not Alive() then return end
                        WallpaperRenderer:SetSource(Asset, Width, Height, Animation)
                        if not Alive() then return end
                        ActiveUrl = Target
                        Window.WallpaperHasImage = true
                        Library.WallpaperAsset, Library.WallpaperUrl, Library.WallpaperAnimation = Asset, Target, Animation
                        Library.WallpaperDimensions = Vector2.new(Width, Height)
                        Remember(Target)
                    end)
                    if not Alive() then return end
                    WallpaperRenderer.Loading = false
                    if Ok then
                        Enable(true)
                    else
                        if not Session.Completed then error(Failure, 0) end
                        State.Instance.Text = "Could not load the image. Check the URL."
                        if Library.NativeActions then Library.NativeActions:Fail("background.load_failed", 8) end
                    end
                    WallpaperRenderer:Queue()
                end
                if Session.Completed then Library:Thread(Load) else Load() end
            end
            Settings.BackgroundHit, Settings.RefreshBackground = SettingsSwitch("Show background", 6,
                function() return Window.WallpaperEnabled end, function(Value) Apply(Value, Url) end,
                Settings.Pages.Background.Instance)
            Settings.Apply:Connect("Activated", function() Apply(true, Settings.Url.Instance.Text) end)
            Settings.Url:Connect("FocusLost", function(Enter)
                if Enter then Apply(true, Settings.Url.Instance.Text) end
            end)
            Library.AutoSaveVisualFlags.UIBackgroundUrl = true
            Library.AutoSaveVisualFlags.UIBackgroundEnabled = true
            Library.SetFlags.UIBackgroundUrl = function(Value, DeferLoad)
                if type(Value) ~= "string" then return end
                Remember(Value)
                if not DeferLoad then Apply(Window.WallpaperEnabled, Url) end
            end
            Library.SetFlags.UIBackgroundEnabled = function(Value)
                if type(Value) ~= "boolean" then return end
                if Value and Url ~= ActiveUrl then
                    Window.WallpaperHasImage = false
                    Enable(true)
                end
                Apply(Value, Url)
            end
            Remember(Url)
            Enable(Window.WallpaperEnabled)
        end
        local Visibility = Library.Slider(BackgroundHost, {
            Name = "Image visibility", Min = 0, Max = 100, Decimals = 0.1, Default = 100,
            Suffix = "%", Flag = "UIImageVisibility", ApplyUI = function(Value)
                WallpaperRenderer:Set("Opacity", Value)
            end
        })
        LiftControl(Visibility)
        Settings.CornerRadius = Library.Slider(BackgroundHost, {
            Name = "Corner radius", Min = 0, Max = 32, Decimals = 1, Default = 0,
            Suffix = " px", Flag = "UIWallpaperRadius", ApplyUI = function(Value)
                WallpaperRenderer:SetRadius(Value)
            end
        })
        LiftControl(Settings.CornerRadius)
        local BackgroundTone = { Darkness = 0.36, Transparency = 0, Color = Color3.new(0, 0, 0) }
        local function RefreshBackgroundTone()
            Items.WallpaperTint.Instance.BackgroundColor3 = BackgroundTone.Color
            local Opacity = BackgroundTone.Darkness * (1 - BackgroundTone.Transparency)
            SetRest(Items.WallpaperTint.Instance, "BackgroundTransparency", 1 - Opacity)
        end
        local Darkness = Library.Slider(BackgroundHost, {
            Name = "Darkening", Min = 0, Max = 100, Decimals = 0.1, Default = 36,
            Suffix = "%", Flag = "UIBackgroundDarkness", ApplyUI = function(Value)
                BackgroundTone.Darkness = math.clamp(Value / 100, 0, 1)
                RefreshBackgroundTone()
            end
        })
        LiftControl(Darkness)
        local Tint = Library.Colorpicker(BackgroundHost, {
            Name = "Background tint", Default = Color3.new(0, 0, 0), Flag = "UIBackgroundTint",
            ApplyUI = function(Color, Alpha)
                BackgroundTone.Color = Color
                BackgroundTone.Transparency = math.clamp(Alpha or 0, 0, 1)
                RefreshBackgroundTone()
            end
        })
        LiftControl(Tint)
        for _, Setting in {
            { "Image X", "X", -100, 100, 0, "%" },
            { "Image Y", "Y", -100, 100, 0, "%" },
            { "Zoom", "Zoom", 10, 300, 100, "%" },
            { "Width", "Width", 10, 300, 100, "%" },
            { "Height", "Height", 10, 300, 100, "%" },
            { "Rotation", "Rotation", -180, 180, 0, "°" },
            { "Blur", "Blur", 0, 24, 0, " px" },
            { "Pixel blur", "Pixel", 0, 80, 0, " px" }
        } do
            local Key = Setting[2]
            local Control = Library.Slider(BackgroundHost, {
                Name = Setting[1], Min = Setting[3], Max = Setting[4], Default = Setting[5],
                Decimals = 0.1, Suffix = Setting[6], Flag = "UIWallpaper" .. Key,
                ApplyUI = function(Value) WallpaperRenderer:Set(Key, Value) end
            })
            LiftControl(Control)
        end
        for _, Setting in {
            { "GIF speed (0 = pause)", "GifSpeed", 0, 4, 1, "x", 0.05 },
            { "GIF loop start", "GifStart", 0, 99, 0, "%", 1 },
            { "GIF loop end", "GifEnd", 1, 100, 100, "%", 1 },
            { "GIF FPS limit", "GifFPS", 10, 60, 60, " FPS", 1 }
        } do
            local Key = Setting[2]
            local Control = Library.Slider(BackgroundHost, {
                Name = Setting[1], Min = Setting[3], Max = Setting[4], Default = Setting[5],
                Suffix = Setting[6], Decimals = Setting[7], Flag = "UIWallpaper" .. Key,
                ApplyUI = function(Value) WallpaperRenderer:Set(Key, Value) end
            })
            LiftControl(Control)
        end
        Settings.Pages.Background.Height = BackgroundY + 8
        Settings.Pages.Background.Instance.Size = UDim2.fromOffset(KeyPanelW - 6, BackgroundY + 8)
        BackgroundHost.Page, BackgroundY = Settings.Pages.Colors, 8
        Settings.Tint = Tint
        for _, Pair in { { "Outer", "Menu border" }, { "Edge", "Frame" }, { "Outline", "Tab borders" },
            { "Selected", "Selected tab" }, { "Green", "Footer and author" },
            { "Gear", "Gears" }, { "Cloud", "Save cloud" }, { "Search", "Search icons" } } do
            local Key = Pair[1]
            local Control = Library.Colorpicker(BackgroundHost, {
                Name = Pair[2], Default = Menu[Key], Flag = "UIMenu" .. Key,
                ApplyUI = function(Color) Menu.ApplyColor(Key, Color) end
            })
            Settings.Colors[Key] = Control
            Library.AutoSaveVisualFlags["UIMenu" .. Key] = true
            LiftControl(Control)
        end
        Settings.ResetColors = MakeButton({ Parent = BackgroundHost:AddRow(32).Instance, Z = 52 })
        Menu.Text(Settings.ResetColors.Instance, "Reset colors", 17, Menu.NavInk, UDim2.fromOffset(0, 0),
            UDim2.fromScale(1, 1), 53, Menu.Round)
        Settings.ResetColors:Connect("Activated", function()
            for Key, Picker in Settings.Colors do Picker:Set(Menu.Defaults[Key], 0) end
        end)
        Settings.Pages.Colors.Height = BackgroundY + 6
        Settings.Pages.Colors.Instance.Size = UDim2.fromOffset(KeyPanelW - 6, BackgroundY + 6)

        local function FitSettingsPanel()
            local PScale = Library:GetScreenScale()
            local Camera = Workspace.CurrentCamera
            if not Camera then return end
            local Bounds = Camera.ViewportSize / PScale
            KeyPanelH = math.max(100, math.min(440, Settings.Pages[Settings.ActivePage].Height + 74, H * 0.8, Bounds.Y - 24))
            KeyPanel.Instance.Size = UDim2.fromOffset(KeyPanelW, KeyPanelH)
        end
        FitSettingsPanel()
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), FitSettingsPanel)
        Library:Connect(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), FitSettingsPanel)
        local function KeyPlace(Off)
            FitSettingsPanel()
            local Anchor = Items.SettingsHit.Instance
            local Scale = Library:GetScreenScale()
            local Viewport = Workspace.CurrentCamera.ViewportSize / Scale
            local X = Anchor.AbsolutePosition.X / Scale
            local Y = (Anchor.AbsolutePosition.Y + Anchor.AbsoluteSize.Y + GuiInset) / Scale
            return UDim2.fromOffset(math.clamp(X, 8, math.max(Viewport.X - KeyPanelW - 8, 8)),
                math.clamp(Y + 4 + (Off or 0), 8, math.max(Viewport.Y - KeyPanelH - 8, 8)))
        end
        function Settings:Select(Name)
            local Page = self.Pages[Name]
            if not Page then return end
            if self.Tint.Picker.IsOpen then self.Tint.Picker:SetOpen(false) end
            for _, Picker in self.Colors do
                if Picker.Picker.IsOpen then Picker.Picker:SetOpen(false) end
            end
            for _, Body in self.Pages do Body.Instance.Visible = Body == Page end
            self.ActivePage = Name
            self.Indicator:Tween({ Position = UDim2.new((Page.Index-1)/3, 2, 0, 2) },
                TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out))
            KeyScroll.Instance.CanvasPosition = Vector2.zero
            KeyScroll.Instance.CanvasSize = UDim2.fromOffset(0, Page.Height)
            FitSettingsPanel()
            if KeyState.IsOpen then KeyPanel.Instance.Position = KeyPlace(2) end
        end
        Settings:Select("Menu")
        AttachPopup({
            Popup = KeyState, Frame = KeyPanel, Level = 46,
            GetAnchor = function() return Items.SettingsHit.Instance end,
            Place = KeyPlace, From = -6, To = 2,
            HoldOpen = function()
                for _, Child in Library.OpenFrames do
                    if Child.Host == KeyState then return true end
                end
                return false
            end,
            OnClose = function()
                if KeyState.Picking then Library:CancelKeyCapture() end
                for _, Child in Library.OpenFrames do
                    if Child.Host == KeyState then Child:SetOpen(false) end
                end
            end
        })
        KeyState.OnState = function(Open)
            Items.SettingsIcon:Tween({ Rotation = Open and 60 or 0 })
        end
        local function ToggleSettings() KeyState:SetOpen(not KeyState.IsOpen) end
        KeyIconHit:Connect("Activated", ToggleSettings)
        Items.SettingsHit:Connect("Activated", ToggleSettings)
        Settings.CloseHit:Connect("Activated", function() KeyState:SetOpen(false) end)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), function()
            if KeyState.IsOpen then KeyPanel.Instance.Position = KeyPlace(2) end
        end)

        KeyBoxHit:Connect("MouseButton1Click", function()
            CaptureKey(KeyState, KeyText.Instance, function(Key)
                if Key then Library:SetMenuKeybind(Key, true) end
                KeyText.Instance.Text = KeyName(Library.MenuKeybind)
            end, true)
        end)

        -- Reuse the action and bind logic, including the retry path after a partial unload.
        local Band = MakeFrame({ Parent = ProfilePanel.Instance, Pos = UDim2.fromOffset(0, 226),
            Size = UDim2.new(1, 0, 0, 46), Raw = Menu.Black, Alpha = 0.04, Z = 46 })
        local Rule = MakeFrame({ Parent = Band.Instance, Size = UDim2.new(1, 0, 0, 2), Raw = Menu.Outline, Z = 47 })
        Menu.Watch("Outline", Rule.Instance, "BackgroundColor3")
        local UnloadSection = { Width = ProfileW + 10 }
        function UnloadSection:AddRow(Height)
            return MakeFrame({
                Parent = ProfilePanel.Instance,
                Pos = UDim2.fromOffset(-5, 230),
                Size = UDim2.fromOffset(self.Width, Height),
                Z = 46
            })
        end

        local UnloadButton = Library.Button(UnloadSection, {
            Name = "Unload", TextOnly = true,
            Callback = function()
                if Library.UnloadRecovery then return end
                Library.LastUnloadClick = os.clock()
                Library:Unload()
            end
        })
        local Exit = UnloadButton.Items
        Items.UnloadButton = UnloadButton
        Exit.Icon = MakeImage({ Parent = Exit.Frame.Instance, Icon = "log-out", Fit = true, Raw = Menu.NavInk,
            Anchor = Vector2.new(0, 0.5), Pos = UDim2.new(0, 4, 0.5, 0), Size = UDim2.fromOffset(18, 18), Z = 7 })
        Exit.Label.Instance.TextXAlignment = Enum.TextXAlignment.Left
        Exit.Label.Instance.TextSize = 18
        Exit.Label.Instance.Position = UDim2.fromOffset(32, 0)
        Exit.Hit:OnHover(function()
            Exit.Icon:Tween({ Position = UDim2.new(0, 7, 0.5, 0), ImageColor3 = Menu.Ink })
        end, function()
            Exit.Icon:Tween({ Position = UDim2.new(0, 4, 0.5, 0), ImageColor3 = Menu.NavInk })
        end)
        -- Keep the existing menu button usable after tracked UI connections disconnect.
        Library.UnloadRetryConnection = UnloadButton.Items.Hit.Instance.Activated:Connect(function()
            if Library.UnloadRecovery and not Library.Unloading
                and os.clock() - (Library.LastUnloadClick or 0) > 0.3 then
                Library.LastUnloadClick = os.clock()
                Library:Unload()
            end
        end)
        -- Native controls use section layers; lift them into the profile popup.
        for _, Child in UnloadButton.Items.Row.Instance:GetDescendants() do
            if Child:IsA("GuiObject") then
                Child.ZIndex += 42
            end
        end

        local function ProfilePlace(Extra)
            local Anchor = Items.Avatar.Instance
            local PScale = Library:GetScreenScale()
            local Right = Anchor.AbsolutePosition.X + Anchor.AbsoluteSize.X
            local Viewport = Workspace.CurrentCamera.ViewportSize / PScale
            local PanelH = ProfilePanel.Instance.Size.Y.Offset
            local X = Right / PScale + 12
            local Y = (Anchor.AbsolutePosition.Y + Anchor.AbsoluteSize.Y + GuiInset) / PScale - PanelH + (Extra or 0)
            return UDim2.fromOffset(
                math.clamp(X, 0, math.max(Viewport.X - ProfileW, 0)),
                math.clamp(Y, 0, math.max(Viewport.Y - PanelH, 0))
            )
        end

        RefreshProfilePos = function()
            if Profile.IsOpen then
                ProfilePanel.Instance.Position = ProfilePlace(10)
            end
        end

        AttachPopup({
            Popup = Profile,
            Frame = ProfilePanel,
            Level = 45,
            GetAnchor = function()
                return Items.ProfileHit.Instance
            end,
            Place = ProfilePlace,
            From = -2,
            To = 10,
            HoldOpen = function()
                return KeyState.IsOpen
            end
        })

        function Window:RefreshPreferenceControls()
            ScalePercent = NormalizeSliderNumber(Library.UserScale * 100, 50, 150, 0.1)
            local Normal = math.clamp((ScalePercent - 50) / 100, 0, 1)
            SetScaleValueText(FormatSliderNumber(ScalePercent) .. "%")
            ScaleFill.Instance.Size = UDim2.new(Normal, 0, 1, 0)
            ScaleKnob.Instance.Position = UDim2.new(Normal, 0, 0.5, 0)
            KeyText.Instance.Text = KeyName(Library.MenuKeybind)
            for _, Refresh in SettingsSwitches do Refresh() end
            Library:RefreshKeybinds()
            self:RefreshArrayList()
        end

        Window.Profile = Profile

        Items.ProfileHit:Connect("MouseButton1Down", function()
            Profile:SetOpen(not Profile.IsOpen)
        end)

        -- Keep all controls mounted and preloaded. Inactive pages live outside
        -- the animated UIScale, and only change parents when navigation changes.
        Items.InactivePages = MakeFrame({
            Parent = Library.Holder.Instance, Size = UDim2.fromOffset(SubW, ContentH)
        })
        Items.InactivePages.Instance.Visible = false
        Items.Content = MakeFrame({
            Parent = Items.Main.Instance,
            Pos = UDim2.fromOffset(SubX, ContentY),
            Size = UDim2.fromOffset(SubW, ContentH),
            Clip = true,
            Z = 2
        })

        for _, Actions in Library.ActionPanels do
            if not Actions.OwnerWindow then Actions.OwnerWindow = Window end
            if Actions.OwnerWindow == Window then Window.ShowArrayList = Actions.Visible end
        end
        function Window:RefreshArrayList()
            local Bound = rawget(self, "ActionsListPanel")
            if Bound and Bound.Instance.Parent then
                Bound:SetVisible(self.ShowArrayList)
                return
            end
            for _, Actions in Library.ActionPanels do
                if Actions.OwnerWindow == self and Actions.Instance.Parent then
                    Actions:SetVisible(self.ShowArrayList)
                end
            end
        end
        if Params.ActionsList then Library.BindActionsList(Window, Params.ActionsList) end
        for _, Refresh in SettingsSwitches do Refresh() end

        Window.Items = Items
        Window.StopDrag = Items.Root:MakeDraggable(Items.Root.Instance, "Render", {
            Items.Main.Instance, Items.TopBar.Instance, Items.Brand.Instance, Items.Footer.Instance,
            Items.Content.Instance
        })

        table.insert(Library.Windows, Window)
        Menu.RefreshNotifications()
        Library:UpdateInputCapture()

        function Window:Center()
            self.StopDrag()
            local CScale = Library:GetScreenScale()
            local Vp = Workspace.CurrentCamera.ViewportSize

            Items.Root.Instance.Position = UDim2.fromOffset(
                Vp.X / (2 * CScale) - RootW / 2,
                Vp.Y / (2 * CScale) - RootH / 2
            )
        end

        function Window:LayoutRail()
            local Cells = {}
            for _, Tab in self.Tabs do table.insert(Cells, Tab.Items.Cell) end
            Menu.Layout(Items.MainStrip, Cells, self.Current and self.Current.Items.Cell, true, self.IsOpen)
        end

        function Window:LayoutSubBar()
            local Tab = self.Current
            local Cells, Selected = {}, nil
            if Tab then
                for _, Root in Tab.Subs do
                    local Cell = Root.Items.Cell
                    table.insert(Cells, Cell)
                    local Active = Root == Tab.Current
                    if Active then Selected = Cell end
                    -- Keep the whole lower strip stable. Only the highlight depends
                    -- on which root and page are active.
                    if #Root.Pages > 1 then
                        for _, Page in Root.Pages do
                            local Child = Page.Items.PageCell
                            if Child ~= Cell then
                                table.insert(Cells, Child)
                                if Active and Root.CurrentPage == Page then Selected = Child end
                            end
                        end
                    end
                end
            end
            local Strip = Items.SubStrip
            local Showing = {}
            for _, Cell in Cells do
                Showing[Cell] = true
                if Cell.Holder.Instance.Parent ~= Strip.Scroll.Instance then
                    Cell.Holder.Instance.Parent = Strip.Scroll.Instance
                end
            end
            for _, Cell in Strip.Cells or {} do
                if not Showing[Cell] then
                    Cell.Holder.Instance.Visible = false
                    Cell.Holder.Instance.Parent = Items.InactivePages.Instance
                end
            end
            local SameTab = Strip.ParentTab == Tab
            if not SameTab then
                -- Different top-level tabs reuse this indicator. Never carry a slide across them.
                if Strip.Motion then Strip.Motion:Cancel() end
                Strip.Motion, Strip.At, Strip.Bounds = nil, nil, nil
                Strip.ParentTab = Tab
            end
            Strip.Cells = Cells
            Menu.Layout(Strip, Cells, Selected, false, self.IsOpen and SameTab)
            self:LayoutRail()
        end
        Window.FitSubBar = Window.LayoutSubBar

        -- Scale the whole menu about its own center without changing the saved UI scale.
        local function Zoom(Open)
            if Window.ZoomMotion then Window.ZoomMotion:Cancel() end
            local Surface = Items.Zoom.Instance
            if not Items.Root.Instance.Visible then Surface.Scale = 0.015 end
            Items.Root.Instance.Visible = true
            local Target = Open and 1 or 0.015
            local Duration = (Open and 0.4 or 0.21) * math.abs(Target - Surface.Scale)
            local Motion = Items.Zoom:Tween({ Scale = Target }, TweenInfo.new(math.max(0.03, Duration),
                Enum.EasingStyle.Cubic, Enum.EasingDirection.Out))
            Window.ZoomMotion = Motion
            Motion.Completed:Once(function(State)
                if State ~= Enum.PlaybackState.Completed or Window.ZoomMotion ~= Motion then return end
                Window.ZoomMotion = nil
                if not Window.IsOpen then Items.Root.Instance.Visible = false end
            end)
        end

        local function CurrentPage()
            local Root = Window.Current and Window.Current.Current
            return Root and Root.CurrentPage
        end

        -- The two navigation indicators animate independently. Move input ownership
        -- synchronously: there is never a transparent button over the new page.
        function Window:SwitchPage(Select)
            if self.SearchOpen then self:CloseSearch() end
            local Old = CurrentPage()
            Select()
            local New = CurrentPage()
            if Old == New then return end
            if Old then
                Old.Active = false
                Old.Items.Page.Instance.Visible = false
                local Outgoing = Old.Items.Page.Instance
                Library.VirtualInput:Block(Outgoing, true)
                -- Drain an activation already queued by native input in this frame.
                Library:Delay(0, function() Library.VirtualInput:Block(Outgoing, false) end)
                ClearHighlight()
            end
            if New then Library.VirtualInput:Block(New.Items.Page.Instance, false) end
        end

        function Window:SetOpen(Bool)
            if Library.Unloaded then return end
            if Bool and (Session.UIBootRunning or Session.LastUIError) then return end
            if Bool and not Session.Completed and not Library:CompleteBootstrap() then return end
            if not Bool and not Window.IsOpen and not Items.Root.Instance.Visible then return end
            if Window.IsOpen == Bool then return end
            if not Bool then Window.StopDrag() end
            Library.VirtualInput:Block(Items.Root.Instance, not Bool)
            Window.IsOpen = Bool
            if Session.Launcher then Session.Launcher:Reflect(Bool) end
            Menu.RefreshNotifications()
            for _, Panel in Library.ActionPanels do
                if Panel.OwnerWindow == self and Panel.UpdateDragging then Panel:UpdateDragging() end
            end
            for _, Panel in Library.KeybindPanels do
                if Panel.OwnerWindow == self then
                    Panel:RefreshMenuState()
                    Panel:UpdateDragging()
                end
            end
            if self.StatusPanel then self.StatusPanel:UpdateDragging() end
            if self.IndicatorPanel then self.IndicatorPanel:UpdateDragging() end
            WallpaperRenderer:SetMenuOpen(Bool)
            Library:UpdateInputCapture()

            if not Bool then
                Menu.Hotkeys:Decide(false)
                Library:CancelKeyCapture()
                Window:CloseSearch()
                Window:RefreshHeaderHover()
                ClearHighlight()
                Library:CloseAllPopups()
            end

            local Sub = Window.Current and Window.Current.Current
            if Bool and Sub and Sub.SnapVisible then
                Sub:SnapVisible()
            end

            Zoom(Bool)
        end

        Library:Connect(UserInputService.InputBegan, function(Input, Processed)
            if not Session.Completed or Library.Binding or Library.BlockedInput == Input then return end
            if UserInputService:GetFocusedTextBox() then return end
            if Processed and Input.UserInputType ~= Enum.UserInputType.Keyboard then return end

            if Input.UserInputType == Enum.UserInputType.Keyboard and Input.KeyCode == Library.MenuKeybind then
                Window:SetOpen(not Window.IsOpen)
            end
        end)

        local function ScrollToRow(Row)
            local Section = Row.Section
            local Page = Section.SubTab
            local Scroll = Page.Tab.Items.Page.Instance
            local ColumnTop = Section.Column and Section.Column.Scroll.Instance.Position.Y.Offset or 0
            local Y = Page.Items.Page.Instance.Position.Y.Offset + ColumnTop + Section.Y + Section.Items.Frame.Instance.Position.Y.Offset + Row.Y
            local Limit = math.max(Scroll.CanvasSize.Y.Offset - Scroll.Size.Y.Offset, 0)
            Scroll.CanvasPosition = Vector2.new(0, math.clamp(Y - 8, 0, Limit))
        end
        local Box = Items.SearchBox.Instance
        local Revision = 0
        local FadeSearch = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        Window.SearchOpen = false

        local function GoTo(Result)
            local Match = Result.Row
            if not Match.Frame.Instance.Parent or not Window.IsOpen then return end
            local Page = Match.Section.SubTab
            if Page ~= CurrentPage() then
                Window:SwitchPage(function()
                    local Root = Page.ParentSub or Page
                    Root.CurrentPage = Page
                    Page:Select(true)
                end)
            end
            ScrollToRow(Match)
            local Labels, Strokes = {}, {}
            local function Mark(Label)
                if Label and Label.Parent then Labels[Label] = RestingColor(Label, Label.TextColor3) end
            end
            if Result.Button then
                Mark(Result.Button.Items.Label.Instance)
            else
                for _, Row in Result.Rows do
                    Mark(Row.SearchLabel)
                    local Stroke = Row.SearchStroke
                    if Stroke and Stroke.Parent then Strokes[Stroke] = Stroke.Color end
                end
            end
            Highlight = { Labels = Labels, Strokes = Strokes, Elapsed = 0, Page = Page }
        end

        local List = Menu.SearchGrid(Window, Items)
        Items.SearchResults = List
        function Window:CloseSearch(Result)
            if not self.SearchOpen then return end
            self.SearchOpen = false
            Revision += 1
            List:Hide()
            Library.VirtualInput:Block(Items.Search.Instance, true)
            if Box:IsFocused() then Box:ReleaseFocus(false) end
            Box.Text = ""
            Items.BrandHit.Instance.Visible = false
            Items.Brand.Instance.Visible = true
            Items.Brand.Instance.TextTransparency = 1
            Items.Brand.Instance.TextStrokeTransparency = 1
            Items.Brand:Tween({ TextTransparency = 0, TextStrokeTransparency = 0.48 }, FadeSearch)
            Items.Search:FadeDescendants(false, function()
                if not Window.SearchOpen then Items.BrandHit.Instance.Visible = true end
            end, FadeSearch)
            if Result then GoTo(Result) end
        end

        Items.SearchButton:Connect("Activated", function()
            if Window.SearchOpen then Window:CloseSearch() return end
            Library:CloseAllPopups()
            ClearHighlight()
            Revision += 1
            Window.SearchOpen = true
            Library.VirtualInput:Block(Items.Search.Instance, false)
            Items.Brand.Instance.Visible = false
            Items.Search:FadeDescendants(true, nil, FadeSearch)
            Box:CaptureFocus()
        end)

        Library:Connect(Box:GetPropertyChangedSignal("Text"), function()
            if not Window.SearchOpen then return end
            Revision += 1
            local Token = Revision
            local Matches, HasQuery = Menu.FindFunctions(Window, Box.Text)
            if not HasQuery then List:Hide() return end
            List:Show(Matches)
            if #Matches == 1 then
                Library:Delay(0.14, function()
                    if Window.SearchOpen and Revision == Token then Window:CloseSearch(Matches[1]) end
                end)
            end
        end)
        Items.SearchBox:Connect("FocusLost", function(Enter)
            if Enter and Window.SearchOpen then Window:CloseSearch(List.Matches[List.Index]) end
        end)
        Library:Connect(UserInputService.InputBegan, function(Input)
            if not Window.SearchOpen then return end
            if Input.KeyCode == Enum.KeyCode.Escape then Window:CloseSearch() return end
            if Input.KeyCode == Enum.KeyCode.Up or Input.KeyCode == Enum.KeyCode.Down then
                List:Select(List.Index + (Input.KeyCode == Enum.KeyCode.Up and -1 or 1), true)
                return
            end
            local Kind = Input.UserInputType
            if Kind ~= Enum.UserInputType.MouseButton1 and Kind ~= Enum.UserInputType.MouseButton2
                and Kind ~= Enum.UserInputType.Touch then return end
            local Point = Library:GetPointerPosition(Input)
            if PointInside(Point, Items.Search.Instance) or PointInside(Point, Items.SearchButton.Instance) then return end
            if List.Open and (PointInside(Point, List.Scroll.Instance) or next(Library.OpenFrames) ~= nil) then
                -- Do not auto-navigate mid-gesture or treat a scroll as a selection.
                Revision += 1
                return
            end
            Window:CloseSearch()
        end)
        Library:Connect(UserInputService.WindowFocusReleased, function() Window:CloseSearch() end)

        function Window:PlayIntro()
            if not Session.Completed or not Window.IsOpen then return end
            Items.Zoom.Instance.Scale = 0.015
            Zoom(true)
        end

        Menu.CreateIndicators(Window)
        if not Session.UIBootRunning and not Session.Completed then
            Library:Defer(function()
                if not Library.Unloaded and not Session.LastUIError then Library:CompleteBootstrap() end
            end)
        end

        return setmetatable(Window, Library)
    end

    local function HintText(Value)
        return type(Value) == "string" and Value:find("%S") and Value or nil
    end

    -- One non-interactive overlay for both the native and virtual menu cursor.
    local CardHint = {}
    function CardHint:Bind(Glyph, Text, OnPress, Z)
        local Hit = MakeButton({
            Parent = Glyph.Instance, Size = UDim2.fromScale(1, 1), Z = Z or Glyph.Instance.ZIndex + 1
        })
        Hit.Instance.Selectable = false
        if OnPress then Hit:Connect("Activated", OnPress) end
        local function ReadText()
            return HintText(type(Text) == "function" and Text() or Text)
        end
        Hit:OnHover(function()
            local CurrentText = ReadText()
            if not CurrentText then return end
            self.ReadText = ReadText
            self.Anchor = Hit.Instance
            if not self.Panel then
                self.Panel = MakeFrame({ Parent = Library.PopupHolder.Instance, Color = "Light", Round = 4, Z = 101 })
                self.Panel.Instance.Visible = false
                self.Label = MakeText({ Parent = self.Panel.Instance, Wrap = true, TextSize = 13,
                    Pos = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 1, -8), Z = 102 })
                Library:Connect(RunService.RenderStepped, function()
                    local Anchor = self.Anchor
                    if not Anchor then return end
                    local Camera = Workspace.CurrentCamera
                    local Pointer = Library:GetGuiPointerLocation()
                    if not Camera or not Library.VirtualInput:Layer(Anchor, Pointer) then
                        self.Anchor = nil
                        self.Panel.Instance.Visible = false
                        return
                    end
                    local CurrentText = self.ReadText()
                    if not CurrentText then
                        self.Anchor = nil
                        self.Panel.Instance.Visible = false
                        return
                    end
                    local Scale = Library:GetScreenScale()
                    local Position = Anchor.AbsolutePosition
                    if self.Layout and self.Layout.Text == CurrentText and self.LastX == Position.X
                        and self.LastY == Position.Y and self.Layout.Scale == Scale and self.Panel.Instance.Visible
                        and self.View == Camera.ViewportSize then return end
                    self.LastX, self.LastY, self.View = Position.X, Position.Y, Camera.ViewportSize
                    local TextSize = self.Label.Instance.TextSize
                    local Bounds = Camera.ViewportSize / Scale
                    local MaxWidth = math.min(256, math.max(17, Bounds.X - 8))
                    local Layout = self.Layout
                    if not Layout or Layout.Text ~= CurrentText or Layout.Scale ~= Scale
                        or Layout.TextSize ~= TextSize or Layout.MaxWidth ~= MaxWidth then
                        local Measured = MeasureText(CurrentText, TextSize, math.max(1, MaxWidth - 16), UiFont)
                        -- Measuring a font can yield. Discard results from an old hover or scale.
                        if self.Anchor ~= Anchor or self.ReadText() ~= CurrentText
                            or Library:GetScreenScale() ~= Scale or self.Label.Instance.TextSize ~= TextSize then return end
                        Layout = {
                            Text = CurrentText, Scale = Scale, TextSize = TextSize, MaxWidth = MaxWidth,
                            Width = math.min(MaxWidth, math.max(32, math.ceil(Measured.X) + 18)),
                            TextHeight = math.ceil(Measured.Y) + 2
                        }
                        self.Layout = Layout
                    end
                    self.Label.Instance.Text = CurrentText
                    self.Label.Instance.Size = UDim2.fromOffset(Layout.Width - 16, Layout.TextHeight)
                    local Width, Height = Layout.Width, Layout.TextHeight + 8
                    local Panel = self.Panel.Instance
                    Panel.Size = UDim2.fromOffset(Width, Height)
                    local Pos = (Anchor.AbsolutePosition + GuiService:GetGuiInset()) / Scale
                    local Y = Pos.Y - Height - 5
                    if Y < 4 then Y = Pos.Y + Anchor.AbsoluteSize.Y / Scale + 5 end
                    Panel.Position = UDim2.fromOffset(math.clamp(Pos.X, 4, math.max(4, Bounds.X - Width - 4)),
                        math.clamp(Y, 4, math.max(4, Bounds.Y - Height - 4)))
                    Panel.Visible = true
                end)
                self.Label.Instance.TextYAlignment = Enum.TextYAlignment.Top
            end
            self.Label.Instance.Text = CurrentText
            self.Layout = nil
        end, function()
            if self.Anchor == Hit.Instance then
                self.Anchor = nil
                self.Panel.Instance.Visible = false
            end
        end)
    end

    -- Status icons describe a feature; they do not enable protective behavior.
    Library.StatusIconVersion = 1
    local StatusPresets = {
        Shield = { Icon = "shield", Color = Color3.fromRGB(140, 240, 185),
            Tooltip = "Safe: reduces detection risk and makes this function safer to use." },
        Warning = { Icon = "triangle-alert", Color = Color3.fromRGB(255, 197, 92),
            Tooltip = "Warning: high detection risk. Repeated calls may be detected by the server over time." }
    }

    local function ValidateStatus(Value)
        assert(Value == false or StatusPresets[Value] ~= nil,
            "StatusIcon: expected 'Shield', 'Warning', or false")
    end

    local function NormalizeStatus(Config, HasValue)
        if Config == nil then Config = "Warning" end
        if type(Config) ~= "table" then
            ValidateStatus(Config)
            return Config
        end
        assert(HasValue, "StatusIcon: Enabled/Disabled requires a toggle")
        ValidateStatus(Config.Enabled)
        ValidateStatus(Config.Disabled)
        return { Enabled = Config.Enabled, Disabled = Config.Disabled }
    end

    -- The glyph and the touch target share a single center in the actual row.
    function Menu.RowIcon(Parent, Right, Icon)
        local Hit = MakeButton({ Parent = Parent, Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(1, Right - 9, 0.5, 0), Size = UDim2.fromOffset(28, 30), Z = 10 })
        local Glyph = MakeImage({ Parent = Hit.Instance, Icon = Icon, Fit = true, Raw = Menu.Paper,
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(18, 18), Z = 11 })
        local Info = TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
        Hit:OnHover(function()
            Glyph:Tween({ ImageColor3 = Menu.Ink, Rotation = Icon == "settings" and 30 or 0 }, Info)
        end, function()
            Glyph:Tween({ ImageColor3 = Icon == "settings" and Menu.Gear or Menu.Paper, Rotation = 0 }, Info)
        end)
        return Glyph, Hit
    end
    -- Reserve fixed slots immediately to the left of the bind gear.
    local BadgeSize, BadgeGap = 18, 7
    local function BuildStatusIcon(Config, Owner, HasValue)
        Config = NormalizeStatus(Config, HasValue)
        local Badge = { Config = Config, Kind = false, Visible = true }
        local Gear = Owner.Items.BindHit.Instance
        local Offset = Gear.Position.X.Offset - (#Owner.StatusIcons + 1) * (BadgeSize + BadgeGap)
        local Glyph = MakeImage({
            Parent = Gear.Parent,
            Icon = "triangle-alert",
            Raw = StatusPresets.Warning.Color,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(1, Offset, 0.5, 0),
            Size = Owner.Items.BindIcon.Instance.Size,
            Fit = true,
            Z = 10
        })
        Badge.Instance = Glyph.Instance
        Badge.Items = { Icon = Glyph }

        function Badge:Refresh()
            local Kind = self.Config
            if type(Kind) == "table" then
                if Owner.Value then Kind = Kind.Enabled else Kind = Kind.Disabled end
            end
            local Preset = StatusPresets[Kind]
            if Preset then
                ApplyIcon(Glyph.Instance, Preset.Icon)
                Glyph.Instance.ImageColor3 = Preset.Color
            end
            self.Kind = Kind
            Glyph.Instance.Visible = self.Visible and Preset ~= nil
        end

        function Badge:Set(NewConfig)
            self.Config = NormalizeStatus(NewConfig, HasValue)
            self:Refresh()
            return self
        end

        function Badge:Get()
            return self.Kind
        end

        function Badge:SetVisible(Visible)
            self.Visible = Visible == true
            self:Refresh()
            return self
        end

        -- Keep the semantic color through theme changes; normal fade behavior
        -- is supplied by MakeImage/Library.Create, including transparency baselines.
        Glyph:AddToTheme({ ImageColor3 = function()
            local Preset = StatusPresets[Badge.Kind]
            return Preset and Preset.Color or StatusPresets.Warning.Color
        end })
        CardHint:Bind(Glyph, function()
            local Preset = StatusPresets[Badge.Kind]
            return Preset and Preset.Tooltip
        end)
        Badge:Refresh()
        return Badge
    end

    Library.SetControlFlag = function(Self, Flag, Value)
        if Library.Unloaded then return end
        Library.Flags[Flag] = Value
        local Snapshots = Library.AutoSaveControlSnapshots or {}
        Library.AutoSaveControlSnapshots = Snapshots
        local Ok, Encoded = pcall(function() return HttpService:JSONEncode(Value) end)
        if not Ok then return end
        local Previous = Snapshots[Flag]
        Snapshots[Flag] = Encoded
        local Auto = Library.AutoSave
        if Previous == nil or Previous == Encoded or not Auto or not Auto.Ready or Auto.Restoring then return end
        Auto.LastControlChangeAt = os.clock()
        Auto.PendingAt = Auto.LastControlChangeAt
        Auto.VisualActive = true
        -- An explicitly changed control must never be overwritten by delayed restore.
        Auto.Applied[Flag] = Library.SetFlags[Flag]
        Library:SetAutoSaveStatus("pending", Auto.Message)
    end

    Library.RefreshNavigationTitle = function(Window)
        Window.Items.Brand.Instance.Text = Window.Name
    end

    Library.Tab = function(Self, Params)
        Params = Params or { }

        local Window = Self

        local Tab = {
            Name = Params.Name or "Tab",
            Icon = Params.Icon or "circle",
            Window = Window,
            Subs = { },
            Current = nil,
            Active = false,
            Items = { }
        }

        if Params.StatusIcon ~= nil then
            Tab.StatusKind = NormalizeStatus(Params.StatusIcon, false)
            local Preset = StatusPresets[Tab.StatusKind]
            if Preset then Tab.Icon = Preset.Icon end
        end

        local Items = { }

        Items.Page = Library:Create("ScrollingFrame", {
            Parent = Window.Items.Content.Instance,
            Size = UDim2.fromOffset(Window.ContentW, Window.ContentH),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 0,
            Active = true,
            ScrollingEnabled = true,
            ElasticBehavior = Enum.ElasticBehavior.Never,
            VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Right,
            ScrollBarImageColor3 = Menu.Edge, ScrollBarImageTransparency = 0.68,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            Visible = false,
            ZIndex = 3
        })
        Menu.Watch("Edge", Items.Page.Instance, "ScrollBarImageColor3")

        function Tab:GetPages()
            local Pages = { }
            for _, RootSub in Tab.Subs do
                for _, Page in RootSub.Pages do table.insert(Pages, Page) end
            end
            return Pages
        end

        function Tab:ReflowContent()
            local Y = 0
            for _, Sub in Tab:GetPages() do
                local ColumnTop = Sub.WideSection and Sub.WideSection.Height or 0
                local Height = math.max(Sub.CustomHeight or 0, ColumnTop)
                for _, Column in Sub.Columns do
                    local Pos = Column.Scroll.Instance.Position
                    if Pos.Y.Offset ~= ColumnTop then
                        Column.Scroll.Instance.Position = UDim2.fromOffset(Pos.X.Offset, ColumnTop)
                    end
                    local ColumnHeight = Column.Scroll.Instance.CanvasSize.Y.Offset
                    if Column.Scroll.Instance.Size.Y.Offset ~= ColumnHeight then
                        Column.Scroll.Instance.Size = UDim2.fromOffset(Column.Width, ColumnHeight)
                    end
                    Height = math.max(Height, ColumnTop + ColumnHeight)
                end
                local RootSub = Sub.ParentSub or Sub
                local Selected = Tab.Current == RootSub and RootSub.CurrentPage == Sub
                if Sub.Items.Page.Instance.Size.Y.Offset ~= Height then
                    Sub.Items.Page.Instance.Size = UDim2.fromOffset(Window.ContentW, Height)
                end
                local Page = Sub.Items.Page.Instance
                Sub.Active = Window.Current == Tab and Selected
                local Host = Sub.Active and Items.Page.Instance or Window.Items.InactivePages.Instance
                if Page.Parent ~= Host then Page.Parent = Host end
                Page.Visible = Sub.Active and Height > 0
                if Sub.Active then Library.VirtualInput:Block(Page, false) end
                if Selected then Y = Height end
            end
            local Scroll = Items.Page.Instance
            local CanvasHeight = math.max(Y, 0)
            local ViewHeight = Scroll.Size.Y.Offset
            local MaxScroll = math.max(CanvasHeight - ViewHeight, 0)
            Scroll.CanvasSize = UDim2.fromOffset(0, CanvasHeight)
            Scroll.ScrollingEnabled = MaxScroll > 0
            Scroll.ScrollBarThickness = MaxScroll > 0 and 3 or 0
            Scroll.CanvasPosition = Vector2.new(0, math.clamp(Scroll.CanvasPosition.Y, 0, MaxScroll))
        end

        local Cell = Menu.Cell(Window.Items.MainStrip, Tab.Name, function()
            Window:SwitchPage(function() Tab:Select() end)
        end,
            StatusPresets[Tab.StatusKind])
        Items.Cell, Items.Row, Items.Hit, Items.Label = Cell, Cell.Holder, Cell.Hit, Cell.Label
        Tab.Items = Items

        function Tab:StatusIcon(Config)
            Config = NormalizeStatus(Config, false)
            if not self.StatusBadge then
                local Badge = { Visible = true, Items = {} }
                function Badge:Refresh()
                    Cell:Status(self.Visible and StatusPresets[self.Kind] or nil)
                    Items.Icon, self.Items.Icon = Cell.Icon, Cell.Icon
                    self.Instance = Cell.Icon and Cell.Icon.Instance
                end
                function Badge:Set(Kind)
                    self.Kind = NormalizeStatus(Kind, false)
                    Tab.StatusKind = self.Kind
                    self:Refresh()
                    return self
                end
                function Badge:Get() return self.Kind end
                function Badge:SetVisible(Visible)
                    self.Visible = Visible == true
                    self:Refresh()
                    return self
                end
                self.StatusBadge = Badge
            end
            return self.StatusBadge:Set(Config)
        end

        function Tab:SetVisual(Active)
            Tab.Active = Active
            Cell:Select(Active)
        end

        local function EnterFirstSub(Instant)
            local Sub = Tab.Current or Tab.Subs[1]
            if not Sub then return end

            Tab.Current = Sub

            for _, Other in Tab.Subs do
                Other:SetVisual(Other == Sub)
            end

            Sub:Show(true)
            Items.Page.Instance.Visible = true
        end

        function Tab:Select(Instant)
            if Window.Current == Tab then return end

            Library:CloseAllPopups()

            if Window.Current then
                Window.Current:SetVisual(false)
                Window.Current.Items.Page.Instance.Visible = false

                if Window.Current.Current then
                    Window.Current.Current.CurrentPage:Hide()
                end
            end

            Window.Current = Tab
            Tab:SetVisual(true)

            EnterFirstSub(Instant)
            Window:LayoutSubBar()
        end

        if Params.StatusIcon ~= nil then Tab:StatusIcon(Params.StatusIcon) end
        table.insert(Window.Tabs, Tab)
        if #Window.Tabs == 1 then
            Window.Current = Tab
            Tab:SetVisual(true)
        end
        Window:LayoutRail()

        return setmetatable(Tab, Library)
    end

    Library.SubTab = function(Self, Params)
        Params = Params or { }
        local StatusKind = Params.StatusIcon ~= nil and NormalizeStatus(Params.StatusIcon, false) or false
        local StatusPreset = StatusPresets[StatusKind]

        -- The selected root and its pages share the lower capsule.
        local ParentSub = rawget(Self, "Tab") and (rawget(Self, "ParentSub") or Self) or nil
        local Tab = ParentSub and ParentSub.Tab or Self
        local Window = Tab.Window

        local SubTab = {
            ParentSub = ParentSub,
            ActiveColor = Params.ActiveColor or "Accent",
            Name = Params.Name or "SubTab",
            Icon = Params.Icon or "circle",
            Tab = Tab,
            Window = Window,
            Sections = { },
            Columns = { },
            Active = false,
            Items = { }
        }

        local Items = { }
        local ContentW = Window.ContentW
        local ContentH = Window.ContentH
        local Count = Params.Columns or (ParentSub and ParentSub.ColumnCount) or Window.ColumnCount
        SubTab.ColumnCount = Count == 2 and 2 or 3
        local Gap = Library.WindowLayout.ColumnGap
        local ColW = math.floor((ContentW - Gap * (SubTab.ColumnCount - 1)) / SubTab.ColumnCount)

        if not ParentSub then
            SubTab.Pages = { SubTab }
            SubTab.CurrentPage = SubTab
        end

        local RootSub = ParentSub or SubTab
        local Strip = Window.Items.SubStrip
        local function SelectPage()
            Window:SwitchPage(function()
                RootSub.CurrentPage = SubTab
                SubTab:Select(true)
            end)
        end
        local Cell = Menu.Cell(Strip, SubTab.Name, SelectPage, StatusPreset)
        Cell.Holder.Instance.Visible = false
        Cell.Holder.Instance.Parent = Window.Items.InactivePages.Instance
        Items.Cell, Items.NavRow, Items.Label, Items.Hit = Cell, Cell.Holder, Cell.Label, Cell.Hit
        Items.Pill, Items.Icon = Cell.Fill, Cell.Icon
        SubTab.PageName = ParentSub and SubTab.Name or (Params.PageName or SubTab.Name)
        local PageCell = Cell
        if not ParentSub and SubTab.PageName ~= SubTab.Name then
            PageCell = Menu.Cell(Strip, SubTab.PageName, SelectPage)
            PageCell.Holder.Instance.Visible = false
            PageCell.Holder.Instance.Parent = Window.Items.InactivePages.Instance
        end
        Items.PageCell = PageCell
        Items.PageButton, Items.PageHit, Items.PageLabel = PageCell.Holder, PageCell.Hit, PageCell.Label

        Items.Page = MakeFrame({
            Parent = Window.Items.InactivePages.Instance,
            Size = UDim2.fromOffset(ContentW, ContentH),
            Z = 3
        })

        Items.Page.Instance.Visible = false
        -- All controls registered under this page share one visibility gate.
        local PageEntry = Library.VirtualInput.Objects[Items.Page.Instance]
        PageEntry.Scope, PageEntry.Page = Items.Page.Instance, true

        -- Share row centers across the page. A field under a checkbox occupies
        -- its own slot. Hidden controls consume no height. All units are local
        -- to the page, so zoom and dragging never need another layout pass.
        function SubTab:ReflowRows()
            -- The full-width section is a sibling of the columns. All of them
            -- scroll together in the tab's existing vertical viewport.
            local Wide = self.WideSection
            if Wide then
                local Lines, Y = {}, 2
                for _, Data in Wide.Rows do
                    if Data.Visible == false then continue end
                    table.insert(Lines, { Top = Y, Height = Data.Height })
                    Y += Data.Height
                end
                Wide:PlaceRows(Lines, 0)
            end
            local Slots = {}
            for _, Column in self.Columns do
                local Index = 0
                for _, Section in Column.Sections do
                    local Before = Section.HeaderHeight + (Index == 0 and 2 or 16)
                    for _, Data in Section.Rows do
                        if Data.Visible == false then continue end
                        Index += 1
                        local Slot = Slots[Index]
                        if not Slot then
                            Slot = { Before = 0, Height = 0 }
                            Slots[Index] = Slot
                        end
                        Slot.Before = math.max(Slot.Before, Before)
                        Slot.Height = math.max(Slot.Height, Data.Height)
                        Before = 0
                    end
                end
            end
            local Y = 0
            for _, Slot in Slots do
                Slot.Top = Y + Slot.Before
                Y = Slot.Top + Slot.Height
            end
            for _, Column in self.Columns do
                local Index = 0
                for _, Section in Column.Sections do
                    Index = Section:PlaceRows(Slots, Index)
                end
                local Last = Slots[Index]
                local Height = Last and Last.Top + Last.Height + 4 or 0
                local Scroll = Column.Scroll.Instance
                if Scroll.CanvasSize.Y.Offset ~= Height then
                    Scroll.CanvasSize = UDim2.fromOffset(0, Height)
                end
            end
            Tab:ReflowContent()
        end

        local function MakeColumn(X)
            local Scroll = Library:Create("ScrollingFrame", {
                Parent = Items.Page.Instance,
                BackgroundTransparency = 1,
                ScrollingEnabled = false,
                ScrollBarThickness = 0,
                ScrollBarImageTransparency = 1,
                Selectable = false,
                Active = true,
                Position = UDim2.fromOffset(X, 0),
                Size = UDim2.fromOffset(ColW, ContentH),
                CanvasSize = UDim2.fromOffset(0, 0),
                ZIndex = 3,
                BorderSizePixel = 0
            })

            local Column = {
                Scroll = Scroll,
                Width = ColW,
                Sections = { }
            }

            function Column:Reflow()
                SubTab:ReflowRows()
            end

            return Column
        end

        for Index = 1, SubTab.ColumnCount do
            SubTab.Columns[Index] = MakeColumn(math.round((Index - 1) * (ContentW - ColW) / (SubTab.ColumnCount - 1)))
        end
        SubTab.Items = Items

        function SubTab:SetPageVisual(Active)
            PageCell:Select(Active)
        end
        function SubTab:SetVisual(Active, Instant)
            Cell:Select(Active and RootSub.CurrentPage == SubTab, Instant)
        end

        function SubTab:Show(Instant)
            local SelectedPage = RootSub.CurrentPage
            -- Rows and sections already reflow when their content changes.
            for _, Page in RootSub.Pages do
                Page:SetPageVisual(Page == SelectedPage)
            end
            Tab:ReflowContent()
            if Window.Current == Tab then
                Tab.Items.Page.Instance.Visible = true
            end
            if Window.Current == Tab and Tab.Current == RootSub then
                Library.RefreshNavigationTitle(Window)
                Library:SafeCall(SelectedPage.PageIntro)
            end
        end

        function SubTab:Hide(OnDone)
            SubTab.Active = false
            Items.Page.Instance.Visible = false
            Items.Page.Instance.Parent = Window.Items.InactivePages.Instance
            if Window.Current ~= Tab then
                Tab.Items.Page.Instance.Visible = false
            end
            Library:SafeCall(OnDone)
        end

        function SubTab:SnapVisible()
            Tab.Items.Page.Instance.Visible = Window.Current == Tab
        end

        function SubTab:Select(Instant)
            Library:CloseAllPopups()
            if ParentSub then RootSub.CurrentPage = SubTab end
            Tab.Current = RootSub
            for _, Other in Tab.Subs do
                Other:SetVisual(Other == RootSub, Instant)
            end
            if Window.Current ~= Tab then
                Tab:Select(true)
            else
                SubTab:Show(true)
                Window:LayoutSubBar(true)
            end
            Tab.Items.Page.Instance.CanvasPosition = Vector2.zero
        end

        if ParentSub then
            table.insert(RootSub.Pages, SubTab)
        else
            table.insert(Tab.Subs, SubTab)
            if #Tab.Subs == 1 then Tab.Current = SubTab end
        end
        Window:LayoutSubBar()
        Tab:ReflowContent()
        if Window.Current == Tab then Tab.Items.Page.Instance.Visible = true end

        return setmetatable(SubTab, Library)
    end

    local function DescriptionHeight(Text, Width)
        if type(Text) ~= "string" or not Text:find("%S") then return 0 end
        return math.ceil(MeasureText(Text, 12, math.max(1, Width), UiFont).Y) + 6
    end

    local function DescriptionLabel(Parent, Text, Left, Top, Height, Z)
        if Height == 0 then return end
        local Label = MakeText({
            Parent = Parent, Text = Text, Color = "DimText", TextSize = 12, Wrap = true,
            Pos = UDim2.fromOffset(Left, Top), Size = UDim2.new(1, -Left - 12, 0, Height - 4), Z = Z
        })
        Label.Instance.TextYAlignment = Enum.TextYAlignment.Top
        return Label
    end

    -- Keep the input area independent from wrapped text. The outer row still
    -- owns the search record, divider and total layout height.
    local function ControlRow(Host, Height, Name, Params, DefaultIcon)
        local Icon = Params.Icon
        if Icon == nil and (rawget(Host, "Rows") or rawget(Host, "NextY")) then Icon = DefaultIcon end
        local Inset = Icon and 24 or 0
        local Caption = DescriptionHeight(Params.Description, Host.Width - Inset - 24)
        local Inline = rawget(Host, "Rows") and (DefaultIcon == "list" or DefaultIcon == "palette")
        if not Inline and Caption == 0 and Inset == 0 then return Host:AddRow(Height, Name) end
        if Caption > 0 and rawget(Host, "Rows") then Host.HasDetails = true end
        local Outer, Data = Host:AddRow(Height + Caption, Name)
        if Data then Data.LeadingInset = Inset end
        local Body = MakeFrame({
            Parent = Outer.Instance, Pos = UDim2.fromOffset(Inset, 0),
            Size = UDim2.new(1, -Inset, 0, Height), Z = Outer.Instance.ZIndex
        })
        local Glyph
        if Icon then
            local FieldIcon = DefaultIcon == "list" or DefaultIcon == "pencil" or DefaultIcon == "palette"
            Glyph = MakeImage({
                Parent = Outer.Instance, Icon = Icon, Color = "AccentText",
                Raw = typeof(Params.IconColor) == "Color3" and Params.IconColor or (FieldIcon and Menu.NavInk or nil),
                Size = UDim2.fromOffset(16, 16), Pos = UDim2.fromOffset(12, math.floor(((Inline and Height or math.min(Height, 32)) - 16) / 2)),
                Fit = true, Z = Outer.Instance.ZIndex + 1
            })
        end
        if Inline then
            -- The outer row owns the full column. Only move the visible group
            -- (icon, name, value, count and arrow), never the row or its caption.
            Outer.Instance.ClipsDescendants = true
            function Data:CenterInline(Left, Object, Fraction, Offset)
                local Width, Span = Outer.Instance.Size.X.Offset, Outer.Instance.AbsoluteSize.X
                if Span <= 0 then return end
                local Right = Inset + Object.Position.X.Offset + Fraction * Object.AbsoluteSize.X * Width / Span + Offset
                local Shift = math.round((Width - (Glyph and 12 or Left) - Right) / 2)
                if Body.Instance.Position.X.Offset == Inset + Shift then return end
                Body.Instance.Position = UDim2.fromOffset(Inset + Shift, 0)
                if Glyph then Glyph.Instance.Position = UDim2.fromOffset(12 + Shift, math.floor((Height - 16) / 2)) end
            end
        end
        DescriptionLabel(Outer.Instance, Params.Description, Inset + 12, Height, Caption, Outer.Instance.ZIndex + 1)
        return Body, Data, Glyph
    end

    Library.Section = function(Self, Params, FullWidth)
        Params = Params or { }

        local SubTab = Self
        local Side = Params.Side or 1

        if Side == "Right" then Side = SubTab.ColumnCount end
        if Side == "Center" or Side == "Middle" then Side = 2 end
        if Side == "Left" then Side = 1 end

        local Column = not FullWidth and (SubTab.Columns[Side] or SubTab.Columns[1]) or nil
        local Width = Column and Column.Width or SubTab.Window.ContentW
        local Container = Column and Column.Scroll.Instance or SubTab.Items.Page.Instance

        local Section = {
            Name = Params.Name or "Section",
            Icon = Params.Icon,
            Tooltip = Params.Tooltip,
            Description = Params.Description,
            SubTab = SubTab,
            Column = Column,
            FullWidth = FullWidth == true,
            Width = Width,
            Y = 0,
            Height = 0,
            Rows = { },
            Dirty = false,
            Items = { }
        }

        local Items = { }

        -- The header, controls and all their ancestors are transparent.
        Items.Holder = MakeFrame({ Parent = Container, Size = UDim2.fromOffset(Width, 40),
            OutlineFree = true, Z = 3 })

        Items.Header = MakeFrame({
            Parent = Items.Holder.Instance,
            Size = UDim2.fromOffset(Width, 28),
            Z = 3
        })

        Items.Label = MakeText({
            Parent = Items.Header.Instance,
            Text = Section.Name,
            TextSize = 14,
            Color = "DimText",
            Truncate = true,
            Pos = UDim2.fromOffset(12, 0),
            Size = UDim2.new(1, -24, 1, 0),
            Z = 4
        })

        Items.Frame = MakeFrame({
            Parent = Items.Holder.Instance,
            Pos = UDim2.fromOffset(0, 28),
            Size = UDim2.fromOffset(Width, 14),
            Z = 3
        })

        local Caption = DescriptionHeight(Params.Description, Section.Width - 24)
        local ShowHeading = Params.Header == true or (Params.Header ~= false and Caption > 0)
        local HeaderHeight = ShowHeading and (28 + Caption) or 0
        Items.Header.Instance.Visible = ShowHeading
        Section.HasDetails = Caption > 0
        Items.Label.Instance.Size = UDim2.new(1, -24, 0, 28)
        Items.Description = DescriptionLabel(Items.Header.Instance, Params.Description, 12, 26, Caption, 4)
        Items.Frame.Instance.Position = UDim2.fromOffset(0, HeaderHeight)
        Section.Items = Items

        function Section:GetContentWidth()
            return self.Width
        end
        Section.HeaderHeight = HeaderHeight
        function Section:PlaceRows(Slots, Index)
            local RenderWidth = self:GetContentWidth()
            self.RenderWidth = RenderWidth
            local Start, Bottom
            local Mounted = SubTab.Window.Items.SearchResults.Mounted
            for _, Data in self.Rows do
                local Object = Data.Frame.Instance
                local Shown = Data.Visible ~= false
                if Object.Visible ~= Shown then Object.Visible = Shown end
                if not Shown then continue end

                Index += 1
                local Slot = Slots[Index]
                Start = Start or Slot.Top - 2
                Data.Y = Slot.Top - Start + math.floor((Slot.Height - Data.Height) / 2)
                Bottom = Slot.Top + Slot.Height
                -- A search temporarily owns the live widgets. Update the
                -- restoration coordinates, not their positions in the results.
                local Target = Mounted[Object] or Object
                if Target.Position.Y.Offset ~= Data.Y then
                    Target.Position = UDim2.fromOffset(0, Data.Y)
                end
                if Target.Size.X.Offset ~= RenderWidth or Target.Size.Y.Offset ~= Data.Height then
                    Target.Size = UDim2.fromOffset(RenderWidth, Data.Height)
                end
            end
            self.Y = Start and Start - HeaderHeight or 0
            local FrameHeight = Start and Bottom - Start + 4 or 0
            self.Height = Start and HeaderHeight + FrameHeight or 0
            Items.Holder.Instance.Visible = Start ~= nil
            Items.Holder.Instance.Position = UDim2.fromOffset(0, self.Y)
            Items.Holder.Instance.Size = UDim2.fromOffset(RenderWidth, math.max(self.Height, 1))
            Items.Header.Instance.Size = UDim2.fromOffset(RenderWidth, HeaderHeight)
            Items.Frame.Instance.Size = UDim2.fromOffset(RenderWidth, FrameHeight)
            return Index
        end
        function Section:Reflow()
            SubTab:ReflowRows()
        end

        function Section:AddRow(Height, SearchName)
            local Frame = MakeFrame({
                Parent = Items.Frame.Instance,
                Size = UDim2.fromOffset(Section.Width, Height),
                Z = 4
            })

            local Data = {
                Frame = Frame,
                Height = Height,
                Y = 0,
                Visible = true,
                Name = SearchName or Section.Name,
                Section = Section,
                Window = SubTab.Window
            }

            table.insert(Section.Rows, Data)
            table.insert(Library.Searchables, Data)
            Section:Reflow()
            return Frame, Data
        end

        table.insert(SubTab.Sections, Section)
        if Column then table.insert(Column.Sections, Section)
        else SubTab.WideSection = Section end
        Section:Reflow()

        return setmetatable(Section, Library)
    end

    -- Share the bind editor's header, separator and theme updates with nested controls.
    function Menu.EditorPanel(Title, Width, Height, Level)
        local Panel = MakeFrame({ Parent = Library.UnusedHolder.Instance, Raw = Menu.Black,
            Size = UDim2.fromOffset(Width, Height), Z = Level })
        Panel.Stroke = Menu.EdgeStroke(Panel.Instance, "Edge", 2)
        Panel.Instance.Visible = false
        Panel.Caption = Menu.Text(Panel.Instance, Title, 17, Menu.NavInk, UDim2.fromOffset(6, 0),
            UDim2.new(1, -12, 0, 27), Level + 1, Menu.Round)
        Panel.Rule = MakeFrame({ Parent = Panel.Instance, Raw = Menu.Outline, Pos = UDim2.fromOffset(0, 27),
            Size = UDim2.new(1, 0, 0, 2), Z = Level + 1 })
        Menu.Watch("Outline", Panel.Rule.Instance, "BackgroundColor3")
        return Panel
    end

    -- Only build an editor once the gear is used. One input pair serves all row binds.
    function Menu.OpenBindingEditor(Bind)
        local Gear = Bind.Hit.Instance
        local Width = 190
        local Panel = Menu.EditorPanel(Bind.Name, Width, Bind.Action and 78 or 144, 40)
        Bind.Panel = Panel
        local KeyBox = MakeFrame({ Parent = Panel.Instance, Raw = Menu.Bar, Round = 6,
            Pos = UDim2.fromOffset(8, 37), Size = UDim2.new(1, -49, 0, 30), Z = 41 })
        Bind.Display = Menu.Text(KeyBox.Instance, KeyName(Bind.Key), 16, Menu.Ink, UDim2.fromOffset(3, 0),
            UDim2.new(1, -6, 1, 0), 42, Menu.Plain)
        Bind.KeyHit = MakeButton({ Parent = KeyBox.Instance, Z = 43 })
        Bind.KeyHit:Connect("Activated", function()
            CaptureKey(Bind, Bind.Display.Instance, function(Key) Bind:Set(Key, true) end)
        end)
        Bind.ClearHit = MakeButton({ Parent = Panel.Instance, Pos = UDim2.fromOffset(151, 37),
            Size = UDim2.fromOffset(31, 30), Z = 43 })
        MakeImage({ Parent = Bind.ClearHit.Instance, Icon = "x", Raw = Menu.Paper, Fit = true,
            Pos = UDim2.fromOffset(7, 7), Size = UDim2.fromOffset(16, 16), Z = 44 })
        Bind.ClearHit:Connect("Activated", function() Bind:Set(nil) end)
        if not Bind.Action then
            Bind.Modes = {}
            for Index, Mode in { "Toggle", "Hold" } do
                local Cell = MakeFrame({ Parent = Panel.Instance, Raw = Menu.Bar, Round = 6,
                    Pos = UDim2.fromOffset(8 + (Index - 1) * 89, 75), Size = UDim2.fromOffset(85, 28), Z = 41 })
                Menu.Text(Cell.Instance, Mode, 16, Menu.Ink, UDim2.fromOffset(0, 0),
                    UDim2.fromScale(1, 1), 42, Menu.Round)
                Cell.Hit = MakeButton({ Parent = Cell.Instance, Z = 43 })
                Cell.Hit:Connect("Activated", function() Bind:SetMode(Mode) end)
                Bind.Modes[Mode] = Cell
            end
            local NoticeRow = MakeFrame({ Parent = Panel.Instance,
                Pos = UDim2.fromOffset(8, 108), Size = UDim2.new(1, -16, 0, 30), Z = 41 })
            Bind.NotifyBox, Bind.NotifyFill = Menu.Checkbox(NoticeRow.Instance,
                UDim2.new(0, 4, 0.5, 0), 19, 42, true, false)
            Menu.Text(NoticeRow.Instance, "Notifications", Menu.FieldTextSize, Menu.Ink,
                UDim2.fromOffset(32, 1), UDim2.new(1, -34, 1, 0), 42, Menu.FunctionFace, Enum.TextXAlignment.Left)
            Bind.NotifyHit = MakeButton({ Parent = NoticeRow.Instance, Z = 44 })
            Bind.NotifyHit:Connect("Activated", function()
                if Bind.Picking then Library:CancelKeyCapture() end
                Bind:SetNotifications(not Bind.Notifications)
            end)
            Bind:Render(true)
        end
        AttachPopup({
            Popup = Bind, Frame = Panel, Level = 40,
            GetAnchor = function() return Gear end,
            Place = function(Offset)
                local Scale = Library:GetScreenScale()
                local P = Gear.AbsolutePosition
                return UDim2.fromOffset((P.X + Gear.AbsoluteSize.X) / Scale + 5 + Offset, (P.Y + GuiInset) / Scale)
            end,
            From = -6, To = 2, Retreat = RetreatLeft,
            OnClose = function()
                if Bind.Picking then Library:CancelKeyCapture() end
            end
        })
        Bind:SetOpen(true)
    end

    function Menu.InstallBinding(Owner, Host, Parent, Right, Action, Flag, Notifications)
        local Items = Owner.Items
        if Right ~= nil then
            Items.BindIcon, Items.BindHit = Menu.RowIcon(Parent, Right, "settings")
        end
        local Bind = {
            Name = Items.Label.Instance.Text, SourceInstance = Parent, Hit = Items.BindHit, RowBind = true,
            Action = Action and Owner or nil, Mode = Action and "Press" or "Toggle",
            ShowInList = true, Picking = false, IsOpen = false, Debounce = false
        }
        if not Action then
            Bind.LinkedToggle = Owner
            Bind.Notifications = Notifications == true
        end
        if rawget(Host, "SetChildDim") then Bind.Host = Host end
        Owner.Binding = Bind
        local AutoFlag = Flag and (tostring(Flag) .. ".keybind")
        if not AutoFlag and rawget(Host, "BindingPrefix") then
            AutoFlag = Host.BindingPrefix .. "/" .. (Action and "press/" or "toggle/") .. Owner.Name
        end
        local Page = rawget(Host, "SubTab")
        if not AutoFlag and Page then
            local Base = table.concat({ "UIBind", Page.Window.Name, Page.Tab.Name,
                Page.ParentSub and Page.ParentSub.Name or "", Page.Name, Host.Name,
                Action and "press" or "toggle", Owner.Name }, "/")
            AutoFlag = Base
            local Index = 1
            while Library.SetFlags[AutoFlag] do
                Index += 1
                AutoFlag = Base .. "/" .. Index
            end
        end
        function Bind:SetOpen(Open)
            if Open and self.Hit then Menu.OpenBindingEditor(self) end
        end
        function Bind:Render(Instant)
            if Items.BindIcon then Items.BindIcon.Instance.ImageColor3 = Menu.Gear end
            if self.Display then self.Display.Instance.Text = KeyName(self.Key) end
            if self.CompactKey then self.CompactKey.Instance.Text = KeyName(self.Key) end
            if self.NotifyFill then
                local Alpha = self.Notifications and 0 or 1
                Library:StampResting(self.NotifyFill.Instance, "BackgroundTransparency", Alpha)
                if Instant then self.NotifyFill.Instance.BackgroundTransparency = Alpha
                else self.NotifyFill:Tween({ BackgroundTransparency = Alpha }, Menu.CheckTween) end
            end
            if self.Modes then
                for Name, Cell in self.Modes do
                    local Color = Name == self.Mode and Menu.Selected or Menu.Bar
                    if Instant then Cell.Instance.BackgroundColor3 = Color
                    else Cell:Tween({ BackgroundColor3 = Color }) end
                end
            end
        end
        function Bind:Save(Instant)
            self:Render(Instant)
            if self.Flag then
                Library:SetControlFlag(self.Flag, { Key = self.Key and tostring(self.Key) or "None",
                    Mode = self.Mode, Notifications = self.Notifications })
            end
            Library:RefreshKeybinds()
        end
        function Bind:Release()
            if self.Held then
                self.Held = nil
                self.LinkedToggle:Set(false, "Hold")
            end
        end
        function Bind:Set(Key, Picked)
            if self.Picking then Library:CancelKeyCapture() end
            return Menu.Hotkeys:Assign(self, Key, Picked and "picked")
        end
        function Bind:ApplyKey(Key)
            self:Release()
            self.Key = Key
            self:Save(true)
        end
        function Bind:SetMode(Mode, Instant)
            self:Release()
            self.Mode = self.Action and "Press" or (Mode == "Hold" and "Hold" or "Toggle")
            self:Save(Instant)
        end
        function Bind:SetNotifications(Enabled)
            if self.Action or self.Notifications == (Enabled == true) then return end
            self.Notifications = Enabled == true
            self:Save(false)
        end
        local function Restore(Value)
            if type(Value) == "table" then
                if Value.Mode and not Bind.Action then Bind.Mode = Value.Mode == "Hold" and "Hold" or "Toggle" end
                if not Bind.Action and type(Value.Notifications) == "boolean" then
                    Bind.Notifications = Value.Notifications
                end
                Value = Value.Key
            end
            Bind:Set(Value)
        end
        function Bind:Configure(Options)
            local NewFlag = Options.Flag or AutoFlag
            if self.Flag and self.Flag ~= NewFlag and Library.SetFlags[self.Flag] == Restore then
                Library.SetFlags[self.Flag], Library.Flags[self.Flag] = nil, nil
                Library.AutoSaveVisualFlags[self.Flag] = nil
                Library.AutoSaveControlSnapshots[self.Flag] = nil
            end
            self.Name, self.Flag = Options.Name or self.Name, NewFlag
            self.ShowInList = Options.ShowInList ~= false
            if not self.Action and type(Options.Notifications) == "boolean" then
                self.Notifications = Options.Notifications
            end
            self.RespectProcessed = Options.RespectProcessed == true
            self.Mode = self.Action and "Press" or (Options.Mode == "Hold" and "Hold" or "Toggle")
            if self.Flag then
                Library.SetFlags[self.Flag] = Restore
                Library.AutoSaveVisualFlags[self.Flag] = true
            end
            self:Set(Options.Default)
            return self
        end
        if Bind.Hit then Bind.Hit:Connect("Activated", function() Bind:SetOpen(not Bind.IsOpen) end) end
        table.insert(Library.KeybindSources, Bind)
        Bind:Configure({})
    end

    Library:Connect(UserInputService.InputBegan, function(Input, Processed)
        if Library.BootSession and not Library.BootSession.Completed then return end
        if Library.Binding or Library.BlockedInput == Input or UserInputService:GetFocusedTextBox() then return end
        local Keyboard = Input.UserInputType == Enum.UserInputType.Keyboard
        if Library.InputGuard.Active and not Keyboard then return end
        for _, Bind in Library.KeybindSources do
            if not rawget(Bind, "RowBind") or not Bind.Key or not Bind.SourceInstance.Parent then continue end
            if Processed and not Library.InputGuard.Active and not Menu.Hotkeys.Overrides[Bind]
                and (Bind.RespectProcessed or not Keyboard) then continue end
            if not KeyMatches(Input, Bind.Key) then continue end
            if Bind.Action then
                Bind.Action:Press()
            elseif Bind.Mode == "Hold" then
                Bind.Held = Bind.Key
                Bind.LinkedToggle:Set(true, "Hold")
            else
                Bind.LinkedToggle:Set(not Bind.LinkedToggle.Value, "Toggle")
            end
        end
    end)
    Library:Connect(UserInputService.InputEnded, function(Input)
        for _, Bind in Library.KeybindSources do
            if rawget(Bind, "Held") and KeyMatches(Input, Bind.Held) then Bind:Release() end
        end
    end)
    Library:Connect(UserInputService.WindowFocusReleased, function()
        for _, Bind in Library.KeybindSources do
            if rawget(Bind, "Held") then Bind:Release() end
        end
    end)

    -- The menu and its read-only bind previews use the same outline, fill and timing.
    Menu.CheckTween = TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
    function Menu.Checkbox(Parent, Pos, Size, Z, Compact, Preview)
        local Radius = Preview and 3 or (Compact and 4 or 5)
        local Box = MakeFrame({ Parent = Parent, Anchor = Vector2.new(Preview and 0.5 or 0, 0.5),
            Pos = Pos, Size = UDim2.fromOffset(Size, Size), Round = Radius, Z = Z })
        Box.Stroke = Menu.EdgeStroke(Box.Instance, Compact and "Outline" or Menu.Black, Size < 30 and 2 or 4)
        local Fill = MakeFrame({ Parent = Box.Instance, Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Raw = Menu.Paper,
            Alpha = 1, Round = Radius - 1, Z = Z + 1 })
        Box.Instance.Active, Fill.Instance.Active = false, false
        return Box, Fill
    end

    -- Older callers publish Controls and Values only after BootstrapUI returns.
    -- Cache typed values for native controls only. Never call application getters
    -- or callbacks to populate a session, or interpret a button as saved state.
    Menu.ValueStates = setmetatable({}, { __mode = "k" })

    function Menu.LinkSessionValues(Session)
        local Controls, Values = rawget(Session, "Controls"), rawget(Session, "Values")
        -- An explicit Id also works when the caller doesn't keep a control handle.
        if type(Values) == "table" and Values ~= Controls and Values ~= Library.Values and not table.isfrozen(Values) then
            for Id, Value in Library.Values do rawset(Values, Id, Value) end
        end
        if type(Controls) ~= "table" or type(Values) ~= "table" then return false end
        if Values == Controls or table.isfrozen(Values) then return true end
        for Id, Control in next, Controls do
            local State = Menu.ValueStates[Control]
            if State then
                State.Pending = nil
                if not table.find(State.Keys, Id) then table.insert(State.Keys, Id) end
                rawset(Values, Id, State.Value)
            end
        end
        return true
    end

    function Menu.AttachSessionValues(Session)
        if Menu.LinkSessionValues(Session) or getmetatable(Session) ~= nil then return end
        -- Observe only the initial assignment of the two fields on our own session.
        -- They can arrive in either order, including in a multiple assignment.
        setmetatable(Session, { __index = function(_, Key)
            if Key == "Values" and next(Library.Values) ~= nil then return Library.Values end
        end, __newindex = function(Self, Key, Value)
            rawset(Self, Key, Value)
            if (Key == "Controls" or Key == "Values") and Menu.LinkSessionValues(Self) then
                setmetatable(Self, nil)
            end
        end })
    end

    function Menu.SyncValue(Control, Value)
        local Id = rawget(Control, "Id")
        local Session = Library.BootSession
        if Id ~= nil then
            Library.Values[Id] = Value
            local Values = Session and rawget(Session, "Values")
            if type(Values) == "table" and Values ~= Session.Controls and not table.isfrozen(Values) then
                rawset(Values, Id, Value)
            end
        end
        if Control.ValueTable and Control.ValueKey ~= nil then
            Control.ValueTable[Control.ValueKey] = Value
        end
        local State = Menu.ValueStates[Control]
        if not State then return end
        State.Value = Value
        if not Session then return end
        if State.Pending then
            -- Set or LoadConfig can run in the very same frame as a late addition.
            State.Pending = nil
            Menu.LinkSessionValues(Session)
        end
        if #State.Keys == 0 then return end
        local Controls, Values = Session.Controls, Session.Values
        if type(Values) ~= "table" or type(Controls) ~= "table" or Values == Controls or table.isfrozen(Values) then return end
        for _, Id in State.Keys do
            if rawget(Controls, Id) == Control then rawset(Values, Id, Value) end
        end
    end

    function Menu.RegisterValue(Control, Params, Value)
        Control.ValueTable, Control.ValueKey = Params.ValueTable, Params.ValueKey or rawget(Control, "Id")
        local State = { Keys = {} }
        Menu.ValueStates[Control] = State
        Menu.SyncValue(Control, Value)
        -- Late factories return before the caller inserts the new control in Controls.
        -- Batch a group of additions into one pass, without polling on every frame.
        local Session = Library.BootSession
        if not Session or not Session.UIBootCompleted then return end
        State.Pending = true
        if not Menu.LinkPending then
            Menu.LinkPending = true
            Library:Defer(function()
                Menu.LinkPending = false
                Menu.LinkSessionValues(Session)
            end)
        end
    end

    function Menu.FinishControl(Control, Params)
        -- Attach application callbacks only after the default has been painted.
        Control.Callback = Params.Callback or function() end
        Menu.RegisterValue(Control, Params, Control:Get())
        return setmetatable(Control, Library)
    end

    function Menu.RunControlCallback(Control, ...)
        if not Control.Callback or Library.IsRestoring or Library.Silent or Library.AutoSave.Restoring then
            return true
        end
        local Success, Result = Library:SafeCall(Control.Callback, ...)
        if Success == false and not Library.Unloaded and not Library.Stopping then
            warn(("[Leontap] Callback %s: %s"):format(tostring(Control.Flag or Control.Name), tostring(Result)))
        end
        return Success, Result
    end

    function Menu.CallControl(Control, ...)
        Menu.SyncValue(Control, ...)
        if Control.ApplyUI then Library:SafeCall(Control.ApplyUI, ...) end
        return Menu.RunControlCallback(Control, ...)
    end

    -- Only the binding's Notifications preference can create a switch notice.
    function Menu.NotifySwitch(Control, Name, Enabled, Caption)
        if not Control.Binding or not Control.Binding.Notifications then return end
        Library:Thread(Library.Notification, Library, {
            Name = Name, Description = Caption or (Enabled and "Enabled" or "Disabled"),
            Icon = Enabled and "check" or "x", Duration = 1.25
        })
    end

    Library.Toggle = function(Self, Params)
        Params = Params or { }
        if Params.Flag then Library.AutoSaveVisualFlags[Params.Flag] = true end

        local Section = Self

        local Toggle = {
            Name = Params.Name or "Toggle",
            Default = Params.Default or false,
            Flag = Params.Flag,
            Value = false,
            Visual = nil,
            Token = 0,
            Items = { }
        }

        local Master = string.lower(Toggle.Name) == "enabled" and rawget(Section, "Rows") ~= nil
        local LabelText = Master and Section.Name or Toggle.Name
        local Compact = rawget(Section, "Compact") == true
        local LabelX, LabelSize = Compact and 39 or 61, Compact and 17 or 24
        local BoxSize = Compact and 22 or 34
        local RowHeight = Compact and 36 or 48
        local Row, RowData = ControlRow(Section, RowHeight, Toggle.Name, {
            Icon = false, Description = Params.Description
        })
        local Items = { Row = Row }
        Items.Box, Items.Fill = Menu.Checkbox(Row.Instance,
            UDim2.new(0, Compact and 10 or 17, 0.5, 0), BoxSize, 5, Compact, false)
        -- Align to the same row center as the checkbox and gear. Courier Prime's
        -- main letter bodies sit slightly above the center of its line box.
        local OpticalY = Compact and 0 or 1
        Items.Label = Menu.Text(Row.Instance, LabelText, LabelSize, Menu.Ink, UDim2.new(0, LabelX, 0.5, OpticalY),
            UDim2.new(1, -LabelX - 10, 1, 0), 6, Menu.FunctionFace, Enum.TextXAlignment.Left)
        Items.Label.Instance.AnchorPoint = Vector2.new(0, 0.5)
        Items.Label.Instance.TextYAlignment = Enum.TextYAlignment.Center
        Items.Label.Instance.TextScaled = true
        local Limit = Library:Create("UITextSizeConstraint", { Parent = Items.Label.Instance, MinTextSize = 12, MaxTextSize = LabelSize })
        local Cells = math.max(1, utf8.len(LabelText) or #LabelText)
        local LineWidth = Cells * (Menu.FunctionAdvance or 0.6)
        if RowData then
            RowData.Name = LabelText
            RowData.SearchLabel = Items.Label.Instance
            RowData.SearchStroke = Items.Box.Stroke.Instance
        end
        Items.Hit = MakeButton({ Parent = Row.Instance, Z = 8 })
        Toggle.Items = Items

        function Toggle.SetVisual(State, Instant)
            if Toggle.Visual == State and not Instant then return end
            Toggle.Visual = State
            if Toggle.SnapTween then Toggle.SnapTween:Cancel() Toggle.SnapTween = nil end
            local Alpha = State and 0 or 1
            Library:StampResting(Items.Fill.Instance, "BackgroundTransparency", Alpha)
            if Instant then
                Items.Fill.Instance.BackgroundTransparency = Alpha
            else
                Toggle.SnapTween = Items.Fill:Tween({ BackgroundTransparency = Alpha }, Menu.CheckTween)
            end
        end

        function Toggle:Set(Bool, BindMode)
            local WasEnabled = Toggle.Value
            local Enabled = Bool and true or false
            Toggle.Value = Enabled
            Toggle.SoundRevision = (Toggle.SoundRevision or 0) + 1
            local SoundRevision = Toggle.SoundRevision
            local Session = Library.BootSession
            -- Hold is silent on both edges. A Toggle shortcut sounds on each
            -- change, while clicks and direct Set calls keep their enable cue.
            local LiveChange = BindMode ~= true and WasEnabled ~= Enabled and not Library.Silent and not Library.IsRestoring
                and (not Session or Session.UIBootCompleted) and not Library.Stopping and not Library.Unloaded
                and not (Library.AutoSave and Library.AutoSave.Restoring)

            if Toggle.Flag then
                Library:SetControlFlag(Toggle.Flag, Toggle.Value)
            end

            Toggle.SetVisual(Toggle.Value, false)
            for _, Badge in ipairs(Toggle.StatusIcons) do Badge:Refresh() end
            if WasEnabled ~= Enabled then Menu.RefreshIndicators(Toggle, Toggle.PatchMode) end
            Library:RefreshKeybinds()
            -- Report the checkbox transition even if the application yields or returns false.
            -- Measuring the notice text can also yield, so keep it off the input thread.
            if LiveChange then Menu.NotifySwitch(Toggle, LabelText, Enabled) end
            -- Reworked keeps edits to the checkbox as preferences only.
            local Mode = Toggle.PatchMode
            local Success, Result = true, nil
            if BindMode == true or (Mode and (not Mode.Value or WasEnabled == Enabled)) then
                Menu.SyncValue(Toggle, Enabled)
            else
                Success, Result = Menu.CallControl(Toggle, Enabled)
            end
            if LiveChange and Success and Result ~= false and Toggle.Value == Enabled
                and Toggle.SoundRevision == SoundRevision then
                if BindMode ~= "Hold" and (Enabled or BindMode == "Toggle") then
                    Library:PlayUISound("Toggle")
                end
            end
        end

        function Toggle:Get()
            return Toggle.Value
        end

        function Toggle:IsActive()
            return Toggle.Value and (not Toggle.PatchMode or Toggle.PatchMode.Value)
        end

        local function Flip() Toggle:Set(not Toggle.Value) end
        Library.VirtualInput.Objects[Items.Hit.Instance].ToggleLabel = Items.Label.Instance
        Items.Hit:Connect("Activated", function(Input)
            local Launcher = Library.Launcher
            if Launcher and Input and Launcher.Claimed[Input] then return end
            Flip()
        end)
        if Params.Tooltip ~= false then
            local Hint = HintText(Params.Tooltip) or HintText(Params.Description)
            if Master then Hint = Hint or HintText(Section.Tooltip) or HintText(Section.Description) end
            if Hint then CardHint:Bind(Items.Box, Hint, Flip, 9) end
        end

        Toggle.StatusIcons = {}
        Toggle.SlotX = -12
        local Accessories = {}
        local Label = Items.Label.Instance
        local Window = RowData and RowData.Window
        local GearX, LastShift
        local function PlaceSlots(Force)
            if not Items.BindHit then return end
            local Gear = Items.BindHit.Instance
            GearX = GearX or Gear.Position.X.Offset
            local Shift = 0
            local Size, Bounds = Label.AbsoluteSize, Label.TextBounds
            -- TextScaled can wrap at a space even when a character count
            -- predicts one line. TextBounds.X accounts for the longest line.
            -- Convert screen pixels to local units using the actual row height.
            if Size.Y > 0 and Bounds.X > 0 then
                local Units = RowHeight / Size.Y
                if Bounds.Y * Units > Limit.Instance.MaxTextSize + 2 then
                    local Spare = math.max(0, Size.X - Bounds.X) * Units
                    Shift = math.max(0, math.round(Spare - 4))
                end
            end
            if not Force and Shift == LastShift then return end
            LastShift = Shift
            local Reserved = #Toggle.StatusIcons * (BadgeSize + BadgeGap)
            local Offset = GearX - Shift
            Gear.Position = UDim2.new(1, Offset, 0.5, 0)
            for Index, Badge in Toggle.StatusIcons do
                Badge.Instance.Position = UDim2.new(1, Offset - Index * (BadgeSize + BadgeGap), 0.5, 0)
            end
            for Object, X in Accessories do
                Object.Position = UDim2.new(1, X - Reserved - Shift, 0.5, 0)
            end
            Items.Hit.Instance.Size = UDim2.new(1, Toggle.SlotX - Reserved - Shift, 1, 0)
        end
        local function UpdateCompactWidth()
            local Reserved = #Toggle.StatusIcons * (BadgeSize + BadgeGap)
            local Available = Section.Width + Toggle.SlotX - LabelX - Reserved
            local Fit = math.floor((Available - 3) / LineWidth)
            Limit.Instance.MaxTextSize = Fit >= 15 and math.min(LabelSize, Fit) or math.min(LabelSize, 20)
            -- Preserve the full text area: shifting the hit target must never
            -- change the wrap point or trigger a second layout.
            Label.Size = UDim2.new(1, Toggle.SlotX - LabelX - Reserved, 1, 0)
            PlaceSlots(true)
        end
        Library:Connect(Label:GetPropertyChangedSignal("TextBounds"), function()
            if Window and Window.ZoomMotion and (not Window.IsOpen or Window.Items.Zoom.Instance.Scale < 0.9) then return end
            PlaceSlots(false)
        end)
        local function RegisterAccessory(Item)
            Accessories[Item.Instance] = Item.Instance.Position.X.Offset
            UpdateCompactWidth()
        end

        local function TakeSlot(Width)
            local X = Toggle.SlotX
            Toggle.SlotX -= Width + 8
            UpdateCompactWidth()
            return X
        end

        function Toggle:StatusIcon(Config)
            local Badge = BuildStatusIcon(Config, self, true)
            table.insert(self.StatusIcons, Badge)
            UpdateCompactWidth()
            return Badge
        end

        local function SlotIcon(X, Icon)
            return Menu.RowIcon(Row.Instance, X, Icon)
        end

        local function SidePlace(Anchor)
            return function(Off)
                local PScale = Library:GetScreenScale()
                local Right = Anchor.AbsolutePosition.X + Anchor.AbsoluteSize.X
                local PX = Right / PScale + 8 + (Off or 0)
                local PY = (Anchor.AbsolutePosition.Y + GuiInset) / PScale - 4

                return UDim2.fromOffset(PX, PY)
            end
        end

        function Toggle:Colorpicker(CParams)
            CParams = CParams or { }

            local Picker = {
                Color = CParams.Default or Library.Theme.Accent,
                Transparency = CParams.Transparency or 0
            }

            local X = TakeSlot(22)
            local Swatch = MakeSwatch(Row.Instance, X, Picker.Color, 6)
            RegisterAccessory(Swatch.Halo)

            local Inner = MakeColorPopup(function()
                return Swatch.Halo.Instance
            end, CParams.Name or Toggle.Name, Picker.Color, Picker.Transparency, function(Color, Alpha)
                Picker.Color = Color
                Picker.Transparency = Alpha
                Swatch:SetColor(Color, Alpha)

                if CParams.Flag then
                    Library.Flags[CParams.Flag] = {
                        __color = Color:ToHex(),
                        __alpha = Alpha
                    }
                end

                Menu.CallControl(Picker, Color, Alpha)
            end)

            Swatch:BindPicker(Inner)

            if CParams.Flag then
                Library.SetFlags[CParams.Flag] = function(Color, Alpha)
                    Inner:Set(Color, Alpha)
                end
            end

            function Picker:Set(Color, Alpha)
                Inner:Set(Color, Alpha)
            end

            Picker.Picker = Inner
            Picker.Callback, Picker.Flag = CParams.Callback, CParams.Flag
            Menu.RegisterValue(Picker, CParams, Picker.Color)
            return Picker
        end

        Menu.InstallBinding(Toggle, Section, Row.Instance, TakeSlot(20), false, Params.Flag, Params.Notifications)
        function Toggle:Keybind(KParams)
            local Bind = self.Binding
            Bind:Configure(KParams or {})
            if KParams and KParams.Compact and not Bind.CompactKey then
                local X = TakeSlot(40)
                local Box, Text, Hit = MakeKeyButton({ Parent = Row.Instance, Anchor = Vector2.new(1, 0.5),
                    Pos = UDim2.new(1, X, 0.5, 0), Key = Bind.Key, Z = 9 })
                RegisterAccessory(Box)
                Bind.CompactKey = Text
                Hit:Connect("Activated", function()
                    CaptureKey({}, Text.Instance, function(Key) Bind:Set(Key, true) end)
                end)
            end
            return Bind
        end

        function Toggle:Extra(EParams)
            EParams = EParams or { }

            if Toggle.ExtraPanel then
                return Toggle.ExtraPanel
            end

            local Extra = {
                BindingPrefix = self.Binding.Flag,
                IsOpen = false,
                Debounce = false,
                NextY = 33,
                Compact = true,
                Width = EParams.Width or 190
            }

            local X = TakeSlot(20)
            local ExtraIcon, ExtraHit = SlotIcon(X, "sliders-horizontal")
            Items.ExtraIcon, Items.ExtraHit = ExtraIcon, ExtraHit
            RegisterAccessory(ExtraHit)

            local Frame = Menu.EditorPanel(Toggle.Name, Extra.Width, 38, 2)
            Extra.Panel = Frame
            local Caption = DescriptionHeight(EParams.Description, Extra.Width - 24)
            if Caption > 0 then
                local Description = DescriptionLabel(Frame.Instance, EParams.Description, 12, Extra.NextY, Caption, 3)
                Description.Instance.TextXAlignment = Enum.TextXAlignment.Center
                Description.Instance.TextColor3 = Menu.Paper
                Description:ChangeItemTheme({ TextColor3 = function() return Menu.Paper end })
                Extra.NextY += Caption - 3
            end
            Frame.Instance.Size = UDim2.fromOffset(Extra.Width, Extra.NextY + 8)

            local ChildDim = MakeFrame({
                Parent = Frame.Instance,
                Size = UDim2.new(1, 0, 1, 0),
                Raw = Color3.new(0, 0, 0),
                Alpha = 1,
                Round = 8,
                Z = 30
            })

            ChildDim.Instance.Visible = false
            Library:StampResting(ChildDim.Instance, "BackgroundTransparency", 1)

            local DimShown = false

            function Extra.SetChildDim(Bool)
                if DimShown == Bool then return end
                DimShown = Bool

                local Info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
                local Target = Bool and 0.5 or 1

                Library:StampResting(ChildDim.Instance, "BackgroundTransparency", Target)

                if Bool then
                    ChildDim.Instance.Visible = true
                end

                Library:Tween({ BackgroundTransparency = Target }, Info, ChildDim.Instance)

                if Bool then return end

                Library:Delay(0.24, function()
                    if not DimShown then ChildDim.Instance.Visible = false end
                end)
            end

            function Extra:AddRow(Height, SearchName)
                local RowFrame = MakeFrame({
                    Parent = Frame.Instance,
                    Pos = UDim2.fromOffset(0, Extra.NextY),
                    Size = UDim2.fromOffset(Extra.Width, Height),
                    Z = 3
                })

                local Data = {
                    Frame = RowFrame,
                    Height = Height,
                    Y = Extra.NextY,
                    Visible = true,
                    Name = SearchName or Toggle.Name
                }

                Extra.NextY += Height
                Frame.Instance.Size = UDim2.fromOffset(Extra.Width, Extra.NextY + 8)

                return RowFrame, Data
            end

            local function HasOpenChild()
                for _, Value in Library.OpenFrames do
                    if Value.Host == Extra then return true end
                end

                return false
            end

            AttachPopup({
                Popup = Extra,
                Frame = Frame,
                Level = 2,
                GetAnchor = function()
                    return ExtraHit.Instance
                end,
                Place = SidePlace(ExtraIcon.Instance),
                From = -6,
                To = 2,
                Retreat = RetreatLeft,
                KeepOpen = function(Value)
                    return Value == Extra or Value.Host == Extra
                end,
                HoldOpen = HasOpenChild,
                OnClose = function()
                    for _, Value in Library.OpenFrames do
                        if Value.Host == Extra then Value:SetOpen(false) end
                    end
                end
            })

            ExtraHit:Connect("MouseButton1Down", function()
                Extra:SetOpen(not Extra.IsOpen)
            end)

            setmetatable(Extra, {
                __index = function(_, Key)
                    local Builder = Library[Key]
                    if type(Builder) ~= "function" then return nil end

                    return function(SelfArg, BuildParams)
                        local Element = Builder(SelfArg, BuildParams)

                        if type(Element) == "table" then
                            if rawget(Element, "Popup") then Element.Popup.Host = Extra end
                            if rawget(Element, "Picker") then Element.Picker.Host = Extra end
                        end

                        return Element
                    end
                end
            })

            Toggle.ExtraPanel = Extra
            return Extra
        end

        Toggle.Value = Toggle.Default

        if Toggle.Flag then
            Library:SetControlFlag(Toggle.Flag, Toggle.Value)

            Library.SetFlags[Toggle.Flag] = function(Value)
                Toggle:Set(Value)
            end
        end

        if Params.StatusIcon ~= nil then Toggle:StatusIcon(Params.StatusIcon) end
        UpdateCompactWidth()
        Toggle.SetVisual(Toggle.Value, true)
        return Menu.FinishControl(Toggle, Params)
    end

    -- SubTab:PatchRow(...) spans the page. Section:PatchRow(...) keeps the
    -- section's column unless FullWidth = true (or Wide = true) is requested.
    -- Optional LinkedToggle uses its own flag. Get() returns each control's
    -- saved choice, IsActive() returns the combined state. Only live changes
    -- to that state reach the linked toggle's callback.
    Library.PatchRow = function(Section, Params)
        Params = Params or {}
        local Id = Params.Id or Params.Flag
        assert(type(Id) == "string" and Id ~= "", "PatchRow requires an Id or Flag")
        local Flag = Params.Flag or Id
        assert(type(Flag) == "string" and Flag ~= "", "PatchRow requires a non-empty Flag")
        local Linked = Params.LinkedToggle
        if Linked ~= nil then
            assert(Menu.ValueStates[Linked] and rawget(Linked, "SetVisual"), "LinkedToggle must be a Toggle")
            assert(not Linked.PatchMode, "Toggle already has a PatchRow")
            assert(Linked.Flag ~= Flag, "PatchRow and LinkedToggle require separate flags")
        end
        local OnPage = rawget(Section, "Columns") ~= nil
        if OnPage or Params.FullWidth == true or Params.Wide == true then
            local Page = OnPage and Section or Section.SubTab
            Section = Page.WideSection or Library.Section(Page, { Name = Page.Name, Header = false }, true)
        end
        local Wide = Section.FullWidth
        local Name = tostring(Params.Name or Id)
        local Description = tostring(Params.Description or "")
        local OnLabel = tostring(Params.OnLabel or "Patched!")
        if OnLabel == "Patched" then OnLabel = "Patched!" end
        local OffLabel = tostring(Params.OffLabel or "Original")
        local Items = {}
        local Patch = {
            Id = Id, Flag = Flag, Name = Name, Description = Description, Items = Items, FullWidth = Wide,
            Default = Params.Default == true, OnLabel = OnLabel, OffLabel = OffLabel
        }
        local function Escape(Text)
            return (Text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
        end
        local function Caption(State)
            local Color = State and "#FF666C" or "#65ED94"
            local Status = State and OnLabel or OffLabel
            return Escape(Name) .. ' <font color="' .. Color .. '">(' .. Escape(Status) .. ')</font>'
        end
        local Titles = { [true] = Caption(true), [false] = Caption(false) }
        -- Reserve the same space for either state so a click never moves adjacent rows.
        local Side, Inset, SwitchH = Wide and 156 or 126, Wide and 12 or 8, 30
        local InnerW = Section.Width - 2 * Inset
        local TextWidth = math.max(1, InnerW - Side - (Wide and 16 or 8))
        local DetailWidth = Wide and TextWidth or InnerW
        local function TitleHeight(Status)
            return MeasureText(Name .. " (" .. Status .. ")", 16, math.max(1, TextWidth - 3), Menu.FunctionFace).Y
        end
        local TitleH = math.max(Wide and 20 or SwitchH, math.ceil(math.max(TitleHeight(OnLabel), TitleHeight(OffLabel))) + 4)
        local DetailH = Description:find("%S") and math.ceil(MeasureText(Description, 15, DetailWidth - 3, Menu.Plain).Y) + 4 or 0
        local Height = 12 + math.max(SwitchH, TitleH + DetailH)
        local Top = math.floor((Height - TitleH - DetailH) / 2)
        local SwitchY = Wide and Height * 0.5 or Top + TitleH * 0.5
        local Row, Data = Section:AddRow(Height, Name)
        Items.Row = Row
        if DetailH > 0 then
            Section.HasDetails = true
            Items.Description = Menu.Text(Row.Instance, Description, 15, Menu.Paper,
                UDim2.fromOffset(Inset, Top + TitleH), UDim2.fromOffset(DetailWidth, DetailH), 6,
                Menu.Plain, Enum.TextXAlignment.Left)
            Items.Description.Instance.TextWrapped = true
            Items.Description.Instance.TextTruncate = Enum.TextTruncate.None
            Items.Description.Instance.TextYAlignment = Enum.TextYAlignment.Top
        end
        Items.Label = Menu.Text(Row.Instance, Name, 16, Menu.Ink,
            UDim2.fromOffset(Inset, Top), UDim2.fromOffset(TextWidth, TitleH), 6,
            Menu.FunctionFace, Enum.TextXAlignment.Left)
        Items.Label.Instance.TextWrapped = true
        Items.Label.Instance.TextTruncate = Enum.TextTruncate.None
        Items.Label.Instance.TextYAlignment = Enum.TextYAlignment.Center
        Data.SearchLabel = Items.Label.Instance
        Items.Hit = MakeButton({ Parent = Row.Instance, Size = UDim2.new(0, Inset + TextWidth, 1, 0), Z = 8 })
        Library.VirtualInput.Objects[Items.Hit.Instance].ToggleLabel = Items.Label.Instance

        -- One sliding selection on the same dark mist used by the HUD.
        Items.Switch = MakeFrame({ Parent = Row.Instance, Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -Inset, 0, SwitchY), Size = UDim2.fromOffset(Side, SwitchH), Z = 5, OutlineFree = true })
        Menu.NoticeSurface(Items.Switch.Instance, 5, 1)
        Items.Selection = MakeFrame({ Parent = Items.Switch.Instance, Raw = Menu.Paper, Alpha = 0.82,
            Size = UDim2.new(0.5, -4, 1, -4), Round = 4, Z = 6, OutlineFree = true })
        local White = Color3.new(1, 1, 1)
        local function SelectButton(Text, State, X)
            local Hit = MakeButton({ Parent = Items.Switch.Instance, Pos = UDim2.fromScale(X, 0),
                Size = UDim2.fromScale(0.5, 1), Z = 9 })
            local Label = Menu.Text(Hit.Instance, Text, 14, White, UDim2.fromOffset(2, 0),
                UDim2.new(1, -4, 1, 0), 10, Menu.Round)
            Label.Instance.TextWrapped = false
            Label.Instance.TextScaled = true
            Library:Create("UITextSizeConstraint", { Parent = Label.Instance, MinTextSize = 10, MaxTextSize = 14 })
            Label:ChangeItemTheme({ TextColor3 = function()
                return Patch.Value == State and White or Menu.NoticeStyle.Detail
            end })
            Hit:Connect("Activated", function(Input)
                if Input and Library.Launcher and Library.Launcher.Claimed[Input] then return end
                Patch:Set(State)
            end)
            Hit.Label = Label
            return Hit
        end
        Items.Override = SelectButton("Override", true, 0)
        Items.Reworked = SelectButton("Reworked", false, 0.5)
        Menu.InstallBinding(Patch, Section, Row.Instance, nil, false, Flag, Params.Notifications)
        Items.Label.Instance.RichText = true
        local Motion
        local function Paint(Enabled, Instant)
            Items.Label.Instance.Text = Titles[Enabled]
            Items.Override.Label.Instance.TextColor3 = Enabled and White or Menu.NoticeStyle.Detail
            Items.Reworked.Label.Instance.TextColor3 = Enabled and Menu.NoticeStyle.Detail or White
            if Motion then Motion:Cancel() Motion = nil end
            local Position = UDim2.new(Enabled and 0 or 0.5, 2, 0, 2)
            if Instant then Items.Selection.Instance.Position = Position
            else Motion = Items.Selection:Tween({ Position = Position }, Menu.CheckTween) end
        end

        -- A callback may synchronize its own row or another row. Guard the calling
        -- thread only, so a yielding callback does not swallow a later user click.
        local syncing = setmetatable({}, { __mode = "k" })
        local Revision = 0
        function Patch:Set(Value, Mode)
            if Library.Unloaded or Library.Stopping then return false end
            local Enabled = Value == true
            local Thread = coroutine.running()
            local Silent = Mode == true or syncing[Thread] or Library.Silent
                or Library.IsRestoring or Library.AutoSave.Restoring
            if self.Value == Enabled then
                Menu.SyncValue(self, Enabled)
                return false
            end
            Revision += 1
            local Change = Revision
            self.Value, self.Enabled = Enabled, Enabled
            Library:SetControlFlag(Flag, Enabled)
            Paint(Enabled, Silent)
            Menu.RefreshIndicators(self, Linked)
            Library:RefreshKeybinds()
            Menu.SyncValue(self, Enabled)
            if Silent then return true end
            syncing[Thread] = true
            Menu.NotifySwitch(self, Name, Enabled, Enabled and OnLabel or OffLabel)
            -- Switching modes changes the effective state only for a checked
            -- preference. Dispatch before a potentially yielding mode observer.
            if Linked and Linked.Value then Menu.RunControlCallback(Linked, Enabled) end
            local Ok, Result
            if Change == Revision then Ok, Result = Menu.RunControlCallback(self, Enabled) end
            syncing[Thread] = nil
            if Ok and Result ~= false and Change == Revision and Mode ~= "Hold" and (Enabled or Mode == "Toggle") then
                Library:PlayUISound("Toggle")
            end
            return true
        end
        function Patch:Get() return self.Value end
        function Patch:IsActive() return self.Value and (not Linked or Linked.Value) end
        function Patch:Keybind(Options)
            return self.Binding:Configure(Options or {})
        end
        Items.Hit:Connect("Activated", function(Input)
            if Input and Library.Launcher and Library.Launcher.Claimed[Input] then return end
            Patch:Set(not Patch.Value)
        end)
        Library.AutoSaveVisualFlags[Flag] = true
        Patch:Set(Patch.Default, true)
        if Linked then
            Linked.PatchMode = Patch
            Menu.RefreshIndicators(Linked)
        end
        Library.SetFlags[Flag] = function(Value) Patch:Set(Value, true) end
        return Menu.FinishControl(Patch, Params)
    end

    local SlideInfo = TweenInfo.new(0.10, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

    local function MakeKnob(Parent)
        local Knob = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Raw = Menu.Paper:Lerp(Color3.new(1, 1, 1), 0.75),
            Round = 20,
            Z = 7
        })

        -- A single soft pulse per grab. Never restart it on each value update.
        local function Halo()
            return MakeFrame({ Parent = Knob.Instance, Anchor = Vector2.new(0.5, 0.5),
                Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12),
                Round = 24, Raw = Color3.new(1, 1, 1), Alpha = 1, Z = 6 })
        end
        local Inner, Outer = Halo(), Halo()
        local Pulse = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        function Knob:Flash()
            local function Expand(Layer, Alpha, Width)
                if Layer.Motion then Layer.Motion:Cancel() end
                Layer.Instance.Size = UDim2.fromOffset(12, 12)
                Layer.Instance.BackgroundTransparency = Alpha
                Layer.Motion = Layer:Tween({ Size = UDim2.fromOffset(Width, Width), BackgroundTransparency = 1 }, Pulse)
            end
            Expand(Inner, 0.60, 23)
            Expand(Outer, 0.79, 33)
        end
        return Knob
    end

    local function BuildSliderRow(Section, Name, Params, IsRange)
        local Compact = rawget(Section, "Rows") ~= nil
        local Row, RowData = ControlRow(Section, Compact and 37 or 44, Name, Params, "sliders-horizontal")
        local Width = Section.Width
        local Inset = IsRange and 23 or 15
        local TrackW = Width - Inset * 2
        local Items = { Row = Row }
        if IsRange then
            Items.RangePlate = MakeFrame({
                Parent = Row.Instance, Pos = UDim2.fromOffset(14, 2),
                Size = UDim2.new(1, -28, 1, -4), Raw = Menu.Black,
                Alpha = 0.26, Round = 7, Z = 4
            })
        end

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = 14,
            Pos = UDim2.fromOffset(Inset, 3),
            Size = UDim2.new(1, -120, 0, 20),
            Color = "Text",
            Truncate = true,
            Z = 5
        })

        Items.Value = MakeInput({
            Parent = Row.Instance,
            Text = "",
            TextSize = 14,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, -15, 0, 3),
            Size = UDim2.fromOffset(100, 20),
            Color = "DimText",
            Align = Enum.TextXAlignment.Right,
            Truncate = true,
            Z = 8
        })

        Items.Track = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, Inset, 0, Compact and 27 or 30),
            Size = UDim2.new(1, -Inset * 2, 0, IsRange and 3 or 4),
            Color = not IsRange and "Element" or nil,
            Raw = IsRange and Menu.Ink or nil,
            Alpha = IsRange and 0.80 or 0,
            Round = 20,
            Z = 5
        })

        Items.Fill = MakeFrame({
            Parent = Items.Track.Instance,
            Size = UDim2.new(0, 0, 1, 0),
            Raw = IsRange and Menu.NavInk or Menu.Paper,
            Round = 20,
            Z = 6
        })

        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Pos = UDim2.fromOffset(9, Compact and 21 or 22),
            Size = UDim2.new(1, -18, 0, Compact and 16 or 22),
            Z = 8
        })

        if RowData and rawget(Section, "Reflow") then
            RowData.PreferredWidth = math.min(Section.Width,
                math.max(220, math.ceil(MeasureText(Name, 14, 2000, UiFont).X) + 120))
        end
        local ValueWidth = Params.ValueWidth or (IsRange and 108 or 78)
        if RowData then RowData.SearchLabel = Items.Label.Instance end
        Items.Value.Instance.Position = UDim2.new(1, -41, 0, 3)
        Items.Value.Instance.Size = UDim2.fromOffset(ValueWidth, 20)
        Items.Label.Instance.Size = UDim2.new(1, -45 - Inset - ValueWidth, 0, 20)
        Items.ResetIcon = MakeImage({ Parent = Row.Instance, Icon = "rotate-ccw",
            Pos = UDim2.new(1, -29, 0, 5), Size = UDim2.fromOffset(14, 14), Color = "DimText", Z = 7 })
        Items.ResetHit = MakeButton({ Parent = Row.Instance, Pos = UDim2.new(1, -34, 0, 0),
            Size = UDim2.fromOffset(24, 22), Z = 9 })
        local function ResetWithAnimation()
            if not Items.Reset then return end
            AnimateResetIcon(Items.ResetIcon)
            Items.Reset()
        end
        CardHint:Bind(Items.ResetIcon, "Reset to the default value.", ResetWithAnimation, 10)
        Items.ResetHit:Connect("Activated", ResetWithAnimation)
        Items.TrackWidth = TrackW
        return Items
    end

    Library.Slider = function(Self, Params)
        Params = Params or { }
        if Params.Flag then Library.AutoSaveVisualFlags[Params.Flag] = true end

        local Section = Self

        local Slider = {
            Name = Params.Name or "Slider",
            Min = Params.Min or 0,
            Max = Params.Max or 100,
            Default = Params.Default or 0,
            Decimals = Params.Decimals or 0.1,
            Suffix = Params.Suffix or "",
            Flag = Params.Flag,
            ApplyUI = Params.ApplyUI,
            Value = 0,
            Sliding = false
        }

        local Items = BuildSliderRow(Section, Slider.Name, Params)
        local TrackW = Items.TrackWidth

        Slider.Items = Items
        Items.Knob = MakeKnob(Items.Track.Instance)

        function Slider:Set(Value, Instant)
            local Valid = NormalizeSliderNumber(Value, Slider.Min, Slider.Max, Slider.Decimals)
            if Valid == nil then return false end
            Slider.Value = Valid

            if Slider.Flag then
                Library:SetControlFlag(Slider.Flag, Slider.Value)
            end

            local Span = Slider.Max - Slider.Min
            local Fraction = Span == 0 and 0 or (Slider.Value - Slider.Min) / Span
            local Info = Instant and TweenInfo.new(0) or SlideInfo

            Library:Tween({ Size = UDim2.new(Fraction, 0, 1, 0) }, Info, Items.Fill.Instance)
            Library:Tween({ Position = UDim2.new(Fraction, 0, 0.5, 0) }, Info, Items.Knob.Instance)

            local Text = FormatSliderNumber(Slider.Value) .. Slider.Suffix
            if Items.SetValueText then Items.SetValueText(Text) else Items.Value.Instance.Text = Text end
            Menu.CallControl(Slider, Slider.Value)
        end

        function Slider:Get()
            return Slider.Value
        end

        Items.SetValueText = BindSliderValueEditor(Items.Value,
            function() return FormatSliderNumber(Slider.Value) end,
            function(Text)
                local Value = ParseSliderNumber(Text, Slider.Suffix)
                if Value ~= nil and NormalizeSliderNumber(Value, Slider.Min, Slider.Max, Slider.Decimals) ~= Slider.Value then
                    Slider:Set(Value)
                end
            end,
            function() return FormatSliderNumber(Slider.Value) .. Slider.Suffix end)

        local function Calculate(Input)
            local Fraction = AxisFraction(Input, Items.Track.Instance, "X")
            return Slider.Min + (Slider.Max - Slider.Min) * Fraction
        end

        local function Apply(Input)
            Slider:Set(Calculate(Input))
        end

        AttachDrag(Items.Hit, {
            OnGrab = function(Input)
                Slider.Sliding = true
                Items.Knob:Flash()
                Apply(Input)
            end,
            OnMove = Apply,
            OnRelease = function()
                Slider.Sliding = false
                if Params.OnRelease then Library:SafeCall(Params.OnRelease, Slider.Value) end
            end
        })

        function Slider:Reset()
            Items.Knob:Flash()
            self:Set(self.Default)
        end
        Items.Reset = function() Slider:Reset() end
        Slider:Set(Slider.Default, true)

        if Slider.Flag then
            Library.SetFlags[Slider.Flag] = function(Value)
                Slider:Set(Value)
            end
        end

        return Menu.FinishControl(Slider, Params)
    end

    Library.RangeSlider = function(Self, Params)
        Params = Params or { }
        if Params.Flag then Library.AutoSaveVisualFlags[Params.Flag] = true end

        local Section = Self

        local Slider = {
            Name = Params.Name or "Range",
            Min = Params.Min or 0,
            Max = Params.Max or 100,
            Default = Params.Default,
            Decimals = Params.Decimals or 0.1,
            Suffix = Params.Suffix or "",
            Flag = Params.Flag,
            Value = { 0, 0 },
            Grabbing = nil
        }

        Slider.MinGap = Params.MinGap or Slider.Decimals
        Slider.Default = Slider.Default or { Slider.Min, Slider.Max }

        local Items = BuildSliderRow(Section, Slider.Name, Params, true)
        Slider.Items = Items
        -- The selected interval is a single stroke. End markers only appear
        -- during hover or drag and follow the ends of the fill automatically.
        local function MakeEnd(Side)
            return MakeFrame({
                Parent = Items.Fill.Instance, Anchor = Vector2.new(0.5, 0.5),
                Pos = UDim2.fromScale(Side, 0.5), Size = UDim2.fromOffset(3, 9),
                Raw = Menu.Ink, Alpha = 1, Round = 2, Z = 7
            })
        end
        Items.MinKnob, Items.MaxKnob = MakeEnd(0), MakeEnd(1)
        local Hovering = false
        local function RefreshEnds()
            local function Show(End, Side)
                local Alpha = Slider.Grabbing == Side and 0 or (Hovering and 0.25 or 1)
                Library:StampResting(End.Instance, "BackgroundTransparency", Alpha)
                End:Tween({ BackgroundTransparency = Alpha }, SlideInfo)
            end
            Show(Items.MinKnob, "Min")
            Show(Items.MaxKnob, "Max")
        end
        Items.Hit:OnHover(function()
            Hovering = true
            RefreshEnds()
        end, function()
            Hovering = false
            RefreshEnds()
        end)
        local function Display()
            return FormatSliderNumber(Slider.Value[1]) .. Slider.Suffix .. " – "
                .. FormatSliderNumber(Slider.Value[2]) .. Slider.Suffix
        end

        local function Normalize(Value)
            local Span = Slider.Max - Slider.Min
            return Span == 0 and 0 or (Value - Slider.Min) / Span
        end

        function Slider:Set(MinValue, MaxValue, Instant)
            if type(MinValue) == "table" then
                MinValue, MaxValue = MinValue[1], MinValue[2]
            end

            MinValue = NormalizeSliderNumber(MinValue or Slider.Min, Slider.Min, Slider.Max, Slider.Decimals)
            MaxValue = NormalizeSliderNumber(MaxValue or Slider.Max, Slider.Min, Slider.Max, Slider.Decimals)
            if MinValue == nil or MaxValue == nil then return false end

            if MinValue > MaxValue then
                MinValue, MaxValue = MaxValue, MinValue
            end

            Slider.Value = { MinValue, MaxValue }

            if Slider.Flag then
                Library:SetControlFlag(Slider.Flag, Slider.Value)
            end

            local MinF = Normalize(MinValue)
            local MaxF = Normalize(MaxValue)
            local Info = Instant and TweenInfo.new(0) or SlideInfo

            Library:Tween({
                Position = UDim2.new(MinF, 0, 0, 0),
                Size = UDim2.new(MaxF - MinF, 0, 1, 0)
            }, Info, Items.Fill.Instance)

            Items.SetValueText(Display())
            Menu.CallControl(Slider, Slider.Value)
        end

        function Slider:Get()
            return Slider.Value
        end

        Items.SetValueText = BindSliderValueEditor(Items.Value,
            function() return FormatSliderNumber(Slider.Value[1]) .. "; " .. FormatSliderNumber(Slider.Value[2]) end,
            function(Text)
                local Left, Right = Text:match("^%s*(.-)%s*;%s*(.-)%s*$")
                if not Left then return end
                local Low, High = ParseSliderNumber(Left, Slider.Suffix), ParseSliderNumber(Right, Slider.Suffix)
                if Low ~= nil and High ~= nil then
                    Low = NormalizeSliderNumber(Low, Slider.Min, Slider.Max, Slider.Decimals)
                    High = NormalizeSliderNumber(High, Slider.Min, Slider.Max, Slider.Decimals)
                    if Low > High then Low, High = High, Low end
                    if Low ~= Slider.Value[1] or High ~= Slider.Value[2] then Slider:Set(Low, High) end
                end
            end,
            Display)

        local function Apply(Input)
            local Point = AxisFraction(Input, Items.Track.Instance, "X")
            local Value = Slider.Min + (Slider.Max - Slider.Min) * Point

            if Slider.Grabbing == "Min" then
                Slider:Set(math.min(Value, Slider.Value[2] - Slider.MinGap), Slider.Value[2])
            else
                Slider:Set(Slider.Value[1], math.max(Value, Slider.Value[1] + Slider.MinGap))
            end
        end

        AttachDrag(Items.Hit, {
            OnGrab = function(Input)
                local Point = AxisFraction(Input, Items.Track.Instance, "X")
                local MinF = Normalize(Slider.Value[1])
                local MaxF = Normalize(Slider.Value[2])

                Slider.Grabbing = Point <= (MinF + MaxF) * 0.5 and "Min" or "Max"
                RefreshEnds()
                Apply(Input)
            end,
            OnMove = Apply,
            OnRelease = function()
                Slider.Grabbing = nil
                RefreshEnds()
            end
        })

        local DefaultMin, DefaultMax = Slider.Default[1], Slider.Default[2]
        function Slider:Reset() self:Set(DefaultMin, DefaultMax) end
        Items.Reset = function() Slider:Reset() end
        Slider:Set(DefaultMin, DefaultMax, true)

        if Slider.Flag then
            Library.SetFlags[Slider.Flag] = function(Value)
                Slider:Set(Value)
            end
        end

        return Menu.FinishControl(Slider, Params)
    end

    local function MakeFieldRow(Section, Name, Params, Flat)
        local RowHeight = Flat and 36 or 32
        -- Center between both dividers; reserve equal space above and below.
        local CenterY = RowHeight / 2
        local Row, RowData = ControlRow(Section, RowHeight, Name, Params, Flat and "list" or "pencil")
        local Items = { Row = Row, Data = RowData }
        -- Reserve only the label's measured width plus a small gap, instead of
        -- pushing every field halfway across the card (even for short names).
        local ContentWidth = Section.Width - (RowData and RowData.LeadingInset or 0)
        local LabelGap = Flat and 10 or 12
        local MinField = math.min(120, math.floor((ContentWidth - 30) / 2))
        local TextSize = Flat and Menu.FieldTextSize or 14
        local Measured = math.ceil(MeasureText(Name, TextSize, Section.Width, Flat and Menu.FunctionFace or UiFont).X)
        local LabelWidth = math.min(Flat and Measured + 3 or Measured,
            math.max(0, ContentWidth - 30 - LabelGap - MinField))
        local FieldLeft = 15 + LabelWidth + LabelGap

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = TextSize,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(15, CenterY),
            Size = UDim2.fromOffset(LabelWidth, Flat and 32 or 20),
            Color = "DimText",
            Truncate = true,
            Z = 5
        })

        if Flat then
            Items.Label.Instance.FontFace = Menu.FunctionFace
            Items.Label.Instance.TextYAlignment = Enum.TextYAlignment.Center
            Items.Label.Instance.TextColor3 = Menu.Ink
            Items.Label.Instance.TextStrokeColor3 = Menu.Black
            SetRest(Items.Label.Instance, "TextStrokeTransparency", 0.38)
            Items.Label:ChangeItemTheme({ TextColor3 = function() return Menu.Ink end })
        end
        Items.Box = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(FieldLeft, CenterY),
            Size = UDim2.fromOffset(Section.Width - FieldLeft - 15, 24),
            Color = not Flat and "Element" or nil,
            Round = not Flat and 4 or nil, OutlineFree = Flat,
            Stroke = not Flat and "Border" or nil, StrokeTransparency = 0.55,
            Clip = true,
            Z = 5
        })

        if RowData then RowData.SearchLabel = Items.Label.Instance end
        -- Native layout keeps both margins and the center line during move, zoom
        -- and scroll, without per-field AbsolutePosition / AbsoluteSize listeners.
        Items.Label.Instance.Position = UDim2.new(0, 15, 0.5, 0)
        Items.Box.Instance.AnchorPoint = Vector2.new(Flat and 0 or 1, 0.5)
        Items.Box.Instance.Position = Flat and UDim2.new(0, FieldLeft, 0.5, 0) or UDim2.new(1, -15, 0.5, 0)
        Items.Box.Instance.Size = UDim2.new(1, -FieldLeft - 15, 0, Flat and 32 or 24)
        if Flat then
            -- TextBounds is in screen pixels. Use the ratio to the rendered
            -- label so the gap stays constant through zoom and UI scaling.
            local Label = Items.Label.Instance
            local function AlignField()
                local Span = Label.AbsoluteSize.X
                local Fill = Span > 0 and math.clamp(Label.TextBounds.X / Span, 0, 1) or 1
                local Left = 15 + math.ceil(LabelWidth * Fill) + LabelGap
                Items.Box.Instance.Position = UDim2.new(0, Left, 0.5, 0)
                Items.Box.Instance.Size = UDim2.new(1, -Left - 15, 0, 32)
                if Items.AlignSummary then Items.AlignSummary() end
            end
            Library:Connect(Label:GetPropertyChangedSignal("TextBounds"), AlignField)
            Library:Connect(Label:GetPropertyChangedSignal("AbsoluteSize"), AlignField)
            AlignField()
        end
        function Items:SetFieldWidth(Width)
            if self.FieldWidth == Width then return end
            self.FieldWidth = Width
            if RowData and Flat then
                RowData.PreferredWidth = FieldLeft + Width + 15
            end
            if not self.Constraint then
                self.Constraint = Library:Create("UISizeConstraint", { Parent = self.Box.Instance })
            end
            self.Constraint.Instance.MaxSize = Vector2.new(math.max(2, Width), 32)
        end
        return Items
    end

    local function MakeSweep(Parent, Z)
        local Sweep = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0, 0, 1, 0),
            Color = "Accent",
            Round = 6,
            Z = Z
        })

        Sweep.Instance.BackgroundTransparency = 1
        Library:StampResting(Sweep.Instance, "BackgroundTransparency", 1)

        return Sweep
    end

    local function PlaySweep(Sweep)
        local In = TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        local Out = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

        Sweep.Size = UDim2.new(0, 0, 1, 0)
        Sweep.BackgroundTransparency = 1

        Library:Tween({
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 0.15
        }, In, Sweep)

        Library:Delay(0.17, function()
            Library:Tween({
                Size = UDim2.new(0, 0, 1, 0),
                BackgroundTransparency = 1
            }, Out, Sweep)
        end)
    end

    local function HoverSwap(Frame)
        Frame:OnHover(function()
            Frame:Tween({ BackgroundColor3 = Library.Theme.Hover })
        end, function()
            Frame:Tween({ BackgroundColor3 = Library.Theme.Element })
        end)
    end

    -- A single selection is a bounded stepper. Multi-select retains its searchable popup.
    function Menu.Choice(Host, Params, Choice)
        local Heading = Params.ShowLabel ~= false and Params.Name ~= nil and Params.Name ~= ""
        local Compact = rawget(Host, "Compact") == true
        local Top = Heading and not Compact and 24 or 0
        local Height = Compact and 30 or 38
        local Row, RowData = ControlRow(Host, Top + Height, Choice.Name, { Icon = false, Description = Params.Description })
        local Items = { Row = Row }
        Choice.Items = Items
        local Width = math.clamp(tonumber(Params.Width) or Host.Width - 24, 112, math.max(112, Host.Width - 24))
        if Compact then
            Width = math.max(80, Host.Width - (Heading and 82 or 16))
            if Heading then
                Items.Label = Menu.Text(Row.Instance, Choice.Name, 16, Menu.Ink, UDim2.fromOffset(10, 0),
                    UDim2.new(1, -Width - 22, 1, 0), 5, Menu.Round, Enum.TextXAlignment.Left)
            end
            Items.Box = MakeFrame({ Parent = Row.Instance, Anchor = Vector2.new(1, 0),
                Pos = UDim2.new(1, -8, 0, 0), Size = UDim2.fromOffset(Width, Height), Raw = Menu.Bar, Round = 6, Z = 5 })
        else
            if Heading then
                Items.Label = Menu.Text(Row.Instance, Choice.Name, 19, Menu.Ink, UDim2.fromOffset(15, 0),
                    UDim2.new(1, -30, 0, Top), 5, Menu.Code, Enum.TextXAlignment.Left)
            end
            Items.Box = MakeFrame({ Parent = Row.Instance, Anchor = Vector2.new(0.5, 0),
                Pos = UDim2.new(0.5, 0, 0, Top), Size = UDim2.fromOffset(Width, Height), Z = 5 })
        end
        local Inset = Compact and 26 or 36
        local Clip = MakeFrame({ Parent = Items.Box.Instance, Pos = UDim2.fromOffset(Inset, 0),
            Size = UDim2.new(1, -2 * Inset, 1, 0), Clip = true, Z = 6 })
        local function Step(Direction) Choice:Step(Direction) end
        Items.Left = Menu.Arrow(Items.Box.Instance, -1, 8, Step, Compact)
        Items.Right = Menu.Arrow(Items.Box.Instance, 1, 8, Step, Compact)
        local FontSize = Compact and 16 or 26
        Items.Selected = Menu.Text(Clip.Instance, "", FontSize, Compact and Menu.Ink or Color3.new(1, 1, 1),
            UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), 7)
        Items.Selected.Instance.TextScaled = true
        if RowData then RowData.SearchLabel = (Items.Label or Items.Selected).Instance end
        Library:Create("UITextSizeConstraint", { Parent = Items.Selected.Instance, MinTextSize = 13, MaxTextSize = FontSize })

        local Index = 0
        local function Draw(Direction)
            local Label = Items.Selected
            local Text = Choice.Value or "None"
            local Changed = Label.Instance.Text ~= Text
            Label.Instance.Text = Text
            Items.Left:Enable(Index > 1)
            Items.Right:Enable(Index < #Choice.Options)
            if Changed and Direction then
                if Choice.Motion then Choice.Motion:Cancel() end
                Label.Instance.Position = UDim2.fromOffset(Direction * 22, 0)
                Label.Instance.TextTransparency = 0.65
                Choice.Motion = Label:Tween({ Position = UDim2.fromOffset(0, 0), TextTransparency = 0 },
                    TweenInfo.new(0.17, Enum.EasingStyle.Quart, Enum.EasingDirection.Out))
            end
        end
        local function Select(Position, Direction)
            Index = Position
            Choice.Value = Choice.Options[Position]
            Draw(Direction)
            if Choice.Flag then Library:SetControlFlag(Choice.Flag, Choice.Value) end
            Menu.CallControl(Choice, Choice.Value)
            return true
        end
        function Choice:Set(Value)
            local Position = table.find(self.Options, tostring(Value))
            if not Position then return false end
            return Select(Position, Index > 0 and Position ~= Index and math.sign(Position - Index) or nil)
        end
        function Choice:Get() return self.Value end
        function Choice:Step(Direction)
            if type(Direction) ~= "number" or Direction == 0 then return false end
            local Delta = math.sign(Direction)
            local Next = Index + Delta
            if not self.Options[Next] then return false end
            return Select(Next, Delta)
        end
        function Choice:Refresh(List)
            local Options = {}
            for _, Value in ipairs(List or {}) do table.insert(Options, tostring(Value)) end
            self.Options = Options
            Index = table.find(Options, self.Value) or 0
            if Index == 0 then
                self.Value = nil
                if self.Flag then Library:SetControlFlag(self.Flag, nil) end
                Menu.SyncValue(self, nil)
            end
            Draw()
        end
        Choice:Refresh(Choice.Options)
        if Choice.Default ~= nil then Choice:Set(Choice.Default) end
        if Choice.Flag then Library.SetFlags[Choice.Flag] = function(Value) Choice:Set(Value) end end
        return Menu.FinishControl(Choice, Params)
    end

    Library.Dropdown = function(Self, Params)
        Params = Params or { }
        if Params.Flag then Library.AutoSaveVisualFlags[Params.Flag] = true end

        local Section = Self

        local Dropdown = {
            Name = Params.Name or "Dropdown",
            Options = Params.Items or Params.Options or { },
            Default = Params.Default,
            Multi = Params.Multi or false,
            Flag = Params.Flag,
            Value = nil,
            Items = { }
        }

        if not Dropdown.Multi then return Menu.Choice(Section, Params, Dropdown) end
        Dropdown.Value = {}

        local Items = MakeFieldRow(Section, Dropdown.Name, Params, true)
        -- Keep the trigger compact and leave the game visible behind it.
        local function RefreshWidth()
            Items:SetFieldWidth(tonumber(Params.Width) or 124)
        end
        RefreshWidth()
        -- Use the same line metrics as the caption, including at fractional UI scales.
        Items.Selected = Menu.Text(Items.Box.Instance, "None", Menu.FieldTextSize, Color3.new(1, 1, 1),
            UDim2.fromOffset(1, 0), UDim2.new(1, -26, 1, 0), 6, Menu.FunctionFace, Enum.TextXAlignment.Left)
        Items.More = Menu.Text(Items.Box.Instance, "", Menu.FieldTextSize, Menu.NavInk,
            UDim2.new(1, -52, 0, 0), UDim2.new(0, 27, 1, 0), 6, Menu.FunctionFace, Enum.TextXAlignment.Left)
        Items.Arrow = MakeFrame({ Parent = Items.Box.Instance, Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(14, 14), Z = 6 })
        local Triangle, Parts = Menu.Triangle(Items.Arrow.Instance, 1, 6, 14, Menu.Black)
        Triangle.Instance.Rotation = 90
        -- The centroid of the downward triangle is above its box center.
        -- Offset it inside the rotating parent so the open arrow mirrors it.
        Triangle.Instance.Position = UDim2.new(0.5, 0, 0.5, 2)
        local Selected, More = Items.Selected.Instance, Items.More.Instance
        Selected.TextYAlignment, More.TextYAlignment = Enum.TextYAlignment.Center, Enum.TextYAlignment.Center
        local function AlignSummary()
            local Span = Selected.AbsoluteSize.X
            local Fill = Span > 0 and math.clamp(Selected.TextBounds.X / Span, 0, 1) or 0
            local End = Selected.Position.X.Offset + Fill * Selected.Size.X.Offset
            More.Position = UDim2.new(Fill, End + 7, 0, 0)
            if More.Text ~= "" then
                local W = More.AbsoluteSize.X
                End += 7 + More.Size.X.Offset * (W > 0 and math.clamp(More.TextBounds.X / W, 0, 1) or 1)
            end
            Items.Arrow.Instance.Position = UDim2.new(Fill, End + 14, 0.5, 0)
            if Items.Data and Items.Data.CenterInline then
                Items.Data:CenterInline(15, Items.Box.Instance, Fill, End + 21)
            end
        end
        Items.AlignSummary = AlignSummary
        for _, Label in { Selected, More } do
            Library:Connect(Label:GetPropertyChangedSignal("TextBounds"), AlignSummary)
            Library:Connect(Label:GetPropertyChangedSignal("AbsoluteSize"), AlignSummary)
        end
        AlignSummary()

        Items.Hit = MakeButton({
            Parent = Items.Box.Instance,
            Z = 8
        })

        Dropdown.Items = Items

        local Popup = MakeOptionPopup(function()
            return Items.Box.Instance
        end)

        local Hovering = false
        local Motion = TweenInfo.new(0.14, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
        local function TintArrow(Inside)
            Hovering = Inside
            local Color = (Inside or Popup.IsOpen) and Menu.Ink or Menu.Black
            for _, Half in Parts do Half:Tween({ BackgroundColor3 = Color }, Motion) end
        end
        Popup.OnState = function(Open)
            Items.Arrow:Tween({ Rotation = Open and 180 or 0 }, Motion)
            TintArrow(Hovering)
        end

        Dropdown.Popup = Popup

        local function Report()
            if Dropdown.Flag then
                Library:SetControlFlag(Dropdown.Flag, Dropdown.Value)
            end

            local Count = #Dropdown.Value
            Selected.Text = Count > 0 and tostring(Dropdown.Value[1]) or "None"
            Selected.Size = UDim2.new(1, Count > 1 and -58 or -26, 1, 0)
            More.Text = Count > 1 and ("+" .. (Count - 1)) or ""
            AlignSummary()

            Menu.CallControl(Dropdown, Dropdown.Value)
        end

        Popup.OnPick = function(Data)
            local Index = table.find(Dropdown.Value, Data.Name)
            if Index then
                table.remove(Dropdown.Value, Index)
                Data:Set(false)
            else
                table.insert(Dropdown.Value, Data.Name)
                Data:Set(true)
            end

            Report()
        end

        function Dropdown:Refresh(List)
            Popup:Clear()
            Dropdown.Options = List
            RefreshWidth()

            for _, Option in List do
                Popup:AddRow(tostring(Option))
            end
        end

        function Dropdown:Set(Value)
            if type(Value) ~= "table" then return end
            Dropdown.Value = table.clone(Value)
            for _, Data in Popup.Order do
                Data:Set(table.find(Value, Data.Name) ~= nil, true)
            end

            Report()
        end

        function Dropdown:Get()
            return Dropdown.Value
        end

        Items.Hit:Connect("Activated", function()
            Popup:SetOpen(not Popup.IsOpen)
        end)

        Items.Hit:OnHover(function() TintArrow(true) end, function() TintArrow(false) end)

        for _, Option in Dropdown.Options do
            Popup:AddRow(tostring(Option))
        end

        if Dropdown.Default ~= nil then
            Dropdown:Set(Dropdown.Default)
        end

        if Dropdown.Flag then
            Library.SetFlags[Dropdown.Flag] = function(Value)
                Dropdown:Set(Value)
            end
        end

        return Menu.FinishControl(Dropdown, Params)
    end

    -- Compact actions. ButtonRow groups buttons horizontally and wraps when needed.
    Library.ButtonRow = function(Self, Params)
        Params = Params or { }
        local Row, Data = Self:AddRow(32, Params.Name or "Actions")
        local Group = {
            ButtonGroup = true, Section = Self, Row = Row, Data = Data,
            Buttons = { }, Gap = math.clamp(tonumber(Params.Gap) or 8, 4, 24),
            Width = Self.Width
        }

        if Data then Data.SearchButtons = Group.Buttons end
        Group.CaptionHeight = DescriptionHeight(Params.Description, Self.Width - 24)
        Group.Caption = DescriptionLabel(Row.Instance, Params.Description, 12, 32, Group.CaptionHeight, 6)
        if Group.CaptionHeight > 0 then
            if rawget(Self, "Rows") then Self.HasDetails = true end
        end

        function Group:Reflow()
            local Available = math.max(1, self.Width - 30)
            local X, Y = 0, 5
            local UsedWidth = 0
            local LineHeight = 22
            local Names = { }
            local Page = rawget(self.Section, "SubTab")
            local Mounted = Page and Page.Window.Items.SearchResults.Mounted
            local First = 1
            -- Center every wrapped line separately, including a final short line.
            local function PlaceLine(Last)
                local Left = Page and math.round((self.Width - X + self.Gap) / 2) or 15
                for Index = First, Last do
                    local Button = self.Buttons[Index]
                    local Frame = Button.Items.Frame.Instance
                    local Target = Mounted and Mounted[Frame] or Frame
                    local Size = Target.Size
                    local Pad = math.floor((LineHeight - Size.Y.Offset - Button.CaptionHeight) / 2)
                    Target.Position = UDim2.fromOffset(Left, Y + Pad)
                    Left += Size.X.Offset + self.Gap
                end
                First = Last + 1
            end
            for Index, Button in self.Buttons do
                local TextW = math.ceil(MeasureText(Button.Name, Button.TextOnly and 22 or 13, 2000,
                    Button.TextOnly and Menu.Round or UiFont).X)
                local Desired = TextW + (Button.TextOnly and 6 or 36) + Button.StatusWidth + 27
                if Button.TextOnly and Button.Standalone then
                    Desired = Button.FitCaption and (TextW + Button.StatusWidth + 39) or Available
                end
                local Width = math.clamp(Button.RequestedWidth or Desired, math.min(54, Available), Available)
                if Button.CaptionHeight > 0 then Width = Available end
                if X > 0 and X + Width > Available then
                    PlaceLine(Index - 1)
                    Y += LineHeight + self.Gap
                    X, LineHeight = 0, 22
                end
                local Height = Button.TextOnly and 30 or 22
                LineHeight = math.max(LineHeight, Height + Button.CaptionHeight)
                local Frame = Button.Items.Frame.Instance
                local Target = Mounted and Mounted[Frame] or Frame
                Target.Size = UDim2.fromOffset(Width, Height)
                UsedWidth = math.max(UsedWidth, X + Width)
                X += Width + self.Gap
                table.insert(Names, Button.Name)
            end
            PlaceLine(#self.Buttons)
            local Height = Y + LineHeight + 5 + self.CaptionHeight
            if self.Caption then self.Caption.Instance.Position = UDim2.fromOffset(12, Height - self.CaptionHeight) end
            self.Row.Instance.Size = UDim2.fromOffset(self.Width, Height)
            if self.Data then
                local Delta = Height - self.Data.Height
                self.Data.Height = Height
                self.Data.PreferredWidth = UsedWidth + 30
                self.Data.Name = table.concat(Names, " ")
                if rawget(self.Section, "Reflow") then
                    if Delta ~= 0 then self.Section:Reflow() end
                elseif Delta ~= 0 and self.Section.NextY then
                    -- Extra panels also support the same native buttons.
                    local Parent = self.Row.Instance.Parent
                    for _, Child in Parent:GetChildren() do
                        if Child:IsA("GuiObject") and Child ~= self.Row.Instance
                            and Child.Position.Y.Offset > self.Data.Y then
                            Child.Position += UDim2.fromOffset(0, Delta)
                        end
                    end
                    self.Section.NextY += Delta
                    Parent.Size = UDim2.fromOffset(self.Section.Width, self.Section.NextY + 8)
                end
            end
        end
        if Group.Caption then Group:Reflow() end
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), function() Group:Reflow() end)
        return setmetatable(Group, Library)
    end

    Library.Button = function(Self, Params)
        Params = Params or { }
        local Group = rawget(Self, "ButtonGroup") and Self
            or Library.ButtonRow(Self, { Name = Params.Name or "Button" })
        local Button = {
            Name = tostring(Params.Name or "Button"),
            RequestedWidth = tonumber(Params.Width),
            Callback = Params.Callback or function() end,
            StatusWidth = 0, StatusIcons = { }, Items = { }
        }
        Button.TextOnly = Params.TextOnly == true or Params.IconButton ~= true and (rawget(Group.Section, "Rows") ~= nil
            or rawget(Group.Section, "NextY") ~= nil)
        Button.Standalone = not rawget(Self, "ButtonGroup")
        Button.FitCaption = Button.TextOnly and Button.Standalone and rawget(Group.Section, "SubTab") ~= nil
            and not Button.RequestedWidth and not HintText(Params.Description)
        Button.CaptionHeight = DescriptionHeight(Params.Description, Group.Width - 42)
        if Button.CaptionHeight > 0 and rawget(Group.Section, "Rows") then Group.Section.HasDetails = true end
        local Items = { Row = Group.Row }
        Items.Frame = MakeFrame({
            Parent = Group.Row.Instance, Size = UDim2.fromOffset(64, 22), Z = 5
        })
        Items.Description = DescriptionLabel(Items.Frame.Instance, Params.Description, 0,
            Button.TextOnly and 32 or 24, Button.CaptionHeight, 6)
        if Button.TextOnly then
            Items.Label = Menu.Text(Items.Frame.Instance, Button.Name, 22, Menu.Ink,
                UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), 7, Menu.Round)
        else
            Items.Box = MakeFrame({
                Parent = Items.Frame.Instance,
                Anchor = Vector2.new(0, 0.5), Pos = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.fromOffset(18, 18), Color = "Element", Round = 3,
                Stroke = "Border", StrokeTransparency = 0.5, Z = 6
            })
            do
                local Icon = Params.Icon or (string.lower(Button.Name) == "unload" and "log-out" or "mouse-pointer-click")
                Items.Icon = MakeImage({
                    Parent = Items.Box.Instance, Icon = Icon, Color = "AccentText",
                    Raw = typeof(Params.IconColor) == "Color3" and Params.IconColor or nil,
                    Pos = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(14, 14), Fit = true, Z = 7
                })
            end
            Items.Label = MakeText({
                Parent = Items.Frame.Instance, Text = Button.Name, TextSize = 13,
                Pos = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -28, 1, 0),
                Color = "Text", Align = Enum.TextXAlignment.Left, Truncate = true, Z = 7
            })
            Items.Pulse = MakeFrame({
                Parent = Items.Box.Instance, Size = UDim2.fromScale(1, 1),
                Color = "Accent", Alpha = 1, Round = 3, Z = 7
            })
            SetRest(Items.Pulse.Instance, "BackgroundTransparency", 1)
        end
        Items.Hit = MakeButton({ Parent = Items.Frame.Instance, Z = 8 })
        Items.Label.Instance.Active = false
        Button.Items = Items
        Menu.InstallBinding(Button, Group.Section, Items.Frame.Instance, -3, true, Params.Flag)
        function Button:Keybind(Options)
            return self.Binding:Configure(Options or {})
        end
        Items.Hit.Instance.Size = UDim2.new(1, -27, 1, 0)
        local function FitActionLabel()
            local Inset = Button.TextOnly and Button.Standalone and not Button.FitCaption and 27 or 0
            if Button.TextOnly then Items.Label.Instance.Position = UDim2.fromOffset(Inset, 0) end
            Items.Label.Instance.Size = UDim2.new(1, -(Button.TextOnly and Inset or 28) - 27 - Button.StatusWidth, 1, 0)
        end
        FitActionLabel()
        function Button:StatusIcon(Config)
            local Badge = BuildStatusIcon(Config, self, false)
            self.StatusWidth += BadgeSize + BadgeGap
            FitActionLabel()
            table.insert(self.StatusIcons, Badge)
            Group:Reflow()
            return Badge
        end
        if not Button.TextOnly then
            Items.Hit:OnHover(function()
                Items.Box.Stroke:Tween({ Color = Library.Theme.Accent })
            end, function()
                Items.Box.Stroke:Tween({ Color = Library.Theme.Border })
            end)
        end
        function Button:Press()
            -- Restoring another control can call Press indirectly. Actions are never replayed.
            if Library.Silent or Library.IsRestoring or (Library.AutoSave and Library.AutoSave.Restoring) then
                return false, "button.restoring"
            end
            self.PulseToken = (self.PulseToken or 0) + 1
            local Token = self.PulseToken
            if self.Binding.Key then
                self.Binding.Active = true
                Library:RefreshKeybinds()
                Library:Delay(0.32, function()
                    if self.PulseToken == Token then
                        self.Binding.Active = false
                        Library:RefreshKeybinds()
                    end
                end)
            end
            if self.PulseTween then self.PulseTween:Cancel() end
            local Target = self.TextOnly and Items.Label or Items.Pulse
            local On = self.TextOnly and { TextColor3 = Color3.fromRGB(47, 255, 66) }
                or { BackgroundTransparency = 0 }
            local Off = self.TextOnly and { TextColor3 = Menu.Ink } or { BackgroundTransparency = 1 }
            self.PulseTween = Target:Tween(On, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
            Library:Delay(self.TextOnly and 0.18 or 0.1, function()
                if self.PulseToken ~= Token or not Target.Instance.Parent then return end
                self.PulseTween = Target:Tween(Off, TweenInfo.new(0.22, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
            end)
            return Library:SafeCall(Button.Callback)
        end
        function Button:SetText(Text)
            self.Name = tostring(Text)
            Items.Label.Instance.Text = self.Name
            Group:Reflow()
        end
        Items.Hit:Connect("Activated", function() Button:Press() end)
        table.insert(Group.Buttons, Button)
        if Params.StatusIcon ~= nil then Button:StatusIcon(Params.StatusIcon) end
        Group:Reflow()
        return setmetatable(Button, Library)
    end


    Library.Textbox = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Textbox = {
            Name = Params.Name or "Textbox",
            Default = Params.Default or "",
            Placeholder = Params.Placeholder or "...",
            Finished = Params.Finished or false,
            Flag = Params.Flag,
            Value = "",
            Items = { }
        }

        local Items, InputRow
        if Params.ShowLabel == false then
            local Row, Data = ControlRow(Section, 38, Textbox.Name, { Icon = false, Description = Params.Description })
            InputRow = Data
            local Box = MakeFrame({ Parent = Row.Instance, Pos = UDim2.fromOffset(15, 3),
                Size = UDim2.new(1, -30, 1, -6), Z = 5 })
            Items = { Row = Row, Box = Box }
            MakeFrame({ Parent = Box.Instance, Raw = Menu.Black, Pos = UDim2.new(0, 0, 1, -3),
                Size = UDim2.new(1, 0, 0, 3), Z = 6 })
            for _, Side in { 0, 1 } do
                MakeFrame({ Parent = Box.Instance, Raw = Menu.Black, Pos = UDim2.new(Side, -3 * Side, 1, -17),
                    Size = UDim2.fromOffset(3, 17), Z = 6 })
            end
        else
            Items = MakeFieldRow(Section, Textbox.Name, Params)
        end

        Items.Input = MakeInput({
            Parent = Items.Box.Instance,
            Placeholder = Textbox.Placeholder,
            Pos = UDim2.fromOffset(11, 0),
            Size = UDim2.new(1, -22, 1, 0),
            TextSize = Params.ShowLabel == false and 27 or 15,
            Align = Params.ShowLabel == false and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left,
            Z = 6
        })

        Textbox.Items = Items
        if InputRow then
            local Field = Items.Input.Instance
            InputRow.SearchLabel = Field
            Items.Input:ChangeItemTheme({ TextColor3 = function() return Menu.Ink end })
            Field.TextColor3, Field.TextStrokeColor3 = Menu.Ink, Menu.Black
            SetRest(Field, "TextStrokeTransparency", 0.50)
        end

        local Input = Items.Input.Instance
        local Committed
        local function Store(Text)
            Textbox.Value = Text
            if Textbox.Flag then Library:SetControlFlag(Textbox.Flag, Text) end
        end

        function Textbox:Set(Value)
            local Text = tostring(Value)
            -- Record the baseline before either immediate or deferred Text signals.
            Committed = Text
            Store(Text)
            if Input.Text ~= Text then Input.Text = Text end
            Menu.CallControl(Textbox, Text)
        end

        function Textbox:Get()
            return Input.Text
        end

        Library:Connect(Input:GetPropertyChangedSignal("Text"), function()
            local Text = Input.Text
            if Text == Textbox.Value then return end
            Store(Text)
            if Textbox.Finished then
                Menu.SyncValue(Textbox, Text)
            else
                Menu.CallControl(Textbox, Text)
            end
        end)
        if Textbox.Finished then
            Items.Input:Connect("FocusLost", function()
                local Text = Input.Text
                if Text ~= Textbox.Value then
                    Store(Text)
                    Menu.SyncValue(Textbox, Text)
                end
                if Text == Committed then return end
                Committed = Text
                Menu.CallControl(Textbox, Text)
            end)
        end

        if Textbox.Flag then
            Library.SetFlags[Textbox.Flag] = function(Value)
                Textbox:Set(Value)
            end
            Library.TextboxSetters[Textbox.Flag] = Library.SetFlags[Textbox.Flag]
        end
        Textbox:Set(Textbox.Default)
        return Menu.FinishControl(Textbox, Params)
    end

    Library.Keybind = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Keybind = {
            Name = Params.Name or "Keybind",
            LinkedToggle = Params.Toggle,
            Active = Params.Active == true,
            ShowInList = Params.ShowInList ~= false,
            MenuBinding = Params.MenuBinding == true or Params.Flag == "uiTest.menuShortcut",
            RespectProcessed = Params.RespectProcessed == true,
            Flag = Params.Flag,
            Picking = false,
            IsOpen = false,
            Debounce = false,
            Items = { }
        }

        -- The menu shortcut shows its key only inside the editor and the HUD.
        -- Ordinary standalone keybinds retain their inline key preview.
        local LeadingIcon
        if not Keybind.MenuBinding then LeadingIcon = "keyboard" end
        local Row, RowData = ControlRow(Section, 36, Keybind.Name, Params, LeadingIcon)
        local Items = { Row = Row }
        local Width = Section.Width - (RowData and RowData.LeadingInset or 0)
        local CapW, Gap, GearW = Keybind.MenuBinding and 0 or 62, 10, Keybind.MenuBinding and 18 or 26
        local Face = Keybind.MenuBinding and Menu.Round or Menu.FunctionFace
        local Size = Keybind.MenuBinding and 22 or 19
        local NameW = math.ceil(MeasureText(Keybind.Name, Size, 2000, Face).X) + 4
        local GroupW = math.min(Width - 12, NameW + Gap + CapW + GearW + 10)
        Items.Group = MakeFrame({ Parent = Row.Instance, Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(GroupW, 34), Z = 5 })
        local Group = Items.Group.Instance
        Items.Label = Menu.Text(Group, Keybind.Name, Size, Menu.Ink, UDim2.fromOffset(5, 0),
            UDim2.new(1, -CapW - Gap - GearW - 10, 1, 0), 6, Face, Enum.TextXAlignment.Right)
        Items.Label.Instance.Active = false
        if not Keybind.MenuBinding then
            Items.Keycap = MakeFrame({ Parent = Group, Anchor = Vector2.new(1, 0.5),
                Pos = UDim2.new(1, -GearW - 5, 0.5, 0), Size = UDim2.fromOffset(CapW, 25),
                Raw = Menu.Bar, Round = 7, Z = 5 })
            Items.Keycap.Stroke = Menu.EdgeStroke(Items.Keycap.Instance, "Outline", 1.5)
            Items.KeyName = Menu.Text(Items.Keycap.Instance, "None", 17, Menu.Ink,
                UDim2.fromOffset(4, 0), UDim2.new(1, -8, 1, 0), 6, Menu.Round)
            Items.KeyName.Instance.TextScaled = true
            Library:Create("UITextSizeConstraint", {
                Parent = Items.KeyName.Instance, MinTextSize = 10, MaxTextSize = 17
            })
            Items.Hit = MakeButton({ Parent = Group, Z = 8 })
        end
        Items.Icon, Items.BindHit = Menu.RowIcon(Group, -5, "settings")
        Items.BindIcon = Items.Icon
        -- No button over the menu title. The only target in that row is the gear.
        Items.Hit = Items.Hit or Items.BindHit

        Keybind.Items = Items
        if RowData then RowData.SearchLabel = Items.Label.Instance end
        Keybind.SourceInstance = Row.Instance

        local Panel = Menu.EditorPanel(Keybind.Name, 166, 74, 40)
        Keybind.Panel = Panel
        local KeyBox = MakeFrame({ Parent = Panel.Instance, Raw = Menu.Bar, Round = 6,
            Pos = UDim2.fromOffset(8, 37), Size = UDim2.new(1, -16, 0, 29), Z = 41 })
        local PanelKey = Menu.Text(KeyBox.Instance, "None", 17, Menu.Ink,
            UDim2.fromOffset(4, 0), UDim2.new(1, -8, 1, 0), 42, Menu.Plain)
        local KeyHit = MakeButton({ Parent = KeyBox.Instance, Z = 43 })
        local Motion = TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
        if Items.Keycap then
            local Hovering = false
            local function RefreshCap()
                Items.Keycap:Tween({ BackgroundColor3 = (Hovering or Keybind.IsOpen) and Menu.Selected or Menu.Bar }, Motion)
            end
            Items.Hit:OnHover(function() Hovering = true RefreshCap() end, function() Hovering = false RefreshCap() end)
            Keybind.OnState = RefreshCap
        end
        KeyHit:OnHover(function()
            KeyBox:Tween({ BackgroundColor3 = Menu.Selected }, Motion)
        end, function()
            KeyBox:Tween({ BackgroundColor3 = Menu.Bar }, Motion)
        end)

        Items.KeyHit, Items.PanelKey = KeyHit, PanelKey
        function Keybind:Set(Key, Picked)
            if self.Picking then Library:CancelKeyCapture() end
            if self.MenuBinding then return Library:SetMenuKeybind(Key, Picked) end
            return Menu.Hotkeys:Assign(self, Key, Picked and "picked")
        end
        function Keybind:ApplyKey(Key)
            Keybind.Key = Key
            Menu.SyncValue(Keybind, Key)
            local Text = KeyName(Key)
            PanelKey.Instance.Text = Text
            if Items.KeyName then Items.KeyName.Instance.Text = Menu.ShortKeys[Text] or Text end
            Keybind.Picking = false

            if Keybind.Flag then
                Library:SetControlFlag(Keybind.Flag, Key and tostring(Key) or "None")
            end
            Library:RefreshKeybinds()
        end

        -- For standalone callbacks whose enabled state is managed externally.
        function Keybind:SetActive(Bool)
            Keybind.Active = Bool == true
            Library:RefreshKeybinds()
        end

        function Keybind:Get()
            return Keybind.Key
        end

        AttachPopup({
            Popup = Keybind,
            Frame = Panel,
            Level = 40,
            GetAnchor = function()
                return Group
            end,
            Place = function(Off)
                local Anchor = Items.Icon.Instance
                local PScale = Library:GetScreenScale()
                local Right = Anchor.AbsolutePosition.X + Anchor.AbsoluteSize.X
                local PX = Right / PScale + 8 + (Off or 0)
                local PY = (Anchor.AbsolutePosition.Y + GuiInset) / PScale - 4

                return UDim2.fromOffset(PX, PY)
            end,
            From = -6,
            To = 2,
            Retreat = RetreatLeft,
            OnClose = function()
                if Keybind.Picking then Library:CancelKeyCapture() end
            end
        })

        local function ToggleEditor()
            Keybind:SetOpen(not Keybind.IsOpen)
        end
        if not Keybind.MenuBinding then Items.Hit:Connect("Activated", ToggleEditor) end
        Items.BindHit:Connect("Activated", ToggleEditor)
        KeyHit:Connect("Activated", function()
            CaptureKey(Keybind, PanelKey.Instance, function(Key)
                Keybind:Set(Key, true)
            end, Keybind.MenuBinding)
        end)

        -- Only the window listener toggles the menu. A menu editor has no separate shortcut.
        if not Keybind.MenuBinding then
            Library:Connect(UserInputService.InputBegan, function(Input, Processed)
                if Library.BootSession and not Library.BootSession.Completed then return end
                local MenuKeyboard = Library.InputGuard.Active and Input.UserInputType == Enum.UserInputType.Keyboard
                if Library.InputGuard.Active and not MenuKeyboard then return end
                if Library.Binding or Library.BlockedInput == Input or Keybind.Picking or not Keybind.Key then return end
                if Processed and not MenuKeyboard and not Menu.Hotkeys.Overrides[Keybind]
                    and (Keybind.RespectProcessed or Input.UserInputType ~= Enum.UserInputType.Keyboard) then return end
                if UserInputService:GetFocusedTextBox() or not KeyMatches(Input, Keybind.Key) then return end
                Menu.CallControl(Keybind, Keybind.Key)
            end)
        end

        table.insert(Library.KeybindSources, Keybind)
        if Keybind.MenuBinding then
            Keybind:ApplyKey(Library.MenuKeybind)
        elseif not Keybind:Set(Params.Default) then
            Keybind:ApplyKey(nil)
        end

        if Keybind.Flag then
            Library.AutoSaveVisualFlags[Keybind.Flag] = true
            Library.SetFlags[Keybind.Flag] = function(Value)
                Keybind:Set(ParseKey(Value))
            end
        end

        return Menu.FinishControl(Keybind, Params)
    end

    Library.Colorpicker = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Colorpicker = {
            Name = Params.Name or "Color",
            Default = Params.Default or Library.Theme.Accent,
            Transparency = Params.Transparency or 0,
            Flag = Params.Flag,
            ApplyUI = Params.ApplyUI,
            Color = Params.Default or Library.Theme.Accent,
            Items = { }
        }

        local Row, RowData = ControlRow(Section, 32, Colorpicker.Name, Params, "palette")
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Colorpicker.Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.new(1, -122, 0, 20),
            Color = "Text",
            Truncate = true,
            Z = 5
        })

        Items.Swatch = MakeSwatch(Row.Instance, 0, Colorpicker.Default, 5)
        Items.Hex = MakeText({
            Parent = Row.Instance, Anchor = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(66, 20), Align = Enum.TextXAlignment.Left, Color = "DimText",
            Text = "", TextSize = 12, Z = 5
        })
        -- Limit the caption first, then place the chip 8 units after its rendered text.
        local Caption = Items.Label.Instance
        local Chip = Items.Swatch.Halo.Instance
        Chip.AnchorPoint = Vector2.new(0, 0.5)
        local function LayoutColor()
            local Width = Caption.AbsoluteSize.X
            local End = Width > 0 and math.clamp(Caption.TextBounds.X / Width, 0, 1) or 0
            local Offset = 14 + 8 - 122 * End
            Chip.Position = UDim2.new(End, Offset, 0.5, 0)
            local Hex = Items.Hex.Instance
            Hex.Position = UDim2.new(End, Offset + 26, 0.5, 0)
            if RowData and RowData.CenterInline then
                local Span = Hex.AbsoluteSize.X
                local Fill = Span > 0 and math.clamp(Hex.TextBounds.X / Span, 0, 1) or 1
                RowData:CenterInline(14, Caption, End, 8 + 26 + Hex.Size.X.Offset * Fill)
            end
        end
        Library:Connect(Items.Hex.Instance:GetPropertyChangedSignal("TextBounds"), LayoutColor)
        Library:Connect(Caption:GetPropertyChangedSignal("TextBounds"), LayoutColor)
        Library:Connect(Caption:GetPropertyChangedSignal("AbsoluteSize"), LayoutColor)
        LayoutColor()
        Colorpicker.Items = Items
        if RowData then RowData.SearchLabel = Items.Label.Instance end

        local Picker = MakeColorPopup(function()
            return Items.Swatch.Halo.Instance
        end, Colorpicker.Name, Colorpicker.Default, Colorpicker.Transparency, function(Color, Alpha)
            Colorpicker.Color = Color
            Colorpicker.Transparency = Alpha
            Items.Hex.Instance.Text = "#" .. string.upper(Color:ToHex())
            LayoutColor()
            Items.Swatch:SetColor(Color, Alpha)

            if Colorpicker.Flag then
                Library.Flags[Colorpicker.Flag] = {
                    __color = Color:ToHex(),
                    __alpha = Alpha
                }
            end

            Menu.CallControl(Colorpicker, Color, Alpha)
        end)

        Colorpicker.Picker = Picker

        function Colorpicker:Set(Color, Alpha)
            Picker:Set(Color, Alpha)
        end

        function Colorpicker:Get()
            return Colorpicker.Color, Colorpicker.Transparency
        end

        Items.Swatch:BindPicker(Picker)

        if Colorpicker.Flag then
            Library.SetFlags[Colorpicker.Flag] = function(Color, Alpha)
                Picker:Set(Color, Alpha)
            end
        end

        return Menu.FinishControl(Colorpicker, Params)
    end

    Library.Label = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Label = {
            Name = Params.Name or "Label",
            Items = { }
        }

        local Row, RowData = ControlRow(Section, 24, Label.Name, Params)

        Label.Items.Text = MakeText({
            Parent = Row.Instance,
            Text = Label.Name,
            TextSize = 15,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.new(1, -28, 0, 20),
            Color = "DimText",
            Truncate = true,
            Z = 5
        })

        if RowData then RowData.SearchLabel = Label.Items.Text.Instance end
        function Label:Set(Text)
            Label.Items.Text.Instance.Text = tostring(Text)
            if RowData then RowData.Name = tostring(Text) end
        end

        return setmetatable(Label, Library)
    end

    Library.Paragraph = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Paragraph = {
            Title = Params.Title or Params.Name or "Paragraph",
            Content = Params.Content or "",
            Items = { }
        }

        local Width = Section.Width - 28 - (Params.Icon and 24 or 0)
        local TitleBounds = MeasureText(Paragraph.Title, 15, Width, UiFont)
        local BodyBounds = MeasureText(Paragraph.Content, 14, Width, UiFont)
        local Total = TitleBounds.Y + BodyBounds.Y + 16

        local Row, RowData = ControlRow(Section, Total, Paragraph.Title .. " " .. Paragraph.Content, Params)

        local function Block(Text, TextSize, Y, Height, Color)
            local Item = MakeText({
                Parent = Row.Instance,
                Text = Text,
                TextSize = TextSize,
                Pos = UDim2.fromOffset(14, Y),
                Size = UDim2.fromOffset(Width, Height),
                Color = Color,
                Wrap = true,
                Z = 5
            })

            Item.Instance.TextYAlignment = Enum.TextYAlignment.Top
            return Item
        end

        Paragraph.Items.Title = Block(Paragraph.Title, 15, 6, TitleBounds.Y, "Text")
        if RowData then RowData.SearchLabel = Paragraph.Items.Title.Instance end
        Paragraph.Items.Body = Block(Paragraph.Content, 14, TitleBounds.Y + 8, BodyBounds.Y, "DimText")

        function Paragraph:SetTitle(Text)
            Paragraph.Items.Title.Instance.Text = tostring(Text)
        end

        function Paragraph:SetContent(Text)
            Paragraph.Items.Body.Instance.Text = tostring(Text)
        end

        return setmetatable(Paragraph, Library)
    end

    Library.ThemeConfig = function(Self, Params)
        Params = Params or { }

        local SubTab = Self
        local Window = SubTab.Window
        local Page = SubTab.Items.Page
        local ContentH = Window.ContentH
        local ColW = math.floor((Window.ContentW - Library.WindowLayout.ColumnGap) / 2)
        local Col2X = ColW + Library.WindowLayout.ColumnGap

        SubTab.CustomHeight = math.max(ContentH, 410)
        SubTab.Tab:ReflowContent()
        for _, Column in SubTab.Columns do Column.Scroll.Instance.Visible = false end

        local Config = {
            Rows = { },
            Selected = nil,
            IntroToken = 0,
            Items = { }
        }

        local Items = Config.Items

        local function ConfigPath(Name)
            return Library.ConfigFolder .. "/" .. Name .. ".json"
        end

        Items.CreateBox = MakeFrame({
            Parent = Page.Instance,
            Pos = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(ColW, 40),
            Z = 3
        })

        Items.NameBox = MakeFrame({
            Parent = Items.CreateBox.Instance,
            Size = UDim2.fromOffset(ColW - 94, 40),
            Color = "Element",
            Round = 6,
            Clip = true,
            Z = 4
        })

        MakeImage({
            Parent = Items.NameBox.Instance,
            Icon = "pencil",
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            Color = "DimText",
            Z = 5
        })

        Items.NameInput = MakeInput({
            Parent = Items.NameBox.Instance,
            Placeholder = "config name",
            Pos = UDim2.fromOffset(34, 0),
            Size = UDim2.new(1, -44, 1, 0),
            TextSize = 15,
            Z = 5
        })

        Items.Create = MakeFrame({
            Parent = Items.CreateBox.Instance,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, 0, 0, 0),
            Size = UDim2.fromOffset(84, 40),
            Color = "Element",
            Round = 6,
            Clip = true,
            Z = 4
        })

        HoverSwap(Items.Create)
        Items.CreateSweep = MakeSweep(Items.Create.Instance, 5)

        MakeText({
            Parent = Items.Create.Instance,
            Text = "Create",
            TextSize = 15,
            Size = UDim2.new(1, 0, 1, 0),
            Color = "Text",
            Align = Enum.TextXAlignment.Center,
            Z = 6
        })

        Items.CreateHit = MakeButton({
            Parent = Items.Create.Instance,
            Z = 7
        })

        Items.ListHolder = MakeFrame({
            Parent = Page.Instance,
            Pos = UDim2.fromOffset(0, 52),
            Size = UDim2.fromOffset(ColW, ContentH - 52),
            Z = 3
        })

        Items.List = Library:Create("ScrollingFrame", {
            Parent = Items.ListHolder.Instance,
            BackgroundTransparency = 1,
            ScrollBarThickness = 0,
            ScrollBarImageTransparency = 1,
            ClipsDescendants = true,
            Selectable = false,
            Active = true,
            Size = UDim2.new(1, 0, 1, 0),
            CanvasSize = UDim2.fromOffset(0, 0),
            ZIndex = 3,
            BorderSizePixel = 0
        })

        Library:Create("UIListLayout", {
            Parent = Items.List.Instance,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8)
        })

        Items.InfoPanel = MakeFrame({
            Parent = Page.Instance,
            Pos = UDim2.fromOffset(Col2X, 0),
            Size = UDim2.fromOffset(ColW, 204),
            Color = "Section",
            Round = 6,
            Z = 3
        })

        MakeText({
            Parent = Items.InfoPanel.Instance,
            Text = "Config info",
            TextSize = 15,
            Pos = UDim2.fromOffset(14, 12),
            Size = UDim2.fromOffset(ColW - 28, 20),
            Color = "Text",
            Z = 4
        })

        local InfoRows = { }

        local function InfoRow(Index, Icon, Label)
            local Y = 44 + (Index - 1) * 32

            MakeImage({
                Parent = Items.InfoPanel.Instance,
                Icon = Icon,
                Pos = UDim2.fromOffset(14, Y + 3),
                Size = UDim2.fromOffset(14, 14),
                Color = "DimIcon",
                Z = 4
            })

            MakeText({
                Parent = Items.InfoPanel.Instance,
                Text = Label,
                TextSize = 15,
                Pos = UDim2.fromOffset(36, Y),
                Size = UDim2.fromOffset(ColW - 170, 20),
                Color = "DimText",
                Z = 4
            })

            local Value = MakeText({
                Parent = Items.InfoPanel.Instance,
                Text = "-",
                TextSize = 15,
                Anchor = Vector2.new(1, 0),
                Pos = UDim2.new(1, -14, 0, Y),
                Size = UDim2.fromOffset(150, 20),
                Color = "Text",
                Align = Enum.TextXAlignment.Right,
                Truncate = true,
                Z = 4
            })

            if Index < 5 then
                MakeFrame({
                    Parent = Items.InfoPanel.Instance,
                    Pos = UDim2.fromOffset(14, Y + 27),
                    Size = UDim2.fromOffset(ColW - 28, 1),
                    Color = "Element",
                    Z = 4
                })
            end

            return Value
        end

        InfoRows.Version = InfoRow(1, "layers", "Config version")
        InfoRows.Compatible = InfoRow(2, "link", "Compatibility")
        InfoRows.Created = InfoRow(3, "clock", "Created")
        InfoRows.Creator = InfoRow(4, "user", "Creator")
        InfoRows.Elements = InfoRow(5, "box", "Saved flags")

        local function ShowInfo(Name)
            if not Name then
                for _, Value in InfoRows do
                    Value.Instance.Text = "-"
                end

                return
            end

            local Data = { }

            pcall(function()
                Data = HttpService:JSONDecode(readfile(ConfigPath(Name)))
            end)

            local Count = 0

            for Key in Data do
                if string.sub(Key, 1, 2) ~= "__" then
                    Count += 1
                end
            end

            local Same = Data.__version == Library.Version

            InfoRows.Version.Instance.Text = Data.__version or "Unknown"
            InfoRows.Compatible.Instance.Text = Same and "Compatible" or "Outdated"
            InfoRows.Created.Instance.Text = Data.__created or "Unknown"
            InfoRows.Creator.Instance.Text = Data.__creator or "Unknown"
            InfoRows.Elements.Instance.Text = tostring(Count) .. " flags"
        end

        Items.ThemePanel = MakeFrame({
            Parent = Page.Instance,
            Pos = UDim2.fromOffset(Col2X, 216),
            Size = UDim2.fromOffset(ColW, 194),
            Color = "Section",
            Round = 6,
            Z = 3
        })

        MakeText({
            Parent = Items.ThemePanel.Instance,
            Text = "Theme",
            TextSize = 15,
            Pos = UDim2.fromOffset(14, 8),
            Size = UDim2.fromOffset(ColW - 28, 20),
            Color = "Text",
            Z = 4
        })

        local RefreshThemeUI
        local PresetDots = { }

        local function SelectPreset(Target)
            for _, Dot in PresetDots do
                Library:Tween({ Thickness = Dot == Target and 2 or 0 }, nil, Dot.Ring.Instance)
            end
        end

        MakeText({
            Parent = Items.ThemePanel.Instance,
            Text = "Presets",
            TextSize = 15,
            Pos = UDim2.fromOffset(14, 34),
            Size = UDim2.fromOffset(100, 20),
            Color = "DimText",
            Z = 4
        })

        for Index, Preset in Library.ThemePresets do
            local Dot = MakeFrame({
                Parent = Items.ThemePanel.Instance,
                Anchor = Vector2.new(1, 0),
                Pos = UDim2.new(1, -14 - (#Library.ThemePresets - Index) * 28, 0, 35),
                Size = UDim2.fromOffset(18, 18),
                Raw = Preset.Swatch or Preset.Accent,
                Round = 20,
                Z = 4
            })

            Dot.Ring = Library:Create("UIStroke", {
                Parent = Dot.Instance,
                Color = Color3.new(1, 1, 1),
                Thickness = 0
            })

            local Hit = MakeButton({
                Parent = Dot.Instance,
                Z = 5
            })

            Hit:Connect("MouseButton1Down", function()
                Library:SetTheme(Preset)
                SelectPreset(Dot)

                if RefreshThemeUI then
                    RefreshThemeUI()
                end
            end)

            table.insert(PresetDots, Dot)
        end

        local function SyncPreset()
            for Index, Preset in Library.ThemePresets do
                local Matches = Preset.Accent == Library.Theme.Accent
                for _, Key in Library.ThemeKeys do
                    if Preset[Key] ~= Library.Theme[Key] then Matches = false break end
                end
                PresetDots[Index].Ring.Instance.Thickness = Matches and 2 or 0
            end
        end
        SyncPreset()

        local ThemeCells = {
            { "Background", "Background" },
            { "Section", "Sections" },
            { "Element", "Elements" },
            { "Light", "Boxes" },
            { "Text", "Text" },
            { "DimText", "Dim text" }
        }

        local ThemeCellList = { }
        local CellW = math.floor((ColW - 42) / 2)

        for Index, Entry in ThemeCells do
            local Key = Entry[1]
            local CellX = 14 + ((Index - 1) % 2) * (CellW + 14)
            local CellY = 66 + math.floor((Index - 1) / 2) * 30

            MakeText({
                Parent = Items.ThemePanel.Instance,
                Text = Entry[2],
                TextSize = 15,
                Pos = UDim2.fromOffset(CellX, CellY),
                Size = UDim2.fromOffset(CellW - 28, 20),
                Color = "DimText",
                Truncate = true,
                Z = 4
            })

            local Swatch = MakeSwatch(Items.ThemePanel.Instance, 0, Library.Theme[Key], 4)

            Swatch.Halo.Instance.AnchorPoint = Vector2.new(0, 0)
            Swatch.Halo.Instance.Position = UDim2.fromOffset(CellX + CellW - 22, CellY - 1)

            local CellPicker = MakeColorPopup(function()
                return Swatch.Halo.Instance
            end, Entry[2], Library.Theme[Key], 0, function(Color)
                Swatch:SetColor(Color)
                Library:SetThemeColor(Key, Color)
            end)

            Swatch:BindPicker(CellPicker)

            table.insert(ThemeCellList, {
                Key = Key,
                Swatch = Swatch,
                Picker = CellPicker
            })
        end

        MakeText({
            Parent = Items.ThemePanel.Instance,
            Text = "Accent",
            TextSize = 15,
            Pos = UDim2.fromOffset(14, 160),
            Size = UDim2.fromOffset(ColW - 60, 20),
            Color = "DimText",
            Truncate = true,
            Z = 4
        })

        Items.Swatch = MakeSwatch(Items.ThemePanel.Instance, -14, Library.Theme.Accent, 4)
        Items.Swatch.Halo.Instance.AnchorPoint = Vector2.new(1, 0.5)
        Items.Swatch.Halo.Instance.Position = UDim2.new(1, -14, 0, 170)

        local Picker = MakeColorPopup(function()
            return Items.Swatch.Halo.Instance
        end, "Accent", Library.Theme.Accent, 0, function(Color)
            Items.Swatch:SetColor(Color)
            Library:SetAccent(Color)
        end)

        Items.Swatch:BindPicker(Picker)

        RefreshThemeUI = function()
            SyncPreset()
            Items.Swatch:SetColor(Library.Theme.Accent)
            Picker:Set(Library.Theme.Accent, 0, true)

            for _, Cell in ThemeCellList do
                Cell.Swatch:SetColor(Library.Theme[Cell.Key])
                Cell.Picker:Set(Library.Theme[Cell.Key], 0, true)
            end
        end

        local RefreshList

        local function AddRow(Index, Name)
            local Slot = MakeFrame({
                Parent = Items.List.Instance,
                Size = UDim2.fromOffset(ColW, 44),
                Clip = true,
                Z = 4
            })

            Slot.Instance.LayoutOrder = Index

            local Row = MakeFrame({
                Parent = Slot.Instance,
                Size = UDim2.fromOffset(ColW, 44),
                Color = "Section",
                Round = 8,
                Z = 4
            })

            local Bar = MakeFrame({
                Parent = Row.Instance,
                Anchor = Vector2.new(0, 0.5),
                Pos = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.fromOffset(3, 0),
                Color = "Accent",
                Round = 4,
                Z = 6
            })

            local BarShadow = MakeAccentShadow(
                Bar.Instance,
                UDim2.fromOffset(0, 0),
                UDim.new(0, 1),
                0
            )

            if BarShadow then
                SetRest(BarShadow, "Transparency", 1)
            end

            local Label = MakeText({
                Parent = Row.Instance,
                Text = Name,
                TextSize = 15,
                Anchor = Vector2.new(0, 0.5),
                Pos = UDim2.new(0, 15, 0.5, 0),
                Size = UDim2.fromOffset(ColW - 130, 20),
                Color = "DimText",
                Truncate = true,
                Z = 5
            })

            local Data = {
                Name = Name,
                Slot = Slot,
                Row = Row
            }

            local function IconButton(Offset, Icon, Callback)
                local Image = MakeImage({
                    Parent = Row.Instance,
                    Icon = Icon,
                    Anchor = Vector2.new(1, 0.5),
                    Pos = UDim2.new(1, Offset, 0.5, 0),
                    Size = UDim2.fromOffset(15, 15),
                    Color = "DimText",
                    Z = 5
                })

                local Hit = MakeButton({
                    Parent = Row.Instance,
                    Anchor = Vector2.new(1, 0.5),
                    Pos = UDim2.new(1, Offset + 7, 0.5, 0),
                    Size = UDim2.fromOffset(28, 28),
                    Z = 6
                })

                Hit:OnHover(function()
                    Image:Tween({ ImageColor3 = Library.Theme.Text })
                end, function()
                    Image:Tween({ ImageColor3 = Library.Theme.DimText })
                end)

                Hit:Connect("MouseButton1Down", Callback)
            end

            IconButton(-66, "download", function()
                if type(writefile) ~= "function" then return end

                local Created

                pcall(function()
                    Created = HttpService:JSONDecode(readfile(ConfigPath(Name))).__created
                end)

                writefile(ConfigPath(Name), Library:GetConfig(Created))
                ShowInfo(Name)

                Library:Notification({
                    Name = "Config saved",
                    Description = "Current values were written into \"" .. Name .. "\".",
                    Icon = "download"
                })
            end)

            IconButton(-40, "share-2", function()
                if SetClipboard then
                    pcall(function()
                        SetClipboard(readfile(ConfigPath(Name)))
                    end)
                end

                Library:Notification({
                    Name = "Config copied",
                    Description = "\"" .. Name .. "\" was copied to your clipboard.",
                    Icon = "share-2"
                })
            end)

            IconButton(-14, "trash-2", function()
                if Data.Removing then return end
                Data.Removing = true

                if delfile and isfile and isfile(ConfigPath(Name)) then
                    delfile(ConfigPath(Name))
                end

                if Config.Selected == Name then
                    Config.Selected = nil
                    ShowInfo(nil)
                end

                local Index = table.find(Config.Rows, Data)
                if Index then table.remove(Config.Rows, Index) end

                local Sink = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

                Library:Tween({ Size = UDim2.fromOffset(ColW, 0) }, Sink, Slot.Instance)
                Row:FadeDescendants(false)

                Library:Notification({
                    Name = "Config deleted",
                    Description = "\"" .. Name .. "\" was removed.",
                    Icon = "trash-2"
                })

                Library:Delay(0.3, function()
                    Slot.Instance:Destroy()

                    local NewHeight = #Config.Rows * 52
                    Items.List.Instance.CanvasSize = UDim2.fromOffset(0, math.max(NewHeight - 8, 0))
                end)
            end)

            function Data:SetSelected(Active)
                local Key = Active and "Text" or "DimText"

                Label:ChangeItemTheme({ TextColor3 = Key })
                Label:Tween({ TextColor3 = Library.Theme[Key] })
                Library:Tween({ Size = UDim2.fromOffset(3, Active and 16 or 0) }, nil, Bar.Instance)

                if BarShadow then
                    Library:StampResting(BarShadow, "Transparency", Active and 0 or 1)
                    BarShadow.Transparency = Active and 0 or 1
                end
            end

            local Hit = MakeButton({
                Parent = Row.Instance,
                Size = UDim2.new(1, -96, 1, 0),
                Z = 5
            })

            Hit:Connect("MouseButton1Down", function()
                Config.Selected = Name

                for _, Other in Config.Rows do
                    Other:SetSelected(Other == Data)
                end

                ShowInfo(Name)
                Library:LoadConfigFile(Name)

                if RefreshThemeUI then
                    RefreshThemeUI()
                end

                Library:Notification({
                    Name = "Config loaded",
                    Description = "All values were restored from \"" .. Name .. "\".",
                    Icon = "check"
                })
            end)

            table.insert(Config.Rows, Data)
            return Data
        end

        RefreshList = function()
            for _, Data in Config.Rows do
                Data.Slot.Instance:Destroy()
            end

            Config.Rows = { }

            for Index, Name in Library:ListConfigs() do
                local Data = AddRow(Index, Name)
                Data:SetSelected(Name == Config.Selected)
            end

            local Height = #Config.Rows * 52
            Items.List.Instance.CanvasSize = UDim2.fromOffset(0, math.max(Height - 8, 0))
        end

        Items.CreateHit:Connect("MouseButton1Down", function()
            if type(writefile) ~= "function" then return end

            PlaySweep(Items.CreateSweep.Instance)

            local Name = string.gsub(Items.NameInput.Instance.Text, "[^%w _%-]", "")

            if Name == "" then
                Library:Notification({
                    Name = "Config name required",
                    Description = "Type a name into the box before creating.",
                    Icon = "triangle-alert"
                })

                return
            end

            if isfile and isfile(ConfigPath(Name)) then
                Library:Notification({
                    Name = "Name already used",
                    Description = "A config called \"" .. Name .. "\" already exists.",
                    Icon = "triangle-alert"
                })

                return
            end

            writefile(ConfigPath(Name), Library:GetConfig())
            Items.NameInput.Instance.Text = ""
            Config.Selected = Name
            RefreshList()
            ShowInfo(Name)

            Library:Notification({
                Name = "Config created",
                Description = "\"" .. Name .. "\" now holds your current values.",
                Icon = "plus"
            })
        end)

        local Blocks = {
            { Frame = Items.CreateBox, Home = UDim2.fromOffset(0, 0) },
            { Frame = Items.ListHolder, Home = UDim2.fromOffset(0, 52) },
            { Frame = Items.InfoPanel, Home = UDim2.fromOffset(Col2X, 0) },
            { Frame = Items.ThemePanel, Home = UDim2.fromOffset(Col2X, 216) }
        }

        local BlockSlide = 30
        local BlockStep = 0.06

        SubTab.PageIntro = function()
            Config.IntroToken += 1

            local Token = Config.IntroToken
            local Slide = TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

            for _, Block in Blocks do
                Block.Frame:CancelFade()
                Block.Frame.Instance.Visible = false
                Block.Frame.Instance.Position = Block.Home + UDim2.fromOffset(BlockSlide, 0)
            end

            for Index, Block in Blocks do
                Library:Delay((Index - 1) * BlockStep, function()
                    Block.Frame.Instance.Visible = true

                    if Config.IntroToken ~= Token then
                        Block.Frame.Instance.Position = Block.Home
                        return
                    end

                    Block.Frame:FadeDescendants(true)
                    Library:Tween({ Position = Block.Home }, Slide, Block.Frame.Instance)
                end)
            end
        end

        if Window.Current == SubTab.Tab then
            SubTab:Show(true)
        end

        SubTab.PageOutro = function()
            Config.IntroToken += 1

            local Token = Config.IntroToken
            local Slide = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

            for Index, Block in Blocks do
                local Away = Block.Home + UDim2.fromOffset(-BlockSlide, 0)

                Library:Delay((Index - 1) * BlockStep, function()
                    if Config.IntroToken ~= Token then return end

                    Block.Frame:FadeDescendants(false)
                    Library:Tween({ Position = Away }, Slide, Block.Frame.Instance)
                end)
            end
        end

        function Config:Refresh()
            RefreshList()
        end

        RefreshList()
        ShowInfo(nil)

        return Config
    end

    -- Only deliberate moves override the initial layout. Keep the preferred coordinates
    -- separate from temporary clamping when the viewport, UI scale or list height changes.
    Menu.HUDPositions, Menu.HUDFitters = {}, {}
    Menu.DefaultListWidth = 220
    function Menu.RestoreHUD(Saved)
        table.clear(Menu.HUDPositions)
        if type(Saved) == "table" then
            for Id, Point in Saved do
                if type(Id) == "string" and type(Point) == "table"
                    and type(Point.X) == "number" and Point.X >= 0 and Point.X < 1000000
                    and type(Point.Y) == "number" and Point.Y >= 0 and Point.Y < 1000000 then
                    Menu.HUDPositions[Id] = { X = Point.X, Y = Point.Y }
                end
            end
        end
        for _, Fit in Menu.HUDFitters do Fit() end
    end

    function Menu.PlaceHUD(Root, Kind, Custom)
        local Id, Index = Kind, 1
        while Menu.HUDFitters[Id] do
            Index += 1
            Id = Kind .. tostring(Index)
        end
        Root.HUDId = Id
        local Obj = Root.Instance
        -- Keep the shared mist inside the viewport, including during a drag.
        local function ClampPosition(X, Y, View)
            local Scale = Library:GetScreenScale()
            View = View or Obj.Parent.AbsoluteSize / Scale
            local Width = Obj.Size.X.Offset + Obj.Size.X.Scale * View.X
            local Height = Obj.Size.Y.Offset + Obj.Size.Y.Scale * View.Y
            local RoomX = math.max(0, math.floor(View.X - Width))
            local RoomY = math.max(0, math.floor(View.Y - Height))
            local Pad = Menu.StatusMistRadius + (Kind == "status" and math.ceil(2 / Scale) or 0)
            local PadX, PadY = math.min(Pad, math.floor(RoomX / 2)), math.min(Pad, math.floor(RoomY / 2))
            return math.clamp(X, PadX, RoomX - PadX), math.clamp(Y, PadY, RoomY - PadY)
        end
        Root.ClampDrag = ClampPosition
        local Stacked = false
        local function Fit()
            if not Obj.Parent or Library.ActiveMenuDrags[Obj] then return end
            local View = Obj.Parent.AbsoluteSize / Library:GetScreenScale()
            if View.X <= 0 or View.Y <= 0 then return end
            local Point = Menu.HUDPositions[Id]
            if Point then
                local X, Y = ClampPosition(Point.X, Point.Y, View)
                local Pos = Obj.Position
                if Pos.X.Scale ~= 0 or Pos.Y.Scale ~= 0 or Pos.X.Offset ~= X or Pos.Y.Offset ~= Y then
                    Obj.Position = UDim2.fromOffset(X, Y)
                end
                return
            end
            local Target = Custom
            if not Target then
                -- Use logical pixels from the top right. The watermark grows to
                -- the left as the game title changes. Never persist these defaults.
                local Right, Top = 15, 64
                if Kind == "status" then
                    Right = math.max(12, Menu.StatusMistRadius + math.ceil(2 / Library:GetScreenScale()))
                    Top = Right
                elseif Kind == "indicators" then
                    -- Pair with Actions under the watermark. Stack on narrow screens.
                    local Actions = Library.NativeActions and Library.NativeActions.Instance
                    local Size = Actions and Actions.Size
                    local ActionWidth = Size and (Size.X.Offset + Size.X.Scale * View.X) or Menu.DefaultListWidth
                    Stacked = View.X < Right * 2 + ActionWidth + Obj.Size.X.Offset + 12
                    if not Stacked then
                        Right += ActionWidth + 12
                    else
                        local ActionHeight = Size and (Size.Y.Offset + Size.Y.Scale * View.Y) or Menu.ListHeaderHeight
                        Top += ActionHeight + 12
                    end
                elseif Kind == "binds" then
                    -- Align with the bottom of the standard 220 x 268 action list.
                    Right = math.min(413, math.max(15, math.floor(View.X - Obj.Size.X.Offset - 12)))
                    Top = 334
                end
                Target = UDim2.new(1 - Obj.Size.X.Scale, -Obj.Size.X.Offset - Right, 0, Top)
            end
            local X = Target.X.Scale * View.X + Target.X.Offset
            local Y = Target.Y.Scale * View.Y + Target.Y.Offset
            local SafeX, SafeY = ClampPosition(X, Y, View)
            if SafeX ~= X or SafeY ~= Y then Target = UDim2.fromOffset(SafeX, SafeY) end
            Obj.Position = Target
        end
        Menu.HUDFitters[Id] = Fit
        Fit()
        Library:Connect(Library.HUDHolder.Instance:GetPropertyChangedSignal("AbsoluteSize"), Fit)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Fit)
        Library:Connect(Obj:GetPropertyChangedSignal("Size"), Fit)
        if Kind == "indicators" and Library.NativeActions then
            Library:Connect(Library.NativeActions.Instance:GetPropertyChangedSignal("Size"), function()
                if Stacked and not Menu.HUDPositions[Id] then Fit() end
            end)
        end
        Library:Connect(Obj.Destroying, function() Menu.HUDFitters[Id] = nil end)
    end

    function Menu.HUDDrag(Panel, Root, Header, Scroll)
        Panel.DragHeader = Header.Instance
        local function CanDrag(Input)
            local Owner = Panel.OwnerWindow
            if not Owner or not Owner.IsOpen or not Panel.Visible or not Root.Instance.Visible then return false end
            if Input.UserInputType == Enum.UserInputType.Touch then return true end
            return Library.CursorSupport.Active and Library.CursorSupport.Virtual
        end
        local function Dropped(Position)
            local Id = Root.HUDId
            if not Id or Library.Unloaded or Library.Stopping then return end
            Menu.HUDPositions[Id] = { X = Position.X.Offset, Y = Position.Y.Offset }
            Menu.HUDFitters[Id]()
            -- Defer persistence until the pointer is up, never write from a render callback.
            Library:Defer(function()
                if Library.AutoSave.Ready and not Library.Unloaded and not Library.Stopping
                    and next(Library.ActiveMenuDrags) == nil then
                    Library:TickAutoSave(0, true)
                end
            end)
        end
        local Stop = Root:MakeDraggable(Header.Instance, "Render", nil, CanDrag, Dropped)
        function Panel:UpdateDragging()
            local Enabled = self.Visible and self.OwnerWindow and self.OwnerWindow.IsOpen == true
            Header.Instance.Active = Enabled == true
            Library.VirtualInput.Objects[Header.Instance].Ignore = not Enabled
            if Scroll then
                Library.VirtualInput.Objects[Scroll.Instance].Ignore = not Enabled
                Scroll.Instance.Active = Enabled == true
                Scroll.Instance.ScrollingEnabled = Enabled == true
            end
            if not Enabled then Stop() end
        end
        Panel:UpdateDragging()
    end
    -- BoostFlight indicators. All meters share a single clock and gradient palette.
    do
        local White = Color3.new(1, 1, 1)
        local Light, Shade = Color3.fromRGB(242, 142, 201), Color3.fromRGB(165, 72, 133)
        local Track = Color3.fromRGB(32, 31, 32)
        local HeaderColor, BodyColor = Color3.fromRGB(16, 18, 19), Color3.fromRGB(46, 48, 49)
        local Width, Top, Line = Menu.DefaultListWidth, 24, 24
        local Inset, Gap, MeterWidth, MeterHeight = 9, 8, 100, 6
        local MeterX = Width - Inset - MeterWidth
        local NameWidth = MeterX - Inset - Gap
        local Clock, Frame, Palette = 0, 0, {}
        local Resize = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        local Reduced = false
        local function Blush(Phase)
            if Palette[Phase] then return Palette[Phase] end
            local Keys = table.create(7)
            for I = 0, 6 do
                local X = I / 6
                local Intensity = 0.5 + 0.5 * math.cos(2 * math.pi * (0.66 * X - Phase / 180))
                Keys[I + 1] = ColorSequenceKeypoint.new(X, Shade:Lerp(Light, Intensity))
            end
            Palette[Phase] = ColorSequence.new(Keys)
            return Palette[Phase]
        end
        function Menu.BoostGradient(Parent)
            return Library:Create("UIGradient", { Parent = Parent, Color = Blush(0) }).Instance
        end
        local function Caption(Parent, Text, Position, Size, Alignment)
            local Label = Library:Create("TextLabel", {
                Parent = Parent, Position = Position, Size = Size, BackgroundTransparency = 1,
                Text = Text, Font = Enum.Font.BuilderSansBold, TextSize = 14, TextColor3 = White,
                TextXAlignment = Alignment, TextYAlignment = Enum.TextYAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd, AutoLocalize = false, Active = false, ZIndex = 69
            }).Instance
            Library:Create("UIStroke", { Parent = Label, Color = White, Thickness = 1.6, Transparency = 0.83 })
            return Label
        end
        local function NewSlot(Parent, Index)
            local Row = MakeFrame({ Parent = Parent, Pos = UDim2.fromOffset(0, (Index - 1) * Line),
                Size = UDim2.new(1, 0, 0, Line), Z = 67 })
            local Title = Caption(Row.Instance, "", UDim2.fromOffset(Inset, 0), UDim2.fromOffset(NameWidth, Line), Enum.TextXAlignment.Left)
            local Detail = Caption(Row.Instance, "", UDim2.fromOffset(MeterX, 0), UDim2.fromOffset(MeterWidth, Line), Enum.TextXAlignment.Right)
            local Meter = MakeFrame({ Parent = Row.Instance, Pos = UDim2.fromOffset(MeterX, (Line - MeterHeight) / 2),
                Size = UDim2.fromOffset(MeterWidth, MeterHeight), Raw = Track, Clip = true, OutlineFree = true, Z = 68 })
            local Fill = MakeFrame({ Parent = Meter.Instance, Raw = White, Size = UDim2.fromScale(1, 1),
                OutlineFree = true, Z = 69 })
            local Mask = MakeFrame({ Parent = Meter.Instance, Raw = Track, Size = UDim2.fromScale(1, 1),
                OutlineFree = true, Z = 70 })
            return { Root = Row.Instance, Title = Title, Detail = Detail, Meter = Meter.Instance,
                Gradient = Menu.BoostGradient(Fill.Instance), Mask = Mask.Instance }
        end
        local Entry = {}
        Entry.__index = Entry
        local function Number(Value, Default)
            local N = tonumber(Value)
            if not N or N ~= N or math.abs(N) == math.huge then return Default end
            return N
        end
        local function UpdateClock(Row, Now)
            if not Row.Deadline then return end
            Row.Value = math.clamp(Row.Deadline - Now, 0, Row.Max)
            if Row.Value == 0 then Row.Deadline = nil end
        end
        local function Draw(Row, Snap)
            local Slot = Row.Slot
            if not Slot then return end
            local Meter = Row.Value ~= nil
            Slot.Title.Text = Row.Name
            Slot.Title.Size = UDim2.fromOffset((Meter or Row.Text) and NameWidth or Width - 2 * Inset, Line)
            Slot.Meter.Visible, Slot.Detail.Visible = Meter, Row.Text ~= nil
            Slot.Detail.Text = Row.Text or ""
            if Meter and (Snap or Reduced) then
                UpdateClock(Row, os.clock())
                Row.Progress, Row.Velocity = Row.Value / Row.Max, 0
                Slot.Mask.Position = UDim2.fromScale(Row.Progress, 0)
            end
        end
        function Entry:Get()
            UpdateClock(self, os.clock())
            if self.Value ~= nil then return self.Value end
            return self.Text
        end
        function Entry:Set(Value, Max)
            if self.Destroyed then return end
            local First = self.Value == nil
            -- A cooldown has its own duration and must not replace the normal range.
            local Limit = Number(Max, self.Range)
            if Limit > 0 then self.Range = Limit end
            self.Max = self.Range
            self.Text, self.Deadline = nil, nil
            self.Value = math.clamp(Number(Value, 0), 0, self.Max)
            if First or Reduced then Draw(self, true) end
            return self
        end
        function Entry:Cooldown(Seconds)
            if self.Destroyed then return end
            local Duration = math.max(0, Number(Seconds, 0))
            self.Max, self.Value, self.Text = math.max(Duration, 0.001), Duration, nil
            self.Deadline = Duration > 0 and (os.clock() + Duration) or nil
            Draw(self, true)
            return self
        end
        function Entry:SetText(Value)
            if self.Destroyed then return end
            self.Value, self.Deadline = nil, nil
            self.Text = Value ~= nil and tostring(Value) or nil
            Draw(self, false)
            return self
        end
        function Entry:SetName(Name)
            if self.Destroyed then return end
            self.Name = tostring(Name)
            Draw(self, false)
            return self
        end
        function Entry:SetVisible(Show)
            if self.Destroyed then return end
            if self.Visible ~= (Show == true) then
                self.Visible = Show == true
                self.Panel:Refresh()
            end
            return self
        end
        function Entry:Destroy()
            if self.Destroyed then return end
            self.Destroyed = true
            local Panel = self.Panel
            table.remove(Panel.Rows, table.find(Panel.Rows, self))
            self.Slot, self.Control, self.Panel = nil, nil, nil
            Panel:Refresh()
        end

        function Menu.CreateIndicators(Window)
            if Library.IndicatorPanel then return Library.IndicatorPanel end
            local Holder = Library.HUDHolder.Instance
            assert(Holder.Parent and Holder:IsDescendantOf(SafeGuiParent), "hui.indicators_unmounted: gethui() is required")
            local Root = MakeFrame({ Parent = Holder, Raw = BodyColor, Size = UDim2.fromOffset(Width, Top),
                OutlineFree = true, Clip = true, Z = 65 })
            Root.Instance.Visible, Root.Instance.Active = false, false
            local Header = MakeFrame({ Parent = Root.Instance, Raw = HeaderColor,
                Size = UDim2.new(1, 0, 0, Top), OutlineFree = true, Z = 66 })
            local Accent = MakeFrame({ Parent = Header.Instance, Raw = White,
                Size = UDim2.new(1, 0, 0, 2), OutlineFree = true, Z = 67 })
            Caption(Header.Instance, "Indicators", UDim2.fromOffset(0, 2), UDim2.new(1, 0, 0, Top - 2), Enum.TextXAlignment.Center)
            local Body = Library:Create("ScrollingFrame", {
                Parent = Root.Instance, Position = UDim2.fromOffset(0, Top), Size = UDim2.new(1, 0, 1, -Top),
                BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.fromOffset(0, 0),
                ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 2,
                ScrollBarImageColor3 = Light, ScrollBarImageTransparency = 0.45, ZIndex = 66,
                Active = false, ScrollingEnabled = false, ClipsDescendants = true
            })
            local Panel = { Instance = Root.Instance, OwnerWindow = Window, Body = Body.Instance,
                Gradient = Menu.BoostGradient(Accent.Instance), Rows = {}, Slots = {}, Visible = false }
            Library.IndicatorPanel, Window.IndicatorPanel = Panel, Panel
            Menu.PlaceHUD(Root, "indicators")
            Menu.HUDDrag(Panel, Root, Header, Body)
            local Target, Motion = Top, nil
            function Panel:Refresh()
                if not Root.Instance.Parent or Library.Stopping then return end
                local Count = 0
                for _, Row in self.Rows do
                    if not Row.Visible or (Row.Control and not Row.Control:IsActive()) then
                        Row.Slot = nil
                        continue
                    end
                    Count += 1
                    local Slot = self.Slots[Count]
                    if not Slot then
                        Slot = NewSlot(Body.Instance, Count)
                        self.Slots[Count] = Slot
                    end
                    if Row.Slot ~= Slot then
                        Row.Slot = Slot
                        Slot.Root.Visible = true
                        Draw(Row, true)
                    end
                end
                for I = Count + 1, #self.Slots do self.Slots[I].Root.Visible = false end
                self.Count = Count
                local Space = Holder.AbsoluteSize.Y / Library:GetScreenScale() - Top - 20
                local Limit = math.clamp(math.floor(Space / Line), 1, 10)
                local Height = Top + math.min(Limit, Count) * Line + (Count > 0 and 1 or 0)
                Body.Instance.CanvasSize = UDim2.fromOffset(0, Count * Line)
                if Height ~= Target then
                    Target = Height
                    if Motion then Motion:Cancel() Motion = nil end
                    local Size = UDim2.fromOffset(Width, Height)
                    if self.Visible and not Reduced then Motion = Root:Tween({ Size = Size }, Resize)
                    else Root.Instance.Size = Size end
                end
                local Show = not Library.BootSession or Library.BootSession.Completed == true
                if self.Visible ~= Show then
                    self.Visible, Root.Instance.Visible = Show, Show
                    self:UpdateDragging()
                end
            end
            Library:Connect(Holder:GetPropertyChangedSignal("AbsoluteSize"), function() Panel:Refresh() end)
            Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), function() Panel:Refresh() end)
            Panel:Refresh()
            return Panel
        end

        -- Toggle:Indicator({Name = "Charge", Value = 12, Max = 26}) follows
        -- the effective state. Window:Indicator({...}) can also be used manually.
        Library.Indicator = function(Self, Params)
            Params = Params or {}
            local Panel = assert(Library.IndicatorPanel, "Create a Window before adding indicators")
            local Control = Params.Toggle or (rawget(Self, "IsActive") and Self)
            assert(not Control or type(Control.IsActive) == "function", "Indicator requires a Toggle or PatchRow")
            local Row = setmetatable({ Panel = Panel, Control = Control, Range = 1, Visible = Params.Visible ~= false,
                Name = tostring(Params.Name or (Control and Control.Name) or "Indicator") }, Entry)
            if Params.Value ~= nil or Params.Max ~= nil then Row:Set(Params.Value, Params.Max)
            elseif Params.Text ~= nil then Row:SetText(Params.Text) end
            table.insert(Panel.Rows, Row)
            Panel:Refresh()
            return Row
        end
        function Menu.RefreshIndicators(Control, Peer)
            local Panel = Library.IndicatorPanel
            if not Panel then return end
            for _, Row in Panel.Rows do
                if Row.Control == Control or (Peer and Row.Control == Peer) then
                    Panel:Refresh()
                    return
                end
            end
        end

        -- Closed-form damped spring, period 0.18 s and damping ratio 0.9.
        local Omega = 2 * math.pi / 0.18
        local Decay, Frequency = 0.9 * Omega, math.sqrt(1 - 0.9 ^ 2) * Omega
        local function Advance(Row, Dt, Now)
            UpdateClock(Row, Now)
            local Goal = Row.Value / Row.Max
            local X, V = Row.Progress - Goal, Row.Velocity
            if X == 0 and V == 0 then return end
            if Reduced or Dt > 0.35 or (math.abs(X) < 0.0001 and math.abs(V) < 0.001) then
                Row.Progress, Row.Velocity = Goal, 0
            else
                local E = math.exp(-Decay * Dt)
                local C, S = E * math.cos(Frequency * Dt), E * math.sin(Frequency * Dt) / Frequency
                Row.Progress = Goal + X * C + (V + Decay * X) * S
                Row.Velocity = V * C - (Decay * V + Omega * Omega * X) * S
            end
            Row.Slot.Mask.Position = UDim2.fromScale(math.clamp(Row.Progress, 0, 1), 0)
        end
        function Menu.StepIndicators(Dt)
            local Panel = Library.IndicatorPanel
            if not Panel.Visible then return end
            Clock += Dt
            local Tick = math.floor(Clock * 20)
            local Paint = Tick ~= Frame and not Reduced
            if Paint then
                Frame = Tick
                Panel.Gradient.Color = Blush((Tick * 3) % 180)
            end
            if Panel.Count == 0 then return end
            local Now = os.clock()
            for _, Row in Panel.Rows do
                if Row.Slot and Row.Value ~= nil then
                    Advance(Row, Dt, Now)
                    if Paint then Row.Slot.Gradient.Color = Blush((Tick * 2) % 180) end
                end
            end
        end
        pcall(function()
            Reduced = GuiService.ReducedMotionEnabled == true
            Library:Connect(GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"), function()
                Reduced = GuiService.ReducedMotionEnabled == true
            end)
        end)
    end
    Menu.ListHeaderHeight = 36
    function Menu.ListText(Parent, Text, Size, Color, Pos, Bounds, Level, Align)
        local Label = Menu.Text(Parent, Text, Size, Color, Pos, Bounds, Level, Menu.NoticeStyle.Face, Align)
        Label.Instance.Active, Label.Instance.AutoLocalize = false, false
        Label.Instance.TextYAlignment = Enum.TextYAlignment.Center
        SetRest(Label.Instance, "TextStrokeTransparency", 1)
        return Label
    end

    function Menu.ListHeader(Root, Text, ShowEmblem, Height)
        local Style = Menu.NoticeStyle
        Menu.NoticeSurface(Root.Instance, 65, 1)
        local Header = MakeFrame({ Parent = Root.Instance, Size = UDim2.new(1, 0, 0, Height or Menu.ListHeaderHeight),
            OutlineFree = true, Z = 66 })
        local Left = ShowEmblem and 42 or 10
        if ShowEmblem then Menu.StatusEmblem(Header.Instance, 22, 24) end
        local Title = Menu.ListText(Header.Instance, tostring(Text), Style.Size, Style.Title,
            UDim2.new(0, Left, 0.5, 0), UDim2.new(1, -Left - 10, 0, 22), 68, Enum.TextXAlignment.Left)
        -- Boot progress strings share this slot with the normal panel title.
        Title.Instance.AnchorPoint = Vector2.new(0, 0.5)
        Title.Instance.TextScaled = true
        Title.Instance.TextWrapped = false
        Library:Create("UITextSizeConstraint", { Parent = Title.Instance, MinTextSize = 10, MaxTextSize = Style.Size })
        local Rule = MakeFrame({ Parent = Header.Instance, Raw = Style.Detail, Alpha = 0.80, Z = 67,
            Pos = UDim2.new(0, 10, 1, -1), Size = UDim2.new(1, -20, 0, 1), OutlineFree = true })
        Rule.Instance.Active = false
        return Header, Title, Rule
    end

    -- Keep every assigned binding visible, including inactive toggles and press actions.
    Library.Keybinds = function(Self, Params)
        Params = Params or { }
        local MaxWidth = math.max(180, tonumber(Params.Width) or 234)
        local Width = 156
        local Style = Menu.NoticeStyle
        local HeaderHeight, RowHeight = 30, 23
        local NameReserve = 75
        local EnterInfo = TweenInfo.new(0.12, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        local Rows = { }
        local RequestedVisible = Params.Visible ~= false
        local Shown = false
        local Panel = { OwnerWindow = Self }

        local Root = MakeFrame({
            Parent = Library.HUDHolder.Instance, Pos = Params.Position,
            Size = UDim2.fromOffset(Width, HeaderHeight + RowHeight + 5),
            OutlineFree = true, Z = 65
        })
        Root.Instance.Active = false
        Root.Instance.Visible = false
        local Header, Title = Menu.ListHeader(Root, Params.Name or Params.Title or "Active Binds", false, HeaderHeight)
        Title.Instance.TextXAlignment = Enum.TextXAlignment.Center
        local Body = Library:Create("ScrollingFrame", {
            Parent = Root.Instance, Position = UDim2.fromOffset(10, HeaderHeight + 2),
            Size = UDim2.new(1, -16, 1, -HeaderHeight - 5), ZIndex = 66,
            BorderSizePixel = 0, BackgroundTransparency = 1, ScrollBarThickness = 2,
            ScrollBarImageTransparency = 0.50, ScrollBarImageColor3 = Style.Detail,
            ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.fromOffset(0, 0),
            ClipsDescendants = true, Active = false, ScrollingEnabled = false
        })
        local Empty = Menu.ListText(Root.Instance, "No keys assigned", 14, Style.Detail,
            UDim2.fromOffset(10, HeaderHeight + 2), UDim2.new(1, -20, 0, RowHeight), 67)
        Panel.Rows, Panel.Body = Rows, Body.Instance
        local Layout = Library:Create("UIListLayout", {
            Parent = Body.Instance, SortOrder = Enum.SortOrder.LayoutOrder,
            FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0)
        })

        local function Alive()
            return Root.Instance.Parent ~= nil
        end

        local function Fit()
            if not Alive() then return end
            local HasRows = next(Rows) ~= nil
            Empty.Instance.Visible = not HasRows
            local Height = math.max(RowHeight, Layout.Instance.AbsoluteContentSize.Y / Library:GetScreenScale())
            Body.Instance.CanvasSize = UDim2.fromOffset(0, Height)
            Root.Instance.Size = UDim2.fromOffset(Width, HeaderHeight + 5 + math.min(Height, RowHeight * 10))
        end

        local function Visibility(Count)
            local Session = Library.BootSession
            local Want = (not Session or Session.Completed == true) and RequestedVisible
                and Panel.OwnerWindow.ShowKeybinds ~= false and (not Params.HideWhenEmpty or Count > 0)
            if Want == Shown then return end
            Shown, Panel.Visible = Want, Want
            Panel:UpdateDragging()
            for _, Row in Rows do Row.Slot:CancelFade() end
            Root:FadeDescendants(Want, nil, EnterInfo)
        end

        -- Read-only indicators never claim a tap or a drag from the HUD.
        local function MiniCheck(Parent)
            local Box, Fill = Menu.Checkbox(Parent, UDim2.new(1, -59, 0.5, 0), 14, 68, false, true)
            Box.Stroke.Instance.Color = Color3.fromRGB(92, 92, 92)
            Box.Stroke.Instance.Thickness = 1
            Box.Fill = Fill
            function Box:Render(Enabled, Present, Info)
                local Alpha = Present and Enabled and 0 or 1
                local Edge = Present and 0 or 1
                Library:StampResting(Fill.Instance, "BackgroundTransparency", Alpha)
                Library:StampResting(self.Stroke.Instance, "Transparency", Edge)
                if Info then
                    Fill:Tween({ BackgroundTransparency = Alpha }, Present and Menu.CheckTween or Info)
                    self.Stroke:Tween({ Transparency = Edge }, Info)
                else
                    Fill.Instance.BackgroundTransparency, self.Stroke.Instance.Transparency = Alpha, Edge
                end
            end
            return Box
        end

        local function Rest(Row, Transparency)
            for _, Text in { Row.Name, Row.Key } do
                Library:StampResting(Text.Instance, "TextTransparency", Transparency)
            end
            Library:StampResting(Row.Badge.Instance, "BackgroundTransparency", Transparency == 0 and 0.91 or 1)
            Library:StampResting(Row.Slot.Instance, "BackgroundTransparency", 1)
        end

        local function NewRow(Source, Order)
            local Slot = MakeFrame({ Parent = Body.Instance, Size = UDim2.new(1, -4, 0, 0), Clip = true, Z = 67 })
            Slot.Instance.Active = false
            Slot.Instance.LayoutOrder = Order
            local Name = Menu.ListText(Slot.Instance, "", 14, Style.Detail, UDim2.fromOffset(0, 0),
                UDim2.new(1, -NameReserve, 1, 0), 68, Enum.TextXAlignment.Left)
            local Status = MiniCheck(Slot.Instance)
            local Badge = MakeFrame({ Parent = Slot.Instance, Pos = UDim2.new(1, -45, 0.5, 0),
                Anchor = Vector2.new(0, 0.5), Size = UDim2.fromOffset(44, 18), Raw = Style.Detail,
                Alpha = 0.91, Round = 4, OutlineFree = true, Z = 68 })
            Badge.Instance.Active = false
            local Key = Menu.ListText(Badge.Instance, "", 13, Style.Title, UDim2.fromOffset(2, 0),
                UDim2.new(1, -4, 1, 0), 69)
            Key.Instance.TextScaled = true
            Key.Instance.TextWrapped = false
            Library:Create("UITextSizeConstraint", { Parent = Key.Instance, MinTextSize = 9, MaxTextSize = 13 })
            local Row = { Slot = Slot, Name = Name, Badge = Badge, Key = Key, Status = Status }
            Rows[Source] = Row
            return Row
        end

        local function Remove(Row)
            if Row.CollapseAt then return end
            Row.Slot:CancelFade()
            Rest(Row, 1)
            local Info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            for _, Text in { Row.Name, Row.Key } do Text:Tween({ TextTransparency = 1 }, Info) end
            Row.Status:Render(false, false, Info)
            Row.Badge:Tween({ BackgroundTransparency = 1 }, Info)
            Row.Slot:Tween({ BackgroundTransparency = 1 }, Info)
            Row.CollapseAt = os.clock() + 0.2
        end

        -- The window owns the menu shortcut even if no page creates a key editor.
        -- This is a display source only, never a second input handler.
        local DefaultMenu = { Name = "Open Menu", ShowInList = true, MenuBinding = true, SourceInstance = Root.Instance }
        local MenuSource = DefaultMenu
        function Panel:Refresh()
            if not Alive() then return end
            local Active = { }
            local Count = 0
            local EnabledCount = 0
            local FoundMenu = false
            local Longest = 0
            DefaultMenu.Key = Library.MenuKeybind
            for Order = 1, #Library.KeybindSources + 1 do
                local Source = Library.KeybindSources[Order] or DefaultMenu
                if rawget(Source, "MenuBinding") then
                    if FoundMenu or not Source.SourceInstance.Parent then continue end
                    FoundMenu = true
                    if Source ~= MenuSource then
                        local Existing = Rows[MenuSource]
                        if Existing then
                            Rows[MenuSource], Rows[Source] = nil, Existing
                            Existing.Slot.Instance.LayoutOrder = Order
                        end
                        MenuSource = Source
                    end
                end
                -- Source may inherit Library.Toggle, which is a FUNCTION.
                -- Read only instance-owned state, never library factory methods.
                local Owner = rawget(Source, "LinkedToggle")
                local Enabled = rawget(Source, "Active")
                if Owner then Enabled = Owner.Value end
                if rawget(Source, "MenuBinding") then Enabled = Panel.OwnerWindow.IsOpen end
                local Key = rawget(Source, "Key")
                local Assigned = Key ~= nil and Key ~= Enum.KeyCode.Unknown and Key ~= "None" and Key ~= ""
                if Source.ShowInList and Source.SourceInstance.Parent and Assigned then
                    Count += 1
                    if Enabled then EnabledCount += 1 end
                    Active[Source] = true
                    local Row = Rows[Source] or NewRow(Source, Order)
                    local Enter = not Row.Present or Row.CollapseAt ~= nil
                    Row.Present = true
                    Row.CollapseAt = nil
                    Row.DestroyAt = nil
                    local Caption = tostring(Source.Name)
                    if Row.Caption ~= Caption then
                        Row.Caption, Row.Name.Instance.Text = Caption, Caption
                        -- Measure only on a name change, never on a frame or key-repeat timer.
                        local Ok, Bounds = pcall(function()
                            return TextService:GetTextSize(Caption, 14, Enum.Font.GothamBold, Vector2.new(4096, 32))
                        end)
                        Row.CaptionWidth = Ok and math.ceil(Bounds.X) or (utf8.len(Caption) or #Caption) * 9
                    end
                    Longest = math.max(Longest, Row.CaptionWidth)
                    local On = Enabled == true
                    if Enter or Row.Enabled ~= On then
                        Row.Enabled = On
                        Row.Status:Render(On, true, Shown and not Enter and EnterInfo or nil)
                    end
                    local KeyText = KeyName(Source.Key)
                    Row.Key.Instance.Text = Menu.ShortKeys[KeyText] or KeyText
                    if Enter then
                        Row.Slot:CancelFade()
                        Rest(Row, 0)
                        if Shown then
                            Row.Slot:FadeDescendants(true, nil, EnterInfo)
                        else
                            for _, Text in { Row.Name, Row.Key } do Text.Instance.TextTransparency = 1 end
                            Row.Badge.Instance.BackgroundTransparency = 1
                        end
                        Row.Slot:Tween({ Size = UDim2.new(1, -4, 0, RowHeight) }, EnterInfo)
                    end
                end
            end
            for Source, Row in Rows do
                if not Active[Source] then Remove(Row) end
            end
            Width = math.clamp(Longest + 20 + NameReserve, 156, MaxWidth)
            Panel.Count = Count
            Panel.ActiveCount = EnabledCount
            Visibility(Count)
            Fit()
        end

        -- Opening or closing the menu only changes the existing menu-key
        -- indicator. Key assignment still owns the full list layout.
        function Panel:RefreshMenuState()
            if not Alive() then return end
            local Open = self.OwnerWindow.IsOpen
            for Source, Row in Rows do
                if rawget(Source, "MenuBinding") and Row.Present and not Row.CollapseAt and Row.Enabled ~= Open then
                    Row.Enabled = Open
                    self.ActiveCount += Open and 1 or -1
                    Row.Status:Render(Open, true, Shown and EnterInfo or nil)
                end
            end
        end

        function Panel:SetVisible(Bool)
            RequestedVisible = Bool == true
            self:Refresh()
        end

        function Panel:SetTitle(Text)
            if Alive() then Title.Instance.Text = tostring(Text) end
        end

        local function DestroyRow(Source, Row)
            local Objects = Row.Slot.Instance:GetDescendants()
            table.insert(Objects, Row.Slot.Instance)
            for _, Object in Objects do
                local Data = Library.ThemeMap[Object]
                if Data then
                    local Index = table.find(Library.ThemingStuff, Data)
                    if Index then table.remove(Library.ThemingStuff, Index) end
                    Library.ThemeMap[Object] = nil
                end
            end
            Row.Slot.Instance:Destroy()
            Rows[Source] = nil
        end

        Panel.Instance = Root.Instance
        Menu.PlaceHUD(Root, "binds", Params.Position)
        Menu.HUDDrag(Panel, Root, Header, Body)
        Library:Connect(Layout.Instance:GetPropertyChangedSignal("AbsoluteContentSize"), Fit)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Fit)
        table.insert(Library.KeybindPanels, Panel)
        Panel:Refresh()

        -- One Unload-owned worker handles removals and rapid off/on transitions.
        Library:Thread(function()
            while Alive() do
                local Now = os.clock()
                local Removing = false
                for Source, Row in Rows do
                    if Row.CollapseAt or Row.DestroyAt then Removing = true end
                    if Row.DestroyAt and Now >= Row.DestroyAt then
                        DestroyRow(Source, Row)
                        Fit()
                    elseif Row.CollapseAt and not Row.DestroyAt and Now >= Row.CollapseAt then
                        Row.DestroyAt = Now + 0.18
                        Row.Slot:Tween({ Size = UDim2.new(1, -4, 0, 0) },
                            TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
                    end
                end
                task.wait(Removing and 0.05 or 0.25)
            end
        end)
        return Panel
    end


    -- Independent HUD; Window inherits this method through Library.__index.
    Library.BindActionsList = function(Self, Actions)
        assert(type(Actions) == "table" and Actions.Instance and type(Actions.SetVisible) == "function",
            "BindActionsList expects the existing bootstrap/logging ActionsList object")
        Self.ActionsListPanel = Actions
        Actions.OwnerWindow = Self
        if type(Actions.Visible) == "boolean" then Self.ShowArrayList = Actions.Visible end
        Self:RefreshArrayList()
        return Actions
    end

    local function BuildNativeActions(Self, Params)
        Params = Params or { }

        Menu.PrepareHUDArt()
        local Style = Menu.NoticeStyle
        local HeaderHeight = Menu.ListHeaderHeight
        local Width = math.max(40, tonumber(Params.Width) or Menu.DefaultListWidth)
        local Height = math.max(0, tonumber(Params.Height) or 240)
        local Size = Params.Size
        if typeof(Size) == "Vector2" then
            Size = UDim2.fromOffset(Size.X, Size.Y)
        elseif typeof(Size) ~= "UDim2" then
            -- The previous fixed size is now the upper limit for the list.
            Size = UDim2.fromOffset(Width, Height + 28)
        end

        local MaxItems = math.max(1, math.floor(tonumber(Params.MaxItems) or 10))
        local DefaultDuration = math.max(0, tonumber(Params.Duration) or 8)
        local FadeDuration = math.max(0.1, tonumber(Params.FadeDuration) or 0.75)
        local FadeInfo = TweenInfo.new(FadeDuration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        local CollapseDuration = 0.2
        local CollapseInfo = TweenInfo.new(CollapseDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        local Position = Params.Position or UDim2.fromOffset(20, 180)
        local Visible = Params.Visible ~= false
        local Rows = { }
        local Order = 0
        local RowHeight = 22
        local Inset = 5
        local TargetHeight = HeaderHeight
        local HeightTween
        local Owner = type(rawget(Self, "Tabs")) == "table" and Self or Library.Windows[1]
        if Owner then Visible = Visible and Owner.ShowArrayList ~= false end
        local Actions = { OwnerWindow = Owner, Visible = Visible }

        local Root = MakeFrame({
            Parent = Library.HUDHolder.Instance,
            Pos = Position + UDim2.fromOffset(0, 6),
            OutlineFree = true,
            Size = UDim2.new(Size.X.Scale, Size.X.Offset, 0, HeaderHeight),
            Z = 65
        })
        Root.Instance.Active = false
        local Header, Title, Rule = Menu.ListHeader(Root, Params.Name or Params.Title or "Actions list", true)
        Rule.Instance.Visible = false

        local Body = MakeFrame({
            Parent = Root.Instance,
            Pos = UDim2.fromOffset(0, HeaderHeight),
            Size = UDim2.new(1, 0, 1, -HeaderHeight),
            OutlineFree = true,
            Clip = true,
            Z = 66
        })
        Body.Instance.Active = false

        Library:Create("UIPadding", {
            Parent = Body.Instance,
            PaddingTop = UDim.new(0, Inset),
            PaddingBottom = UDim.new(0, Inset),
            PaddingLeft = UDim.new(0, 10),
            PaddingRight = UDim.new(0, 10)
        })
        Library:Create("UIListLayout", {
            Parent = Body.Instance,
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 0)
        })

        local function Alive()
            return Root.Instance.Parent ~= nil
        end

        local Capacity
        local function UpdateCapacity()
            local ParentHeight = Library.HUDHolder.Instance.AbsoluteSize.Y / Library:GetScreenScale()
            local Limit = Size.Y.Scale * ParentHeight + Size.Y.Offset
            if ParentHeight > 0 then Limit = math.min(Limit, ParentHeight - 2 * Menu.StatusMistRadius) end
            Capacity = math.max(RowHeight, math.floor(Limit - HeaderHeight - 2 * Inset))
        end
        UpdateCapacity()
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), UpdateCapacity)
        Library:Connect(Library.HUDHolder.Instance:GetPropertyChangedSignal("AbsoluteSize"), UpdateCapacity)

        -- Follow the destination of each row, not intermediate UIListLayout
        -- sizes. A running tween is only replaced when the content changes.
        local function FitBody(ContentHeight)
            local NextHeight = HeaderHeight
            if ContentHeight > 0 then NextHeight += math.min(ContentHeight, Capacity) + 2 * Inset end
            if NextHeight == TargetHeight or not Alive() then return end
            local Shrinking = NextHeight < TargetHeight
            TargetHeight = NextHeight
            Rule.Instance.Visible = ContentHeight > 0
            if HeightTween then HeightTween:Cancel() HeightTween = nil end
            local Bounds = UDim2.new(Size.X.Scale, Size.X.Offset, 0, NextHeight)
            if Visible then
                HeightTween = Root:Tween({ Size = Bounds }, Shrinking and CollapseInfo or nil)
            else
                Root.Instance.Size = Bounds
            end
        end

        local function FitRow(Row)
            if Row.Removing or not Row.Slot.Instance.Parent then return end
            local Label = Row.Label.Instance
            local Scale = Library:GetScreenScale()
            local SlotWidth = Row.Slot.Instance.AbsoluteSize.X
            if Row.LayoutWidth == SlotWidth and Row.LayoutScale == Scale and Row.LayoutText == Label.Text
                and Row.LayoutCount == Row.Count and Row.LayoutCapacity == Capacity then return end
            local function Snap(Value) return math.floor(Value * Scale + 0.5) / Scale end
            local TimerWidth, TextGap = Snap(34), Snap(5)
            local RepeatWidth = Row.Count > 0 and Snap(math.max(24, #tostring(Row.Count) * 9 + 10)) or 0
            local TextInset = TimerWidth + TextGap + (RepeatWidth > 0 and RepeatWidth + TextGap or 0)
            Row.Repeat.Instance.Visible = Row.Count > 0
            Row.Repeat.Instance.Text = Row.Count > 0 and "x" .. tostring(Row.Count) or ""
            Row.Repeat.Instance.Position = UDim2.new(1, -TimerWidth - TextGap, 0, 0)
            Label.Size = UDim2.new(1, -TextInset, 0, Label.Size.Y.Offset)
            Row.Timer.Instance.AnchorPoint = Vector2.new(1, 0)
            Row.Timer.Instance.Position = UDim2.new(1, 0, 0, 0)
            local TextWidth = math.floor(Label.AbsoluteSize.X / Scale)
            if TextWidth < 1 then return end
            local Text = Label.Text
            Row.LayoutWidth, Row.LayoutScale, Row.LayoutText = SlotWidth, Scale, Text
            Row.LayoutCount, Row.LayoutCapacity = Row.Count, Capacity
            if Row.MeasuredWidth ~= TextWidth or Row.MeasuredText ~= Text or Row.MeasuredScale ~= Scale then
                local Bounds = MeasureText(Text, Label.TextSize, TextWidth, Label.FontFace)
                if Row.Removing or not Row.Slot.Instance.Parent or Row.LayoutWidth ~= SlotWidth
                    or Row.LayoutScale ~= Scale or Row.LayoutText ~= Text then return end
                Row.MeasuredWidth, Row.MeasuredText, Row.MeasuredScale = TextWidth, Text, Scale
                Row.MeasuredHeight = math.ceil(Bounds.Y)
            end
            local TextHeight = math.clamp(Row.MeasuredHeight, RowHeight - 2, Capacity - 2)
            Label.Size = UDim2.new(1, -TextInset, 0, TextHeight)
            Row.Timer.Instance.Size = UDim2.fromOffset(TimerWidth, TextHeight)
            Row.Repeat.Instance.Size = UDim2.fromOffset(RepeatWidth, TextHeight)
            local NextHeight = TextHeight + 2
            if Row.Height ~= NextHeight then
                local Shrinking = NextHeight < Row.Height
                Row.Height = NextHeight
                Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, NextHeight) }, Shrinking and CollapseInfo or nil)
            end
        end

        local function Remove(Row)
            if Row.Removing or not Row.Slot.Instance.Parent then return end
            Row.Removing = true
            Row.CollapseAt = os.clock() + FadeDuration
            Row.Slot:CancelFade()

            -- Keep the full slot height while the text dissolves in place.
            -- Parent HUD fades must also keep outgoing text invisible.
            for _, Text in { Row.Label, Row.Timer, Row.Repeat } do
                Library:StampResting(Text.Instance, "TextTransparency", 1)
                Text:Tween({ TextTransparency = 1 }, FadeInfo)
            end
        end

        local function DestroyRow(Index, Row)
            Row.Slot:CancelFade()
            Row.Slot.Instance:Destroy()
            for _, Text in { Row.Label, Row.Timer, Row.Repeat } do
                local ThemeData = Library.ThemeMap[Text.Instance]
                Library.ThemeMap[Text.Instance] = nil
                local ThemeIndex = table.find(Library.ThemingStuff, ThemeData)
                if ThemeIndex then table.remove(Library.ThemingStuff, ThemeIndex) end
            end
            table.remove(Rows, Index)
        end

        local function TrimRows()
            local TotalHeight = 0
            for _, Row in Rows do TotalHeight += Row.Height end
            while #Rows > 1 and (#Rows > MaxItems or TotalHeight > Capacity) do
                -- Retain the upper history and replace the lowest previous log.
                -- Overflow is removed immediately so fading slots cannot accumulate.
                local Index = #Rows - 1
                for I, Row in Rows do
                    if Row.Removing then Index = I break end
                end
                TotalHeight -= Rows[Index].Height
                DestroyRow(Index, Rows[Index])
            end
            FitBody(TotalHeight)
        end

        local function AddRow(Name, Status, Duration)
            if not Alive() then return nil end
            Name = tostring(Name)
            local Now = os.clock()
            for _, Row in Rows do
                if not Row.Removing and Row.Slot.Instance.Parent
                    and Row.LogName == Name and Row.Status == Status then
                    Row.Count += 1
                    Row.Expires = Now + 8
                    Row.Label.Instance.Text = Row.Prefix .. Name
                    Row.Timer.Instance.Text = "8s"
                    FitRow(Row)
                    TrimRows()
                    return Row
                end
            end
            Order += 1
            local Prefix = Status == "warn" and "[!] "
                or Status == "error" and "[-] " or "[+] "
            local TextColor = Status == "error" and Color3.fromRGB(240, 240, 240)
                or Status == "warn" and Style.Title or Style.Detail

            local Slot = MakeFrame({
                Parent = Body.Instance,
                Size = UDim2.new(1, 0, 0, 0),
                Clip = true,
                Z = 67
            })
            Slot.Instance.Active = false
            Slot.Instance.LayoutOrder = Order

            local Label = Menu.ListText(Slot.Instance, Prefix .. Name, 14, TextColor,
                UDim2.fromOffset(0, 0), UDim2.new(1, -39, 0, RowHeight - 2), 68, Enum.TextXAlignment.Left)
            Label.Instance.TextWrapped = true
            local Lifetime = math.max(0, tonumber(Duration) or DefaultDuration)
            local Timer = Menu.ListText(Slot.Instance, tostring(math.ceil(Lifetime)) .. "s", 13, Style.Title,
                UDim2.new(1, 0, 0, 0), UDim2.fromOffset(34, RowHeight - 2), 68, Enum.TextXAlignment.Right)
            Timer.Instance.AnchorPoint = Vector2.new(1, 0)
            local Repeat = Menu.ListText(Slot.Instance, "", 13, Style.Detail,
                UDim2.new(1, -39, 0, 0), UDim2.fromOffset(0, RowHeight - 2), 68, Enum.TextXAlignment.Right)
            Repeat.Instance.AnchorPoint = Vector2.new(1, 0)
            Repeat.Instance.Visible = false

            local Row = {
                Slot = Slot,
                Label = Label,
                Timer = Timer,
                Repeat = Repeat,
                LogName = Name,
                Status = Status,
                Prefix = Prefix,
                Count = 0,
                Height = RowHeight,
                Expires = Now + Lifetime
            }
            table.insert(Rows, Row)

            if Visible then
                Slot:FadeDescendants(true)
            else
                Label.Instance.TextTransparency = 1
                Timer.Instance.TextTransparency = 1
                Repeat.Instance.TextTransparency = 1
            end
            Slot:Tween({ Size = UDim2.new(1, 0, 0, RowHeight) })

            TrimRows()
            return Row
        end

        function Actions:Step(Name, Success, Duration)
            return AddRow(Name, Success == false and "error" or "info", Duration)
        end

        Actions.Add = Actions.Step

        function Actions:Warn(Name, Duration)
            return AddRow(Name, "warn", Duration)
        end

        function Actions:Success(Name, Duration)
            return self:Step(Name, true, Duration)
        end

        function Actions:Fail(Name, Duration)
            return self:Step(Name, false, Duration)
        end

        function Actions:Run(Name, Callback, Duration)
            local Traceback
            local Ok, Result = xpcall(function()
                return Callback()
            end, function(ErrorValue)
                Traceback = tostring(ErrorValue)
                if type(debug) == "table" and type(debug.traceback) == "function" then
                    local Traced, Stack = pcall(debug.traceback, Traceback, 2)
                    if Traced and type(Stack) == "string" then Traceback = Stack end
                end
                return ErrorValue
            end)
            if not Ok then
                self.LastError = { Name = Name, Error = Result, Traceback = Traceback }
                Library.LastActionError = self.LastError
                if not Library.Stopping then warn("[Nemesis] action " .. tostring(Name) .. ": " .. tostring(Traceback)) end
            else
                self.LastError = nil
            end
            self:Step(Name, Ok, Duration)
            return Ok, Result
        end

        local function FormatResponse(Value)
            if Value == nil then return "nil", "warn" end
            if type(Value) == "string" then
                if not string.find(Value, "%S") then return '""', "warn" end
                -- Make control characters visible instead of rendering blank text.
                local Text = string.gsub(Value, "[%z\1-\8\11\12\14-\31\127]", function(Character)
                    return string.format("\\x%02X", string.byte(Character))
                end)
                return Text, "info"
            end
            if type(Value) == "table" then
                local Ok, Json = pcall(HttpService.JSONEncode, HttpService, Value)
                if Ok then
                    local Rejected = rawget(Value, "ok") == false or rawget(Value, "success") == false
                        or rawget(Value, "Success") == false
                    return Json, Rejected and "error" or "info"
                end
                return "encode.error: " .. tostring(Json), "error"
            end
            return tostring(Value), Value == false and "error" or "info"
        end

        -- Compact status markers; response data is preserved.
        function Actions:Log(Value, Duration, Status)
            local Text, DetectedStatus = FormatResponse(Value)
            return AddRow(Text, Status or DetectedStatus, Duration)
        end

        function Actions:Response(Name, Value, Duration, CallOk)
            local Text, Status = FormatResponse(Value)
            if CallOk == false then Status = "error" end
            local Label = tostring(Name or "rpc.result")
            local Separator = CallOk == false and " ! " or " -> "
            return AddRow(Label .. Separator .. Text, Status, Duration)
        end

        -- Execute an explicit request and automatically log its returned payload.
        -- Ok describes pcall success; a payload with ok=false is still marked as an error.
        function Actions:Request(Name, Callback, Duration)
            local Ok, Result = pcall(Callback)
            self:Response(Name, Result, Duration, Ok)
            return Ok, Result
        end


        function Actions:SetTitle(Text)
            if Alive() then Title.Instance.Text = tostring(Text) end
        end

        function Actions:SetVisible(Bool)
            if not Alive() then return end
            local Session = Library.BootSession
            local BootVisible = Session and not Session.Completed and Session.Actions == self
            Bool = BootVisible or (Bool == true and (not self.OwnerWindow or self.OwnerWindow.ShowArrayList ~= false))
            self.Visible = Bool
            self:UpdateDragging()
            if Visible == Bool then return end
            Visible = Bool
            for _, Row in Rows do
                -- Retire a row's entrance callback before the parent owns its fade.
                if not Row.Removing then Row.Slot:CancelFade() end
            end
            Root:FadeDescendants(Bool)
        end

        function Actions:Clear()
            if not Alive() then return end
            for _, Row in Rows do Remove(Row) end
        end

        Actions.Instance = Root.Instance
        table.insert(Library.ActionPanels, Actions)
        Menu.HUDDrag(Actions, Root, Header)
        if Visible then
            Root:FadeDescendants(true)
            if Params.Position then Root:Tween({ Position = Position }) end
        else
            Root.Instance.Position = Position
            Root.Instance.Visible = false
        end

        Menu.PlaceHUD(Root, "actions", Params.Position)

        -- Tracked by Unload; no unowned per-row expiration tasks.
        Library:Thread(function()
            while Alive() do
                local Now = os.clock()
                for Index = #Rows, 1, -1 do
                    local Row = Rows[Index]
                    if not Row then continue end
                    if not Row.Slot.Instance.Parent then
                        DestroyRow(Index, Row)
                    elseif not Row.Removing then
                        local Remaining = math.max(0, Row.Expires - Now)
                        if Visible then
                            FitRow(Row)
                            local Text = Remaining < 1 and string.format("%.1fs", Remaining)
                                or tostring(math.ceil(Remaining)) .. "s"
                            if Row.TimerText ~= Text then
                                Row.TimerText = Text
                                Row.Timer.Instance.Text = Text
                            end
                        end
                        if Remaining <= 0 then
                            if Visible then Remove(Row) else DestroyRow(Index, Row) end
                        end
                    elseif Row.DestroyAt and Now >= Row.DestroyAt then
                        DestroyRow(Index, Row)
                    elseif not Row.DestroyAt and Now >= Row.CollapseAt then
                        -- Only invisible text moves when the empty slot closes.
                        Row.DestroyAt = Now + CollapseDuration
                        Row.Height = 0
                        Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, 0) }, CollapseInfo)
                    end
                end
                TrimRows()
                task.wait(#Rows > 0 and 0.05 or 0.25)
            end
        end)

        return Actions
    end


    -- Compact silhouette for clients that cannot register local PNGs.
    function Menu.StatusEmblem(Bar, CenterX, Size)
        local Mark = Menu.NoticeMark(Bar, 68, Size, CenterX, 0.5)
        if Library.Preloaded[Mark.Instance] then return Mark end
        for _, Part in {
            { 10, 46, 32, 7, -60 }, { 27, 23, 17, 12, -33 },
            { 47, 14, 18, 9, -18 }, { 55, 21, 16, 6, -18 },
            { 76, 5, 13, 7, -11 }, { 70, 17, 13, 7, -62 }, { 88, 24, 20, 9, 31 },
            { 68, 30, 11, 5, 0 }, { 60, 46, 21, 7, -65 },
            { 49, 70, 21, 7, -65 }, { 39, 90, 15, 4, -65 }
        } do
            local Piece = MakeFrame({ Parent = Mark.Instance, Anchor = Vector2.new(0.5, 0.5),
                Pos = UDim2.fromScale(Part[1] / 100, Part[2] / 100),
                Size = UDim2.fromScale(Part[3] / 100, Part[4] / 100),
                Raw = Mark.Instance.ImageColor3, Z = 68, OutlineFree = true })
            Piece.Instance.Rotation = Part[5]
        end
        return Mark
    end

    Library.Watermark = function(Self, Params)
        Params = Params or { }

        if Library.WatermarkBar then
            return Library.StatusPanel or Library.WatermarkBar
        end

        local Icon = Params.Icon or (Self and Self.Icon ~= "layers" and Self.Icon) or nil
        local Items = {}
        local Height, EmblemSize, TitleGap = 42, 28, 11
        local IconX = TitleGap + EmblemSize / 2
        local TitleX = TitleGap + EmblemSize + 8
        local TitleMin, TitleMax = 80, 148
        local FpsWidth, PingWidth, ClockWidth = 86, 104, 96
        local StatsWidth = FpsWidth + PingWidth + ClockWidth
        local FixedWidth = TitleX + TitleGap + StatsWidth
        local Style = Menu.NoticeStyle
        local Face, TitleSize, MetricSize = Style.Face, Style.Size, Style.Size - 1
        Items.Bar = MakeFrame({ Parent = Library.HUDHolder.Instance, Pos = Params.Position,
            Size = UDim2.fromOffset(FixedWidth + TitleMin, Height), OutlineFree = true, Z = 65 })
        Items.Bar.Instance.Active = false
        Items.Bar.Instance.Visible = false
        Menu.NoticeSurface(Items.Bar.Instance, 65, 1)
        Items.Emblem = Menu.StatusEmblem(Items.Bar.Instance, IconX, EmblemSize)
        Items.Emblem.Instance.Visible = not Icon
        local Handle = MakeFrame({ Parent = Items.Bar.Instance, Size = UDim2.fromScale(1, 1), Z = 66 })
        Items.Icon = MakeImage({ Parent = Items.Bar.Instance, Icon = Icon, Fit = true, Raw = Color3.new(1, 1, 1),
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.new(0, IconX, 0.5, 0), Size = UDim2.fromOffset(24, 24), Z = 68 })

        Items.Icon.Instance.Visible = Icon ~= nil
        local function Stat(X, Width, Text, Color, FontSize)
            local Pos = UDim2.new(X.Scale, X.Offset, 0.5, 0)
            local Label = Menu.Text(Items.Bar.Instance, Text, FontSize, Color, Pos,
                UDim2.new(Width.Scale, Width.Offset, 1, 0), 68, Face, Enum.TextXAlignment.Center)
            local Object = Label.Instance
            Object.AnchorPoint = Vector2.new(0, 0.5)
            Object.TextYAlignment = Enum.TextYAlignment.Center
            Object.Active, Object.AutoLocalize = false, false
            SetRest(Object, "TextStrokeTransparency", 1)
            return Label
        end
        local GameStat = Stat(UDim.new(0, TitleX), UDim.new(1, -FixedWidth), "...", Style.Title, TitleSize)
        GameStat.Instance.AutoLocalize = true
        local FpsX, PingX, ClockX = -StatsWidth, -PingWidth - ClockWidth, -ClockWidth
        for _, X in { FpsX, PingX, ClockX } do
            MakeFrame({ Parent = Items.Bar.Instance, Raw = Style.Detail, Alpha = 0.80, Anchor = Vector2.new(0, 0.5),
                Size = UDim2.fromOffset(1, 16), Pos = UDim2.new(1, X, 0.5, 0), Z = 67 })
        end
        local function Metric(X, Width, Text)
            return Stat(UDim.new(1, X), UDim.new(0, Width), Text, Style.Detail, MetricSize)
        end
        local FpsStat = Metric(FpsX, FpsWidth, "– FPS")
        local SignalW, SignalGap, PingTextW = 13, 9, 72
        local PingTextX = PingX + (PingWidth + SignalW + SignalGap - PingTextW) / 2
        local PingStat = Metric(PingTextX, PingTextW, "– ms")
        local TimeStat = Metric(ClockX, ClockWidth, os.date("%I:%M %p"))
        local SignalGroup = MakeFrame({ Parent = Items.Bar.Instance, Anchor = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(SignalW, 12), Z = 68 })
        local Signal = {}
        for Index = 1, 3 do
            Signal[Index] = MakeFrame({ Parent = SignalGroup.Instance, Raw = Style.Detail, Round = 1,
                Anchor = Vector2.new(0, 1), Pos = UDim2.new(0, 5 * (Index - 1), 1, 0),
                Size = UDim2.fromOffset(3, 4 * Index), Z = 68 })
        end
        -- The text slots are fixed. Only their icons move when the amount of
        -- empty space around the rendered text changes, including under UIScale.
        local function CenterPair(Label, Align)
            local Object = Label.Instance
            local Previous
            local function Refresh()
                local Span = Object.AbsoluteSize
                if Span.Y <= 0 then return end
                local Padding = math.round(math.max(0, Span.X - Object.TextBounds.X) * Height / (2 * Span.Y))
                if Previous == Padding then return end
                Previous = Padding
                Align(Padding)
            end
            Library:Connect(Object:GetPropertyChangedSignal("TextBounds"), Refresh)
            Library:Connect(Object:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
            Refresh()
        end
        CenterPair(GameStat, function(Padding)
            local Pos = UDim2.new(0, IconX + Padding, 0.5, 0)
            Items.Emblem.Instance.Position = Pos
            Items.Icon.Instance.Position = Pos
        end)
        CenterPair(PingStat, function(Padding)
            SignalGroup.Instance.Position = UDim2.new(1, PingTextX + Padding - SignalW - SignalGap, 0.5, 0)
        end)
        local function FitTitle()
            local Text = GameStat.Instance.Text
            local Width = math.clamp(math.ceil(MeasureText(Text, TitleSize, 2048, Face).X) + 6, TitleMin, TitleMax)
            if Items.Bar.Instance.Parent and GameStat.Instance.Text == Text then
                Items.Bar.Instance.Size = UDim2.fromOffset(FixedWidth + Width, Height)
            end
        end
        Library:Connect(GameStat.Instance:GetPropertyChangedSignal("Text"), FitTitle)
        Library:Thread(function()
            local Title = Library:GetExperienceName(GameStat.Instance)
            if not Library.Unloaded then GameStat.Instance.Text = Title end
        end)

        local Frames, Elapsed = 0, 0
        Library:Connect(RunService.RenderStepped, function(Delta)
            if not Items.Bar.Instance.Visible then Frames, Elapsed = 0, 0 return end
            Frames += 1
            Elapsed += Delta
            if Elapsed < 0.5 then return end
            FpsStat.Instance.Text = tostring(math.floor(Frames / Elapsed + 0.5)) .. " FPS"
            Frames, Elapsed = 0, 0
            local Ok, Ping = pcall(function()
                return math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
            end)
            PingStat.Instance.Text = Ok and tostring(Ping) .. " ms" or "– ms"
            local Strength = not Ok and 0 or (Ping < 90 and 3 or (Ping < 180 and 2 or 1))
            for Index, Part in Signal do
                Part.Instance.BackgroundColor3 = Index > Strength and Color3.fromRGB(77, 77, 77) or Style.Title
            end
            TimeStat.Instance.Text = os.date("%I:%M %p")
        end)

        local Owner = rawget(Self, "Tabs") and Self or Library.Windows[1]
        local Watermark = { Instance = Items.Bar.Instance, OwnerWindow = Owner, Visible = Params.Visible ~= false }
        if Owner then Owner.StatusPanel = Watermark end
        Menu.PlaceHUD(Items.Bar, "status", Params.Position)
        Menu.HUDDrag(Watermark, Items.Bar, Handle)
        Library.WatermarkBar = Items.Bar
        Library.StatusPanel = Watermark
        function Watermark:SetIcon(NewIcon)
            local Custom = NewIcon ~= nil and NewIcon ~= ""
            if Custom then ApplyIcon(Items.Icon.Instance, NewIcon) end
            Items.Icon.Instance.Visible = Custom
            Items.Emblem.Instance.Visible = not Custom
        end
        function Watermark:SetName(Name)
            if Name then GameStat.Instance.Text = tostring(Name) end
        end
        function Watermark:SetVisible(Bool)
            Bool = Bool == true
            self.Visible = Bool
            Library.StatusBarVisible, Library.Flags.UIStatusBar = Bool, Bool
            if Library.BootSession and not Library.BootSession.Completed then return end
            self:UpdateDragging()
            Items.Bar:FadeDescendants(Bool)
        end
        Watermark:SetVisible(Library.StatusBarVisible == true or (Library.StatusBarVisible == nil and Watermark.Visible))
        return Watermark
    end

    Library.GetConfig = function(Self, Created)
        local Config = { }

        for Index, Value in Library.Flags do
            if typeof(Value) == "Color3" then
                Config[Index] = { __color = Value:ToHex() }
            else
                Config[Index] = Value
            end
        end

        local ThemeColors = { }

        for _, Key in Library.ThemeKeys do
            ThemeColors[Key] = Library.Theme[Key]:ToHex()
        end

        Config.__accent = Library.Theme.Accent:ToHex()
        Config.__theme = ThemeColors
        Config.__style = Library.StyleVersion
        Config.__created = Created or os.date("%d.%m.%Y %H:%M")
        Config.__version = Library.Version
        Config.__creator = LocalPlayer.DisplayName

        return HttpService:JSONEncode(Config)
    end

    -- Restore can be nested. Never leave callbacks or autosave muted after an error.
    function Menu.WithRestore(Apply, ...)
        local Auto = Library.AutoSave
        local Restoring, Silent, AutoRestoring = Library.IsRestoring, Library.Silent, Auto.Restoring
        Library.IsRestoring, Library.Silent, Auto.Restoring = true, true, true
        local Ok, Result = pcall(Apply, ...)
        Library.IsRestoring, Library.Silent, Auto.Restoring = Restoring, Silent, AutoRestoring
        return Ok, Result
    end

    function Menu.RestoreValue(Setter, Value)
        if type(Value) == "table" and Value.__color then
            Setter(Color3.fromHex(Value.__color), Value.__alpha)
        else
            Setter(Value)
        end
    end

    function Menu.RestoreControls(Config, Auto)
        local function Apply(Key, Setter, Value)
            if not Auto then
                Menu.RestoreValue(Setter, Value)
                -- A manual load can arrive between late registration and the next autosave tick.
                if Library.AutoSave.Ready then Library.AutoSave.Applied[Key] = Setter end
                return
            end
            local Ok, Err = Menu.WithRestore(Menu.RestoreValue, Setter, Value)
            if Ok then Auto.Applied[Key] = Setter
            else warn("[Leontap] Restore " .. tostring(Key) .. ": " .. tostring(Err)) end
        end
        -- Populate every registered text field before switches, including late controls.
        for Key, Setter in Library.TextboxSetters do
            if Auto and Auto.Applied[Key] == Setter then continue end
            if Config[Key] ~= nil and Library.SetFlags[Key] == Setter then Apply(Key, Setter, Config[Key]) end
        end
        for Key, Value in Config do
            local Setter = Library.SetFlags[Key]
            if Auto and Auto.Applied[Key] == Setter then continue end
            if Setter and Setter ~= Library.TextboxSetters[Key] then Apply(Key, Setter, Value) end
        end
    end

    function Menu.ApplyConfig(Decoded, SavedMenuKey)
        Menu.Hotkeys:Restore(Decoded, SavedMenuKey)
        -- Restore the URL first, so disabled backgrounds never start a download.
        if Library.SetFlags.UIBackgroundUrl and type(Decoded.UIBackgroundUrl) == "string" then
            Library.SetFlags.UIBackgroundUrl(Decoded.UIBackgroundUrl, Decoded.UIBackgroundEnabled ~= nil)
            Decoded.UIBackgroundUrl = nil
        end
        Menu.RestoreControls(Decoded)

        -- Earlier autosaves contain the previous menu palette. Keep their
        -- control values, but migrate their menu palette to the new defaults.
        -- Version 4 accidentally made Ember the startup palette. Migrate that
        -- saved default to coral while retaining other deliberately selected colors.
        local PreviousCustomPalette = Decoded.__style == 4
            and string.upper(tostring(Decoded.__accent)) ~= "D65206"
        local RestorePalette = Decoded.__style == Library.StyleVersion or PreviousCustomPalette
        if RestorePalette and type(Decoded.__theme) == "table" then
            for Key, Hex in Decoded.__theme do
                if not table.find(Library.ThemeKeys, Key) then continue end
                local OkColor, Color = pcall(Color3.fromHex, Hex)
                if OkColor then Library.Theme[Key] = Color end
            end

            DeriveTheme()
            Library.ThemeDirty = true
        end

        if RestorePalette and type(Decoded.__accent) == "string" then
            local OkColor, Color = pcall(Color3.fromHex, Decoded.__accent)
            if OkColor then Library:SetAccent(Color) end
        end
    end

    Library.LoadConfig = function(Self, Config, SavedMenuKey)
        local Ok, Decoded = pcall(HttpService.JSONDecode, HttpService, Config)
        if not Ok or type(Decoded) ~= "table" then return false end
        local Applied, Reason = Menu.WithRestore(Menu.ApplyConfig, Decoded, SavedMenuKey)
        if not Applied then error(Reason, 0) end
        return true
    end

    Library.SaveConfigFile = function(Self, Name)
        if type(writefile) ~= "function" then return false end

        writefile(Library.ConfigFolder .. "/" .. Name .. ".json", Library:GetConfig())
        return true
    end

    Library.LoadConfigFile = function(Self, Name)
        if not isfile then return false end

        local Path = Library.ConfigFolder .. "/" .. Name .. ".json"
        if not isfile(Path) then return false end

        return Library:LoadConfig(readfile(Path))
    end

    Library.ListConfigs = function(Self)
        local Result = { }

        if not listfiles then return Result end

        for _, File in listfiles(Library.ConfigFolder) do
            if string.sub(File, -5) ~= ".json" then continue end

            local Name = string.match(File, "([^/\\]+)%.json$")
            if Name then table.insert(Result, Name) end
        end

        return Result
    end

    -- Device-bound local persistence. Authorization files are owned by SCP.lua.
    Library.AutoSaveVersion = 1
    Library.AutoSave = { State = "loading", Elapsed = 0, Applied = {}, Revision = 0 }

    function Library:SetAutoSaveStatus(State, Message)
        local Auto = self.AutoSave
        if Auto.State == State and Auto.Message == Message then return end
        Auto.State, Auto.Message = State, Message
        for _, Window in self.Windows do
            local Items = Window.Items
            if Window.RefreshSaveIndicator then Window:RefreshSaveIndicator() end
        end
    end

    local function SettingsDeviceTag(Value)
        local function Hash(Seed)
            local Result = Seed
            for Index = 1, #Value do
                Result = bit32.bxor(Result, string.byte(Value, Index))
                local Low, High = Result % 65536, math.floor(Result / 65536)
                Result = (Low * 403 + ((High * 403 + Low * 256) % 65536) * 65536) % 4294967296
            end
            return Result
        end
        return string.format("%08x%08x", Hash(2166136261), Hash(333555777))
    end

    local function SettingsFingerprint(Value)
        if type(Value) ~= "table" then return HttpService:JSONEncode(Value) end
        local Keys, Parts = {}, {}
        for Key in Value do table.insert(Keys, Key) end
        table.sort(Keys, function(A, B) return tostring(A) < tostring(B) end)
        for _, Key in Keys do
            table.insert(Parts, HttpService:JSONEncode(tostring(Key)) .. ":" .. SettingsFingerprint(Value[Key]))
        end
        return "{" .. table.concat(Parts, ",") .. "}"
    end

    local function SaveControlsFingerprint(Config)
        local Selected = {}
        for Flag in Library.AutoSaveVisualFlags or {} do Selected[Flag] = Config[Flag] end
        return SettingsFingerprint(Selected)
    end

    function Library:InitAutoSave()
        local Auto = self.AutoSave
        if Auto.Initialized then return end
        Auto.Initialized = true
        local Hwid
        if type(gethwid) == "function" then
            local Ok, Value = pcall(gethwid)
            if Ok and type(Value) == "string" and Value ~= "" then Hwid = Value end
        end
        -- Same identity algorithm and fallback as GetClientIdentity in SCP.lua.
        Auto.DeviceTag = SettingsDeviceTag(Hwid and ("device:" .. Hwid) or ("user:" .. tostring(LocalPlayer.UserId)))
        Auto.UserId = LocalPlayer.UserId
        Auto.Scope = tostring(game.GameId ~= 0 and game.GameId or game.PlaceId)
        if self.SettingsScope then Auto.Scope ..= "_" .. self.SettingsScope end
        Auto.Key = tostring(Auto.UserId) .. "_" .. Auto.DeviceTag .. "_" .. Auto.Scope
        Auto.Binding = Hwid and "UserId + HWID" or "UserId (HWID unavailable)"
        Auto.Folder = self.Directory .. "/AutoSave"
        Auto.Path = Auto.Folder .. "/" .. Auto.Key .. ".json"
        Auto.Persistent = type(readfile) == "function" and type(writefile) == "function"
        Env.NemesisSettingsCache = type(Env.NemesisSettingsCache) == "table" and Env.NemesisSettingsCache or {}
        local function Decode(Body)
            if type(Body) ~= "string" then return nil end
            local Ok, Record = pcall(HttpService.JSONDecode, HttpService, Body)
            if not Ok or type(Record) ~= "table" or Record.Version ~= 1
                or Record.UserId ~= Auto.UserId or Record.DeviceTag ~= Auto.DeviceTag
                or Record.Scope ~= Auto.Scope or type(Record.Config) ~= "table"
                or type(Record.UI) ~= "table" then return nil end
            return Record
        end
        Auto.Decode = Decode
        local Record = Decode(Env.NemesisSettingsCache[Auto.Key])
        if Auto.Persistent then
            local Ok, Body = pcall(readfile, Auto.Path)
            if Ok then
                Record = Decode(Body) or Record
                if not Record then
                    local BackupOk, Backup = pcall(readfile, Auto.Path .. ".bak")
                    Record = BackupOk and Decode(Backup) or nil
                    if not Record then Auto.Blocked = true end
                end
            elseif type(isfile) == "function" then
                local ExistsOk, Exists = pcall(isfile, Auto.Path)
                if not ExistsOk or Exists then Auto.Blocked = true end
            end
        end
        Auto.Record = Record
        Auto.Revision = Record and tonumber(Record.Revision) or 0
        Auto.StartedAt = os.clock()
        self:SetAutoSaveStatus(Auto.Blocked and "error" or "loading",
            Auto.Blocked and "Cannot read saved settings; original file preserved" or "Loading local settings...")
    end

    -- The active page is still stored in Tab/SubTab/PageTab for older profiles.
    -- Other tabs retain their own lower-strip selection across launches too.
    local function TabSelections(Window)
        local Selections = {}
        for _, Tab in Window.Tabs do
            local Sub = Tab.Current
            if Sub and (#Tab.Subs > 1 or #Sub.Pages > 1) then
                Selections[Tab.Name] = { SubTab = Sub.Name, PageTab = Sub.CurrentPage.Name }
            end
        end
        return Selections
    end

    local function RestoreInactiveTabs(Window, Selections)
        if type(Selections) ~= "table" then return end
        for _, Tab in Window.Tabs do
            local Saved = Selections[Tab.Name]
            if Tab == Window.Current or type(Saved) ~= "table" then continue end
            for _, Sub in Tab.Subs do
                if Sub.Name ~= Saved.SubTab then continue end
                for _, Page in Sub.Pages do
                    if Page.Name == Saved.PageTab then
                        -- Leave the inactive view unmounted until Tab:Select shows it.
                        Tab.Current, Sub.CurrentPage = Sub, Page
                        break
                    end
                end
                break
            end
        end
    end

    function Library:CaptureAutoSave()
        local Auto = self.AutoSave
        local Config = HttpService:JSONDecode(self:GetConfig("autosave"))
        -- Retain values for controls registered later during asynchronous UI construction.
        if Auto.Record then
            for Key, Value in Auto.Record.Config do
                if string.sub(tostring(Key), 1, 2) ~= "__" and Config[Key] == nil then Config[Key] = Value end
            end
        end
        local UI = { Scale = self.UserScale, CursorSpeed = self.CursorSupport.UIMovementMultiplier, MenuKey = tostring(self.MenuKeybind),
            HUD = table.clone(Menu.HUDPositions), Windows = {} }
        for Index, Window in self.Windows do
            local Position = Window.Items.Root.Instance.Position
            UI.Windows[tostring(Index)] = {
                Name = Window.Name, ShowKeybinds = Window.ShowKeybinds, ShowArrayList = Window.ShowArrayList,
                HeaderPinned = Window.HeaderPinned,
                XScale = Position.X.Scale, X = Position.X.Offset,
                YScale = Position.Y.Scale, Y = Position.Y.Offset,
                Tab = Window.Current and Window.Current.Name or nil,
                Selections = TabSelections(Window),
                SubTab = Window.Current and Window.Current.Current and Window.Current.Current.Name or nil,
                PageTab = Window.Current and Window.Current.Current and Window.Current.Current.CurrentPage
                    and Window.Current.Current.CurrentPage.Name or nil
            }
        end
        return { Version = 1, UserId = Auto.UserId, DeviceTag = Auto.DeviceTag,
            Scope = Auto.Scope, Config = Config, UI = UI }
    end

    function Library:SaveAutoSettings(AllowUnload)
        if Library.Unloaded and not AllowUnload then return false end
        local Auto = self.AutoSave
        if not Auto.Ready or Auto.Blocked or Auto.Busy then return false end
        Auto.Busy = true
        self:SetAutoSaveStatus("saving", "Saving local settings...")
        local Ok, Failure = pcall(function()
            local Record = self:CaptureAutoSave()
            local Signature = SettingsFingerprint(Record)
            local SavedSetters = {}
            for Flag, Setter in self.SetFlags do
                if Record.Config[Flag] ~= nil then SavedSetters[Flag] = Setter end
            end
            Record.Revision, Record.SavedAt = Auto.Revision + 1, os.time()
            local Body = HttpService:JSONEncode(Record)
            if Auto.Persistent then
                if type(makefolder) == "function" then
                    for _, Path in { self.Directory, Auto.Folder } do
                        local Exists = type(isfolder) == "function" and isfolder(Path)
                        if not Exists then pcall(makefolder, Path) end
                    end
                end
                local PreviousOk, Previous = pcall(readfile, Auto.Path)
                if PreviousOk and Auto.Decode(Previous) then writefile(Auto.Path .. ".bak", Previous) end
                writefile(Auto.Path, Body)
                local Written = Auto.Decode(readfile(Auto.Path))
                assert(Written and Written.Revision == Record.Revision, "Saved file verification failed")
            end
            Env.NemesisSettingsCache[Auto.Key] = Body
            Auto.Revision, Auto.Record, Auto.LastSignature = Record.Revision, Record, Signature
            Auto.LastVisualSignature = SaveControlsFingerprint(Record.Config)
            -- This snapshot came from these live setters, not a pending restore.
            for Flag, Setter in SavedSetters do Auto.Applied[Flag] = Setter end
        end)
        Auto.Busy = false
        Auto.LastError = not Ok and tostring(Failure) or nil
        if Ok then
            local CaptureOk, Latest = pcall(self.CaptureAutoSave, self)
            local LatestSignature = CaptureOk and SettingsFingerprint(Latest) or nil
            if not CaptureOk or LatestSignature ~= Auto.LastSignature then
                Auto.PendingSignature, Auto.PendingAt = LatestSignature, os.clock()
                Auto.VisualActive = not CaptureOk or SaveControlsFingerprint(Latest.Config) ~= Auto.LastVisualSignature
                self:SetAutoSaveStatus("pending", "Saving latest settings...")
                return true
            end
        end
        self:SetAutoSaveStatus(Ok and "saved" or "error", Ok and
            ((Auto.Persistent and "Saved locally: " or "Saved for this running session only: ") .. Auto.Binding)
            or "Local save failed; click to retry")
        return Ok
    end

    local function SameSavedValue(Value, Saved)
        if typeof(Value) == "Color3" then
            return type(Saved) == "table" and Saved.__color == Value:ToHex()
        end
        if type(Value) ~= "table" then return Value == Saved end
        if type(Saved) ~= "table" then return false end
        for Key, Item in Value do
            if not SameSavedValue(Item, Saved[Key]) then return false end
        end
        for Key in Saved do if Value[Key] == nil then return false end end
        return true
    end

    local function MatchesSavedSettings(Self, Record)
        if not Record or type(Record.Config) ~= "table" or type(Record.UI) ~= "table" then return false end
        local Config, UI = Record.Config, Record.UI
        for Flag, Value in Self.Flags do
            if not SameSavedValue(Value, Config[Flag]) then return false end
        end
        if Config.__style ~= Self.StyleVersion then return false end
        if Config.__version ~= Self.Version or Config.__creator ~= LocalPlayer.DisplayName then return false end
        if Config.__accent ~= Self.Theme.Accent:ToHex() or type(Config.__theme) ~= "table" then return false end
        for _, Key in Self.ThemeKeys do
            if Config.__theme[Key] ~= Self.Theme[Key]:ToHex() then return false end
        end
        if not SameSavedValue(Menu.HUDPositions, UI.HUD) then return false end
        if (UI.CursorSpeed or Self.CursorSupport.DefaultSpeed) ~= Self.CursorSupport.UIMovementMultiplier then return false end
        if UI.Scale ~= Self.UserScale or UI.MenuKey ~= tostring(Self.MenuKeybind) or type(UI.Windows) ~= "table" then return false end
        local Count = 0
        for _ in UI.Windows do Count += 1 end
        if Count ~= #Self.Windows then return false end
        for Index, Window in Self.Windows do
            local Saved = UI.Windows[tostring(Index)]
            if not Saved then return false end
            local Pos = Window.Items.Root.Instance.Position
            local Tab = Window.Current
            local Sub = Tab and Tab.Current
            local Page = Sub and Sub.CurrentPage
            if Saved.Name ~= Window.Name or Saved.ShowKeybinds ~= Window.ShowKeybinds
                or Saved.HeaderPinned ~= Window.HeaderPinned
                or Saved.ShowArrayList ~= Window.ShowArrayList or Saved.X ~= Pos.X.Offset
                or Saved.Y ~= Pos.Y.Offset or Saved.XScale ~= Pos.X.Scale or Saved.YScale ~= Pos.Y.Scale
                or Saved.Tab ~= (Tab and Tab.Name) or Saved.SubTab ~= (Sub and Sub.Name)
                or Saved.PageTab ~= (Page and Page.Name) then return false end
            -- A quick round trip can change another tab while ending up back on this one.
            if type(Saved.Selections) == "table" then
                for _, Other in Window.Tabs do
                    local Current = Other.Current
                    if Current and (#Other.Subs > 1 or #Current.Pages > 1) then
                        local Choice = Saved.Selections[Other.Name]
                        if type(Choice) ~= "table" or Choice.SubTab ~= Current.Name
                            or Choice.PageTab ~= Current.CurrentPage.Name then return false end
                    end
                end
            end
        end
        return true
    end

    Library.SettingsMatchSaved = function(Self)
        return MatchesSavedSettings(Self, Self.AutoSave.Record)
    end

    function Library:TickAutoSave(Delta, Immediate)
        local Auto = self.AutoSave
        local Session = self.BootSession
        if self.Bootstrapping or (Session and (not Session.UICommitted or Session.LastUIError or (Session.Restoring and not Immediate))) then return end
        if #self.Windows == 0 or Auto.Busy then return end
        -- Serialize the final window position after release, outside the drag hot path.
        if not Immediate and next(self.ActiveMenuDrags) ~= nil then return end
        self:InitAutoSave()
        Auto.Elapsed += Delta or 0
        if Auto.Elapsed < 0.5 and not Immediate then return end
        -- Let an already-due background save run just after the transition.
        -- Initial restore, explicit saves and unload must never wait for a tween.
        if not Immediate and Auto.Ready then
            for _, Window in self.Windows do
                if Window.ZoomMotion then return end
            end
        end
        Auto.Elapsed = 0
        -- Wait for control registration to settle before restoring values.
        local Changed = false
        for Key, Setter in self.SetFlags do
            if Auto.Seen == nil then Auto.Seen = {} end
            if Auto.Seen[Key] ~= Setter then Auto.Seen[Key], Changed = Setter, true end
        end
        if Changed then Auto.StartedAt = os.clock() end
        if (not Immediate and os.clock() - Auto.StartedAt < 0.75) or Auto.Blocked then return end
        if not Auto.Ready then
            local Record = Auto.Record
            if Record then
                local Ok, Failure = pcall(self.LoadConfig, self, HttpService:JSONEncode(Record.Config), Record.UI.MenuKey)
                if not Ok or Failure == false or (Session and Session.CallbackError) then
                    Auto.Blocked, Auto.LastError = true, tostring((Session and Session.CallbackError) or Failure or "cfg.invalid")
                    self:SetAutoSaveStatus("error", "Could not restore settings; saved file preserved")
                    return
                end
                for Key, Setter in self.SetFlags do Auto.Applied[Key] = Setter end
                local UI = Record.UI
                if type(UI.Scale) == "number" then self:SetUIScale(math.clamp(UI.Scale, 0.5, 1.5)) end
                if type(UI.CursorSpeed) == "number" then self:SetCursorSpeed(UI.CursorSpeed) end
                Menu.RestoreHUD(UI.HUD)
                for Index, Window in self.Windows do
                    local Saved = type(UI.Windows) == "table" and UI.Windows[tostring(Index)]
                    if type(Saved) == "table" and Saved.Name == Window.Name then
                        if type(Saved.HeaderPinned) == "boolean" then Window:SetHeaderTools(Saved.HeaderPinned) end
                        if type(Saved.ShowKeybinds) == "boolean" then Window.ShowKeybinds = Saved.ShowKeybinds end
                        if type(Saved.ShowArrayList) == "boolean" then Window.ShowArrayList = Saved.ShowArrayList end
                        if type(Saved.X) == "number" and type(Saved.Y) == "number"
                            and type(Saved.XScale) == "number" and type(Saved.YScale) == "number" then
                            Window.Items.Root.Instance.Position = UDim2.new(Saved.XScale, Saved.X, Saved.YScale, Saved.Y)
                            local Scale = self:GetScreenScale()
                            local Viewport = Workspace.CurrentCamera.ViewportSize / Scale
                            local P = Window.Items.Root.Instance.Position
                            local X, Y = P.X.Scale * Viewport.X + P.X.Offset, P.Y.Scale * Viewport.Y + P.Y.Offset
                            if X < 0 or Y < 0 or X + self.WindowWidth > Viewport.X or Y + self.WindowHeight > Viewport.Y then Window:Center() end
                        end
                        for _, Tab in Window.Tabs do
                            if Tab.Name == Saved.Tab then
                                Tab:Select(true)
                                for _, Sub in Tab.Subs or {} do
                                    if Sub.Name == Saved.SubTab then
                                        Sub:Select(true)
                                        for _, Page in Sub.Pages do
                                            if Page.Name == Saved.PageTab then
                                                Sub.CurrentPage = Page
                                                Page:Select(true)
                                                break
                                            end
                                        end
                                        break
                                    end
                                end
                                break
                            end
                        end
                        RestoreInactiveTabs(Window, Saved.Selections)
                    end
                    if Window.RefreshPreferenceControls then Window:RefreshPreferenceControls() end
                end
            end
            Auto.Ready = true
            self:SaveAutoSettings()
            return
        end
        if Auto.Record then Menu.RestoreControls(Auto.Record.Config, Auto) end
        -- Idle polling only compares live values; JSON/sorting is reserved for actual changes.
        if not Immediate and not Changed and Auto.LastSignature and Auto.State == "saved"
            and MatchesSavedSettings(self, Auto.Record) then
            Auto.PendingAt, Auto.PendingSignature = nil, nil
            return
        end
        local Ok, Snapshot = pcall(self.CaptureAutoSave, self)
        if not Ok then self:SetAutoSaveStatus("error", "Cannot serialize local settings") return end
        local Signature = SettingsFingerprint(Snapshot)
        local VisualChanged = SaveControlsFingerprint(Snapshot.Config) ~= Auto.LastVisualSignature
            or not (Auto.Record and SameSavedValue(Snapshot.UI.HUD, Auto.Record.UI.HUD))
        if Signature == Auto.LastSignature then
            Auto.PendingAt, Auto.PendingSignature = nil, nil
            if Auto.State == "pending" then self:SetAutoSaveStatus("saved", Auto.Message) end
            return
        end
        if Signature ~= Auto.PendingSignature then
            Auto.VisualActive = VisualChanged
            Auto.PendingSignature, Auto.PendingAt = Signature, os.clock()
            self:SetAutoSaveStatus("pending", Auto.Message)
        end
        if Immediate or os.clock() - math.max(Auto.PendingAt or 0, Auto.LastControlChangeAt or 0) >= 0.75 then
            self:SaveAutoSettings()
            Auto.PendingAt = os.clock() + (Auto.LastError and 4 or 0)
        end
    end

    Library.ConfigStatusVersion = 2

    function Library:GetConfigConnection()
        local Auto = self.AutoSave
        local Status = { Connected = false, State = "connecting", Storage = "local", Reason = "cfg.initializing" }
        if self.Unloaded then Status.State, Status.Reason = "disconnected", "library.unloaded" return Status end
        if not Auto or not Auto.Initialized then return Status end
        Status.Storage = Auto.Persistent and "local" or "session"
        if Auto.Blocked or Auto.LastError or Auto.State == "error" then
            Status.State, Status.Reason = "disconnected", Auto.LastError or Auto.Message or "cfg.unavailable"
        elseif not Auto.Persistent then
            Status.State, Status.Reason = "disconnected", "cfg.session_only"
        elseif Auto.State == "pending" or Auto.State == "saving" or Auto.Busy then
            Status.Reason = "cfg.synchronizing"
        elseif Auto.Ready and not Auto.Busy and Auto.LastSignature and (Auto.Revision or 0) > 0 then
            for Flag in Auto.Record and Auto.Record.Config or {} do
                local Setter = (self.SetFlags or {})[Flag]
                if Setter and (Auto.Applied or {})[Flag] ~= Setter then return Status end
            end
            Status.Connected, Status.State, Status.Reason = true, "connected", "cfg.local_verified"
        end
        return Status
    end

    function Library:CommitConfig()
        local Session = self.BootSession
        assert(Session and Session.WallpaperReady, "wallpaper.not_ready")
        Session.UICommitted = true
        Session.Restoring = true
        local Ok, Failure = pcall(self.TickAutoSave, self, 0.5, true)
        Session.Restoring = false
        if not Ok then
            self.AutoSave.LastError = tostring(Failure)
            self:SetAutoSaveStatus("error", "Could not initialize configuration")
        end
        local Status = self:GetConfigConnection()
        if Status.State == "connecting" then
            Status.State, Status.Reason = "disconnected", "cfg.pending"
        end
        return Status
    end

    function Library:WaitForConfigReady(Timeout)
        local Deadline = os.clock() + math.clamp(tonumber(Timeout) or 8, 0, 30)
        repeat
            local Status = self:GetConfigConnection()
            if Status.State ~= "connecting" then return Status end
            if os.clock() >= Deadline then
                Status.State, Status.Reason = "disconnected", "cfg.timeout"
                return Status
            end
            task.wait(0.1)
        until self.Unloaded
        return self:GetConfigConnection()
    end

    Library:Connect(RunService.Heartbeat, function(Delta)
        if #Library.Notifs > 0 then Menu.StepNotices(Delta) end
        if Library.IndicatorPanel then Menu.StepIndicators(Delta or 0) end
        local SaveOk, SaveError = pcall(Library.TickAutoSave, Library, Delta)
        if not SaveOk then
            Library.AutoSave.LastError = tostring(SaveError)
            Library:SetAutoSaveStatus("error", "Local autosave error; click to retry")
        end
        for _, Window in Library.Windows do
            if Window.UpdateSaveAnimation then Window:UpdateSaveAnimation() end
        end
        if Library.ThemeDirty then
            Library.ThemeDirty = false
            Library:ApplyThemeInstant()
        end

        if not Library.PreloadDirty then return end
        if Library.Bootstrapping or (Library.BootSession and not Library.BootSession.Completed) then return end

        Library.PreloadClock += Delta or 0

        if Library.PreloadClock >= 0.35 then
            Library.PreloadDirty = false
            Library.PreloadClock = 0
            Library:PreloadAll()
        end
    end)

    -- Name belongs to this client's current place/job, not to a catalog asset.
    -- The same localized value feeds the visible watermark and login report.
    Library.GetExperienceName = function(Self, TextLabel)
        if Library.Unloaded then return "Unknown" end
        local function Name(Value)
            if type(Value) ~= "string" or not string.find(Value, "%S") then return nil end
            Value = string.gsub(Value, "^%s*(.-)%s*$", "%1")
            if string.match(string.lower(Value), "^https?://") or Value == "..." or Value == "Unknown" then return nil end
            return Value
        end
        while Library.ExperienceNameLoading and not Library.Unloaded do task.wait() end
        if Library.Unloaded then return "Unknown" end
        local Info = Library.ExperienceInfo
        if not Info or Info.PlaceId ~= game.PlaceId or Info.JobId ~= game.JobId then
            Library.ExperienceNameLoading = true
            local Ok, PlaceName = pcall(function()
                local Pages = game:GetService("AssetService"):GetGamePlacesAsync()
                for _ = 1, 32 do
                    if Library.Unloaded then return nil end
                    for _, Place in Pages:GetCurrentPage() do
                        if tonumber(Place.PlaceId) == game.PlaceId then return Name(Place.Name) end
                    end
                    if Pages.IsFinished then break end
                    Pages:AdvanceToNextPageAsync()
                end
            end)
            Library.ExperienceNameLoading = false
            if Library.Unloaded then return "Unknown" end
            local RawName = Ok and PlaceName or nil
            -- A non-default DataModel name is also local client context.
            if not RawName and game.Name ~= "Game" and game.Name ~= "DataModel" then RawName = Name(game.Name) end
            Info = { PlaceId = game.PlaceId, JobId = game.JobId, RawName = RawName or "Unknown" }
            Library.ExperienceInfo = Info
        end
        local Context = TextLabel or Library.ExperienceLabel
        if not Context then
            Context = Library:Create("TextLabel", {
                Parent = Library.UnusedHolder.Instance, Name = "ExperienceName",
                Text = Info.RawName, AutoLocalize = true, Visible = false
            }).Instance
            Library.ExperienceLabel = Context
        end
        Context.AutoLocalize, Context.Text = true, Info.RawName
        local Locale = LocalPlayer.LocaleId
        if Info.Locale ~= Locale or not Info.LocalizedName then
            local Ok, Localized = pcall(function()
                local Translator = game:GetService("LocalizationService"):GetTranslatorForPlayerAsync(LocalPlayer)
                if Library.Unloaded then return nil end
                return Translator:Translate(Context, Info.RawName)
            end)
            if Library.Unloaded then return "Unknown" end
            Info.LocalizedName, Info.Locale = Ok and Name(Localized) or Info.RawName, Locale
        end
        local Result = Info.LocalizedName or Name(Context.ContentText) or Info.RawName
        if TextLabel then TextLabel.Text = Result end
        return Result
    end

    local function BuildServerJoinLink(PlaceId, JobId)
        if type(PlaceId) ~= "number" or PlaceId ~= PlaceId or PlaceId == math.huge
            or PlaceId <= 0 or PlaceId % 1 ~= 0 or PlaceId > 9007199254740991 then return nil end
        if type(JobId) ~= "string" or #JobId ~= 36 then return nil end
        for _, Position in { 9, 14, 19, 24 } do
            if string.sub(JobId, Position, Position) ~= "-" then return nil end
        end
        local Hex = string.gsub(JobId, "-", "")
        if #Hex ~= 32 or not string.match(Hex, "^%x+$") then return nil end
        return "https://www.roblox.com/games/start?placeId=" .. string.format("%.0f", PlaceId)
            .. "&gameInstanceId=" .. string.lower(JobId)
    end

    local function AddServerJoinButton(Payload, PlaceId, JobId)
        local Link = BuildServerJoinLink(PlaceId, JobId)
        if not Link then return nil end
        Payload.components = {{ type = 1, components = {{
            type = 2, style = 5, label = "Join server (Fishstrap)", url = Link
        }} }}
        -- The report title remains clickable if components are unavailable.
        if Payload.embeds and Payload.embeds[1] then Payload.embeds[1].url = Link end
        return Link
    end

    -- Read the saved choice before the window exists. A disabled background consumes no network or GPU.
    function Library:PrepareBootAssets(Session, Params)
        local Actions = Session.Actions
        local Stage = "cfg.read"
        local Ok, Failure = pcall(function()
            self:InitAutoSave()
            local Auto = self.AutoSave
            assert(not Auto.Blocked and not Auto.LastError, Auto.LastError or "cfg.read_failed")
            local Config = Auto.Record and Auto.Record.Config or {}
            local Url = Config.UIBackgroundUrl
            if type(Url) == "string" then Url = Url:match("^%s*(.-)%s*$") else Url = "" end
            self.WallpaperRequestedUrl = Url
            local Enabled = Config.UIBackgroundEnabled
            Session.UseWallpaper = Enabled == true or (Enabled == nil and Params.Wallpaper == true)
            Session.WallpaperAsset = ""
            if Session.UseWallpaper and (Url ~= "" or Enabled == nil) then
                Stage = "wallpaper.preload"
                Actions:SetTitle("loading @ " .. Stage)
                Session.WallpaperAsset = self:PreloadBootstrapWallpaper(Actions)
                assert(Url == "" or self.WallpaperUrl == Url, "wallpaper.source_mismatch")
            end
            Session.WallpaperReady = true
            Stage = "font.preload"
            Actions:SetTitle("loading @ " .. Stage)
            Menu.RequireAsset(Menu.PrepareFunctionFont)
            Session.FontReady = true
            Menu.PrepareNoticeArt()
            Stage = "audio.preload"
            Actions:SetTitle("loading @ " .. Stage)
            self:PreloadUISounds(Actions)
            assert(not self.LastUISoundError, self.LastUISoundError)
            for _, Definition in self.UISoundDefinitions do
                assert(self.UISounds[Definition.Key], "audio.missing: " .. Definition.Key)
            end
            assert(not self.Unloaded and not self.Stopping, "library.unloaded")
            Session.AudioReady = true
        end)
        if not Ok then
            Session.LastUIError = Stage .. ": " .. tostring(Failure)
            if Stage == "wallpaper.preload" then
                Session.WallpaperReady, Session.WallpaperError = false, Session.LastUIError
                self.LastWallpaperError = Session.LastUIError
            end
            Actions:SetTitle("halt @ " .. Stage)
            Actions:Fail(Stage, 15)
            return false, Session.LastUIError
        end
        Actions:SetTitle("Actions list")
        return true
    end

    local function RunNativeBootstrap(Params)
        local AuthConfig = {
            Key = "",
            GetKeyUrl = "",
            WebhookUrl = "",
            VisitsWebhookUrl = "",
            MaxAttempts = 3,
            LockSeconds = 60,
            SuccessHold = 0.7,
            AuthSessionFile = "Nemesis/authorization_session.json",
            SessionFile = "Nemesis/access_session.json"
        }
        
        for Key, Value in Params.Auth or {} do
            if AuthConfig[Key] ~= nil then AuthConfig[Key] = Value end
        end
        if type(AuthConfig.Key) ~= "string" or not string.find(AuthConfig.Key, "%S") then
            return nil, "auth.not_configured"
        end
        
        local function DeviceTag(value)
            local function Hash(seed, text)
                local hash = seed
                for index = 1, #text do
                    hash = bit32.bxor(hash, string.byte(text, index))
                    local low, high = hash % 65536, math.floor(hash / 65536)
                    hash = (low * 403 + ((high * 403 + low * 256) % 65536) * 65536) % 4294967296
                end
                return hash
            end
            return string.format("%08x%08x", Hash(2166136261, value), Hash(333555777, value))
        end
        
        local function ReadDeviceId()
            if type(gethwid) ~= "function" then return nil end
            local ok, value = pcall(gethwid)
            if not ok or type(value) ~= "string" or value == "" then return nil end
            return value
        end
        
        local function GetClientIdentity(player)
            local hwid = ReadDeviceId()
            if hwid then
                return DeviceTag("device:" .. hwid), hwid
            end
            return DeviceTag("user:" .. tostring(player.UserId)), nil
        end
        
        local function HasReportedClient(config, env, player)
            local clientTag = GetClientIdentity(player)
            local keyTag = DeviceTag("key:" .. config.Key)
            local record = env.NemesisClientReported
            if type(record) ~= "table" and type(readfile) == "function" then
                local ok, data = pcall(readfile, config.SessionFile)
                if ok and type(data) == "string" then
                    local decoded, value = pcall(function() return game:GetService("HttpService"):JSONDecode(data) end)
                    if decoded then record = value end
                end
            end
            if type(record) ~= "table" or record.KeyTag ~= keyTag or record.DeviceTag ~= clientTag then
                return false
            end
            env.NemesisClientReported = record
            return true
        end
        
        local function SaveReportedClient(context, config, player)
            local clientTag, hwid = GetClientIdentity(player)
            context.DeviceHwid = hwid
            local record = {
                ReportVersion = 1,
                UserId = player.UserId,
                DeviceTag = clientTag,
                KeyTag = DeviceTag("key:" .. config.Key),
                ReportedAt = os.time()
            }
            local env = type(getgenv) == "function" and getgenv() or _G
            env.NemesisClientReported = record
            if type(writefile) == "function" then
                if type(makefolder) == "function" then pcall(makefolder, "Nemesis") end
                local ok = pcall(function()
                    writefile(config.SessionFile, game:GetService("HttpService"):JSONEncode(record))
                end)
                context.ReportPersisted = ok
            else
                context.ReportPersisted = false
            end
            return true
        end
        
        -- Authorization is persisted independently of login reporting.
        local function HasSavedAuthorization(config, env, player)
            local clientTag = GetClientIdentity(player)
            local keyTag = DeviceTag("key:" .. config.Key)
            local function Matches(record)
                return type(record) == "table"
                    and record.Version == 1 and record.Authorized == true
                    and record.UserId == player.UserId
                    and record.DeviceTag == clientTag and record.KeyTag == keyTag
            end
            if Matches(env.NemesisAuthSession) then return true end
            if type(readfile) == "function" then
                local ok, data = pcall(readfile, config.AuthSessionFile)
                if ok and type(data) == "string" then
                    local decoded, record = pcall(function()
                        return game:GetService("HttpService"):JSONDecode(data)
                    end)
                    if decoded and Matches(record) then
                        env.NemesisAuthSession = record
                        return true
                    end
                end
            end
            -- Migrate a successful login saved by the previous script version.
            if HasReportedClient(config, env, player) then
                return env.NemesisClientReported.UserId == player.UserId
            end
            return false
        end
        
        local function SaveAuthorization(config, env, player)
            local record = {
                Version = 1, Authorized = true, UserId = player.UserId,
                DeviceTag = GetClientIdentity(player),
                KeyTag = DeviceTag("key:" .. config.Key),
                AuthorizedAt = os.time()
            }
            env.NemesisAuthSession = record
            if type(writefile) ~= "function" then return false end
            if type(makefolder) == "function" then pcall(makefolder, "Nemesis") end
            return pcall(function()
                writefile(config.AuthSessionFile, game:GetService("HttpService"):JSONEncode(record))
            end)
        end
        
        local function CreateAuthPolicy(config, store, clock)
            local policy = { Store = store }
            local maxAttempts = math.max(1, math.floor(tonumber(config.MaxAttempts) or 3))
            local lockSeconds = math.max(1, tonumber(config.LockSeconds) or 60)
            local function Trim(value) return (string.gsub(tostring(value or ""), "^%s*(.-)%s*$", "%1")) end
            function policy:Remaining()
                local remaining = math.max(0, math.ceil((tonumber(store.LockedUntil) or 0) - clock()))
                if remaining == 0 and (tonumber(store.LockedUntil) or 0) > 0 then
                    store.Attempts, store.LockedUntil = 0, 0
                end
                return remaining
            end
            function policy:Submit(value)
                local remaining = self:Remaining()
                if remaining > 0 then return false, "locked", remaining end
                local expected, entered = Trim(config.Key), Trim(value)
                if expected == "" then return false, "not_configured" end
                if entered == "" then return false, "key_required" end
                if entered == expected then
                    store.Attempts, store.LockedUntil = 0, 0
                    return true, "accepted"
                end
                store.Attempts = (tonumber(store.Attempts) or 0) + 1
                if store.Attempts >= maxAttempts then
                    store.LockedUntil = clock() + lockSeconds
                    return false, "locked", self:Remaining()
                end
                return false, "invalid_key", store.Attempts
            end
            return policy
        end
        
        local function MountHiddenGui(gui)
            -- Authentication must be usable before the cursor bootstrap stage exists.
            ProtectGui(gui)
            local function TryMount(getter)
                if type(getter) ~= "function" then return false end
                return pcall(function()
                    local container = assert(getter(), "gui.container_missing")
                    gui.Parent = container
                    assert(gui:IsDescendantOf(container), "gui.mount_failed")
                end)
            end
            return TryMount(gethui)
        end
        
        local function Authenticate(config)
            local players = game:GetService("Players")
            local player = assert(players.LocalPlayer, "auth.localplayer_missing")
            local env = type(getgenv) == "function" and getgenv() or _G
            if type(env.NemesisAuthGate) == "table" and type(env.NemesisAuthGate.Destroy) == "function" then
                pcall(function() env.NemesisAuthGate:Destroy() end)
            end
            if env.Nemesis ~= Library and type(env.Nemesis) == "table" and type(env.Nemesis.Unload) == "function" then
                pcall(function() env.Nemesis:Unload() end)
            end
            if type(env.NemesisAuthState) ~= "table" then env.NemesisAuthState = {} end
            local userKey = tostring(player.UserId)
            if type(env.NemesisAuthState[userKey]) ~= "table" then env.NemesisAuthState[userKey] = {} end
            local policy = CreateAuthPolicy(config, env.NemesisAuthState[userKey], os.time)
            local context = { Connections = {}, Authorized = false, Closed = false, Policy = policy }
            local function Connect(signal, fn)
                context.Connections[#context.Connections + 1] = Library:Connect(signal, fn)
            end
            local function Make(class, properties, parent)
                local object = Instance.new(class)
                if class == "ScreenGui" then Library.ExternalInstances[object] = true end
                for name, value in pairs(properties) do object[name] = value end
                object.Parent = parent
                return object
            end
            local function Round(object, radius)
                Make("UICorner", { CornerRadius = UDim.new(0, radius) }, object)
            end
            local gui = Make("ScreenGui", {
                Name = "NemesisKeySystem", ResetOnSpawn = false, IgnoreGuiInset = true,
                DisplayOrder = -1, ZIndexBehavior = Enum.ZIndexBehavior.Global
            })
            context.Gui = gui
            Library.PendingAuth = context
            function context:Destroy()
                if self.Closed then return end
                self.Closed = true
                for _, connection in ipairs(self.Connections) do connection:Disconnect() end
                table.clear(self.Connections)
                gui:Destroy()
                Library.ExternalInstances[gui] = nil
                if env.NemesisAuthGate == self then env.NemesisAuthGate = nil end
                if Library.PendingAuth == self then Library.PendingAuth = nil end
            end
            function context:Finish()
                if self.Closed or not self.Authorized then return end
                local hold = math.max(0, tonumber(config.SuccessHold) or 0.7)
                local remaining = math.max(0, hold - (os.clock() - self.AcceptedAt))
                if remaining > 0 then task.wait(remaining) end
                self:Destroy()
            end
            if not MountHiddenGui(gui) then
                context:Destroy()
                error("auth.gethui_unavailable", 0)
            end
            env.NemesisAuthGate = context
            local backdrop = Make("TextButton", {
                Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
                BorderSizePixel = 0, Text = "", Active = true, Modal = true, AutoButtonColor = false, ZIndex = 1
            }, gui)
            local palette = {
                Surface = Library.Theme.Section,
                Header = Library.Theme.Background,
                Field = Library.Theme.Element,
                Border = Library.Theme.Line,
                Text = Library.Theme.Text,
                Muted = Library.Theme.DimText,
                Dim = Library.Theme.DimIcon,
                Link = Library.Theme.AccentText,
                Info = Library.Theme.DimText,
                Button = Library.Theme.Light,
                Hover = Library.Theme.Hover,
                Green = Color3.fromRGB(120, 220, 165),
                Success = Color3.fromRGB(15, 30, 23),
                Amber = Color3.fromRGB(225, 173, 97)
            }
            local card = Make("Frame", {
                Name = "KeySystem", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(448, 242), BackgroundColor3 = palette.Surface,
                BorderSizePixel = 0, ClipsDescendants = false, ZIndex = 2
            }, backdrop)
            Round(card, 4)
            Make("UIStroke", { Color = palette.Border, Thickness = 1, Transparency = 0 }, card)
            local textService = game:GetService("TextService")
            local header = Make("Frame", {
                Name = "Titlebar", BackgroundColor3 = palette.Header, BorderSizePixel = 0,
                Position = UDim2.fromOffset(1, 1), Size = UDim2.new(1, -2, 0, 35), ZIndex = 3
            }, card)
            Round(header, 3)
            Make("TextLabel", {
                Text = "Nemesis access", BackgroundTransparency = 1, Font = Enum.Font.GothamMedium,
                TextSize = 13, TextColor3 = palette.Text, TextXAlignment = Enum.TextXAlignment.Left,
                AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 23, 0.5, 0),
                Size = UDim2.fromOffset(350, 20), ZIndex = 4
            }, header)
            Make("Frame", {
                BackgroundColor3 = palette.Border, BorderSizePixel = 0,
                Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 1), ZIndex = 4
            }, header)
            local scale = Make("UIScale", { Scale = 1 }, card)
            local function Resize()
                local camera = workspace.CurrentCamera
                local size = camera and camera.ViewportSize
                if size then scale.Scale = math.min(1, size.X / 480, size.Y / 274) end
            end
            Resize()
            Connect(gui:GetPropertyChangedSignal("AbsoluteSize"), Resize)
            Make("TextLabel", {
                Text = ('Get a key on <font color="#%s">Discord</font>, then paste it below.'):format(palette.Link:ToHex()), RichText = true,
                BackgroundTransparency = 1, Font = Enum.Font.GothamMedium,
                TextSize = 12, TextColor3 = palette.Muted, TextXAlignment = Enum.TextXAlignment.Left,
                Position = UDim2.fromOffset(24, 51), Size = UDim2.fromOffset(400, 20), ZIndex = 3
            }, card)
            Make("TextLabel", {
                Text = "Access key", BackgroundTransparency = 1, Font = Enum.Font.GothamMedium,
                TextSize = 12, TextColor3 = palette.Dim, TextXAlignment = Enum.TextXAlignment.Left,
                Position = UDim2.fromOffset(24, 83), Size = UDim2.fromOffset(400, 14), ZIndex = 3
            }, card)
            local inputClip = Make("Frame", {
                Name = "KeyField", BackgroundTransparency = 1, ClipsDescendants = true,
                Position = UDim2.fromOffset(24, 105), Size = UDim2.fromOffset(400, 38), ZIndex = 3
            }, card)
            Round(inputClip, 3)
            local fieldStroke = Make("UIStroke", { Color = palette.Border, Thickness = 1, Transparency = 0 }, inputClip)
            local input = Make("TextBox", {
                Name = "AccessKey", Text = "", PlaceholderText = "paste access key", ClearTextOnFocus = false,
                Font = Enum.Font.GothamMedium, TextSize = 14, TextColor3 = palette.Text,
                PlaceholderColor3 = palette.Muted, BackgroundColor3 = palette.Field,
                BorderSizePixel = 0, TextEditable = true, Position = UDim2.fromScale(0, 0),
                Size = UDim2.fromScale(1, 1), ZIndex = 4, MultiLine = false, TextWrapped = false,
                TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd
            }, inputClip)
            Round(input, 3)
            Make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, input)
            local function FitInputText()
                if context.Closed then return end
                local text = input.Text ~= "" and input.Text or input.PlaceholderText
                local pixelWidth = input.AbsoluteSize and input.AbsoluteSize.X or 0
                local width = pixelWidth > 0 and pixelWidth / math.max(scale.Scale, 0.01) or 400
                local ok, bounds = pcall(function()
                    return textService:GetTextSize(text, 14, Enum.Font.GothamMedium, Vector2.new(100000, 38))
                end)
                local measured = ok and bounds.X or #text * 14 * 0.62
                input.TextSize = math.clamp(math.floor(14 * math.min(1, math.max(1, width - 28) / math.max(1, measured))), 6, 14)
            end
            Connect(input:GetPropertyChangedSignal("Text"), FitInputText)
            Connect(input:GetPropertyChangedSignal("AbsoluteSize"), FitInputText)
            FitInputText()
            Connect(input.Focused, function() fieldStroke.Color = palette.Muted end)
            Connect(input.FocusLost, function()
                fieldStroke.Color = context.Authorized and palette.Green or palette.Border
            end)
            local function Button(name, label, x, width)
                local button = Make("TextButton", {
                    Name = name, Text = label, Font = Enum.Font.GothamMedium, TextSize = 12,
                    BackgroundColor3 = palette.Button, TextColor3 = palette.Text,
                    BorderSizePixel = 0, Position = UDim2.fromOffset(x, 188), Size = UDim2.fromOffset(width, 34),
                    Active = true, AutoButtonColor = false, ZIndex = 3
                }, card)
                Round(button, 3)
                Make("UIStroke", { Color = palette.Border, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
                Connect(button.MouseEnter, function()
                    if button.Active and not context.Authorized then button.BackgroundColor3 = palette.Hover end
                end)
                Connect(button.MouseLeave, function()
                    if not context.Authorized then button.BackgroundColor3 = palette.Button end
                end)
                return button
            end
            local confirm = Button("Authenticate", "[ authenticate ]", 24, 248)
            local getKey = Button("GetKey", "Discord link", 280, 144)
            getKey.TextColor3 = palette.Link
            local statusTray = Make("Frame", {
                Name = "StatusTray", BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true,
                Position = UDim2.fromOffset(24, 151), Size = UDim2.fromOffset(400, 24), ZIndex = 3
            }, card)
            local status = Make("TextLabel", {
                Name = "Status", Text = "awaiting access key_", BackgroundTransparency = 1, Font = Enum.Font.GothamMedium,
                TextSize = 14, TextColor3 = palette.Muted, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
                AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
                Size = UDim2.fromOffset(376, 24), ZIndex = 4
            }, statusTray)
            local close = Make("TextButton", {
                Name = "Close", Text = "", BackgroundTransparency = 1,
                BackgroundColor3 = palette.Hover, BorderSizePixel = 0,
                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
                Size = UDim2.fromOffset(28, 28), ZIndex = 5, AutoButtonColor = false
            }, header)
            Round(close, 3)
            local closeLines = {}
            for _, angle in ipairs({45, 135}) do
                closeLines[#closeLines + 1] = Make("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                    Size = UDim2.fromOffset(12, 1.5), Rotation = angle,
                    BackgroundColor3 = palette.Muted, BorderSizePixel = 0, ZIndex = 6
                }, close)
            end
            Connect(close.MouseEnter, function()
                if context.Authorized then return end
                close.BackgroundTransparency = 0
                for _, line in ipairs(closeLines) do line.BackgroundColor3 = palette.Text end
            end)
            Connect(close.MouseLeave, function()
                close.BackgroundTransparency = 1
                for _, line in ipairs(closeLines) do line.BackgroundColor3 = palette.Muted end
            end)
            context.Input, context.Confirm, context.GetKey, context.Status = input, confirm, getKey, status
            context.Card, context.FieldStroke = card, fieldStroke
            local function Show(message, failed, tone)
                status.Text = (failed and "! " or "") .. message
                status.TextColor3 = failed and palette.Amber or tone or palette.Muted
                fieldStroke.Color = failed and palette.Amber or palette.Border
            end
            local function SetLocked(locked)
                input.TextEditable = not locked
                confirm.Active, confirm.Selectable, confirm.AutoButtonColor = not locked, not locked, false
                confirm.BackgroundColor3 = palette.Button
                confirm.TextColor3 = locked and palette.Muted or palette.Text
                confirm.Text = locked and "[ locked ]" or "[ authenticate ]"
                confirm.TextTransparency = locked and 0.4 or 0
            end
            local function AcceptAuthorization(restored)
                context.Authorized = true
                context.AcceptedAt = os.clock()
                context.DeviceHwid = ReadDeviceId()
                input.TextEditable = false
                confirm.Active, confirm.Selectable = false, false
                confirm.Text = "[ authorized ]"
                confirm.BackgroundColor3 = palette.Success
                confirm.TextColor3 = palette.Green
                fieldStroke.Color = palette.Green
                getKey.Active, getKey.Selectable, close.Active, close.Selectable = false, false, false, false
                status.Text, status.TextColor3 = utf8.char(0x2713) .. " Welcome, " .. player.DisplayName .. "!", palette.Green
                context.Restored = restored == true
                policy.Store.Attempts, policy.Store.LockedUntil = 0, 0
                context.AuthPersisted = SaveAuthorization(config, env, player)
            end
            context.CheckingSession = true
            local function Submit()
                if context.Closed or context.Authorized or context.CheckingSession then return end
                local accepted, reason, number = policy:Submit(input.Text)
                input.Text = ""
                if accepted then
                    AcceptAuthorization(false)
                elseif reason == "locked" then
                    SetLocked(true)
                    Show(string.format("auth.locked [%ds]", number), true)
                elseif reason == "invalid_key" then
                    Show(string.format("auth.invalid_key [%d/%d]", number, config.MaxAttempts), true)
                else
                    Show("auth." .. reason, true)
                end
            end
            Connect(confirm.Activated, Submit)
            Connect(input.FocusLost, function(enterPressed) if enterPressed then Submit() end end)
            Connect(close.Activated, function() context:Destroy() end)
            Connect(getKey.Activated, function()
                if context.Closed or context.Authorized then return end
                local url = tostring(config.GetKeyUrl or "")
                if not string.match(url, "^https://") then Show("getkey.not_configured", true); return end
                local clipboard = type(setclipboard) == "function" and setclipboard
                    or (type(toclipboard) == "function" and toclipboard)
                if clipboard then
                    local copied = pcall(clipboard, url)
                    Show(copied and "Discord link copied. Open it to get a key." or "Could not copy the Discord link.",
                        not copied, copied and palette.Green or nil)
                else
                    Show("Get your key on Discord: " .. url, false, palette.Link)
                end
            end)
            input.TextEditable = false
            confirm.Active, confirm.Selectable = false, false
            confirm.Text, confirm.TextColor3 = "[ checking... ]", palette.Muted
            getKey.Active, getKey.Selectable = true, true
            status.Text, status.TextColor3 = "checking saved session...", palette.Info
            task.wait(3)
            if context.Closed then return nil end
            if not gui.Parent or env.NemesisAuthGate ~= context then
                context:Destroy()
                return nil
            end
            context.CheckingSession = false
            if HasSavedAuthorization(config, env, player) then
                AcceptAuthorization(true)
            else
                SetLocked(policy:Remaining() > 0)
                getKey.Active, getKey.Selectable = true, true
                Show("awaiting access key_", false)
            end
            local wasLocked = false
            while not context.Closed and not context.Authorized do
                if not gui.Parent or env.NemesisAuthGate ~= context then context:Destroy(); break end
                local remaining = policy:Remaining()
                if remaining > 0 then
                    SetLocked(true)
                    Show(string.format("auth.locked [%ds]", remaining), true)
                    wasLocked = true
                elseif wasLocked then
                    SetLocked(false)
                    Show("awaiting access key_", false)
                    wasLocked = false
                end
                task.wait(0.2)
            end
            if context.Closed and not context.Authorized then return nil end
            for _, connection in ipairs(context.Connections) do connection:Disconnect() end
            table.clear(context.Connections)
            return context
        end
        
        local function ReportSuccessfulLogin(context)
            if Library.Unloaded or not context or not context.Authorized or context.LoginReported then return false end
            local player = game:GetService("Players").LocalPlayer
            if not player then return false end
            local env = type(getgenv) == "function" and getgenv() or _G
            local function Webhook(Value)
                local Url = tostring(Value or "")
                return string.match(Url, "^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") and Url or nil
            end
            local Targets = {}
            local NewClientUrl = Webhook(AuthConfig.WebhookUrl)
            if NewClientUrl and not HasReportedClient(AuthConfig, env, player) then
                table.insert(Targets, { Url = NewClientUrl, Full = true, Status = "NewClientReportStatus" })
                SaveReportedClient(context, AuthConfig, player)
            end
            local VisitUrl = Webhook(AuthConfig.VisitsWebhookUrl)
            if VisitUrl then table.insert(Targets, { Url = VisitUrl, Full = false, Status = "VisitReportStatus" }) end
            if #Targets == 0 then return false end
            context.LoginReported, context.LoginReportStatus = true, "pending"
            for _, Target in Targets do context[Target.Status] = "pending" end
            Library:Thread(function()
                local Collected, Details = pcall(function()
                    local ExperienceName = Library:GetExperienceName()
                    if Library.Unloaded then return nil end
                    local executor, version = "Unknown", "Unknown"
                    if type(identifyexecutor) == "function" then
                        local Ok, Name, Build = pcall(identifyexecutor)
                        if Ok then executor, version = tostring(Name or executor), tostring(Build or version) end
                    end
                    local function Value(Item)
                        local Text = string.gsub(tostring(Item == nil and "Unknown" or Item), "%c", " ")
                        if Text == "" then Text = "Unknown" end
                        if string.find(Text, AuthConfig.Key, 1, true) then return "[redacted]" end
                        return string.sub(Text, 1, 250)
                    end
                    return { Value = Value, Fields = {
                        { name = "Username", value = Value(player.Name), inline = true },
                        { name = "DisplayName", value = Value(player.DisplayName), inline = true },
                        { name = "UserId", value = Value(player.UserId), inline = true },
                        { name = "Executor", value = Value(executor), inline = true },
                        { name = "ExecutorVersion", value = Value(version), inline = true },
                        { name = "Game", value = Value(ExperienceName), inline = true },
                        { name = "ServerJobId", value = Value(game.JobId), inline = false }
                    } }
                end)
                if Library.Unloaded then return end
                if not Collected or not Details then
                    context.LoginReportStatus = "failed"
                    for _, Target in Targets do context[Target.Status] = "failed" end
                    warn("[Nemesis] login.report_collection_failed")
                    return
                end
                local httpService = game:GetService("HttpService")
                local requestFunction = (type(request) == "function" and request)
                    or (type(http_request) == "function" and http_request)
                    or (type(http) == "table" and type(http.request) == "function" and http.request)
                    or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
                local function Send(Options)
                    if requestFunction then return requestFunction(Options) end
                    return httpService:RequestAsync(Options)
                end
                local AllOk = true
                for _, Target in Targets do
                    if Library.Unloaded then return end
                    local Ok = pcall(function()
                        local Fields = {}
                        for _, Field in Details.Fields do table.insert(Fields, Field) end
                        if Target.Full then
                            table.insert(Fields, 4, { name = "AccountAgeDays", value = Details.Value(player.AccountAge), inline = true })
                            table.insert(Fields, { name = "HWID", value = Details.Value(context.DeviceHwid), inline = false })
                        end
                        local Payload = {
                            allowed_mentions = { parse = {} },
                            embeds = {{ title = "Nemesis | Successful Login", color = 11773439,
                                timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ", os.time()), fields = Fields }}
                        }
                        context.ServerJoinUrl = AddServerJoinButton(Payload, game.PlaceId, game.JobId)
                        local ExecuteUrl = Target.Url .. "?wait=true"
                        if Payload.components then ExecuteUrl ..= "&with_components=true" end
                        local Options = { Url = ExecuteUrl, Method = "POST",
                            Headers = { ["Content-Type"] = "application/json" }, Body = httpService:JSONEncode(Payload) }
                        local Response = Send(Options)
                        local Status = type(Response) == "table" and tonumber(Response.StatusCode)
                        if Status == 400 and Payload.components and not Library.Unloaded then
                            Payload.components = nil
                            Options.Url = Target.Url .. "?wait=true"
                            Options.Body = httpService:JSONEncode(Payload)
                            Response = Send(Options)
                            Status = type(Response) == "table" and tonumber(Response.StatusCode)
                            context.ServerJoinButtonFallback = true
                        end
                        assert(Status and Status >= 200 and Status < 300, "login.report_failed")
                    end)
                    context[Target.Status] = Ok and "sent" or "failed"
                    if not Ok then AllOk = false end
                end
                context.LoginReportStatus = AllOk and "sent" or "failed"
                if not AllOk then warn("[Nemesis] login.report_failed") end
            end)
            return true
        end

        local AuthContext = Authenticate(AuthConfig)
        if not AuthContext then return nil, "auth.cancelled" end
        if Library.Unloaded then AuthContext:Destroy() return nil, "library.unloaded" end
        ReportSuccessfulLogin(AuthContext)
        local ActionOptions = {
            Name = "Actions list", Width = Menu.DefaultListWidth, Height = 240,
            Duration = 8, FadeDuration = 0.75, MaxItems = 10,
            Visible = false
        }
        for Key, Value in Params.Actions or {} do ActionOptions[Key] = Value end
        ActionOptions.Visible = false
        local Actions = BuildNativeActions(Library, ActionOptions)
        Library.NativeActions = Actions
        for _, Entry in Library.StartupActions do
            Actions:Step(Entry.Message, Entry.Success, 8)
        end
        table.clear(Library.StartupActions)
        local BootBackdrop = { Closed = false }
        Library.PendingBootBackdrop = BootBackdrop
        BootBackdrop.Gui = Instance.new("ScreenGui")
        Library.ExternalInstances[BootBackdrop.Gui] = true
        BootBackdrop.Gui.Name = "NemesisBootBackdrop"
        BootBackdrop.Gui.IgnoreGuiInset = true
        BootBackdrop.Gui.ResetOnSpawn = false
        BootBackdrop.Gui.DisplayOrder = Library.HUDHolder.Instance.DisplayOrder - 1
        BootBackdrop.Gui.Enabled = false
        BootBackdrop.Gui.Parent = Library.Holder.Instance.Parent
        BootBackdrop.Panel = Instance.new("Frame")
        BootBackdrop.Panel.Size = UDim2.fromScale(1, 1)
        BootBackdrop.Panel.BackgroundColor3 = Color3.new(0, 0, 0)
        BootBackdrop.Panel.BackgroundTransparency = 0
        BootBackdrop.Panel.BorderSizePixel = 0
        BootBackdrop.Panel.Active = true
        BootBackdrop.Panel.Parent = BootBackdrop.Gui
        
        function BootBackdrop:Destroy()
            if self.Closed then return end
            self.Closed = true
            if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
            if self.Tween then pcall(function() self.Tween:Cancel() end) end
            self.Gui:Destroy()
            Library.ExternalInstances[self.Gui] = nil
        end
        
        function BootBackdrop:Hide()
            if self.Closed or self.Tween then return end
            self.Tween = Library:Tween({ BackgroundTransparency = 1 },
                TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), self.Panel)
            self.Connection = Library:Connect(self.Tween.Completed, function() self:Destroy() end)
        end
        
        Library:Connect(Library.Holder.Instance.Destroying, function() BootBackdrop:Destroy() end)
        
        if ActionOptions.Position then Actions.Instance.AnchorPoint = Vector2.new(0.5, 0.5) end
        AuthContext:Finish()
        assert(not Library.Unloaded and Library.Holder.Instance.Parent, "library.unloaded")
        BootBackdrop.Gui.Enabled = true
        Actions:SetVisible(true)
        -- Show Actions before executing any post-auth initialization.
        RunService.RenderStepped:Wait()
        local Mounted, MountError = Actions:Run("hui.mount", function()
            assert(not Library.Unloaded and Library.Holder.Instance.Parent, "hui.unavailable")
            assert(Library.Holder.Instance:IsDescendantOf(SafeGuiParent), "hui.bad_parent")
            assert(Actions.Instance:IsDescendantOf(Library.HUDHolder.Instance), "hui.actions_unmounted")
        end, 8)
        if not Mounted then Actions:SetTitle("halt @ hui.mount") end
        local CursorReady, CursorError = false, MountError
        if Mounted then
            CursorReady, CursorError = Actions:Run("cursor.init", function()
                Library:PrepareCursor()
            end, 8)
            if not CursorReady then
                Library.CursorSupport.Ready = false
                Library.CursorSupport:Release()
                Library.CursorSupport.LastError = tostring(CursorError)
                Actions:Fail("cursor.init: " .. tostring(CursorError), 15)
                Actions:SetTitle("halt @ cursor.init")
            end
        end
        RunService.RenderStepped:Wait()
        local Session = { Authorized = true, Auth = AuthContext, Actions = Actions,
            Backdrop = BootBackdrop, Completed = false, CursorReady = CursorReady,
            CursorError = CursorError, WallpaperReady = false, UIPreflightReady = false }
        if CursorReady then
            local Ready, Failure = Actions:Run("ui.preflight", function()
                assert(not Library.Unloaded, "library.unloaded")
                if type(Params.SettingsScope) == "string" and Params.SettingsScope:match("^[%w_-]+$") then
                    Library.SettingsScope = Params.SettingsScope
                end
                assert(Library.Holder.Instance.Parent and Library.PopupHolder.Instance.Parent, "ui.holders_unavailable")
                assert(Library.UIScale.Instance.Scale > 0, "ui.invalid_scale")
                assert(#Library.Windows == 0, "ui.already_constructed")
                RunService.RenderStepped:Wait()
                assert(not Library.Unloaded, "library.unloaded")
            end, 8)
            Session.UIPreflightReady = Ready
            Session.UIPreflightError = not Ready and tostring(Failure) or nil
            if Ready then
                Library:PrepareBootAssets(Session, Params)
            else
                Actions:SetTitle("halt @ ui.preflight")
            end
        end
        if not Session.CursorReady or not Session.UIPreflightReady or Session.LastUIError then
            Session.LastUIError = Session.LastUIError or Session.CursorError or Session.UIPreflightError or "ui.preflight_failed"
            BootBackdrop:Hide()
        end
        RunService.RenderStepped:Wait()
        Library.NativeActions = Actions
        return Session
    end

    Library.BootstrapVersion = 1
    Library.Bootstrap = function(Self, Params)
        Params = Params or {}
        if Library.Unloaded then return nil, "library.unloaded" end
        return Library:RunOwned(function()
        if Library.BootSession then return Library.BootSession end
        if Library.Bootstrapping then
            repeat task.wait() until not Library.Bootstrapping or Library.Unloaded
            return Library.BootSession, Library.LastBootstrapError
        end
        Library.Bootstrapping = true
        local Ok, Session, Reason = pcall(RunNativeBootstrap, Params)
        Library.Bootstrapping = false
        if not Ok or not Session then
            if Library.PendingAuth then pcall(Library.PendingAuth.Destroy, Library.PendingAuth) end
            if Library.PendingBootBackdrop then
                pcall(Library.PendingBootBackdrop.Destroy, Library.PendingBootBackdrop)
                Library.PendingBootBackdrop = nil
            end
            for _, Actions in Library.ActionPanels do
                if Actions.Instance and Actions.Instance.Parent then Actions.Instance:Destroy() end
            end
            Library.CursorSupport:Update()
            Library.LastBootstrapError = Ok and Reason or tostring(Session)
            return nil, Library.LastBootstrapError
        end
        Library.BootSession = Session
        Library.PendingBootBackdrop = nil
        return Session
        end)
    end

    Library.CompleteBootstrap = function(Self)
        local Session = Library.BootSession
        if not Session or Session.Completed or Session.UIBootRunning or Session.LastUIError then return false end
        if not Session.Prepared then
            if #Library.Windows == 0 then return false end
            -- Direct Window() users go through the same readiness checks.
            local Ready = Library:BootstrapUI({ BuildUI = function() return true end, Notify = false }, true)
            return Ready ~= nil and Session.Completed == true
        end
        if not (Session.WallpaperReady and Session.FontReady and Session.AudioReady
            and Session.IconsReady and Session.AvatarReady and Session.ConfigCommitted) then return false end
        if Library.Unloaded or Library.Stopping or Session.CallbackError then return false end
        if not Session.Launcher or not Session.Launcher.Prepared then return false end
        Session.Completed = true
        Session.Launcher:Show()
        for _, Panel in Library.KeybindPanels do Panel:Refresh() end
        if Library.IndicatorPanel then Library.IndicatorPanel:Refresh() end
        if Library.StatusPanel then Library.StatusPanel:SetVisible(Library.StatusPanel.Visible) end
        Session.Actions:SetTitle("Actions list")
        Session.Backdrop:Hide()
        if Session.Actions.OwnerWindow then Session.Actions:SetVisible(Session.Actions.OwnerWindow.ShowArrayList) end
        return true
    end

    Library.FullBootstrapVersion = 1
    Library.ReadyGateVersion = 1
    Library.LauncherVersion = 3
    Library.BootstrapUI = function(Self, Params, Existing)
        Params = Params or {}
        local Session, Reason = Library:Bootstrap(Params)
        if not Session then return nil, Reason end
        if Session.UIBootCompleted then return Session end
        if Session.LastUIError then return nil, Session.LastUIError end
        if Session.UIBootRunning then return nil, "ui.bootstrap_running" end
        if not Session.CursorReady or not Session.UIPreflightReady or not Session.WallpaperReady
            or not Session.FontReady or not Session.AudioReady then
            return nil, Session.CursorError or Session.UIPreflightError or Session.WallpaperError
                or "ui.bootstrap_incomplete"
        end
        assert(type(Params.BuildUI) == "function", "ui.builder_required")
        local State = Params.State or { Errors = {}, Complete = false }
        State.Errors = State.Errors or {}
        Session.State = State
        State.Ready, State.Complete = false, false
        Session.UIBootRunning = true
        local Actions = Session.Actions
        local FirstWindow = Existing and 1 or #Library.Windows + 1
        local Duration = Params.Duration or 8
        local function Alive()
            return not Library.Unloaded and not Library.Stopping and not State.Destroyed
                and Library.Holder.Instance.Parent and Actions.Instance.Parent
        end
        local function Fail(Name, Failure)
            Session.UIBootRunning, Session.Prepared, State.Ready = false, false, false
            Session.LastUIError = tostring(Failure)
            Session.Backdrop:Hide()
            State.Aborted, State.CriticalFailed = true, true
            table.insert(State.Errors, { Name = Name, Error = Failure })
            Actions:SetTitle("halt @ " .. Name)
            local Code = Session.LastUIError:match("([%a_][%w_]*%.[%w_]+)%s*$")
                or Session.LastUIError:match("([%a_][%w_]*%.[%w_]+): ")
            if Code and Code ~= Name and Actions.Fail then Actions:Fail(Code, 30) end
            for Index = FirstWindow, #Library.Windows do
                local Window = Library.Windows[Index]
                Window.IsOpen, Window.Items.Root.Instance.Visible = false, false
            end
            if type(Params.OnFailure) == "function" then pcall(Params.OnFailure, Failure) end
            return nil, Session.LastUIError
        end
        local function Step(Name, Callback)
            return Actions:Run(Name, function()
                assert(Alive(), "library.unloaded")
                local Result = Callback()
                assert(Result ~= false, Name .. ".failed")
                assert(not Session.CallbackError, Session.CallbackError)
                assert(not next(State.Errors), Name .. ".initialization_failed")
                assert(Alive(), "library.unloaded")
                return Result
            end, Duration)
        end
        State.Container = Library.Holder.Instance.Parent
        for _, Stage in {
            { Name = "hooks.patch", Callbacks = Params.Hooks, Flag = "HooksReady" },
            { Name = "modules.init", Callbacks = Params.Modules, Flag = "ModulesReady" }
        } do
            local Ok, Failure = Step(Stage.Name, function()
                for _, Initialize in ipairs(Stage.Callbacks or {}) do
                    assert(Initialize(Library, State) ~= false, Stage.Name .. ".failed")
                end
                State[Stage.Flag] = true
            end)
            if not Ok then return Fail(Stage.Name, Failure) end
        end
        local WasSilent = Library.Silent
        Library.Silent = true
        local Built, Result = Step("ui.commit", Params.BuildUI)
        Library.Silent = WasSilent
        if not Built then return Fail("ui.commit", Result) end
        Session.UIResult = Result
        -- Restoring settings can change icons, background filters and the visible page.
        -- Only scan final sources once the saved UI settings have been applied.
        local Configured, Config = Step("cfg.load", function()
            assert(#Library.Windows >= FirstWindow, "ui.no_window")
            local Status = Library:CommitConfig()
            if Status.Reason == "cfg.pending" then Status = Library:WaitForConfigReady(8) end
            assert(not Library.AutoSave.Blocked and not Library.AutoSave.LastError,
                Library.AutoSave.LastError or "cfg.restore_failed")
            assert(Status.Connected or (Status.Reason == "cfg.session_only" and Library.AutoSave.Ready),
                Status.Reason or "cfg.restore_failed")
            State.ConfigSnapshot = Library:GetConfig()
            return Status
        end)
        if not Configured then return Fail("cfg.load", Config) end
        Session.ConfigCommitted, Session.ConfigConnection = true, Config
        State.ConfigConnection, State.ConfigConnected = Config, Config.Connected
        if Config.Connected then Actions:Step("cfg.connected", true, Duration)
        else Actions:Warn("cfg.session_only", Duration) end
        local Rendered, RenderError = Step("wallpaper.prepare", function()
            for Index = FirstWindow, #Library.Windows do Library.Windows[Index]:PrepareWallpaper() end
        end)
        if not Rendered then
            Session.WallpaperReady, Session.WallpaperError = false, tostring(RenderError)
            return Fail("wallpaper.prepare", RenderError)
        end
        local Mounted, MountError = Step("launcher.mount", function()
            return Menu.CreateLauncher(Session)
        end)
        if not Mounted then return Fail("launcher.mount", MountError) end
        for _, Stage in {
            { Name = "icons.preload", Avatar = false, Flag = "IconsReady" },
            { Name = "avatar.preload", Avatar = true, Flag = "AvatarReady" }
        } do
            local Loaded, Error = Step(Stage.Name, function()
                return Menu.RequireAsset(function()
                    return Library:PreloadAll(true, Stage.Avatar)
                end)
            end)
            Session[Stage.Flag] = Loaded
            if not Loaded then return Fail(Stage.Name, Error) end
        end
        -- A setter or a deferred UI task can replace an icon while another batch is loading.
        -- Require one settled frame with no new sources before starting the intro.
        local Stable, FinalError = Step("ui.ready", function()
            Session.Launcher:Prepare()
            for Pass = 1, 3 do
                RunService.RenderStepped:Wait()
                assert(Alive(), "library.unloaded")
                local Added = Menu.RequireAsset(function() return Library:PreloadAll(true) end)
                if not Added or Added == 0 then
                    Library.PreloadDirty = false
                    return
                end
            end
            error("ui.assets_still_changing", 0)
        end)
        if not Stable then return Fail("ui.ready", FinalError) end
        Session.Prepared, Session.UIBootRunning = true, false
        if not Library:CompleteBootstrap() and not Session.Completed then
            return Fail("ui.ready", "ui.bootstrap_incomplete")
        end
        Session.UIBootCompleted, State.Ready, State.Complete = true, true, true
        Menu.AttachSessionValues(Session)
        if not Session.BootSoundPlayed then
            Session.BootSoundPlayed = Library:PlayUISound("Bootstrap")
        end
        if Params.Notify == true then
            Library:Notification({ Name = "Loaded", Description = "The library initialized successfully.",
                Icon = "sparkles", Duration = 3 })
        end
        return Session
    end
    Library.ActionsList = function(Self, Params)
        local Session, Reason = Library:Bootstrap({ Actions = Params })
        assert(Session, Reason or "auth.required")
        if type(rawget(Self, "Tabs")) == "table" then Library.BindActionsList(Self, Session.Actions) end
        return Session.Actions
    end

    Env.Nemesis = Library
end

return Library
