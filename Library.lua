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
        local Providers = {
            { Name = "gethui", Get = gethui },
            { Name = "getgui", Get = getgui }
        }

        for _, Provider in Providers do
            local SafeProvider = SafeClone(Provider.Get)
            if SafeProvider then
                local Ok, Container = pcall(SafeProvider)
                if Ok and typeof(Container) == "Instance" then
                    return cloneref(Container), Provider.Name
                end
            end
        end

        error("[Nemesis] Strict mode: gethui() or getgui() is required.")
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
                        name = "Regular",
                        weight = Weight,
                        style = Style,
                        assetId = getcustomasset(FontPath)
                    }
                }
            }

            writefile(JsonPath, HttpService:JSONEncode(FontData))

            local Asset = getcustomasset(JsonPath)
            return Font.new(Asset, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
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

    local function ApplyIcon(Object, Icon)
        if not Icon then return end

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
    Library.WindowLayout = { RailWidth = 208, Inset = 16, ColumnWidth = 320, ColumnGap = 12 }
    -- Fit both cards and equal outer margins in menu units; UIScale scales all together.
    Library.WindowWidth = Library.WindowLayout.RailWidth + Library.WindowLayout.Inset * 2
        + Library.WindowLayout.ColumnWidth * 2 + Library.WindowLayout.ColumnGap
    Library.WindowHeight = 560
    local RailMetrics = { IconCenter = 26, IconBarX = 6, NavStart = 56, NavInset = 10, NavBarX = 6 }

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
    Library.SetFlags = { }
    Library.Connections = { }
    Library.Threads = { }
    Library.RenderBindings = { }
    Library.LifecycleVersion = 1
    Library.MediaVersion = 7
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
        Signals = setmetatable({}, { __mode = "k" }),
        Pressed = {}, Hovered = setmetatable({}, { __mode = "k" })
    }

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
            local Entry = { Events = {} }
            Library.VirtualInput.Objects[Inst] = Entry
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
        local Roots = { Library.Holder, Library.PopupHolder, Library.UnusedHolder }
        local AssetIds, Seen, Images = {}, {}, {}
        for _, Root in Roots do
            if not Root or not Root.Instance then continue end
            for _, Child in Root.Instance:GetDescendants() do
                if not Child:IsA("ImageLabel") and not Child:IsA("ImageButton") then continue end
                local Image = Child.Image
                if type(Image) ~= "string" or Image == "" or Image == "rbxassetid://0" then continue end
                local IsAvatar = string.find(Image, "rbxthumb://type=AvatarHeadShot", 1, true) == 1
                if AvatarsOnly ~= nil and IsAvatar ~= AvatarsOnly then continue end
                if Library.Preloaded[Child] == Image then continue end
                Images[Child] = Image
                if not Seen[Image] then
                    Seen[Image] = true
                    table.insert(AssetIds, Image)
                end
            end
        end
        if #AssetIds == 0 then return 0 end
        local function Load()
            local Failed = {}
            ContentProvider:PreloadAsync(AssetIds, function(Asset, Status)
                if Status ~= Enum.AssetFetchStatus.Success then table.insert(Failed, tostring(Asset)) end
            end)
            assert(not Library.Unloaded, "library.unloaded")
            assert(#Failed == 0, "ui.assets_failed: " .. table.concat(Failed, ", "))
            for Child, Image in Images do
                if Child.Parent and Child.Image == Image then Library.Preloaded[Child] = Image end
            end
            return #AssetIds
        end
        if WaitForAssets then return Load() end
        Library:Thread(function()
            local Ok = pcall(Load)
            if not Ok and not Library.Unloaded then warn("[Nemesis] background image preload failed") end
        end)
        return #AssetIds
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
                local Cursor = Library.CursorSupport
                if Cursor and Cursor.Virtual and Cursor.Active then
                    local Input = ...
                    local PointerEvent = VirtualSignal.Name ~= "InputBegan" and VirtualSignal.Name ~= "InputEnded"
                    if PointerEvent or (Input and (Input.UserInputType == Enum.UserInputType.MouseButton1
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
        if not Success then Library.LastCallbackError = Result end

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

    function Library.VirtualInput:Layer(Object, Point)
        if not Object.Parent or not self:Bounds(Object, Point) then return nil end
        local Current, Depth, Root = Object, 0, nil
        while Current do
            if Current:IsA("GuiObject") then
                if not Current.Visible then return nil end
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
        for Object, Entry in self.Objects do
            local Interactive = Object:IsA("GuiButton") or Object:IsA("TextBox")
                or Object:IsA("ScrollingFrame") or Entry.Events.InputBegan
            if not Interactive or (Library.InputShield and Object == Library.InputShield.Instance) then continue end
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
        return Best
    end

    function Library.VirtualInput:Fire(Object, Name, ...)
        local Entry = self.Objects[Object]
        local List = Entry and Entry.Events[Name]
        if not List then return end
        local Count = #List
        for Index = 1, Count do
            local Handler = List[Index]
            if Handler.Connection.Connected then Handler.Callback(...) end
        end
    end

    function Library.VirtualInput:Hover()
        local Point = Library:GetGuiPointerLocation()
        local ScreenPoint = Point + GuiService:GetGuiInset()
        local Target = self:Hit(Point)
        local Next = {}
        for Object, Entry in self.Objects do
            if (Entry.Events.MouseEnter or Entry.Events.MouseLeave) and Target
                and (Object == Target or Target:IsDescendantOf(Object)) and self:Layer(Object, Point) then
                Next[Object] = true
            end
        end
        local Previous = self.Hovered
        self.Hovered = Next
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
            if self:Hit(Point) == Target then
                self:Fire(Target, "MouseButton1Click", ScreenPoint.X, ScreenPoint.Y)
                self:Fire(Target, "Activated", Input, 1)
            end
        end
    end

    function Library.VirtualInput:Scroll(Input)
        if Input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
        local Target = self:Hit(Library:GetGuiPointerLocation())
        while Target and not Target:IsA("ScrollingFrame") do Target = Target.Parent end
        if not Target or not Target.ScrollingEnabled then return end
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
        self:Connect(Object.AncestryChanged, function() self:RefreshPixelText(Object) end)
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

    Library.MakeDraggable = function(Self, Handle, Instant, Surfaces)
        local Gui = Self.Instance
        Handle = Handle or Gui
        Handle.Active = true

        local Dragging = false
        local DragStart
        local StartPosition
        local ActiveInput
        local LastBeginInput
        local PerFrame = Instant == "Render"
        local Moved = false
        local function StopDrag()
            Dragging = false
            ActiveInput = nil
            Library.ActiveMenuDrags[Gui] = nil
        end
        local DragScale, MinX, MinY, MaxX, MaxY
        local Controls = { }
        local ClaimedInput
        local WatchedControls = setmetatable({ }, { __mode = "k" })

        if PerFrame then
            local function Track(Object)
                local Interactive = Object:IsA("GuiButton") or Object:IsA("TextBox")
                if Interactive or Object:IsA("ScrollingFrame") then
                    Controls[Object] = true
                end
                if Interactive and not WatchedControls[Object] then
                    WatchedControls[Object] = true
                    -- The control's native event owns this press regardless of UIS event order.
                    Library.Connect({ Instance = Object }, "InputBegan", function(Input)
                        if Input.UserInputType ~= Enum.UserInputType.MouseButton1
                            and Input.UserInputType ~= Enum.UserInputType.Touch then return end
                        ClaimedInput = Input
                        if ActiveInput == Input then
                            StopDrag()
                        end
                    end)
                end
            end
            -- Build once, then maintain incrementally instead of scanning the menu on each press.
            for _, Object in Gui:GetDescendants() do Track(Object) end
            Library:Connect(Gui.DescendantAdded, Track)
            Library:Connect(Gui.DescendantRemoving, function(Object) Controls[Object] = nil end)
        end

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

        local function Set(Position)
            local Scale = DragScale
            local PixelDelta = Position - DragStart
            if not Moved then
                if PixelDelta:Dot(PixelDelta) < 4 then return end
                Moved = true
            end
            local DragDelta = PixelDelta / Scale
            local NewX = StartPosition.X + DragDelta.X
            local NewY = StartPosition.Y + DragDelta.Y

            NewX = math.clamp(NewX, MinX, MaxX)
            NewY = math.clamp(NewY, MinY, MaxY)

            local Position = UDim2.fromOffset(NewX, NewY)
            if Instant then
                if PerFrame then
                    Position = UDim2.fromOffset(
                        math.floor(NewX * Scale + 0.5) / Scale,
                        math.floor(NewY * Scale + 0.5) / Scale
                    )
                end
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
            if ClaimedInput == Input or Library.Binding then return end
            -- UIS and GUI surfaces can deliver the same press; hit-test it only once.
            if LastBeginInput == Input then return end
            LastBeginInput = Input
            if IsOverAnyPopup() then return end
            if Dragging then return end
            if PerFrame then
                -- Pointer and absolute GUI bounds are both in CoreUISafeInsets pixels.
                local Pointer = IsClick and Library:GetGuiPointerLocation() or Library:GetPointerPosition(Input)
                local Point = Vector2.new(Pointer.X, Pointer.Y)
                if not IsVisibleAt(Gui, Point) then return end
                -- Buttons, text inputs and scrollbars retain their own gestures.
                for Child in Controls do
                    if Child:IsA("GuiButton") or Child:IsA("TextBox") then
                        if IsVisibleAt(Child, Point) then return end
                    elseif Child:IsA("ScrollingFrame") and Child.ScrollBarThickness > 0
                        and IsVisibleAt(Child, Point) then
                        local Right = Child.AbsolutePosition.X + Child.AbsoluteSize.X
                        local Bottom = Child.AbsolutePosition.Y + Child.AbsoluteSize.Y
                        if Point.X >= Right - Child.ScrollBarThickness
                            or Point.Y >= Bottom - Child.ScrollBarThickness then return end
                    end
                end
            end

            Dragging = true
            Moved = false
            if PerFrame then Library.ActiveMenuDrags[Gui] = true end
            ActiveInput = Input
            local Mouse = IsClick and Library:GetGuiPointerLocation() or Library:GetPointerPosition(Input)
            DragStart = Vector2.new(Mouse.X, Mouse.Y)

            local Scale = Library:GetScreenScale()
            local ParentSize = Gui.Parent.AbsoluteSize / Scale
            local GuiSize = Gui.AbsoluteSize / Scale
            local Anchor = Gui.AnchorPoint
            DragScale = Scale
            MinX, MinY = GuiSize.X * Anchor.X, GuiSize.Y * Anchor.Y
            MaxX = math.max(MinX, ParentSize.X - GuiSize.X * (1 - Anchor.X))
            MaxY = math.max(MinY, ParentSize.Y - GuiSize.Y * (1 - Anchor.Y))

            StartPosition = Vector2.new(
                Gui.Position.X.Scale * ParentSize.X + Gui.Position.X.Offset,
                Gui.Position.Y.Scale * ParentSize.Y + Gui.Position.Y.Offset
            )

        end

        -- One lifetime connection replaces allocations and tracked connections on every drag.
        Library:Connect(UserInputService.InputEnded, function(Input)
            if LastBeginInput == Input then LastBeginInput = nil end
            if ClaimedInput == Input then ClaimedInput = nil end
            if not ActiveInput then return end
            local MouseReleased = Input.UserInputType == Enum.UserInputType.MouseButton1
                and ActiveInput.UserInputType == Enum.UserInputType.MouseButton1
            if MouseReleased or Input == ActiveInput then
                if Gui.Parent and Gui.Visible then
                    local Pointer = ActiveInput.UserInputType == Enum.UserInputType.Touch
                        and Library:GetPointerPosition(ActiveInput) or Library:GetGuiPointerLocation()
                    Set(Vector2.new(Pointer.X, Pointer.Y))
                end
                StopDrag()
            end
        end)
        Library:Connect(UserInputService.WindowFocusReleased, StopDrag)

        Library.Connect({ Instance = Handle }, "InputBegan", BeginDrag)
        if PerFrame then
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
            Library:BindRenderStep(GenerateSafeName(), Enum.RenderPriority.Input.Value + 1, function()
                if not Dragging or not ActiveInput then return end
                if not Gui.Parent or not Gui.Visible then StopDrag() return end
                local Position = ActiveInput.UserInputType == Enum.UserInputType.Touch
                    and Library:GetPointerPosition(ActiveInput) or Library:GetGuiPointerLocation()
                Set(Vector2.new(Position.X, Position.Y))
            end)
        end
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
        local RootNames = { "PopupHolder", "UnusedHolder", "InputShieldHolder", "AudioHolder", "Holder" }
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
        if Library.SaveAutoSettings and Library.AutoSave and Library.AutoSave.Ready then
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
            "KeybindPanels", "SetFlags", "Flags", "Searchables", "ThemingStuff", "ThemeMap", "AccentGradients",
            "AccentShadows", "Notifs", "PixelTexts", "AutoSaveVisualFlags", "AutoSaveControlSnapshots", "RestingValues", "Baselines",
            "FadeTokens", "FadeOwners", "ActiveMenuDrags", "Preloaded", "ExperienceInfo", "StartupActions",
            "UIConnections", "UIThreads", "UIRenderBindings" } do
            local Store = rawget(Library, Name)
            if type(Store) == "table" then table.clear(Store) end
        end
        Library.PendingAuth, Library.PendingBootBackdrop, Library.BootSession, Library.NativeActions = nil, nil, nil, nil
        Library.Bootstrapping, Library.ExperienceNameLoading = false, false
        Library.ExperienceLabel, Library.WatermarkBar, Library.InputShield = nil, nil, nil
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
                    local Pixel = Instance.new("Frame")
                    Pixel.Name = GenerateSafeName()
                    Pixel.BorderSizePixel = 0
                    Pixel.BackgroundColor3 = OutlineColor:Lerp(FillColor, Filled / Covered)
                    Pixel.BackgroundTransparency = 1 - Covered / 16
                    Pixel.Position = UDim2.fromOffset(X, Y)
                    Pixel.Size = UDim2.fromOffset(1, 1)
                    Pixel.Active = false
                    Pixel.Parent = self.Visual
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
    Library.CursorSupport.UIMovementMultiplier = 5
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
        local function RefreshEngineScale()
            Cursor.EngineSensitivity = UserInputService.MouseDeltaSensitivity
        end
        RefreshEngineScale()
        Library:Connect(UserInputService:GetPropertyChangedSignal("MouseDeltaSensitivity"), RefreshEngineScale)
    end

    function Library.CursorSupport:GetVirtualMouseDelta(Input)
        local Engine = self.EngineSensitivity or 1
        -- Camera sensitivity remains the source; convert it to a usable UI speed.
        local Gain = (self.CameraSensitivity or 1) * (self.UIMovementMultiplier or 5)
            / (Engine > 0 and Engine or 1)
        return Vector2.new(Input.Delta.X * Gain, Input.Delta.Y * Gain)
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

    function Library.CursorSupport:Release(RestoreNative)
        if self.Gui then self.Gui.Enabled = false end
        if not self.Active and not self.SavedMouse then return end
        self.Active = false
        self.Virtual = false
        self.ResumeVirtual = nil
        table.clear(Library.VirtualInput.Pressed)
        table.clear(Library.VirtualInput.Hovered)
        self.LatestPointer, self.CameraGesture, self.PendingMenuRestore = nil, nil, nil
        local Saved = self.SavedMouse
        if Saved and RestoreNative ~= false then
            UserInputService.MouseBehavior = Saved.Behavior == Enum.MouseBehavior.LockCurrentPosition
                and Enum.MouseBehavior.Default or Saved.Behavior
            UserInputService.MouseIconEnabled = Saved.Icon
        end
        self.SavedMouse = nil
    end

    function Library.CursorSupport:UpdatePosition()
        if not self.Ready or not self.Active or not self.Pointer or not self.Pointer.Parent
            or not self.Pointer.Visible then return end
        local Point = self.LatestPointer or UserInputService:GetMouseLocation()
        local Position = UDim2.fromOffset(Point.X, Point.Y)
        -- Direct assignment: no tween, interpolation or trailing position buffer.
        if self.Pointer.Position ~= Position then self.Pointer.Position = Position end
    end

    function Library.CursorSupport:Update()
        if not self.Ready or self.WindowFocused == false then return end
        local Guard = rawget(Library, "InputGuard")
        local Auth = rawget(Library, "PendingAuth")
        local Open = not Library.Unloaded and ((Guard and Guard.Active)
            or (Auth and not Auth.Closed) or Library.Bootstrapping == true)
        if not Open then self:Release() return end
        if not self.Active then
            local Saved = Guard and Guard.Active and Guard.Mouse
            self.SavedMouse = Saved or {
                Behavior = UserInputService.MouseBehavior,
                Icon = UserInputService.MouseIconEnabled
            }
            if not self.Virtual then self.LatestPointer = UserInputService:GetMouseLocation() end
            self.Active = true
        end
        if not self:Ensure() then
            -- Leave a native fallback if the provider itself is temporarily unavailable.
            self.Virtual = false
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
            UserInputService.MouseIconEnabled = true
            return
        end
        self:Draw()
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
        if self.PendingMenuRestore and Guard and Guard.Active then
            self.PendingMenuRestore = nil
            self:RestoreMenuPointer()
        end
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
                if Cursor.Ready and Cursor.Active and Input.UserInputType == Enum.UserInputType.MouseMovement
                    and (Library.InputGuard.Active
                        or not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) then
                    if Cursor.Virtual then
                        local View = Workspace.CurrentCamera.ViewportSize
                        local Point = Cursor.LatestPointer or Cursor.MenuPointer or UserInputService:GetMouseLocation()
                        local Delta = Cursor:GetVirtualMouseDelta(Input)
                        Cursor.LatestPointer = Vector2.new(
                            math.clamp(Point.X + Delta.X, 0, View.X - 1),
                            math.clamp(Point.Y + Delta.Y, 0, View.Y - 1))
                        Cursor.MenuPointer = Cursor.LatestPointer
                        -- Update the visual before other UI movement listeners.
                        Cursor:UpdatePosition()
                    else
                        Cursor.LatestPointer = UserInputService:GetMouseLocation()
                    end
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
            return Library:BindRenderStep(Cursor.Binding, Enum.RenderPriority.Last.Value + 1, function()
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
                Cursor.ResumeVirtual = Cursor.Virtual
                Cursor.Virtual = false
                if Cursor.Active then
                    UserInputService.MouseBehavior = Enum.MouseBehavior.Default
                    UserInputService.MouseIconEnabled = true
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
        Library.CursorSupport.Ready = false
        for _, Name in { "Objects", "Signals", "Pressed", "Hovered" } do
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
        DisplayOrder = Library.Holder.Instance.DisplayOrder - 1
    })

    Library.InputGuard = {
        Active = false,
        Action = GenerateSafeName()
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

    function Library:ReleaseInputCapture()
        local Guard = self.InputGuard
        if not Guard or (not Guard.Active and not Guard.Mouse and not Guard.ActionBound and not self.CursorSupport.Virtual) then return true end
        if Guard.Active and UserInputService.MouseEnabled then
            -- Save before restoring LockCenter, which may immediately recenter.
            self.CursorSupport.MenuPointer = self.CursorSupport.LatestPointer
                or UserInputService:GetMouseLocation()
        end
        Guard.Active = false
        Guard.Generation = (Guard.Generation or 0) + 1
        local Generation = Guard.Generation
        local Unbound, UnbindFailure = pcall(function() ContextActionService:UnbindAction(Guard.Action) end)
        Guard.ActionBound = not Unbound
        if self.InputShield then self.InputShield.Instance.Visible = false end
        if self.InputShieldHolder then self.InputShieldHolder.Instance.Enabled = false end
        -- Retire virtual ownership first; no later cursor callback may restore
        -- the menu lock over the game's restored mouse state.
        local SavedMouse = Guard.Mouse or self.CursorSupport.SavedMouse
        self.CursorSupport:Release(false)
        local MouseRestored, MouseFailure = true, nil
        if SavedMouse then
            MouseRestored, MouseFailure = pcall(function()
                -- Menu and gameplay positions are separate. Restore the gameplay
                -- pointer before returning its original lock mode to the camera.
                if SavedMouse.Position and UserInputService.MouseEnabled then
                    UserInputService.MouseBehavior = Enum.MouseBehavior.Default
                    self.CursorSupport.GamePointerRestored = self.CursorSupport:RestoreMenuPointer(SavedMouse.Position)
                end
                -- A normal menu close explicitly unlocks; the game camera can
                -- choose its own mode next frame without a library-owned lock.
                local Behavior = Library.Unloaded and SavedMouse.Behavior or Enum.MouseBehavior.Default
                if Behavior == Enum.MouseBehavior.LockCurrentPosition then Behavior = Enum.MouseBehavior.Default end
                UserInputService.MouseBehavior = Behavior
                UserInputService.MouseIconEnabled = SavedMouse.Icon
            end)
        end
        if MouseRestored then Guard.Mouse = nil end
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
        local Ok = Unbound and MouseRestored
        Guard.ReleaseError = not Ok and tostring(UnbindFailure or MouseFailure) or nil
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

        Guard.Active = true
        Guard.Generation = (Guard.Generation or 0) + 1
        self.InputShield.Instance.Visible = true
        self.InputShieldHolder.Instance.Enabled = true
        local Cursor = self.CursorSupport
        local Previous = Cursor.Active and Cursor.SavedMouse
        Guard.Mouse = {
            Position = UserInputService:GetMouseLocation(),
            Behavior = Previous and Previous.Behavior or UserInputService.MouseBehavior,
            Icon = Previous and Previous.Icon or UserInputService.MouseIconEnabled
        }
        Cursor.MenuPointer = Cursor.MenuPointer or Guard.Mouse.Position
        Cursor.LatestPointer = Cursor.MenuPointer
        Cursor.Virtual = UserInputService.MouseEnabled and not IsMobile
        Cursor.PendingMenuRestore = nil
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

    Library.PopupScale = Library:Create("UIScale", {
        Parent = Library.PopupHolder.Instance,
        Scale = 1
    })
    local function Corner(Object, Radius)
        Library:Create("UICorner", {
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
        local Raw = Params.Raw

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

        ApplyIcon(Image.Instance, Params.Icon)
        return Image
    end

    -- One filtered RGBA texture preserves connected branches at fractional scales.
    -- Embedded in the library, so GitHub-only loading needs no extra download.
    local NemesisTreeVariants = {
        ["19x22"] = "iVBORw0KGgoAAAANSUhEUgAAABMAAAAWCAYAAAAinad/AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAMsSURBVDhPpZRrSFNhGMctKykKK9KC7pKQSEWaUHQn+hB9KcjSSiurkc1bTte0ueNtnjnnaq7NHTe31KlzZsaykTpbN6gk6EsfCiIior71sSjc/+ns7YCGXbz84MBz4f+c57zneZ+IyUBEM+jmcByz24Prv3seJpHXG8mSf4N6n65B14e5zBZezGNBEdwYSoRr4AIcgQtwBs6hLbhCSv0OccFZcA7Ew++Por7ny+C6fxCOJwvQ8jSBBN8qGnwRjdoOHqZbpu+Owc2SjHUrmaOwT7D3J5OtTwbTbTn0PRW4EVgudpAEm28bGnp3wnQzm4TBaDTeOQJ7XwK57h4ijmZKJcZDHDcLxu4t4Ls95Brcg2pXF9W2yoh3nwbfZgXfYYX57gYYPK243rtPko0S7godgaXMdgUXwurfjMbA8hDv7oXG1kmcXQaN/R507cOo71qMOm8JrvWkoLU/Fp6hTazIWH44+ndB8O8O26hxF6GkOQZqSybKBRdKze9Q4VSznMqUgWrna/GF2bDdO0PeV/PJG5xPgjBb/FviGTR4tpNMmD2i75Kz8yiz7Q2VNRqYuOSqG0X6EfJSJKmMcShteIyypsPhDlm+xpIyYnBmiSMyR5wX35KQ0W1Gpf06qpt4lFneo75t6w9O2BFSm7W4bDChWN+DSksCuAYrjG1JX1u8q1ihS6p1UFZaKTX116yRzzcPzf4Y1LXGEmeNE8VmKtZ7YbXGQm1MRHHtsPi8hapei2rbFlRZ9N9q7OtQqOGQr2wPyXI6UWk899VgWckKjgVabQyK+J5QbvlL5udpN4Yu6QJiwXjI1c9QWNWJAs6JvNKLLG8yRaGqbu24mxAOgNNvRInuKHI1fuRyRlIYkiFTfyQ59wA5GgUUFQdwpW6tJJk4TCxTfUZmwUtS8Yuk8NRBRr4ZWQrPH6/NZEF6gQGZhc/+ux0mAo4rbiGtMEtypwfSix4iU3lEcqcH0vLe4ERBruROD6Se/4S0bL3kTh0olSso7SThWPr78HBK4ckj7rWFOJP1CKczXuPUyS+hs2fFVcTNkdKTA1eqVkOet59tYJ0umnJyDv17cCMifgLoIeOBKhRUdAAAAABJRU5ErkJggg==",
        ["19x23"] = "iVBORw0KGgoAAAANSUhEUgAAABMAAAAXCAYAAADpwXTaAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAM+SURBVDhPpZPLT1NbGMWrRq8K8UZw4iM+uIn3qiRGYzSaGB04uFdHGPFarK/WV2ihD6C0tnAsbaH0gfQhtFAstiIUKMGKCAqpYjRqOmToxEQHRv8BNV2f+2yPj0QdYH+Tvb79nbX2PvvsI5srNPy8hI99j0pw8/E2GhxcwBu/AqmnayibXShqimUW80kG+mc2ondKgWtTZxGbrkLy4QaS0Typ/Q1xBURHV3Gdzq5FPPMvG5fi+oNNSNxdSZnZQnj6GhEYiSP6YDc3MUgm+0mYQPMRGd+HcPoiQreOon1Uz3axGomZzQjf2fEhNLoL7UOX2KKLEB47hFRmDVtkLxHNlyJ+BL5kEbWPlMOZHEN8eitc8QDb0RnyDZTDfVOH1gE/wvd2wD0QROfoScn2DZY+jwZnF4kaifFl6J4ogn9sT86bjELoGsfl7lNo6OpHc+ItHIntaBs6Rb6hcu7tu18i+kX9lY899w+ww14varQm6/hrC2EvmqJBWK9OkK2nVzQyvQnO2BN0TpYhMqFB7/RfoocHIj5ZQB1jy1mxAFdSOvHAyRIphxCp5MGW4B0yXSHYe7kJZv8z2LqjFLy9n0KZQhJChfAnjvCvjusjxTlvwg9HtBKOa2bYe9LsNbZA6DSynR2G0W2hOndWDMpZ/S1oDMlp9vORiMAWsMLZUfq5YGEIpA6RI3Ya9i4VjN6XZG4z8d4lvw713lnUum/D3OZGU0cFWqNKRFOlMDs3Q2uM5C5q7753ekrRHCzmgd8Di2cdDK5JGF0GXmvtBhb2GkJHKdPnYHJ3Q2s9CV1DCtWmg1Dry3DZpyJvZAUP+AIJ7A4Jrp0wNrdB3ZAjg/Mf6H1FOXVTmjQ2FyqtL2CwhaG3Oei8sFSy/RrUeAogtK4inf0ANI1TUAtuKI2AutEOT7xAemzuoMa+DsraVzhRfUOayg8oqo1Q1cxQLPb1h/9tINfHUKEblsr8QEVtGsdry6QyPyA3PIWi7rhU5geOaV5AruV3Lm9wRPUG8gsBqfx9oNX+TRUKwv/H3lF9/Z/S9NyByVSMM8rnpDyRxWnFa6hUt1BV9YfUnhuwsAur0e3l2udbAo32P2ppWc6bP0Um+wT6YesHEr6SeQAAAABJRU5ErkJggg==",
        ["20x23"] = "iVBORw0KGgoAAAANSUhEUgAAABQAAAAXCAYAAAALHW+jAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAANYSURBVEhLrZNbaFNJGMejqFsV1FW0KrgLXnarPlgQrw9VxPWGLCsu0tamFxXbprdcmhhsTk7sZU/TmEuNxp4mMdlUW5Om9RZKejO0UG3RJ/FdBB9EEEF8Mfb8x5nDeVjZqmj8wWG+7//N959hzozqWyGxx4vR92iVHF9P5ZL4RA5RqWbJxc+B/qllSD5dymISSmURnp8tFygfwiPHEB79czo4aqZjMSITK5TSpxBCZiFwezUdZ8tx13gRM0uHUjtl09BgLhyRhZKjexy+u0aq5SitM8O2jWByy7SY0MAbPy65++3w3MmGf+gIBiYXETGxH+19fxP3zb/gG1wBf+IQesbWpK8ldysWMwNndH7a3btDaokNo33gANw3yyGEr6S9/bvwT4RHc/gMHL0eXElshDN2C9cSMxuSVCpLHvnUHFxOrscAfsLFeI8khJth8Y2gNbodtqCEC8FRIt5dQE2dcPVupn1zEJ/4VTb5LwgN7ST++1vluC1aBEffNvAdebB1xqmhE5ark7B3V8h1zmeB0NWDzqETCAxVoPthNtPZ2asQfTAfwehyJky7+mogDuxBU3gdLB0BplHD02jwvoXZk2Q54XxbYb70is6pp3O3sZ8Ijz8bnshxEovNo/dqeDE9JwGNnTwRQqVo9I/BHT9Id3EY1qsCEYJrYXa/BtexC7z3N3DeCOxdvzMjtgBDsnkcpFX8RU7IjcTP6Og/gMbAKQj/FsJ0cYx+o6yGBneedM55D9qWF1Rrw3mngNbOg2jzV76LpVZCf+EP1JniqNJdR0v7Jjj98t39BPkO6ltFGIUelkPrWiXVNT2HtvkG4cUF0LUkYPWUoOa8AC0XgNawD7WGfNicZf8zZC+C8G25sDpog1VClVVgOqobfUQn2Gg+Ak3DFEzNLuhtlXLT1yCiOBe8fTWM9g2o4bpRzflRZpxCheUZDE15yrTvB2dNLpTq30NnXq9ImUH4UJakrnvxoZ47pkiZgUrLRuRr30Fj2qxImQG1+QgK6seUNHNQaFSjQP9ESTMHap0GJ6reyO/0RzBdqKkl+eWEuENLFCkzcLJomJSeIigp4xTp+2CvBhUaDqXFL1FcMIkSdRq1tUeV8rdDDbOgqz8Enl8k53p9DjEY9n75LFWqjyWFA2t0fjL2AAAAAElFTkSuQmCC",
        ["20x24"] = "iVBORw0KGgoAAAANSUhEUgAAABQAAAAYCAYAAAD6S912AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAOJSURBVEhLrZVrbFNlGMeL6IB4GfAB0ShRiZGMW+QSiQkxccQrBo1goBTWjcE2tq63dR1rT89at66sO2f2sksvrh1QWE9hkDE6oSM1mBiCIHwYEPhkjInGxKjxC2r3fzzn5WhYdIlYf8mb85z/+/yf854373OO5n7BqZuP4tSVJ1l8+EIZ0pdeII1mFpucCUp9toDyk4+wOHL5ISL6y4DUp28hcaEcifO2QmKiFie+eEKdmo5iokR+vhLjNubgSH6XUgxD+XWyPhfJ8eXESyUQjuXQO9aBeO5FZpwJ0tAsRLMbCtEztQie3IjwaSuFxxZj8NzrOHvtYYqMbcJHmc3oPmYkabIE8Ww55S6X/nro7Aq1xD+DwImn5LEV3vRViKNrEMhUFbpSlt8CI68oxeTxMoSRMEVGl0HMDCI+/rZqnRmkP59H4thzEEcS8B05AG7gGvzpMvCx79EWv0k+aQmE4050pXVKvrLnzHgv6l4tZrFwfA9iE4/DnaiFOzoM14AbrkiCOlMSDeWW4MP4a/Cl+hHPr8DH5ypxeKKMFVEgSZrNrpFcKYKjZhyVC/GxVeDiXkVHW/QgHKFJHAjcYnk8/yBaAj+gMzmMvvFqeY+fZ3kDmXVyrRL5LGUfK/Qc3QtP/2p4hzZDGA4jdGYlcb1t8uq2wH9oETlDRK1BPTM6Q1Fw/Q1K/Cfo6LPCH3uHHS/EPlmIUMZOnqiEriFuyi5+C65XZInOsButooAm33Xwfa/C0eNBe18VBZJrkcwuZTkWexWszqASy6t/gB1cZG/PuStIJeQIboLV9yXcgS2KBttBI4yeO7B4b4APrYFDNKBjoJ4aubVkcUlkaEqizhgruMVm9A4+rXimIT9lPrV27yOTh2D2rFS0qUbvSdiF97HftQP13I9o9nbA5MrCyL3EPPKrghcWKvE0lJ4kvnsZ3F3vkZFPYj93BY7AUux1JNDg/mqqgR+lBqceze1vQhDmqbZ/Dwz8G6htuU6V1p9QbW9X5eJAdfMGVJi/g8P/rCoVB9V1LpjSmX5Go1OrSsUBfct6bDd9Q/vspapUHKSzvQttU169LR7SNemxw8za7n8BOlM9Pqj7RT5rrOeLBtoaM2lrCLx/kSoVB7Q7L5K+krBb36NK/w3atm02auo6UVnxNSq056Hffed3g2GrOn3/yD09FxZbObLZux8Ou/0Z2Gwb7/0D/h2N5g+GSQ9RTNMJgQAAAABJRU5ErkJggg==",
        ["21x24"] = "iVBORw0KGgoAAAANSUhEUgAAABUAAAAYCAYAAAAVibZIAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAOaSURBVEhLrZVdTFtlGMerC1MzsrHNOBcT/FicmM2YJW6yxMCm8Su70WQIOAcdSNzsutIPWFvaHiglBQo9LbSlZ90oLSeVHgudNevA2ZVlCUSziBguFvXKC6NeLMZEY8z4P77n5OgNTiPd7+Y87/95nn+e875v8mrWA32w+Bit0EY5xuT8fpJuVCqJfwP5/H34aHGHHJMkbSDhRpmSYGDuy01IzjdRvHgI44UeJK7WU3apQk2vheLZv5NsgreQvPY4Uos7MD7/JAm5BzHz2XYMpV5G6GIR0csnMbHwiFp+Z1hjFWL5U4jkXkd0th7h/CsUn60i6XolormDiOZ3gf9wCP2pPZS4Uol4vhqzK9uQuLJbtfhn5GkRzBwmf05Cr+SG+MkzGBQ7EUy3gM/UwD+lZ6ZHEch6aCRTxbSPkSrsUdvvDNv4LfIX/mwQoxd14IQVdMea0X2hC32Tt+CeEClULMdwRsRA6jmlJ1tcu69IFvfifOEpJQ7O1BKffQNcettqd2wB3DkPM/XBKRQQnD6r1HjiAQxPvYfo3PO4MNf6m1h4VNYV5NNVQw1CuQ5ELivGq45z44pmj7zKJs2RfYTQGz+uaD3RI3CEb2M47cXY7DF2Ex5W9LH0ARKEMmbKfiMwdQJ9Qi28yWfhS8UQufQi7IE32XS8UmwZnIZ58Bcl5gJ7Vx0jc2z6ann9F6ue0T4MnD9MGs097GCKFbfD03q4hRx8ohmd/q9gD34uF4KLvoaukRhsvIiOgQw4vgbO4DgCk/vBizXIf72ZuFA5jDYHmZ3dcg/V1W1g10goQ3rhAUVgMXH+J2Ae+IJsQ9afI5GtsI7uhrl/CZb+H9HpE4iPV8AZEDGU2IczjgaYXDPQtSegt4TRy5swNrH27t46278FXLAaBvev0HN+WaMzvS8w46vgIg/hlPMSTjuX0dHng8GZht2zU6mRpI3k9W6V4zXA49+JHt8RGHtc0Dlvot39LkzefTjp+h461zJOu4ahdxxlprVqy/+DTbwZuq4s2mzf4oTxOzb902qqdKA1XkOLMaYu7w542xCG1nQTyeQmVSodNBivo6Hdoy7vDmg0L6HZ9pK6LB0iuhf1xh/Q1NGoSqVDxeL9qHv/DxwztKtS6VBIKqe6VkJjm6BKpYPWtmZqamamjb/DYtmlyusHBstBaLU/QfvOp9Ae/wYtLcuwWrer6fWBTvsBmKzK+yMfGBkMh4jj/uM51mj+BFh1GCqQh3dYAAAAAElFTkSuQmCC",
        ["21x25"] = "iVBORw0KGgoAAAANSUhEUgAAABUAAAAZCAYAAADe1WXtAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAO7SURBVEhLrZRrTFtlGMeJE3XLLqh4y5yic7olkkwzjBqyaWYyo1myLxI66LikZuNSLqWlQC+nlw1Ke9rCoUgLpaWrtbZj5bJRLuUimxNMiMO4xMwP+sUvLvrFL9NA/4+nxxOC2eRDu19ykuf5P+/zP2/eW1Y6YOSHfbTwy2OpmD7/+jCGb7woFLaCorceoZGbOULMMA9RNLpNKPDQ+MoOBK9J4PuqAL45IwLzZYh9+6RYvhdEItvFMAuhxRIMze7FxemncXHhFfKP5NDV648TGyqEayyB/hk13HP7xeH/D3wT+RiYlME9emTNHT8O78xxBBKvUngpD32xt8g/mQf7lzbYIh9TdGEnfPECIspGeGqfaHF/0HflALhYKZxXpmEMK4QfOS4VoedyMbovvYvu4So4Y4eS3KiTnCN5xF0eQjBRILZvDZjIE2BjAfJOnYLBcxvmwSqY/Z+iPfg9zIF5Ysdz4RjuBRupSo0nz0q20LgZhOf2I7i8W4idIyfQM5FP1uhhnPcvgunvgtF7Drr+BG8ySYw/B7ZQBWzRavyER+GbPUmhGwcFo80guPjcuvuqXNh5xrMDpoBL0LW9Ghj6B9DG/QnToDmlkdX/bFLTexf2CIe+KQ0GZ44Jemg8Vzgp8I7uIlesUBA7wu+hO6ZBZPkltHA6GLwlKR1qxzIprcTvfK6Qa3umoXOzMIc3NgiWviI4g5INU/RETUmTZxa2gBQa13f8jDhaWcnmZ2yB3lUFtf08VLbrQrOO42Bwlfwej+9GMP7vcmkth6BjHalYgKKJPfBNvsmv3duwD72PZpaBsvMuTO58WmAeRotDCTX7KxQd15JqNgym6yNccNesWwdLifXkokmnh7xpFdUNvdTBfYCugWdE6/8Cpb0Uivabay3WD4W83qyA0nrn79au11HNHIXiwhJpLIWQa2bRqFfhbN0BUmhPweQoQqd3l2CyGWLYgzDaTqLOcBvV2p9TR+Wv+s7XIDdPQG7U89pvqG0bg6rdC7X5qNi2Nam7DsbyPDGOl1Gn16FWP48apoHOagk1ui/QZt8rDk0f1GiLIWteh7RuXJQeDLzhZ5Apx/jjslOUMgeSxkhS2rBKHs+9VzFdIGla4r8KMX0w4HTTrTVp8wkxzRz+vdyG4vo/cEZ5RpQyB5FvtuOTc2soqVWJUuaQxbOHiioJEllQlDIHFbIGKisjOi0hyOVviHL6oFF1DOXld1BROopy6SoqK39Ea+tTYjk9oGo7QmrmBTHlHxrlO/w13sjvT1bWP33SMv3He81JAAAAAElFTkSuQmCC",
        ["22x25"] = "iVBORw0KGgoAAAANSUhEUgAAABYAAAAZCAYAAAA14t7uAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAPUSURBVEhLrZVtTFtVGMfrzDRzGqNhDDVzL2FZTBbxhanTxCUbziy6GDen0IVuS4ARQGjpC22hvS29tLSlhZbScruWrnXtSgGhrJklbLIJe1FxXzR+WowxfjCaGI0ui07+j/deb1SCLgv09+U5///znHPPPeeee2TLBcOfbBMicfOrkfroeQxfWycmbgcR3YWz/xRSJnO31BShU3NPITm7H5EPX0PsfBcSF/YjMbVWSi8FnuE1UlOG5OVdOHl+r9iOX9gpxsTUdjF600EMZE/Riek64qYfFLzbgkhuI4Y+qCEuV4Gh/AaE80phtrei594U86EzbyGc3Yye9Bj1JItwIlt6MzFTSjNf3I/UufXiIP8HBXIl8L9/AL6sD2z6kuDBP6om/0TFrf6xV+DN1CAytR2ukVqEcip0x5/AwPgIZWZKxAHuBLjG7QjkmuFIOMBwXyF1ZT3M4cuwRK/BkXLDd3Yd3Jk83KndQr2wkWLHf4PTFzdQ7K+n8q+8lZ91ldhmT87CFmFhCgWJjR2FJfI9PGlWzLmSUXgnyik5X4TY9EHKzD4u+ItAZO4BDObVxE0Wiboz4UF7ZCMMfU/CEj4Ng38SxsDPFMxtEfP6fiVZwj/BP8mAm9Ihmi8T/cRYMTG0SkaT8/chMPoyv0n3wDm8Dd4RG+LTO6HrfxVmLiYWM2EFmYO0oPeFRW3sL4fRf51flir+S3pY8ARgH6yHL/4GMcwq4RNayw+sRWf4KlxxOUwDF2HhzvDL8Ris3EF0BDiwoeeg7/0BjmgZTH07Fsz+UXJEt1As9/eGQW/fC3OPTZK8McEvQXz66d/Z8AvwJHf9offWQe/9lfhIxK2GwfsSdD1XobT9CJ0rsaD3BH9jB59Z6Ap5MJDegQ7nVqhNfWhouY4WrRldfXvgi/73KUSbpwwq+yXSObpFzQSL0Wz7Fq3290TdbI2jzemBiqlES8cV0poPoaGhFDrmbXT2HoA7sfQUwsg+AlP3vgUNO0QqlkhpqxB8aurMQOXUoonJo8HwDVRWDhrbgFAvdrwTwLiL0e7eDLV1HxpNn+NdqwbHNJ+hvv0GlJZq+Hz3SqXLhzRMCWq1H9PRVkKjsVyyCwMdZzZBofwOhq49klUYqMb0LFVrCM0dr0tWYYBCX4XK1i8lWThQrVWjSj0nycKBwxo73mn5WpKFA/KmXhyqv8lfWYuuqBWDytoIyY8TtTk2SdbKIY2mBHL5L6SoJigU45K9MkjveAg1tbM4duRTHJFn+XgDjY0G4RaXSpYHGOejaNW9KEkZ/58tglq9m+q4pVfQImSyPwFTMzuvHTuzdAAAAABJRU5ErkJggg==",
        ["22x26"] = "iVBORw0KGgoAAAANSUhEUgAAABYAAAAaCAYAAACzdqxAAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAPdSURBVEhLrZVtbFNlFMeLCppo3ARlErNoJIb4QqJiJIGoJCRGJCpBWHDrxrBYYOta1pe1W9vdtXZdZ7utL1tHabtKt65raTrqls29M0FR5IPBfVVMjB8R4geN2/o/3vvkCQnCNM7+vtxz/s/znHPuOU/ula0WZC49w00ZpS9sQ+qLx7i7MkS0hobnirkr+rI13GQg9dVWJC/sQXT2DYrOuCh+/iClFx7iy3dCwtx93JQhefFNfDr/OrPPzL3CnolJViV8qXb05OKITBsRnNgoaf8IRUefRmy8EpGJFxD/7kGEJ1VSMvTNvieto3fkAMK5EnwyOI3A8FaKzRUjObNZekOkPl/PgqwEC9ozXAP/SC9ah8aY1p09gcj4FgSze+A9K6fYxIvozOxEcMQGR/8m9J4LIjlfygL8G+RKF6Etk0Jkci/a+t2wRa5SbPwptESTsEUTcCWzFJoqIvfZNDpT9fzYneDMNxtojliP0TP6rFjxq5S+IgYf+HrZEbWSpTcN5+B2aomSmGiW7XOnmtGV3S/Zi/GJ7ch8+aRk3wb65ktxekLBXRlcQ14S0uvQHDwMITQAc3cY1uCPcA2WsXVzzw7Ywz9RIKek8FSLOA+WQELquUwcwAMUG31cEuDP7oc3exzTV0tgCBxdtoZMbKMQcsES+BUm70XmK5Vr0eS/BuF0Br7cW795PntU0tHe9zICifcpnb6XBUYgpYEj3AF7ZAscfYNwD9rhSZaKlfoh9FaxAVn8WLIE32UBrIGYWPGtt5OAO74RNm9cLIIlkd1MjD6C6NgB2E4F4RnQw9iZQ5P3d9jCO9k1svjaYOrMQuu8Rhb/PjR5TuHjniPU1b+LuuL7WNAGYUe+zjADtVHOzvh897PgfwdGjw+69nNLrd7dzDd4NFDbl1Hv/FlM9NJSg3svBP8AhI71eY05DK01ieMqN7SNATh8jdQdY629DRKEYpg9pdC2TuVVzb9wWQaNYxqmjrehtu1GrWUR9bYQtPYx0phb+BYG6+/dIKOrCNa2d2ByqkgtXEGdkKWFhXV5ZVMOtbYfoBIuo9ash85ehsbW5/ix/w5Ulg6cMH+fP6y9jo+MQ2IP717RaoBC34Cqk3+g1VvCpcKAY44nUKW9TnqhmkuFgRTGXSjX5lFjeZ5LhQHyBgUO6S5xt3BQhd6Ect233C0cqNC1o0x9604XDJSrunDw2KJ0n7lUGPDB0ThVKOnPkwUcHur0m1FRvkxVcspXVs5z+f8Bp3MDFMrLpKg+jyPyBD6svoEalU38ntzDt6wOOBybSGfaxl3xt+97GAbDa6QMreXSCshkfwFNSUebQn3wcQAAAABJRU5ErkJggg==",
        ["23x26"] = "iVBORw0KGgoAAAANSUhEUgAAABcAAAAaCAYAAABctMd+AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAQSSURBVEhLrZVrTFtlHMYrU9mQxU0zb3NxW9hihA8aI4lBN+cWNc7FLYbJYJRbBKFya+ng0B5OKeVyKKWUlt7oBeYgtJYVKFfBNWSD+MEEjTN+MH7wg8bsm2ZxGuH5e/ruzLjMoM7+kpM+7/O/vKfvec97FHcLha+mU3Rt700dT0doORsTV7az4D9B0fgOWTKI6B5ZMmjkci7GVrLg/0SJ4KUOaXwMs7OpcvhOSIjfK0sFJj/dt34+Xsz0+XgGAst7KBxOx9DSbhI8aegfn8dArJd8S8UkhO9nRZsB/+wu+OYKMbiQk5hI+q1gnv/SYYyvPAJXLBvDMwfJGi6GeSyI0Oo2DE5mYH71IZr6LA2+ic2XBYH5PeSaLIYj2gpx/CqE8SfhjL4D71wmPNFCckb2wzYusty+qAbuWBF6R6VYzJVYe9bk34COiA7WCfF39+xrMPq+gimohSV0GG3BGRgDi+tiqBHmyFMwh1bRGzkhl90JBeM7En+Naef0TthjpxIaXWMOdH3ogN45hVbfcfDeADpHrq+bhnkW7w6HEhMwfWH5kHT3jyX0bUhPeye8C6pbE0Ac1cA08joJjvQN3rkMo59Hi2sNgnea/Iv7WY7e0Y82/xVyL5TDPW+E7+OjCT8BKaTdBdtsKoZiuxMGe2CWCIfRy5lQ2w9C55pkibzzeejsX5DOTmgPsgZodR+FznEDhsF29M/kwLzwAPPNQ4fgHjtBAqWw5mQPl8M06IXRdQBtAZe0DJ7fbB89hxZn0YbgdlMwuBWazigaun9kDQRXNvT989QefDoxvgXanVlotQ1DFG/uGgovPojA9NsbRreTuoebwA940Wj5FbzdyAr4geNotsbQ1LsETddFcJa8jWbrBVhHXoTZfxquSA7LU+vfgkrzOdXqXpHehy2w2f7+hVrXWd9FfecaDLZCIiEFTZYMqKWxuvP6htY8ksgB1zMMk7MUFdoDUPNzqNd5UP5+L84JfTBZtegbfJQ1+yuot2xDs+lx4nqaqKGTpOsY82s63oRaXKapqTRU8T5U6X4hbbsBasPqejV3mhXLUG7uFlneDqptqeDFIzD0FKC6JYIPWr6FpuMFqul6CZWG76Fq+QYqfgwqXQkaTKfQYX9YLv3voL71iHSXX+M9bhVlDT+jWnhDDiWHG7XCXhRrrqGozilbyQX5NaMo06xJu2CXbCUP5NV9ify6qDxMHtKHIgVnNN/hbOOrspU8IPq2I0/9E0q5P8+OpAFBfILOqAlF2gLZSh7QtO2j/BqCsq5BtpIH1TY/SwUVhPyyi7KVPKBURkkpHTPKs0SVlSdl+/9BgnRoVdXqUVLyA5Uqh1BSuIKysmvguCw55e4hj+c+aLmXpU/gVtlS4Jw+E5zwjDzcBIXiD/GybT88w3lQAAAAAElFTkSuQmCC",
        ["23x27"] = "iVBORw0KGgoAAAANSUhEUgAAABcAAAAbCAYAAACX6BTbAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAQ5SURBVEhLrZVvTFtVGMa76ZhzQ2AuU7fMbG6KJiZumigkS4zuy8ySqXE42EYpA4IwoFBa1gstF0pL6d+NFtrettBSAqzA+DMYowyooFFjMPqBL5pINH50X5wxI0if13tvrolmZOjWX3KT933Oc8577jlve2UPC91YevLewJcHhRjtU9tp8LM3MPZ5qji4GTS4vEsKNwT9i2cQ/ToTwfmP0D1vRe/CKUz9sF0avh+S0RYplIkT+xZzxTiycAjh2f2IRnf83j/+DF84Be6RIXgmHQjM1SAS2ylOehC8ae968FYOAtNHxLw7Voqe209TT/w4v7Pn4Jk6ht5bmX/a+s/Adi2G4Mw+3rv7txHeQ7RVOCpxoY0gmWwLhWJH4bmhgXvMAOv1BbDX98I78SH6Z/YRN55D3tGDaB92Cn64J07DN1UND+8JThnQ+9VT4kKbcdfetwfm4QE4xqrgmzwJYyiGtggDR/RNmHq4hDHsgm0oQNztNFivzaJ9RCVNvR8KxZ+QQpnwqvBOvybECevQ0LpjQAO991voufegD7aSZYDQ3D0ueu3DfjhH3hdi4ruH+uJ7hPhfCGe6HpzJkVIZOYaaVi3RTLDBV9Hk+wZNAQbN/l40covoGP9Y9LB+BUyhcfhnsuCPqdA1e4GWaJu4gACx7FYplK13TsjhGj1L8eVd0PqyoeO8go4GbwlY3yQ1emi9OfiJoJG5LwOMaw2GwDw6byr5y84SdW4wjX+OCxcsHgfcw+dgCZ0QBhPmPhs6R9WwRQ8l9B4/WrryBB1q6zJqLfdomVIoHn880eCa4AvWC2N/A0swFabOEBwR8UiF9tsJ31ghDNz3sIQNaPLcBNO+AnNELo7rOzvQcNWIy0436uwx/kJ3kO5KGC3eIr7vd/OdIu5YAJpGCzGmD6SUF/gfBsJzh8kzmQH7wAGw7tehdc7zu4zRVe550cM461FnuwuV6Tuqs30KxvEOGTsUCaPXRaHRdKgNctQwk4mSsp+hqtejzZ1L1tCzYoGNgKotgjrL3B9Gx34xVxo1fME7fPGXqNr8ApTNP4Gxn4BSx6FaNw2N4UVSKtNRbzyFFue7xA6miAv9E1gsqdBZToN1VFBtK+ESGxT0tUrT26gwxFBlqEW5/g6VaZcSGlMPNC06ceJ/hdgr6au6tldQY8xCVWOMKtgwX6SYyllCeeMXUBmO8d3wmGR/NFDGdFHxZUKBclGSkktCXh1HsTqASGTzf8D/C/KUE1CoVqiNS5Ok5IGzNT8ir7pFSpMHcdw25NX+spavzZak5EFmTwZya1ZRpD0pSckDDfYDdE5FyK8tkKTkAXXDYTpfSZBXMpKUPHBJnU3nSwh5hTFJSh7Iz1+gggtECjlRaalCkh8N4UOC8qpWXCxcQZHChcL8GIou/krq+qOS5eERW1Crf0v8qkiAZY+sMszLUvoAZLK/AOuzgfpzTJkKAAAAAElFTkSuQmCC",
        ["24x27"] = "iVBORw0KGgoAAAANSUhEUgAAABgAAAAbCAYAAABm409WAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAROSURBVEhLrZZ7TFtlGMbRbQxwiqJbMC6LS3RRWYzZXAyi8x813odGEAgUxmWDjcJKaSkrcFpKabl0lHJWaLtyL6OVFuigDBkrm9NoROPmJdFoSDSYLDHOxLlMM57X852dqQuZmNBf8uW8z/N+9+87JydqNcB/fjNCH93FYvKE7/tj+MwOhELrxeRKUE84hojWSHIZQv5uDJ4pgP+T+9F9uhy9sw3wnksm363bRAkd3iaFUWxm5Jnbh46Ze4njbqfe0zuZT8fDD4p53v82uiY8cE5b4T71JvNWhHzhDeieeksoO5iGc+pZOnYqFaFv16N37g3R6zwhE59Nngm0B6rZ4Oif3spWS8H5OPL5oln+lggz2grHxAHwAQ62iQAaR0rh9caiK7iX5hfjYB/NQps3Gfy4UqzPB2vgCr1C/OgTcIe05JhfJ3a0EuRwrEOz/yBMvhB9vJAI00A/jD2hq87ANhj7WmDsVZBpcA4WvwztY4+h+fgXsI+/JjVfDtr/OX22THROprAY1rHipeZh/5LBrYPW/jk+/CEW2q6rwiBXYOjLpfBCDCwj75HVt0Vs6wk/cuNm3QT55uOFw8qmMK1lGq3ed6jVt0+Mdc4PrumcHGo7XULsh75nAEPnnhRzetcozAPC1sw8T66TGnTP7GH+37BDkkLhACdfgG2sDN6zG4VVrIHWMcmeVMknih1r2i6g2nZZONDrk9B15RLnJJj73bBPFQqXIon5xPsScSyQLN5K8n0ZDf7ddJj6XxcbNQ5o0TFST/aJnTjcUQi90yX6Wj6TDC5CDc+JutaWsqS1nRe26jmmb0BmxxYY7YOweh6+bgSDcXCOp8Pg+gYNbiuMLjfUlkXUu3iWB9eVjRpbgLijqaiy/AxzbxK07S+hzhpknaBTKK7Ao2JdhSUWKl0fNI27mBZhbyz6Tz4Eizfhd0vvA6h3JkHTegQV5sswO5PIYY6HxroL6tavUKa/AlXLDDRHPLC4ElDPd8PsyhXegzug0tehvGp6qbBkARp9Gcx8Olr6N0nDLAfKFhUqmy5A05TDNJns96C84SIUjW5Ry/U6KAxnhdk+hfKa91FRdxRKbhPk1RupxpgKQ9tudtVZ3ZsQDj0a2uYXqcGaBnndRZRoL4GzizPBwfpZKMylKNWNo/jwbyjVBqA2DpFKnyY2/r+Ie8m1bkO1cTvKdBxK676D0vQq8iq/ppI6glzYDs6S8O9v16qAvHYPitS/UK6CqKQ6VbIjC4qUL1NO2a8wNj8uWZEF+VW7katawiGuWLIiC2Tq/chUXqIqc7xkRRbkqJqQWTEryciDjIpuZCo+k2TkQdahANLli5KMPMgoOYG0oj8pHI6RrMiCjL2fUlYBUVnVM5IVOa4V7pdRnowoJ4sgy/4eTU13SqnVg8rqFBQU/rRUkDeE/Jwu5Of9iOIDw+ybJVVZHeC47ULZLEn277QWavXTwgAbJOs/iIr6C1fVol0ww2TjAAAAAElFTkSuQmCC",
        ["24x28"] = "iVBORw0KGgoAAAANSUhEUgAAABgAAAAcCAYAAAB75n/uAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAARRSURBVEhLrZV7TFt1FMerk20Z4tymROdj8t80hpjoEv3DiNPIsviIicwB400ZUFwpXaXvW2gZLZdSKF2f9EFhIN1Gu9EWKxASfGWKSxaJ/KGJS4zG+frHGBOl3+O91zsjGdmM9JM095zvOb9z7j09uVeyGSi5ch/FlnfyNhIfFODsx8VIp7cJwVtBsZWtorkhQsHxJSmdeX8XwgtSRBZsmProOVpcvENMuTmU5A6eWarDSKKAGOZ2ROaLeR1js/cLV8/MYfjSHnhnh+FfkBLzHwrzxRB+9xBX7AHep+DsiwjOvUzLy3ncHb4q5PhnKvlr1jo+DWfcQ765nRTjflwOEW0h33IeH98QLuE2jKSegj+px+kLGrhSTvQn6hHN5K95UxV8DtzxKgyefzzrnGYF35OuRCB5jMspXAumW2412n+Ac6ooyyZ86ImdA5CPvglf1hZ1wHf+AGyTnZz/OnonQrBP95A7uQt973wK70yLePxG+LsXTQn/mPAvPsjbcCRYDMbNMIcc0Hu+FZ5S7/0G3aHfs+bIaSHHfm4GA2ePCDb359PF5R28vQ5uA3b/GV4sEV0JDcSbuMIvEHNxB0zBq+gOKGDw+mGOnIQxsArfTBufB2u0i/om1UisFsCfeQORueoNG/DAnWqEN3lIsE+N7oEpMinYBndp1hSYhNoxTzoXwXmhiNepJ7yfjF7imkzD814fPKnq69uEUPwhYSoUXtwOb+J5ii3eKQRsEyy8qTpEPyyExumBKVAj6Ho3C8PpNaiH/m46NLQN+uErMPl9MI/v47XrwOozwz1xkCQSrgE/b1esEpbACswjVdQTtMLongc72cbt/3Zi/BEYXUqw0SKu4B9kDpQQE9sKg3MKuuE6oeDo9B6hMgeMAzKYHBrR5YSx9F2IZF6CJdQIa+g4LH4VTtquorP/C2GvuSbQDfah0/4J2i3XoHM2QGNPUNdwGYZHS8EGlUhfvpcY68NQqHvQLP8ecv2jYN2F5HIJU7kBCsfvRof1CrR2G7ocz/AaVGwrTnRnoej9kQxDT0LH7oOGvQx3tJDatLVQGj+jdo0aTa0qaC0u9DiVsAd2CwX/Dfl8ecLhLuezaO8myIxjYkgC+alL0A0cJLnlCbTof4VMt4TO3hAUxiWSM4+IaTeHysq2gLE+TUx/LeRGD2T6n9Fu1vIxNHEFW02rkJm+RquWJbm+Fm9bSoWD/xeobHupzbAMmSGDGsVPkKovgWELxXBuEMZWr5yl6nb6TcXsFeXcghZNMarbfyFdb5mw37kGDZ2vUK2G8Jb2NVHKLahSKXFU8ZXo5h5UqBwoV86Lbu5BeUcU5YoV0c09KJcnUCa7Jrq5B28eT+JI0xoymXxRyi04Wvs5VdQTWhWHRSl3oEF6gupriKrKCVXHfqAO5h4xtHlI2VnCNfgO0jo/GutY1Nd9iebmOP/BEVM2BxjmMbDr3z1Qqw9w34mN3/XrkEj+AsU8qzszfIXIAAAAAElFTkSuQmCC",
        ["25x28"] = "iVBORw0KGgoAAAANSUhEUgAAABkAAAAcCAYAAACUJBTQAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAASASURBVEhLtZRtbFNlFMc7prgAUSRLANniTAhGgg5DIkE+GHT4ASNqhMxl6xx0Y+yl67puXVnb3Y6u68vadZ17aenLHZ17acco2ypDYJTBQDTTD4b4RYyY+NWgURMTdv/H514uRsLLEqm/pLnn/M9zzulzn/NcxeOC2NcbZVOBkfnnELu2meLxTFl6NES0jBYWnpTdB4KRL7Zj7Oq7GDy/AfwFozA424aJa/ksN0Ne8miISz2B2HwhIhdfFn2EZl+kQCr7ejy+nOKpdZLWm+hG/3Q7gmfDCJ7fLWpLQhwrEE4WsKSXJD8wtYL4WYNoY/DiXgqcewbByVcQ/GwnPLENcAzdpN7JMik+MbdefFLqxyziuGWi/VAQPLMRoZkG9E9x6Es2wj0RlXT/VI30DEx/BN9EDvtZ4U9ul7SBZCvCye0In8kHP6Ncssld4AmugfdUBaxjPyEylwvfeCOcI3Z4RmzEJ9fBMczDEX0dztg8eqf3kH14G9yx7yk8UyCXuJ9/dyeFIoP4VJ5ooyf5DjwnpvFJ4kO0Bv6AeeA9ao/uR1tEENrCv8M5+hY80xvYmq/gPSm9ZsSuroHv9FOifQ80tbACQ3Nvy64C3qkd6EroJfso3yccDZ5Eq9+5aA2pYfRfgmv0UwROvyHF7UNn0XViJ0JshMPnStm07aPAQyYTgZm97P2q7o4g2gaHYTi+Kb5/fybbQQLt4U6Y+yBYjg1JCQyY+jni/MSa+OE/2yHWkEMKRBK5Ui1xW7f9p3axScoWA2QftaB3spb4z7dC17WPvaJxKYELbkSz5xbpPYTOsS13tP43Yer9ha2pJHvyWVETEacSjmNd8Md23BFS7D4MTHwAW+g7WAJauAYrWeIVdqgu8TKy4rWCuX+MXPw66BwJ6N03pDyupwCmngvEDeSxf5vJbvkqqSADJo8Tlm6V7LLF8dQqRM/shj1yELZwFVx8DRoc8zjiFZi/mUiRwZrugaHrSzS7r6OhYwoGdyNaPBNwH38VnaHD8PBSQejbX4NGP4DDmpuob1mP7uBadEZXSo0eBJrc42h0xsB5SiTf2PMCtLZvoLULaHSNSVqjywazL8ImMwsacw903CXU6rQ4VG2CqaMXtm4NefnV4tp7EA8KRuvzZPfmkbZ9AWrLLeL5LDEGTUcRdM7Loi2oLVaqsxC0XDeabLOoN/Os2XIxtiTiHQHn3sR2UIpmWwvU3HVB03YFvqGnWZO9qLb8jKrWm6htvbxYY2iAzqIkg32bnP7fEeq4DtSYbqBcn0R5M1DLVcuh9IJqYzGp9IRSTUiW/h+grEsJFU0zcPflylL6QWHdD1DWfwuf7/7vUjpANLoShdo/oWwqlKX0A7UjB0W6v1Bpypel9IPD3BYqYQdfYfznS512UGveSaXNtFim+1iW0g8qjuyi0npCmcYkS+kHKnUVFZcTig9ek6X0ArU+h5Qlv5KyiOhAKTuXCpscSg/k9a7GoapLUB24ikqVVShTJqBS/Xa7oel9ecnjQ5w7G6Z7xxY221pqadkqu0ugUPwNisK6Xv0zDfUAAAAASUVORK5CYII=",
        ["25x29"] = "iVBORw0KGgoAAAANSUhEUgAAABkAAAAdCAYAAABfeMd1AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAS4SURBVEhLtZZtbJNVFMcrMEMAdYOJxMQ4xIBLSBRFPxCRGJIZQlBQtrkhY++wbLNb13Yvbfd0bdetW8vatazt2m1dt1LbdYy9MNgmdJMX/bDIBxRjosGoYDRg/ABf2Po/3ufZE8SIsoT6S5485/zvPfc+99xzmkoeFYS+WC+aEgrMJlPk4ksUDi8Vpf+GOG6JaP4r6Jt+HcHz71NPNBG+s3L4zjVh4MLWxcQKkHs2AaFLGQhe2CD4XVMvwHNpNYVpKXqn1vAanMN6OEeV8Ez2o3Myg9ceCnHhx9E9to3cI8m8D//EWvR8qhTsvpndFDifBM9YKnWNvElNgSQ091/HsREVH0ezsyv4eUS0hD2P8fYD4QfhPbWVPKe1884ROZzj+2E92c6PofNUkfB2ju4j51AK7IPV8+2RzAVtrADe8TSMf/Y0ek+/RxwtLl2wDWyBdbgVDcEb10dmV8AWqYVl4CNYQw3oGFyL1qCLAtFktIYjsI9KyRxIhiV8Bd1nhI0XBUWvLeffsAxXsc0ccJ7cB633LrSdBTCFdkDbdYP5v8EUrCYJy4Bl8CLbJEcIZvB3J5p/wfK/EsHpVNFlJxlJmzs6uF+wDf6JWGO3DRpXLwy+XVC7ImgKfDdv/mThvlqCHlgiHwh29+lXKTCdzu5VuKO/wZcdq5JCeCfeEiUJW+g4uL4niXOmQOO8OK/vqgHn+hGc5xwNRROFORr3Lmhdd2CNcHBN2shzpobcUaFwKBpdxr9ZqboT4J18dsGeTYiZQ3Z0jL5D0cuJUNpVqHdphLF6dzpU9m9I5SAYfe/yGv8BUDlusTmT1BbZy9L6DK/zwNyVBe9AmlBpfHfCMZABY7eDBTxPjf69MZPfB9tgKUnbEmOc+wS7h4XKkjVdJXnLH7xNXM9yqG1jqHdU8v79QGfPht7hYdkRTxIOr5rrHt8TM3jPxvSeEEy+NshMv7PgL8kxtk44qdrupbo2H6otx6E0j1GLYx1UR4fn9R0lt3vC69Den0lDlxfSp6x7I1ZRN0OS+7qeuOgy9J4QOpgHrf6V0Fh3ssXmoDDnw2zbIug1Zg3kzXch1X8PRetXqLXsQMMx9thnYPG/CKUuFXLtKMqrLqDoyGWojQ1obj8Mq+deCv8BS9UrsUrj17EqQ58oSVDRWAd5y03oO9ezLl+Fcu01KI1lqNLnQar+AXJOKGHhQxssb6PRuvmB3S9Umap5G7TmTMh0J0nZQqhqFH6X2Cb7Ua47SxWGYpTW/4rD1b+gUhuCsvE4FLpNwgKLhb8wqE2bSNP0Gip1OfhY+zMq9OUo5QqptIFQomG+YQ/8/pViyKODcv0GlNR9i3zFHeTJrlKz+ylxKL7AZHoCubKfkFdpuddk/wfILo+iUH4V5mPPiVJ8YVWyBBnSmzhQMSRK8YfaehLxoew2cmu3i1L8IWlTCrKq5lDMbRWl+IMy3ct0sJpQVLdblOIPyjTbKUdJ87myQlGKPyhW7KQcKSG3zCBK8QdFpXLKziNk517hK02U4wdkso04eGCODmYR5R8iFBQ4xaH4AM6yGsUln7OFp3CkWIH8Q30oLLxFCkW6OOXRgdG4BmrdvT8YPNTRkYRabrPoPgSJ5E9LmeKylLxFJAAAAABJRU5ErkJggg==",
        ["25x30"] = "iVBORw0KGgoAAAANSUhEUgAAABkAAAAeCAYAAADZ7LXbAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAS2SURBVEhLtZVfbNNVFMcHZgSUIAqoiWJMihI0KkIMQQgaDURiIkQetkm2kf1n3bp1Xce6tf31z2i7tuto99u6ru3a/YHZbqxsjG1lg2VkmbgUX+TJRA17QH0xir5I0u/x/q4/jCRmQKifl98933Puuefee25+WY8LxVMvE9EqafxLfOZpxBa2Uzz+BHc+iHsTVwID87swtJBD8ZtrEJ2rQt9V193Ywl4SaLUcsjIUSGVj+MvPEJ19UbIxNL+VInMbSRBWY2ByA48JTjTCP1GO0OWzCM6WS3MkfUVuCvE16L30JtsFrwR9M68hPKvh4/5rH1NgbjOCY9soPL6fhMjatGPwNsRxH7qSz0kx91jxFHiVocmPEJpqIf/ECXRP7ULXhI37QskT0hfdFz6BOLYN3pGTaB/Rcs1/6SBFpo+y5Nk0MPPBQ90JdU08g47EMXjHhmA+d0vSIJ5vgnhhDzpGdPDGtsAT65IqhnPYho4xDytwDTzxaQpPlvEkjwJciR6IE2r4RvPI0vsrzMEG+M6/TZZwCqbQdbSeG5LiyDMShyvmW/Fe2KWupcTcRj7OylqFzslDf7YndiK2uA72s0twDWqg91+BLbQXzcEzZBsk2AYSUjzc8Ya0a9jO57I8rEkOIZl8SrLvg7dhaLYCvfNbJRun2ZE4h3v52Bw4DKN/CaYeLcw9STIGUuzoDkgNAmtUAUvwB/IljqJnpg7BaScFk7ulef/w706A/+Kr5LvgoMjUK9zWdXdCH/qUjw1+C0zdF8kUIFhC/MIl0CwusB3+Bs9wG/wzR+D9u73hHVJQeHQ/z8934B/Ng/vcQe609heTb9TB+v8I6p1vQQhcg2PgJe7TOO+gvvUua+1N3DaIehg7F9ES5W/pHnB07iC7P07tQ7xYtgh7G4Hxw2gJ/siOIozWqB6n2r6FNRih8dSTbJH3YOicg6HjIFs0jAb3DZ5If0YDo2+Ed1h0VMHez/M8IQNN9n4YXHtkkwnsgtB3+X04B/fB3vsh7JFj0LSeJaNILPm78Ho3oNmrgM5zHQ3On9O11mk0tgXR6GZdF9uWtgfa4YwW8FwNllyotDMoVd6memEnHOIb1B7hzfSfsIo7oXEkyeDhfU+CuB7q01dI6yRoXSKP0di7ofd4qawsGzX6EWiMV6FUH8NJVTH09g7YfFVSkVLsffBX3+xUwOreCrV1EdXCneW22DrJhxpbDuocV/m42uwklYlQa+qA9vRXUOv9kv5Q8Deid+wgwV2G+hYrVML3aZV5nlKUjeqWI6g0LaPSeAtVxhtQNulQZymhRvv9LfuoUCCQDZUxDKXhG5Sc6qeKZiKlYJLdmQWVTWYqa6J0QU1clv4fUFi7SGXaKDnFF2Qp8yBP9XW6UL2MtrZnZSmzUIr9KXNqf8fn6hZZyjzQebcgt+4PFOnfkaXMg2qrAnkaoNywT5YyD6kMuym/kahId1SWMg8qmw9QgZZQqKmQpcyD0vpDlK8iFCjdspR5UFRhprxCwvHC76RfsixnDiiVu6gwnyg/l6iYLVRU9IXsygzkdm9GeeUSSkoSUJ6sQPEJP0pLfoJWe1wOeXxgs22C1aqQTQ6J8fXQCa/L5gPIyvoLrUjwE70vnncAAAAASUVORK5CYII=",
        ["26x30"] = "iVBORw0KGgoAAAANSUhEUgAAABoAAAAeCAYAAAAy2w7YAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAATmSURBVEhLtZZ7bFNlGMYLgsZFBBIhAREjGEVEwEuIRpCLGlEiGINYhuO2dWVbKevasa7retaupe162ei2tmft2LoLsG7s0pXCHKMoCyKZIBfRQEI0yj9CWIiaKKzP6zmHA8FLsiWsv3/O9zzvdzvv+c57juRBoYGB8RQemClKCfb2T0fXyWdIIhkjWsNDRMN2RtPxdHSefZ5Cx2eivs+YCMVLqG1gjhgeGWg78SY1H1/Mt6+ykRQ0xJ8V/M7+Cfwm0NAzNVETdcLbnYXAkRYEelfy8WEhhhmL+kMvojH2uGhJUPt5KdXFJ6Hx5Izbe/o+uONF1/FXsjdnwtP+E3xRuaCJxvHXEUF10YWJ4GETamLb4etehOqoCf7Y7L8CsfkIHlrF90F113ZhU7tbD5ItJDwfsFE5GvoWIHZ6CkK9b/DesBA7MB6eAytQ2WmB9cDvMLYuobrInKHycCG8HUvga18H5763UdG+g0vtZLjau7i7Wg+dfxo35gya+t4Spxo5cHCTujoOoPWr+TDVHkFJ4BpaTjyK0rpGGNhumENXYW9Jg71zAlyt58kZzhSH/j/8XVBk4AlRcvrwHHi6Phba9tYS7Aodhbk2F3pfH4L9E6DzDcHefJ1baCvfB45wN5xt7wlt7pBg77F3KRx+mNf/gDMfwp7eTRToeVW0uMEtfioLL6RMdjyKfZeHjAEFirwdVBI4BuMeFrHzs4V+xT4NSmu/hvfg+wge1SHYY757Qu9x/7tC5R2TuBxXcgfgBVzCIyio/pD0bD0fg96zAMaaQ4kC5wUUem5T5GqK4Ffve4r0XoLB/y2qInp4e1YQExdOH7z756Gu63W+fSdlbPsncDetEYLG+uVwtXjgOyijAnYiDL4YTIFUIaartJOphlBUVcFr4t+tIs8pmIJ2Xt8PLNVLYfXvg79xmmAIJywYXQ5L7Y8JxtuJiuZsaMuvgPG3wbV/OTFsChjffu6OHLA2LIC+8k+Y6xeRjdtE8e5ulHiz+Hlu+Vtfo/AF4ZlwWRoLnbUbpY6neS1AkUjKrVBsKTmbF1NpYBmcjauR77ASU03QujUIBrkqIBkDXbkbBc6foTTd5DZShELnCejcq+CqWwkb66EKbnw8Pg75JWpsz/sGcgWXYstcOLzziGUnisv9F+x0SaGyfkeMW3t3Z8h3ZnALAapdN7g0viKUoXzbZVjYpZSlnQUVcxpqQwjZuWuQrVLA6PAMWTxyqqp6TJj034CxzQBjnw5tmZEKHASVSSqGJFCavyemajFp3bOQVXwF2wqvQ2N2Q1N6CSqDTOw2MqAzTyOmbPOQzpaLHH0/FIZB0pa9I8TkReeQZTiTyGFuILuoGUqdAhpLKnSuJ4XBDwLlmT6CongQSsaDjXmDkGl/IU3ZQjE8uiDP9DLSNb/SJhVBzcwV7eQAWf5qpClv3mYcy/jqLdqjD7bmb6AtWu5wMLmilRzwmcaIVM1vpLVOFq3kgA07myBVHxZl8sB6dQ9S8+KiTB6Q5p6CVHlRlMkDnyrOYe22a3zRFK3kgLUZP2BdRoIrkve+xKMObFz9k6b9QdI0gixbLdqji1ClN235krZuJEqTEm3eSMjZMbJfqpHCV4CEUmWGLPPiUGZGAbbJ1MhI/yIhl58Fw0wVuz04wk+L3vSSKO/BLfIcLJYpohwGieRv4jgB2adolWkAAAAASUVORK5CYII=",
        ["26x31"] = "iVBORw0KGgoAAAANSUhEUgAAABoAAAAfCAYAAAD5h919AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAT8SURBVEhLtZZtTFNXGMeLL0S3+WG+Tv2g0WUzk+g2jVnilmVbnHHJshejiAZBUItAgQEKpaW3lJa2lBYtpS+UQnkRpaW8U1CB6lSyCYwYzZb5YVmyfdiyZbot2TTA/9m5hxuXLC5opL8vff7/57nn9J77nHOv7GmhAM1Hz8RaScrQ+vkKtI2vI5ksRrLmBjRdTUHoRtzvDZeWoX5YhYbhMoSux0npxwNtIzsRvP6aGFN9ZBGah9bxOBJZREQxaP9yGWr7SuDsOwjvpQ7UDh4Q87NCgjCP6vvXS1KGkZHF8A2WkSPyHFqurYH/8h7u1/V/xCcyNyWgquMnVPdq0DqymF/0OJCMYsgXfhO+gVL4+vfDO7hqyhXOh3fgRfiHNrNJZyaq7lLw38pAD8rP7+Sxu/tDNF18g25TLDVfeFX0ZgVN/atR3XkEjk4PTKG7EIJb4AzFMS+NzkXWw92eBHPLdtjbBV5v66giZ28hbTu+EM6uXjRc3M0HehJg6ihFRUcNwqMboau7hFLf13CHVsPgt0Lrs6KsaRTlrRW81hIYhDXgou6xZ/jFj4ICgfls3edJUkaegU2oDm8RY1hC9bCcc0DnNUDlvMnzKtc9MjYTdPXumZqgE7ZQqRiL4PzVrWzMWEn+C3nGFqIxcoA8keWihqXxWVS01bAlWwm9fy00nj+ntN4kFLuD0NeZofF+gcbhvbxW37AbZQ1XILZ43dAHqL1Qwtr8bTH3SNhDZs+iTw/rTAexpTkxpfEVizGpHcnQ+ZpRYL1G2hpCVftLoi8Cpf0HaFw/Tzu6/fAMKVnTvCL6bIXm/+3r3cCLKHA7FjVd77LOWipqmFpyUNmmgu/CHqQaVkHtHGdLt5LnVI6OaXXVfSjP9IpaZFrtcKHE8y1Kat+RLA6srUthqvHAHdzODXE/TDqC78HouwGhOg3Wszug9QygrLGc7G2bILjfn9Z6rpDOuY3Fr5OO3Y3WHc8HE6pPQWXv4gMxSIgskEKWs9WSzp4sSWZ0di6Z9Ic/gbHeihK3F9ZmI/LLv4Ha/hd0NYd5jdq1lYoqx6A+40Zu2W/Qe3eQ0maiIqsf58IbUV67F/azM7WGMysop6AQmfnDohYRG41tUlmMeFeSx4G5cwlUlcPIMbXDbH8LZvMSEjzL2R8YJYWWkGf6BYVWL69VWTuhd1p4nK9VIE8zgfSci3Q84zI0JteU0X4SFidf+v+FDdiDAss4hNO8zWmMdWa2/lfmG3g+S58OhfAjimzbkadrQU7xxP1CgTcJOw8XwGjfCr1ttagfyQO1afOUxpQ6VWRSUoGFkKHplFIyZOrG2URJUOjOU0Yx4UTBBPJLwygss/ElelJIsG1AcflOyhY+RpZ2FNmlfTjdsgpHTn1HilJCprYbeYY4tLY+/mE6G+KJAYW6l+TKezicM4k0pVVKRQdKyfUjMWuSnM7nJSs6IPXULnZHf6BInya+uyR77kHKyTRKUdFkpvpTyYoOOJRvQ/xn3/933805OHgyiIS8HklGDyTkDuFg7ogkowcSsscRr7gjyeiB+PRb2Ce/y57Rw1M6KmBf6h2KP0owV62RrLkHat3LSEh8QPGHCEfT9JI9t7DNGYuk5JuUkkiUeIAoNZkdtBm7pPTcIJ4A01m55Th2/CuckKcjXS7HsaP9kMtvsdwLUtnTwz/DBMMmST6EBON6Eir4F9PsyGT/AJZhCCRmF4MaAAAAAElFTkSuQmCC",
        ["27x31"] = "iVBORw0KGgoAAAANSUhEUgAAABsAAAAfCAYAAAAWRbZDAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAUgSURBVEhLtZZrUJRlFMdXLcsuVtZY2hhpo6ONMw7TdBEnx0s11gfTcRwSB7kICOJyE5ZdF/bdC7DLXlkWF5ZdWXBZYQEJl7uAaCjpGNNkfqvRmS6To1/qQ9YI+z+9z8NbjaUF5f6+POf8z3mf53nPc96L7EGA0NVFFBx7RnJl6LgQg5OXl0juzCCiOZJ5XxC4uBDNYyoxdx6Oj6yL+IctFDinpLaxl6SUmYGOiZjJ0PntkitD80gMecKPcfv44ON89A/smvL2ZU15BjTwDQfhP7OB6TMCDQPLEBpfILmiP1QgTrKZ28fP7WIx+HpiJr0927hmah6Fu/s8avv2Mn9WoKlnDXz9OvgH94t3sRp1fVtRP5jNY77TmXx0h9+HK7we7vZY2EOnSSbj5UZ9bzq6JpbixPDzFBxYzbR/hZUItd074eqsjDi6v4K+pYbrNZ0O8o8+CndnCXxdT8LRXo3GkVfI3rMCVV1h1Pa+S4L/ZXi6z6FlaBWfbDbA2LER5o4J6riwGrbWMhiDV1DeZKHRq0/A0HiedMeUqGz5Dub292DvXwJz6DqqOnKprW2eNMXfIUGYS57PHpZcsZ3HF5G75x1mT1WFE2BquUzVHTtQWnvzjt77GrRNSWQMkrjgrygPbOXXWNovwXmKn6XYnXPROraOjcy/C7YYAmd3ov7P2ydbuxZVJ3cyG4J3ANo6P0o9Zuh9OnH8HJUnytA5/gaPl/nrYApYxSNYLDZVPHyDOpw4G8ti9wSurqVi3avJM/oc83n9NQ1907bjaWhqh1HWYCRdPUFb/zHTGbAEXiedj8RNXMLRvjp4h3LQ2P0ii9GoeMb1p5bzRFY6sZU3s4WYD2PLh2LdreIjEE9tV+dHVDXdMHiTeMzg3YZi+20qthNMrW9xTQgsREnN99D5gqhouqspyCFu1uw9Bt/JtdOCjObgaHtcxNjwKQR3CVwtq6D3DKC80QZbKAEVrmeh9fSLd6Vi+ZGCiisoMt9gNgTnQmiqh6F2yZlP4ekH/negsfbC4ORnyOFtHujfDnOgAhq3H1UtFVA6PoHCFoloXH6eY7MtgLrKjyOOIRRbhsXFwuLG1uKIfZyEmmQEu1dOmX3pVNu+iecrK1Yhr8iFHEUr8xl/dCdrDm5IsHciSpzlkbzyH2E4GgfBGsd0KG0qFBgjyNXfFBf8htSOTbC4F6PU8TUqvR/wHIXejULNRWTKh5AlH4HW6poyuQrI6uF9cF+gsOqgqLyGImORJMmQW65HofkWKn3TZyzXXkS+vvmOwhSHfO0XVKBpY+XlsVBoAYzOWLYh5t8TsTxLoDHth9aeCHnpz8hS4xelfQWP5ZRl0iHDWeQbE5Ct/RYZiknI1adRVDFASmMGn2C2kGB+AaWWN3HYsAW5uhqxdLfuqMwbcFDIoYNaQmbJJPIMcgiWxSS0zZcuezAgR5MSyTpyG8mHf0Bq4Q1SWWf2ov2v4FDp20gpnEJKvkWSogv2yq/ggOIMTI41khQd2EOL+NyfkJj/JZzORyQ5OkBtXUZ7CgnJynhJih7I1MdiTyGQo18pSdEDacIW2qciZJeul6ToQRnq3ZSsJspQ7ZCk6EFpxcmUrCCkHj4oSdFjKlUup31yQlK2W5KiB5LSeml3AmHvvpsoK5vd7/VsQPqBfEpLIUr8iCg1kSIpSRPip+khKfzggFrYiIys60hPdyInOwH7U2zISL+GvALdX7+F/xsYDMvJ43lKcjn8V00QXv3H/8O7kMl+AzYpJkN5KKKIAAAAAElFTkSuQmCC",
        ["27x32"] = "iVBORw0KGgoAAAANSUhEUgAAABsAAAAgCAYAAADjaQM7AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAU3SURBVEhLtZZrbJNVGMfLJcglCFM+gF+4CcQYIjEBoyB8mIhiUEnknjEGW9m967oL69q+69r1urJ267p1belupbTsRndnm2MMRG5yCYEPzKgk6BdDjFGjsv4f3/Pu9RZIgLD+vrzP/3+enNNz3ufpeSWTAYWvzKP2a/NFKUHryCIKX1woyskDjdfnoHlURUTTKTC6DMcGjWg6q0Hoy6ViytNB7ReW4OT5eFFK4D39yj1baBaLKXxrhuA19m8b93Xvh/u0LOoZaEf9mQ+Z/1RQILJADCX8r52C+s+V8A68zTQ/0XZ+8jls0Ye+rvcEz9TUiZquq3D1KZh+JnCs982op7cEDUNb4e2Yi9qut+DtT58YG0wWns5IPKojm+AILof1xEXomxYxn9zdnyI0spQikdkIDi1n3hOhmt4l4+5OGao6XHB0XkNZyCD4rg4Te8IdkaOh7WWyt5jg7npH8JynPKg5dQhy26yopzuI40OvM/+ZgOlUJgwnr9LN7+JgC9lhCQZhbnLyRzwDxsZu6Bu2wHLiNqwtwjHy45fhaPVS5MpsYYLHQRLJFDEUoEBXHPkGlrEY9giH8pNBVLVuB1cHaL3xMAfjqdRPpKsn/hjzhbzylg5UtJWymCG0AEdTRfkvtCM8jS/ZeFYAguarDbZWIznb1xA3PB1a3xj0Hh2KXX4y+ndAXdsfLWscRl1vKsuHpTkD5uN+IW4eWgzP6UwcP7OZFRnzHgHunrVw92lEKSFTYAN0TRMTaKvXQl1zHnp/PnHun1BSd/nv8ifXaByUVb+h1NOP6m4f3AM18PR9wMYYCE20C7+D8DQKD//T7ahoKeKPIw2BwXWCLnJdgsHzqhBz7gIUV90hVTVB59/HPAbU1d3Q1P6IMr8CtT3/q8Jxm19BvrYNgiCOmwpX68ewNNjJ6FuGLMcLUWNDMxxtxTjash6ccytK3BdgaFjJ8pFr/BV55l8ocl8oAGicHJSOETh6XmT6v5C20oQyp16UvOH3z0RT77sw15+Paly3+d4xQ2n/FkcqbkaNx4REcN6N/I6+gqpyPwqsJ1BYfk7wi+0GaByt6L8+53d7YAVqQpuZz4BSvw4FuogoJxAKwdf5BustKg8sQEVoFZSVH6HI9g0UphvkCsSRxbIQxdbFKLTd4Hf1B2Slo3zcw+c0Cg1sqK2DyaOjW3w7qIyrKZ8LI132ANKMc+As78PsjIfN85K45KOQKTwPuea7UB6tJY19B/P4PpuFHMMg5VsJ+dYKwcuzZKHQfEmIs7lU5Gp+QAGXSemyNSTLO4DSCisMlXuI889kOY9AXPkCHDGs/FPr2ERyPSFT0ycOSSjHKI3KTWdZjJwyOeXoCFnFXSgwdkKhvQW5arWQ+LQg3zwXGvM+aKwKZKvbkaGKRuVlVmEsU5cSTS+5h3TN18jgvkeGshwydTYKjZ/Q8PB0YYLnASrzKmSXjFEW/y6Sj3goXUP8YgH2vsSUyeVBoWkeUou+oJQiQpJ8SLRjh3C/JcrvIyXPQi5XnGjHDuzOuoNDijGY7StEKzZQhX8+duWMY5+8Q7RiB/J0y2lPHuGQer1oxQ4c5tbR3nxCWulrohU7kKzeQvuVfNlzG0UrdiBVtZsO8IslF+wUrdjBV2ESJfLHeDBXJlqxA0nZckrIIEpMqxet2IHEpBH6bBdhb8LP4DjhMo0J0WSpllIOEiXsJkpKIBxIvMvf8o+/Np6Hh0XqeBxOG4tKpQYocrZBmqyFVHobcrmRfVaIaZMDdLrFj/uHZ0fJPphE+QQkkr8AHs0zvDqsakQAAAAASUVORK5CYII=",
        ["28x32"] = "iVBORw0KGgoAAAANSUhEUgAAABwAAAAgCAYAAAABtRhCAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAViSURBVEhLtZZ7bFN1FMcLAoZnBEQEJUgwGhI0gJGIikYk+AgmhABjMAc62Bhb92o31q3tbdcH64vSbuvadV3p2Ktj69gYHWOLdbgNH8NoQkRJTADRwB+QGAJssH6P9/64w0RRt7h+kqbnfM+5v3vPL79z7pWMFzh+biFxkUmiK7kb7FmCYP8c0R1fUNu7BnX9+5gd+OztaFW3E3VnMm419z3FEkYLNUZm3G/q20RtA9ME/3pp4wwc7VnAYpHIpJGKhivDHDztr6Oy2wNvt4/8kRWCPirgDc4Z8Hgmiy7/xJGN8HVlM7s6shzVPeuYXRX+EEfDs3C4bj4ONdxA2Ykm8pzaJMTGBPk7nhv2dajg79qJivCzggbfaTP7r+zcgKrutcwua5Ozf/sxK2xBp2ALwBdOoIFfp+FoxwLU9S4U5X+HXO2z4Q3v4he1w9naBl3D94KO8tA2uNs+Qu+FmXAdzyWubRqczcfZNfaWFVHXiRb+2lcGi+uXRb3tTQiemSfExgTMoTUwHLvML7QeRzrfgt5/EsYj7UOOYytRXPsJ9IFDMNVmwhS8BFPzKjhCS2FuuIayljwiekxc5r+hgYHJqDr9kmDDE34VlqYvUNq6DWp3E5Sua0xXe78mzkvQ+u7AXr8M1Z3TYWv6CSWtG4W4gLCtJJFMEN0/IQlNQH3vWv5kPs18ogn8Nu0etodSBR+6mjxoPNdQVLUZKk8HbA3voMB9K1rSUiE8EMsx1bTBHExgtnDAfKdlaIi8JviPBBWdS+DuODTSBsKxh76mE1yQNTBUrgi/hblQHO4D5xmEsYb1ngBfeRxxboKlzgvXKT8qu+wjDyKAYHAqM/hKJo70lgCcoXhYGoso0PUmi+WVuKIqj4bFCsqfiarLv0We9SryHb8Ju8B0A98aKtcgVO4+mOt38L04X9AFqLFxCuz+QhwJrX4g8Bfdd7W8B1OgFAcrVwoajNU+OJoKYQvtRb5xLjQVfVTkS2b5CoeGDD7iK9KyXFPlTCgdX0Hj5gT/r0DrCMBQzvqYQY3npyDQsQbW6jDUrit8E9ui6pIvITNdQVFFA6vSUj09qi4LQemsua/zrEehc2joYGAl9HzFysM9KCrPFNaCs24d3C3soAlQvn4r8vS1ovsAdhq9rS/DHV76uzEwF7bq56F1reW3rZ0KHcQflsUwHF4u5KLAbkWu+S7SNXeRa3Eh33YBBZYPUOxdDYMrxFf7KctTmjZCpjyFlLRBpEpDxJnXw1T6Lh10zRbi/wjkllbIzSehtChESYIDtkTK0BGyjTepoJTNTMiM30BlVzM7i6uCXHMRMm4z7d+/AjmKVOjtFhSXboHD8biQ8zcgs0yHwrAc1rJFyNSej2Zo74EreTimkKH/BVo3PxB88yiN+5ykakKWpgR5xu8g054Ax80SU0cH8cMbnPn9Yc4qh1zngJS7igztD+Aq2U2jycpLSFWdRZrmDtKUPdivKECOJhUK8xtsgf8LP5yn8pWWQqq5wf+k0cTs20g6cI9yDGN/O4wFSFVZtPcA0a5sgrRwgyjHFkqS5yMhnZ+drheJ4x5+UsQMJOWlYLd8iD+JBv6GE0U5diAx10aJCv5UcqtEKbYgIbcdcVlnRTf2RONl57BT3iy6sQdx2T8jPqdXdGMLP8gnIS7jOuKkP4pSbLnS3z8VW1JuYGvyTVy8+Oi5OJ6Q3/8Etuy+TXFJxL8nXxDl2IG07B0Un0C0bTshaW9AlGMDMjOXITERtGsH0cfbiZL5KlNTpWJ4fCG7/QmkSXuQnNKK9PQ4SKU7sWdPPfbtuwxlEfssGVf4F+cs6CyLRfchZLU+CZ1ukeiOAonkD4dkTb1E+05uAAAAAElFTkSuQmCC",
        ["28x33"] = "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",
        ["29x33"] = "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",
        ["29x34"] = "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",
        ["30x34"] = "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",
        ["30x35"] = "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",
        ["31x35"] = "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",
        ["31x36"] = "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",
        ["32x36"] = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAkCAYAAADo6zjiAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAZ8SURBVFhHvZcLbFvVGcdNq7aM51T1gYBSdWPrGENUFEG7SYNW26hASKsKStNCmzRAk5CEOG4SO37c+Jk4tuM4dpz4lThu6hA3rkMeTtK0MiBSXqEqFaKiglalY9qGBqIrbLTx/+Ock0vEY2wNav2TrPt9/3POvd85537fuVZcCdD38lLZFNAULUDy2DJSKK6SpSsHeiefw/OvPizs9NGliGY06H3FjQOvryeiuQdAicRCSr22VnYF1JW5+qQnvUh2Z0HfK6spMl7PHjQP0Rdr0ZU5yAIog33gernL3CFJmkf9k3+e7j6slyXFxeihDSyIX3Eb0dE7qXviNmF7D2jQMTyO9vQQe3gbPOkbuD4n6PHEfETTf0LXwXWyJED4oA+RQ78WdvTlQopM/EzYweFyhIdXspWaD1vsbLZ1oJ8FMNMvObmMBqeWCPvIkZ/w6yWBztQKhMas6D7sRfvwboSHfgPvoJf8o38Q7aERPUKHlgvbd8Aurm0HiuFJprjNYX0KERjS8H1HZPx+dB98QG66dOAfWA3fQAVaB4bIOUyw7c8Xurc/iI6Ru9A5eA86UhauZV2Jlyjx+k2IjV+L5oE4/CN7uX7RFtuE0OgH1JNZw/0fDZoGrVlH8giOfLiYzbQWxvDbMEdOoHn/nRfcfethib5BxvDjcCY+gqO/R4zxpB6Fs/8Ldi2nzOmrxY3+F99NE5qaWoDwxHrZVbCZJdHU13Oxg70j2raj0PvfFbop2kPGTqKGHoKlOzzTN3kPnPvPIZCeXXoazCyhxNSNsvt9ED+0HPHJjbKr4IUD7lRe1pVs4D6sLyzP1kfOwxwMQArvgiHwEsuGm6iundC47wWE0mYxLvHOQjTFT7LZPyTGpdOL0DmRNx07rKRU5qdc+6+IlAuMqdExlidLAjTGM7Dsu0/Ylo5HoGv7DO7+36POexbG0DswRkbpNM0uMXTtbui8/0JLQoW2dCgbnEggMqYlqesStoF1Ym/8ANvbexEbu51rqG0zkDaQEB0YbOmbYQ6PQGX/gOqD9HXaceCI30/mToK69WM4e9tZ28NwjS2Wm3lhmz/tf/4p9KZ/PiPwNImNbUJrXwUlMtdxDebYRjT29CM8WoyW1BaUW5eyh34Ea/QxMYZVR9Q2/x1q1zR0vgmuceCILWMz/wS2rr3wjy+T5VnE1lj9I3B0lvFAZJk1sNIKZ09T1hz8GwxtRSyn76D6wBQMfj3bywCraItgCt2B+uAxmIIOPgZ6byVZI8QyoUT4UvBWpp2AvrWG+zP5n/7WoQRdkwcGp0jPWSgQWMAq32YEh2oh+ePsQTG4452ocR0llZ3YDd//j7P3l6Iv3x69LwW95zh0LRLUzVlq6llDkvdB1Lk/hMGzHX2jq9EU+h1a9toQHbqFj4MrtBhKzRMorz7D/a+ZPR1JSiwUxjcQs5Z8dWQMEKrcD8Hq2QCtc4Vo03pMpHYRSrRZKG1vse34J9M2iTaj7zCs7f2whmYqpcZqQZXhFIrLzqLomX/QHl0UFo+GnP5n4PH8/7Nieo9TD1XjX9nD20hyPyjLimlNyxOktLLgGs7A1P4LrrFV02Sr7Wd5qkHrWIWq+uOoNh4ntWmtOCG15hVQ1+9kk3kW9pkxPwhJziWos9/Lo0R1Q5DUToLSJOoBhwKD16DC9uUFU4jffAEqrS6qsrFVqTkGpTGJ2oZPoTIFSaJ58pC5QVLgGvbSbEO9y5qtsfhQqv0LPWdi6eUoFe3OfUuyu7X/RrF+FKXSeZTqz6FE3TVdoZOgNO+GruFucaPLwUyBYjNWmQup0kRZpcmPGucfqUBFVGIglLMXJZD44RJ7OYHSsg4ldZ+Jh++oJCrTNspNuQOS/WYUKk9gezmwN31DTj42vwsKqppZAJ/A0FBOjY25Wf5vgh17krSzllCpt8lSbkF+1VvIV30OTYsoODmF5f18bFV9ygKIy1JuYSfZjcirAp6s7pCl3AKzbyXl7yHsqB6QpdxCdU1raBsLYFvlq7KUW1Bj/i3lVxC2lp7ih4ws5w6UaTdSXjEL4OkvEOn71kdHTkCxsoK2FhL/oURZKMu5QXzdFBScose2EG3ZTCjY+THMjlVy85WFnYoLUfTUG/T0LsL2vAv05FaiogJC0a73oFRe+p/PH4P4k6LR16H02UlUVBTB4VhFev1aKi1Vo6TkTdSoJf4hKne//IgA7PabZfd7wGK5Ze4BKBRfAa5bIKlfgpBWAAAAAElFTkSuQmCC",
        ["32x37"] = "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",
        ["32x38"] = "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",
        ["33x38"] = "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",
        ["33x39"] = "iVBORw0KGgoAAAANSUhEUgAAACEAAAAnCAYAAACBvSFyAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAbvSURBVFhHvZd7TFv3Fcfpkr7UjC6rMnXtWq1LKq1T261Tq21Vkz26VzqtS7WmaSCkJAQC8YCAbYKN33Zs/AIbPwEbg8GAzZuAQwjEpElpMqWb0qyKShc12jJNqyql2T97xPd79ru/XNKitGvDhj8S4pzv79x7z/39zvndn/NWCkpl1kgmh/T6zyF9Kl9yVxakF26n/vlGSp15UPQ/SJxYi/hcHfpPuCl1+ls8aDkgOX+/ZF5HfDPJXAJis0UUmynmdnSuiuLH56grU4/2qS/ygOWCgVMb0X9ST5nMau53p/PRMfsj0SaiWyhx9GuiLYLwWAKhsRJEZo4KsbkUAlMPSEM3B9rHNrAH3iG5HESOWBCdfonbyfkN2c7ZnaJNsYl7EZ2Ucd1z6GFypwjBQ8cRnNwsaiLUeuZWyfzsoCv9BKJTIcSPlbB1vJdrHVNPIzJt5XZkdhMiRwtFm3wjP4B/rEK0BU8yjqahmGiLIHTom4jPsHvQKnQf/zKSM9+Qhj4b5Gdv2DF9AKHxPgTGe4Wm0Wk4hgPiGHxDzyM8ruR227gSwZGNZEusRcvQm2x5VnE9mN6N8KE0OVJsptLrhMjhCOJHHhLHbhraunUVWoY3o3HkDRj7Loo18O9o+hk4k1PwDDwOb2qSUqlVsPdq4Ow3UYZWU/NIJ9zD59F19B724LtY7AW0Tc5g+PQ90m2XB5/SptHzFJwoQ2LuezBGhuBKAqYOmzgOU+wcVL5R9v8ie+g7LJEvZPSZ1WgeegctY31/qkneyW/0abA3uk0yOZSXdws6Zn4C3+STos+m+AnY+s/D3mND88BmMseIPKkHyTX4dTLHifTtxJPwpteJ8YIjNQ7X0KBoL4KB155me8jdknsj6D6Vj94Tuz9azfAm18E9eGSx1WDpaiB7D8GXfExQB/541dr5UxijfdC2n0NPRoN45lEe50oUorHngmiLoGfuMVbsDvTMFiy2+ieCUPpFtE3xLlgEtoQOlkSL5OZBH/4djO06GFqbBW3oL9CFsmz6r++GlPnbGqj9l6HxvQ7PcDsChw+zfWUAHUd+KYVwxPqSzBsh/zgrrMFf/7Nr+hHRR3XzI1AFL7GL+C6JhpaHoAu/DUO4i4xtBF3bkKgvAmNbmCydBG3oHDyDcvZiS1oTzvhdCKf2U2zkq1zg6x6f+jl8qUq2CfHi+UdD53pY46+yvaEALSNqUYPGn4EpEhFtEWiCTlI1E6k8BFffs5KcxxLbxhOzdiokaQmIjH4e1uDJrDO6a8lM6MUvnCOuh63jbdIHtvC2OhiNw9BmExy9nn/Z4mzTYdkb2o7B1D4Kb3c+q5u7oXQASuf7lHmX764wBjdD03IZ2sD3RV+cObiXdgU0zl4Ym1sl9xq89WITv2AbSgMMobOCLvQGPH1jgtrzB1I4WcUHz6Cxc5cUngedP8D+LpGpdQvk9rM44D7Jdb1vDxqa/wpbeBNGp++DvePbCPapxe8Mv5ABlfFZ1GrfktwPEaeEBX4FgZEHrq85yx769g1Qez1kjRKUbg0Fg2th8X6Xj2t81dTAlqHanEWl4ZRQ39QHjec9aFjtOOOPwtbaT7a2TjabvFWzattOyLVvUnkloaTsfSh122D1fwcu38/I719y7vhYoPK4UWu/AkPLNuhclZLMEvE8h/2Wy1RjZUm6LsIcuNbCSnsC9c5LmJ+/k/Sp26A0jQpK0wfYry3Hb/ZvRJW8BnWGCcHiGYAj9AI7Enxyu350EGpPGIrGK5BbEpLEEaqsMSgclyQ3DwqXjKqMLCnLbtQ1vgyF5c+o0Z2F2bW8zznp/WtIbSuDwS2H2r6PKnVE1SaCyvVhJ1QdjAoy02uk9zzDluYY1RwkoaTmKiobFlBrfgsqm1P8rkjhywN6bz6Zm36MeuuurNwgR5WOPcjCEnEX8PF9hm6hVJ2lKqbJDO9mFaYCmL3rxev4DVYK1Bh1pGwkoVLvoWL5GSpTESvOBBYWbpdCcgOqdXupooFoRzVhd+3vJTn3ZGuNW6mUzUJpHcvmWmvnHKjd9/OZkNUnYbI/L8m5hdXGD6mgllBc+x4s7ht+EuQE7NMVUrGWsOuAU5JyD0oa6mgHqwmFY70k5R68Ut9EBXUEZ/BLkpR7sKMuTkX1BL3z5n5L/D9BkWKCJyE3b5Kk3IOdta9SoYJQrnpZknIPCmWnqZDtE+VKuSTlHhSULtC2PWzblvVKUm4RixGFxVfpV1sJha/8nfS2a6fmXMGPg3v2ZGj7S0QvbiHazhLZWzrP9P/t3HAzoKwiTBXlhKLtV1Cy8wIVbSeq2Mtqo9wnhawsOGhnZ8Ta16mqqgw+333s7W+FVvtUVibTobr6t7DY+W/WFQXe/35i+rTxjycv7z/2NnBgV6G5/AAAAABJRU5ErkJggg==",
        ["34x39"] = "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",
        ["34x40"] = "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",
        ["35x40"] = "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",
        ["35x41"] = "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",
        ["36x41"] = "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",
        ["36x42"] = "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",
        ["37x42"] = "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",
        ["37x43"] = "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",
        ["38x43"] = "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",
        ["38x44"] = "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",
        ["38x45"] = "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",
        ["39x45"] = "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",
        ["39x46"] = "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",
        ["40x46"] = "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",
        ["40x47"] = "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",
        ["41x47"] = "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",
        ["41x48"] = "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",
        ["42x48"] = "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",
        ["42x49"] = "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",
        ["43x49"] = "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",
        ["43x50"] = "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",
        ["44x50"] = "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",
        ["44x51"] = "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",
        ["44x52"] = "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",
        ["45x52"] = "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",
        ["45x53"] = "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",
        ["46x53"] = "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",
        ["46x54"] = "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",
        ["47x54"] = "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",
        ["47x55"] = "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",
        ["48x55"] = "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",
        ["48x56"] = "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",
        ["49x56"] = "iVBORw0KGgoAAAANSUhEUgAAADEAAAA4CAYAAABUkxDUAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAwGSURBVGhD7ZoJdJTVFcdHRXFD1Kq10toqLsceq9VWK9oV9VgXEJfSKCBLCIQlC1kmk2Qmk3WWzL5kJplMMkkmIcmE7CQkJBIUSBAROQqy6FHaalW0cMSjJSTzv73f52M0ghtCy5zT3zk5+e59dybvvnffvfd9oPg/3xMiGoemLcvQOHipUEXAxl0T0L7tUbS8MJPHzxPq0w80DLahfoOVnTlDqBTUseFq1G5yofGFV9C+1TvcMHg7abVniuGTB7q7x3/xD58IFOifgYq1LwiR5YGLEdxkRePmD1A32ITy/lvE0KlB2n40bzGiffNUoYpAob6JR+r6pghRRnI4FAqdJUSZcFVPP5V3/lF6xsoNy1A7dACBDa+icv3vZIP/BhyrN6D2ub28YvcLlQyq19/Eq6oSogyCax9GdfdtQpQWYVLYtepTOBrt8KzeiYp1h1C7USmGTy7kDl2Iys7rhXgM8PbMCvt6XxKiDGqffwRV6zKEKIPAmpJhT9vnTlhCanK2EzlbCL4eK5k7LhNDMqQdGCcevz8UCJyLqtXqcGBtNYLP/1yoIyDYfRH8vXv594+Finfi+QRUD8QLUUFlHefD29kNf9sESUbv9gtgbToIy6ptqBm4TjYSoG3jBDRtjOffVwmVAu2D19GXQvGEGC3tSuXQ2Y7agY5RX08cfL3XSHqO9TNR0vU2PL03y4ZM2Ndthq8rTogKOFfdA1fLaiEq4G5eAU/n6KGK7suFSgaVPXeTp30rqnseESoF/GvisbJv7vdNIhGoLDQRFWuWwdm8Ac6W/WF3+27o69eSoZngWXuXMFOgpDkAT5tRiAqUdxajtM0kPZOWnXaseg8lbWZ5UIDK/iRU9B2Gu2WmUPGO9iXA39UGdpYUipPjxBeBrfFGuFr10DWOUHEXwdSeKemJFGfA2a7kie6R5dCOc3hib8PXLTtJ5oYZZGOna3qvkGT+fQ2cqzuotF86G5/vgHFlPJX1EKr7N6Nh459O2k4cD5RunAxz1z5Y29+R5VWbfo/K3qkorD4MQzBA+uD6sL7mDdmYgaF2MwqrnuVJnQ1XWwrMjR+To4PI2nafMFGMultTycdOWVa9hJp1vxHqk8uXqydnqFvJP0C8A7Eo7ZhGZV0zoKsuIFMDkbGOUNywWLI7XLf+etLXEtKte5Dl2kc6ftbXDcPXGakLcHYspupBQtmaanTvHS/UJxcpNlG7/kHy98wQKhnYOjNhbBrh1U+GtdGMzR9ehNyyEWR7DqN7m3yAUdyoo7wqIo2PkOH4BHmBMOytD8lfwMDVMYVK+wiuroBQjQFNQ7dg5dAPhfjNSMUITZuPWznJPXAhzK2DsDYvEyoZPuRbkB84AH1giyyrvX3I8Y2g990LOHzGIcf/LmkrCfaWGpSv2QZ3q7xDErT1nfNha36bQ+hVoRoDh5USoQ1WBDdfJFTfDJVtPRt1z7vh71sgVGOAuelusrcSSrsnCxWfj+7JyK88QgV+oo6tl/Gk48gSohFzwwOcCJaQjQtbTqVNPjd1zz4jPibDO+glB4/7n71RqDi9rr1qtO65WdwBDHF4lZ1QAYSp+QquAW/yl90rVGOArm57uDDYIEQZGKpmcgYiyguoUP/cTySHoHLsRnbJQehq9nOcH7OScHT8gQoCfFZMb8FalwR7czPrXoe7+1/cjrzCqfa4C/mt4Ur7ELxdH0hNnVR5hVoGKk9iOKcSZBu4WKhkkFXiQ2Fg9Ej1wK+R5XyL0oqJCjiMLKFUYRIBezEe+RW7KIVtMh1ElgbisNoAe6eSfAO/FGbHgIY1t6Oqe2yXSwMD46QfIY4hbAr1cLw3orF/EhceO4eK7AzUpb+gIs4w+eVjJie3GdqyA8gpHUKGZQelGQla34fH3QV9lY10AaLsEkJhsIZbmEjlPx7SHGGpqkBpqJfq1/xMqD+Di9KFFOw1wNdhJuuqa4VaBtqa68jcRGSu+y3Ku5aHHS0bpTMjjZHaEyIjO2KtH5MEkOdPIW0pYXkuKNtJ0AU9YigCiipmkr6GUODfyW3IA0L9lci1xeTfBH3ZTqywHP+mh/LGS8lWXwVH00FytxjY63PFEKfHWjssDe/Lz/q6oVFdbZr0TFs5Aeir66m4nmCsjTR9KO+5FJmOg5SYyynVw2mzeWy7bii/n/QcYtrS1fBvlBvDbwJam590bs5u5V+fZtnbs2AKusnCRSrL+Q+Ya5UoCc1HUfkS0vCWazyVMNbNgrF6SHxEBrqqNDLwqhb5O/7tqJczFk/QRyqL9D0fUcfuSKuN/NLHSccZrMhXJVQyFFp95Yi/dQbfRSKLdxQYvHdSPp8ZdfE8oToWrOy+DcFeEzdrvZwO1/EfHuCY7oOpdhNnjD3I9XxMK/RESp6UyrwjnOt56+jZOAoKPFOhcQ2H1a4RFHiVo/kViyjLxk7YdwoTBQrLNaSv4HNUYpNlV10KhbjuGCrvhzM4OFLadC8v5Jg+iQKhK5GmfhGpmjELdwxobDwPwTU/IltgTKY5yiFz3WXILZ+PbNt7lGmhcJpxFFX9k+QKXuT8vO3W+W5AtvM1yvUSEvI+lcIJaYYXSeu5D2rnEOnYgVy3VrYt8t8c1pU1wVTxJApL91O+51fylzBSRIxqzIt44i/T0kSihfGEuKXrUGCSrwASBwxlE8lTce137nBR1TIZuSWvU6aTRpU2ueJCa+kmrS3ivHxRynZ2yKl1cRZhceYopRg4A/FntJ5Fwow/58yCxrEL+e79KPZH7uQwOO6CquBl0hQTlqXt5sm3Ii7+RcQnHKE0DYUzC/ei0DoIk7cfdu+Ys/atgaH+JmTYDyDTNozi6ilQGVdD64jcJ44CjdtPSQVES3O4V7Ie4kL4oBiSVvoc3qFdpLZzE1g+Tai5xhQnU2oeUVouO2yOOCwBi3cSsvRPQGssRJErAS5/5PZ3QkDnnwK17TCWaw8hXf/30Rz7XDEU4RNv4yRKKCSkGj6Ct/lWoVZI9QIZtk5KN7BzxnRZZym/kxejmbJ49VfkvDZc6P7KQnfCSO03tMV/HsnQTyWV/pLPdK4/IkH7KS3XctzrnpUNvwC5Q1fSct6JJP1WWear7Ije/wSSi/ZQvJpoXjLXkcx9SNB8SpkmTsVSJtOvRDD47Zu87wqyiydDXeylQtt6qHRDSC98jhJziJZkEyXmETLNJcJU5rDRfyMtz+czoXmNdy0jnKJ/lZKKiBL4sC9K/wgJWduRqO4NJ2p8SClKgsl9ai5Ax4P0nkuGs4y386o9PJqumwVloRVLs/eTkkMh09rJDdsPJDtovPdQPDv5TApRHK+85FBS/hvItcdKuyR/2ekEXCuvQnJuj+xIWtHrR/JcU5BpiaHFPPmnlnGWyuYu1Rik1rHN4mmHFPNIKQhScj7n9XTCvJS36aklnz0r9V5hFh1AqcujRSqiGN6BmKV8JjL2SMVLDEcPyDbNx/y0IzRnBVdujVWoow8sSN1OsRmc9/NjYDA/AK1JftcUNWDv3vF8JvYhJiGMZHUJVPlrudacI4ajA7KXXY1nUocxLS5McUpOvUWR15NRAzT2O2hWKtHjiYSFqlf4YJ+615CnCmSZptFTSq4RnF4zDdG3CxJc8OJoNhe4mLR90ktloY4ukFiQRbPVXPBUX38bO53BkhwHxagkJ3ZLlVyoo4vwYk0DPZnKTijfp76+iUIdXSAuu58eT6LwHE6zJv9PhTq6QFzmNprBvdPsFILGdIdQRw9yN7tQuZumxxHN4ttbum66GIoeduzYcQ7mJb9J0xfwTnCxS9UuFUPRAw0MXIjZy96j6c8QPR1PSFQ5xVD0QFbPtZgdf4SmPcVtxxxC3PIdYih6QLomnuYuJJr+JNG0J4jmxvLNTh09rQccFZcjfsnfaOZfeBdmED3GP08+QYiPPwCHI/JPY6ctUqeKxOQBejqGJ/8I0czH2IFHP3ueFUNIStrGNqd3H4WlCXaK5TCaM5sodh634Av+iYXzhyl2Lt+1/0q0YD5fVRNcwvz0AwVFSyiVr6KxcTtJqTKgqOgetLVNgN1+PTIyFvIurMKC2PcplVuR3IJjXnn+z5FfcRYUJ8BgeIDD5SvfalAgcDFp82egULf8lPyfvuhGofgPJZclQiviDHQAAAAASUVORK5CYII=",
        ["49x57"] = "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",
        ["50x57"] = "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",
        ["50x58"] = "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",
        ["51x58"] = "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",
        ["51x59"] = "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",
        ["51x60"] = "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",
        ["52x60"] = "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",
        ["52x61"] = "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",
        ["53x61"] = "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",
        ["53x62"] = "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",
        ["54x62"] = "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",
        ["54x63"] = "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",
        ["55x63"] = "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",
        ["55x64"] = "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",
        ["56x64"] = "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",
        ["56x65"] = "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",
        ["57x65"] = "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",
        ["57x66"] = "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",
    }
    local NemesisTreeAssets = {}
    local function GetNemesisTreeAsset(Width, Height)
        local Key = Width and Height and (tostring(Width) .. "x" .. tostring(Height)) or "base"
        if NemesisTreeAssets[Key] then return NemesisTreeAssets[Key] end
        local RegisterAsset = getcustomasset or getsynasset
        if type(writefile) ~= "function" or type(RegisterAsset) ~= "function" then return nil end
        local Encoded = NemesisTreeVariants[Key] or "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"
        local Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local Values = {}
        for Index = 1, #Alphabet do Values[string.byte(Alphabet, Index)] = Index - 1 end
        local Bytes, Accumulator, Bits = {}, 0, 0
        for Index = 1, #Encoded do
            local Value = Values[string.byte(Encoded, Index)]
            if Value then
                Accumulator = Accumulator * 64 + Value
                Bits += 6
                if Bits >= 8 then
                    Bits -= 8
                    local Divisor = 2 ^ Bits
                    Bytes[#Bytes + 1] = string.char(math.floor(Accumulator / Divisor))
                    Accumulator %= Divisor
                end
            end
        end
        local Ok, Asset = pcall(function()
            local Path = Library.AssetsFolder .. "/nemesis-tree-crisp-" .. Key .. ".png"
            writefile(Path, table.concat(Bytes))
            return RegisterAsset(Path)
        end)
        if Ok and type(Asset) == "string" and #Asset > 0 then
            NemesisTreeAssets[Key] = Asset
            return Asset
        end
        Library.TreeAssetError = tostring(Asset)
        return nil
    end

    local function MakeNemesisTree(Parent, Rail)
        local Asset = GetNemesisTreeAsset()
        local Tree
        if not Asset then
            Tree = MakeImage({ Parent = Parent, Icon = "tree-deciduous",
                Pos = UDim2.fromOffset(5, 8), Size = UDim2.fromOffset(38, 44),
                Raw = Color3.fromRGB(255, 113, 151), Fit = true, Z = 4 })
        else
            Tree = Library:Create("ImageLabel", {
                Parent = Parent, BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = UDim2.fromOffset(5, 8), Size = UDim2.fromOffset(38, 44),
                Image = Asset, ImageColor3 = Color3.new(1, 1, 1),
                ScaleType = Enum.ScaleType.Stretch, ResampleMode = Enum.ResamplerMode.Default,
                ZIndex = 4
            })
        end
        local function RefreshLogoGeometry()
            local Scale = Library:GetScreenScale()
            local Origin = Parent.AbsolutePosition
            local Width, Height = math.floor(38 * Scale + 0.5), math.floor(44 * Scale + 0.5)
            local PixelAsset = GetNemesisTreeAsset(Width, Height)
            if PixelAsset and Tree.Instance.Image ~= PixelAsset then Tree.Instance.Image = PixelAsset end
            local RailLeft = Rail and Rail.AbsolutePosition.X or Origin.X
            local RailWidth = Rail and Rail.AbsoluteSize.X or 48 * Scale
            -- The trunk sits ~3.25% left of the texture center; compensate
            -- optically so it lines up with the column's icons and avatar.
            local CenterX = RailLeft + RailWidth * 0.5 + (RailMetrics.IconCenter - 24) * Scale
            local X = math.floor(CenterX - Width * 0.5 + Width * 0.0325 + 0.5)
            local Y = math.floor(Origin.Y + 8 * Scale + 0.5)
            Tree.Instance.Size = UDim2.fromOffset(Width / Scale, Height / Scale)
            Tree.Instance.Position = UDim2.fromOffset((X - Origin.X) / Scale, (Y - Origin.Y) / Scale)
        end
        RefreshLogoGeometry()
        Library:Connect(Parent:GetPropertyChangedSignal("AbsolutePosition"), RefreshLogoGeometry)
        if Rail then Library:Connect(Rail:GetPropertyChangedSignal("AbsoluteSize"), RefreshLogoGeometry) end
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshLogoGeometry)
        return Tree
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
            Size = UDim2.new(1, 0, 0, 1), Color = "AccentText", Z = (Params.Z or 6) + 1
        })
        FocusLine.Instance.Visible = false
        Input:Connect("Focused", function() FocusLine.Instance.Visible = true end)
        Input:Connect("FocusLost", function() FocusLine.Instance.Visible = false end)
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

    local function MakeShadow(Parent, Color, Spread, Blur, Transparency)
        local Ok, Shadow = pcall(function()
            local S = Instance.new("UIShadow")
            S.Name = GenerateSafeName()
            S.Color = Color
            S.Spread = Spread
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

        if IsMobile and Workspace.CurrentCamera then
            local Viewport = Workspace.CurrentCamera.ViewportSize
            local FitX = (Viewport.X * 0.94) / Library.WindowWidth
            local FitY = (Viewport.Y * 0.9) / Library.WindowHeight
            Scale = Scale * math.clamp(math.min(FitX, FitY), 0.3, 1)
        end

        local Old = Library.UIScale.Instance.Scale
        local Centers = { }

        for Index, Window in Library.Windows do
            local Root = Window.Items and Window.Items.Root
            if not Root then continue end

            local Pos = Root.Instance.Position
            local Size = Root.Instance.Size

            Centers[Index] = Vector2.new(
                (Pos.X.Offset + Size.X.Offset / 2) * Old,
                (Pos.Y.Offset + Size.Y.Offset / 2) * Old
            )
        end

        Library.UIScale.Instance.Scale = Scale
        Library.PopupScale.Instance.Scale = Scale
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
                if not Object or not Object.Visible then continue end
                if not PointInside(Position, Object) then continue end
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

        function Popup:SetOpen(Bool)
            if Popup.Debounce then return end
            if Popup.IsOpen == Bool then return end

            Popup.IsOpen = Bool
            Popup.Debounce = true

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
                    Popup.Debounce = false
                end)
            else
                if Config.OnClose then Config.OnClose() end

                Library.OpenFrames[Popup] = nil
                Library:SetDim(false)
                Frame:Tween({ Position = Retreat(Frame.Instance.Position) })

                Frame:FadeDescendants(false, function()
                    Popup.Debounce = false
                    if Popup.IsOpen then return end
                    Library.TouchShields[Frame.Instance] = nil
                    Frame.Instance.Parent = Library.UnusedHolder.Instance
                end)
            end
        end

        Library:Connect(UserInputService.InputBegan, function(Input)
            local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if not IsClick and not IsTouch then return end
            if not Popup.IsOpen then return end
            if Config.HoldOpen and Config.HoldOpen() then return end
            if Frame:IsMouseOverFrame() then return end
            if IsOverObject(GetAnchor()) then return end

            Popup:SetOpen(false)
        end)

        return Popup
    end

    local function MakeAccentRow(Params)
        local Z = Params.Z

        local Row = MakeFrame({
            Parent = Params.Parent,
            Pos = Params.Pos,
            Size = Params.Size,
            Color = Params.Color or "Section",
            Round = 5,
            Z = Z
        })

        SetRest(Row.Instance, "BackgroundTransparency", 1)

        local Line = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, Params.LineX, 0.5, 0),
            Size = UDim2.fromOffset(3, 0),
            Color = "Accent",
            Round = 4,
            Z = Z + 1
        })

        local Shadow = MakeAccentShadow(
            Line.Instance,
            UDim2.fromOffset(0, 0),
            UDim.new(0, 1),
            0
        )

        if Shadow then
            SetRest(Shadow, "Transparency", 1)
        end

        local Label = MakeText({
            Parent = Row.Instance,
            Text = Params.Text,
            TextSize = Params.TextSize,
            Pos = UDim2.fromOffset(Params.TextX, 0),
            Size = Params.LabelSize,
            Color = "DimText",
            Truncate = true,
            Z = Z + 1
        })

        local Hit = MakeButton({
            Parent = Row.Instance,
            Z = Z + 2
        })

        local function SetActive(Active, Instant)
            Library:StampResting(Row.Instance, "BackgroundTransparency", Active and 0 or 1)
            Label:ChangeItemTheme({ TextColor3 = Active and "Text" or "DimText" })

            local Info = Instant and TweenInfo.new(0) or nil
            local Color = Active and Library.Theme.Text or Library.Theme.DimText
            local TextX = Active and Params.TextActiveX or Params.TextX

            Library:Tween({ BackgroundTransparency = Active and 0 or 1 }, Info, Row.Instance)
            Library:Tween({ Size = UDim2.fromOffset(3, Active and Params.LineH or 0) }, Info, Line.Instance)
            Library:Tween({
                TextColor3 = Color,
                Position = UDim2.fromOffset(TextX, 0)
            }, Info, Label.Instance)

            if not Shadow then return end

            Library:StampResting(Shadow, "Transparency", Active and 0 or 1)

            if Params.SnapShadow or Instant then
                Shadow.Transparency = Active and 0 or 1
            else
                Library:Tween({ Transparency = Active and 0 or 1 }, Info, Shadow)
            end
        end

        return {
            Row = Row,
            Line = Line,
            Label = Label,
            Hit = Hit,
            Shadow = Shadow,
            SetActive = SetActive
        }
    end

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
        local RowHeight = 28
        local SearchHeight = 30

        Items.Frame = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(150, 0),
            Color = "Light",
            Round = 6,
            Clip = true,
            Z = Level
        })

        Items.Frame.Instance.Visible = false

        Items.SearchHolder = MakeFrame({
            Parent = Items.Frame.Instance,
            Size = UDim2.new(1, 0, 0, SearchHeight),
            Color = "Element",
            Z = Level + 5
        })

        Items.SearchHolder.Instance.Visible = false

        MakeImage({
            Parent = Items.SearchHolder.Instance,
            Icon = "search",
            Pos = UDim2.fromOffset(9, (SearchHeight - 13) / 2),
            Size = UDim2.fromOffset(13, 13),
            Color = "DimText",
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

        MakeFrame({
            Parent = Items.SearchHolder.Instance,
            Pos = UDim2.new(0, 6, 1, -1),
            Size = UDim2.new(1, -12, 0, 1),
            Color = "Line",
            Z = Level + 6
        })

        Items.Scroll = Library:Create("ScrollingFrame", {
            Parent = Items.Frame.Instance,
            BackgroundTransparency = 1,
            ScrollBarThickness = 0,
            ScrollBarImageTransparency = 1,
            ClipsDescendants = true,
            Selectable = false,
            Active = true,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            ZIndex = Level + 4,
            BorderSizePixel = 0
        })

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
            PaddingRight = UDim.new(0, 4)
        })

        Popup.Items = Items

        local function ApplySearch(Query)
            Query = string.lower(Query)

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
            local Built = MakeAccentRow({
                Parent = Items.Scroll.Instance,
                Size = UDim2.new(1, -4, 0, RowHeight - 4),
                Text = Text,
                TextSize = 14,
                LabelSize = UDim2.new(1, -20, 1, 0),
                LineX = 8,
                LineH = 16,
                TextX = 11,
                TextActiveX = 20,
                Z = Level + 5
            })

            local Data = {
                Name = Text,
                Selected = false,
                Row = Built.Row
            }

            function Data:Set(Active, Instant)
                Data.Selected = Active
                Built.SetActive(Active, Instant)
            end

            Built.Row:OnHover(function()
                if Data.Selected then return end
                Library:Tween({ BackgroundTransparency = 0.7 }, nil, Built.Row.Instance)
            end, function()
                if Data.Selected then return end
                Library:Tween({ BackgroundTransparency = 1 }, nil, Built.Row.Instance)
            end)

            Built.Hit:Connect("MouseButton1Down", function()
                Popup.OnPick(Data)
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
                local Width = WidthOverride or (Anchor.AbsoluteSize.X / Scale)
                local ListHeight = math.min(#Popup.Order * RowHeight + 8, 168)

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
                Items.Search.Instance.Text = ""
            end
        })
    end

    local function MakeSwatch(Parent, RightOffset, Default, Z)
        local Swatch = { }
        local Base = Z or 3

        Swatch.Halo = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, RightOffset, 0.5, 0),
            Size = UDim2.fromOffset(20, 20),
            Round = 4,
            Z = Base
        })

        Swatch.Halo.Instance.BackgroundColor3 = Default
        SetRest(Swatch.Halo.Instance, "BackgroundTransparency", 0.72)

        Swatch.Core = MakeFrame({
            Parent = Swatch.Halo.Instance,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.fromOffset(14, 14),
            Raw = Default,
            Round = 3,
            Z = Base + 1
        })

        Swatch.Hit = MakeButton({
            Parent = Swatch.Halo.Instance,
            Z = Base + 2
        })

        function Swatch:SetColor(Color, Alpha)
            Alpha = Alpha or 0

            Library:StampResting(Swatch.Core.Instance, "BackgroundTransparency", Alpha)
            Library:StampResting(Swatch.Halo.Instance, "BackgroundTransparency", 0.72)

            Swatch.Halo:Tween({ BackgroundColor3 = Color })
            Swatch.Core:Tween({
                BackgroundColor3 = Color,
                BackgroundTransparency = Alpha
            })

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

        local Items = { }
        local Level = 120
        local Field = 150
        local PanelW = Field + 32
        local CursorSize = 14
        local CursorThickness = 2

        Items.Window = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(PanelW, Field + 126),
            Color = "Section",
            Round = 8,
            Z = Level
        })

        Items.Window.Instance.Visible = false

        Items.Field = Library:Create("ImageButton", {
            Parent = Items.Window.Instance,
            AutoButtonColor = false,
            BackgroundColor3 = Color3.fromRGB(255, 0, 0),
            Position = UDim2.fromOffset(16, 16),
            Size = UDim2.fromOffset(Field, Field),
            ZIndex = Level + 1,
            BorderSizePixel = 0
        })

        Corner(Items.Field.Instance, 8)

        Items.Tint = MakeFrame({
            Parent = Items.Field.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Raw = Color3.new(1, 1, 1),
            Round = 8,
            Z = Level + 2
        })

        Library:Create("UIGradient", {
            Parent = Items.Tint.Instance,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1)
            })
        })

        Items.Shade = MakeFrame({
            Parent = Items.Field.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Raw = Color3.new(0, 0, 0),
            Round = 8,
            Z = Level + 3
        })

        Library:Create("UIGradient", {
            Parent = Items.Shade.Instance,
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(1, 0)
            })
        })

        local function MakeCursor(Parent, Pos, Z)
            local Cursor = MakeFrame({
                Parent = Parent,
                Anchor = Vector2.new(0.5, 0.5),
                Pos = Pos,
                Size = UDim2.fromOffset(CursorSize, CursorSize),
                Raw = Color3.new(1, 1, 1),
                Alpha = 1,
                Round = 20,
                Z = Z
            })

            Library:Create("UIStroke", {
                Parent = Cursor.Instance,
                Color = Color3.new(1, 1, 1),
                Thickness = CursorThickness
            })

            return Cursor
        end

        Items.FieldCursor = MakeCursor(
            Items.Field.Instance,
            UDim2.new(0.5, 0, 0.5, 0),
            Level + 4
        )

        local function MakeBar(Y)
            local Bar = Library:Create("ImageButton", {
                Parent = Items.Window.Instance,
                AutoButtonColor = false,
                Position = UDim2.fromOffset(16, Y),
                Size = UDim2.fromOffset(Field, 10),
                ZIndex = Level + 1,
                BorderSizePixel = 0,
                BackgroundColor3 = Color3.new(1, 1, 1)
            })

            Corner(Bar.Instance, 5)

            local Cursor = MakeCursor(
                Bar.Instance,
                UDim2.new(1, 0, 0.5, 0),
                Level + 3
            )

            return Bar, Cursor
        end

        Items.HueBar, Items.HueCursor = MakeBar(Field + 30)

        Library:Create("UIGradient", {
            Parent = Items.HueBar.Instance,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
                ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
                ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
                ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
                ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
                ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0))
            })
        })

        Items.AlphaValue = MakeText({
            Parent = Items.Window.Instance, Text = "Transparency: 0%", TextSize = 11,
            Color = "DimText", Pos = UDim2.fromOffset(16, Field + 46),
            Size = UDim2.fromOffset(Field, 14), Z = Level + 1
        })
        Items.AlphaBar, Items.AlphaCursor = MakeBar(Field + 66)

        local AlphaGradient = Library:Create("UIGradient", {
            Parent = Items.AlphaBar.Instance,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1)
            })
        })

        Items.Hex = MakeFrame({
            Parent = Items.Window.Instance,
            Pos = UDim2.fromOffset(16, Field + 88),
            Size = UDim2.fromOffset(Field, 26),
            Color = "Element",
            Round = 5,
            Clip = true,
            Z = Level + 1
        })

        Items.HexInput = MakeInput({
            Parent = Items.Hex.Instance,
            Text = "#FFFFFF",
            Placeholder = "#FFFFFF",
            Pos = UDim2.fromOffset(9, 0),
            Size = UDim2.new(1, -18, 1, 0),
            TextSize = 14,
            Z = Level + 2
        })

        local Grabbing = nil
        local SlideInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

        local function Refresh(Instant)
            Picker.Color = Color3.fromHSV(Picker.Hue, Picker.Saturation, Picker.Value)

            local Pure = Color3.fromHSV(Picker.Hue, 1, 1)
            local Info = Instant and TweenInfo.new(0) or SlideInfo

            Items.AlphaValue.Instance.Text = "Transparency: " .. tostring(math.floor(Picker.Transparency * 100 + 0.5)) .. "%"
            AlphaGradient.Instance.Color = ColorSequence.new(Picker.Color)
            Library:Tween({ BackgroundColor3 = Pure }, Info, Items.Field.Instance)

            Library:Tween({
                Position = UDim2.new(Picker.Saturation, 0, 1 - Picker.Value, 0)
            }, Info, Items.FieldCursor.Instance)

            Library:Tween({ Position = UDim2.new(Picker.Hue, 0, 0.5, 0) }, Info, Items.HueCursor.Instance)
            Library:Tween({ Position = UDim2.new(Picker.Transparency, 0, 0.5, 0) }, Info, Items.AlphaCursor.Instance)

            if not Items.HexInput.Instance:IsFocused() then
                Items.HexInput.Instance.Text = "#" .. string.upper(Picker.Color:ToHex())
            end

            Library:SafeCall(OnChanged, Picker.Color, Picker.Transparency)
        end

        function Picker:Set(Color, Alpha, Silent)
            if type(Color) == "table" then
                Color = Color3.fromRGB(Color[1], Color[2], Color[3])
            end

            if type(Color) == "string" then
                Color = Color3.fromHex(Color)
            end

            Picker.Hue, Picker.Saturation, Picker.Value = Color:ToHSV()
            if Alpha ~= nil then
                assert(type(Alpha) == "number" and Alpha == Alpha, "colorpicker.invalid_transparency")
                Picker.Transparency = math.clamp(Alpha, 0, 1)
            end

            if Silent then
                Picker.Color = Color3.fromHSV(Picker.Hue, Picker.Saturation, Picker.Value)
                return
            end

            Refresh(true)
        end

        local function Slide(Input)
            if Grabbing == "Field" then
                Picker.Saturation = AxisFraction(Input, Items.Field.Instance, "X")
                Picker.Value = 1 - AxisFraction(Input, Items.Field.Instance, "Y")
            elseif Grabbing == "Hue" then
                Picker.Hue = AxisFraction(Input, Items.HueBar.Instance, "X")
            elseif Grabbing == "Alpha" then
                Picker.Transparency = AxisFraction(Input, Items.AlphaBar.Instance, "X")
            else
                return
            end

            Refresh()
        end

        local function Grabber(Object, Mode)
            local Watcher

            Library.Connect({ Instance = Object }, "InputBegan", function(Input)
                local IsClick = Input.UserInputType == Enum.UserInputType.MouseButton1
                local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

                if not IsClick and not IsTouch then return end

                Grabbing = Mode
                Slide(Input)

                if Watcher then return end

                Watcher = Library:Connect(Input.Changed, function()
                    if Input.UserInputState == Enum.UserInputState.End then
                        if Grabbing == Mode then Grabbing = nil end
                        Watcher:Disconnect()
                        Watcher = nil
                    end
                end)
            end)
        end

        Grabber(Items.Field.Instance, "Field")
        Grabber(Items.HueBar.Instance, "Hue")
        Grabber(Items.AlphaBar.Instance, "Alpha")

        Library:Connect(UserInputService.InputChanged, function(Input)
            local IsMove = Input.UserInputType == Enum.UserInputType.MouseMovement
            local IsTouch = Input.UserInputType == Enum.UserInputType.Touch

            if (IsMove or IsTouch) and Grabbing then
                Slide(Input)
            end
        end)

        Items.HexInput:Connect("FocusLost", function()
            local Text = string.gsub(Items.HexInput.Instance.Text, "#", "")

            local Ok, Color = pcall(function()
                return Color3.fromHex(Text)
            end)

            if Ok and Color then
                Picker:Set(Color, Picker.Transparency)
            else
                Refresh(true)
            end
        end)

        AttachPopup({
            Popup = Picker,
            Frame = Items.Window,
            Level = Level,
            GetAnchor = GetAnchor,
            Place = PlaceBeside(GetAnchor)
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

    local function ParseKey(Value)
        if type(Value) ~= "string" or Value == "None" then
            return nil
        end

        local Name = string.gsub(Value, "Enum.KeyCode.", "")
        Name = string.gsub(Name, "Enum.UserInputType.", "")

        local Ok, Key = pcall(function()
            return Enum.KeyCode[Name]
        end)

        if Ok and Key then return Key end

        return nil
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
        if State.Picking then return end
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

    Library.Notification = function(Self, Params)
        if Library.Silent then return end

        Params = Params or { }

        local Title = Params.Name or Params.Title or "Notification"
        local Content = Params.Description or Params.Content or ""
        local Icon = Params.Icon or "bell"
        local Accent = Params.Color or Library.Theme.Accent
        local Duration = Params.Duration or 5

        local CardW = 300
        local Bounds = Vector2.new(0, 0)

        if Content ~= "" then
            Bounds = MeasureText(Content, 14, CardW - 26, UiFont)
        end

        local CardH = 38 + (Content ~= "" and Bounds.Y + 6 or 0) + 18
        local Items = { }

        Items.Frame = MakeFrame({
            Parent = Library.Holder.Instance,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, 340, 0, 15),
            Size = UDim2.fromOffset(CardW, CardH),
            Color = "Section",
            Round = 6,
            Z = 80
        })

        Items.Icon = MakeImage({
            Parent = Items.Frame.Instance,
            Icon = Icon,
            Pos = UDim2.fromOffset(13, 11),
            Size = UDim2.fromOffset(18, 18),
            Raw = Accent,
            Z = 81
        })

        Items.Title = MakeText({
            Parent = Items.Frame.Instance,
            Text = Title,
            TextSize = 14,
            Pos = UDim2.fromOffset(40, 10),
            Size = UDim2.new(1, -70, 0, 20),
            Color = "Text",
            Truncate = true,
            Z = 81
        })

        Items.Close = MakeImage({
            Parent = Items.Frame.Instance,
            Icon = "x",
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, -13, 0, 13),
            Size = UDim2.fromOffset(14, 14),
            Color = "DimText",
            Z = 82
        })

        Items.CloseHit = MakeButton({
            Parent = Items.Frame.Instance,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, -8, 0, 8),
            Size = UDim2.fromOffset(24, 24),
            Z = 83
        })

        if Content ~= "" then
            Items.Body = MakeText({
                Parent = Items.Frame.Instance,
                Text = Content,
                TextSize = 14,
                Pos = UDim2.fromOffset(13, 35),
                Size = UDim2.new(1, -26, 0, Bounds.Y),
                Color = "DimText",
                Wrap = true,
                Z = 81
            })

            Items.Body.Instance.TextYAlignment = Enum.TextYAlignment.Top
        end

        Items.BarBack = MakeFrame({
            Parent = Items.Frame.Instance,
            Pos = UDim2.new(0, 13, 1, -12),
            Size = UDim2.new(1, -26, 0, 3),
            Color = "Element",
            Round = 4,
            Z = 81
        })

        Items.BarFill = MakeFrame({
            Parent = Items.BarBack.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Raw = Accent,
            Round = 4,
            Z = 82
        })

        Library:RegisterGradient(Library:Create("UIGradient", {
            Parent = Items.BarFill.Instance
        }).Instance)

        local Notif = {
            Items = Items,
            Dead = false,
            Height = CardH
        }

        table.insert(Library.Notifs, Notif)

        local function StackHeight(Stop)
            local Y = 15

            for _, Value in Library.Notifs do
                if Value == Stop then break end
                if Value.Dead then continue end

                Y += Value.Height + 10
            end

            return Y
        end

        local function Reflow()
            local Info = TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
            local Y = 15

            for _, Value in Library.Notifs do
                if Value.Dead then continue end

                Library:Tween({ Position = UDim2.new(1, -15, 0, Y) }, Info, Value.Items.Frame.Instance)
                Y += Value.Height + 10
            end
        end

        local StartY = StackHeight(Notif)
        local SlideIn = TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

        Items.Frame.Instance.Position = UDim2.new(1, 340, 0, StartY)
        Items.Frame:Tween({ Position = UDim2.new(1, -15, 0, StartY) }, SlideIn)

        local function Dismiss()
            if Notif.Dead then return end
            Notif.Dead = true

            local Fade = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
            local Current = Items.Frame.Instance.Position
            local Lift = UDim2.new(1, -15, 0, Current.Y.Offset - 14)

            Library:Tween({ Position = Lift }, Fade, Items.Frame.Instance)
            Items.Frame:FadeDescendants(false)

            Library:Delay(0.3, function()
                local Index = table.find(Library.Notifs, Notif)
                if Index then table.remove(Library.Notifs, Index) end

                Items.Frame.Instance:Destroy()
                Reflow()
            end)
        end

        Items.CloseHit:Connect("MouseButton1Down", Dismiss)

        local Countdown = TweenInfo.new(Duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
        Library:Tween({ Size = UDim2.new(0, 0, 1, 0) }, Countdown, Items.BarFill.Instance)

        Library:Delay(Duration, Dismiss)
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
            Sheets[#Sheets + 1] = Asset
            -- Later sheets load on demand; do not preload an entire long GIF into VRAM.
            if #Sheets <= 2 then
                local Loaded = false
                ContentProvider:PreloadAsync({ Asset }, function(_, Status) Loaded = Status == Enum.AssetFetchStatus.Success end)
                assert(Loaded, "background.gif_sheet_load_failed")
                Ready[#Sheets] = true
            end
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
        local ExpectedVideo = false
        local function PinId(Value)
            return type(Value) == "string" and Value:match("^https?://[^/]+/pin/(%d+)") or nil
        end
        for Attributes, Json in Page:gmatch("<script([^>]*)>(.-)</script>") do
            if Attributes:find("application/ld+json", 1, true) then
                local Ok, Data = pcall(HttpService.JSONDecode, HttpService, Json)
                local function Find(Value, Bound, Depth)
                    if type(Value) ~= "table" or Depth > 20 then return nil end
                    local Id = PinId(Value["@id"] or Value.url)
                    if not Id and type(Value.mainEntityOfPage) == "table" then Id = PinId(Value.mainEntityOfPage["@id"]) end
                    if Id then Bound = Id == Pin end
                    local Type = Value["@type"]
                    local IsVideo = Type == "VideoObject" or (type(Type) == "table" and table.find(Type, "VideoObject") ~= nil)
                    if IsVideo and Bound then
                        ExpectedVideo = true
                        local VideoUrl = ImageUrl(Value.contentUrl)
                        if VideoUrl and (VideoUrl:match("%.mp4[%?#]?") or VideoUrl:match("%.webm[%?#]?")) then
                            local function Dimension(V)
                                return type(V) == "number" and V or (type(V) == "string" and tonumber(V:match("%d+"))) or nil
                            end
                            return VideoUrl, { Kind = "Video", Width = Dimension(Value.width), Height = Dimension(Value.height) }
                        end
                    end
                    for _, Child in Value do
                        local Url, Meta = Find(Child, Bound, Depth + 1)
                        if Url then return Url, Meta end
                    end
                    return nil
                end
                if Ok then
                    local Url, Meta = Find(Data, false, 0)
                    if Url then return Url, nil, Meta end
                end
            end
        end

        -- Select media belonging to this pin, not a recommendation elsewhere on the page.
        local Props = Page:match('<script[^>]-id="__PWS_INITIAL_PROPS__"[^>]*>(.-)</script>')
        if Props then
            local Ok, Data = pcall(HttpService.JSONDecode, HttpService, Props)
            local PinData = Ok and type(Data) == "table" and Data.initialReduxState
            PinData = PinData and PinData.pins and PinData.pins[Pin]
            local Best, Score
            local function Visit(Value, Depth)
                if type(Value) ~= "table" or Depth > 25 then return end
                if Value.is_video == true or type(Value.videos) == "table"
                    or (type(Value.__typename) == "string" and Value.__typename:find("Video", 1, true)) then ExpectedVideo = true end
                if type(Value.url) == "string" then
                    local Url = ImageUrl(Value.url)
                    local IsFile = Url and (Url:match("%.mp4[%?#]?") or Url:match("%.webm[%?#]?"))
                    local IsPlaylist = Url and Url:match("%.m3u8[%?#]?")
                    if IsFile or IsPlaylist then
                        local Rank = (IsFile and 1e12 or 0) + (tonumber(Value.width) or 0) * (tonumber(Value.height) or 0)
                        if not Score or Rank > Score then Best, Score = Value, Rank end
                    end
                end
                for _, Child in Value do Visit(Child, Depth + 1) end
            end
            Visit(PinData, 0)
            if Best then
                local VideoUrl = ImageUrl(Best.url)
                if VideoUrl:match("%.m3u8[%?#]?") then
                    local Id = VideoUrl:match("/(%x+)%.m3u8")
                    local Text = Page:gsub('\\"', '"'):gsub("\\/", "/")
                    if Id then
                        for Candidate in Text:gmatch('https://[^%s<>"\\]+%.mp4') do
                            if Candidate:find(Id, 1, true) and ImageUrl(Candidate) then VideoUrl = Candidate break end
                        end
                    end
                    assert(not VideoUrl:match("%.m3u8[%?#]?"), "background.video_mp4_not_found")
                end
                return VideoUrl, nil, { Kind = "Video", Width = tonumber(Best.width), Height = tonumber(Best.height) }
            end
        end

        assert(not ExpectedVideo, "background.pinterest_video_not_found")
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
        local ImageUrl, ResolvedBody, Media = ResolveBackgroundUrl(Url)
        assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
        local Body = ResolvedBody or SafeHttpGet(ImageUrl, {
            ["User-Agent"] = "Mozilla/5.0",
            ["Accept"] = "video/webm,video/mp4,image/gif,image/jpeg,image/png,*/*;q=0.5"
        })
        assert(not Library.Unloaded and (not Alive or Alive()), "background.cancelled")
        assert(type(Body) == "string", "background.image_download_failed")
        if type(Body) == "string" and (Body:sub(5, 8) == "ftyp" or Body:sub(1, 4) == string.char(26, 69, 223, 163)) then
            assert(#Body <= 32 * 1024 * 1024, "background.video_too_large")
            local Extension = Body:sub(5, 8) == "ftyp" and ".mp4" or ".webm"
            local Register = getcustomasset or getsynasset
            assert(Register and type(writefile) == "function", "background.assets_unavailable")
            local Path = Library.AssetsFolder .. "/video-" .. HttpService:GenerateGUID(false) .. Extension
            writefile(Path, Body)
            local Asset = Register(Path)
            local Probe = Instance.new("VideoFrame")
            Probe.Parent, Probe.Volume, Probe.Visible = Library.UnusedHolder.Instance, 0, false
            Library.ExternalInstances[Probe] = true
            local Ok, Failure = pcall(function()
                Probe.Video, Probe.Playing = Asset, true
                local Deadline = os.clock() + 12
                while not Probe.IsLoaded do
                    local CheckStarted = os.clock()
                    assert(not Library.Unloaded and not Library.Stopping and (not Alive or Alive()), "background.cancelled")
                    Deadline += os.clock() - CheckStarted -- menu-hidden loading waits do not consume the decoder timeout
                    if Probe.IsLoaded then break end
                    assert(os.clock() < Deadline, "background.video_decoder_unavailable")
                    task.wait(0.05)
                end
                Media = Media or { Kind = "Video" }
                local Size = Probe.Resolution
                Media.Width, Media.Height = Media.Width or Size.X, Media.Height or Size.Y
                assert(Media.Width > 0 and Media.Height > 0, "background.video_dimensions_unavailable")
            end)
            Probe.Playing, Probe.Video = false, ""
            Probe:Destroy()
            Library.ExternalInstances[Probe] = nil
            assert(Ok, Failure)
            assert(not Library.Unloaded and not Library.Stopping and (not Alive or Alive()), "background.cancelled")
            return Asset, Media.Width, Media.Height, Media
        end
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
    function Library:PreloadWallpaper()
        self:InitAutoSave()
        local Config = self.AutoSave.Record and self.AutoSave.Record.Config
        local SavedUrl = Config and Config.UIBackgroundUrl
        -- Optional user media must never block construction of the recovery/settings UI.
        if type(SavedUrl) == "string" and SavedUrl:find("%S") and self.WallpaperUrl ~= SavedUrl then
            self.PendingWallpaperUrl = SavedUrl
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
    function Library:PreloadBootstrapWallpaper(Actions)
        local Ok, Asset = pcall(self.PreloadWallpaper, self)
        assert(not self.Unloaded and not self.Stopping, "library.unloaded")
        local Warning
        if not Ok or type(Asset) ~= "string" then
            Warning = tostring(Asset)
            self.LastWallpaperError = Warning
            -- Empty Image is a valid neutral background; all controls stay reachable.
            self.WallpaperAsset, self.WallpaperUrl, self.WallpaperAnimation = "", nil, nil
            self.WallpaperDimensions = Vector2.new(1, 1)
            Asset = ""
        end
        if Actions then
            Actions:Step("wallpaper.preload", Warning == nil, 8)
            if Warning then
                local Code = Warning:match("background%.[%w_]+") or Warning:match("wallpaper%.[%w_]+") or Warning
                Actions:Warn("wallpaper.fallback: " .. Code, 30)
            end
        end
        return Asset, Warning
    end

    local WallpaperCornerAsset
    local function GetWallpaperCornerAsset()
        if WallpaperCornerAsset then return WallpaperCornerAsset end
        local Register = getcustomasset or getsynasset
        assert(type(Register) == "function" and type(writefile) == "function", "wallpaper.corner_assets_unavailable")
        local Encoded = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAACmklEQVR42u3dUXHCUBBA0UhAQiVUAhIqAQlIwAESkIAEJCABCUhok2k+Onx1WtqS3pOZNbB7Nu+9TQLDq+s/XKc59mPs5ngZY/0hVmMMtzHI3WKu8xjHm+IO3w0AHrejp27ejPF8j0ID8LjXde7s7b26GoBldPj2p7sbgMfq8sO8dq/+uugA/M51mdfx9SMVHIDf6/RhCQHA/db0zVKKDsD9un26xT8tsfAAfG8gs1ly0QH4+m1+/V8KD8Dnr8PSb/MAKDwACg9Aco0H4HMTu1zhAXg/x2+rha8DmNb5Vb34RQDp230dwE7BmwCm0e2zYjcB6PoogIuu7wKww48CmM71G0VtArDRCwM4uuV3AdjlRwFM6/2LAjYBXK33XQBn630XwEnxuwAOitUFoPhhAIofBrBVoC4AM/0wAJ0fBmDNDwNQ/DAAxQ8DOClEF4DZfhjAVfG7ADzSjQPwMkcYgNe4wgCOkt4FYMcfBmDTFwfg6V4YgDFvGMDFut8GYN0PA3DeDwM4S24bgFt/GIBbfxjARVLbAPwIYxiAgU8YgLd74gB8zBEGYOMXB2DjFwZwksQ2AN0fBuDYFwfwJIFdALo/DkD3hwHo/jgA3R8G4NwfB+DcHwbgPb84AF/3hAFcJasNYC9ZbQCOfmEAjn5xADZ/YQA2f3EA5v5xAH7OLQzA275xAM7+cQAe/IQB2P3HAdj9xwHY/ccB+NI3DMDsPw7Ap95xAH7hKwzA8S8OwB86xAFY/+MAjH/jACQlDMD5Pw7A4984AC9/xgEYAMUBSEgYgC9/4wBMAOMAdpLRBuANoDgAI+A4AMkAQFQBeAYAgESUAXgIFAdgBgCARJQBGALFARgCASARAIgsAF8CxwEIAAQAAgABgIjFG63N+Z45THfEAAAAAElFTkSuQmCC"
        local Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local Values = {}
        for Index = 1, #Alphabet do Values[string.byte(Alphabet, Index)] = Index - 1 end
        local Bytes, Accumulator, Bits = {}, 0, 0
        for Index = 1, #Encoded do
            local Value = Values[string.byte(Encoded, Index)]
            if Value then
                Accumulator = Accumulator * 64 + Value
                Bits += 6
                if Bits >= 8 then
                    Bits -= 8
                    local Divisor = 2 ^ Bits
                    Bytes[#Bytes + 1] = string.char(math.floor(Accumulator / Divisor))
                    Accumulator %= Divisor
                end
            end
        end
        local Path = Library.AssetsFolder .. "/wallpaper-corner-smooth-v2.png"
        writefile(Path, table.concat(Bytes))
        WallpaperCornerAsset = Register(Path)
        return WallpaperCornerAsset
    end

    -- Image-only effects. Bounded sample pools are reused across slider changes.
    local function MakeWallpaperRenderer(Items, BaseWidth, BaseHeight)
        local Renderer = {
            State = { X = 0, Y = 0, Zoom = 100, Width = 100, Height = 100,
                Rotation = 0, Blur = 0, Pixel = 0, Opacity = 100,
                GifSpeed = 1, GifStart = 0, GifEnd = 100, GifFPS = 60 },
            SourceSize = Library.WallpaperDimensions or Vector2.new(BaseWidth, BaseHeight),
            Pool = {}, PixelPool = {}, Pending = false, Animation = nil
        }
        local Host = MakeFrame({ Parent = Items.WallpaperClip.Instance,
            Anchor = Vector2.new(0.5, 0.5), Pos = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1, 1), Z = 1 })
        Items.Wallpaper.Instance.Parent = Host.Instance
        Renderer.Pool[1] = Items.Wallpaper
        Corner(Items.Wallpaper.Instance, 14)
        function Renderer:Queue()
            if Library.Unloaded then return end
            self.Pending = true
            self.Revision = (self.Revision or 0) + 1
            if self.Running or self.Visible == false or self.Loading then return end
            self.Running = true
            Library:Defer(function()
                while self.Pending and not Library.Unloaded and not Library.Stopping
                    and self.Visible ~= false and not self.Loading and Host.Instance.Parent do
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
            if Animation and (Animation.Atlas or Animation.Kind == "Video") then
                if self.AnimatedImage then self.AnimatedImage:Destroy() self.AnimatedImage = nil end
                if self.EditableOutput then self.EditableOutput:Destroy() self.EditableOutput = nil end
                if self.EditableSource then self.EditableSource:Destroy() self.EditableSource = nil end
                if self.Video then self.Video.Instance.Playing = false self.Video.Instance.Video = "" end
                self.EditableAsset, self.PixelKey, self.PixelOk = nil, nil, false
                self.AnimationContent, self.BlendPixels = nil, nil
                for _, Image in self.Pool do Image.Instance.Image = "" Image.SourceAsset = nil end
                for _, Image in self.PixelPool do Image.Instance.Image = "" Image.Instance.Visible = false end
                self.Asset, self.SourceSize = Asset, Vector2.new(Width, Height)
                self.AnimationTime, self.AnimationFrame, self.FrameClock = 0, 1, 0
                self.SourceRevision = (self.SourceRevision or 0) + 1
                self.VideoMeta = Animation.Kind == "Video" and Animation or nil
                self.Animation = not self.VideoMeta and Animation or nil
                if self.VideoMeta and not self.Video then
                    self.VideoGroup = Library:Create("CanvasGroup", {
                        Parent = Host.Instance, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1
                    })
                    Corner(self.VideoGroup.Instance, 14)
                    self.Video = Library:Create("VideoFrame", {
                        Parent = self.VideoGroup.Instance, Size = UDim2.fromScale(1, 1),
                        BackgroundTransparency = 1, Volume = 0, Looped = true, Playing = false, ZIndex = 1
                    })
                end
                self.VideoPosition = 0
                self:SetVisible(self.Visible ~= false)
                return
            end
            if self.Video then self.Video.Instance.Playing = false self.Video.Instance.Video = "" end
            self.VideoMeta = nil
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
            if Library.Unloaded or Library.Stopping or Renderer.Visible == false or Renderer.Loading then return end
            if Renderer.VideoMeta and Renderer.Video then
                local Video = Renderer.Video.Instance
                if Video.IsLoaded and Video.TimeLength > 0 then
                    local Start = Video.TimeLength * Renderer.State.GifStart / 100
                    local Finish = math.max(Start + Video.TimeLength / 100, Video.TimeLength * Renderer.State.GifEnd / 100)
                    if Video.TimePosition < Start or Video.TimePosition >= Finish then Video.TimePosition = Start end
                    Video.Playing = Renderer.State.GifSpeed > 0
                end
                return
            end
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
            if Animation.Atlas and Animation.Sheets and Animation.ReadySheets and not Renderer.Prefetching then
                local Sheet = (Animation.Frames[Frame].Sheet or 0) + 1
                local Asset = Animation.Sheets[Sheet]
                if Asset and not Animation.ReadySheets[Sheet] then
                    Renderer.Prefetching = true
                    Library:Thread(function()
                        if not Library.Unloaded and not Library.Stopping and Renderer.Visible ~= false and Renderer.Animation == Animation then
                            local Loaded = false
                            pcall(function()
                                ContentProvider:PreloadAsync({ Asset }, function(_, Status) Loaded = Status == Enum.AssetFetchStatus.Success end)
                            end)
                            Animation.ReadySheets[Sheet] = Loaded or "failed"
                        end
                        Renderer.Prefetching = false
                    end)
                end
            end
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
        function Renderer:SetVisible(Value)
            self.Visible = Value == true
            Host.Instance.Visible = self.Visible
            if not self.Visible then
                if self.FrameConnection then
                    self.FrameConnection:Disconnect()
                    local Index = table.find(Library.Connections, self.FrameConnection)
                    if Index then table.remove(Library.Connections, Index) end
                    Library.UIConnections[self.FrameConnection] = nil
                    self.FrameConnection = nil
                end
                if self.Video then
                    self.VideoPosition = self.Video.Instance.TimePosition
                    self.Video.Instance.Playing = false
                    self.Video.Instance.Video = ""
                end
                for _, Image in self.Pool do Image.Instance.Image = "" Image.SourceAsset = nil end
                for _, Image in self.PixelPool do Image.Instance.Image = "" Image.Instance.Visible = false end
                if self.EditableOutput then self.EditableOutput:Destroy() self.EditableOutput = nil end
                if self.EditableSource then self.EditableSource:Destroy() self.EditableSource = nil end
                self.EditableAsset, self.PixelKey = nil, nil
                return
            end
            if self.VideoMeta and self.Video then
                self.Video.Instance.Video = self.Asset
                self.Video.Instance.TimePosition = self.VideoPosition or 0
                self.Video.Instance.Playing = self.State.GifSpeed > 0
            end
            if (self.Animation or self.VideoMeta) and not self.FrameConnection then
                self.FrameConnection = Library:Connect(RunService.Heartbeat, self.Tick)
            elseif not (self.Animation or self.VideoMeta) and self.FrameConnection then
                self.FrameConnection:Disconnect()
                local Index = table.find(Library.Connections, self.FrameConnection)
                if Index then table.remove(Library.Connections, Index) end
                Library.UIConnections[self.FrameConnection] = nil
                self.FrameConnection = nil
            end
            self:Queue()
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
            if self.VideoGroup then self.VideoGroup.Instance.Visible = self.VideoMeta ~= nil end
            if self.VideoMeta then
                for _, Image in self.Pool do Image.Instance.Visible = false end
                for _, Image in self.PixelPool do Image.Instance.Visible = false end
                self.VideoGroup.Instance.GroupTransparency = 1 - State.Opacity / 100
                return
            end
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
                            Corner(Image.Instance, 14)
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
        Library:OnUnload(function()
            Renderer:SetVisible(false)
            Renderer.Animation, Renderer.BlendPixels, Renderer.VideoMeta = nil, nil, nil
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
                local Ok, Failure = Actions:Run("audio.preload." .. string.lower(Definition.Key), Load, 8)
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
        Object.TextColor3 = Library.Theme.DimText
        Input:ChangeItemTheme({ TextColor3 = "DimText" })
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


    Library.Window = function(Self, Params)
        Params = Params or { }
        local Session, Reason = Library:Bootstrap()
        assert(Session, Reason or "auth.required")
        assert(Session.CursorReady, Session.CursorError or "cursor.bootstrap_incomplete")
        assert(Session.UIPreflightReady, Session.UIPreflightError or "ui.preflight_incomplete")
        assert(Session.WallpaperReady, Session.WallpaperError or "wallpaper.bootstrap_incomplete")
        Params.ActionsList = Session.Actions

        local W = Library.WindowWidth
        local H = Library.WindowHeight
        local TopH = 56
        local RailW = Library.WindowLayout.RailWidth
        local Inset = Library.WindowLayout.Inset
        local ColumnGap = Library.WindowLayout.ColumnGap
        local BodyW = W - RailW
        local SearchW = math.clamp(math.floor(BodyW * 0.36), 200, 300)
        local SearchX = BodyW - 24 - SearchW
        local SubW = BodyW - Inset * 2
        local SubH = 36
        local SubX = RailW + Inset
        local SubY = TopH + 4
        local ContentY = SubY + SubH + 12
        local ContentH = H - ContentY - Inset
        local RootW = W
        local RootH = H
        local ColW = math.min(Library.WindowLayout.ColumnWidth, math.floor((SubW - ColumnGap) / 2))
        local Col2X = ColW + ColumnGap
        local MaxSubW = SubW

        local Window = {
            Name = Params.Name or "Nemesis",
            ShowKeybinds = true,
            ShowArrayList = true,
            Icon = Params.Icon or "layers",
            IsOpen = Params.Visible ~= false and not Session.UIBootRunning,
            Tabs = { },
            Current = nil,
            NavigationW = RailW - 64,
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
            Color = "Background",
            Round = 14,
            OutlineFree = true,
            Clip = true,
            Z = 1
        })

        -- The third visual pane spans the header and every content page.
        -- Keep both navigation columns outside this clipped wallpaper area.
        Items.WallpaperClip = MakeFrame({
            Parent = Items.Main.Instance, Pos = UDim2.fromOffset(RailW, 0),
            Size = UDim2.fromOffset(BodyW, H), Clip = true,
            Color = "Section", Round = 14, OutlineFree = true, Z = 1
        })
        Items.Wallpaper = Library:Create("ImageLabel", {
            Parent = Items.WallpaperClip.Instance,
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            BorderSizePixel = 0, Image = "", ImageTransparency = 0,
            ImageColor3 = Color3.new(1, 1, 1),
            ScaleType = Enum.ScaleType.Stretch, Active = false, ZIndex = 1
        })
        local WallpaperRenderer = MakeWallpaperRenderer(Items, BodyW, H)
        WallpaperRenderer:SetVisible(Window.IsOpen)
        Items.WallpaperTint = MakeFrame({
            Parent = Items.WallpaperClip.Instance, Size = UDim2.fromScale(1, 1),
            Raw = Color3.new(0, 0, 0), Alpha = 0.22, Round = 14, OutlineFree = true, Z = 2
        })
        -- Two crossed gradients make a soft vignette without extra assets.
        for _, Rotation in { 0, 90 } do
            local Shade = MakeFrame({
                Parent = Items.WallpaperClip.Instance, Size = UDim2.fromScale(1, 1),
                Raw = Color3.new(0, 0, 0), Round = 14, OutlineFree = true, Z = 2
            })
            Library:Create("UIGradient", {
                Parent = Shade.Instance, Rotation = Rotation,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0.16),
                    NumberSequenceKeypoint.new(0.06, 0.55),
                    NumberSequenceKeypoint.new(0.18, 0.94),
                    NumberSequenceKeypoint.new(0.35, 1),
                    NumberSequenceKeypoint.new(0.65, 1),
                    NumberSequenceKeypoint.new(0.82, 0.94),
                    NumberSequenceKeypoint.new(0.94, 0.55),
                    NumberSequenceKeypoint.new(1, 0.16)
                })
            })
        end
        Items.Wallpaper.Instance.Image = assert(Session.WallpaperAsset, "wallpaper.not_ready")
        local WallpaperSize = Library.WallpaperDimensions or Vector2.new(BodyW, H)
        WallpaperRenderer:SetSource(Session.WallpaperAsset, WallpaperSize.X, WallpaperSize.Y, Library.WallpaperAnimation)
        -- Keep the navigation join filled only on the left.
        -- The right outside corners use native rounding, with no square color cap.
        local CornerAsset = GetWallpaperCornerAsset()
        Items.WallpaperCornerMasks = {}
        for Index, CornerData in {
            { 0, 0, 0 }, { 0, 1, 270 }
        } do
            local Mask = MakeImage({ Parent = Items.WallpaperClip.Instance, Icon = CornerAsset,
                Color = "Section", Anchor = Vector2.new(CornerData[1], CornerData[2]),
                Pos = UDim2.fromScale(CornerData[1], CornerData[2]),
                Size = UDim2.fromOffset(14, 14), Z = 3 })
            Mask.Instance.Rotation = CornerData[3]
            Items.WallpaperCornerMasks[Index] = Mask
        end
        Items.WallpaperEdgeMasks = {
            MakeFrame({ Parent = Items.WallpaperClip.Instance,
                Color = "Section", OutlineFree = true, Z = 3 })
        }
        local function RefreshWallpaperCorners()
            local Scale = Library:GetScreenScale()
            local Bounds = Items.WallpaperClip.Instance.AbsoluteSize
            local Radius = math.max(1, math.min(14 * Scale, Bounds.X / 2, Bounds.Y / 2)) / Scale
            for _, Mask in Items.WallpaperCornerMasks do Mask.Instance.Size = UDim2.fromOffset(Radius, Radius) end
            local Pixel = 1 / Scale
            for _, Mask in Items.WallpaperEdgeMasks do
                Mask.Instance.Position = UDim2.fromOffset(0, 0)
                Mask.Instance.Size = UDim2.new(0, Pixel, 1, 0)
            end
        end
        RefreshWallpaperCorners()
        Library:Connect(Items.WallpaperClip.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshWallpaperCorners)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshWallpaperCorners)
        Items.Rail = MakeFrame({
            Parent = Items.Main.Instance,
            Size = UDim2.fromOffset(RailW, H),
            Color = "Section",
            Round = 14,
            Z = 2
        })

        Items.NavigationBackdrop = MakeFrame({
            Parent = Items.Rail.Instance, Pos = UDim2.fromOffset(48, 0),
            Size = UDim2.new(1, -48, 1, 0), Color = "Section", OutlineFree = true, Z = 2
        })

        Items.NavigationLine = MakeFrame({
            Parent = Items.Rail.Instance,
            Pos = UDim2.fromOffset(RailW - 1, 0),
            Size = UDim2.fromOffset(1, H),
            Color = "Line", Alpha = 0.55,
            Z = 3
        })

        Items.Brand = MakeFrame({
            Parent = Items.Rail.Instance,
            Size = UDim2.fromOffset(RailW - 1, 62),
            Z = 3
        })

        Items.RailScroll = Library:Create("ScrollingFrame", {
            Parent = Items.Rail.Instance,
            Position = UDim2.fromOffset(0, 62),
            Size = UDim2.new(0, 48, 1, -124),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 0,
            ScrollBarImageColor3 = Library.Theme.Accent,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            ZIndex = 3
        }):AddToTheme({ ScrollBarImageColor3 = "Accent" })

        Items.SubBar = MakeFrame({
            Parent = Items.Main.Instance,
            Pos = UDim2.fromOffset(SubX, SubY),
            Size = UDim2.fromOffset(SubW, SubH),
            Clip = true,
            Z = 20
        })

        Items.SubBar.Instance.Visible = false

        -- A single brand background spans the original narrow icon column.
        -- Extend its right corners beyond the rectangular clip, leaving only
        -- the menu's matching top-left/bottom-left roundings visible.
        Items.IconRailBackdrop = MakeFrame({
            Parent = Items.Rail.Instance, Size = UDim2.new(0, 48, 1, 0),
            Clip = true, OutlineFree = true, Z = 2
        })
        MakeFrame({
            Parent = Items.IconRailBackdrop.Instance, Size = UDim2.new(1, 14, 1, 0),
            Color = "Background", Round = 14, OutlineFree = true, Z = 2
        })
        Items.RailDepth = MakeFrame({
            Parent = Items.Rail.Instance, Pos = UDim2.fromOffset(47, 0),
            Size = UDim2.new(0, 1, 1, 0), Color = "Line", Alpha = 0.55, Z = 2
        })

        Items.TopBar = MakeFrame({
            Parent = Items.Main.Instance,
            Pos = UDim2.fromOffset(RailW, 0),
            Size = UDim2.fromOffset(BodyW, TopH),
            Color = "Section", Alpha = 0.86,
            Round = 14,
            Z = 2
        })

        MakeFrame({
            Parent = Items.TopBar.Instance,
            Size = UDim2.fromOffset(14, TopH),
            Color = "Section", Alpha = 0.86,
            Z = 2
        })
        MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(0, TopH - 14),
            Size = UDim2.fromOffset(BodyW, 14),
            Color = "Section", Alpha = 0.86,
            Z = 2
        })

        Items.TopLine = MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(0, TopH - 1),
            Size = UDim2.fromOffset(BodyW, 1),
            Raw = Color3.fromRGB(27, 27, 28), Alpha = 0.25, Z = 3
        })
        Items.BrandLine = MakeFrame({
            Parent = Items.Rail.Instance,
            Pos = UDim2.fromOffset(48, TopH - 1),
            Size = UDim2.fromOffset(RailW - 48, 1),
            Color = "Line", Alpha = 0.55, Z = 3
        })
        local function RefreshNavigationSeams()
            local Scale = Library:GetScreenScale()
            local Origin = Items.Main.Instance.AbsolutePosition
            local Boundary = math.floor(Items.TopBar.Instance.AbsolutePosition.X + 0.5)
            local Baseline = math.floor(Origin.Y + TopH * Scale + 0.5) - 1
            local RailOrigin = Items.Rail.Instance.AbsolutePosition
            Items.NavigationLine.Instance.Position = UDim2.fromOffset(
                (Boundary - 1 - RailOrigin.X) / Scale, 0)
            Items.NavigationLine.Instance.Size = UDim2.new(0, 1 / Scale, 1, 0)
            local HeaderOrigin = Items.TopBar.Instance.AbsolutePosition
            Items.TopLine.Instance.Position = UDim2.fromOffset(
                (Boundary - HeaderOrigin.X) / Scale, (Baseline - HeaderOrigin.Y) / Scale)
            Items.TopLine.Instance.Size = UDim2.new(1, 0, 0, 1 / Scale)
            local Start = math.floor(Origin.X + 48 * Scale + 0.5)
            Items.BrandLine.Instance.Position = UDim2.fromOffset(
                (Start - RailOrigin.X) / Scale, (Baseline - RailOrigin.Y) / Scale)
            Items.BrandLine.Instance.Size = UDim2.fromOffset((Boundary - Start) / Scale, 1 / Scale)
        end
        Library:Connect(Items.TopBar.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshNavigationSeams)
        Library:Connect(Items.Main.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshNavigationSeams)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshNavigationSeams)
        RefreshNavigationSeams()
        Items.HubIcon = MakeNemesisTree(Items.Brand.Instance, Items.IconRailBackdrop.Instance)

        Items.SideTitle = MakeText({
            Parent = Items.Brand.Instance,
            Text = Window.Name,
            TextSize = 15,
            Bold = true,
            Truncate = true,
            Pos = UDim2.fromOffset(RailMetrics.NavStart + RailMetrics.NavInset, 9),
            Size = UDim2.new(1, -(RailMetrics.NavStart + RailMetrics.NavInset + 10), 1, -22),
            Z = 4
        })

        -- Filled cloud silhouette, drawn entirely with native rounded frames.
        Items.SaveIcon = MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(SearchX - 32, 21),
            Size = UDim2.fromOffset(20, 20), Z = 4
        })
        local function SaveCloudColor()
            local Auto = Library.AutoSave
            local State = Auto and Auto.State or "loading"
            if State == "error" then return Color3.fromRGB(245, 178, 78) end
            return Library.Theme.DimIcon:Lerp(Library.Theme.Background, 0.6)
        end
        Items.SaveCloudParts = {}
        for _, Shape in { { 0, 8, 9, 9 }, { 4, 3, 12, 12 }, { 12, 7, 8, 9 }, { 4, 11, 13, 6 } } do
            local Part = MakeFrame({
                Parent = Items.SaveIcon.Instance,
                Pos = UDim2.fromOffset(Shape[1], Shape[2]),
                Size = UDim2.fromOffset(Shape[3], Shape[4]),
                Raw = SaveCloudColor(), Round = math.floor(Shape[4] / 2), Z = 4
            }):AddToTheme({ BackgroundColor3 = SaveCloudColor })
            table.insert(Items.SaveCloudParts, Part)
        end
        Items.SaveCheck = MakeFrame({
            Parent = Items.SaveIcon.Instance, Pos = UDim2.fromOffset(11, 11),
            Size = UDim2.fromOffset(10, 10), Color = "Background", Round = 5, Z = 5
        })
        Items.SaveCheck.Instance.Visible = false
        for _, Stroke in { { 1, 5, 4, 45 }, { 3, 4, 6, -45 } } do
            local Part = MakeFrame({
                Parent = Items.SaveCheck.Instance,
                Pos = UDim2.fromOffset(Stroke[1], Stroke[2]),
                Size = UDim2.fromOffset(Stroke[3], 2),
                Raw = Color3.fromRGB(120, 220, 165), Round = 1, Z = 6
            })
            Part.Instance.Rotation = Stroke[4]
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
                Color = "DimIcon", Z = 5
            })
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
            for _, Part in Items.SaveCloudParts do Part:Tween({ BackgroundColor3 = Color }) end
            self:UpdateSaveAnimation()
        end
        Items.SaveHit = MakeButton({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(SearchX - 38, 14),
            Size = UDim2.fromOffset(32, 34), Z = 6
        })
        Items.SaveHit:Connect("MouseButton1Down", function()
            Library:SaveAutoSettings()
        end)

        Items.Search = MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(SearchX, 16),
            Size = UDim2.fromOffset(SearchW, 30),
            Color = "Element",
            Round = 4,
            OutlineFree = true,
            Z = 3
        })

        Items.SearchIcon = MakeImage({
            Parent = Items.Search.Instance,
            Icon = "search",
            Pos = UDim2.fromOffset(7, 7),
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

        local function RefreshSearchGeometry()
            local Scale = Library:GetScreenScale()
            local function Even(Value) return math.max(2, math.floor(Value * Scale / 2 + 0.5) * 2) end
            local WidthPixels = math.max(2, math.floor(SearchW * Scale + 0.5))
            local HeightPixels, IconPixels = Even(30), Even(16)
            local Origin = Items.TopBar.Instance.AbsolutePosition
            local Bounds = Items.TopBar.Instance.AbsoluteSize
            local Left = math.floor(Origin.X + SearchX * Scale + 0.5) - Origin.X
            local Top = math.floor(Origin.Y + (Bounds.Y - HeightPixels) / 2 + 0.5) - Origin.Y
            Items.Search.Instance.Position = UDim2.fromOffset(Left / Scale, Top / Scale)
            Items.Search.Instance.Size = UDim2.fromOffset(WidthPixels / Scale, HeightPixels / Scale)
            if Items.Search.Stroke then Items.Search.Stroke.Instance.Thickness = 1 / Scale end
            Items.SearchIcon.Instance.Position = UDim2.fromOffset(
                math.floor(7 * Scale + 0.5) / Scale, (HeightPixels - IconPixels) / (2 * Scale))
            Items.SearchIcon.Instance.Size = UDim2.fromOffset(IconPixels / Scale, IconPixels / Scale)
            local TextLeft = math.floor(30 * Scale + 0.5)
            local TextRight = math.floor(8 * Scale + 0.5)
            Items.SearchBox.Instance.Position = UDim2.fromOffset(TextLeft / Scale, 0)
            Items.SearchBox.Instance.Size = UDim2.fromOffset(
                (WidthPixels - TextLeft - TextRight) / Scale, HeightPixels / Scale)
            Items.SearchBox.Instance.TextYAlignment = Enum.TextYAlignment.Center
            local CloudSize = math.max(2, math.floor(20 * Scale + 0.5))
            local CloudLeft = Left - math.floor(12 * Scale + 0.5) - CloudSize
            local CenterY = Top + HeightPixels / 2
            Items.SaveIcon.Instance.Position = UDim2.fromOffset(CloudLeft / Scale, (CenterY - CloudSize / 2) / Scale)
            Items.SaveIcon.Instance.Size = UDim2.fromOffset(20, 20)
            Items.SaveHit.Instance.Position = UDim2.fromOffset((CloudLeft - 6 * Scale) / Scale, (CenterY - 16 * Scale) / Scale)
            Items.SaveHit.Instance.Size = UDim2.fromOffset(32, 32)
        end
        RefreshSearchGeometry()
        Library:Connect(Items.TopBar.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshSearchGeometry)
        Library:Connect(Items.TopBar.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshSearchGeometry)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshSearchGeometry)

        Items.Username = MakeText({
            Parent = Items.TopBar.Instance,
            Text = Window.Name,
            TextSize = 16,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, Inset, 0.5, 0),
            Size = UDim2.fromOffset(SearchX - Inset - 48, 18),
            Color = "Text",
            Align = Enum.TextXAlignment.Left,
            Truncate = true,
            Z = 3
        })

        local function MakeAvatar(Parent, Props)
            local Avatar = Library:Create("ImageLabel", {
                Parent = Parent,
                AnchorPoint = Props.Anchor or Vector2.new(0, 0),
                Position = Props.Pos,
                Size = UDim2.fromOffset(Props.Size, Props.Size),
                BackgroundColor3 = Library.Theme.Element,
                ZIndex = Props.Z,
                BorderSizePixel = 0,
                Image = "rbxthumb://type=AvatarHeadShot&id="
                .. LocalPlayer.UserId
                .. "&w=" .. Props.Res .. "&h=" .. Props.Res
            }):AddToTheme({ BackgroundColor3 = "Element" })

            Corner(Avatar.Instance, Props.Round)
            return Avatar
        end

        Items.Avatar = MakeAvatar(Items.Rail.Instance, {
            Anchor = Vector2.new(0.5, 1),
            Pos = UDim2.new(0, RailMetrics.IconCenter, 1, -16),
            Size = 30,
            Res = 60,
            Round = 20,
            Z = 3
        })

        Items.ProfileHit = MakeButton({
            Parent = Items.Rail.Instance,
            Anchor = Vector2.new(0.5, 1),
            Pos = UDim2.new(0, RailMetrics.IconCenter, 1, -10),
            Size = UDim2.fromOffset(42, 42),
            Z = 5
        })

        local Profile = {
            IsOpen = false,
            Debounce = false
        }

        local ProfileW = 240

        local ProfilePanel = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(ProfileW, 272),
            Color = "Section",
            Round = 10,
            Z = 45
        })

        ProfilePanel.Instance.Visible = false

        MakeAvatar(ProfilePanel.Instance, {
            Pos = UDim2.fromOffset(14, 14),
            Size = 42,
            Res = 100,
            Round = 21,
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
            Raw = Color3.new(1, 1, 1),
            Round = 20,
            Z = 47
        })

        Library:RegisterGradient(Library:Create("UIGradient", {
            Parent = ScaleFill.Instance
        }).Instance)

        local ScaleKnob = MakeFrame({
            Parent = ScaleTrack.Instance,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new((Library.UserScale - 0.5), 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Raw = Color3.fromRGB(197, 197, 197),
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
            Text = "Menu toggle",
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
            KeyIcon:Tween({ ImageColor3 = Library.Theme.DimText })
        end)

        local KeyPanelW, KeyPanelH = 280, 440
        local KeyPanel = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(KeyPanelW, KeyPanelH),
            Color = "Section", Round = 8,
            Stroke = "Border", StrokeTransparency = 0.5, Z = 46
        })
        KeyPanel.Instance.Visible = false
        MakeImage({ Parent = KeyPanel.Instance, Icon = "settings",
            Pos = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(13, 13), Color = "DimIcon", Z = 47 })
        MakeText({ Parent = KeyPanel.Instance, Text = "Settings", TextSize = 13,
            Pos = UDim2.fromOffset(29, 5), Size = UDim2.fromOffset(120, 20), Z = 47 })
        MakeFrame({ Parent = KeyPanel.Instance, Pos = UDim2.fromOffset(9, 28),
            Size = UDim2.fromOffset(KeyPanelW - 18, 1), Color = "Line", Alpha = 0.5, Z = 47 })
        local KeyScroll = Library:Create("ScrollingFrame", {
            Parent = KeyPanel.Instance, Position = UDim2.fromOffset(0, 32),
            Size = UDim2.new(1, 0, 1, -40), BackgroundTransparency = 1,
            BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Library.Theme.DimIcon,
            ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.fromOffset(0, 0),
            Active = true, ZIndex = 47, ClipsDescendants = true
        }):AddToTheme({ ScrollBarImageColor3 = "DimIcon" })
        local KeyBody = MakeFrame({ Parent = KeyScroll.Instance, Pos = UDim2.fromOffset(0, -32),
            Size = UDim2.fromOffset(KeyPanelW - 6, 820), Z = 47 })
        MakeText({ Parent = KeyBody.Instance, Text = "Bind", TextSize = 13,
            Pos = UDim2.fromOffset(11, 35), Size = UDim2.fromOffset(100, 20), Color = "DimText", Z = 47 })
        local KeyBox, KeyText, KeyBoxHit = MakeKeyButton({
            Parent = KeyBody.Instance, Pos = UDim2.fromOffset(KeyPanelW - 51, 35),
            Key = Library.MenuKeybind, Z = 47
        })
        local SettingsSwitches = {}
        local function SettingsSwitch(Name, Y, Get, Set)
            MakeText({ Parent = KeyBody.Instance, Text = Name, TextSize = 13,
                Pos = UDim2.fromOffset(11, Y), Size = UDim2.fromOffset(110, 22), Color = "DimText", Z = 47 })
            local Track = MakeFrame({ Parent = KeyBody.Instance,
                Pos = UDim2.fromOffset(KeyPanelW - 37, Y + 4), Size = UDim2.fromOffset(26, 14),
                Color = "Element", Round = 7, Z = 47 })
            local Dot = MakeFrame({ Parent = Track.Instance, Pos = UDim2.fromOffset(2, 2),
                Size = UDim2.fromOffset(10, 10), Color = "DimIcon", Round = 5, Z = 48 })
            local function Refresh()
                local On = Get()
                local TrackKey, DotKey = On and "AccentSoft" or "Element", On and "Accent" or "DimIcon"
                Track:ChangeItemTheme({ BackgroundColor3 = TrackKey })
                Dot:ChangeItemTheme({ BackgroundColor3 = DotKey })
                Track:Tween({ BackgroundColor3 = Library.Theme[TrackKey] })
                Dot:Tween({ BackgroundColor3 = Library.Theme[DotKey], Position = UDim2.fromOffset(On and 14 or 2, 2) })
            end
            local Hit = MakeButton({ Parent = KeyBody.Instance,
                Pos = UDim2.fromOffset(7, Y), Size = UDim2.fromOffset(KeyPanelW - 14, 23), Z = 49 })
            Hit:Connect("MouseButton1Down", function()
                local Value = not Get()
                local Success, Result = Library:SafeCall(Set, Value)
                Refresh()
                if Success and Result ~= false and Value and Get() == true then Library:PlayUISound("Toggle") end
            end)
            table.insert(SettingsSwitches, Refresh)
            Refresh()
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
            if Library.WatermarkBar then Library.WatermarkBar:FadeDescendants(Value) end
            Library:SetControlFlag("UIStatusBar", Value)
        end)
        Library.Flags.UIStatusBar = Library.StatusBarVisible == true
        Library.SetFlags.UIStatusBar = function(Value)
            Library.StatusBarVisible = Value == true
            Library.Flags.UIStatusBar = Library.StatusBarVisible
            if Library.WatermarkBar then Library.WatermarkBar:FadeDescendants(Library.StatusBarVisible) end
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
            Callback = function(Value)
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

        local BackgroundY = 200
        local BackgroundHost = { Width = KeyPanelW - 6 }
        function BackgroundHost:AddRow(Height)
            local Row = MakeFrame({ Parent = KeyBody.Instance, Pos = UDim2.fromOffset(0, BackgroundY),
                Size = UDim2.fromOffset(self.Width, Height), Z = 46 })
            BackgroundY += Height + 4
            return Row
        end
        local function LiftControl(Control)
            for _, Child in Control.Items.Row.Instance:GetDescendants() do
                if Child:IsA("GuiObject") then Child.ZIndex += 42 end
            end
        end
        local UrlRequest, UrlThread = 0, nil
        local function LoadBackgroundUrl(Url)
            Url = tostring(Url):match("^%s*(.-)%s*$")
            UrlRequest += 1
            local Request = UrlRequest
            WallpaperRenderer.Loading = Url ~= ""
            if WallpaperRenderer.Video then WallpaperRenderer.Video.Instance.Playing = false end
            -- Let superseded downloads reach their Alive check and release native probes safely.
            if Url == "" then WallpaperRenderer:Queue() return end
            UrlThread = Library:Thread(function()
                local Actions = Library.NativeActions
                local LoadedKind
                local function Load()
                    local Asset, Width, Height, Animation = Library:LoadBackgroundAsset(Url, function()
                        while not Window.IsOpen and not Library.Stopping and Request == UrlRequest
                            and Items.Wallpaper.Instance.Parent ~= nil do task.wait(0.1) end
                        return not Library.Stopping and Request == UrlRequest and Items.Wallpaper.Instance.Parent ~= nil
                    end)
                    -- Commit only after download, format validation and image decoding succeed.
                    WallpaperRenderer:SetSource(Asset, Width, Height, Animation)
                    Library.WallpaperAsset, Library.WallpaperUrl, Library.WallpaperAnimation = Asset, Url, Animation
                    Library.WallpaperDimensions = Vector2.new(Width, Height)
                    Library:SetControlFlag("UIBackgroundUrl", Url)
                    LoadedKind = Animation and (Animation.Kind == "Video" and "video" or "gif") or "image"
                end
                local Ok, Failure = pcall(Load)
                if Request ~= UrlRequest or Library.Unloaded or Library.Stopping then return end
                WallpaperRenderer.Loading = false
                WallpaperRenderer:Queue()
                if Actions then
                    Actions:Step("background." .. (LoadedKind or "load") .. (Ok and ".loaded" or ".failed"), Ok, 12)
                    if not Ok then Actions:Fail(tostring(Failure):match("background%.[%w_]+") or tostring(Failure), 12) end
                elseif not Ok then warn("[Nemesis] " .. tostring(Failure)) end
            end)
        end
        local UrlInput = Library.Textbox(BackgroundHost, {
            Name = "Image URL", Placeholder = "GIF / video / PNG / Pinterest URL", Finished = true,
            Callback = LoadBackgroundUrl
        })
        LiftControl(UrlInput)
        Library.Flags.UIBackgroundUrl = Library.PendingWallpaperUrl or Library.WallpaperUrl or ""
        UrlInput.Items.Input.Instance.Text = Library.Flags.UIBackgroundUrl
        Library.SetFlags.UIBackgroundUrl = function(Value)
            if type(Value) ~= "string" or Value == "" then return end
            UrlInput.Items.Input.Instance.Text = Value
            if Value == Library.WallpaperUrl and WallpaperRenderer.Animation == Library.WallpaperAnimation then
                Library:SetControlFlag("UIBackgroundUrl", Value)
                return
            end
            LoadBackgroundUrl(Value)
        end
        if Library.PendingWallpaperUrl then
            local Pending = Library.PendingWallpaperUrl
            Library.PendingWallpaperUrl = nil
            Library:Defer(function()
                if not Library.Unloaded and not Library.Stopping and UrlRequest == 0 then
                    LoadBackgroundUrl(Pending)
                end
            end)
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
                Callback = function(Value) WallpaperRenderer:Set(Key, Value) end
            })
            LiftControl(Control)
        end
        local Visibility = Library.Slider(BackgroundHost, {
            Name = "Image visibility", Min = 0, Max = 100, Decimals = 0.1, Default = 100,
            Suffix = "%", Flag = "UIImageVisibility", Callback = function(Value)
                WallpaperRenderer:Set("Opacity", Value)
            end
        })
        LiftControl(Visibility)
        local BackgroundTone = { Darkness = 0.78, Transparency = 0, Color = Color3.new(0, 0, 0) }
        local function RefreshBackgroundTone()
            Items.WallpaperTint.Instance.BackgroundColor3 = BackgroundTone.Color
            local Opacity = BackgroundTone.Darkness * (1 - BackgroundTone.Transparency)
            SetRest(Items.WallpaperTint.Instance, "BackgroundTransparency", 1 - Opacity)
        end
        local Darkness = Library.Slider(BackgroundHost, {
            Name = "Darkening", Min = 0, Max = 100, Decimals = 0.1, Default = 78,
            Suffix = "%", Flag = "UIBackgroundDarkness", Callback = function(Value)
                BackgroundTone.Darkness = math.clamp(Value / 100, 0, 1)
                RefreshBackgroundTone()
            end
        })
        LiftControl(Darkness)
        local Tint = Library.Colorpicker(BackgroundHost, {
            Name = "Background tint", Default = Color3.new(0, 0, 0), Flag = "UIBackgroundTint",
            Callback = function(Color, Alpha)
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
                Callback = function(Value) WallpaperRenderer:Set(Key, Value) end
            })
            LiftControl(Control)
        end
        KeyBody.Instance.Size = UDim2.fromOffset(KeyPanelW - 6, BackgroundY + 8)
        KeyScroll.Instance.CanvasSize = UDim2.fromOffset(0, BackgroundY - 24)

        local KeyState = {
            IsOpen = false,
            Debounce = false,
            Picking = false,
            Host = Profile
        }

        local function FitSettingsPanel()
            local PScale = Library:GetScreenScale()
            local Camera = Workspace.CurrentCamera
            if not Camera then return end
            local Bounds = Camera.ViewportSize / PScale
            KeyPanelH = math.max(100, math.min(440, H * 0.8, Bounds.Y - 24))
            KeyPanel.Instance.Size = UDim2.fromOffset(KeyPanelW, KeyPanelH)
        end
        FitSettingsPanel()
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), FitSettingsPanel)
        Library:Connect(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), FitSettingsPanel)
        local function KeyPlace(Off)
            FitSettingsPanel()
            local Anchor = KeyIcon.Instance
            local PScale = Library:GetScreenScale()
            local Right = Anchor.AbsolutePosition.X + Anchor.AbsoluteSize.X
            local PX = Right / PScale + 8 + (Off or 0)
            local PY = (Anchor.AbsolutePosition.Y + GuiInset) / PScale - 4

            local Viewport = Workspace.CurrentCamera.ViewportSize / PScale
            return UDim2.fromOffset(
                math.clamp(PX, 8, math.max(Viewport.X - KeyPanelW - 8, 8)),
                math.clamp(PY, 8, math.max(Viewport.Y - KeyPanelH - 8, 8))
            )
        end

        AttachPopup({
            Popup = KeyState,
            Frame = KeyPanel,
            Level = 46,
            GetAnchor = function()
                return KeyIconHit.Instance
            end,
            Place = KeyPlace,
            From = -6,
            To = 2,
            Retreat = RetreatLeft
        })

        KeyIconHit:Connect("MouseButton1Down", function()
            KeyState:SetOpen(not KeyState.IsOpen)
        end)

        KeyBoxHit:Connect("MouseButton1Click", function()
            CaptureKey(KeyState, KeyText.Instance, function(Key)
                if Key then Library.MenuKeybind = Key end
                KeyText.Instance.Text = KeyName(Library.MenuKeybind)
            end, true)
        end)

        -- Host the native library button in the profile panel.
        local UnloadSection = { Width = ProfileW }
        function UnloadSection:AddRow(Height)
            return MakeFrame({
                Parent = ProfilePanel.Instance,
                Pos = UDim2.fromOffset(-1, 231),
                Size = UDim2.fromOffset(self.Width, Height),
                Z = 46
            })
        end

        local UnloadButton = Library.Button(UnloadSection, {
            Name = "Unload",
            Callback = function()
                if Library.UnloadRecovery then return end
                Library.LastUnloadClick = os.clock()
                Library:Unload()
            end
        })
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
        Items.Username:ChangeItemTheme({ TextColor3 = function()
            Library.RefreshNavigationTitle(Window)
            return Library.Theme.Text
        end })

        Items.Root:MakeDraggable(Items.Root.Instance, "Render", {
            Items.Main.Instance, Items.TopBar.Instance, Items.Brand.Instance,
            Items.Rail.Instance, Items.Content.Instance
        })

        table.insert(Library.Windows, Window)
        Library:UpdateInputCapture()

        function Window:Center()
            local CScale = Library:GetScreenScale()
            local Vp = Workspace.CurrentCamera.ViewportSize

            Items.Root.Instance.Position = UDim2.fromOffset(
                Vp.X / (2 * CScale) - RootW / 2,
                Vp.Y / (2 * CScale) - RootH / 2
            )
        end

        function Window:LayoutRail()
            local Scroll = Items.RailScroll.Instance
            local Height = #Window.Tabs * 42
            Scroll.CanvasSize = UDim2.fromOffset(0, Height)
            Scroll.ScrollBarThickness = Height > H - 124 and 3 or 0
        end

        function Window:FitSubBar(Instant)
            local Tab = Window.Current
            if not Tab or not Tab.SubLayout then return end
            if #Tab.Subs == 0 then return end

            local ContentScale = Library:GetScreenScale()
            local Content = Tab.SubLayout.AbsoluteContentSize.Y / ContentScale
            local Row = Tab.Items.SubRow.Instance
            Row.ScrollingEnabled = true
            Row.ScrollBarThickness = Content > H - 74 and 2 or 0
        end

        function Window:LayoutSubBar(Instant)
            local Tab = Window.Current
            local RootSub = Tab and Tab.Current
            Items.SubBar.Instance.Visible = RootSub ~= nil
            for _, Category in Window.Tabs do
                for _, Sub in Category.Subs do
                    if Sub.Items.PageTabs then
                        Sub.Items.PageTabs.Instance.Visible = Sub == RootSub
                    end
                end
            end
            local Y = RootSub and ContentY or (TopH + 12)
            Window.ContentH = H - Y - Inset
            Items.Content.Instance.Position = UDim2.fromOffset(SubX, Y)
            Items.Content.Instance.Size = UDim2.fromOffset(SubW, Window.ContentH)
            for _, PageTab in Window.Tabs do
                PageTab.Items.Page.Instance.Size = UDim2.fromOffset(SubW, Window.ContentH)
                PageTab:ReflowContent()
            end
            Window:FitSubBar(Instant)
        end

        Window.FadeInfo = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        Window.CloseFadeInfo = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

        function Window:SetOpen(Bool)
            if Library.Unloaded then return end
            if Bool and Session.UIBootRunning then return end
            Window.IsOpen = Bool
            WallpaperRenderer:SetVisible(Bool)
            if Bool then Library:CompleteBootstrap() end
            Library:UpdateInputCapture()

            if not Bool then
                Library:CloseAllPopups()
            end

            local Sub = Window.Current and Window.Current.Current
            if Bool and Sub and Sub.SnapVisible then
                Sub:SnapVisible()
            end

            if Bool and Window.PlayIntro then
                Window:PlayIntro()
            else
                Items.Root:FadeDescendants(Bool, nil, Bool and Window.FadeInfo or Window.CloseFadeInfo)
            end
        end

        Library:Connect(UserInputService.InputBegan, function(Input, Processed)
            if Library.Binding or Library.BlockedInput == Input then return end
            if UserInputService:GetFocusedTextBox() then return end
            if Processed and Input.UserInputType ~= Enum.UserInputType.Keyboard then return end

            if Input.KeyCode == Library.MenuKeybind then
                Window:SetOpen(not Window.IsOpen)
            end
        end)

        local function RunSearch(Query)
            Query = string.lower(string.match(Query, "^%s*(.-)%s*$"))
            local RootSub = Window.Current and Window.Current.Current
            local Current = RootSub and RootSub.CurrentPage
            local BestSub
            local BestRow
            local BestRank = 0

            for _, Data in Library.Searchables do
                if Data.Window ~= Window then continue end

                local Section = Data.Section
                local Rank = 0
                if Query ~= "" then
                    local Name = string.lower(Data.Name)
                    if Name == Query then
                        Rank = 3
                    elseif string.find(Name, Query, 1, true) then
                        Rank = 2
                    elseif Section and string.find(string.lower(Section.Name), Query, 1, true) then
                        Rank = 1
                    end
                end

                Data.Visible = Query == "" or Rank > 0
                if Section then
                    Section.Dirty = true
                    if Rank > BestRank then
                        BestSub = Section.SubTab
                        BestRow = Data
                        BestRank = Rank
                    end
                end
            end

            for _, Tab in Window.Tabs do
                for _, Sub in Tab:GetPages() do
                    for _, Section in Sub.Sections do
                        if Section.Dirty then
                            Section.Dirty = false
                            Section:Reflow()
                        end
                    end
                end
            end

            local Navigate = BestSub and BestSub ~= Current
            if Navigate then
                local Root = BestSub.ParentSub or BestSub
                Root.CurrentPage = BestSub
                BestSub:Select(true)
            end

            local Sub = BestSub or Current
            if Sub and #Sub.Sections > 0 then
                local Sig = tostring(Sub)

                for _, Section in Sub.Sections do
                    for _, Data in Section.Rows do
                        Sig ..= Data.Visible ~= false and "1" or "0"
                    end
                end

                if Sig ~= Window.SearchSig then
                    Window.SearchSig = Sig
                    if not Navigate then Sub:Show(true) end
                end
            end

            if BestRow then
                local Section = BestRow.Section
                local Scroll = BestSub.Tab.Items.Page.Instance
                local RowY = BestSub.Items.Page.Instance.Position.Y.Offset + Section.Y + Section.Items.Frame.Instance.Position.Y.Offset + BestRow.Y
                local ViewHeight = Scroll.Size.Y.Offset
                local CanvasHeight = Scroll.CanvasSize.Y.Offset
                Scroll.CanvasPosition = Vector2.new(0, math.clamp(RowY - 8, 0, math.max(CanvasHeight - ViewHeight, 0)))
            end
        end

        Library:Connect(Items.SearchBox.Instance:GetPropertyChangedSignal("Text"), function()
            RunSearch(Items.SearchBox.Instance.Text)
        end)

        function Window:PlayIntro()
            Items.Root:FadeDescendants(true, function()
                if not Window.IsOpen then return end
                for _, Tab in Window.Tabs do
                    for _, Page in Tab:GetPages() do
                        for _, Section in Page.Sections do Section:RefreshDividers() end
                    end
                end
            end, Window.FadeInfo)
        end

        Library:Defer(function()
            if Params.Visible ~= false and Window.IsOpen then
                Library:CompleteBootstrap()
                Window:PlayIntro()
            end
        end)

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

    local function FitControlIcon(Glyph, Parent, X, Size, FromLeft, CenterObject)
        local function Refresh()
            local Scale = Library:GetScreenScale()
            local Bounds, Origin = Parent.AbsoluteSize, Parent.AbsolutePosition
            local Pixels = math.max(2, math.floor(Size * Scale / 2 + 0.5) * 2)
            local Edge = FromLeft and X * Scale or (Bounds.X + X * Scale - Pixels)
            local Left = math.floor(Origin.X + Edge + 0.5) - Origin.X
            local CenterY = CenterObject and (CenterObject.AbsolutePosition.Y + CenterObject.AbsoluteSize.Y / 2)
                or (Origin.Y + Bounds.Y / 2 + 1)
            local Top = math.floor(CenterY - Pixels / 2 + 0.5) - Origin.Y
            Glyph.Instance.AnchorPoint = Vector2.new(0, 0)
            Glyph.Instance.Size = UDim2.fromOffset(Pixels / Scale, Pixels / Scale)
            Glyph.Instance.Position = UDim2.fromOffset(Left / Scale, Top / Scale)
        end
        Library:Connect(Parent:GetPropertyChangedSignal("AbsolutePosition"), Refresh)
        Library:Connect(Parent:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Refresh)
        if CenterObject then
            Library:Connect(CenterObject:GetPropertyChangedSignal("AbsolutePosition"), Refresh)
            Library:Connect(CenterObject:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        end
        Refresh()
    end
    local function BuildStatusIcon(Parent, X, Config, Owner, HasValue)
        Config = NormalizeStatus(Config, HasValue)
        local Badge = { Config = Config, Kind = false, Visible = true }
        local Glyph = MakeImage({
            Parent = Parent,
            Icon = "triangle-alert",
            Raw = StatusPresets.Warning.Color,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, X, 0.5, 0),
            Size = UDim2.fromOffset(20, 20),
            Z = 9
        })
        FitControlIcon(Glyph, Parent, X, 16, false, HasValue and Owner.Items.Box.Instance or nil)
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

    local function NavigationTitleColor(Tab)
        if not Tab then return Library.Theme.Text end
        local Name = string.lower(Tab.Name)
        if Name == "main" or Name == "safe" or Name == "save" then return StatusPresets.Shield.Color end
        if Name == "unsafe" then return StatusPresets.Warning.Color end
        local Preset = StatusPresets[Tab.StatusKind]
        return Preset and Preset.Color or Library.Theme.Accent
    end

    Library.RefreshNavigationTitle = function(Self)
        local Window = Self
        local Items, Tab = Window.Items, Window.Current
        local function Escape(Value)
            local Text = tostring(Value)
            Text = string.gsub(Text, "&", "&amp;")
            Text = string.gsub(Text, "<", "&lt;")
            Text = string.gsub(Text, ">", "&gt;")
            return Text
        end
        local function Colored(Text, Color)
            return '<font color="#' .. Color:ToHex() .. '">' .. Escape(Text) .. '</font>'
        end
        Items.Username.Instance.RichText = true
        local Separator = Colored(" / ", Library.Theme.DimText)
        local Text = Colored(Window.Name, Library.Theme.DimText)
        if Tab then
            local SelectedColor = NavigationTitleColor(Tab)
            local SelectedName = Tab.Current and Tab.Current.Name or Tab.Name
            Text ..= Separator .. Colored(SelectedName, SelectedColor)
            local Page = Tab.Current and Tab.Current.CurrentPage
            if Page then
                local PageColor = Page.ActiveColor and Page.ActiveColor ~= "Accent"
                    and Library.Theme[Page.ActiveColor] or SelectedColor
                Text ..= Separator .. Colored(Page.PageName or Page.Name, PageColor)
            end
            Items.SideTitle.Instance.Text = Tab.Name
            Items.SideTitle:ChangeItemTheme({ TextColor3 = function() return NavigationTitleColor(Window.Current) end })
            Items.SideTitle.Instance.TextColor3 = NavigationTitleColor(Tab)
        end
        Items.Username.Instance.Text = Text
    end

    -- Center against the rendered background, not two independently rounded
    -- logical coordinates. This also follows animated bar height at 85% scale.
    local function AlignNavigationAccent(Bar, Surface)
        local Object, Background = Bar.Instance, Surface.Instance
        Object.AnchorPoint = Vector2.new(0, 0)
        local function Refresh()
            local Parent = Object.Parent
            if not Parent or not Background.Parent then return end
            local Scale = Library:GetScreenScale()
            local Top = math.floor(Background.AbsolutePosition.Y + 0.5)
            local Bottom = math.floor(Background.AbsolutePosition.Y + Background.AbsoluteSize.Y + 0.5)
            local Height = math.floor(Object.AbsoluteSize.Y + 0.5)
            local PixelY = math.floor((Top + Bottom - Height) * 0.5 + 0.5)
            local Y = (PixelY - Parent.AbsolutePosition.Y) / Scale
            local Position = Object.Position
            if math.abs(Position.Y.Offset - Y) > 0.0001 or Position.Y.Scale ~= 0 then
                Object.Position = UDim2.new(Position.X.Scale, Position.X.Offset, 0, Y)
            end
        end
        Library:Connect(Background:GetPropertyChangedSignal("AbsolutePosition"), Refresh)
        Library:Connect(Background:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        Library:Connect(Object:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Refresh)
        Refresh()
    end
    -- Selection polish follows unslop by Damir Sokolovsky (@heydamir), CC BY 4.0.
    -- One neutral surface and a low-contrast hairline across all navigation layers.
    local function BindNavigationSelection(Surface, Hit, IsSelected, SelectedTransparency)
        Surface:ChangeItemTheme({ BackgroundColor3 = "Navigation" })
        Surface.Instance.BackgroundColor3 = Library.Theme.Navigation
        Surface.Stroke = Library:Create("UIStroke", {
            Parent = Surface.Instance, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            LineJoinMode = Enum.LineJoinMode.Round,
            Thickness = 1, Color = Library.Theme.Text, Transparency = 1
        }):AddToTheme({ Color = "Text" })
        local Hovered = false
        local function Refresh(Instant)
            local Selected = IsSelected()
            local Fill = Selected and (SelectedTransparency or 0.12) or (Hovered and 0.55 or 1)
            local Edge = Selected and 0.93 or (Hovered and 0.97 or 1)
            local Info = TweenInfo.new(Instant and 0 or 0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
            Library:StampResting(Surface.Instance, "BackgroundTransparency", Fill)
            Library:StampResting(Surface.Stroke.Instance, "Transparency", Edge)
            Surface:Tween({ BackgroundTransparency = Fill }, Info)
            Surface.Stroke:Tween({ Transparency = Edge }, Info)
        end
        Hit:OnHover(function()
            Hovered = true
            Refresh()
        end, function()
            Hovered = false
            Refresh()
        end)
        Refresh(true)
        return Refresh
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
        local Index = #Window.Tabs
        local RowY = Index * 42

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
            ScrollBarImageColor3 = Library.Theme.Accent,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            Visible = false,
            ZIndex = 3
        }):AddToTheme({ ScrollBarImageColor3 = "Accent" })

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
                if Sub.ReflowGrid then Sub:ReflowGrid() end
                local Height = Sub.CustomHeight or 0
                for _, Column in Sub.Columns do
                    local ColumnHeight = Column.Scroll.Instance.CanvasSize.Y.Offset
                    Column.Scroll.Instance.Size = UDim2.fromOffset(Window.ColW, ColumnHeight)
                    Height = math.max(Height, ColumnHeight)
                end
                local RootSub = Sub.ParentSub or Sub
                local Selected = Tab.Current == RootSub and RootSub.CurrentPage == Sub
                Sub.Items.Page.Instance.Position = UDim2.fromOffset(0, 0)
                Sub.Items.Page.Instance.Size = UDim2.fromOffset(Window.ContentW, Height)
                Sub.Items.Page.Instance.Visible = Window.Current == Tab and Selected and Height > 0
                Sub.Active = Window.Current == Tab and Selected
                if Selected then Y = Height end
            end
            local Scroll = Items.Page.Instance
            local CanvasHeight = math.max(Y, 0)
            local ViewHeight = Scroll.Size.Y.Offset
            local MaxScroll = math.max(CanvasHeight - ViewHeight, 0)
            Scroll.CanvasSize = UDim2.fromOffset(0, CanvasHeight)
            Scroll.ScrollingEnabled = MaxScroll > 0
            Scroll.ScrollBarThickness = MaxScroll > 0 and 5 or 0
            Scroll.CanvasPosition = Vector2.new(0, math.clamp(Scroll.CanvasPosition.Y, 0, MaxScroll))
        end

        Items.Row = MakeFrame({
            Parent = Window.Items.RailScroll.Instance,
            Pos = UDim2.fromOffset(56, RowY),
            Size = UDim2.new(1, -64, 0, 36),
            Color = "Light",
            Round = 3,
            Clip = true,
            Z = 3
        })

        -- The category is represented by its icon; its SubTabs occupy the named sidebar.
        Items.Row.Instance.Visible = false

        Items.DockRow = MakeFrame({
            Parent = Window.Items.RailScroll.Instance,
            Pos = UDim2.fromOffset(RailMetrics.IconCenter - 16, RowY + 2),
            Size = UDim2.fromOffset(32, 32),
            Color = "Light", Round = 4, Z = 3
        })
        SetRest(Items.DockRow.Instance, "BackgroundTransparency", 1)
        Items.DockBar = MakeFrame({
            Parent = Window.Items.RailScroll.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, RailMetrics.IconBarX, 0, RowY + 18),
            Size = UDim2.fromOffset(2, 0),
            Color = "Accent", Round = 1, Z = 4
        })
        AlignNavigationAccent(Items.DockBar, Items.DockRow)
        Items.DockIcon = MakeImage({
            Parent = Items.DockRow.Instance,
            Icon = Tab.Icon,
            Pos = UDim2.fromOffset(8, 8),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimIcon", Z = 4
        })
        Items.DockHit = MakeButton({
            Parent = Items.DockRow.Instance,
            Size = UDim2.fromScale(1, 1), Z = 6
        })
        Items.RefreshDockSelection = BindNavigationSelection(Items.DockRow, Items.DockHit, function()
            return Tab.Active
        end)
        SetRest(Items.Row.Instance, "BackgroundTransparency", 1)

        Items.Bar = MakeFrame({
            Parent = Items.Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(3, 0),
            Color = "Accent",
            Round = 4,
            Z = 4
        })

        Items.BarShadow = MakeAccentShadow(
            Items.Bar.Instance,
            UDim2.fromOffset(0, 0),
            UDim.new(0, 1),
            0
        )

        if Items.BarShadow then
            SetRest(Items.BarShadow, "Transparency", 1)
        end

        Items.Icon = MakeImage({
            Parent = Items.Row.Instance,
            Icon = Tab.Icon,
            Pos = UDim2.fromOffset(10, 10),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimIcon",
            Z = 4
        })

        local InitialPreset = StatusPresets[Tab.StatusKind]
        if InitialPreset then Items.Icon.Instance.ImageColor3 = InitialPreset.Color end

        Items.Label = MakeText({
            Parent = Items.Row.Instance,
            Text = Tab.Name,
            TextSize = 15,
            Pos = UDim2.fromOffset(34, 0),
            Size = UDim2.new(1, -42, 1, 0),
            Color = "DimText",
            Truncate = true,
            Z = 4
        })

        Items.Hit = MakeButton({
            Parent = Items.Row.Instance,
            Z = 6
        })

        Items.SubRow = Library:Create("ScrollingFrame", {
            Parent = Window.Items.Rail.Instance,
            Position = UDim2.fromOffset(RailMetrics.NavStart, 62),
            BackgroundTransparency = 1,
            ScrollBarThickness = 0,
            ScrollBarImageColor3 = Library.Theme.Accent,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollingEnabled = true,
            Selectable = false,
            Active = true,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.fromOffset(0, 0),
            Size = UDim2.new(0, Window.NavigationW, 1, -74),
            ZIndex = 21,
            BorderSizePixel = 0
        }):AddToTheme({ ScrollBarImageColor3 = "Accent" })

        Items.SubRow.Instance.Visible = false

        Items.SubLayout = Library:Create("UIListLayout", {
            Parent = Items.SubRow.Instance,
            FillDirection = Enum.FillDirection.Vertical,
            HorizontalAlignment = Enum.HorizontalAlignment.Left,
            VerticalAlignment = Enum.VerticalAlignment.Top,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 6)
        })

        Library:Create("UIPadding", {
            Parent = Items.SubRow.Instance,
            PaddingLeft = UDim.new(0, 0),
            PaddingRight = UDim.new(0, 0)
        })

        Tab.SubLayout = Items.SubLayout.Instance

        Library:Connect(Tab.SubLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
            if Window.Current == Tab then
                Window:FitSubBar(true)
            end
        end)

        Tab.Items = Items

        local function RestingIconColor()
            local Preset = StatusPresets[Tab.StatusKind]
            if Preset then return Preset.Color end
            return Tab.Active and Library.Theme.Accent or Library.Theme.DimIcon
        end

        function Tab:StatusIcon(Config)
            Config = NormalizeStatus(Config, false)
            if not self.StatusBadge then
                local Badge = { Instance = Items.Icon.Instance, Items = { Icon = Items.Icon }, Visible = true }
                function Badge:Set(Kind)
                    Kind = NormalizeStatus(Kind, false)
                    local Preset = StatusPresets[Kind]
                    self.Kind = Kind
                    Tab.StatusKind = Kind
                    ApplyIcon(Items.Icon.Instance, Preset and Preset.Icon or Tab.Icon)
                    ApplyIcon(Items.DockIcon.Instance, Preset and Preset.Icon or Tab.Icon)
                    if Tab.RefreshDock then Tab:RefreshDock() end
                    if Tab.Active then Library.RefreshNavigationTitle(Window) end
                    Items.Icon:ChangeItemTheme({ ImageColor3 = RestingIconColor })
                    local Color = RestingIconColor()
                    -- Cancel any in-flight selection/hover color animation.
                    Items.Icon:Tween({ ImageColor3 = Color }, TweenInfo.new(0))
                    Items.Icon.Instance.ImageColor3 = Color
                    Items.Icon.Instance.Visible = self.Visible and Kind ~= false
                    return self
                end
                function Badge:Get() return self.Kind end
                function Badge:SetVisible(Visible)
                    self.Visible = Visible == true
                    Items.Icon.Instance.Visible = self.Visible and self.Kind ~= false
                    return self
                end
                self.StatusBadge = Badge
            end
            return self.StatusBadge:Set(Config)
        end

        local DockHovered = false
        local function DockIconColor()
            if DockHovered and not Tab.Active then return Color3.fromRGB(255, 255, 255) end
            local Preset = StatusPresets[Tab.StatusKind]
            if Preset then return Preset.Color end
            local Name = string.lower(Tab.Name)
            if Name == "unsafe" then return StatusPresets.Warning.Color end
            if Name == "safe" or Name == "save" then return StatusPresets.Shield.Color end
            return Tab.Active and Library.Theme.Accent or Library.Theme.DimIcon
        end
        local function RefreshDock()
            Items.DockIcon:ChangeItemTheme({ ImageColor3 = DockIconColor })
            Items.DockIcon:Tween({ ImageColor3 = DockIconColor() })
            Items.RefreshDockSelection()
            Items.DockBar:Tween({ Size = UDim2.fromOffset(2, Tab.Active and 16 or 0) })
        end

        Tab.RefreshDock = RefreshDock
        RefreshDock()

        Items.DockHit:OnHover(function()
            DockHovered = true
            if not Tab.Active then RefreshDock() end
        end, function()
            DockHovered = false
            if not Tab.Active then RefreshDock() end
        end)

        function Tab:SetVisual(Active)
            Tab.Active = Active
            RefreshDock()
            if Active then
                Library.RefreshNavigationTitle(Window)
            end

            Library:StampResting(Items.Row.Instance, "BackgroundTransparency", Active and 0 or 1)

            if Items.BarShadow then
                Library:StampResting(Items.BarShadow, "Transparency", Active and 0 or 1)
                Items.BarShadow.Transparency = Active and 0 or 1
            end

            Items.Icon:ChangeItemTheme({ ImageColor3 = RestingIconColor })
            Items.Icon:Tween({ ImageColor3 = RestingIconColor() })

            local LabelColor = Active and "AccentText" or "DimText"
            Items.Label:ChangeItemTheme({ TextColor3 = LabelColor })
            Items.Label:Tween({ TextColor3 = Library.Theme[LabelColor] })
            Items.Row:Tween({ BackgroundTransparency = Active and 0 or 1 })
            Items.Bar:Tween({ Size = UDim2.fromOffset(3, Active and 16 or 0) })
        end

        Items.Row:OnHover(function()
            if Tab.Active then return end
            Items.Icon:Tween({ ImageColor3 = Library.Theme.Text })
        end, function()
            if Tab.Active then return end
            Items.Icon:Tween({ ImageColor3 = RestingIconColor() })
        end)

        local function EnterFirstSub(Instant)
            local Sub = Tab.Current or Tab.Subs[1]
            if not Sub then return end

            Tab.Current = Sub

            for _, Other in Tab.Subs do
                Other:SetVisual(Other == Sub)
            end

            Sub:Show(true)
            Tab:ReflowContent()
            Items.Page.Instance.Visible = true
        end

        function Tab:Select(Instant)
            if Window.Current == Tab then return end

            Library:CloseAllPopups()

            if Window.Current then
                Window.Current:SetVisual(false)
                Window.Current.Items.Page.Instance.Visible = false
                Window.Current.Items.SubRow.Instance.Visible = false

                if Window.Current.Current then
                    Window.Current.Current:Hide()
                end
            end

            Window.Current = Tab
            Tab:SetVisual(true)
            Items.SubRow.Instance.Visible = true

            EnterFirstSub(Instant)
            Window:LayoutSubBar()
        end

        Items.Hit:Connect("MouseButton1Down", function()
            Tab:Select()
        end)
        Items.DockHit:Connect("Activated", function()
            Tab:Select()
        end)

        if Params.StatusIcon ~= nil then Tab:StatusIcon(Params.StatusIcon) end
        table.insert(Window.Tabs, Tab)
        Window:LayoutRail()

        if #Window.Tabs == 1 then
            Window.Current = Tab
            Tab:SetVisual(true)
            Items.SubRow.Instance.Visible = true
        end

        return setmetatable(Tab, Library)
    end

    Library.SubTab = function(Self, Params)
        Params = Params or { }
        local StatusKind = Params.StatusIcon ~= nil and NormalizeStatus(Params.StatusIcon, false) or false
        local StatusPreset = StatusPresets[StatusKind]

        -- Calling SubTab on a sidebar entry creates a third-level page.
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
        local ColW = Window.ColW
        local Col2X = Window.Col2X

        if not ParentSub then
            SubTab.Pages = { SubTab }
            SubTab.CurrentPage = SubTab
        end

        local TextW = math.clamp(math.ceil(MeasureText(SubTab.Name, 13, 300, UiFont).X), 24, 160)
        -- The list already has outer margins; avoid adding a second inset.
        local RowW = Window.NavigationW
        local PillW = RowW - RailMetrics.NavInset

        SubTab.CollapsedW = PillW
        SubTab.ExpandedW = PillW

        Items.NavRow = MakeFrame({
            Parent = Tab.Items.SubRow.Instance,
            Size = UDim2.fromOffset(RowW, 34), Z = 21
        })
        Items.NavRow.Instance.LayoutOrder = #Tab.Subs
        if ParentSub then Items.NavRow.Instance.Parent = Library.UnusedHolder.Instance end

        Items.Pill = MakeFrame({
            Parent = Items.NavRow.Instance,
            Pos = UDim2.fromOffset(RailMetrics.NavInset, 0),
            Size = UDim2.fromOffset(PillW, 34),
            Color = "Light",
            Round = 6,
            Clip = true,
            Z = 22
        })

        SetRest(Items.Pill.Instance, "BackgroundTransparency", 1)
        Items.Pill.Instance.LayoutOrder = #Tab.Subs

        Items.Icon = MakeImage({
            Parent = Items.Pill.Instance,
            Icon = StatusPreset and StatusPreset.Icon or SubTab.Icon,
            Raw = StatusPreset and StatusPreset.Color,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 10, 0.5, 0),
            Size = UDim2.fromOffset(15, 15),
            Color = "DimIcon",
            Z = 23
        })

        FitControlIcon(Items.Icon, Items.Pill.Instance, 10, 15, true)

        Items.Label = MakeText({
            Parent = Items.Pill.Instance,
            Text = SubTab.Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 34, 0.5, 0),
            Size = UDim2.fromOffset(PillW - 42, 20),
            Color = "DimText",
            Truncate = true,
            Z = 23
        })

        Items.Bar = MakeFrame({
            Parent = Items.NavRow.Instance,
            Anchor = Vector2.new(0, 0.5), Pos = UDim2.new(0, RailMetrics.NavBarX, 0.5, 0),
            Size = UDim2.fromOffset(2, 0), Color = "Accent", Round = 1, Z = 23
        })
        AlignNavigationAccent(Items.Bar, Items.Pill)

        Items.Hit = MakeButton({
            Parent = Items.Pill.Instance,
            Z = 25
        })

        Items.RefreshPillSelection = BindNavigationSelection(Items.Pill, Items.Hit, function()
            return Tab.Current == SubTab
        end)

        Items.Page = MakeFrame({
            Parent = Tab.Items.Page.Instance,
            Size = UDim2.fromOffset(ContentW, ContentH),
            Z = 3
        })

        Items.Page.Instance.Visible = false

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
                local Y = 0

                for _, Section in Column.Sections do
                    Section.Y = Y
                    Section.Items.Holder.Instance.Position = UDim2.fromOffset(0, Y)
                    if Section.Height > 0 then
                        Y += Section.Height + 10
                    end
                end

                Scroll.Instance.CanvasSize = UDim2.fromOffset(0, math.max(Y - 10, 0))
                Tab:ReflowContent()
            end

            return Column
        end

        SubTab.Columns[1] = MakeColumn(0)
        SubTab.Columns[2] = MakeColumn(Col2X)
        SubTab.Items = Items
        function SubTab:ReflowGrid()
            if self.GridUpdating then return end
            self.GridUpdating = true
            local Occupied = {}
            for Side, Column in self.Columns do
                for _, Section in Column.Sections do
                    if Section.Height > 0 then Occupied[Side] = true break end
                end
            end
            -- Two populated columns share one width and the fixed column gap.
            -- Single-column pages retain content-fit cards.
            local Width = Occupied[1] and Occupied[2] and Window.ColW or nil
            for _, Column in self.Columns do
                for _, Section in Column.Sections do
                    if Section.GridWidth ~= Width then
                        Section.GridWidth = Width
                        Section:Reflow()
                    end
                end
            end
            self.GridUpdating = false
        end

        local RootSub = ParentSub or SubTab
        if not ParentSub then
            Items.PageTabs = Library:Create("ScrollingFrame", {
                Parent = Window.Items.SubBar.Instance,
                Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
                BorderSizePixel = 0, ScrollBarThickness = 2,
                ScrollBarImageColor3 = Library.Theme.Accent,
                ScrollingDirection = Enum.ScrollingDirection.X,
                AutomaticCanvasSize = Enum.AutomaticSize.X,
                CanvasSize = UDim2.fromOffset(0, 0),
                Visible = false, Active = true, ZIndex = 21
            }):AddToTheme({ ScrollBarImageColor3 = "Accent" })
            Library:Create("UIListLayout", {
                Parent = Items.PageTabs.Instance,
                FillDirection = Enum.FillDirection.Horizontal,
                SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6)
            })
        end
        local PageName = ParentSub and SubTab.Name or (Params.PageName or "Main")
        SubTab.PageName = PageName
        local PageIcon = ParentSub and Params.Icon or Params.PageIcon
        local PageIconWidth = PageIcon and 18 or 0
        local PageWidth = math.clamp(math.ceil(MeasureText(PageName, 14, 400, UiFont).X) + 32 + PageIconWidth, 64, 220)
        Items.PageButton = MakeFrame({
            Parent = RootSub.Items.PageTabs.Instance,
            Size = UDim2.fromOffset(PageWidth, 30), Color = "Light", Round = 4, Z = 22
        })
        Items.PageButton.Instance.LayoutOrder = ParentSub and #RootSub.Pages or 0
        if PageIcon then
            Items.PageIcon = MakeImage({
                Parent = Items.PageButton.Instance, Icon = PageIcon,
                Size = UDim2.fromOffset(16, 16), Color = "DimText", Z = 23
            })
            FitControlIcon(Items.PageIcon, Items.PageButton.Instance, 12, 16, true)
        end
        Items.PageLabel = MakeText({
            Parent = Items.PageButton.Instance, Text = PageName, TextSize = 14,
            Pos = UDim2.fromOffset(12 + PageIconWidth, 0), Size = UDim2.new(1, -24 - PageIconWidth, 1, 0),
            Align = PageIcon and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center, Truncate = true, Color = "DimText", Z = 23
        })
        Items.PageHit = MakeButton({ Parent = Items.PageButton.Instance, Z = 24 })
        local PageSelected = false
        Items.RefreshPageSelection = BindNavigationSelection(Items.PageButton, Items.PageHit, function()
            return PageSelected
        end, 0.65)
        function SubTab:SetPageVisual(Active)
            PageSelected = Active
            Items.RefreshPageSelection()
            local Color = Active and SubTab.ActiveColor or "DimText"
            if Color == "Accent" then Color = "AccentText" end
            Items.PageLabel:ChangeItemTheme({ TextColor3 = Color })
            Items.PageLabel:Tween({ TextColor3 = Library.Theme[Color] })
            if Items.PageIcon then
                Items.PageIcon:ChangeItemTheme({ ImageColor3 = Color })
                Items.PageIcon:Tween({ ImageColor3 = Library.Theme[Color] })
            end
        end
        Items.PageHit:Connect("Activated", function()
            RootSub.CurrentPage = SubTab
            SubTab:Select(true)
        end)

        function SubTab:SetVisual(Active, Instant)
            Items.RefreshPillSelection(Instant)
            Items.Bar:Tween({ Size = UDim2.fromOffset(2, Active and 16 or 0) }, Instant and TweenInfo.new(0) or nil)

            local Info = Instant and TweenInfo.new(0)
            or TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

            local LabelColor = Active and "AccentText" or "DimText"
            Items.Label:ChangeItemTheme({ TextColor3 = LabelColor })
            Items.Label:Tween({ TextColor3 = Library.Theme[LabelColor] }, Info)

            Items.Icon:ChangeItemTheme({ ImageColor3 = StatusPreset and function()
                return StatusPreset.Color
            end or (Active and "Accent" or "DimIcon") })
            Items.Icon:Tween({
                ImageColor3 = StatusPreset and StatusPreset.Color or (Active and Library.Theme.Accent or Library.Theme.DimIcon)
            }, Info)

        end

        Items.Pill:OnHover(function()
            if Tab.Current == SubTab or StatusPreset then return end
            Items.Icon:Tween({ ImageColor3 = Library.Theme.Text })
        end, function()
            if Tab.Current == SubTab or StatusPreset then return end
            Items.Icon:Tween({ ImageColor3 = Library.Theme.DimIcon })
        end)

        function SubTab:Show(Instant)
            local SelectedPage = RootSub.CurrentPage
            SubTab.Active = Window.Current == Tab and Tab.Current == RootSub and SelectedPage == SubTab
            Items.Page.Instance.Parent = Tab.Items.Page.Instance
            Items.Page.Instance.Visible = SubTab.Active
            for _, Page in RootSub.Pages do
                Page:SetPageVisual(Page == SelectedPage)
                for _, Section in Page.Sections do Section:Reflow() end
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
            if Window.Current ~= Tab then
                Tab.Items.Page.Instance.Visible = false
            end
            Library:SafeCall(OnDone)
        end

        function SubTab:SnapVisible()
            Tab:ReflowContent()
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
            end
            Tab:ReflowContent()
            Tab.Items.Page.Instance.CanvasPosition = Vector2.new(0, 0)
            Window:LayoutSubBar(true)
            Library.RefreshNavigationTitle(Window)
        end

        Items.Hit:Connect("Activated", function()
            SubTab:Select()
        end)

        if ParentSub then
            table.insert(RootSub.Pages, SubTab)
        else
            table.insert(Tab.Subs, SubTab)
            if #Tab.Subs == 1 then Tab.Current = SubTab end
        end
        SubTab:SetVisual(Tab.Current == SubTab, true)
        SubTab:Show(true)
        Window:LayoutSubBar(true)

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
        if Caption == 0 and Inset == 0 then return Host:AddRow(Height, Name) end
        if Caption > 0 and rawget(Host, "Rows") then Host.HasDetails = true end
        local Outer, Data = Host:AddRow(Height + Caption, Name)
        if Data then Data.LeadingInset = Inset end
        local Body = MakeFrame({
            Parent = Outer.Instance, Pos = UDim2.fromOffset(Inset, 0),
            Size = UDim2.new(1, -Inset, 0, Height), Z = Outer.Instance.ZIndex
        })
        local Glyph
        if Icon then
            Glyph = MakeImage({
                Parent = Outer.Instance, Icon = Icon, Color = "AccentText",
                Raw = typeof(Params.IconColor) == "Color3" and Params.IconColor or nil,
                Size = UDim2.fromOffset(16, 16), Pos = UDim2.fromOffset(12, math.floor((math.min(Height, 32) - 16) / 2)),
                Fit = true, Z = Outer.Instance.ZIndex + 1
            })
        end
        DescriptionLabel(Outer.Instance, Params.Description, Inset + 12, Height, Caption, Outer.Instance.ZIndex + 1)
        return Body, Data, Glyph
    end

    Library.Section = function(Self, Params)
        Params = Params or { }

        local SubTab = Self
        local Side = Params.Side or 1

        if Side == "Right" then Side = 2 end
        if Side == "Left" then Side = 1 end

        local Column = SubTab.Columns[Side] or SubTab.Columns[1]

        local Section = {
            Name = Params.Name or "Section",
            Icon = Params.Icon,
            Tooltip = Params.Tooltip,
            Description = Params.Description,
            SubTab = SubTab,
            Column = Column,
            Width = Column.Width,
            Y = 0,
            Height = 0,
            Rows = { },
            Dirty = false,
            Items = { }
        }

        local Items = { }

        -- Layout container remains transparent; only its pixel-aligned inset
        -- draws the card. Neither frame has a UIStroke or native border.
        Items.Holder = MakeFrame({
            Parent = Column.Scroll.Instance,
            Size = UDim2.fromOffset(Column.Width, 40),
            OutlineFree = true, Z = 3
        })
        Items.Surface = MakeFrame({
            Parent = Items.Holder.Instance, Size = UDim2.fromScale(1, 1),
            Color = "Section", Alpha = 0.05,
            Round = 6, OutlineFree = true, Z = 3
        })
        local function RefreshCardSurface()
            local Scale = Library:GetScreenScale()
            local Origin = Items.Holder.Instance.AbsolutePosition
            local Bounds = Items.Holder.Instance.AbsoluteSize
            local Left, Top = math.floor(Origin.X + 0.5), math.floor(Origin.Y + 0.5)
            local Right, Bottom = math.floor(Origin.X + Bounds.X + 0.5), math.floor(Origin.Y + Bounds.Y + 0.5)
            Items.Surface.Instance.Position = UDim2.fromOffset((Left - Origin.X) / Scale, (Top - Origin.Y) / Scale)
            Items.Surface.Instance.Size = UDim2.fromOffset(math.max(0, Right - Left) / Scale, math.max(0, Bottom - Top) / Scale)
            Items.Surface.Instance:FindFirstChildOfClass("UICorner").CornerRadius =
                UDim.new(0, math.max(2, math.floor(6 * Scale + 0.5)) / Scale)
        end
        RefreshCardSurface()
        Library:Connect(Items.Holder.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshCardSurface)
        Library:Connect(Items.Holder.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshCardSurface)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshCardSurface)

        Items.Header = MakeFrame({
            Parent = Items.Holder.Instance,
            Size = UDim2.fromOffset(Column.Width, 28),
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
            Size = UDim2.fromOffset(Column.Width, 14),
            Z = 3
        })

        local Caption = DescriptionHeight(Params.Description, Section.Width - 24)
        local HeaderHeight = 28 + Caption
        Section.HasDetails = Caption > 0
        Items.Label.Instance.Size = UDim2.new(1, -24, 0, 28)
        Items.Description = DescriptionLabel(Items.Header.Instance, Params.Description, 12, 26, Caption, 4)
        Items.Frame.Instance.Position = UDim2.fromOffset(0, HeaderHeight)
        Section.Items = Items

        function Section:RefreshDividerGeometry(Data)
            local Divider = Data.Divider.Instance
            local Row = Data.Frame.Instance
            local Scale = Library:GetScreenScale()
            local Origin, Bounds = Row.AbsolutePosition, Row.AbsoluteSize
            local Pixels = math.max(1, math.floor(Scale + 0.5))
            local Left = math.floor(Origin.X + 12 * Scale + 0.5)
            local Right = math.floor(Origin.X + Bounds.X - 12 * Scale + 0.5)
            local Top = math.floor(Origin.Y + Bounds.Y + 0.5) - Pixels
            Divider.Position = UDim2.fromOffset((Left - Origin.X) / Scale, (Top - Origin.Y) / Scale)
            Divider.Size = UDim2.fromOffset(math.max(0, Right - Left) / Scale, Pixels / Scale)
        end

        function Section:RefreshDividers()
            local LastVisible
            for Index = #Section.Rows, 1, -1 do
                if Section.Rows[Index].Visible ~= false then LastVisible = Index break end
            end
            for Index, Data in Section.Rows do
                if Data.Divider then
                    Data.Divider.Instance.Visible = Data.Visible ~= false and Index ~= LastVisible
                    Section:RefreshDividerGeometry(Data)
                    -- Geometry refreshes must not overwrite an opening/closing fade.
                    Library:StampResting(Data.Divider.Instance, "BackgroundTransparency", 0.55)
                end
            end
        end
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), function()
            Section:RefreshDividers()
            Section:Reflow()
        end)

        function Section:GetContentWidth()
            if Section.GridWidth then return Section.GridWidth end
            if Section.HasDetails or Params.Compact == false then return Section.Width end
            local Width = math.max(160, math.ceil(MeasureText(Section.Name, 14, Section.Width, UiFont).X) + 24)
            for _, Data in Section.Rows do
                if Data.Visible == false then continue end
                -- Sliders and custom rows keep their full control space.
                if not Data.PreferredWidth then return Section.Width end
                Width = math.max(Width, Data.PreferredWidth + (Data.LeadingInset or 0))
            end
            return math.min(Section.Width, Width)
        end
        function Section:Reflow()
            local RenderWidth = Section:GetContentWidth()
            Section.RenderWidth = RenderWidth
            Items.Header.Instance.Size = UDim2.fromOffset(RenderWidth, HeaderHeight)
            local Y = 2
            local Visible = 0

            for _, Data in Section.Rows do
                local Shown = Data.Visible ~= false

                Data.Frame.Instance.Visible = Shown
                Data.Frame.Instance.Size = UDim2.fromOffset(RenderWidth, Data.Height)

                if not Shown then continue end

                Data.Y = Y
                Data.Frame.Instance.Position = UDim2.fromOffset(0, Y)
                Y += Data.Height
                Visible += 1
            end
            Section:RefreshDividers()

            local FrameHeight = Visible > 0 and (Y + 4) or 0

            Items.Frame.Instance.Size = UDim2.fromOffset(RenderWidth, FrameHeight)
            Items.Holder.Instance.Visible = Visible > 0
            Section.Height = Visible > 0 and (HeaderHeight + FrameHeight) or 0
            Items.Holder.Instance.Size = UDim2.fromOffset(RenderWidth, math.max(Section.Height, 1))

            Column:Reflow()
        end

        function Section:AddRow(Height, SearchName)
            local Frame = MakeFrame({
                Parent = Items.Frame.Instance,
                Size = UDim2.fromOffset(Section.Width, Height),
                Z = 4
            })

            local Divider = MakeFrame({
                Parent = Frame.Instance,
                Pos = UDim2.fromOffset(15, Height - 1),
                Size = UDim2.fromOffset(Section.Width - 30, 1),
                Color = "Line", Alpha = 0.55, Z = 5
            })

            local Data = {
                Frame = Frame,
                Divider = Divider,
                Height = Height,
                Y = 0,
                Visible = true,
                Name = SearchName or Section.Name,
                Section = Section,
                Window = SubTab.Window
            }

            table.insert(Section.Rows, Data)
            table.insert(Library.Searchables, Data)
            -- Follow fractional screen positions during window dragging and scrolling.
            Library:Connect(Frame.Instance:GetPropertyChangedSignal("AbsolutePosition"), function()
                Section:RefreshDividerGeometry(Data)
            end)
            Library:Connect(Frame.Instance:GetPropertyChangedSignal("AbsoluteSize"), function()
                Section:RefreshDividerGeometry(Data)
            end)

            Section:Reflow()
            return Frame, Data
        end

        table.insert(SubTab.Sections, Section)
        table.insert(Column.Sections, Section)
        Section:Reflow()

        return setmetatable(Section, Library)
    end

    Library.Toggle = function(Self, Params)
        Params = Params or { }
        if Params.Flag then Library.AutoSaveVisualFlags[Params.Flag] = true end

        local Section = Self

        local Toggle = {
            Name = Params.Name or "Toggle",
            Default = Params.Default or false,
            Flag = Params.Flag,
            Callback = Params.Callback or function() end,
            Value = false,
            Visual = nil,
            Token = 0,
            Items = { }
        }

        local Master = string.lower(Toggle.Name) == "enabled" and rawget(Section, "Rows") ~= nil
        local DefaultIcon = Master and (rawget(Section, "Icon") or "power") or "toggle-left"
        local Row, RowData, Glyph = ControlRow(Section, 32, Toggle.Name, Params, DefaultIcon)
        if Glyph and Params.Tooltip ~= false then
            local Text = HintText(Params.Tooltip) or HintText(Params.Description)
            if Master then
                Text = Text or HintText(Section.Tooltip) or HintText(Section.Description)
            end
            CardHint:Bind(Glyph, Text or ("Enable or disable " .. (Master and Section.Name or Toggle.Name) .. "."))
        end
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Toggle.Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 15, 0.5, 0),
            Size = UDim2.fromOffset(Section.Width - 80, 20),
            Color = "DimText",
            Truncate = true,
            Z = 5
        })

        -- Layout remains in menu units. This zero-size root cancels only the
        -- inherited scale for its children, whose geometry is in screen pixels.
        Items.PixelRoot = MakeFrame({ Parent = Row.Instance, Z = 5 })
        Items.PixelScale = Library:Create("UIScale", { Parent = Items.PixelRoot.Instance, Scale = 1 })
        Items.Box = MakeFrame({
            Parent = Items.PixelRoot.Instance,
            Size = UDim2.fromOffset(34, 20),
            Color = "Element", Round = 10, OutlineFree = true, Z = 5
        })
        Items.Circle = MakeFrame({
            Parent = Items.Box.Instance, Pos = UDim2.fromOffset(2, 2),
            Size = UDim2.fromOffset(16, 16), Color = "DimText", Round = 8, Z = 6
        })

        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Z = 8
        })

        Toggle.Items = Items

        local LeftPos, RightPos, Small
        local function RefreshGeometry()
            local Scale = Library:GetScreenScale()
            local function Even(Value) return math.max(2, math.floor(Value * Scale / 2 + 0.5) * 2) end
            local HeightPixels = Even(18)
            local WidthPixels = HeightPixels + Even(14)
            local KnobSize = HeightPixels
            local Bounds = Row.Instance.AbsoluteSize
            Items.Label.Instance.Size = UDim2.fromOffset(
                math.max(0, Bounds.X / Scale + (Toggle.SlotX or -58) - 15), 20)
            local Origin = Row.Instance.AbsolutePosition
            local Left = math.floor(Origin.X + Bounds.X - 15 * Scale - WidthPixels + 0.5) - Origin.X
            local Top = math.floor(Origin.Y + (Bounds.Y - HeightPixels) / 2 + 0.5) - Origin.Y
            if Glyph then
                local Parent = Glyph.Instance.Parent
                local Size, Start = Parent.AbsoluteSize, Parent.AbsolutePosition
                if Size.X > 0 and Size.Y > 0 then
                    local X = math.round(Start.X + 12 * Scale) - Start.X
                    local Y = Origin.Y + Top - Start.Y
                    Glyph.Instance.Position = UDim2.fromScale(X / Size.X, Y / Size.Y)
                    Glyph.Instance.Size = UDim2.fromScale(HeightPixels / Size.X, HeightPixels / Size.Y)
                end
            end
            if Bounds.X > 0 and Bounds.Y > 0 then
                Items.PixelRoot.Instance.Position = UDim2.fromScale(Left / Bounds.X, Top / Bounds.Y)
            end
            Items.PixelScale.Instance.Scale = 1 / Scale
            Items.Box.Instance.Position = UDim2.fromOffset(0, 0)
            Items.Box.Instance.Size = UDim2.fromOffset(WidthPixels, HeightPixels)
            Items.Box.Instance:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, HeightPixels / 2)
            Items.Circle.Instance.AnchorPoint = Vector2.new(0, 0)
            Items.Circle.Instance:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, KnobSize / 2)
            LeftPos = UDim2.fromOffset(0, 0)
            RightPos = UDim2.fromOffset(WidthPixels - KnobSize, 0)
            Small = UDim2.fromOffset(KnobSize, KnobSize)
            if Toggle.SetVisual then
                Toggle.Visual = nil
                Toggle.SetVisual(Toggle.Value, true)
            end
        end
        RefreshGeometry()
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshGeometry)
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshGeometry)

        function Toggle.SetVisual(State, Instant)
            State = State and true or false
            if Toggle.Visual == State then return end
            Toggle.Visual = State
            Toggle.Token += 1
            local Token = Toggle.Token
            if Toggle.SnapTween then Toggle.SnapTween:Cancel() Toggle.SnapTween = nil end
            local BoxColor = State and "AccentSoft" or "Element"
            local CircleKey = State and "Accent" or "KnobOff"
            local LabelColor = State and "Text" or "DimText"
            local EndPos = State and RightPos or LeftPos
            Items.Box:ChangeItemTheme({ BackgroundColor3 = BoxColor })
            Items.Circle:ChangeItemTheme({ BackgroundColor3 = CircleKey })
            Items.Label:ChangeItemTheme({ TextColor3 = LabelColor })
            Items.Circle.Instance.Size = Small
            Items.Circle.Instance.AnchorPoint = Vector2.new(0, 0)
            if Instant then
                Items.Box.Instance.BackgroundColor3 = Library.Theme[BoxColor]
                Items.Circle.Instance.BackgroundColor3 = Library.Theme[CircleKey]
                Items.Label.Instance.TextColor3 = Library.Theme[LabelColor]
                Items.Circle.Instance.Position = EndPos
                return
            end
            local Info = TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
            Library:Tween({ BackgroundColor3 = Library.Theme[BoxColor] }, Info, Items.Box.Instance)
            Library:Tween({ BackgroundColor3 = Library.Theme[CircleKey] }, Info, Items.Circle.Instance)
            Library:Tween({ TextColor3 = Library.Theme[LabelColor] }, Info, Items.Label.Instance)
            -- Fixed diameter and zero anchor: flush rounded ends,
            -- with a slide only; no stretch, anchor switch or overshoot.
            Toggle.SnapTween = Library:Tween({ Position = EndPos }, Info, Items.Circle.Instance)
            Library:Delay(0.18, function()
                if Library.Unloaded or Toggle.Token ~= Token or not Items.Circle.Instance.Parent then return end
                Items.Circle.Instance.Position = EndPos
                Items.Circle.Instance.Size = Small
            end)
        end
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshGeometry)

        function Toggle:Set(Bool)
            local WasEnabled = Toggle.Value
            Toggle.Value = Bool and true or false
            Toggle.SoundRevision = (Toggle.SoundRevision or 0) + 1
            local SoundRevision = Toggle.SoundRevision
            local Session = Library.BootSession
            local PlayEnable = not WasEnabled and Toggle.Value and not Library.Silent
                and Session and Session.UIBootCompleted
                and not (Library.AutoSave and Library.AutoSave.Restoring)

            if Toggle.Flag then
                Library:SetControlFlag(Toggle.Flag, Toggle.Value)
            end

            Toggle.SetVisual(Toggle.Value, false)
            for _, Badge in ipairs(Toggle.StatusIcons) do Badge:Refresh() end
            Library:RefreshKeybinds()
            local Success, Result = Library:SafeCall(Toggle.Callback, Toggle.Value)
            if PlayEnable and Success and Result ~= false and Toggle.Value
                and Toggle.SoundRevision == SoundRevision then
                Library:PlayUISound("Toggle")
            end
        end

        function Toggle:Get()
            return Toggle.Value
        end

        Items.Hit:Connect("MouseButton1Down", function()
            Toggle:Set(not Toggle.Value)
        end)

        Toggle.StatusIcons = { }
        Toggle.SlotX = -58
        local function UpdateCompactWidth()
            local ToggleTextWidth = math.ceil(MeasureText(Toggle.Name, Items.Label.Instance.TextSize, 2000, UiFont).X)
            if RowData and rawget(Section, "Reflow") then
                -- Include the switch, every reserved attachment slot and a small text gap.
                RowData.PreferredWidth = 15 + ToggleTextWidth + 8 - Toggle.SlotX
                Section:Reflow()
            end
            Items.Label.Instance.Size = UDim2.fromOffset(math.max(0,
                Row.Instance.AbsoluteSize.X / Library:GetScreenScale() + Toggle.SlotX - 15), 20)
        end

        local function TakeSlot(Width)
            local X = Toggle.SlotX
            Toggle.SlotX -= Width + 8
            UpdateCompactWidth()
            return X
        end

        function Toggle:StatusIcon(Config)
            -- Validate before reserving space so bad input leaves the layout intact.
            Config = NormalizeStatus(Config, true)
            local Badge = BuildStatusIcon(Row.Instance, TakeSlot(16), Config, self, true)
            table.insert(self.StatusIcons, Badge)
            return Badge
        end

        local function SlotIcon(X, Icon)
            local Glyph = MakeImage({
                Parent = Row.Instance,
                Icon = Icon,
                Anchor = Vector2.new(1, 0.5),
                Pos = UDim2.new(1, X, 0.5, 0),
                Size = UDim2.fromOffset(16, 16),
                Color = "DimText",
                Z = 6
            })

            FitControlIcon(Glyph, Row.Instance, X, 14, false, Items.Box.Instance)
            local Hit = MakeButton({
                Parent = Row.Instance,
                Anchor = Vector2.new(1, 0.5),
                Pos = UDim2.new(1, X + 2, 0.5, 0),
                Size = UDim2.fromOffset(24, 28),
                Z = 9
            })

            Hit:OnHover(function()
                Glyph:Tween({ ImageColor3 = Library.Theme.Text })
            end, function()
                Glyph:Tween({ ImageColor3 = Library.Theme.DimText })
            end)

            return Glyph, Hit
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

                Library:SafeCall(CParams.Callback, Color, Alpha)
            end)

            Swatch.Hit:Connect("MouseButton1Down", function()
                Inner:SetOpen(not Inner.IsOpen)
            end)

            if CParams.Flag then
                Library.SetFlags[CParams.Flag] = function(Color, Alpha)
                    Inner:Set(Color, Alpha)
                end
            end

            function Picker:Set(Color, Alpha)
                Inner:Set(Color, Alpha)
            end

            Picker.Picker = Inner
            return Picker
        end

        function Toggle:Keybind(KParams)
            KParams = KParams or { }

            local Keybind = {
                Name = KParams.Name or (Toggle.Name == "Enabled" and Section.SubTab.Name or Toggle.Name),
                LinkedToggle = Toggle,
                SourceInstance = Row.Instance,
                ShowInList = KParams.ShowInList ~= false,
                Key = KParams.Default,
                RespectProcessed = KParams.RespectProcessed == true,
                Mode = KParams.Mode or "Toggle",
                Flag = KParams.Flag,
                Picking = false,
                IsOpen = false,
                Debounce = false
            }

            local X = TakeSlot(KParams.Compact and 40 or 20)
            local BindIcon, BindHit = SlotIcon(X, "settings")
            local CompactKey, CompactHit
            if KParams.Compact then
                BindIcon.Instance.Visible = false
                BindHit.Instance.Visible = false
                local Box
                Box, CompactKey, CompactHit = MakeKeyButton({
                    Parent = Row.Instance, Anchor = Vector2.new(1, 0.5),
                    Pos = UDim2.new(1, X, 0.5, 0), Key = Keybind.Key, Z = 9
                })
            end

            local PanelW = 160

            local Panel = MakeFrame({
                Parent = Library.UnusedHolder.Instance,
                Size = UDim2.fromOffset(PanelW, 128),
                Color = "Section",
                Round = 8,
                Z = 40
            })

            Panel.Instance.Visible = false

            MakeText({
                Parent = Panel.Instance,
                Text = "Keybind",
                TextSize = 12,
                Pos = UDim2.fromOffset(11, 7),
                Size = UDim2.fromOffset(PanelW - 22, 14),
                Color = "DimText",
                Z = 41
            })

            local KeyBox, PanelKey, KeyHit = MakeKeyButton({
                Parent = Panel.Instance,
                Pos = UDim2.fromOffset(PanelW - 48, 29),
                Key = Keybind.Key, Z = 41
            })

            local ModeRows = { }

            local function ModeRow(Y, ModeName)
                local Built = MakeAccentRow({
                    Parent = Panel.Instance,
                    Pos = UDim2.fromOffset(8, Y),
                    Size = UDim2.fromOffset(PanelW - 16, 28),
                    Color = "Element",
                    Text = ModeName,
                    TextSize = 13,
                    LabelSize = UDim2.new(1, -18, 1, 0),
                    LineX = 6,
                    LineH = 14,
                    TextX = 10,
                    TextActiveX = 17,
                    SnapShadow = true,
                    Z = 41
                })

                Built.Hit:Connect("MouseButton1Down", function()
                    Keybind:SetMode(ModeName)
                end)

                table.insert(ModeRows, {
                    Name = ModeName,
                    SetActive = Built.SetActive
                })
            end

            ModeRow(60, "Toggle")
            ModeRow(92, "Hold")

            local function SaveFlag()
                if not Keybind.Flag then return end

                Library.Flags[Keybind.Flag] = {
                    Key = Keybind.Key and tostring(Keybind.Key) or "None",
                    Mode = Keybind.Mode
                }
            end

            function Keybind:SetMode(Mode, Instant)
                Keybind.Mode = Mode

                for _, Data in ModeRows do
                    Data.SetActive(Data.Name == Mode, Instant)
                end

                SaveFlag()
                Library:RefreshKeybinds()
            end

            function Keybind:Set(Key)
                Keybind.Key = Key
                PanelKey.Instance.Text = KeyName(Key)
                if CompactKey then CompactKey.Instance.Text = KeyName(Key) end
                Keybind.Picking = false

                SaveFlag()
                Library:RefreshKeybinds()
            end

            AttachPopup({
                Popup = Keybind,
                Frame = Panel,
                Level = 40,
                GetAnchor = function()
                    return BindHit.Instance
                end,
                Place = SidePlace(BindIcon.Instance),
                From = -6,
                To = 2,
                Retreat = RetreatLeft
            })

            if CompactHit then
                local CaptureState = { }
                CompactHit:Connect("MouseButton1Click", function()
                    CaptureKey(CaptureState, CompactKey.Instance, function(Key)
                        Keybind:Set(Key)
                    end)
                end)
            else
                BindHit:Connect("MouseButton1Down", function()
                    Keybind:SetOpen(not Keybind.IsOpen)
                end)
            end

            KeyHit:Connect("MouseButton1Click", function()
                CaptureKey(Keybind, PanelKey.Instance, function(Key)
                    Keybind:Set(Key)
                end)
            end)

            Library:Connect(UserInputService.InputBegan, function(Input, Processed)
                if Library.InputGuard.Active or Library.Binding or Library.BlockedInput == Input or Keybind.Picking or not Keybind.Key then return end
                if Processed and (Keybind.RespectProcessed or Input.UserInputType ~= Enum.UserInputType.Keyboard) then return end
                if UserInputService:GetFocusedTextBox() then return end
                if not KeyMatches(Input, Keybind.Key) then return end

                if Keybind.Mode == "Hold" then
                    Toggle:Set(true)
                else
                    Toggle:Set(not Toggle.Value)
                end
            end)

            Library:Connect(UserInputService.InputEnded, function(Input)
                if Keybind.Mode ~= "Hold" or not Keybind.Key then return end
                if not KeyMatches(Input, Keybind.Key) then return end

                Toggle:Set(false)
            end)

            if Keybind.Flag then
                Library.SetFlags[Keybind.Flag] = function(Value)
                    if type(Value) == "table" then
                        if Value.Mode then Keybind:SetMode(Value.Mode, true) end
                        Value = Value.Key
                    end

                    Keybind:Set(ParseKey(Value))
                end
            end

            table.insert(Library.KeybindSources, Keybind)
            Keybind:SetMode(Keybind.Mode, true)
            Keybind:Set(Keybind.Key)

            return Keybind
        end

        function Toggle:Extra(EParams)
            EParams = EParams or { }

            if Toggle.ExtraPanel then
                return Toggle.ExtraPanel
            end

            local Extra = {
                IsOpen = false,
                Debounce = false,
                NextY = 30,
                Width = EParams.Width or 240
            }

            local X = TakeSlot(20)
            local ExtraIcon, ExtraHit = SlotIcon(X, "settings")

            local Frame = MakeFrame({
                Parent = Library.UnusedHolder.Instance,
                Size = UDim2.fromOffset(Extra.Width, 38),
                Color = "Light",
                Round = 6,
                Z = 2
            })

            local Caption = DescriptionHeight(EParams.Description, Extra.Width - 24)
            DescriptionLabel(Frame.Instance, EParams.Description, 12, 28, Caption, 3)
            Extra.NextY += Caption
            Frame.Instance.Size = UDim2.fromOffset(Extra.Width, Extra.NextY + 8)
            Frame.Instance.Visible = false

            MakeText({
                Parent = Frame.Instance,
                Text = Toggle.Name,
                TextSize = 13,
                Pos = UDim2.fromOffset(12, 8),
                Size = UDim2.fromOffset(Extra.Width - 24, 14),
                Color = "DimText",
                Truncate = true,
                Z = 3
            })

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
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), UpdateCompactWidth)
        Toggle.SetVisual(Toggle.Value, true)
        Library:SafeCall(Toggle.Callback, Toggle.Value)

        return setmetatable(Toggle, Library)
    end

    local SlideInfo = TweenInfo.new(0.10, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

    local function MakeKnob(Parent)
        local Knob = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Color = "Text",
            Round = 20,
            Z = 7
        })

        return Knob
    end

    local function BuildSliderRow(Section, Name, Params)
        local Row, RowData = ControlRow(Section, 44, Name, Params, "sliders-horizontal")
        local Width = Section.Width
        local TrackW = Width - 30
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = 14,
            Pos = UDim2.fromOffset(15, 3),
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
            Pos = UDim2.new(0, 15, 0, 30),
            Size = UDim2.new(1, -30, 0, 4),
            Color = "Element",
            Round = 20,
            Z = 5
        })

        Items.Fill = MakeFrame({
            Parent = Items.Track.Instance,
            Size = UDim2.fromOffset(0, 4),
            Color = "Accent",
            Round = 20,
            Z = 6
        })



        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Pos = UDim2.fromOffset(9, 22),
            Size = UDim2.new(1, -18, 0, 22),
            Z = 8
        })

        if RowData and rawget(Section, "Reflow") then
            RowData.PreferredWidth = math.min(Section.Width,
                math.max(220, math.ceil(MeasureText(Name, 14, 2000, UiFont).X) + 120))
            Section:Reflow()
        end
        Items.Value.Instance.Position = UDim2.new(1, -41, 0, 3)
        Items.Value.Instance.Size = UDim2.fromOffset(78, 20)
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
            Callback = Params.Callback or function() end,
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
            Library:SafeCall(Slider.Callback, Slider.Value)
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
                Apply(Input)
            end,
            OnMove = Apply,
            OnRelease = function()
                Slider.Sliding = false
            end
        })

        function Slider:Reset()
            self:Set(self.Default)
        end
        Items.Reset = function() Slider:Reset() end
        Slider:Set(Slider.Default, true)

        if Slider.Flag then
            Library.SetFlags[Slider.Flag] = function(Value)
                Slider:Set(Value)
            end
        end

        return setmetatable(Slider, Library)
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
            Callback = Params.Callback or function() end,
            Value = { 0, 0 },
            Grabbing = nil
        }

        Slider.MinGap = Params.MinGap or Slider.Decimals
        Slider.Default = Slider.Default or { Slider.Min, Slider.Max }

        local Items = BuildSliderRow(Section, Slider.Name, Params)
        local TrackW = Items.TrackWidth

        Slider.Items = Items
        Items.MinKnob = MakeKnob(Items.Track.Instance)
        Items.MaxKnob = MakeKnob(Items.Track.Instance)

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

            Library:Tween({ Position = UDim2.new(MinF, 0, 0.5, 0) }, Info, Items.MinKnob.Instance)
            Library:Tween({ Position = UDim2.new(MaxF, 0, 0.5, 0) }, Info, Items.MaxKnob.Instance)

            local Text = FormatSliderNumber(MinValue) .. Slider.Suffix
            Text = Text .. " - " .. FormatSliderNumber(MaxValue) .. Slider.Suffix

            if Items.SetValueText then Items.SetValueText(Text) else Items.Value.Instance.Text = Text end
            Library:SafeCall(Slider.Callback, Slider.Value)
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
            function()
                return FormatSliderNumber(Slider.Value[1]) .. Slider.Suffix .. " - " .. FormatSliderNumber(Slider.Value[2]) .. Slider.Suffix
            end)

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

                Slider.Grabbing = math.abs(Point - MinF) <= math.abs(Point - MaxF) and "Min" or "Max"
                Apply(Input)
            end,
            OnMove = Apply,
            OnRelease = function()
                Slider.Grabbing = nil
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

        return setmetatable(Slider, Library)
    end

    local function MakeFieldRow(Section, Name, Params, Flat)
        local RowHeight = 32
        -- Center between both dividers; reserve equal space above and below.
        local CenterY = RowHeight / 2
        local Row, RowData = ControlRow(Section, RowHeight, Name, Params, Flat and "list" or "pencil")
        local Items = { Row = Row }
        -- Reserve only the label's measured width plus a small gap, instead of
        -- pushing every field halfway across the card (even for short names).
        local ContentWidth = Section.Width - (RowData and RowData.LeadingInset or 0)
        local LabelGap = 12
        local MinField = math.min(120, math.floor((ContentWidth - 30) / 2))
        local LabelWidth = math.min(math.ceil(MeasureText(Name, 14, Section.Width, UiFont).X),
            math.max(0, ContentWidth - 30 - LabelGap - MinField))
        local FieldLeft = 15 + LabelWidth + LabelGap

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(15, CenterY),
            Size = UDim2.fromOffset(LabelWidth, 20),
            Color = "DimText",
            Truncate = true,
            Z = 5
        })

        Items.Box = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(FieldLeft, CenterY),
            Size = UDim2.fromOffset(Section.Width - FieldLeft - 15, 24),
            Color = "Element", Alpha = Flat and 0.3 or 0,
            Round = 4,
            Stroke = "Border", StrokeTransparency = Flat and 0.94 or 0.55,
            Clip = true,
            Z = 5
        })

        local function RefreshFieldGeometry()
            local Scale = Library:GetScreenScale()
            local Bounds, Origin = Row.Instance.AbsoluteSize, Row.Instance.AbsolutePosition
            local Gap = math.max(4, math.ceil(5 * Scale))
            local Height = math.max(2, math.min(math.floor((Flat and 22 or 24) * Scale + 0.5), math.floor(Bounds.Y) - Gap * 2))
            local Left = math.floor(Origin.X + FieldLeft * Scale + 0.5)
            local Right = math.floor(Origin.X + Bounds.X - 15 * Scale + 0.5)
            if Items.FieldWidth then Left = math.max(Left, Right - math.floor(Items.FieldWidth * Scale + 0.5)) end
            local Top = math.floor(Origin.Y + (Bounds.Y - Height) / 2 + 0.5)
            Items.Box.Instance.AnchorPoint = Vector2.new(0, 0)
            Items.Box.Instance.Position = UDim2.fromOffset((Left - Origin.X) / Scale, (Top - Origin.Y) / Scale)
            Items.Box.Instance.Size = UDim2.fromOffset(math.max(2, Right - Left) / Scale, Height / Scale)
            Items.Label.Instance.Position = UDim2.fromOffset(15, (Top + Height / 2 - Origin.Y) / Scale)
        end
        function Items:SetFieldWidth(Width)
            self.FieldWidth = Width
            if RowData and Flat then
                RowData.PreferredWidth = FieldLeft + Width + 15
                if rawget(Section, "Reflow") then Section:Reflow() end
            end
            RefreshFieldGeometry()
        end
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshFieldGeometry)
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshFieldGeometry)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshFieldGeometry)
        RefreshFieldGeometry()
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
            Callback = Params.Callback or function() end,
            Value = nil,
            Items = { }
        }

        if Dropdown.Multi then
            Dropdown.Value = { }
        end

        local Items = MakeFieldRow(Section, Dropdown.Name, Params, true)
        local function RefreshWidth()
            local Widest = MeasureText("None", 13, 2000, UiFont).X
            for _, Option in Dropdown.Options do
                Widest = math.max(Widest, MeasureText(tostring(Option), 13, 2000, UiFont).X)
            end
            if Items.Selected then
                Widest = math.max(Widest, MeasureText(Items.Selected.Instance.Text, 13, 2000, UiFont).X)
            end
            Items:SetFieldWidth(tonumber(Params.Width) or math.clamp(math.ceil(Widest) + 30, 64, 132))
        end
        RefreshWidth()

        Items.Selected = MakeText({
            Parent = Items.Box.Instance,
            Text = "None",
            TextSize = 13,
            Pos = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -26, 1, 0),
            Color = "Text",
            Truncate = true,
            Z = 6
        })

        Items.Arrow = MakeImage({
            Parent = Items.Box.Instance,
            Icon = "chevron-down",
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(1, -11, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Color = "DimIcon",
            Z = 6
        })

        local function RefreshArrowGeometry()
            local Scale = Library:GetScreenScale()
            local Box = Items.Box.Instance
            local Size = Box.AbsoluteSize
            -- An even physical size and integer center keep the icon's edges on pixels.
            local Pixels = math.max(2, math.floor(12 * Scale / 2 + 0.5) * 2)
            local CenterX = math.floor(Size.X - 11 * Scale + 0.5)
            local CenterY = math.floor(Size.Y / 2 + 0.5)
            Items.Arrow.Instance.Size = UDim2.fromOffset(Pixels / Scale, Pixels / Scale)
            Items.Arrow.Instance.Position = UDim2.fromOffset(
                CenterX / Scale,
                CenterY / Scale
            )
        end

        Library:Connect(Items.Box.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshArrowGeometry)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshArrowGeometry)
        RefreshArrowGeometry()

        Items.Hit = MakeButton({
            Parent = Items.Box.Instance,
            Z = 7
        })

        Dropdown.Items = Items

        local Popup = MakeOptionPopup(function()
            return Items.Box.Instance
        end)

        Popup.OnState = function(Open)
            Items.Arrow:Tween({ Rotation = Open and 180 or 0 })
        end

        Dropdown.Popup = Popup

        local function Report()
            if Dropdown.Flag then
                Library:SetControlFlag(Dropdown.Flag, Dropdown.Value)
            end

            if Dropdown.Multi then
                Items.Selected.Instance.Text = #Dropdown.Value > 0
                and table.concat(Dropdown.Value, ", ")
                or "None"
            else
                Items.Selected.Instance.Text = Dropdown.Value ~= nil
                and tostring(Dropdown.Value)
                or "None"
            end

            RefreshWidth()
            Library:SafeCall(Dropdown.Callback, Dropdown.Value)
        end

        Popup.OnPick = function(Data)
            if Dropdown.Multi then
                local Index = table.find(Dropdown.Value, Data.Name)

                if Index then
                    table.remove(Dropdown.Value, Index)
                    Data:Set(false)
                else
                    table.insert(Dropdown.Value, Data.Name)
                    Data:Set(true)
                end
            else
                Dropdown.Value = Data.Name

                for _, Other in Popup.Order do
                    Other:Set(Other == Data)
                end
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
            if Dropdown.Multi then
                if type(Value) ~= "table" then return end

                Dropdown.Value = Value

                for _, Data in Popup.Order do
                    Data:Set(table.find(Value, Data.Name) ~= nil, true)
                end
            else
                local Found = false

                for _, Data in Popup.Order do
                    if Data.Name == Value then Found = true end
                end

                if not Found then return end

                Dropdown.Value = Value

                for _, Data in Popup.Order do
                    Data:Set(Data.Name == Value, true)
                end
            end

            Report()
        end

        function Dropdown:Get()
            return Dropdown.Value
        end

        Items.Hit:Connect("MouseButton1Down", function()
            Popup:SetOpen(not Popup.IsOpen)
        end)

        HoverSwap(Items.Box)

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

        return setmetatable(Dropdown, Library)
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
            for _, Button in self.Buttons do
                local TextW = math.ceil(MeasureText(Button.Name, 13, 2000, UiFont).X)
                local Width = math.clamp(Button.RequestedWidth or (TextW + 36 + Button.StatusWidth), math.min(54, Available), Available)
                if Button.CaptionHeight > 0 then Width = Available end
                if X > 0 and X + Width > Available then
                    Y += LineHeight + self.Gap
                    X, LineHeight = 0, 22
                end
                LineHeight = math.max(LineHeight, 22 + Button.CaptionHeight)
                Button.Items.Frame.Instance.Position = UDim2.fromOffset(15 + X, Y)
                Button.Items.Frame.Instance.Size = UDim2.fromOffset(Width, 22)
                UsedWidth = math.max(UsedWidth, X + Width)
                X += Width + self.Gap
                table.insert(Names, Button.Name)
            end
            local Height = Y + LineHeight + 5 + self.CaptionHeight
            if self.Caption then self.Caption.Instance.Position = UDim2.fromOffset(12, Height - self.CaptionHeight) end
            self.Row.Instance.Size = UDim2.fromOffset(self.Width, Height)
            if self.Data then
                local Delta = Height - self.Data.Height
                self.Data.Height = Height
                self.Data.PreferredWidth = UsedWidth + 30
                self.Data.Name = table.concat(Names, " ")
                if rawget(self.Section, "Reflow") then
                    self.Section:Reflow()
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
        Button.CaptionHeight = DescriptionHeight(Params.Description, Group.Width - 42)
        if Button.CaptionHeight > 0 and rawget(Group.Section, "Rows") then Group.Section.HasDetails = true end
        local Items = { Row = Group.Row }
        Items.Frame = MakeFrame({
            Parent = Group.Row.Instance, Size = UDim2.fromOffset(64, 22), Z = 5
        })
        Items.Box = MakeFrame({
            Parent = Items.Frame.Instance,
            Anchor = Vector2.new(0, 0.5), Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(18, 18), Color = "Element", Round = 3,
            Stroke = "Border", StrokeTransparency = 0.5, Z = 6
        })
        Items.Description = DescriptionLabel(Items.Frame.Instance, Params.Description, 0, 24, Button.CaptionHeight, 6)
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
        Items.Hit = MakeButton({
            Parent = Items.Box.Instance, Size = UDim2.fromScale(1, 1), Z = 8
        })
        Items.Label.Instance.Active = false
        Button.Items = Items
        function Button:StatusIcon(Config)
            Config = NormalizeStatus(Config, false)
            local Badge = BuildStatusIcon(Items.Frame.Instance, -10 - self.StatusWidth, Config, self, false)
            self.StatusWidth += 28
            Items.Label.Instance.Size = UDim2.new(1, -28 - self.StatusWidth, 1, 0)
            table.insert(self.StatusIcons, Badge)
            Group:Reflow()
            return Badge
        end
        -- Only the square accepts activation; its fill is momentary feedback.
        Items.Hit:OnHover(function()
            Items.Box.Stroke:Tween({ Color = Library.Theme.Accent })
        end, function()
            Items.Box.Stroke:Tween({ Color = Library.Theme.Border })
        end)
        function Button:Press()
            self.PulseToken = (self.PulseToken or 0) + 1
            local Token = self.PulseToken
            if self.PulseTween then self.PulseTween:Cancel() end
            self.PulseTween = Library:Tween({ BackgroundTransparency = 0 },
                TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), Items.Pulse.Instance)
            Library:Delay(0.1, function()
                if self.PulseToken ~= Token or not Items.Pulse.Instance.Parent then return end
                self.PulseTween = Library:Tween({ BackgroundTransparency = 1 },
                    TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), Items.Pulse.Instance)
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
            Callback = Params.Callback or function() end,
            Value = "",
            Items = { }
        }

        local Items = MakeFieldRow(Section, Textbox.Name, Params)

        Items.Input = MakeInput({
            Parent = Items.Box.Instance,
            Placeholder = Textbox.Placeholder,
            Pos = UDim2.fromOffset(11, 0),
            Size = UDim2.new(1, -22, 1, 0),
            TextSize = 15,
            Z = 6
        })

        Textbox.Items = Items

        function Textbox:Set(Value)
            Textbox.Value = tostring(Value)
            Items.Input.Instance.Text = Textbox.Value

            if Textbox.Flag then
                Library.Flags[Textbox.Flag] = Textbox.Value
            end

            Library:SafeCall(Textbox.Callback, Textbox.Value)
        end

        function Textbox:Get()
            return Textbox.Value
        end

        if Textbox.Finished then
            Items.Input:Connect("FocusLost", function(Enter)
                if Enter then
                    Textbox:Set(Items.Input.Instance.Text)
                end
            end)
        else
            Library:Connect(Items.Input.Instance:GetPropertyChangedSignal("Text"), function()
                Textbox:Set(Items.Input.Instance.Text)
            end)
        end

        if Textbox.Default ~= "" then
            Textbox:Set(Textbox.Default)
        end

        if Textbox.Flag then
            Library.SetFlags[Textbox.Flag] = function(Value)
                Textbox:Set(Value)
            end
        end

        return setmetatable(Textbox, Library)
    end

    Library.Keybind = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Keybind = {
            Name = Params.Name or "Keybind",
            LinkedToggle = Params.Toggle,
            Active = Params.Active == true,
            ShowInList = Params.ShowInList ~= false,
            Key = Params.Default,
            RespectProcessed = Params.RespectProcessed == true,
            Flag = Params.Flag,
            Callback = Params.Callback or function() end,
            Picking = false,
            IsOpen = false,
            Debounce = false,
            Items = { }
        }

        local Row = ControlRow(Section, 32, Keybind.Name, Params, "keyboard")
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Keybind.Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.new(1, -116, 0, 20),
            Color = "Text",
            Truncate = true,
            Z = 5
        })

        Items.Icon = MakeImage({
            Parent = Row.Instance,
            Icon = "command",
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -16, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimText",
            Z = 6
        })

        Items.Keycap = MakeFrame({
            Parent = Row.Instance, Anchor = Vector2.new(1, 0.5), Pos = UDim2.new(1, -38, 0.5, 0),
            Size = UDim2.fromOffset(66, 20), Color = "Element", Round = 4, Z = 5
        })
        Items.KeyName = MakeText({
            Parent = Items.Keycap.Instance, Text = KeyName(Keybind.Key), TextSize = 12,
            Size = UDim2.fromScale(1, 1), Align = Enum.TextXAlignment.Center, Truncate = true, Z = 6
        })
        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(100, 28),
            Z = 8
        })

        Items.Hit:OnHover(function()
            Items.Icon:Tween({ ImageColor3 = Library.Theme.Text })
        end, function()
            Items.Icon:Tween({ ImageColor3 = Library.Theme.DimText })
        end)

        Keybind.Items = Items
        Keybind.SourceInstance = Row.Instance

        local PanelW = 170

        local Panel = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(PanelW, 72),
            Color = "Light",
            Round = 6,
            Z = 40
        })

        Panel.Instance.Visible = false

        MakeText({
            Parent = Panel.Instance,
            Text = Keybind.Name,
            TextSize = 12,
            Pos = UDim2.fromOffset(11, 8),
            Size = UDim2.fromOffset(PanelW - 22, 14),
            Color = "DimText",
            Truncate = true,
            Z = 41
        })

        local KeyBox = MakeFrame({
            Parent = Panel.Instance,
            Pos = UDim2.fromOffset(9, 32),
            Size = UDim2.fromOffset(PanelW - 18, 30),
            Color = "Light",
            Round = 5,
            Clip = true,
            Z = 41
        })

        local PanelKey = MakeText({
            Parent = KeyBox.Instance,
            Text = "None",
            TextSize = 13,
            Size = UDim2.new(1, 0, 1, 0),
            Color = "Text",
            Align = Enum.TextXAlignment.Center,
            Truncate = true,
            Z = 42
        })

        local KeyHit = MakeButton({
            Parent = KeyBox.Instance,
            Z = 43
        })

        function Keybind:Set(Key)
            Keybind.Key = Key
            PanelKey.Instance.Text = KeyName(Key)
            Items.KeyName.Instance.Text = PanelKey.Instance.Text
            Keybind.Picking = false

            if Keybind.Flag then
                Library.Flags[Keybind.Flag] = Key and tostring(Key) or "None"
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
                return Items.Hit.Instance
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
            Retreat = RetreatLeft
        })

        Items.Hit:Connect("MouseButton1Down", function()
            Keybind:SetOpen(not Keybind.IsOpen)
        end)

        KeyHit:Connect("MouseButton1Click", function()
            CaptureKey(Keybind, PanelKey.Instance, function(Key)
                Keybind:Set(Key)
            end)
        end)

        Library:Connect(UserInputService.InputBegan, function(Input, Processed)
            if Library.InputGuard.Active or Library.Binding or Library.BlockedInput == Input or Keybind.Picking or not Keybind.Key then return end
                if Processed and (Keybind.RespectProcessed or Input.UserInputType ~= Enum.UserInputType.Keyboard) then return end
                if UserInputService:GetFocusedTextBox() then return end
            if not KeyMatches(Input, Keybind.Key) then return end

            Library:SafeCall(Keybind.Callback, Keybind.Key)
        end)

        table.insert(Library.KeybindSources, Keybind)
        Keybind:Set(Keybind.Key)

        if Keybind.Flag then
            Library.SetFlags[Keybind.Flag] = function(Value)
                Keybind:Set(ParseKey(Value))
            end
        end

        return setmetatable(Keybind, Library)
    end

    Library.Colorpicker = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Colorpicker = {
            Name = Params.Name or "Color",
            Default = Params.Default or Library.Theme.Accent,
            Transparency = Params.Transparency or 0,
            Flag = Params.Flag,
            Callback = Params.Callback or function() end,
            Color = Params.Default or Library.Theme.Accent,
            Items = { }
        }

        local Row = ControlRow(Section, 32, Colorpicker.Name, Params, "palette")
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

        Items.Swatch = MakeSwatch(Row.Instance, -13, Colorpicker.Default, 5)
        Items.Hex = MakeText({
            Parent = Row.Instance, Anchor = Vector2.new(1, 0.5), Pos = UDim2.new(1, -42, 0.5, 0),
            Size = UDim2.fromOffset(66, 20), Align = Enum.TextXAlignment.Right, Color = "DimText",
            Text = "", TextSize = 12, Z = 5
        })
        Colorpicker.Items = Items

        local Picker = MakeColorPopup(function()
            return Items.Swatch.Halo.Instance
        end, Colorpicker.Name, Colorpicker.Default, Colorpicker.Transparency, function(Color, Alpha)
            Colorpicker.Color = Color
            Colorpicker.Transparency = Alpha
            Items.Hex.Instance.Text = "#" .. string.upper(Color:ToHex())
            Items.Swatch:SetColor(Color, Alpha)

            if Colorpicker.Flag then
                Library.Flags[Colorpicker.Flag] = {
                    __color = Color:ToHex(),
                    __alpha = Alpha
                }
            end

            Library:SafeCall(Colorpicker.Callback, Color, Alpha)
        end)

        Colorpicker.Picker = Picker

        function Colorpicker:Set(Color, Alpha)
            Picker:Set(Color, Alpha)
        end

        function Colorpicker:Get()
            return Colorpicker.Color, Colorpicker.Transparency
        end

        Items.Swatch.Hit:Connect("MouseButton1Down", function()
            Picker:SetOpen(not Picker.IsOpen)
        end)

        if Colorpicker.Flag then
            Library.SetFlags[Colorpicker.Flag] = function(Color, Alpha)
                Picker:Set(Color, Alpha)
            end
        end

        return setmetatable(Colorpicker, Library)
    end

    Library.Label = function(Self, Params)
        Params = Params or { }

        local Section = Self

        local Label = {
            Name = Params.Name or "Label",
            Items = { }
        }

        local Row = ControlRow(Section, 24, Label.Name, Params)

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

        function Label:Set(Text)
            Label.Items.Text.Instance.Text = tostring(Text)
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

        local Row = ControlRow(Section, Total, Paragraph.Title .. " " .. Paragraph.Content, Params)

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
        local ColW = Window.ColW
        local Col2X = Window.Col2X

        SubTab.CustomHeight = math.max(ContentH, 410)
        SubTab.Tab:ReflowContent()
        SubTab.Columns[1].Scroll.Instance.Visible = false
        SubTab.Columns[2].Scroll.Instance.Visible = false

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

            Swatch.Hit:Connect("MouseButton1Down", function()
                CellPicker:SetOpen(not CellPicker.IsOpen)
            end)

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

        Items.Swatch.Hit:Connect("MouseButton1Down", function()
            Picker:SetOpen(not Picker.IsOpen)
        end)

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

    local function HudHeaderColor()
        return Library.Theme.Background:Lerp(Color3.new(0, 0, 0), 0.22)
    end
    local function CenterHudTitle(Title, Header)
        Title.Instance.TextXAlignment = Enum.TextXAlignment.Center
        Title.Instance.TextYAlignment = Enum.TextYAlignment.Center
        Title.Instance.AnchorPoint = Vector2.new(0.5, 0.5)
        local function Refresh()
            local Scale = Library:GetScreenScale()
            local Origin, Bounds = Header.Instance.AbsolutePosition, Header.Instance.AbsoluteSize
            local X = math.floor(Origin.X + Bounds.X / 2 + 0.5) - Origin.X
            local Y = math.floor(Origin.Y + Bounds.Y / 2 + 0.5) - Origin.Y
            Title.Instance.Position = UDim2.fromOffset(X / Scale, Y / Scale)
            Title.Instance.Size = UDim2.fromOffset(math.max(1, Bounds.X / Scale - 20), 20)
        end
        Library:Connect(Header.Instance:GetPropertyChangedSignal("AbsolutePosition"), Refresh)
        Library:Connect(Header.Instance:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Refresh)
        Refresh()
    end

    -- Assigned bindings remain visible; enabled functions receive an accent highlight.
    Library.Keybinds = function(Self, Params)
        Params = Params or { }
        local Width = math.max(180, tonumber(Params.Width) or 250)
        local HeaderHeight = 28
        local RowHeight = 28
        local EnterInfo = TweenInfo.new(0.12, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        local Rows = { }
        local RequestedVisible = Params.Visible ~= false
        local Shown = false
        local Panel = { OwnerWindow = Self }

        local Root = MakeFrame({
            Parent = Library.Holder.Instance,
            Pos = Params.Position or UDim2.fromOffset(20, 480),
            Size = UDim2.fromOffset(Width, HeaderHeight + 38),
            Color = "Background", Round = 6, Clip = true, Z = 65, PreservePalette = false
        })
        Root.Instance.Active = false
        Root.Instance.Visible = false
        SetRest(Root.Instance, "BackgroundTransparency", 0.10)
        local Header = MakeFrame({
            Parent = Root.Instance, Size = UDim2.new(1, 0, 0, HeaderHeight),
            Raw = HudHeaderColor(), Z = 66
        }):AddToTheme({ BackgroundColor3 = HudHeaderColor })
        local Title = MakeText({
            Parent = Header.Instance, Text = tostring(Params.Name or Params.Title or "Keybinds"),
            Pos = UDim2.fromOffset(11, 0), Size = UDim2.new(1, -22, 1, 0),
            TextSize = 13, Truncate = true, Z = 67
        })
        local Body = MakeFrame({
            Parent = Root.Instance, Pos = UDim2.fromOffset(8, HeaderHeight + 4),
            Size = UDim2.new(1, -16, 1, -HeaderHeight - 8), Z = 66
        })
        Body.Instance.Active = false
        local Empty = MakeText({
            Parent = Root.Instance, Text = "No active binds", Color = "DimText",
            Pos = UDim2.fromOffset(10, HeaderHeight + 4),
            Size = UDim2.new(1, -20, 0, 30), TextSize = 12,
            Align = Enum.TextXAlignment.Center, Z = 67
        })
        CenterHudTitle(Title, Header)
        for _, Text in { Title, Empty } do Text.Instance.Active = false end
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
            local Height = math.max(30, Layout.Instance.AbsoluteContentSize.Y / Library:GetScreenScale())
            Root.Instance.Size = UDim2.fromOffset(Width, HeaderHeight + 8 + Height)
        end

        local function Visibility(Count)
            local Want = RequestedVisible and Panel.OwnerWindow.ShowKeybinds ~= false and (not Params.HideWhenEmpty or Count > 0)
            if Want == Shown then return end
            Shown = Want
            for _, Row in Rows do Row.Slot:CancelFade() end
            Root:FadeDescendants(Want, nil, EnterInfo)
        end

        local function Rest(Row, Transparency)
            for _, Text in { Row.Name, Row.Key } do
                Library:StampResting(Text.Instance, "TextTransparency", Transparency)
            end
            Library:StampResting(Row.Badge.Instance, "BackgroundTransparency", Transparency)
            local Visible = Transparency == 0
            Library:StampResting(Row.Slot.Instance, "BackgroundTransparency", 1)
        end

        local function NewRow(Source, Order)
            local Slot = MakeFrame({ Parent = Body.Instance, Size = UDim2.new(1, 0, 0, 0), Clip = true, Color = "Light", Z = 67 })
            Slot.Instance.Active = false
            Slot.Instance.LayoutOrder = Order
            local Name = MakeText({
                Parent = Slot.Instance, Pos = UDim2.fromOffset(4, 0),
                Size = UDim2.new(1, -64, 1, 0), TextSize = 13, Truncate = true, Z = 68
            })
            local Badge = MakeFrame({
                Parent = Slot.Instance, Pos = UDim2.new(1, -51, 0.5, 0), Anchor = Vector2.new(0, 0.5),
                Size = UDim2.fromOffset(48, 20), Color = "Element", Round = 4, Z = 68
            })
            Badge.Instance.Active = false
            local Key = MakeText({
                Parent = Badge.Instance, Size = UDim2.new(1, -4, 1, 0),
                Pos = UDim2.fromOffset(2, 0), TextSize = 12,
                Align = Enum.TextXAlignment.Center, Truncate = true, Z = 69
            })
            for _, Text in { Name, Key } do Text.Instance.Active = false end
            local Row = { Slot = Slot, Name = Name, Badge = Badge, Key = Key }
            Rows[Source] = Row
            return Row
        end

        local function SetRowState(Row, Enabled, Force)
            Row.Enabled = Enabled == true
            Row.Name:ChangeItemTheme({ TextColor3 = "DimText" })
            local KeyColor = Enabled and "AccentText" or "DimText"
            Row.Key:ChangeItemTheme({ TextColor3 = KeyColor })
            Row.Key.Instance.TextColor3 = Library.Theme[KeyColor]
            Row.Badge:ChangeItemTheme({ BackgroundColor3 = "Element" })
            SetRest(Row.Slot.Instance, "BackgroundTransparency", 1)
        end

        local function Remove(Row)
            if Row.CollapseAt then return end
            Row.Slot:CancelFade()
            Rest(Row, 1)
            local Info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            for _, Text in { Row.Name, Row.Key } do Text:Tween({ TextTransparency = 1 }, Info) end
            Row.Badge:Tween({ BackgroundTransparency = 1 }, Info)
            Row.Slot:Tween({ BackgroundTransparency = 1 }, Info)
            Row.CollapseAt = os.clock() + 0.2
        end

        function Panel:Refresh()
            if not Alive() then return end
            local Active = { }
            local Count = 0
            local EnabledCount = 0
            for Order, Source in Library.KeybindSources do
                -- Source may inherit Library.Toggle, which is a FUNCTION.
                -- Read only instance-owned state, never library factory methods.
                local Owner = rawget(Source, "LinkedToggle")
                local Enabled = rawget(Source, "Active")
                if Owner then Enabled = Owner.Value end
                local Key = rawget(Source, "Key")
                local Assigned = Key ~= nil and Key ~= Enum.KeyCode.Unknown and Key ~= "None" and Key ~= ""
                if Source.ShowInList and Source.SourceInstance.Parent and Assigned and Enabled == true then
                    Count += 1
                    if Enabled then EnabledCount += 1 end
                    Active[Source] = true
                    local Row = Rows[Source] or NewRow(Source, Order)
                    local Enter = not Row.Present or Row.CollapseAt ~= nil
                    Row.Present = true
                    Row.CollapseAt = nil
                    Row.DestroyAt = nil
                    Row.Name.Instance.Text = tostring(Source.Name)
                    SetRowState(Row, Enabled, Enter)
                    local KeyText = KeyName(Source.Key)
                    local Short = { LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift",
                        RightShift = "RShift", LeftAlt = "LAlt", RightAlt = "RAlt",
                        MouseButton1 = "M1", MouseButton2 = "M2", MouseButton3 = "M3", None = "-" }
                    Row.Key.Instance.Text = Short[KeyText] or KeyText
                    if Enter then
                        Row.Slot:CancelFade()
                        Rest(Row, 0)
                        if Shown then
                            Row.Slot:FadeDescendants(true, nil, EnterInfo)
                        else
                            for _, Text in { Row.Name, Row.Key } do Text.Instance.TextTransparency = 1 end
                            Row.Badge.Instance.BackgroundTransparency = 1
                        end
                        Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, RowHeight) }, EnterInfo)
                    end
                end
            end
            for Source, Row in Rows do
                if not Active[Source] then Remove(Row) end
            end
            Panel.Count = Count
            Panel.ActiveCount = EnabledCount
            Visibility(Count)
            Fit()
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
        Root:MakeDraggable(Header.Instance)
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
                        Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, 0) },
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

        local HeaderHeight = 28
        local Width = math.max(40, tonumber(Params.Width) or 220)
        local Height = math.max(0, tonumber(Params.Height) or 240)
        local Size = Params.Size
        if typeof(Size) == "Vector2" then
            Size = UDim2.fromOffset(Size.X, Size.Y)
        elseif typeof(Size) ~= "UDim2" then
            Size = UDim2.fromOffset(Width, Height + HeaderHeight)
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
        local RowHeight = 24
        local Owner = type(rawget(Self, "Tabs")) == "table" and Self or Library.Windows[1]
        if Owner then Visible = Visible and Owner.ShowArrayList ~= false end
        local Actions = { OwnerWindow = Owner, Visible = Visible }

        local Root = MakeFrame({
            Parent = Library.Holder.Instance,
            Pos = Position + UDim2.fromOffset(0, 6),
            PreservePalette = false,
            Size = Size,
            Z = 65
        })
        Root.Instance.Active = false

        local Header = MakeFrame({
            Parent = Root.Instance,
            Size = UDim2.new(1, 0, 0, HeaderHeight),
            Raw = HudHeaderColor(),
            Z = 66
        }):AddToTheme({ BackgroundColor3 = HudHeaderColor })
        local Title = MakeText({
            Parent = Header.Instance,
            Text = tostring(Params.Name or Params.Title or "Actions list"),
            TextSize = 13,
            Size = UDim2.new(1, -12, 1, 0),
            Pos = UDim2.fromOffset(12, 0),
            Align = Enum.TextXAlignment.Left,
            Truncate = true,
            Z = 67
        })
        Title.Instance.Active = false
        CenterHudTitle(Title, Header)

        local Body = MakeFrame({
            Parent = Root.Instance,
            Pos = UDim2.fromOffset(0, HeaderHeight),
            Size = UDim2.new(1, 0, 1, -HeaderHeight),
            Color = "Background",
            Clip = true,
            Z = 66
        })
        Body.Instance.Active = false
        SetRest(Body.Instance, "BackgroundTransparency", 0.12)

        local Padding = Library:Create("UIPadding", {
            Parent = Body.Instance,
            PaddingTop = UDim.new(0, 5),
            PaddingBottom = UDim.new(0, 5),
            PaddingLeft = UDim.new(0, 8),
            PaddingRight = UDim.new(0, 8)
        })
        local Layout = Library:Create("UIListLayout", {
            Parent = Body.Instance,
            FillDirection = Enum.FillDirection.Vertical,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 0)
        })

        local function Alive()
            return Root.Instance.Parent ~= nil
        end

        local TrimRows
        local function BodyCapacity()
            local ParentHeight = Library.Holder.Instance.AbsoluteSize.Y / Library:GetScreenScale()
            return math.max(RowHeight, Size.Y.Scale * ParentHeight + Size.Y.Offset - HeaderHeight - 10)
        end

        local function FitBody()
            if not Alive() then return end
            local Scale = Library:GetScreenScale()
            local function Snap(Value) return math.floor(Value * Scale + 0.5) / Scale end
            RowHeight = Snap(23)
            HeaderHeight = Snap(27)
            Header.Instance.Size = UDim2.new(1, 0, 0, HeaderHeight)
            Body.Instance.Position = UDim2.fromOffset(0, HeaderHeight)
            Body.Instance.Size = UDim2.new(1, 0, 1, -HeaderHeight)
            Padding.Instance.PaddingTop = UDim.new(0, Snap(5))
            Padding.Instance.PaddingBottom = UDim.new(0, Snap(5))
            Padding.Instance.PaddingLeft = UDim.new(0, Snap(8))
            Padding.Instance.PaddingRight = UDim.new(0, Snap(8))
            -- Keep the configured HUD size while snapping the inner layout to pixels.
            Root.Instance.Size = Size
            if TrimRows then TrimRows() end
            for _, Row in Rows do Row.LayoutWidth = nil end
        end

        local function FitRow(Row)
            if Row.Removing or not Row.Slot.Instance.Parent then return end
            local Label = Row.Label.Instance
            local Scale = Library:GetScreenScale()
            local SlotWidth = Row.Slot.Instance.AbsoluteSize.X
            local Capacity = BodyCapacity()
            if Row.LayoutWidth == SlotWidth and Row.LayoutScale == Scale and Row.LayoutText == Label.Text
                and Row.LayoutCount == Row.Count and Row.LayoutCapacity == Capacity then return end
            local function Snap(Value) return math.floor(Value * Scale + 0.5) / Scale end
            local TimerWidth, TextGap = Snap(32), Snap(4)
            local RepeatWidth = Row.Count > 0 and Snap(math.max(24, #tostring(Row.Count) * 7 + 10)) or 0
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
            if Row.MeasuredWidth == TextWidth and Row.MeasuredText == Text and Row.MeasuredScale == Scale then return end
            local Bounds = MeasureText(Text, Label.TextSize, TextWidth, Label.FontFace)
            -- Measurement can yield; a clear or fade may have started meanwhile.
            if Row.Removing or not Row.Slot.Instance.Parent then return end
            Row.MeasuredWidth = TextWidth
            Row.MeasuredText = Text
            Row.MeasuredScale = Scale
            local TextHeight = math.min(math.max(RowHeight - 2, math.ceil(Bounds.Y)), BodyCapacity() - 2)
            TextHeight = Snap(TextHeight)
            Label.Size = UDim2.new(1, -TextInset, 0, TextHeight)
            Row.Timer.Instance.Size = UDim2.fromOffset(TimerWidth, TextHeight)
            Row.Repeat.Instance.Size = UDim2.fromOffset(RepeatWidth, TextHeight)
            local TargetHeight = Snap(TextHeight + 2)
            if Row.Height ~= TargetHeight then
                Row.Height = TargetHeight
                Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, TargetHeight) })
            end
        end

        FitBody()
        Library:Connect(Layout.Instance:GetPropertyChangedSignal("AbsoluteContentSize"), FitBody)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), FitBody)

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

        TrimRows = function()
            local TotalHeight = 0
            for _, Row in Rows do TotalHeight += Row.Height end
            local Capacity = BodyCapacity()
            while #Rows > 1 and (#Rows > MaxItems or TotalHeight > Capacity) do
                -- Retain the upper history and replace the lowest previous log.
                -- Overflow is removed immediately so fading slots cannot accumulate.
                local Index = #Rows - 1
                TotalHeight -= Rows[Index].Height
                DestroyRow(Index, Rows[Index])
            end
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
                    Row.MeasuredText = nil
                    FitRow(Row)
                    return Row
                end
            end
            Order += 1
            local Prefix = Status == "warn" and "[!] "
                or Status == "error" and "[-] " or "[+] "
            local TextColor = Status == "warn" and Color3.fromRGB(244, 179, 106)
                or Status == "error" and Color3.fromRGB(244, 140, 137)
                or nil

            local Slot = MakeFrame({
                Parent = Body.Instance,
                Size = UDim2.new(1, 0, 0, 0),
                Clip = true,
                Z = 67
            })
            Slot.Instance.Active = false
            Slot.Instance.LayoutOrder = Order

            local Label = MakeText({
                Parent = Slot.Instance,
                Text = Prefix .. Name,
                TextSize = 13,
                Size = UDim2.new(1, -36, 0, RowHeight - 2),
                Wrap = true,
                Z = 68
            })
            Label.Instance.Active = false
            Label.Instance.AutomaticSize = Enum.AutomaticSize.None
            Label.Instance.TextYAlignment = Enum.TextYAlignment.Top
            Label:ChangeItemTheme({
                TextColor3 = function()
                    -- Keep the log palette independent of the menu accent/theme.
                    return TextColor or Library.Theme.Text
                end
            })
            Label.Instance.TextColor3 = Library.ThemeMap[Label.Instance].Properties.TextColor3()
            SetRest(Label.Instance, "TextTransparency", 0)

            local Lifetime = math.max(0, tonumber(Duration) or DefaultDuration)
            local Timer = MakeText({
                Parent = Slot.Instance,
                Text = tostring(math.ceil(Lifetime)) .. "s",
                TextSize = 13,
                Color = "DimText",
                Pos = UDim2.new(1, -32, 0, 0),
                Size = UDim2.fromOffset(32, RowHeight - 2),
                Align = Enum.TextXAlignment.Right,
                Z = 68
            })
            Timer.Instance.Active = false
            Timer.Instance.TextYAlignment = Enum.TextYAlignment.Top
            SetRest(Timer.Instance, "TextTransparency", 0)

            local Repeat = MakeText({
                Parent = Slot.Instance, Text = "", TextSize = 13, Color = "DimText",
                Anchor = Vector2.new(1, 0), Size = UDim2.fromOffset(0, RowHeight - 2),
                Align = Enum.TextXAlignment.Right, Z = 68
            })
            Repeat.Instance.Active = false
            Repeat.Instance.TextYAlignment = Enum.TextYAlignment.Top
            Repeat.Instance.Visible = false
            SetRest(Repeat.Instance, "TextTransparency", 0)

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
        -- Ok describes pcall success; a payload with ok=false is still shown in red.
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
        -- Only the header receives drag input; the body and rows pass clicks on.
        Root:MakeDraggable(Header.Instance)

        if Visible then
            Root:FadeDescendants(true)
            Root:Tween({ Position = Position })
        else
            Root.Instance.Position = Position
            Root.Instance.Visible = false
        end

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
                        Row.Slot:Tween({ Size = UDim2.new(1, 0, 0, 0) }, CollapseInfo)
                    end
                end
                TrimRows()
                task.wait(#Rows > 0 and 0.05 or 0.25)
            end
        end)

        return Actions
    end


    Library.Watermark = function(Self, Params)
        Params = Params or { }

        if Library.WatermarkBar then
            return Library.WatermarkBar
        end

        local Icon = Params.Icon or (Self and Self.Icon) or "layers"
        local Items = { }
        local Order = 0

        Items.Bar = MakeFrame({
            Parent = Library.Holder.Instance,
            Anchor = Vector2.new(0.5, 0),
            Pos = UDim2.new(0.5, 0, 0, 14),
            Size = UDim2.fromOffset(0, 28),
            Color = "Section",
            Round = 5,
            Z = 60
        })

        -- Allow Roblox to localize the watermark for each user.
        Items.Bar.Instance.AutoLocalize = true
        Items.Bar.Instance.Visible = Params.Visible ~= false
        Items.Bar.Instance.AutomaticSize = Enum.AutomaticSize.X

        Library:Create("UIPadding", {
            Parent = Items.Bar.Instance,
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12)
        })

        Library:Create("UIListLayout", {
            Parent = Items.Bar.Instance,
            FillDirection = Enum.FillDirection.Horizontal,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8)
        })

        local function NextOrder()
            Order += 1
            return Order
        end

        Items.Icon = MakeImage({
            Parent = Items.Bar.Instance,
            Icon = Icon,
            Size = UDim2.fromOffset(16, 16),
            Raw = Color3.new(1, 1, 1),
            Fit = true,
            Z = 61
        })

        Items.Icon.Instance.LayoutOrder = NextOrder()

        local function Separator()
            local Sep = MakeFrame({
                Parent = Items.Bar.Instance,
                Size = UDim2.fromOffset(1, 14),
                Color = "Light",
                Z = 61
            })

            Sep.Instance.LayoutOrder = NextOrder()
        end

        local function Stat(Text)
            local Label = MakeText({
                Parent = Items.Bar.Instance,
                Text = Text,
                TextSize = 14,
                Size = UDim2.fromOffset(0, 16),
                Color = "DimText",
                Z = 61
            })

            Label.Instance.AutomaticSize = Enum.AutomaticSize.X
            Label.Instance.LayoutOrder = NextOrder()

            return Label
        end

        Separator()
        local GameStat = Stat("...")
        GameStat.Instance.AutoLocalize = true
        Separator()
        local FpsStat = Stat("0 fps")
        Separator()
        local PingStat = Stat("0 ms")
        Separator()
        local TimeStat = Stat(os.date("%I:%M %p"))

        Library:Thread(function()
            local Title = Library:GetExperienceName(GameStat.Instance)
            if not Library.Unloaded then GameStat.Instance.Text = Title end
        end)

        local Frames = 0

        Library:Connect(RunService.RenderStepped, function()
            Frames += 1
        end)

        Library:Thread(function()
            while task.wait(0.5) do
                if not Items.Bar.Instance.Parent then break end

                FpsStat.Instance.Text = tostring(Frames * 2) .. " fps"
                Frames = 0

                local Ping = 0

                pcall(function()
                    local Stat = StatsService.Network.ServerStatsItem["Data Ping"]
                    Ping = math.floor(Stat:GetValue())
                end)

                PingStat.Instance.Text = tostring(Ping) .. " ms"
                TimeStat.Instance.Text = os.date("%I:%M %p")
            end
        end)

        Items.Bar:MakeDraggable()
        Library.WatermarkBar = Items.Bar

        local Watermark = { Instance = Items.Bar.Instance }

        function Watermark:SetIcon(NewIcon)
            ApplyIcon(Items.Icon.Instance, NewIcon)
        end

        function Watermark:SetName()
        end

        function Watermark:SetVisible(Bool)
            Library.StatusBarVisible = Bool == true
            Items.Bar:FadeDescendants(Bool)
        end
        if Library.StatusBarVisible ~= nil then Watermark:SetVisible(Library.StatusBarVisible) end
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

    Library.LoadConfig = function(Self, Config)
        local Ok, Decoded = pcall(function()
            return HttpService:JSONDecode(Config)
        end)

        if not Ok or type(Decoded) ~= "table" then return false end

        Library.Silent = true

        for Index, Value in Decoded do
            local SetFunction = Library.SetFlags[Index]
            if not SetFunction then continue end

            if type(Value) == "table" and Value.__color then
                SetFunction(Color3.fromHex(Value.__color), Value.__alpha)
            else
                SetFunction(Value)
            end
        end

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

        Library.Silent = false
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

    function Library:CaptureAutoSave()
        local Auto = self.AutoSave
        local Config = HttpService:JSONDecode(self:GetConfig("autosave"))
        -- Retain values for controls registered later during asynchronous UI construction.
        if Auto.Record then
            for Key, Value in Auto.Record.Config do
                if string.sub(tostring(Key), 1, 2) ~= "__" and Config[Key] == nil then Config[Key] = Value end
            end
        end
        local UI = { Scale = self.UserScale, CursorSpeed = self.CursorSupport.UIMovementMultiplier, MenuKey = tostring(self.MenuKeybind), Windows = {} }
        for Index, Window in self.Windows do
            local Position = Window.Items.Root.Instance.Position
            UI.Windows[tostring(Index)] = {
                Name = Window.Name, ShowKeybinds = Window.ShowKeybinds, ShowArrayList = Window.ShowArrayList,
                XScale = Position.X.Scale, X = Position.X.Offset,
                YScale = Position.Y.Scale, Y = Position.Y.Offset,
                Tab = Window.Current and Window.Current.Name or nil,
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
        if (UI.CursorSpeed or 5) ~= Self.CursorSupport.UIMovementMultiplier then return false end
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
                or Saved.ShowArrayList ~= Window.ShowArrayList or Saved.X ~= Pos.X.Offset
                or Saved.Y ~= Pos.Y.Offset or Saved.XScale ~= Pos.X.Scale or Saved.YScale ~= Pos.Y.Scale
                or Saved.Tab ~= (Tab and Tab.Name) or Saved.SubTab ~= (Sub and Sub.Name)
                or Saved.PageTab ~= (Page and Page.Name) then return false end
        end
        return true
    end

    Library.SettingsMatchSaved = function(Self)
        return MatchesSavedSettings(Self, Self.AutoSave.Record)
    end

    function Library:TickAutoSave(Delta, Immediate)
        local Auto = self.AutoSave
        local Session = self.BootSession
        if self.Bootstrapping or (Session and not Session.UICommitted) then return end
        if #self.Windows == 0 or Auto.Busy then return end
        -- Serialize the final window position after release, outside the drag hot path.
        if not Immediate and next(self.ActiveMenuDrags) ~= nil then return end
        self:InitAutoSave()
        Auto.Elapsed += Delta or 0
        if Auto.Elapsed < 0.5 and not Immediate then return end
        Auto.Elapsed = 0
        -- Wait for control registration to settle before restoring callbacks.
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
                local PreviousSilent = self.Silent
                local Ok, Failure = pcall(self.LoadConfig, self, HttpService:JSONEncode(Record.Config))
                self.Silent = PreviousSilent
                if not Ok then
                    Auto.Blocked, Auto.LastError = true, tostring(Failure)
                    self:SetAutoSaveStatus("error", "Could not restore settings; saved file preserved")
                    return
                end
                for Key, Setter in self.SetFlags do Auto.Applied[Key] = Setter end
                local UI = Record.UI
                if type(UI.Scale) == "number" then self:SetUIScale(math.clamp(UI.Scale, 0.5, 1.5)) end
                if type(UI.CursorSpeed) == "number" then self:SetCursorSpeed(UI.CursorSpeed) end
                if type(UI.MenuKey) == "string" then
                    local Name = string.match(UI.MenuKey, "^Enum%.KeyCode%.(.+)$")
                    local KeyOk, Key = pcall(function() return Name and Enum.KeyCode[Name] end)
                    if KeyOk and Key then self.MenuKeybind = Key end
                end
                for Index, Window in self.Windows do
                    local Saved = type(UI.Windows) == "table" and UI.Windows[tostring(Index)]
                    if type(Saved) == "table" and Saved.Name == Window.Name then
                        if type(Saved.ShowKeybinds) == "boolean" then Window.ShowKeybinds = Saved.ShowKeybinds end
                        if type(Saved.ShowArrayList) == "boolean" then Window.ShowArrayList = Saved.ShowArrayList end
                        if type(Saved.X) == "number" and type(Saved.Y) == "number"
                            and type(Saved.XScale) == "number" and type(Saved.YScale) == "number" then
                            Window.Items.Root.Instance.Position = UDim2.new(Saved.XScale, Saved.X, Saved.YScale, Saved.Y)
                            local Scale = self:GetScreenScale()
                            local Viewport = Workspace.CurrentCamera.ViewportSize / Scale
                            local P = Window.Items.Root.Instance.Position
                            local X, Y = P.X.Scale * Viewport.X + P.X.Offset, P.Y.Scale * Viewport.Y + P.Y.Offset
                            if X < 0 or Y < 0 or X + self.WindowWidth > Viewport.X or Y + 62 > Viewport.Y then Window:Center() end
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
                    end
                    if Window.RefreshPreferenceControls then Window:RefreshPreferenceControls() end
                end
            end
            Auto.Ready = true
            self:SaveAutoSettings()
            return
        end
        if Auto.Record then
            for Key, Value in Auto.Record.Config do
                local Setter = self.SetFlags[Key]
                if Setter and Auto.Applied[Key] ~= Setter then
                    Auto.Restoring = true
                    local Ok = pcall(function()
                        if type(Value) == "table" and Value.__color then Setter(Color3.fromHex(Value.__color), Value.__alpha)
                        else Setter(Value) end
                    end)
                    Auto.Restoring = false
                    if Ok then Auto.Applied[Key] = Setter end
                end
            end
        end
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
        local Ok, Failure = pcall(self.TickAutoSave, self, 0.5, true)
        if not Ok then
            self.AutoSave.LastError = tostring(Failure)
            self:SetAutoSaveStatus("error", "Could not initialize configuration")
        end
        if Session then Session.ConfigCommitted = true end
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
            if TryMount(gethui) then return true end
            return TryMount(getgui)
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
                error("auth.gethui_and_getgui_unavailable", 0)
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
            Name = "Actions list", Width = 220, Height = 240,
            Duration = 8, FadeDuration = 0.75, MaxItems = 10,
            Visible = false, Position = UDim2.fromScale(0.5, 0.5)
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
        BootBackdrop.Gui.DisplayOrder = Library.Holder.Instance.DisplayOrder - 1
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
        
        Actions.Instance.AnchorPoint = Vector2.new(0.5, 0.5)
        AuthContext:Finish()
        assert(not Library.Unloaded and Library.Holder.Instance.Parent, "library.unloaded")
        BootBackdrop.Gui.Enabled = true
        Actions:SetVisible(true)
        -- Show Actions before executing any post-auth initialization.
        RunService.RenderStepped:Wait()
        local Mounted, MountError = Actions:Run("hui.mount", function()
            assert(not Library.Unloaded and Library.Holder.Instance.Parent, "hui.unavailable")
            assert(Library.Holder.Instance:IsDescendantOf(SafeGuiParent), "hui.bad_parent")
            assert(Actions.Instance:IsDescendantOf(Library.Holder.Instance), "hui.actions_unmounted")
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
                assert(Library.Holder.Instance.Parent and Library.PopupHolder.Instance.Parent, "ui.holders_unavailable")
                assert(Library.UIScale.Instance.Scale > 0, "ui.invalid_scale")
                assert(#Library.Windows == 0, "ui.already_constructed")
                RunService.RenderStepped:Wait()
                assert(not Library.Unloaded, "library.unloaded")
            end, 8)
            Session.UIPreflightReady = Ready
            Session.UIPreflightError = not Ready and tostring(Failure) or nil
            if Ready then
                local Asset, Warning = Library:PreloadBootstrapWallpaper(Actions)
                Session.WallpaperReady, Session.WallpaperAsset = true, Asset
                Session.WallpaperError, Session.WallpaperWarning = nil, Warning
                Library:PreloadUISounds(Actions)
            else
                Actions:SetTitle("halt @ ui.preflight")
            end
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
        if not Session or Session.Completed then return false end
        if not Session.WallpaperReady then return false end
        if Session.UIBootRunning then return false end
        if not Session.ConfigCommitted then Library:CommitConfig() end
        RunService.RenderStepped:Wait()
        if Library.Unloaded or Session.Completed then return false end
        Session.Completed = true
        Session.Actions:SetTitle("Actions list")
        Session.Backdrop:Hide()
        if Session.Actions.OwnerWindow then Session.Actions:SetVisible(Session.Actions.OwnerWindow.ShowArrayList) end
        return true
    end

    Library.FullBootstrapVersion = 1
    Library.BootstrapUI = function(Self, Params)
        Params = Params or {}
        local Session, Reason = Library:Bootstrap(Params)
        if not Session then return nil, Reason end
        if Session.UIBootCompleted then return Session end
        if Session.LastUIError then return nil, Session.LastUIError end
        if Session.UIBootRunning then return nil, "ui.bootstrap_running" end
        if not Session.CursorReady or not Session.UIPreflightReady or not Session.WallpaperReady then
            return nil, Session.CursorError or Session.UIPreflightError or Session.WallpaperError
                or "ui.bootstrap_incomplete"
        end
        assert(type(Params.BuildUI) == "function", "ui.builder_required")
        local State = Params.State or { Errors = {}, Complete = false }
        State.Errors = State.Errors or {}
        Session.State = State
        Session.UIBootRunning = true
        local Actions = Session.Actions
        local FirstWindow = #Library.Windows + 1
        local Duration = Params.Duration or 8
        local function Alive()
            return not Library.Unloaded and not State.Destroyed
                and Library.Holder.Instance.Parent and Actions.Instance.Parent
        end
        local function Fail(Name, Failure)
            Session.UIBootRunning = false
            Session.LastUIError = tostring(Failure)
            State.Aborted, State.CriticalFailed = true, true
            table.insert(State.Errors, { Name = Name, Error = Failure })
            Actions:SetTitle("halt @ " .. Name)
            for Index = FirstWindow, #Library.Windows do
                Library.Windows[Index]:SetOpen(false)
            end
            if type(Params.OnFailure) == "function" then pcall(Params.OnFailure, Failure) end
            return nil, Session.LastUIError
        end
        local function Step(Name, Callback)
            return Actions:Run(Name, function()
                assert(Alive(), "library.unloaded")
                local Result = Callback()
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
                for _, Initialize in ipairs(Stage.Callbacks or {}) do Initialize(Library, State) end
                State[Stage.Flag] = true
            end)
            if not Ok then return Fail(Stage.Name, Failure) end
        end
        State.Ready = true
        local WasSilent = Library.Silent
        Library.Silent = true
        local Built, Result = Step("ui.commit", Params.BuildUI)
        Library.Silent = WasSilent
        if not Built then return Fail("ui.commit", Result) end
        Session.UIResult = Result
        local IconsReady, IconsError = Step("icons.preload", function()
            return Library:PreloadAll(true, false)
        end)
        if not IconsReady then Actions:Warn("icons.preload: images unavailable", Duration) end
        local AvatarReady, AvatarError = Step("avatar.preload", function()
            return Library:PreloadAll(true, true)
        end)
        if not AvatarReady then Actions:Warn("avatar.preload: image unavailable", Duration) end
        Session.IconsReady, Session.AvatarReady = IconsReady, AvatarReady
        local Configured, Config = Step("cfg.load", function()
            assert(#Library.Windows >= FirstWindow, "ui.no_window")
            local Status = Library:CommitConfig()
            assert(not Library.AutoSave.Blocked and not Library.AutoSave.LastError,
                Library.AutoSave.LastError or "cfg.restore_failed")
            return Status
        end)
        if not Configured then return Fail("cfg.load", Config) end
        Session.ConfigConnection = Config
        State.ConfigConnection, State.ConfigConnected = Config, Config.Connected
        State.ConfigSnapshot = Library:GetConfig()
        if Config.Connected then Actions:Step("cfg.connected", true, Duration)
        else Actions:Warn("cfg.disconnected", Duration) end
        RunService.RenderStepped:Wait()
        if not Alive() then return Fail("ui.ready", "library.unloaded") end
        Session.UIBootRunning = false
        if not Library:CompleteBootstrap() and not Session.Completed then
            return Fail("ui.ready", "ui.bootstrap_incomplete")
        end
        for Index = FirstWindow, #Library.Windows do Library.Windows[Index]:SetOpen(true) end
        Session.UIBootCompleted, State.Complete = true, true
        if not Session.BootSoundPlayed then
            Session.BootSoundPlayed = Library:PlayUISound("Bootstrap")
        end
        if not Config.Connected and Config.Reason == "cfg.pending" then
            Library:Thread(function()
                local Updated = Library:WaitForConfigReady(8)
                if not Alive() then return end
                Session.ConfigConnection = Updated
                State.ConfigConnection, State.ConfigConnected = Updated, Updated.Connected
                if Updated.Connected then Actions:Step("cfg.connected", true, Duration) end
            end)
        end
        if Params.Notify ~= false then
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
