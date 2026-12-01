local GetEnv = (type(getgenv) == "function" and getgenv) or function()
    return _G
end

local Env = GetEnv()

if Env.Nemesis and Env.Nemesis.Unload then
    local Ok, Report = pcall(function() return Env.Nemesis:Unload() end)
    if not Ok or (type(Report) == "table" and Report.Completed == false) then
        error("[Nemesis] Previous unload is incomplete; retry its Unload before loading another copy.", 0)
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

    local function SafeHttpGet(Url)
        if HttpRequest then
            local Ok, Response = pcall(HttpRequest, {
                Url = Url,
                Method = "GET"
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

        if Ok and Bounds then
            return Bounds
        end

        local Estimate = math.min(#Text * Size * 0.52, Width)
        return Vector2.new(Estimate, Size * 1.25)
    end

    Library.__index = Library
    Library.Version = "1.2"
    Library.StyleVersion = 4
    Library.PageTabsVersion = 1
    Library.ButtonRowsVersion = 1
    Library.WindowWidth = 960
    Library.WindowHeight = 620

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

    Library.ThemeKeys = {
        "Background",
        "Section",
        "Element",
        "Light",
        "Line",
        "Text",
        "DimText"
    }

    local function DeriveTheme()
        local T = Library.Theme

        T.AccentDark = T.Accent:Lerp(Color3.new(0, 0, 0), 0.44)
        T.AccentDeep = T.Accent:Lerp(Color3.new(0, 0, 0), 0.24)
        T.Ripple = T.Accent:Lerp(Color3.new(1, 1, 1), 0.12)
        T.AccentSoft = T.Accent:Lerp(T.Background, 0.78)
        T.Border = T.Line:Lerp(T.DimIcon, 0.18)
    end

    DeriveTheme()

    Library.AutoSaveVisualFlags = { }
    Library.Flags = { }
    Library.SetFlags = { }
    Library.Connections = { }
    Library.Threads = { }
    Library.RenderBindings = { }
    Library.LifecycleVersion = 1
    Library.CleanupTasks = { }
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
    Library.MenuKeybind = Enum.KeyCode.G
    Library.Binding = false
    Library.UserScale = 1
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
        return setmetatable(Data, Library)
    end

    Library.PreloadAll = function(Self)
        local Roots = {
            Library.Holder,
            Library.PopupHolder,
            Library.UnusedHolder
        }

        local AssetIds = { }

        for _, Root in Roots do
            if not Root or not Root.Instance then continue end

            for _, Child in Root.Instance:GetDescendants() do
                if Library.Preloaded[Child] then continue end
                if not Child:IsA("ImageLabel") and not Child:IsA("ImageButton") then continue end

                local Image = Child.Image
                if type(Image) ~= "string" or Image == "" or Image == "rbxassetid://0" then
                    continue
                end

                Library.Preloaded[Child] = true
                table.insert(AssetIds, Image)
            end
        end

        if #AssetIds == 0 then return end

        Library:Thread(function()
            pcall(function()
                ContentProvider:PreloadAsync(AssetIds)
            end)
        end)
    end

    local function OwnedCallback(Callback)
        return function(...)
            if Library.Unloaded then return end
            local Thread = coroutine.running()
            local AlreadyOwned = Library.Threads[Thread]
            Library.Threads[Thread] = true
            -- Engine signals ignore return values; avoid an allocation on every event/frame.
            local Ok, Failure = pcall(Callback, ...)
            if not AlreadyOwned then Library.Threads[Thread] = nil end
            if not Ok and not Library.Unloaded then error(Failure, 0) end
        end
    end

    Library.Connect = function(Self, Signal, Callback)
        if Library.Unloaded then return nil end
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
        return Connection
    end

    local function ScheduleOwned(Mode, Seconds, Function, ...)
        if Library.Unloaded then return nil end
        assert(type(Function) == "function", "Expected a task callback")
        local Thread
        Thread = coroutine.create(function(...)
            if not Library.Unloaded then
                local Ok, Failure = pcall(Function, ...)
                if not Ok and not Library.Unloaded then
                    Library.LastThreadError = tostring(Failure)
                    warn("[Nemesis] task: " .. tostring(Failure))
                end
            end
            Library.Threads[Thread] = nil
        end)
        Library.Threads[Thread] = true
        if Mode == "delay" then task.delay(Seconds, Thread, ...)
        elseif Mode == "defer" then task.defer(Thread, ...)
        else task.spawn(Thread, ...) end
        return Thread
    end

    Library.Thread = function(Self, Function, ...) return ScheduleOwned("spawn", 0, Function, ...) end
    Library.Defer = function(Self, Function, ...) return ScheduleOwned("defer", 0, Function, ...) end
    Library.Delay = function(Self, Seconds, Function, ...) return ScheduleOwned("delay", Seconds, Function, ...) end

    Library.RunOwned = function(Self, Function, ...)
        if Library.Unloaded then return nil end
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
            if A and (not Best or A > Order or (A == Order and (B > Z or (B == Z and C > Depth)))) then
                Best, Order, Z, Depth = Object, A, B, C
            end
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

    Library.OnUnload = function(Self, Callback)
        assert(type(Callback) == "function", "OnUnload expects a function")
        if Library.Unloaded then
            local Ok, Failure = pcall(Callback)
            if not Ok then Library.LastCleanupError = tostring(Failure) end
        else
            table.insert(Library.CleanupTasks, Callback)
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
        if Library.Unloaded then return false end
        RunService:BindToRenderStep(Name, Priority, OwnedCallback(Callback))
        Library.RenderBindings[Name] = true
        return true
    end

    Library.UnbindRenderStep = function(Self, Name)
        RunService:UnbindFromRenderStep(Name)
        Library.RenderBindings[Name] = nil
    end

    Library.Unload = function(Self)
        if Library.UnloadReport and Library.UnloadReport.Completed then return Library.UnloadReport end
        if Library.Unloading then return Library.UnloadReport end
        Library.Unloaded, Library.Unloading = true, true
        local Previous = Library.UnloadReport
        local Report = { Errors = {}, Completed = false, Attempts = (Previous and Previous.Attempts or 0) + 1,
            Stopped = { Threads = 0, Connections = 0, RenderBindings = 0, Tweens = 0, Instances = 0 }, Remaining = {} }
        Library.UnloadReport = Report
        local function Clean(Name, Callback)
            local Ok, Failure = pcall(Callback)
            if not Ok then table.insert(Report.Errors, { Name = Name, Error = tostring(Failure) }) end
            return Ok
        end
        -- Detach future event/frame dispatch before cancelling callbacks already in progress.
        local Retained = { }
        for _, Connection in Library.Connections do
            if Clean("connection", function() Connection:Disconnect() end) then
                Report.Stopped.Connections += 1
            else table.insert(Retained, Connection) end
        end
        Library.Connections = Retained
        for Name in Library.RenderBindings do
            if Clean("render-binding:" .. Name, function() Library:UnbindRenderStep(Name) end) then
                Report.Stopped.RenderBindings += 1
            end
        end
        local Current = coroutine.running()
        for Thread in Library.Threads do
            if Thread == Current or coroutine.status(Thread) == "dead" then
                Library.Threads[Thread] = nil
            elseif Clean("thread", function() task.cancel(Thread) end) then
                if coroutine.status(Thread) == "dead" then
                    Library.Threads[Thread] = nil
                    Report.Stopped.Threads += 1
                else
                    table.insert(Report.Errors, { Name = "thread", Error = "Task remained alive after cancellation" })
                end
            end
        end
        if Library.AutoSave then Library.AutoSave.Busy = false end
        if Library.ReleaseInputCapture then
            Clean("input", function()
                local Ok, Failure = Library:ReleaseInputCapture()
                if Ok == false then error(Failure, 0) end
            end)
        end
        if Library.CancelKeyCapture then Clean("key-capture", function() Library:CancelKeyCapture() end) end
        if Library.PendingAuth and Clean("auth", function() Library.PendingAuth:Destroy() end) then Library.PendingAuth = nil end
        if Library.PendingBootBackdrop and Clean("pending-backdrop", function() Library.PendingBootBackdrop:Destroy() end) then
            Library.PendingBootBackdrop = nil
        end
        if Library.BootSession and Library.BootSession.Backdrop then
            if Clean("boot-backdrop", function() Library.BootSession.Backdrop:Destroy() end) then Library.BootSession.Backdrop = nil end
        end
        -- Keep failed cleanup callbacks (including hook restoration) available for a retry.
        local FailedCallbacks = { }
        for Index = #Library.CleanupTasks, 1, -1 do
            if not Clean("callback-" .. Index, Library.CleanupTasks[Index]) then
                table.insert(FailedCallbacks, 1, Library.CleanupTasks[Index])
            end
        end
        Library.CleanupTasks = FailedCallbacks
        -- Saving may touch disk; do it only after all ongoing activity has stopped.
        if Library.SaveAutoSettings and Library.AutoSave and Library.AutoSave.Ready then
            Clean("autosave", function()
                if not Library.SettingsMatchSaved or not Library:SettingsMatchSaved() then Library:SaveAutoSettings(true) end
            end)
        end
        for Tween in Library.ActiveTweens do
            if Clean("tween", function() Tween:Cancel(); Tween:Destroy() end) then
                Library.ActiveTweens[Tween] = nil
                Report.Stopped.Tweens += 1
            else Library.ActiveTweens[Tween] = true end
        end
        for Object in Library.ExternalInstances do
            if Clean("external-instance", function() Object:Destroy() end) then
                Library.ExternalInstances[Object] = nil
                Report.Stopped.Instances += 1
            end
        end
        local RootNames = { "Holder", "PopupHolder", "UnusedHolder", "InputShieldHolder" }
        for _, Name in RootNames do
            local Root = rawget(Library, Name)
            if Root and Root.Instance then
                if Clean("gui:" .. Name, function() Root.Instance:Destroy() end) then
                    Library[Name] = nil
                    Report.Stopped.Instances += 1
                end
            end
        end
        local function Count(Store)
            local Total = 0
            for _ in Store do Total += 1 end
            return Total
        end
        for Thread in Library.Threads do
            if coroutine.status(Thread) == "dead" then Library.Threads[Thread] = nil end
        end
        Report.Remaining.Threads = Count(Library.Threads)
        Report.Remaining.Connections = #Library.Connections
        Report.Remaining.RenderBindings = Count(Library.RenderBindings)
        Report.Remaining.Tweens = Count(Library.ActiveTweens)
        Report.Remaining.Instances = Count(Library.ExternalInstances)
        for _, Name in RootNames do if rawget(Library, Name) then Report.Remaining.Instances += 1 end end
        Report.Remaining.CleanupTasks = #Library.CleanupTasks
        local Guard = rawget(Library, "InputGuard")
        Report.Remaining.Input = (Guard and (Guard.Active or Guard.ActionBound or Guard.Mouse)) and 1 or 0
        local Cursor = rawget(Library, "CursorSupport")
        if Cursor and (Cursor.Active or Cursor.SavedMouse) then Report.Remaining.Input += 1 end
        Report.Remaining.Boot = (Library.PendingAuth and 1 or 0) + (Library.PendingBootBackdrop and 1 or 0)
            + (Library.BootSession and Library.BootSession.Backdrop and 1 or 0)
        local Remaining = 0
        for _, Total in Report.Remaining do Remaining += Total end
        Report.Completed = #Report.Errors == 0 and Remaining == 0
        if Report.Completed then
            for _, Name in { "OpenFrames", "TouchButtons", "TouchShields", "Windows", "ActionPanels", "KeybindSources",
                "KeybindPanels", "SetFlags", "Flags", "Searchables", "ThemingStuff", "ThemeMap", "AccentGradients",
                "AccentShadows", "Notifs", "AutoSaveVisualFlags", "AutoSaveControlSnapshots", "RestingValues", "Baselines",
                "FadeTokens", "FadeOwners", "ActiveMenuDrags", "Preloaded", "ExperienceInfo", "StartupActions" } do
                local Store = rawget(Library, Name)
                if type(Store) == "table" then table.clear(Store) end
            end
            Library.PendingAuth, Library.PendingBootBackdrop, Library.BootSession, Library.NativeActions = nil, nil, nil, nil
            Library.Bootstrapping, Library.ExperienceNameLoading = false, false
            Library.ExperienceLabel, Library.WatermarkBar, Library.InputShield = nil, nil, nil
            if Cursor then
                Cursor.Gui, Cursor.Pointer, Cursor.Visual, Cursor.MoveConnection = nil, nil, nil, nil
                Cursor.Ready = false
            end
            if Library.AutoSave then
                Library.AutoSave.Applied, Library.AutoSave.Seen, Library.AutoSave.Decode = {}, {}, nil
            end
            if Env.Nemesis == Library then Env.Nemesis = nil end
        else
            warn("[Nemesis] Unload incomplete: " .. #Report.Errors .. " error(s), " .. Remaining .. " remaining resource(s). Retry Unload; inspect UnloadReport.")
        end
        Library.Unloading = false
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
        for _, Data in Library.VirtualInput do table.clear(Data) end
    end)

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

    -- Local glass technique: a camera-facing transparent Glass mask plus an
    -- extremely near DOF band. No BlurEffect and no far-field world blur.
    -- The nine strips approximate the root's rounded corners without seams
    -- from separately translucent navigation/background filler frames.
    Library.MenuGlass = {
        Roots = setmetatable({}, { __mode = "k" }),
        Surfaces = setmetatable({}, { __mode = "k" }),
        Rigs = {}, Depth = 0.101, Binding = GenerateSafeName()
    }

    function Library.MenuGlass:Track(Object, Window, GlassAlpha, Original)
        self.Surfaces[Object] = { Owner = Window, Glass = GlassAlpha, Solid = Original }
        if Window.BlurEnabled then
            Library:StampResting(Object, "BackgroundTransparency", GlassAlpha)
            Object.BackgroundTransparency = GlassAlpha
        end
    end

    function Library.MenuGlass:ApplyWindow(Window, Instant)
        local Gradient = Window.Items and Window.Items.GlassGradient
        if Gradient then Gradient.Instance.Enabled = Window.BlurEnabled end

        for Object, Data in self.Surfaces do
            if Data.Owner ~= Window or not Object.Parent then continue end
            local Alpha = Window.BlurEnabled and Data.Glass or Data.Solid
            Library:StampResting(Object, "BackgroundTransparency", Alpha)
            if Data.Tween then Data.Tween:Cancel() Data.Tween = nil end
            if Window.IsOpen then
                if Instant then Object.BackgroundTransparency = Alpha
                else Data.Tween = Library:Tween({ BackgroundTransparency = Alpha },
                    TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), Object) end
            end
        end
    end

    function Library.MenuGlass:DropRig(Window)
        local Rig = self.Rigs[Window]
        if Rig then Rig.Model:Destroy() self.Rigs[Window] = nil end
    end

    function Library.MenuGlass:EnsureRig(Window)
        local Rig = self.Rigs[Window]
        if Rig then return Rig end
        local Model = Instance.new("Model")
        Model.Name = GenerateSafeName()
        Rig = { Model = Model, Strips = {} }
        self.Rigs[Window] = Rig -- retain partial construction for cleanup on failure
        for Index = 1, 9 do
            local Part = Instance.new("Part")
            Part.Name = GenerateSafeName()
            Part.Anchored, Part.CanCollide, Part.CanTouch, Part.CanQuery = true, false, false, false
            Part.CastShadow = false
            Part.Material = Enum.Material.Glass
            Part.Color = Color3.new(1, 1, 1)
            Part.Transparency, Part.Reflectance = 1, 0
            Part.Size = Vector3.new(1, 1, 0.001)
            local Mesh = Instance.new("BlockMesh")
            Mesh.Parent = Part
            -- A disabled highlight keeps fully transparent Glass in the render
            -- path used by this renderer-dependent local-blur technique.
            local Highlight = Instance.new("Highlight")
            Highlight.Enabled = false
            Highlight.FillTransparency, Highlight.OutlineTransparency = 1, 1
            Highlight.Adornee = Part
            Highlight.Parent = Part
            Part.Parent = Model
            Rig.Strips[Index] = { Part = Part, Mesh = Mesh }
        end
        Model.Parent = Workspace.CurrentCamera
        return Rig
    end

    function Library.MenuGlass:PlaceStrip(Strip, Camera, X, Y, Width, Height)
        local Depth = self.Depth
        local Frame = Camera.CFrame
        local Normal = Frame.LookVector
        local Plane = Frame.Position + Normal * Depth
        local function Project(PX, PY)
            local Ray = Camera:ViewportPointToRay(PX, PY)
            local T = (Plane - Ray.Origin):Dot(Normal) / Ray.Direction:Dot(Normal)
            return Ray.Origin + Ray.Direction * T
        end
        local TopLeft = Project(X, Y)
        local TopRight = Project(X + Width, Y)
        local BottomLeft = Project(X, Y + Height)
        local Center = Project(X + Width * 0.5, Y + Height * 0.5)
        Strip.Mesh.Scale = Vector3.new((TopRight - TopLeft).Magnitude, (BottomLeft - TopLeft).Magnitude, 1)
        Strip.Part.CFrame = CFrame.new(Center) * Frame.Rotation
    end

    function Library.MenuGlass:Render()
        local Camera = Workspace.CurrentCamera
        if not Camera then return end
        if Camera ~= self.Camera then
            self.Camera = Camera
            self:Update()
            return
        end
        local Inset = GuiService:GetGuiInset()
        for Window, Rig in self.Rigs do
            local Root = Window.Items and Window.Items.Main and Window.Items.Main.Instance
            local Visible = not Library.Unloaded and Window.IsOpen and Window.BlurEnabled
                and Root and Root.Parent and Root.Visible
            if not Visible then
                Rig.Model.Parent = nil
                continue
            end
            if Rig.Model.Parent ~= Camera then Rig.Model.Parent = Camera end
            local Pos, Size = Root.AbsolutePosition + Inset, Root.AbsoluteSize
            local Radius = math.min(14 * Library:GetScreenScale(), Size.X * 0.5, Size.Y * 0.5)
            self:PlaceStrip(Rig.Strips[1], Camera, Pos.X, Pos.Y + Radius, Size.X, Size.Y - 2 * Radius)
            local Band = Radius / 4
            for Index = 1, 4 do
                -- Use the outer edge of each band, so no blur leaks past the
                -- rounded root. The tint frame retains its native UICorner.
                local Y = (Index - 1) * Band
                local DX = Radius - math.sqrt(math.max(0, Radius * Radius - (Radius - Y) ^ 2))
                self:PlaceStrip(Rig.Strips[Index + 1], Camera,
                    Pos.X + DX, Pos.Y + Y, Size.X - 2 * DX, Band)
                self:PlaceStrip(Rig.Strips[Index + 5], Camera,
                    Pos.X + DX, Pos.Y + Size.Y - Y - Band, Size.X - 2 * DX, Band)
            end
        end
    end

    function Library.MenuGlass:Stop()
        if self.Bound then Library:UnbindRenderStep(self.Binding) self.Bound = false end
        if self.Effect then self.Effect.Enabled = false end
        for Window in self.Rigs do self:DropRig(Window) end
    end

    function Library.MenuGlass:Update()
        local Active = {}
        if not Library.Unloaded then
            for _, Window in Library.Windows do
                if Window.IsOpen and Window.BlurEnabled then Active[Window] = true end
            end
        end
        for Window in self.Rigs do if not Active[Window] then self:DropRig(Window) end end
        if not next(Active) then self:Stop() return true end
        local Camera = Workspace.CurrentCamera
        if not Camera then self:Stop() return false, "glass.camera_unavailable" end
        -- Never change or override a game's active depth-of-field setup.
        for _, Parent in { game:GetService("Lighting"), Camera } do
            for _, Effect in Parent:GetChildren() do
                if Effect ~= self.Effect and Effect:IsA("DepthOfFieldEffect") and Effect.Enabled
                    and (Effect.NearIntensity > 0 or Effect.FarIntensity > 0) then
                    self:Stop()
                    self.LastError = "glass.existing_depth_of_field"
                    return false, self.LastError
                end
            end
        end
        local Ok, Failure = pcall(function()
            if not self.Effect or not self.Effect.Parent then
                self.Effect = Instance.new("DepthOfFieldEffect")
                self.Effect.Name = GenerateSafeName()
                self.Effect.FarIntensity = 0
                self.Effect.NearIntensity = 1
                self.Effect.FocusDistance = 0.103
                self.Effect.InFocusRadius = 0.102
                self.Effect.Parent = Camera
            end
            self.Effect.Parent = Camera
            for Window in Active do self:EnsureRig(Window) end
            self.Effect.Enabled = true
            self.Camera = Camera
            if not self.Bound then
                self.Bound = Library:BindRenderStep(self.Binding, Enum.RenderPriority.Last.Value + 2, function()
                    local Rendered, Error = pcall(function() self:Render() end)
                    if not Rendered then self.LastError = tostring(Error) self:Stop() end
                end)
                assert(self.Bound, "glass.render_binding_failed")
            end
            self:Render()
        end)
        if not Ok then self:Stop() self.LastError = tostring(Failure) return false, self.LastError end
        self.LastError = nil
        return true
    end

    function Library.MenuGlass:Destroy()
        self:Stop()
        if self.Effect then self.Effect:Destroy() self.Effect = nil end
        for _, Data in self.Surfaces do if Data.Tween then Data.Tween:Cancel() end end
        table.clear(self.Roots)
        table.clear(self.Surfaces)
    end
    Library:OnUnload(function() Library.MenuGlass:Destroy() end)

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

        if Params.GlassSurface then
            local Root = Frame.Instance.Parent
            while Root do
                local Owner = Library.MenuGlass.Roots[Root]
                if Owner then
                    Library.MenuGlass:Track(Frame.Instance, Owner, Params.GlassSurface, Params.Alpha or 0)
                    break
                end
                Root = Root.Parent
            end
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
    local NemesisTreeAsset
    local function GetNemesisTreeAsset()
        if NemesisTreeAsset then return NemesisTreeAsset end
        local RegisterAsset = getcustomasset or getsynasset
        if type(writefile) ~= "function" or type(RegisterAsset) ~= "function" then return nil end
        local Encoded = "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"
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
            local Path = Library.AssetsFolder .. "/nemesis-tree-v4.png"
            writefile(Path, table.concat(Bytes))
            return RegisterAsset(Path)
        end)
        if Ok and type(Asset) == "string" and #Asset > 0 then
            NemesisTreeAsset = Asset
            return Asset
        end
        Library.TreeAssetError = tostring(Asset)
        return nil
    end

    local function MakeNemesisTree(Parent)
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
                ScaleType = Enum.ScaleType.Fit, ResampleMode = Enum.ResamplerMode.Default,
                ZIndex = 4
            })
        end
        local function RefreshLogoGeometry()
            local Scale = Library:GetScreenScale()
            local Origin = Parent.AbsolutePosition
            Tree.Instance.Size = UDim2.fromOffset(
                math.floor(38 * Scale + 0.5) / Scale,
                math.floor(44 * Scale + 0.5) / Scale)
            Tree.Instance.Position = UDim2.fromOffset(
                (math.floor(Origin.X + 5 * Scale + 0.5) - Origin.X) / Scale,
                (math.floor(Origin.Y + 8 * Scale + 0.5) - Origin.Y) / Scale)
        end
        RefreshLogoGeometry()
        Library:Connect(Parent:GetPropertyChangedSignal("AbsolutePosition"), RefreshLogoGeometry)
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
            ZIndex = Params.Z or 6,
            BorderSizePixel = 0
        }):AddToTheme({
            TextColor3 = "Text",
            PlaceholderColor3 = "DimText"
        })

        if IsMobile then
            local Focus = MakeButton({
                Parent = Params.Parent,
                Pos = Params.Pos,
                Size = Params.Size or UDim2.new(1, 0, 1, 0),
                Z = (Params.Z or 6) + 2
            })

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
                Frame.Instance.Position = Place(From)
                Frame.Instance.Visible = true
                Library.TouchShields[Frame.Instance] = Level
                Library:SetDim(true)
                Frame:Tween({ Position = Place(To) })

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
            UDim2.fromOffset(3, 15),
            UDim.new(0, 10),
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
        local RowHeight = 30
        local SearchHeight = 30

        Items.Frame = MakeFrame({
            Parent = Library.UnusedHolder.Instance,
            Size = UDim2.fromOffset(150, 0),
            Color = "Element",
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
                Z = Level + 1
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
            Size = UDim2.fromOffset(22, 22),
            Round = 20,
            Z = Base
        })

        Swatch.Halo.Instance.BackgroundColor3 = Default
        SetRest(Swatch.Halo.Instance, "BackgroundTransparency", 0.72)

        Swatch.Core = MakeFrame({
            Parent = Swatch.Halo.Instance,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.fromOffset(12, 12),
            Raw = Default,
            Round = 20,
            Z = Base + 1
        })

        Swatch.Shadow = MakeShadow(
            Swatch.Core.Instance,
            Default,
            UDim2.fromOffset(0, 0),
            UDim.new(0, 6),
            0.35
        )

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

            if Swatch.Shadow then
                pcall(function()
                    Swatch.Shadow.Color = Color
                end)
            end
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
            Size = UDim2.fromOffset(PanelW, Field + 110),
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

        Items.AlphaBar, Items.AlphaCursor = MakeBar(Field + 50)

        local AlphaGradient = Library:Create("UIGradient", {
            Parent = Items.AlphaBar.Instance,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1)
            })
        })

        Items.Hex = MakeFrame({
            Parent = Items.Window.Instance,
            Pos = UDim2.fromOffset(16, Field + 72),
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
            Picker.Transparency = Alpha or Picker.Transparency or 0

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
            Round = 10,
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
            TextSize = 15,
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
            Size = UDim2.new(1, -26, 0, 5),
            Color = "Element",
            Round = 4,
            Z = 81
        })

        Items.BarFill = MakeFrame({
            Parent = Items.BarBack.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Raw = Color3.new(1, 1, 1),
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
        local SlideIn = TweenInfo.new(0.45, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)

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

    Library.Window = function(Self, Params)
        Params = Params or { }
        local Session, Reason = Library:Bootstrap()
        assert(Session, Reason or "auth.required")
        assert(Session.CursorReady, Session.CursorError or "cursor.bootstrap_incomplete")
        Params.ActionsList = Session.Actions

        local W = Library.WindowWidth
        local H = Library.WindowHeight
        local TopH = 62
        local RailW = 184
        local Inset = 16
        local ColumnGap = 14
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
        local ColW = math.min(340, math.floor((SubW - ColumnGap) / 2))
        local Col2X = ColW + ColumnGap
        local MaxSubW = SubW

        local Window = {
            Name = Params.Name or "Nemesis",
            ShowKeybinds = true,
            ShowArrayList = true,
            BlurEnabled = Params.Blur == true,
            Icon = Params.Icon or "layers",
            IsOpen = Params.Visible ~= false,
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
            Color = "Background", GlassSurface = 1,
            Round = 14,
            OutlineFree = true,
            Clip = true,
            Z = 1
        })

        Library.MenuGlass.Roots[Items.Main.Instance] = Window
        Library.MenuGlass:Track(Items.Main.Instance, Window, 0.18, 0)
        -- Let the actual scene colors pass through a subtle vertical variation
        -- in the single tint layer. Text/icons/controls retain their own opacity.
        Items.GlassGradient = Library:Create("UIGradient", {
            Parent = Items.Main.Instance, Rotation = 90, Enabled = Window.BlurEnabled,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.055),
                NumberSequenceKeypoint.new(0.18, 0.02),
                NumberSequenceKeypoint.new(0.55, 0),
                NumberSequenceKeypoint.new(0.86, 0.015),
                NumberSequenceKeypoint.new(1, 0.035)
            })
        })
        Items.Rail = MakeFrame({
            Parent = Items.Main.Instance,
            Size = UDim2.fromOffset(RailW, H),
            Color = "Section", GlassSurface = 1,
            Round = 14,
            Z = 2
        })

        MakeFrame({
            Parent = Items.Rail.Instance,
            Pos = UDim2.fromOffset(RailW - 14, 0),
            Size = UDim2.fromOffset(14, H),
            Color = "Section", GlassSurface = 1,
            Z = 2
        })

        MakeFrame({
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

        -- Compact icon rail, separated from the named navigation list.
        MakeFrame({
            Parent = Items.Rail.Instance,
            Size = UDim2.fromOffset(48, H),
            Color = "Background", GlassSurface = 1, Round = 14, Z = 2
        })
        MakeFrame({
            Parent = Items.Rail.Instance,
            Pos = UDim2.fromOffset(24, 0),
            Size = UDim2.fromOffset(24, H),
            Color = "Background", GlassSurface = 1, Z = 2
        })
        MakeFrame({
            Parent = Items.Rail.Instance,
            Pos = UDim2.fromOffset(47, 0),
            Size = UDim2.fromOffset(1, H),
            Color = "Line", Alpha = 0.55, Z = 3
        })

        Items.TopBar = MakeFrame({
            Parent = Items.Main.Instance,
            Pos = UDim2.fromOffset(RailW, 0),
            Size = UDim2.fromOffset(BodyW, TopH),
            Color = "Section", GlassSurface = 1,
            Round = 14,
            Z = 2
        })

        MakeFrame({
            Parent = Items.TopBar.Instance,
            Size = UDim2.fromOffset(14, TopH),
            Color = "Section", GlassSurface = 1,
            Z = 2
        })
        MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(0, TopH - 14),
            Size = UDim2.fromOffset(BodyW, 14),
            Color = "Section", GlassSurface = 1,
            Z = 2
        })

        Items.TopLine = MakeFrame({
            Parent = Items.TopBar.Instance,
            Pos = UDim2.fromOffset(0, TopH - 2),
            Size = UDim2.fromOffset(BodyW, 3),
            Color = "Line", Alpha = 0.6,
            Z = 3
        })

        Items.HubIcon = MakeNemesisTree(Items.Brand.Instance)

        Items.SideTitle = MakeText({
            Parent = Items.Brand.Instance,
            Text = Window.Name,
            TextSize = 15,
            Bold = true,
            Truncate = true,
            Pos = UDim2.fromOffset(64, 9),
            Size = UDim2.new(1, -74, 1, -22),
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
            Round = 9,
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
            Pos = UDim2.new(0, 24, 1, -16),
            Size = 30,
            Res = 60,
            Round = 20,
            Z = 3
        })

        Items.ProfileHit = MakeButton({
            Parent = Items.Rail.Instance,
            Anchor = Vector2.new(0.5, 1),
            Pos = UDim2.new(0, 24, 1, -10),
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

        local ScaleValue = MakeText({
            Parent = ProfilePanel.Instance,
            Text = "100%",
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
            Size = UDim2.new(0.5, 0, 1, 0),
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
            Pos = UDim2.new(0.5, 0, 0.5, 0),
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
        local ScalePercent = 100

        local function ApplyScale(Input)
            local Base = ScaleTrack.Instance
            local Span = (Library:GetPointerPosition(Input).X - Base.AbsolutePosition.X) / Base.AbsoluteSize.X

            ScalePercent = Library:Round(50 + math.clamp(Span, 0, 1) * 100, 5)

            local Normal = (ScalePercent - 50) / 100

            ScaleValue.Instance.Text = tostring(ScalePercent) .. "%"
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

        local KeyPanelW, KeyPanelH = 190, 202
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
        MakeText({ Parent = KeyPanel.Instance, Text = "Bind", TextSize = 13,
            Pos = UDim2.fromOffset(11, 35), Size = UDim2.fromOffset(100, 20), Color = "DimText", Z = 47 })
        local KeyBox, KeyText, KeyBoxHit = MakeKeyButton({
            Parent = KeyPanel.Instance, Pos = UDim2.fromOffset(KeyPanelW - 51, 35),
            Key = Library.MenuKeybind, Z = 47
        })
        local SettingsSwitches = {}
        local function SettingsSwitch(Name, Y, Get, Set)
            MakeText({ Parent = KeyPanel.Instance, Text = Name, TextSize = 13,
                Pos = UDim2.fromOffset(11, Y), Size = UDim2.fromOffset(110, 22), Color = "DimText", Z = 47 })
            local Track = MakeFrame({ Parent = KeyPanel.Instance,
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
            local Hit = MakeButton({ Parent = KeyPanel.Instance,
                Pos = UDim2.fromOffset(7, Y), Size = UDim2.fromOffset(KeyPanelW - 14, 23), Z = 49 })
            Hit:Connect("MouseButton1Down", function() Set(not Get()) Refresh() end)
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
        SettingsSwitch("Glass mode", 120, function() return Window.BlurEnabled end, function(Value)
            local Ok, Failure = Window:SetBlur(Value)
            if not Ok then
                Library:Notification({
                    Name = "Glass unavailable",
                    Description = Failure == "glass.existing_depth_of_field"
                        and "The game already uses depth of field. Solid style was restored."
                        or "Could not create local glass. Solid style was restored.",
                    Icon = "info", Duration = 5
                })
            end
        end)

        -- Reuse the library slider and its virtual-pointer drag handling.
        local CursorSpeedSection = { Width = KeyPanelW }
        function CursorSpeedSection:AddRow(Height)
            return MakeFrame({ Parent = KeyPanel.Instance,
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

        local KeyState = {
            IsOpen = false,
            Debounce = false,
            Picking = false,
            Host = Profile
        }

        local function KeyPlace(Off)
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
                Window:SetOpen(false)
                Library:Delay(Library.Animation.Time + 0.12, function()
                    Library:Unload()
                end)
            end
        })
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
            ScalePercent = math.floor(Library.UserScale * 100 + 0.5)
            local Normal = math.clamp((ScalePercent - 50) / 100, 0, 1)
            ScaleValue.Instance.Text = tostring(ScalePercent) .. "%"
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
        function Window:SetBlur(Value, Instant)
            self.BlurEnabled = Value == true
            local Ok, Failure = Library.MenuGlass:Update()
            if not Ok then self.BlurEnabled = false end
            self.BlurError = Failure
            Library.MenuGlass:ApplyWindow(self, Instant)
            return Ok, Failure
        end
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
        Window:SetBlur(Window.BlurEnabled, true)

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
            Window.IsOpen = Bool
            if Bool then Library:CompleteBootstrap() end
            Library:UpdateInputCapture()
            if not Library.MenuGlass:Update() then Window:SetBlur(false, true) end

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

    -- Status icons describe a feature; they do not enable protective behavior.
    Library.StatusIconVersion = 1
    local StatusPresets = {
        Shield = { Icon = "shield", Color = Color3.fromRGB(140, 240, 185) },
        Warning = { Icon = "triangle-alert", Color = Color3.fromRGB(255, 197, 92) }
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

    local function FitControlIcon(Glyph, Parent, X, Size)
        local function Refresh()
            local Scale = Library:GetScreenScale()
            local Bounds = Parent.AbsoluteSize
            local Pixels = math.max(2, math.floor(Size * Scale / 2 + 0.5) * 2)
            local Left = math.floor(Bounds.X + X * Scale - Pixels + 0.5)
            local Top = math.floor((Bounds.Y - Pixels) / 2 + 0.5)
            Glyph.Instance.AnchorPoint = Vector2.new(0, 0)
            Glyph.Instance.Size = UDim2.fromOffset(Pixels / Scale, Pixels / Scale)
            Glyph.Instance.Position = UDim2.fromOffset(
                Left / Scale, Top / Scale
            )
        end
        Library:Connect(Parent:GetPropertyChangedSignal("AbsoluteSize"), Refresh)
        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), Refresh)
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
        FitControlIcon(Glyph, Parent, X, 16)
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
            Pos = UDim2.fromOffset(10, RowY + 2),
            Size = UDim2.fromOffset(32, 32),
            Color = "Light", Round = 4, Z = 3
        })
        SetRest(Items.DockRow.Instance, "BackgroundTransparency", 1)
        Items.DockBar = MakeFrame({
            Parent = Window.Items.RailScroll.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 0, 0, RowY + 18),
            Size = UDim2.fromOffset(2, 0),
            Color = "Accent", Round = 1, Z = 4
        })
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
            UDim2.fromOffset(3, 15),
            UDim.new(0, 10),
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
            Position = UDim2.fromOffset(56, 62),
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
            Library:StampResting(Items.DockRow.Instance, "BackgroundTransparency", Tab.Active and 0 or 1)
            Items.DockRow:Tween({ BackgroundTransparency = Tab.Active and 0 or 1 })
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

            local LabelColor = Active and "Accent" or "DimText"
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
        local PillW = RowW - 8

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
            Pos = UDim2.fromOffset(8, 0),
            Size = UDim2.fromOffset(PillW, 34),
            Color = "Light",
            Round = 6,
            OutlineFree = true,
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
            Anchor = Vector2.new(0, 0.5), Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(2, 0), Color = "Accent", Round = 1, Z = 23
        })

        Items.Hit = MakeButton({
            Parent = Items.Pill.Instance,
            Z = 25
        })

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
            Size = UDim2.fromOffset(PageWidth, 34), Z = 22
        })
        Items.PageButton.Instance.LayoutOrder = ParentSub and #RootSub.Pages or 0
        if PageIcon then
            Items.PageIcon = MakeImage({
                Parent = Items.PageButton.Instance, Icon = PageIcon,
                Size = UDim2.fromOffset(16, 16), Color = "DimText", Z = 23
            })
            FitControlIcon(Items.PageIcon, Items.PageButton.Instance, -(PageWidth - 28), 16)
        end
        Items.PageLabel = MakeText({
            Parent = Items.PageButton.Instance, Text = PageName, TextSize = 14,
            Pos = UDim2.fromOffset(12 + PageIconWidth, 0), Size = UDim2.new(1, -24 - PageIconWidth, 1, 0),
            Align = PageIcon and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center, Truncate = true, Color = "DimText", Z = 23
        })
        Items.PageHit = MakeButton({ Parent = Items.PageButton.Instance, Z = 24 })
        function SubTab:SetPageVisual(Active)
            local Color = Active and SubTab.ActiveColor or "DimText"
            Items.PageLabel:ChangeItemTheme({ TextColor3 = Color })
            Items.PageLabel:Tween({ TextColor3 = Library.Theme[Color] })
            if Items.PageIcon then
                Items.PageIcon:ChangeItemTheme({ ImageColor3 = Color })
                Items.PageIcon:Tween({ ImageColor3 = Library.Theme[Color] })
            end
            SetRest(Items.PageButton.Instance, "BackgroundTransparency", 1)
        end
        Items.PageHit:Connect("Activated", function()
            RootSub.CurrentPage = SubTab
            SubTab:Select(true)
        end)

        function SubTab:SetVisual(Active, Instant)
            if Items.Pill.Stroke then
                local Alpha = Active and 0.8 or 1
                Library:StampResting(Items.Pill.Stroke.Instance, "Transparency", Alpha)
                Items.Pill.Stroke:Tween({ Transparency = Alpha }, Instant and TweenInfo.new(0) or nil)
            end
            Items.Bar:Tween({ Size = UDim2.fromOffset(2, Active and 16 or 0) }, Instant and TweenInfo.new(0) or nil)
            Library:StampResting(Items.Pill.Instance, "BackgroundTransparency", Active and 0 or 1)

            local Info = Instant and TweenInfo.new(0)
            or TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

            local LabelColor = Active and "Accent" or "DimText"
            Items.Label:ChangeItemTheme({ TextColor3 = LabelColor })
            Items.Label:Tween({ TextColor3 = Library.Theme[LabelColor] }, Info)

            Items.Icon:ChangeItemTheme({ ImageColor3 = StatusPreset and function()
                return StatusPreset.Color
            end or (Active and "Accent" or "DimIcon") })
            Items.Icon:Tween({
                ImageColor3 = StatusPreset and StatusPreset.Color or (Active and Library.Theme.Accent or Library.Theme.DimIcon)
            }, Info)

            Items.Pill:Tween({ BackgroundTransparency = Active and 0 or 1 }, Info)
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

    Library.Section = function(Self, Params)
        Params = Params or { }

        local SubTab = Self
        local Side = Params.Side or 1

        if Side == "Right" then Side = 2 end
        if Side == "Left" then Side = 1 end

        local Column = SubTab.Columns[Side] or SubTab.Columns[1]

        local Section = {
            Name = Params.Name or "Section",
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
            Color = "Section", GlassSurface = 0.08,
            Round = 5, OutlineFree = true, Z = 3
        })
        Library:Create("UIGradient", {
            Parent = Items.Surface.Instance, Rotation = 90,
            Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.96, 0.96, 0.98))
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
                UDim.new(0, math.max(2, math.floor(5 * Scale + 0.5)) / Scale)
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

        Section.Items = Items

        function Section:RefreshDividers()
            local Scale = Library:GetScreenScale()
            -- Keep one full screen pixel even at 85% Interface scale.
            local Thickness = math.max(1, math.floor(Scale + 0.5)) / Scale
            local LastVisible
            for Index = #Section.Rows, 1, -1 do
                if Section.Rows[Index].Visible ~= false then LastVisible = Index break end
            end
            for Index, Data in Section.Rows do
                local Divider = Data.Divider
                if Divider then
                    Divider.Instance.Visible = Data.Visible ~= false and Index ~= LastVisible
                    local Origin = Divider.Instance.Parent.AbsolutePosition
                    local Left = (math.floor(Origin.X + 15 * Scale + 0.5) - Origin.X) / Scale
                    local Top = (math.floor(Origin.Y + Data.Height * Scale + 0.5) - Origin.Y) / Scale - Thickness
                    Divider.Instance.Position = UDim2.fromOffset(Left, Top)
                    Divider.Instance.Size = UDim2.fromOffset(Section.Width - 30, Thickness)
                    -- Register the intended opacity for subsequent menu fades too.
                    SetRest(Divider.Instance, "BackgroundTransparency", 0.55)
                end
            end
        end

        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), function()
            Section:RefreshDividers()
        end)

        function Section:Reflow()
            local Y = 2
            local Visible = 0

            for _, Data in Section.Rows do
                local Shown = Data.Visible ~= false

                Data.Frame.Instance.Visible = Shown

                if not Shown then continue end

                Data.Y = Y
                Data.Frame.Instance.Position = UDim2.fromOffset(0, Y)
                Y += Data.Height
                Visible += 1
            end
            Section:RefreshDividers()

            local FrameHeight = Visible > 0 and (Y + 4) or 0

            Items.Frame.Instance.Size = UDim2.fromOffset(Section.Width, FrameHeight)
            Items.Holder.Instance.Visible = Visible > 0
            Section.Height = Visible > 0 and (28 + FrameHeight) or 0
            Items.Holder.Instance.Size = UDim2.fromOffset(Section.Width, math.max(Section.Height, 1))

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

        local Row = Section:AddRow(34, Toggle.Name)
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

        Items.Box = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -15, 0.5, 0),
            Size = UDim2.fromOffset(34, 20),
            Color = "Element",
            Round = 10,
            OutlineFree = true,
            Clip = true,
            Z = 5
        })

        Items.Circle = MakeFrame({
            Parent = Items.Box.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 2, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimText",
            Round = 20,
            Z = 6
        })


        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Size = UDim2.new(1, 0, 1, 0),
            Z = 8
        })

        Toggle.Items = Items

        local Pad, InnerW, KnobSize, LeftPos, RightPos, Small
        local function RefreshGeometry()
            -- Snap absolute edges, not just local offsets: rows may start between screen pixels.
            local Scale = Library:GetScreenScale()
            local function Even(Value) return math.max(2, math.floor(Value * Scale / 2 + 0.5) * 2) end
            local WidthPixels, HeightPixels = Even(34), Even(20)
            local PadPixels = math.max(1, math.floor(2 * Scale + 0.5))
            Pad = PadPixels / Scale
            local BoxW, BoxH = WidthPixels / Scale, HeightPixels / Scale
            local Bounds = Row.Instance.AbsoluteSize
            local Origin = Row.Instance.AbsolutePosition
            local Left = math.floor(Origin.X + Bounds.X - 15 * Scale - WidthPixels + 0.5) - Origin.X
            local Top = math.floor(Origin.Y + (Bounds.Y - HeightPixels) / 2 + 0.5) - Origin.Y
            if Items.Box.Stroke then Items.Box.Stroke.Instance.Thickness = 1 / Scale end
            Items.Box.Instance.AnchorPoint = Vector2.new(0, 0)
            Items.Box.Instance.Position = UDim2.fromOffset(Left / Scale, Top / Scale)
            local Corner = Items.Box.Instance:FindFirstChildOfClass("UICorner")
            if Corner then Corner.CornerRadius = UDim.new(0.5, 0) end
            KnobSize = (HeightPixels - PadPixels * 2) / Scale
            InnerW = (WidthPixels - PadPixels * 2) / Scale
            LeftPos = UDim2.new(0, Pad, 0.5, 0)
            RightPos = UDim2.new(1, -Pad, 0.5, 0)
            Small = UDim2.fromOffset(KnobSize, KnobSize)
            Items.Box.Instance.Size = UDim2.fromOffset(BoxW, BoxH)
            if Toggle.SetVisual then
                Toggle.Visual = nil
                Toggle.SetVisual(Toggle.Value, true)
            end
        end
        RefreshGeometry()
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshGeometry)
        Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsolutePosition"), RefreshGeometry)
        Items.Circle.Instance:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)

        function Toggle.SetVisual(State, Instant)
            State = State and true or false
            if Toggle.Visual == State then return end
            Toggle.Visual = State

            Toggle.Token += 1
            local Token = Toggle.Token

            if Toggle.GrowTween then
                pcall(function()
                    Toggle.GrowTween:Cancel()
                end)
            end

            if Toggle.SnapTween then
                pcall(function()
                    Toggle.SnapTween:Cancel()
                end)
            end

            Toggle.GrowTween = nil
            Toggle.SnapTween = nil

            local BoxColor = State and "AccentSoft" or "Element"
            local CircleKey = State and "Accent" or "Hover"
            local CircleColor = Library.Theme[CircleKey]
            local LabelColor = State and "Text" or "DimText"

            local StartAnchor = State and Vector2.new(0, 0.5) or Vector2.new(1, 0.5)
            local StartPos = State and LeftPos or RightPos
            local EndAnchor = State and Vector2.new(1, 0.5) or Vector2.new(0, 0.5)
            local EndPos = State and RightPos or LeftPos

            Items.Box:ChangeItemTheme({ BackgroundColor3 = BoxColor })
            Items.Label:ChangeItemTheme({ TextColor3 = LabelColor })
            Items.Circle:ChangeItemTheme({ BackgroundColor3 = CircleKey })

            if Instant then
                Items.Box.Instance.BackgroundColor3 = Library.Theme[BoxColor]
                Items.Label.Instance.TextColor3 = Library.Theme[LabelColor]
                Items.Circle.Instance.BackgroundColor3 = CircleColor
                Items.Circle.Instance.Size = Small
                Items.Circle.Instance.AnchorPoint = EndAnchor
                Items.Circle.Instance.Position = EndPos
                return
            end

            local Grow = TweenInfo.new(0.14, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
            local Snap = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            local Fade = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

            Library:Tween({ BackgroundColor3 = Library.Theme[BoxColor] }, Fade, Items.Box.Instance)
            Library:Tween({ TextColor3 = Library.Theme[LabelColor] }, Fade, Items.Label.Instance)
            Library:Tween({ BackgroundColor3 = CircleColor }, Fade, Items.Circle.Instance)

            Items.Circle.Instance.AnchorPoint = StartAnchor
            Items.Circle.Instance.Position = StartPos
            Toggle.GrowTween = Library:Tween({ Size = UDim2.fromOffset(InnerW, KnobSize) }, Grow, Items.Circle.Instance)

            Library:Delay(0.08, function()
                if Toggle.Token ~= Token then return end

                Items.Circle.Instance.AnchorPoint = EndAnchor
                Items.Circle.Instance.Position = EndPos
                Toggle.SnapTween = Library:Tween({ Size = Small }, Snap, Items.Circle.Instance)
            end)

            Library:Delay(0.3, function()
                if Toggle.Token ~= Token then return end
                if Items.Circle.Instance.Size == Small then return end

                Items.Circle.Instance.AnchorPoint = EndAnchor
                Items.Circle.Instance.Position = EndPos
                Items.Circle.Instance.Size = Small
            end)
        end

        Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshGeometry)

        function Toggle:Set(Bool)
            Toggle.Value = Bool and true or false

            if Toggle.Flag then
                Library:SetControlFlag(Toggle.Flag, Toggle.Value)
            end

            Toggle.SetVisual(Toggle.Value, false)
            for _, Badge in ipairs(Toggle.StatusIcons) do Badge:Refresh() end
            Library:RefreshKeybinds()
            Library:SafeCall(Toggle.Callback, Toggle.Value)
        end

        function Toggle:Get()
            return Toggle.Value
        end

        Items.Hit:Connect("MouseButton1Down", function()
            Toggle:Set(not Toggle.Value)
        end)

        Toggle.StatusIcons = { }
        Toggle.SlotX = -58

        local function TakeSlot(Width)
            local X = Toggle.SlotX
            Toggle.SlotX -= Width + 8
            Items.Label.Instance.Size = UDim2.fromOffset(Section.Width + Toggle.SlotX - 15, 20)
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

            FitControlIcon(Glyph, Row.Instance, X, 16)
            local Hit = MakeButton({
                Parent = Row.Instance,
                Anchor = Vector2.new(1, 0.5),
                Pos = UDim2.new(1, X + 2, 0.5, 0),
                Size = UDim2.fromOffset(22, 22),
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
                Width = EParams.Width or 220
            }

            local X = TakeSlot(20)
            local ExtraIcon, ExtraHit = SlotIcon(X, "settings")

            local Frame = MakeFrame({
                Parent = Library.UnusedHolder.Instance,
                Size = UDim2.fromOffset(Extra.Width, 38),
                Color = "Section",
                Round = 8,
                Z = 2
            })

            Frame.Instance.Visible = false

            MakeText({
                Parent = Frame.Instance,
                Text = Toggle.Name,
                TextSize = 12,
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
        Toggle.SetVisual(Toggle.Value, true)
        Library:SafeCall(Toggle.Callback, Toggle.Value)

        return setmetatable(Toggle, Library)
    end

    local SlideInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    local KnobColor = Color3.fromRGB(245, 245, 247)

    local function MakeKnob(Parent)
        local Knob = MakeFrame({
            Parent = Parent,
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(13, 13),
            Raw = KnobColor,
            Round = 20,
            Z = 7
        })

        MakeShadow(Knob.Instance, KnobColor, UDim2.fromOffset(0, 0), UDim.new(0, 5), 0.5)
        return Knob
    end

    local function BuildSliderRow(Section, Name, SearchName)
        local Row = Section:AddRow(44, SearchName or Name)
        local Width = Section.Width
        local TrackW = Width - 30
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = 14,
            Pos = UDim2.fromOffset(15, 3),
            Size = UDim2.fromOffset(Width - 120, 20),
            Color = "Text",
            Truncate = true,
            Z = 5
        })

        Items.Value = MakeText({
            Parent = Row.Instance,
            Text = "",
            TextSize = 14,
            Anchor = Vector2.new(1, 0),
            Pos = UDim2.new(1, -15, 0, 3),
            Size = UDim2.fromOffset(100, 20),
            Color = "DimText",
            Align = Enum.TextXAlignment.Right,
            Truncate = true,
            Z = 5
        })

        Items.Track = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 15, 0, 30),
            Size = UDim2.fromOffset(TrackW, 8),
            Color = "Element",
            Round = 20,
            Stroke = "Border", StrokeTransparency = 0.7,
            Z = 5
        })

        Items.Fill = MakeFrame({
            Parent = Items.Track.Instance,
            Size = UDim2.fromOffset(0, 8),
            Color = "Accent",
            Round = 20,
            Z = 6
        })



        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Pos = UDim2.fromOffset(9, 22),
            Size = UDim2.fromOffset(TrackW + 12, 22),
            Z = 8
        })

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
            Decimals = Params.Decimals or 1,
            Suffix = Params.Suffix or "",
            Flag = Params.Flag,
            Callback = Params.Callback or function() end,
            Value = 0,
            Sliding = false
        }

        local Items = BuildSliderRow(Section, Slider.Name)
        local TrackW = Items.TrackWidth

        Slider.Items = Items
        Items.Knob = MakeKnob(Items.Track.Instance)

        function Slider:Set(Value, Instant)
            local Clamped = math.clamp(Value, Slider.Min, Slider.Max)
            Slider.Value = Library:Round(Clamped, Slider.Decimals)

            if Slider.Flag then
                Library:SetControlFlag(Slider.Flag, Slider.Value)
            end

            local Span = Slider.Max - Slider.Min
            local Fraction = Span == 0 and 0 or (Slider.Value - Slider.Min) / Span
            local Info = Instant and TweenInfo.new(0) or SlideInfo

            Library:Tween({ Size = UDim2.fromOffset(Fraction * TrackW, 10) }, Info, Items.Fill.Instance)
            Library:Tween({ Position = UDim2.new(Fraction, 0, 0.5, 0) }, Info, Items.Knob.Instance)

            Items.Value.Instance.Text = tostring(Slider.Value) .. Slider.Suffix
            Library:SafeCall(Slider.Callback, Slider.Value)
        end

        function Slider:Get()
            return Slider.Value
        end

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
            Decimals = Params.Decimals or 1,
            Suffix = Params.Suffix or "",
            Flag = Params.Flag,
            Callback = Params.Callback or function() end,
            Value = { 0, 0 },
            Grabbing = nil
        }

        Slider.MinGap = Params.MinGap or Slider.Decimals
        Slider.Default = Slider.Default or { Slider.Min, Slider.Max }

        local Items = BuildSliderRow(Section, Slider.Name)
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

            MinValue = math.clamp(MinValue or Slider.Min, Slider.Min, Slider.Max)
            MaxValue = math.clamp(MaxValue or Slider.Max, Slider.Min, Slider.Max)

            MinValue = Library:Round(MinValue, Slider.Decimals)
            MaxValue = Library:Round(MaxValue, Slider.Decimals)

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
                Position = UDim2.fromOffset(MinF * TrackW, 0),
                Size = UDim2.fromOffset((MaxF - MinF) * TrackW, 10)
            }, Info, Items.Fill.Instance)

            Library:Tween({ Position = UDim2.new(MinF, 0, 0.5, 0) }, Info, Items.MinKnob.Instance)
            Library:Tween({ Position = UDim2.new(MaxF, 0, 0.5, 0) }, Info, Items.MaxKnob.Instance)

            local Text = tostring(MinValue) .. Slider.Suffix
            Text = Text .. " - " .. tostring(MaxValue) .. Slider.Suffix

            Items.Value.Instance.Text = Text
            Library:SafeCall(Slider.Callback, Slider.Value)
        end

        function Slider:Get()
            return Slider.Value
        end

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

        Slider:Set(Slider.Default[1], Slider.Default[2], true)

        if Slider.Flag then
            Library.SetFlags[Slider.Flag] = function(Value)
                Slider:Set(Value)
            end
        end

        return setmetatable(Slider, Library)
    end

    local function MakeFieldRow(Section, Name, SearchName, Flat)
        local RowHeight = 38
        -- Center between both dividers; reserve equal space above and below.
        local CenterY = RowHeight / 2
        local Row = Section:AddRow(RowHeight, SearchName or Name)
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Name,
            TextSize = 14,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(15, CenterY),
            Size = UDim2.fromOffset(math.floor(Section.Width * (Flat and 0.46 or 0.53)) - 15, 20),
            Color = "DimText",
            Truncate = true,
            Z = 5
        })

        Items.Box = MakeFrame({
            Parent = Row.Instance,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.fromOffset(math.floor(Section.Width * (Flat and 0.48 or 0.55)), CenterY),
            Size = UDim2.fromOffset(Section.Width - math.floor(Section.Width * (Flat and 0.48 or 0.55)) - 15, 24),
            Color = "Element", Alpha = Flat and 0.3 or 0,
            Round = 2,
            Stroke = "Border", StrokeTransparency = Flat and 0.94 or 0.55,
            Clip = true,
            Z = 5
        })

        if Flat then
            local function RefreshFieldGeometry()
                local Scale = Library:GetScreenScale()
                local Bounds = Row.Instance.AbsoluteSize
                local Gap = math.max(4, math.ceil(5 * Scale))
                local Height = math.max(2, math.min(math.floor(24 * Scale + 0.5), math.floor(Bounds.Y) - Gap * 2))
                local Left = math.floor(math.floor(Section.Width * 0.48) * Scale + 0.5)
                local Right = math.floor(Bounds.X - 15 * Scale + 0.5)
                local Top = math.floor((Bounds.Y - Height) / 2 + 0.5)
                Items.Box.Instance.AnchorPoint = Vector2.new(0, 0)
                Items.Box.Instance.Position = UDim2.fromOffset(Left / Scale, Top / Scale)
                Items.Box.Instance.Size = UDim2.fromOffset(math.max(2, Right - Left) / Scale, Height / Scale)
                Items.Label.Instance.Position = UDim2.fromOffset(15, (Top + Height / 2) / Scale)
            end
            Library:Connect(Row.Instance:GetPropertyChangedSignal("AbsoluteSize"), RefreshFieldGeometry)
            Library:Connect(Library.UIScale.Instance:GetPropertyChangedSignal("Scale"), RefreshFieldGeometry)
            RefreshFieldGeometry()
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

        local Items = MakeFieldRow(Section, Dropdown.Name, nil, true)

        Items.Selected = MakeText({
            Parent = Items.Box.Instance,
            Text = "None",
            TextSize = 15,
            Pos = UDim2.fromOffset(11, 0),
            Size = UDim2.new(1, -34, 1, 0),
            Color = "Text",
            Truncate = true,
            Z = 6
        })

        Items.Arrow = MakeImage({
            Parent = Items.Box.Instance,
            Icon = "chevron-down",
            Anchor = Vector2.new(0.5, 0.5),
            Pos = UDim2.new(1, -17, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            Color = "DimIcon",
            Z = 6
        })

        local function RefreshArrowGeometry()
            local Scale = Library:GetScreenScale()
            local Box = Items.Box.Instance
            local Size = Box.AbsoluteSize
            -- An even physical size and integer center keep the icon's edges on pixels.
            local Pixels = math.max(2, math.floor(16 * Scale / 2 + 0.5) * 2)
            local CenterX = math.floor(Size.X - 17 * Scale + 0.5)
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

        function Group:Reflow()
            local Available = math.max(1, self.Width - 30)
            local X, Y = 0, 5
            local Names = { }
            for _, Button in self.Buttons do
                local TextW = math.ceil(MeasureText(Button.Name, 13, 2000, UiFont).X)
                local Width = math.clamp(Button.RequestedWidth or (TextW + 36 + Button.StatusWidth), math.min(54, Available), Available)
                if X > 0 and X + Width > Available then X = 0; Y += 22 + self.Gap end
                Button.Items.Frame.Instance.Position = UDim2.fromOffset(15 + X, Y)
                Button.Items.Frame.Instance.Size = UDim2.fromOffset(Width, 22)
                X += Width + self.Gap
                table.insert(Names, Button.Name)
            end
            local Height = Y + 22 + 5
            self.Row.Instance.Size = UDim2.fromOffset(self.Width, Height)
            if self.Data then
                local Delta = Height - self.Data.Height
                self.Data.Height = Height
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

        local Items = MakeFieldRow(Section, Textbox.Name)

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

        local Row = Section:AddRow(32, Keybind.Name)
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Keybind.Name,
            TextSize = 15,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.fromOffset(Section.Width - 60, 20),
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

        Items.Hit = MakeButton({
            Parent = Row.Instance,
            Anchor = Vector2.new(1, 0.5),
            Pos = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(30, 26),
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
            Color = "Section",
            Round = 8,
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

        local Row = Section:AddRow(32, Colorpicker.Name)
        local Items = { Row = Row }

        Items.Label = MakeText({
            Parent = Row.Instance,
            Text = Colorpicker.Name,
            TextSize = 15,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.fromOffset(Section.Width - 60, 20),
            Color = "Text",
            Truncate = true,
            Z = 5
        })

        Items.Swatch = MakeSwatch(Row.Instance, -13, Colorpicker.Default, 5)
        Colorpicker.Items = Items

        local Picker = MakeColorPopup(function()
            return Items.Swatch.Halo.Instance
        end, Colorpicker.Name, Colorpicker.Default, Colorpicker.Transparency, function(Color, Alpha)
            Colorpicker.Color = Color
            Colorpicker.Transparency = Alpha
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

        local Row = Section:AddRow(24, Label.Name)

        Label.Items.Text = MakeText({
            Parent = Row.Instance,
            Text = Label.Name,
            TextSize = 15,
            Anchor = Vector2.new(0, 0.5),
            Pos = UDim2.new(0, 14, 0.5, 0),
            Size = UDim2.fromOffset(Section.Width - 28, 20),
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

        local Width = Section.Width - 28
        local TitleBounds = MeasureText(Paragraph.Title, 15, Width, UiFont)
        local BodyBounds = MeasureText(Paragraph.Content, 14, Width, UiFont)
        local Total = TitleBounds.Y + BodyBounds.Y + 16

        local Row = Section:AddRow(Total, Paragraph.Title .. " " .. Paragraph.Content)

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
            Round = 10,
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
            Round = 10,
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

        PresetDots[1].Ring.Instance.Thickness = 2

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
                UDim2.fromOffset(3, 15),
                UDim.new(0, 10),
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

    -- Assigned bindings remain visible; enabled functions receive an accent highlight.
    Library.Keybinds = function(Self, Params)
        Params = Params or { }
        local Width = math.max(180, tonumber(Params.Width) or 250)
        local HeaderHeight = 30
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
            Color = "Background", Round = 6, Clip = true, Z = 65, PreservePalette = true
        })
        Root.Instance.Active = false
        Root.Instance.Visible = false
        SetRest(Root.Instance, "BackgroundTransparency", 0.3)
        local Header = MakeFrame({
            Parent = Root.Instance, Size = UDim2.new(1, 0, 0, HeaderHeight),
            Color = "Section", Z = 66
        })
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
                Pos = UDim2.fromOffset(2, 0), TextSize = 11,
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
            Row.Key:ChangeItemTheme({ TextColor3 = "DimText" })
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

        local HeaderHeight = 27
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
        local RowHeight = 23
        local Owner = type(rawget(Self, "Tabs")) == "table" and Self or Library.Windows[1]
        if Owner then Visible = Visible and Owner.ShowArrayList ~= false end
        local Actions = { OwnerWindow = Owner, Visible = Visible }

        local Root = MakeFrame({
            Parent = Library.Holder.Instance,
            Pos = Position + UDim2.fromOffset(0, 6),
            PreservePalette = true,
            Size = Size,
            Z = 65
        })
        Root.Instance.Active = false

        local Header = MakeFrame({
            Parent = Root.Instance,
            Size = UDim2.new(1, 0, 0, HeaderHeight),
            Color = "Section",
            Z = 66
        })
        local Title = MakeText({
            Parent = Header.Instance,
            Text = tostring(Params.Name or Params.Title or "Actions list"),
            TextSize = 13,
            Size = UDim2.new(1, -12, 1, 0),
            Pos = UDim2.fromOffset(6, 0),
            Align = Enum.TextXAlignment.Center,
            Truncate = true,
            Z = 67
        })
        Title.Instance.Active = false

        local Body = MakeFrame({
            Parent = Root.Instance,
            Pos = UDim2.fromOffset(0, HeaderHeight),
            Size = UDim2.new(1, 0, 1, -HeaderHeight),
            Color = "Background",
            Clip = true,
            Z = 66
        })
        Body.Instance.Active = false
        SetRest(Body.Instance, "BackgroundTransparency", 0.4)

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
            local TextColor = Status == "warn" and Color3.fromRGB(190, 119, 55)
                or Status == "error" and Color3.fromRGB(180, 74, 74)
                or Color3.fromRGB(215, 215, 220)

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
                    return TextColor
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
                warn("[Nemesis] action " .. tostring(Name) .. ": " .. tostring(Traceback))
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
            Size = UDim2.fromOffset(0, 32),
            Color = "Section",
            Round = 8,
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
            Padding = UDim.new(0, 10)
        })

        local function NextOrder()
            Order += 1
            return Order
        end

        Items.Icon = MakeImage({
            Parent = Items.Bar.Instance,
            Icon = Icon,
            Size = UDim2.fromOffset(20, 20),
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
            Items.Bar:FadeDescendants(Bool)
        end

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
        local RestorePalette = Decoded.__style == Library.StyleVersion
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
                Name = Window.Name, ShowKeybinds = Window.ShowKeybinds, ShowArrayList = Window.ShowArrayList, BlurEnabled = Window.BlurEnabled,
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
                or Saved.ShowArrayList ~= Window.ShowArrayList or (Saved.BlurEnabled == true) ~= Window.BlurEnabled or Saved.X ~= Pos.X.Offset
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
                        Window:SetBlur(Saved.BlurEnabled == true, true)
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
        local Ok, Failure = pcall(self.TickAutoSave, self, 0.5, true)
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
                Surface = Color3.fromRGB(10, 11, 13),
                Header = Color3.fromRGB(14, 15, 18),
                Field = Color3.fromRGB(13, 14, 17),
                Border = Color3.fromRGB(42, 45, 51),
                Text = Color3.fromRGB(218, 222, 228),
                Muted = Color3.fromRGB(126, 133, 144),
                Dim = Color3.fromRGB(103, 110, 122),
                Link = Color3.fromRGB(142, 172, 222),
                Info = Color3.fromRGB(147, 166, 190),
                Button = Color3.fromRGB(23, 25, 29),
                Hover = Color3.fromRGB(32, 35, 40),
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
                Text = "KeySystem", BackgroundTransparency = 1, Font = Enum.Font.Code,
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
                Text = 'Get a key on <font color="#8EACDE">Discord</font>, then paste it below.', RichText = true,
                BackgroundTransparency = 1, Font = Enum.Font.Code,
                TextSize = 12, TextColor3 = palette.Muted, TextXAlignment = Enum.TextXAlignment.Left,
                Position = UDim2.fromOffset(24, 51), Size = UDim2.fromOffset(400, 20), ZIndex = 3
            }, card)
            Make("TextLabel", {
                Text = "ACCESS KEY", BackgroundTransparency = 1, Font = Enum.Font.Code,
                TextSize = 10, TextColor3 = palette.Dim, TextXAlignment = Enum.TextXAlignment.Left,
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
                Font = Enum.Font.Code, TextSize = 14, TextColor3 = palette.Text,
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
                    return textService:GetTextSize(text, 14, Enum.Font.Code, Vector2.new(100000, 38))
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
                    Name = name, Text = label, Font = Enum.Font.Code, TextSize = 12,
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
                Name = "Status", Text = "awaiting access key_", BackgroundTransparency = 1, Font = Enum.Font.Code,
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
        local CursorReady, CursorError = Actions:Run("cursor.init", function()
            Library:PrepareCursor()
        end, 8)
        if not CursorReady then
            Library.CursorSupport.Ready = false
            Library.CursorSupport:Release()
            Library.CursorSupport.LastError = tostring(CursorError)
            Actions:Fail("cursor.init: " .. tostring(CursorError), 15)
            Actions:SetTitle("halt @ cursor.init")
        end
        RunService.RenderStepped:Wait()
        local Session = { Authorized = true, Auth = AuthContext, Actions = Actions,
            Backdrop = BootBackdrop, Completed = false, CursorReady = CursorReady,
            CursorError = CursorError }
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
        Session.Completed = true
        Session.Actions:SetTitle("Actions list")
        Session.Backdrop:Hide()
        if Session.Actions.OwnerWindow then Session.Actions:SetVisible(Session.Actions.OwnerWindow.ShowArrayList) end
        return true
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
