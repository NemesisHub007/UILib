-- Local client gate and disclosed login reporting.
local AuthConfig = {
    Key = "99debc2ef4573e96ec2ffe9ee8dfd6cd376fbf6f1a694eccf116027ab1ca84c5",
    GetKeyUrl = "https://discord.gg/dEMupkH3u",
    WebhookUrl = "https://discord.com/api/webhooks/1444786918251434055/qk0HbYdyRvWAdyFUkW30TApyPztdulJPDaNOnX7lIm6MmyZ9Xrm7sG0NpX0yHHEic49t",
    MaxAttempts = 3,
    LockSeconds = 60,
    SuccessHold = 0.7,
    AuthSessionFile = "Nemesis/authorization_session.json",
    SessionFile = "Nemesis/access_session.json"
}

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
    local function TryMount(getter)
        if type(getter) ~= "function" then return false end
        return pcall(function()
            local container = assert(getter(), "gui.container_missing")
            gui.Parent = container
            assert(gui.Parent == container, "gui.mount_failed")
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
    if type(env.Nemesis) == "table" and type(env.Nemesis.Unload) == "function" then
        pcall(function() env.Nemesis:Unload() end)
    end
    if type(env.NemesisAuthState) ~= "table" then env.NemesisAuthState = {} end
    local userKey = tostring(player.UserId)
    if type(env.NemesisAuthState[userKey]) ~= "table" then env.NemesisAuthState[userKey] = {} end
    local policy = CreateAuthPolicy(config, env.NemesisAuthState[userKey], os.time)
    local context = { Connections = {}, Authorized = false, Closed = false, Policy = policy }
    local function Connect(signal, fn)
        context.Connections[#context.Connections + 1] = signal:Connect(fn)
    end
    local function Make(class, properties, parent)
        local object = Instance.new(class)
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
    function context:Destroy()
        if self.Closed then return end
        self.Closed = true
        for _, connection in ipairs(self.Connections) do connection:Disconnect() end
        table.clear(self.Connections)
        gui:Destroy()
        if env.NemesisAuthGate == self then env.NemesisAuthGate = nil end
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
    if not context or not context.Authorized or context.LoginReported then return false end
    local player = game:GetService("Players").LocalPlayer
    if not player then return false end
    local env = type(getgenv) == "function" and getgenv() or _G
    if HasReportedClient(AuthConfig, env, player) then return false end
    local url = tostring(AuthConfig.WebhookUrl or "")
    if not string.match(url, "^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") then return false end
    context.LoginReported = true -- One attempt per new client, including failures.
    context.LoginReportStatus = "pending"
    SaveReportedClient(context, AuthConfig, player)
    task.spawn(function()
        local ok = pcall(function()
            local httpService = game:GetService("HttpService")
            local requestFunction = (type(request) == "function" and request)
                or (type(http_request) == "function" and http_request)
                or (type(http) == "table" and type(http.request) == "function" and http.request)
                or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
            local function Send(options)
                if requestFunction then return requestFunction(options) end
                return httpService:RequestAsync(options)
            end
            local function GetBody(targetUrl)
                local success, response = pcall(Send, { Url = targetUrl, Method = "GET", Timeout = 8 })
                local code = success and type(response) == "table" and tonumber(response.StatusCode)
                if code and code >= 200 and code < 300 and type(response.Body) == "string" then return response.Body end
            end
            local ip, region = "Unknown", "Unknown"
            local body = GetBody("https://api.ipify.org")
            if body then
                body = string.gsub(body, "^%s*(.-)%s*$", "%1")
                local valid = #body <= 45 and string.match(body, "^[%x:%.]+$")
                if valid and string.find(body, ":", 1, true) then
                    ip = body
                elseif valid and string.match(body, "^%d+%.%d+%.%d+%.%d+$") then
                    local parts, legal = 0, true
                    for number in string.gmatch(body, "%d+") do
                        parts += 1
                        if tonumber(number) > 255 then legal = false end
                    end
                    if legal and parts == 4 then ip = body end
                end
            end
            if ip ~= "Unknown" then
                local geoBody = GetBody("https://ipwho.is/" .. httpService:UrlEncode(ip))
                if geoBody then
                    local parsed, geo = pcall(httpService.JSONDecode, httpService, geoBody)
                    if parsed and type(geo) == "table" and geo.success == true then
                        local countryName = type(geo.country) == "string" and geo.country or ""
                        local regionName = type(geo.region) == "string" and geo.region or ""
                        local names = {}
                        if countryName ~= "" then names[#names + 1] = countryName end
                        if regionName ~= "" then names[#names + 1] = regionName end
                        if #names > 0 then region = table.concat(names, " / ") end
                    end
                end
            end
            local executor, version = "Unknown", "Unknown"
            if type(identifyexecutor) == "function" then
                local identified, name, build = pcall(identifyexecutor)
                if identified then
                    executor = name ~= nil and tostring(name) or executor
                    version = build ~= nil and tostring(build) or version
                end
            end
            local function Value(value)
                local text = tostring(value == nil and "Unknown" or value)
                text = string.gsub(text, "%c", " ")
                if text == "" then text = "Unknown" end
                if string.find(text, AuthConfig.Key, 1, true) then return "[redacted]" end
                return string.sub(text, 1, 250)
            end
            local fields = {
                { name = "Username", value = Value(player.Name), inline = true },
                { name = "DisplayName", value = Value(player.DisplayName), inline = true },
                { name = "UserId", value = Value(player.UserId), inline = true },
                { name = "AccountAgeDays", value = Value(player.AccountAge), inline = true },
                { name = "Executor", value = Value(executor), inline = true },
                { name = "ExecutorVersion", value = Value(version), inline = true },
                { name = "PlaceId", value = Value(game.PlaceId), inline = true },
                { name = "UniverseId", value = Value(game.GameId), inline = true },
                { name = "ServerJobId", value = Value(game.JobId), inline = false },
                { name = "IP", value = Value(ip), inline = true },
                { name = "Region", value = Value(region), inline = true },
                { name = "HWID", value = Value(context.DeviceHwid), inline = false }
            }
            local payload = {
                allowed_mentions = { parse = {} },
                embeds = {{ title = "Nemesis | Successful Login", color = 11773439,
                    timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ", os.time()), fields = fields }}
            }
            local options = { Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
                Body = httpService:JSONEncode(payload) }
            local response = Send(options)
            local status = type(response) == "table" and tonumber(response.StatusCode)
            assert(status and status >= 200 and status < 300, "login.report_failed")
        end)
        context.LoginReportStatus = ok and "sent" or "failed"
        if not ok then warn("[Nemesis] login.report_failed") end
    end)
    return true
end

local AuthContext = Authenticate(AuthConfig)
if not AuthContext then return { Error = "auth.cancelled" } end
ReportSuccessfulLogin(AuthContext)

local function LoadUILibrary()
-- Load the UI library only after authentication succeeds.
local LibraryUrl = "https://raw.githubusercontent.com/NemesisHub007/UILib/refs/heads/main/Library.lua"

local HttpRequest = (type(request) == "function" and request)
    or (type(http_request) == "function" and http_request)
    or (type(http) == "table" and type(http.request) == "function" and http.request)
    or (type(syn) == "table" and type(syn.request) == "function" and syn.request)

local Source
if HttpRequest then
    local Ok, Response = pcall(HttpRequest, { Url = LibraryUrl, Method = "GET" })
    if Ok and type(Response) == "table" and Response.StatusCode == 200 and type(Response.Body) == "string" then
        Source = Response.Body
    end
end

if not Source then
    local Ok, Result = pcall(function()
        return game:HttpGet(LibraryUrl)
    end)
    assert(Ok, "http.fail: " .. tostring(Result))
    Source = Result
end

assert(type(Source) == "string" and #Source > 0, "empty_src")
assert(type(loadstring) == "function", "no_loadstring")
local Chunk, CompileError = loadstring(Source, "@Nemesis/Library.lua")
assert(Chunk, CompileError)
local Library = Chunk()
assert(type(Library) == "table", "library.invalid")
assert(type(Library.ActionsList) == "function", "library.actions_missing")
assert(Library.StatusIconVersion == 1, "library.status_icons_update_required")


return Library
end

local Loaded, Library = pcall(LoadUILibrary)
if not Loaded then
    AuthContext:Destroy()
    warn("[Nemesis] library.load: " .. tostring(Library))
    return { Error = "library.load_failed" }
end

-- 2. Show the Actions list before constructing the main menu.
local ActionsOk, Actions = pcall(function()
return Library:ActionsList({
    Name = "Actions list",
    Width = 220,
    Height = 240,
    Duration = 8,
    FadeDuration = 0.75,
    MaxItems = 10,
    Visible = false,
    Position = UDim2.fromScale(0.5, 0.5)
})
end)
if not ActionsOk then
    AuthContext:Destroy()
    if type(Library.Unload) == "function" then pcall(Library.Unload, Library) end
    warn("[Nemesis] actions.init: " .. tostring(Actions))
    return { Error = "actions.init_failed" }
end
Actions.Instance.AnchorPoint = Vector2.new(0.5, 0.5)
AuthContext:Finish()
Actions:SetVisible(true)

if type(Actions.Request) ~= "function" then
    local Message = "lib.update_required"
    Actions:Fail(Message, 15)
    return { Library = Library, Actions = Actions, Error = Message }
end

local StopOnCriticalFailure = true
local StepPause = 0.3
local StepDuration = 8
local BootState = {
    Errors = { },
    CriticalFailed = false,
    Aborted = false,
    Complete = false
}

local CloneRef = type(cloneref) == "function" and cloneref or function(Object)
    return Object
end
local RunService = CloneRef(game:GetService("RunService"))
local Players = CloneRef(game:GetService("Players"))
local ReplicatedStorage = CloneRef(game:GetService("ReplicatedStorage"))
local Workspace = CloneRef(game:GetService("Workspace"))

local BootBackdrop = { Closed = false }
BootBackdrop.Gui = Instance.new("ScreenGui")
BootBackdrop.Gui.Name = "NemesisBootBackdrop"
BootBackdrop.Gui.IgnoreGuiInset = true
BootBackdrop.Gui.ResetOnSpawn = false
BootBackdrop.Gui.DisplayOrder = -1
BootBackdrop.Gui.Parent = Library.Holder.Instance.Parent
BootBackdrop.Panel = Instance.new("Frame")
BootBackdrop.Panel.Size = UDim2.fromScale(1, 1)
BootBackdrop.Panel.BackgroundColor3 = Color3.new(0, 0, 0)
BootBackdrop.Panel.BackgroundTransparency = 0.65
BootBackdrop.Panel.BorderSizePixel = 0
BootBackdrop.Panel.Active = false
BootBackdrop.Panel.Parent = BootBackdrop.Gui

function BootBackdrop:Destroy()
    if self.Closed then return end
    self.Closed = true
    if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
    if self.Tween then pcall(function() self.Tween:Cancel() end) end
    self.Gui:Destroy()
end

function BootBackdrop:Hide()
    if self.Closed or self.Tween then return end
    self.Tween = Library:Tween({ BackgroundTransparency = 1 },
        TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), self.Panel)
    self.Connection = self.Tween.Completed:Connect(function() self:Destroy() end)
end

Library.Holder.Instance.Destroying:Connect(function() BootBackdrop:Destroy() end)

local function BootAlive()
    return not BootState.Destroyed
        and Library.Holder and Library.Holder.Instance and Library.Holder.Instance.Parent ~= nil
        and Actions and Actions.Instance and Actions.Instance.Parent ~= nil
end

local HookInitializers = { }
local ModuleInitializers = { }

-- ==================== HIT TEXT ABOVE SCP ====================
-- Native GUI uses viewport coordinates because Holder.IgnoreGuiInset is true.
local HitIndicator = {
    Enabled = true,
    Text = "Hit!",
    Color = Color3.fromRGB(255, 70, 70),
    MissText = "Miss",
    MissColor = Color3.fromRGB(245, 178, 78),
    Duration = 0.85,
    HoldTime = 0.15,
    Rise = 36,
    MaxActive = 32,
}
local ActiveHitTexts = {}
local HitConnection
local HitLayer

local function FadeProgress(age, duration)
    local hold = math.min(HitIndicator.HoldTime, duration * 0.4)
    local alpha = math.clamp((age - hold) / math.max(0.001, duration - hold), 0, 1)
    return alpha * alpha * (3 - 2 * alpha)
end

local function EnsureHitLayer()
    if HitLayer and HitLayer.Parent then return end
    HitLayer = Instance.new("Frame")
    HitLayer.Name = "NemesisHitEffects"
    HitLayer.Size = UDim2.fromScale(1, 1)
    HitLayer.BackgroundTransparency = 1
    HitLayer.Active = false
    HitLayer.ZIndex = 100
    HitLayer.Parent = Library.Holder.Instance


end

local function RemoveHit(index)
    ActiveHitTexts[index].Label:Destroy()
    table.remove(ActiveHitTexts, index)
end

function HitIndicator:Clear()
    for i = #ActiveHitTexts, 1, -1 do RemoveHit(i) end
    if HitConnection then HitConnection:Disconnect(); HitConnection = nil end
end

local function ShowHitIndicator(targetPart, text, color)
    if not HitIndicator.Enabled or not BootAlive() or not targetPart or not targetPart.Parent then return end
    EnsureHitLayer()
    while #ActiveHitTexts >= math.max(1, HitIndicator.MaxActive) do RemoveHit(1) end
    local character = targetPart:FindFirstAncestorOfClass("Model")
    local head = character and character:FindFirstChild("Head")
    local anchor = head and head:IsA("BasePart") and head or targetPart
    local label = Instance.new("TextLabel")
    label.Name = "SCPHit"
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Size = UDim2.fromOffset(140, 28)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextSize = 20
    label.Text = text or HitIndicator.Text
    label.TextColor3 = color or HitIndicator.Color
    label.TextTransparency = 0
    label.TextStrokeTransparency = 0.25
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.ZIndex = 101
    label.Visible = false
    label.Parent = HitLayer
    local now = os.clock()
    ActiveHitTexts[#ActiveHitTexts + 1] = { Label = label, Anchor = anchor, Started = now }

end

local function UpdateHitEffects()
    if not BootAlive() or not HitIndicator.Enabled then HitIndicator:Clear(); return end
    local now = os.clock()
    local camera = Workspace.CurrentCamera
    local duration = math.max(0.01, HitIndicator.Duration)
    for i = #ActiveHitTexts, 1, -1 do
        local hit = ActiveHitTexts[i]
        local age = now - hit.Started
        if age >= duration or not hit.Anchor.Parent then
            RemoveHit(i)
        else
            local visible = false
            if camera then
                local point, onScreen = camera:WorldToViewportPoint(
                    hit.Anchor.Position + Vector3.new(0, hit.Anchor.Size.Y * 0.5 + 1, 0))
                visible = onScreen and point.Z > 0
                hit.Label.Position = UDim2.fromOffset(point.X,
                    point.Y - HitIndicator.Rise * math.clamp(age / duration, 0, 1))
            end
            hit.Label.Visible = visible
            local fade = FadeProgress(age, duration)
            hit.Label.TextTransparency = fade
            hit.Label.TextStrokeTransparency = 0.25 + 0.75 * fade
        end
    end
    if #ActiveHitTexts == 0 and HitConnection then
        HitConnection:Disconnect()
        HitConnection = nil
    end
end

local function DisplayShotHit(targetPart, text, color)
    -- Display immediately; tracer travel is a separate visual animation.
    ShowHitIndicator(targetPart, text, color)
    if #ActiveHitTexts == 0 then return end
    UpdateHitEffects()
    if not HitConnection and #ActiveHitTexts > 0 then
        HitConnection = RunService.RenderStepped:Connect(UpdateHitEffects)
    end
end

-- ==================== 3D TRACER MODULE ====================
local Tracer = {
    Enabled = true,
    Speed = 200,
    Thickness = 0.05,
    Color = Color3.new(1, 1, 1),
    FadeTime = 0.12,
    MinTravelTime = 0.14,
    MaxTravelTime = 0.32,
    MaxDistance = math.huge,
    GravityMultiplier = 0.0,
    MaxActive = 8,
}

local TracerActive = {}
local TracerConnection
local TracerFolder

local function TracerOpacity(sequence, fade)
    local keys = {}
    for _, key in ipairs(sequence.Keypoints) do
        keys[#keys + 1] = NumberSequenceKeypoint.new(
            key.Time, key.Value + (1 - key.Value) * fade
        )
    end
    return NumberSequence.new(keys)
end

local CoreOpacity = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0.36),
    NumberSequenceKeypoint.new(0.25, 0.22),
    NumberSequenceKeypoint.new(0.85, 0.10),
    NumberSequenceKeypoint.new(1, 0.18),
})
local EdgeOpacity = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0.94),
    NumberSequenceKeypoint.new(0.55, 0.88),
    NumberSequenceKeypoint.new(1, 0.86),
})

local function TracerFrame(position, tangent)
    if tangent.Magnitude < 0.001 then
        tangent = Vector3.new(0, 0, -1)
    end
    local right = tangent.Unit
    local reference = math.abs(right.Y) > 0.99 and Vector3.zAxis or Vector3.yAxis
    local back = right:Cross(reference).Unit
    return CFrame.fromMatrix(position, right, back:Cross(right), back)
end

local function RemoveTracer(index)
    TracerActive[index].Holder:Destroy()
    table.remove(TracerActive, index)
end

local function UpdateWorldTracers()
    local now = os.clock()
    for i = #TracerActive, 1, -1 do
        local shot = TracerActive[i]
        local age = now - shot.Started
        if not BootAlive() or not Tracer.Enabled or not shot.Holder.Parent or age >= shot.Duration + shot.FadeTime then
            RemoveTracer(i)
        else
            local t = math.min(age, shot.Duration)
            local head = shot.Origin + shot.Velocity * t + shot.Gravity * (0.5 * t * t)
            
            -- Reached the target.
            if age >= shot.Duration then 
                head = shot.Target 
                
                -- Fade out.
                local fade = math.clamp((age - shot.Duration) / shot.FadeTime, 0, 1)
                fade = fade * fade * (3 - 2 * fade)
                shot.Core.Transparency = TracerOpacity(CoreOpacity, fade)
                shot.Edge.Transparency = TracerOpacity(EdgeOpacity, fade)
            end
            
            local initial = shot.Velocity * (t / 3)
            local final = (shot.Velocity + shot.Gravity * t) * (t / 3)
            shot.Tail.CFrame = TracerFrame(shot.Origin, initial)
            shot.Head.CFrame = TracerFrame(head, final)
            shot.Core.CurveSize0 = initial.Magnitude
            shot.Core.CurveSize1 = final.Magnitude
            shot.Edge.CurveSize0 = initial.Magnitude
            shot.Edge.CurveSize1 = final.Magnitude

            local width = shot.Width
            local camera = Workspace.CurrentCamera
            if camera then
                local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) * 0.5))
                local distance = (camera.CFrame.Position - (shot.Origin + head) * 0.5).Magnitude
                width = math.max(width, math.min(0.40, distance / math.max(focal, 1) * 1.5))
            end
            shot.Core.Width0 = width * 0.85
            shot.Core.Width1 = width
            shot.Edge.Width0 = width * 1.35
            shot.Edge.Width1 = width * 1.6
        end
    end
    if #TracerActive == 0 then
        if TracerConnection then TracerConnection:Disconnect() end
        TracerConnection = nil
        if TracerFolder then TracerFolder:Destroy(); TracerFolder = nil end
    end
end

function Tracer:Clear()
    for i = #TracerActive, 1, -1 do RemoveTracer(i) end
    if TracerConnection then TracerConnection:Disconnect(); TracerConnection = nil end
    if TracerFolder then TracerFolder:Destroy(); TracerFolder = nil end
end

local function TracerFinite(v)
    return typeof(v) == "Vector3"
        and v.X == v.X and v.Y == v.Y and v.Z == v.Z
        and math.abs(v.X) < 1e7 and math.abs(v.Y) < 1e7 and math.abs(v.Z) < 1e7
end

local function SpawnWorldTracer(startPos, endPos, targetPart)
    if not BootAlive() or not TracerFinite(startPos) or not TracerFinite(endPos) then return end
    DisplayShotHit(targetPart)
    if not Tracer.Enabled then return end
    local delta = endPos - startPos
    local distance = delta.Magnitude
    if distance < 0.1 then return end
    local maxDistance = math.max(0.1, Tracer.MaxDistance)
    if distance > maxDistance then
        endPos = startPos + delta.Unit * maxDistance
        delta = endPos - startPos
        distance = maxDistance
    end

    while #TracerActive >= math.max(1, math.floor(Tracer.MaxActive)) do RemoveTracer(1) end
    if not TracerFolder or not TracerFolder.Parent then
        TracerFolder = Instance.new("Folder")
        TracerFolder.Name = "NemesisFilamentTracers"
        TracerFolder.Parent = Workspace
    end

    local holder = Instance.new("Part")
    holder.Name = "WhiteFilament"
    holder.Size = Vector3.new(0.02, 0.02, 0.02)
    holder.CFrame = CFrame.identity
    holder.Transparency = 1
    holder.Anchored = true
    holder.CanCollide = false
    holder.CanTouch = false
    holder.CanQuery = false
    holder.CastShadow = false

    local tail = Instance.new("Attachment")
    tail.Name = "Tail"
    tail.Position = startPos
    tail.Parent = holder
    local head = Instance.new("Attachment")
    head.Name = "Bullet"
    head.Position = startPos
    head.Parent = holder

    local core = Instance.new("Beam")
    core.Name = "SilkCore"
    core.Attachment0 = tail
    core.Attachment1 = head
    core.FaceCamera = true
    core.Color = ColorSequence.new(Tracer.Color)
    core.Width0 = Tracer.Thickness * 0.85
    core.Width1 = Tracer.Thickness
    core.LightEmission = 0
    core.LightInfluence = 0
    core.Segments = 40
    core.Transparency = CoreOpacity
    core.Parent = holder

    local edge = core:Clone()
    edge.Name = "SilkEdge"
    edge.Width0 = Tracer.Thickness * 1.35
    edge.Width1 = Tracer.Thickness * 1.6
    edge.Transparency = EdgeOpacity
    edge.Parent = holder

    -- Keep the flight readable on short shots while bounding distant-shot lifetime.
    local duration = math.clamp(distance / math.max(1, Tracer.Speed), Tracer.MinTravelTime, Tracer.MaxTravelTime)
    local gravity = Vector3.new(0, -Workspace.Gravity * Tracer.GravityMultiplier, 0)
    
    TracerActive[#TracerActive + 1] = {
        Holder = holder, Tail = tail, Head = head, Core = core, Edge = edge,
        Origin = startPos, Target = endPos,
        Velocity = delta / duration - gravity * (0.5 * duration),
        Gravity = gravity, Duration = duration, Started = os.clock(),
        Width = math.max(0.001, Tracer.Thickness),
        FadeTime = math.max(0.001, Tracer.FadeTime),

    }
    holder.Parent = TracerFolder
    if not TracerConnection then
        TracerConnection = RunService.Heartbeat:Connect(UpdateWorldTracers)
    end
end
-- ============================================================

-- Unload/re-run also removes outstanding effects and their frame connections.
Library.Holder.Instance.Destroying:Connect(function()
    BootState.Destroyed = true
    HitIndicator:Clear()
    Tracer:Clear()
end)

-- ==================== AUTO SHOOT MODULE ====================
local AutoShoot = {
    Enabled = false,
    TargetPartName = "BestLimb",
    MaxDistance = math.huge,
    Interval = 0.05,
    
    CurrentWeapon = nil,
    Firerate = 0.1,
    HitChance = 100,
    Humanizer = true,

    LastShotTime = 0,
    LastAttemptTime = 0,
    
    SelectedTargetName = nil, -- nil = random SCP
    TargetMode = "All",
    TargetDropdown = nil,
    Thread = nil,
    GunShot = nil,
    Hooked = false,

    Hits = 0,
}

local function RecordShotVisual(origin, target)
    AutoShoot.PendingVisual = {
        Origin = origin, Position = target.position, Part = target.part, Created = os.clock(),
        HitType = target.part.Name == "Head" and "Headshot" or "Bodyshot"
    }
end

local function ConfirmShotVisual()
    -- One replicated increase confirms the latest pending shot, not every attempted shot.
    local pending = AutoShoot.PendingVisual
    AutoShoot.PendingVisual = nil
    if not pending or not AutoShoot.Enabled or not BootAlive()
        or os.clock() - pending.Created > 2 then return end
    AutoShoot.Hits += 1
    AutoShoot.LastHitType = pending.HitType
    if pending.Origin then
        SpawnWorldTracer(pending.Origin, pending.Position, pending.Part)
    else
        DisplayShotHit(pending.Part)
    end
end

-- Log the replicated total from leaderstats; never infer damage from shots.
local DamageWatcher = { Active = false, PlayerConnections = {}, StatConnections = {} }

local function DisconnectDamageConnections(connections)
    for _, connection in ipairs(connections) do connection:Disconnect() end
    table.clear(connections)
end

local function StopDamageWatcher()
    DamageWatcher.Active = false
    AutoShoot.PendingVisual = nil
    DisconnectDamageConnections(DamageWatcher.PlayerConnections)
    DisconnectDamageConnections(DamageWatcher.StatConnections)
    if DamageWatcher.ValueConnection then DamageWatcher.ValueConnection:Disconnect() end
    DamageWatcher.ValueConnection = nil
    DamageWatcher.ValueObject = nil
    DamageWatcher.LastValue = nil
    DamageWatcher.Waiting = false
end

local function BindDamageValue(stats)
    AutoShoot.PendingVisual = nil
    if DamageWatcher.ValueConnection then DamageWatcher.ValueConnection:Disconnect() end
    DamageWatcher.ValueConnection = nil
    DamageWatcher.ValueObject = nil
    DamageWatcher.LastValue = nil
    local damage = stats and stats:FindFirstChild("Damage")
    if not damage or not damage:IsA("ValueBase") then
        if not DamageWatcher.Waiting and BootAlive() then
            Actions:Warn("Damage: waiting for leaderstats.Damage", StepDuration)
        end
        DamageWatcher.Waiting = true
        return
    end
    DamageWatcher.Waiting = false
    DamageWatcher.ValueObject = damage
    local function ReportDamage()
        if not DamageWatcher.Active or not AutoShoot.Enabled or not BootAlive() then return end
        local value = damage.Value
        if value == DamageWatcher.LastValue then return end
        local previous = tonumber(DamageWatcher.LastValue)
        DamageWatcher.LastValue = value
        local current = tonumber(value)
        if current and previous and current > previous then
            ConfirmShotVisual()
        else
            AutoShoot.PendingVisual = nil
        end
        Actions:Step("Damage: " .. tostring(value), true, StepDuration)
    end
    DamageWatcher.ValueConnection = damage:GetPropertyChangedSignal("Value"):Connect(ReportDamage)
    ReportDamage()
end

local function BindLeaderstats()
    DisconnectDamageConnections(DamageWatcher.StatConnections)
    local player = Players.LocalPlayer
    local stats = player and player:FindFirstChild("leaderstats")
    if stats then
        local function OnChildChanged(child)
            if child.Name == "Damage" and DamageWatcher.Active then BindDamageValue(stats) end
        end
        table.insert(DamageWatcher.StatConnections, stats.ChildAdded:Connect(OnChildChanged))
        table.insert(DamageWatcher.StatConnections, stats.ChildRemoved:Connect(OnChildChanged))
    end
    BindDamageValue(stats)
end

local function StartDamageWatcher()
    if DamageWatcher.Active or not AutoShoot.Enabled or not BootAlive() then return end
    local player = Players.LocalPlayer
    if not player then return end
    DamageWatcher.Active = true
    local function OnPlayerChildChanged(child)
        if child.Name == "leaderstats" and DamageWatcher.Active then BindLeaderstats() end
    end
    table.insert(DamageWatcher.PlayerConnections, player.ChildAdded:Connect(OnPlayerChildChanged))
    table.insert(DamageWatcher.PlayerConnections, player.ChildRemoved:Connect(OnPlayerChildChanged))
    BindLeaderstats()
end

Library.Holder.Instance.Destroying:Connect(StopDamageWatcher)

local function GetGunShot()
    if AutoShoot.GunShot and AutoShoot.GunShot.Parent then return AutoShoot.GunShot end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local gun = events and events:FindFirstChild("GunShot")
    if gun and not gun:IsA("RemoteEvent") then gun = nil end
    AutoShoot.GunShot = gun
    return gun
end

local WeaponStatsCache = {}
local function UpdateWeaponStats()
    local lp = Players.LocalPlayer
    local char = lp.Character
    if not char then return false end
    
    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end
    
    local statsModule = ReplicatedStorage:FindFirstChild("WeaponStats")
    if WeaponStatsCache.Module ~= statsModule then
        WeaponStatsCache.Module, WeaponStatsCache.Data = statsModule, nil
        if statsModule then
            Library:Thread(function()
                local ok, result = pcall(require, statsModule)
                if WeaponStatsCache.Module ~= statsModule then return end
                if ok and type(result) == "table" then WeaponStatsCache.Data = result end
                AutoShoot.CurrentWeapon = nil
            end)
        end
    end
    if AutoShoot.CurrentWeapon ~= tool then
        AutoShoot.CurrentWeapon = tool
        AutoShoot.Firerate = 0.1
        local stats = WeaponStatsCache.Data and WeaponStatsCache.Data[tool.Name]
        local interval = type(stats) == "table" and tonumber(stats.Firerate)
        if interval and interval > 0 and interval < math.huge then AutoShoot.Firerate = interval end
    end
    return true
end

-- Cache both player characters and named SCP models in Workspace.
local SCPModels = {}
local function IsPointOnScreen(position, camera)
    if not camera or not position then return false end
    local point, onScreen = camera:WorldToViewportPoint(position)
    return onScreen and point.Z > 0
end

local function IsPartOnScreen(part, camera)
    if not camera or not part or not part.Parent then return false end
    return IsPointOnScreen(part.Position, camera)
end

local function IsUnnamedSCP(entry)
    local name = entry.model.Name
    local player = entry.player
    return name == "" or (player ~= nil and (name == player.Name or name == player.DisplayName))
end

local function SCPDisplayName(entry)
    local name = entry.model.Name
    if IsUnnamedSCP(entry) then
        return "zombie"
    end
    return name
end

local function MatchesTargetMode(entry)
    if AutoShoot.TargetMode == "ZombiesOnly" then return IsUnnamedSCP(entry) end
    return not IsUnnamedSCP(entry)
end

local function CollectSCPModels()
    local result, seen = {}, {}
    local localPlayer = Players.LocalPlayer
    local localCharacter = localPlayer and localPlayer.Character
    local playerCharacters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        local model = player.Character
        if model then
            playerCharacters[model] = true
            if player ~= localPlayer and player.Team and player.Team.Name == "SCP" then
                seen[model] = true
                result[#result + 1] = { model = model, player = player }
            end
        end
    end
    for _, model in ipairs(Workspace:GetDescendants()) do
        if model:IsA("Model") and model ~= localCharacter and not seen[model]
            and not playerCharacters[model]
            and string.match(string.upper(model.Name), "^SCP[%-%s_]?%d") then
            seen[model] = true
            result[#result + 1] = { model = model }
        end
    end
    SCPModels = result
    return result
end

local BestLimbOrder = {
    "Head", "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart",
    "RightUpperArm", "LeftUpperArm", "Right Arm", "Left Arm",
    "RightUpperLeg", "LeftUpperLeg", "Right Leg", "Left Leg"
}
local function GetBestLimbCandidates(model)
    local limbs, seen = {}, {}
    local camera = Workspace.CurrentCamera
    local function Add(part)
        if part and part:IsA("BasePart") and not seen[part] and IsPartOnScreen(part, camera) then
            seen[part] = true
            limbs[#limbs + 1] = part
        end
    end
    for _, name in ipairs(BestLimbOrder) do Add(model:FindFirstChild(name)) end
    Add(model.PrimaryPart)
    return limbs
end

local function GetAllSCP()
    local list = {}
    local lp = Players.LocalPlayer
    local myChar = lp and lp.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return list end
    for _, entry in ipairs(SCPModels) do
        local model, player = entry.model, entry.player
        local validPlayer = not player or (player.Character == model and player.Team and player.Team.Name == "SCP")
        if model.Parent and model ~= myChar and validPlayer and MatchesTargetMode(entry) then
            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local limbs = GetBestLimbCandidates(model)
                local part = limbs[1]
                if part then
                    local distance = (part.Position - myRoot.Position).Magnitude
                    list[#list + 1] = {
                        player = player, model = model, scpName = SCPDisplayName(entry),
                        part = part, position = part.Position, distance = distance,
                        limbs = limbs,
                    }
                end
            end
        end
    end
    return list
end

local TargetCycle = {}
local TargetCycleIndex = 1
local function ResetTargetCycle()
    table.clear(TargetCycle)
    TargetCycleIndex = 1
end

local function PickTarget()
    local list = GetAllSCP()
    if #list == 0 then return nil end
    if AutoShoot.SelectedTargetName then
        for _, target in ipairs(list) do
            if target.scpName == AutoShoot.SelectedTargetName then return target end
        end
        return nil -- An unavailable selected SCP must not silently select somebody else.
    end
    local current = {}
    for _, target in ipairs(list) do current[target.model] = target end
    while true do
        if TargetCycleIndex > #TargetCycle then
            ResetTargetCycle()
            for _, target in ipairs(list) do TargetCycle[#TargetCycle + 1] = target.model end
            for index = #TargetCycle, 2, -1 do
                local other = math.random(1, index)
                TargetCycle[index], TargetCycle[other] = TargetCycle[other], TargetCycle[index]
            end
        end
        local model = TargetCycle[TargetCycleIndex]
        TargetCycleIndex += 1
        if current[model] then return current[model] end
    end
end

local function RollHitChance()
    local chance = math.clamp(tonumber(AutoShoot.HitChance) or 100, 0, 100)
    return chance >= 100 or (chance > 0 and math.random() * 100 < chance)
end

local function RebuildBuffer(payload, x2, y2, z2)
    if typeof(payload) ~= "buffer" or buffer.len(payload) < 25 then return payload end
    local header = buffer.readu8(payload, 0)
    local x1 = buffer.readf32(payload, 1)
    local y1 = buffer.readf32(payload, 5)
    local z1 = buffer.readf32(payload, 9)

    local newBuffer = buffer.create(buffer.len(payload))
    buffer.copy(newBuffer, 0, payload)
    buffer.writeu8(newBuffer, 0, header)
    buffer.writef32(newBuffer, 1, x1)
    buffer.writef32(newBuffer, 5, y1)
    buffer.writef32(newBuffer, 9, z1)
    buffer.writef32(newBuffer, 13, x2)
    buffer.writef32(newBuffer, 17, y2)
    buffer.writef32(newBuffer, 21, z2)
    return newBuffer
end

-- Display Model.Name / Character.Name, never account usernames.
local LastTargetList
local TargetNameModes = {}
local function RefreshSCPTargets()
    local options, names, seen = { "All" }, {}, {}
    table.clear(TargetNameModes)
    for _, entry in ipairs(CollectSCPModels()) do
        local name = SCPDisplayName(entry)
        TargetNameModes[name] = IsUnnamedSCP(entry) and "ZombiesOnly" or "All"
        if not seen[name] then seen[name] = true; names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do options[#options + 1] = name end
    local selected = AutoShoot.SelectedTargetName or "All"
    if not table.find(options, selected) then options[#options + 1] = selected end
    local signature = table.concat(options, "\n")
    if AutoShoot.TargetDropdown and signature ~= LastTargetList then
        LastTargetList = signature
        AutoShoot.TargetDropdown:Refresh(options)
        AutoShoot.TargetDropdown:Set(selected)
    end
    return options
end

local function MakeShootBuffer(targetPos, shotOrigin)
    local lp = Players.LocalPlayer
    local char = lp.Character
    local origin = shotOrigin or (char and char:FindFirstChild("Head") and char.Head.Position)
    if not origin then
        origin = char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.Position
    end
    if not origin then return nil end

    local buf = buffer.create(25)
    buffer.writeu8(buf, 0, 1)
    buffer.writef32(buf, 1, origin.X)
    buffer.writef32(buf, 5, origin.Y)
    buffer.writef32(buf, 9, origin.Z)
    buffer.writef32(buf, 13, targetPos.X)
    buffer.writef32(buf, 17, targetPos.Y)
    buffer.writef32(buf, 21, targetPos.Z)
    return buf
end

local function GetMuzzlePosition(requireMuzzle)
    local char = Players.LocalPlayer.Character
    if not char then return nil end
    
    local tool = char:FindFirstChildOfClass("Tool")
    if tool then
        local bulletOrigin = tool:FindFirstChild("BulletOrigin", true)
        if bulletOrigin and bulletOrigin:IsA("Attachment") then
            return bulletOrigin.WorldPosition
        elseif bulletOrigin and bulletOrigin:IsA("BasePart") then
            return bulletOrigin.Position
        end
        local handle = tool:FindFirstChild("Handle")
        if handle then
            return handle.Position
        end
    end
    
    if requireMuzzle then return nil end
    local head = char:FindFirstChild("Head")
    return head and head.Position or nil
end

-- Character geometry never counts as world cover for either shot or X-Ray rays.
local RaycastCharacters = {}
local RaycastPlayerLinks = {}
local RaycastCharacterRevision = 0
local RaycastWorldLinks = {}
local function TrackRaycastPlayer(player)
    if RaycastPlayerLinks[player] then return end
    local links = {}
    RaycastPlayerLinks[player] = links
    local function SetCharacter(character)
        if RaycastCharacters[player] == character then return end
        RaycastCharacters[player] = character
        RaycastCharacterRevision += 1
    end
    SetCharacter(player.Character)
    links[#links + 1] = player.CharacterAdded:Connect(SetCharacter)
    links[#links + 1] = player.CharacterRemoving:Connect(function(character)
        if RaycastCharacters[player] == character then SetCharacter(nil) end
    end)
end

local function UntrackRaycastPlayer(player)
    local links = RaycastPlayerLinks[player]
    if links then DisconnectDamageConnections(links) end
    RaycastPlayerLinks[player] = nil
    RaycastCharacters[player] = nil
    RaycastCharacterRevision += 1
end

local function BuildWorldRayFilter(camera, targetModel)
    local exclude = { camera }
    if targetModel then exclude[#exclude + 1] = targetModel end
    local localCharacter = Players.LocalPlayer.Character
    if localCharacter and localCharacter ~= targetModel then exclude[#exclude + 1] = localCharacter end
    for _, character in pairs(RaycastCharacters) do
        if character ~= targetModel and character ~= localCharacter then exclude[#exclude + 1] = character end
    end
    return exclude
end

TrackRaycastPlayer(Players.LocalPlayer)
for _, player in ipairs(Players:GetPlayers()) do TrackRaycastPlayer(player) end
RaycastWorldLinks[#RaycastWorldLinks + 1] = Players.PlayerAdded:Connect(TrackRaycastPlayer)
RaycastWorldLinks[#RaycastWorldLinks + 1] = Players.PlayerRemoving:Connect(UntrackRaycastPlayer)
Library.Holder.Instance.Destroying:Connect(function()
    DisconnectDamageConnections(RaycastWorldLinks)
    for player in pairs(RaycastPlayerLinks) do UntrackRaycastPlayer(player) end
end)

local function CanFireAtTarget(target, shotOrigin)
    return target ~= nil and IsPartOnScreen(target.part, Workspace.CurrentCamera)
        and IsPointOnScreen(target.position or target.part.Position, Workspace.CurrentCamera)
end

local HumanizerLastLimb = setmetatable({}, { __mode = "kv" })
local function ResolveBestLimb(target, shotOrigin)
    if not target then return false end
    local candidates = target.limbs or { target.part }
    if AutoShoot.Humanizer then
        local shuffled = {}
        for _, part in ipairs(candidates) do
            if part and part.Parent and part.Name ~= "HumanoidRootPart" and part.Transparency < 1 then
                shuffled[#shuffled + 1] = part
            end
        end
        if #shuffled == 0 then shuffled = table.clone(candidates) end
        for index = #shuffled, 2, -1 do
            local other = math.random(1, index)
            shuffled[index], shuffled[other] = shuffled[other], shuffled[index]
        end
        if #shuffled > 1 and shuffled[1] == HumanizerLastLimb[target.model] then
            local other = math.random(2, #shuffled)
            shuffled[1], shuffled[other] = shuffled[other], shuffled[1]
        end
        candidates = shuffled
    end
    for _, part in ipairs(candidates) do
        if part and part.Parent then
            local position = part.Position
            if AutoShoot.Humanizer then
                local size = part.Size
                -- Keep the randomized point close to the selected body's center.
                local spread = math.min(size.X, size.Y, size.Z) * 0.12
                local offset = Vector3.new((math.random() * 2 - 1) * spread,
                    (math.random() * 2 - 1) * spread,
                    (math.random() * 2 - 1) * spread)
                position = part.CFrame:PointToWorldSpace(offset)
            end
            target.part, target.position = part, position
            if CanFireAtTarget(target, shotOrigin) then
                target.hitType = part.Name == "Head" and "Headshot" or "Bodyshot"
                if AutoShoot.Humanizer and target.model then HumanizerLastLimb[target.model] = part end
                return true
            end
        end
    end
    return false
end

local function BuildAutoShot(target)
    local origin = GetMuzzlePosition(true)
    if not ResolveBestLimb(target, origin) then
        AutoShoot.PendingVisual = nil
        return nil, {}, {}, false
    end
    local redirected = RollHitChance()
    local position = target.position
    if not redirected then
        local camera = Workspace.CurrentCamera
        if not camera then return nil end
        position = camera.CFrame.Position + camera.CFrame.LookVector * math.max(128, target.distance)
    end
    return MakeShootBuffer(position, origin),
        redirected and { target.player or target.model } or {},
        redirected and { target.part } or {}, redirected
end

local function AutoShootStep()
    if not AutoShoot.Enabled then return end
    if AutoShoot.Respawning or tick() < (AutoShoot.NextRetryAt or 0) then return end
    if not UpdateWeaponStats() then return end
    local gun = GetGunShot()
    if not gun then return end

    local now = tick()
    if now - math.max(AutoShoot.LastShotTime, AutoShoot.LastAttemptTime) < AutoShoot.Firerate then
        return
    end
    AutoShoot.LastAttemptTime = now

    local target = PickTarget()
    if not target then return end

    local buf, recipients, parts, redirected = BuildAutoShot(target)
    if not buf then return end

    -- Calling the original function prevents the hook from counting/retargeting this shot twice.
    local fire = AutoShoot.RawFireServer or gun.FireServer
    fire(gun, "shoot", buf, recipients, parts)
    AutoShoot.LastShotTime = tick()
    if redirected then
        RecordShotVisual(GetMuzzlePosition(), target)
    else
        AutoShoot.PendingVisual = nil
        DisplayShotHit(target.part, HitIndicator.MissText, HitIndicator.MissColor)
    end
end

local function HookGunShot()
    if AutoShoot.Hooked then return end
    if type(hookfunction) ~= "function" then return end
    local gun = GetGunShot()
    if not gun then return end

    local OldFireServer
    OldFireServer = hookfunction(gun.FireServer, function(self, ...)
        local args = table.pack(...)
        local shotTarget
        local missedTarget
        local shotOrigin
        if rawequal(self, gun) and args[1] == "shoot" and AutoShoot.Enabled and BootAlive() then
            if AutoShoot.Respawning then return nil end
            if typeof(args[2]) == "buffer" and buffer.len(args[2]) >= 13 then
                local origin = Vector3.new(buffer.readf32(args[2], 1), buffer.readf32(args[2], 5), buffer.readf32(args[2], 9))
                if TracerFinite(origin) then shotOrigin = origin end
            end
            local target = PickTarget()
            if not ResolveBestLimb(target, shotOrigin) then
                AutoShoot.PendingVisual = nil
                return nil -- Do not forward blocked shots to the server.
            end
            if target and RollHitChance() then
                if args[2] then
                    args[2] = RebuildBuffer(args[2], target.position.X, target.position.Y, target.position.Z)
                end
                if args[3] and type(args[3]) == "table" then
                    args[3][1] = target.player or target.model
                end
                if args[4] and type(args[4]) == "table" then
                    args[4][1] = target.part
                end
                shotTarget = target
            else
                -- Visible targets may still use the original shot on a chance miss.
                AutoShoot.PendingVisual = nil
                missedTarget = target
            end
        end
        local result = table.pack(OldFireServer(self, table.unpack(args, 1, args.n)))
        if shotTarget then RecordShotVisual(shotOrigin or GetMuzzlePosition(), shotTarget) end
        if missedTarget then DisplayShotHit(missedTarget.part, HitIndicator.MissText, HitIndicator.MissColor) end
        return table.unpack(result, 1, result.n)
    end)

    AutoShoot.RawFireServer = OldFireServer
    AutoShoot.Hooked = true
end

local function StartAutoShoot()
    if AutoShoot.Thread then return end
    AutoShoot.Thread = task.spawn(function()
        while AutoShoot.Enabled and BootAlive() do
            task.wait(0.01)
            if not AutoShoot.Enabled or not BootAlive() then break end
            local ok, err = pcall(AutoShootStep)
            if not ok then
                AutoShoot.PendingVisual = nil
                AutoShoot.CurrentWeapon = nil
                AutoShoot.NextRetryAt = tick() + 0.25
                if tick() >= (AutoShoot.NextErrorLogAt or 0) then
                    AutoShoot.NextErrorLogAt = tick() + 3
                    warn("[Nemesis] shoot.retry: " .. tostring(err))
                end
            end
        end
        AutoShoot.Thread = nil
    end)
end

local function ResetLocalCharacterState()
    AutoShoot.CurrentWeapon = nil
    AutoShoot.GunShot = nil
    AutoShoot.Firerate = 0.1
    AutoShoot.LastShotTime, AutoShoot.LastAttemptTime = 0, 0
    AutoShoot.PendingVisual = nil
    AutoShoot.NextRetryAt = 0
    ResetTargetCycle()
    Tracer:Clear()
    HitIndicator:Clear()
end

local LocalCharacterConnections = {}
LocalCharacterConnections[#LocalCharacterConnections + 1] = Players.LocalPlayer.CharacterRemoving:Connect(function()
    AutoShoot.Respawning = true
    ResetLocalCharacterState()
end)
LocalCharacterConnections[#LocalCharacterConnections + 1] = Players.LocalPlayer.CharacterAdded:Connect(function()
    AutoShoot.Respawning = false
    ResetLocalCharacterState()
    if AutoShoot.Enabled and BootState.Complete and BootAlive() then
        RefreshSCPTargets()
        StartDamageWatcher()
        StartAutoShoot()
    end
end)
Library.Holder.Instance.Destroying:Connect(function() DisconnectDamageConnections(LocalCharacterConnections) end)

-- ============================================================

local BootSteps = {
    {
        Name = "hui.mount",
        Critical = true,
        Fn = function()
            assert(type(gethui) == "function" or type(getgui) == "function", "no_hui")
            assert(BootAlive(), "hui_dead")
            assert(#Library.Windows == 0, "early_win")
            assert(Actions.Instance.Parent == Library.Holder.Instance, "bad_parent")
            BootState.Container = Library.Holder.Instance.Parent
        end
    },
    {
        Name = "hooks.patch",
        Critical = true,
        Fn = function()
            for _, Initialize in ipairs(HookInitializers) do
                Initialize(Library, BootState)
            end
            BootState.HooksReady = true
        end
    },
    {
        Name = "cfg.hydrate",
        Critical = true,
        Fn = function()
            for _, Initialize in ipairs(ModuleInitializers) do
                Initialize(Library, BootState)
            end
            BootState.ConfigSnapshot = Library:GetConfig()
            BootState.ConfigFiles = Library:ListConfigs()
            if #BootState.ConfigFiles == 0 then
                Actions:Warn("cfg.empty", StepDuration)
            end
            BootState.ModulesReady = true
        end
    },
    {
        Name = "ui.preflight",
        Critical = true,
        Fn = function()
            assert(BootAlive(), "boot_dead")
            assert(#Library.Windows == 0, "early_ui")
            assert(not BootState.CriticalFailed or not StopOnCriticalFailure, "crit_fail")
            BootState.Ready = true
        end
    }
}

RunService.RenderStepped:Wait()
task.wait(math.max(StepPause, (tonumber(Library.Animation and Library.Animation.Time) or 0.25) + 0.03))

-- 3. Execute the boot queue sequentially.
for _, Step in ipairs(BootSteps) do
    if not BootAlive() then
        BootState.Aborted = true
        return { Library = Library, Actions = Actions, Boot = BootState }
    end

    local Ok, Result = Actions:Run(Step.Name, Step.Fn, Step.Duration or StepDuration)
    if not Ok then
        table.insert(BootState.Errors, { Name = Step.Name, Error = Result })
        if Step.Critical ~= false then
            BootState.CriticalFailed = true
            if StopOnCriticalFailure then
                BootState.Aborted = true
                Actions:SetTitle("halt @ " .. Step.Name)
                Actions:Fail("boot.abort", 15)
                return { Library = Library, Actions = Actions, Boot = BootState }
            end
        else
            Actions:Warn("skip -> " .. Step.Name, StepDuration)
        end
    end

    task.wait(StepPause)
end

if not BootAlive() then
    BootState.Aborted = true
    return { Library = Library, Actions = Actions, Boot = BootState }
end

-- Model Chams: lazy geometry, 30 Hz visible poses and budgeted world-ray checks.
local Chams = { Enabled = false, Running = false, VisibilityRate = 6, PoseRate = 30, RayBudget = 2, MaxEntities = 64,
    Order = {}, Cursor = 0, Entities = {}, PlayerLinks = {}, Connections = {}, Queue = {}, QueueHead = 1 }
local ChamsRenderName = "NemesisSCPChams"
local VisualClasses = { SpecialMesh = true, Decal = true, Texture = true,
    SurfaceAppearance = true, Bone = true }

local function ChamsDisconnect(list)
    for _, connection in ipairs(list) do connection:Disconnect() end
    table.clear(list)
end

local function ChamsRemovePart(data, part)
    local pair = data.Parts[part]
    if not pair then return end
    ChamsDisconnect(pair.Connections)
    pair.Clone:Destroy()
    data.Parts[part] = nil
end

local ModelVisualClasses = { Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true }

local function ChamsRemoveEntity(model)
    local data = Chams.Entities[model]
    if not data then return end
    Chams.Entities[model] = nil
    local index = table.find(Chams.Order, data)
    if index then table.remove(Chams.Order, index) end
    ChamsDisconnect(data.Connections)
    for part in pairs(data.Parts) do ChamsRemovePart(data, part) end
    for _, cosmetic in pairs(data.Cosmetics) do cosmetic.Connection:Disconnect() end
    data.Clone:Destroy()
end

local function ChamsClonePart(data, source)
    if data.Parts[source] or not source:IsDescendantOf(data.Source) then return end
    local previous = source.Archivable
    local ok, clone = pcall(function()
        source.Archivable = true
        return source:Clone()
    end)
    source.Archivable = previous
    if not ok or not clone then return end
    -- Clone only geometry, rather than cloning characters, scripts and controllers.
    local bones = {}
    local function Clean(original, copy)
        for _, child in ipairs(copy:GetChildren()) do
            if VisualClasses[child.ClassName] then
                local originalChild = original and original:FindFirstChild(child.Name)
                if child:IsA("Bone") and originalChild then
                    bones[#bones + 1] = { Source = originalChild, Clone = child }
                end
                Clean(originalChild, child)
            else
                child:Destroy()
            end
        end
    end
    Clean(source, clone)
    clone.Anchored = true
    clone.CanCollide = false
    clone.CanTouch = false
    clone.CanQuery = false
    clone.CastShadow = false
    clone.LocalTransparencyModifier = 0
    local pair = { Source = source, Clone = clone, Bones = bones, Connections = {} }
    local function CopyTransparency()
        local value = math.max(source.Transparency, source.LocalTransparencyModifier)
        if clone.Transparency ~= value then clone.Transparency = value end
    end
    CopyTransparency()
    for _, property in ipairs({ "Transparency", "LocalTransparencyModifier" }) do
        pair.Connections[#pair.Connections + 1] = source:GetPropertyChangedSignal(property):Connect(CopyTransparency)
    end
    for _, property in ipairs({ "Color", "Material", "MaterialVariant", "Size", "Reflectance" }) do
        pair.Connections[#pair.Connections + 1] = source:GetPropertyChangedSignal(property):Connect(function()
            clone[property] = source[property]
        end)
    end
    clone.Parent = data.Clone
    data.Parts[source] = pair
end

local function ChamsQueuePart(data, part)
    if part:IsA("BasePart") and not ((part.Name == "HumanoidRootPart" or part.Name == "Collider") and part.Transparency >= 1) and not data.Parts[part] and not data.Queued[part] then
        data.Queued[part] = true
        Chams.Queue[#Chams.Queue + 1] = { Data = data, Part = part }
    end
end

local function ChamsCopyCosmetic(data, source)
    if not ModelVisualClasses[source.ClassName] or data.Cosmetics[source] then return end
    local clone = source:Clone()
    if not clone then return end
    for _, child in ipairs(clone:GetChildren()) do child:Destroy() end
    clone.Parent = data.Clone
    data.Cosmetics[source] = { Clone = clone, Connection = source.Changed:Connect(function(property)
        pcall(function() clone[property] = source[property] end)
    end) }
end

local function ChamsPrepareGeometry(data)
    if data.BuildRequested then return end
    data.BuildRequested = true
    if data.Humanoid then
        local humanoid = Instance.new("Humanoid")
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
        humanoid.RequiresNeck = false
        humanoid.BreakJointsOnDeath = false
        humanoid.AutoRotate = false
        pcall(function() humanoid.RigType = data.Humanoid.RigType end)
        humanoid.Parent = data.Clone
    end
    for _, object in ipairs(data.Source:GetDescendants()) do
        ChamsQueuePart(data, object)
        ChamsCopyCosmetic(data, object)
    end
end

local function ChamsRefreshPartVisual(data, object)
    if not VisualClasses[object.ClassName] then return end
    local part = object:FindFirstAncestorWhichIsA("BasePart")
    if part and part:IsDescendantOf(data.Source) then
        ChamsRemovePart(data, part)
        ChamsQueuePart(data, part)
    end
end

local function ChamsCacheAnchor(data)
    local source = data.Source
    data.Anchor = source:FindFirstChild("Head") or source:FindFirstChild("HumanoidRootPart")
        or source:FindFirstChild("Torso") or source.PrimaryPart
    data.Humanoid = source:FindFirstChildOfClass("Humanoid")
end

local function ChamsAddEntity(model, player)
    if not Chams.Running or Chams.Entities[model] or model == Players.LocalPlayer.Character or #Chams.Order >= Chams.MaxEntities then return end
    local clone = Instance.new("Model")
    clone.Name = "SCPVisual"
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    local data = { Source = model, Player = player, Clone = clone, Parts = {}, Queued = {}, Cosmetics = {},
        Connections = {}, Params = params, Visible = false,
        NextCheck = os.clock() + math.random() / Chams.VisibilityRate }
    Chams.Entities[model] = data
    Chams.Order[#Chams.Order + 1] = data
    ChamsCacheAnchor(data)
    data.Connections[#data.Connections + 1] = model.DescendantAdded:Connect(function(part)
        if data.BuildRequested then
            ChamsQueuePart(data, part)
            ChamsCopyCosmetic(data, part)
            ChamsRefreshPartVisual(data, part)
        end
        if part:IsA("BasePart") or part:IsA("Humanoid") then ChamsCacheAnchor(data) end
    end)
    data.Connections[#data.Connections + 1] = model.DescendantRemoving:Connect(function(part)
        ChamsRemovePart(data, part)
        if data.BuildRequested then ChamsRefreshPartVisual(data, part) end
        local cosmetic = data.Cosmetics[part]
        if cosmetic then cosmetic.Connection:Disconnect(); cosmetic.Clone:Destroy(); data.Cosmetics[part] = nil end
        if data.Anchor == part then data.Anchor = nil end
        if data.Humanoid == part then data.Humanoid = nil end
    end)
    data.Connections[#data.Connections + 1] = model.AncestryChanged:Connect(function()
        if not model:IsDescendantOf(Workspace) then ChamsRemoveEntity(model) end
    end)
end

local function ChamsRefreshPlayer(player)
    local links = Chams.PlayerLinks[player]
    if not links then return end
    local model = player.Character
    local target = player ~= Players.LocalPlayer and player.Team and player.Team.Name == "SCP"
    if links.Model and (links.Model ~= model or not target) then ChamsRemoveEntity(links.Model) end
    links.Model = target and model or nil
    if target and model then ChamsAddEntity(model, player) end
end

local function ChamsTrackPlayer(player)
    if player == Players.LocalPlayer or Chams.PlayerLinks[player] then return end
    local links = { Connections = {} }
    Chams.PlayerLinks[player] = links
    local function Refresh() ChamsRefreshPlayer(player) end
    for _, event in ipairs({ player:GetPropertyChangedSignal("Team"), player.CharacterAdded,
        player.CharacterAppearanceLoaded }) do
        links.Connections[#links.Connections + 1] = event:Connect(Refresh)
    end
    links.Connections[#links.Connections + 1] = player.CharacterRemoving:Connect(function(model)
        ChamsRemoveEntity(model)
        if links.Model == model then links.Model = nil end
    end)
    Refresh()
end

local function ChamsUntrackPlayer(player)
    local links = Chams.PlayerLinks[player]
    if not links then return end
    Chams.PlayerLinks[player] = nil
    ChamsDisconnect(links.Connections)
    if links.Model then ChamsRemoveEntity(links.Model) end
end

local function ChamsTryNPC(model)
    if model:IsA("Model") and string.match(string.upper(model.Name), "^SCP[%-%s_]?%d")
        and not Players:GetPlayerFromCharacter(model) then ChamsAddEntity(model) end
end

local function ChamsSyncPose(data)
    for original, pair in pairs(data.Parts) do
        if original.Parent then
            local cf = original.CFrame
            if pair.LastCFrame ~= cf then pair.Clone.CFrame = cf; pair.LastCFrame = cf end
            for _, bone in ipairs(pair.Bones) do
                if bone.Source.Parent then
                    local transform = bone.Source.Transform
                    if bone.LastTransform ~= transform then
                        bone.Clone.Transform = transform
                        bone.LastTransform = transform
                    end
                end
            end
        end
    end
end

local function ChamsSetVisible(data, visible)
    if visible == data.Visible then return end
    data.Visible = visible
    if visible then ChamsPrepareGeometry(data); ChamsSyncPose(data); data.NextPose = os.clock() + 1 / Chams.PoseRate end
    -- Detach hidden representations instead of rewriting every part's transparency.
    data.Clone.Parent = visible and Chams.World or nil
end

local function ChamsHeartbeat()
    if not Chams.Running then return end
    -- Bound geometry creation work; stale queued entries cannot resurrect removed entities.
    local queue = Chams.Queue
    for _ = 1, 12 do
        local item = queue[Chams.QueueHead]
        if not item then break end
        queue[Chams.QueueHead] = false
        Chams.QueueHead += 1
        local data, part = item.Data, item.Part
        data.Queued[part] = nil
        if Chams.Entities[data.Source] == data then ChamsClonePart(data, part) end
    end
    if Chams.QueueHead > #queue then table.clear(queue); Chams.QueueHead = 1 end
    local camera = Workspace.CurrentCamera
    if not camera then
        for _, data in pairs(Chams.Entities) do ChamsSetVisible(data, false) end
        return
    end
    local now = os.clock()
    local count, used, examined = #Chams.Order, 0, 0
    while examined < count and used < Chams.RayBudget do
        Chams.Cursor = Chams.Cursor % count + 1
        local data = Chams.Order[Chams.Cursor]
        examined += 1
        if now < data.NextCheck then continue end
        data.NextCheck = now + 1 / Chams.VisibilityRate
        if not data.Anchor or not data.Anchor.Parent then ChamsCacheAnchor(data) end
        if not IsPartOnScreen(data.Anchor, camera) or (data.Humanoid and data.Humanoid.Health <= 0) then
            data.Occluded = false
            ChamsSetVisible(data, false)
            continue
        end
        local character = Players.LocalPlayer.Character
        if data.FilterCamera ~= camera or data.FilterCharacter ~= character or data.FilterRevision ~= RaycastCharacterRevision then
            data.Params.FilterDescendantsInstances = BuildWorldRayFilter(camera, data.Source)
            data.FilterCamera, data.FilterCharacter, data.FilterRevision = camera, character, RaycastCharacterRevision
        end
        local direction = data.Anchor.Position - camera.CFrame.Position
        data.Occluded = direction.Magnitude >= 0.1 and Workspace:Raycast(camera.CFrame.Position, direction, data.Params) ~= nil
        used += 1
        ChamsSetVisible(data, data.Occluded)
    end
end

local function ChamsRender()
    if not Chams.Running then return end
    local camera = Workspace.CurrentCamera
    if camera then
        Chams.Camera.CFrame = camera.CFrame
        if Chams.Camera.FieldOfView ~= camera.FieldOfView then Chams.Camera.FieldOfView = camera.FieldOfView end
    end
    local now = os.clock()
    for _, data in ipairs(Chams.Order) do
        if not IsPartOnScreen(data.Anchor, camera) or (data.Humanoid and data.Humanoid.Health <= 0) then
            data.Occluded = false
            data.NextCheck = 0
            ChamsSetVisible(data, false)
        elseif data.Occluded then
            local shown = data.Visible
            ChamsSetVisible(data, true)
            if shown and now >= (data.NextPose or 0) then
                ChamsSyncPose(data)
                data.NextPose = now + 1 / Chams.PoseRate
            end
        else
            ChamsSetVisible(data, false)
        end
    end
end

function Chams:Stop()
    self.Running = false
    if self.Bound then RunService:UnbindFromRenderStep(ChamsRenderName); self.Bound = false end
    ChamsDisconnect(self.Connections)
    for player in pairs(self.PlayerLinks) do ChamsUntrackPlayer(player) end
    for model in pairs(self.Entities) do ChamsRemoveEntity(model) end
    table.clear(self.Order)
    self.Cursor = 0
    table.clear(self.Queue)
    self.QueueHead = 1
    if self.Gui then self.Gui:Destroy() end
    self.Gui, self.World, self.Camera = nil, nil, nil
end

function Chams:Start()
    if self.Running or not self.Enabled or not BootAlive() then return end
    local gui = Instance.new("ScreenGui")
    self.Gui = gui
    gui.Name = "NemesisSCPChams"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = -1
    local viewport = Instance.new("ViewportFrame")
    viewport.Size = UDim2.fromScale(1, 1)
    viewport.BackgroundTransparency = 1
    viewport.Ambient = Color3.fromRGB(200, 200, 200)
    viewport.LightColor = Color3.new(1, 1, 1)
    viewport.LightDirection = Vector3.new(-1, -1, -1)
    viewport.Parent = gui
    self.World = Instance.new("WorldModel")
    self.World.Parent = viewport
    self.Camera = Instance.new("Camera")
    self.Camera.Parent = viewport
    viewport.CurrentCamera = self.Camera
    if not MountHiddenGui(gui) then
        gui:Destroy()
        self.Gui = nil
        error("chams.gethui_and_getgui_unavailable", 0)
    end
    self.Running = true
    for _, player in ipairs(Players:GetPlayers()) do ChamsTrackPlayer(player) end
    for _, model in ipairs(Workspace:GetDescendants()) do ChamsTryNPC(model) end
    self.Connections[#self.Connections + 1] = Players.PlayerAdded:Connect(ChamsTrackPlayer)
    self.Connections[#self.Connections + 1] = Players.PlayerRemoving:Connect(ChamsUntrackPlayer)
    self.Connections[#self.Connections + 1] = Workspace.DescendantAdded:Connect(ChamsTryNPC)
    self.Connections[#self.Connections + 1] = RunService.Heartbeat:Connect(ChamsHeartbeat)
    self.Bound = true
    RunService:BindToRenderStep(ChamsRenderName, Enum.RenderPriority.Camera.Value + 1, ChamsRender)
end

local function ApplyChams(state)
    Chams.Enabled = state
    if not state then Chams:Stop(); return end
    if not BootState.Complete then return end
    local ok, err = pcall(function() Chams:Start() end)
    if not ok then Chams:Stop(); Chams.Enabled = false; warn("[Nemesis] chams: " .. tostring(err)) end
end

Library.Holder.Instance.Destroying:Connect(function() Chams.Enabled = false; Chams:Stop() end)


-- 4. Build the menu.
local Window
local Watermark
local Keybinds
local Tabs = { }
local HUDMotion = { Tweens = {} }

local function SlideHUDPanels()
    if HUDMotion.Started or not BootState.Complete or not BootAlive() then return end
    HUDMotion.Started = true
    Library:Thread(function()
        RunService.RenderStepped:Wait()
        task.wait(0.05)
        if not BootAlive() or not Keybinds or not Keybinds.Instance.Parent then return end
        local scale = math.max(0.01, Library:GetScreenScale())
        local camera = Workspace.CurrentCamera
        local screen = Library.Holder.Instance.AbsoluteSize
        if not screen or screen.X <= 0 or screen.Y <= 0 then screen = camera and camera.ViewportSize end
        if not screen then return end
        local width, height = screen.X / scale, screen.Y / scale
        local function Dimensions(object, defaultWidth, defaultHeight)
            local size = object.AbsoluteSize
            if size and size.X > 0 and size.Y > 0 then return size.X / scale, size.Y / scale end
            return defaultWidth, defaultHeight
        end
        local actionWidth, actionHeight = Dimensions(Actions.Instance, 220, 267)
        local keyWidth, keyHeight = Dimensions(Keybinds.Instance, 250, 68)
        local gap, padding = 18, 18
        local maxHalfWidth = math.max(actionWidth, keyWidth) / 2
        local x = math.clamp(width * 0.80, maxHalfWidth + padding, math.max(maxHalfWidth + padding, width - maxHalfWidth - padding))
        local totalHeight = actionHeight + gap + keyHeight
        local top = math.clamp(height * 0.15 - actionHeight / 2, padding, math.max(padding, height - totalHeight - padding))
        local actionY = top + actionHeight / 2
        local keyY = top + actionHeight + gap + keyHeight / 2
        local keyStartY = math.min(height / 2 + actionHeight / 2 + gap + keyHeight / 2, height - keyHeight / 2 - padding)
        Keybinds.Instance.Position = UDim2.fromOffset(width / 2, keyStartY)
        Keybinds:SetVisible(true)
        local info = TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
        HUDMotion.Tweens[#HUDMotion.Tweens + 1] = Library:Tween({ Position = UDim2.fromOffset(x, actionY) }, info, Actions.Instance)
        HUDMotion.Tweens[#HUDMotion.Tweens + 1] = Library:Tween({ Position = UDim2.fromOffset(x, keyY) }, info, Keybinds.Instance)
    end)
end

Library.Holder.Instance.Destroying:Connect(function()
    for _, tween in ipairs(HUDMotion.Tweens) do pcall(function() tween:Cancel() end) end
    table.clear(HUDMotion.Tweens)
end)

local DoorsBusy = false
local DoorAutomation = { Enabled = false, Generation = 0 }
local function ActivateAllFacilityDoors(shouldContinue)
    assert(type(fireclickdetector) == "function", "fireclickdetector unavailable")
    local facility = Workspace:FindFirstChild("Facility") or Workspace:WaitForChild("Facility", 5)
    if shouldContinue and not shouldContinue() then return 0, 0, 0 end
    assert(facility, "Facility not found")
    local detectors, seen = {}, {}
    local function CollectClicks(object)
        for _, descendant in ipairs(object:GetDescendants()) do
            if descendant:IsA("ClickDetector") and not seen[descendant] then
                seen[descendant] = true
                detectors[#detectors + 1] = descendant
            end
        end
    end
    local gates = facility:FindFirstChild("Gates")
    if gates then CollectClicks(gates) end
    local doors = facility:FindFirstChild("Doors")
    if doors then
        for _, model in ipairs(doors:GetDescendants()) do
            if model:IsA("Model") and model.Name == "Door" then CollectClicks(model) end
        end
    end
    local activated, failed = 0, 0
    for index, detector in ipairs(detectors) do
        if not BootAlive() or (shouldContinue and not shouldContinue()) then break end
        local ok = pcall(function()
            assert(detector.Parent, "detector.removed")
            fireclickdetector(detector)
        end)
        if ok then activated += 1 else failed += 1 end
        if index % 50 == 0 then task.wait() end
    end
    return activated, failed, #detectors
end

local function SetDoorsEnabled(enabled)
    DoorAutomation.Enabled = enabled == true
    DoorAutomation.Generation += 1
    local generation = DoorAutomation.Generation
    if not DoorAutomation.Enabled then return end
    Library:Thread(function()
        local function Active()
            return DoorAutomation.Enabled and DoorAutomation.Generation == generation and BootAlive()
        end
        while Active() do
            if BootState.Complete and not DoorsBusy then
                DoorsBusy = true
                local ok, err = pcall(ActivateAllFacilityDoors, Active)
                DoorsBusy = false
                if not ok and Active() then warn("[Nemesis] doors: " .. tostring(err)) end
            end
            local nextRun = os.clock() + 3
            repeat task.wait(0.1) until not Active() or os.clock() >= nextRun
        end
    end)
end

Library.Holder.Instance.Destroying:Connect(function() SetDoorsEnabled(false) end)

-- Main: one weapon selector and an explicit equip request.
local EquipWeapons = {
    "MP9", "MP7", "MP5", "M4A1", "AK-47", "SCAR-L", "G3", "M249", "Minigun",
    "Flamethrower"
}
local SelectedEquipWeapon = "M4A1"
local EquipRequirements = {
    MP9 = 0, MP7 = 750, MP5 = 2500, M4A1 = 5000, ["AK-47"] = 12000,
    ["SCAR-L"] = 30000, G3 = 75000, M249 = 250000, Minigun = 1000000
}
local MainEquipButton
local EquipStateWatcher = { Connections = {} }

local function GetEquipState(name)
    local player = Players.LocalPlayer
    if player:GetAttribute("EquippedWeapon") == name then return "Equipped" end
    local required = EquipRequirements[name]
    if required == nil then return "Unknown" end
    local stats = player:FindFirstChild("leaderstats")
    local damage = stats and stats:FindFirstChild("Damage")
    -- Keep one explicit argument even if an API/VM returns no values.
    local attributeDamage = player:GetAttribute("Damage")
    local value = damage and damage:IsA("ValueBase") and tonumber(damage.Value)
        or tonumber(attributeDamage)
    if value == nil then return "Unknown" end
    return value >= required and "Available" or "Unavailable"
end

local function RefreshEquipState()
    if not MainEquipButton then return end
    local label = "EquipWeapon [" .. GetEquipState(SelectedEquipWeapon) .. "]"
    if EquipStateWatcher.LastLabel ~= label then
        EquipStateWatcher.LastLabel = label
        MainEquipButton:SetText(label)
    end
end

local function BindEquipDamage()
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local damage = stats and stats:FindFirstChild("Damage")
    if damage == EquipStateWatcher.DamageObject then return end
    if EquipStateWatcher.DamageConnection then EquipStateWatcher.DamageConnection:Disconnect() end
    EquipStateWatcher.DamageObject = damage
    EquipStateWatcher.DamageConnection = nil
    if damage and damage:IsA("ValueBase") then
        EquipStateWatcher.DamageConnection = damage:GetPropertyChangedSignal("Value"):Connect(RefreshEquipState)
    end
end

local function StopEquipStateWatcher()
    DisconnectDamageConnections(EquipStateWatcher.Connections)
    if EquipStateWatcher.DamageConnection then EquipStateWatcher.DamageConnection:Disconnect() end
    EquipStateWatcher.DamageConnection = nil
    EquipStateWatcher.DamageObject = nil
end

local function StartEquipStateWatcher()
    StopEquipStateWatcher()
    for _, attribute in ipairs({ "Damage", "EquippedWeapon" }) do
        EquipStateWatcher.Connections[#EquipStateWatcher.Connections + 1] =
            Players.LocalPlayer:GetAttributeChangedSignal(attribute):Connect(RefreshEquipState)
    end
    BindEquipDamage()
    RefreshEquipState()
end

Library.Holder.Instance.Destroying:Connect(StopEquipStateWatcher)

local function EquipWeapon(name)
    assert(table.find(EquipWeapons, name), "weapon.argument_unconfirmed")
    local state = GetEquipState(name)
    if state == "Unavailable" or state == "Equipped" then RefreshEquipState(); return false end
    local events = ReplicatedStorage:FindFirstChild("Events")
    local remote = events and events:FindFirstChild("EquipGun")
    assert(remote and remote:IsA("RemoteEvent"), "EquipGun missing")
    remote:FireServer(name)
    RefreshEquipState()
    return true
end

local function BuildWeaponUI(tab)
    local sub = tab:SubTab({ Name = "Weapons", Icon = "crosshair" })
    local section = sub:Section({ Name = "Weapons", Side = "Left" })
    section:Dropdown({
        Name = "Weapon", Default = "M4A1", Options = EquipWeapons, Flag = "MainEquipWeapon",
        Callback = function(value) SelectedEquipWeapon = value; RefreshEquipState() end
    })
    MainEquipButton = section:Button({
        Name = "EquipWeapon",
        Callback = function()
            if not BootAlive() then return end
            local ok, err = pcall(EquipWeapon, SelectedEquipWeapon)
            if not ok then warn("[Nemesis] equip: " .. tostring(err)) end
        end
    })
    RefreshEquipState()
end

local RoleGivers = {
    { Name = "Guard", GiverName = "Morph Giver", Path = { "Facility", "Special", "Morph Giver" } },
    { Name = "Employee", GiverName = "Clothes Giver", Path = { "Special", "Clothes Giver" } }
}
local RoleState = { Epoch = 0, Life = 0, Dead = false, Unavailable = Players.LocalPlayer.Character == nil,
    Connections = {}, CharacterConnections = {} }

local function RoleIsLocked(giver)
    return giver == RoleGivers[2] and RoleGivers[1].Used == true
end

local function RefreshRoleButtons()
    for _, giver in ipairs(RoleGivers) do
        local state = "Ready"
        if RoleState.Unavailable or RoleState.Dead then state = "Respawning"
        elseif giver.Busy then state = "Pending"
        elseif giver.Used then state = "Used"
        elseif RoleIsLocked(giver) then state = "Locked"
        elseif giver.LastError then state = "NotFound"
        elseif RoleState.Action then state = "Busy" end
        if giver.Button then giver.Button:SetText(giver.Name .. " [" .. state .. "]") end
    end
end

local function CancelRoleAction()
    RoleState.Epoch += 1
    RoleState.Action = nil
    for _, giver in ipairs(RoleGivers) do giver.Busy = false end
end

local function MarkRoleDeath()
    RoleState.Dead, RoleState.Unavailable = true, true
    CancelRoleAction()
    RefreshRoleButtons()
end

local function BindRoleHumanoid(humanoid)
    if RoleState.HumanoidConnection then RoleState.HumanoidConnection:Disconnect() end
    RoleState.Humanoid = humanoid
    RoleState.HumanoidConnection = nil
    if humanoid then
        RoleState.HumanoidConnection = humanoid.Died:Connect(MarkRoleDeath)
        if humanoid.Health <= 0 then MarkRoleDeath() end
    end
end

local function BindRoleCharacter(character)
    DisconnectDamageConnections(RoleState.CharacterConnections)
    CancelRoleAction()
    if RoleState.Dead then
        RoleState.Life += 1
        for _, giver in ipairs(RoleGivers) do giver.Used, giver.LastError = false, nil end
    end
    RoleState.Dead, RoleState.Unavailable = false, false
    BindRoleHumanoid(character:FindFirstChildOfClass("Humanoid"))
    RoleState.CharacterConnections[#RoleState.CharacterConnections + 1] = character.ChildAdded:Connect(function(child)
        if child:IsA("Humanoid") then BindRoleHumanoid(child) end
    end)
    RefreshRoleButtons()
end

RoleState.Connections[#RoleState.Connections + 1] = Players.LocalPlayer.CharacterRemoving:Connect(function(character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then RoleState.Dead = true end
    RoleState.Unavailable = true
    CancelRoleAction()
    DisconnectDamageConnections(RoleState.CharacterConnections)
    if RoleState.HumanoidConnection then RoleState.HumanoidConnection:Disconnect(); RoleState.HumanoidConnection = nil end
    RefreshRoleButtons()
end)
RoleState.Connections[#RoleState.Connections + 1] = Players.LocalPlayer.CharacterAdded:Connect(BindRoleCharacter)
if Players.LocalPlayer.Character then BindRoleCharacter(Players.LocalPlayer.Character) end
Library.Holder.Instance.Destroying:Connect(function()
    CancelRoleAction()
    DisconnectDamageConnections(RoleState.Connections)
    DisconnectDamageConnections(RoleState.CharacterConnections)
    if RoleState.HumanoidConnection then RoleState.HumanoidConnection:Disconnect() end
end)

local function RoleObjectKey(name)
    return string.lower((string.gsub(name, "[%s_%-]", "")))
end

local function FindRoleGiver(giver)
    local object = Workspace
    for _, name in ipairs(giver.Path) do
        object = object:FindFirstChild(name)
        if not object then break end
    end
    local wanted = RoleObjectKey(giver.GiverName)
    if object and RoleObjectKey(object.Name) == wanted then return object end
    local facility = Workspace:FindFirstChild("Facility")
    local roots = {}
    local directSpecial = Workspace:FindFirstChild("Special")
    local facilitySpecial = facility and facility:FindFirstChild("Special")
    if directSpecial then roots[#roots + 1] = directSpecial end
    if facilitySpecial then roots[#roots + 1] = facilitySpecial end
    for _, root in ipairs(roots) do
        local found
        for _, candidate in ipairs(root:GetDescendants()) do
            if RoleObjectKey(candidate.Name) == wanted then
                assert(not found, giver.Name .. ": ambiguous giver")
                found = candidate
            end
        end
        if found then return found end
    end
    error(giver.Name .. ": " .. giver.GiverName .. " missing", 0)
end

local function ActivateRoleGiver(giver)
    assert(type(fireclickdetector) == "function", "fireclickdetector unavailable")
    local object = FindRoleGiver(giver)
    local function OwnedByGiver(detector)
        local parent = detector.Parent
        while parent do
            if parent == object then return true end
            local name = RoleObjectKey(parent.Name)
            for _, other in ipairs(RoleGivers) do
                if other ~= giver and name == RoleObjectKey(other.GiverName) then return false end
            end
            parent = parent.Parent
        end
        return false
    end
    local descendants = object:GetDescendants()
    local detector
    -- Prefer the intended ClickPart, never another giver nested inside the model.
    for _, part in ipairs(descendants) do
        if RoleObjectKey(part.Name) == "clickpart" then
            for _, candidate in ipairs(part:GetDescendants()) do
                if candidate:IsA("ClickDetector") and OwnedByGiver(candidate) then detector = candidate; break end
            end
            if detector then break end
        end
    end
    if not detector then
        for _, candidate in ipairs(descendants) do
            if candidate:IsA("ClickDetector") and OwnedByGiver(candidate) then detector = candidate; break end
        end
    end
    assert(detector, giver.Name .. ": ClickDetector missing")
    fireclickdetector(detector)
end

local function MakeRoleCallback(giver)
    return function()
        if RoleState.Action or giver.Used or RoleIsLocked(giver) or RoleState.Dead
            or RoleState.Unavailable or not BootAlive() then return end
        local token = { Epoch = RoleState.Epoch, Life = RoleState.Life, Character = Players.LocalPlayer.Character }
        RoleState.Action = token
        giver.Busy, giver.LastError = true, nil
        RefreshRoleButtons()
        Library:Thread(function()
            if RoleState.Action ~= token or token.Epoch ~= RoleState.Epoch
                or token.Character ~= Players.LocalPlayer.Character or not BootAlive() then return end
            giver.Used = true
            local ok, err = pcall(ActivateRoleGiver, giver)
            if not ok and token.Life == RoleState.Life then
                giver.Used = false
                giver.LastError = tostring(err)
            end
            if RoleState.Action == token then RoleState.Action = nil; giver.Busy = false end
            RefreshRoleButtons()
            if not ok then warn("[Nemesis] role: " .. tostring(err)) end
        end)
    end
end

local function BuildRoleUI(tab)
    local sub = tab:SubTab({ Name = "Roles", Icon = "users" })
    local section = sub:Section({ Name = "Roles", Side = "Left" })
    for _, giver in ipairs(RoleGivers) do
        giver.Button = section:Button({
            Name = giver.Name,
            Callback = MakeRoleCallback(giver)
        })
    end
    RefreshRoleButtons()
end

local function BuildMainUI()
    Window = Library:Window({
        Name = "Nemesis",
        Icon = "sparkles",
        Accent = Color3.fromRGB(179, 165, 255)
    })

    Watermark = Window:Watermark({ Icon = "sparkles" })
    Keybinds = Window:Keybinds({
        Name = "Keybinds",
        Width = 250,
        HideWhenEmpty = false,
        Visible = false,
        Position = UDim2.new(0.5, 0, 0.5, 185)
    })
    Keybinds.Instance.AnchorPoint = Vector2.new(0.5, 0.5)

    Tabs.Main = Window:Tab({ Name = "Main", StatusIcon = "Shield" })
    BuildWeaponUI(Tabs.Main)
    BuildRoleUI(Tabs.Main)
    Tabs.Unsafe = Window:Tab({ Name = "Unsafe", StatusIcon = "Warning" })
    Tabs.Visuals = Window:Tab({ Name = "Visuals", Icon = "eye" })

    local VisualsSub = Tabs.Visuals:SubTab({ Name = "SCP", Icon = "target" })
    local ChamsSection = VisualsSub:Section({ Name = "SCP", Side = "Left" })
    ChamsSection:Toggle({
        Name = "Chams",
        Default = false,
        Flag = "Chams",
        Callback = ApplyChams
    })

    local UnsafeSub = Tabs.Unsafe:SubTab({ Name = "Features", Icon = "shield-alert" })
    local Section = UnsafeSub:Section({ Name = "SilentAim", Side = "Left" })

    local EnabledToggle = Section:Toggle({
        Name = "Enabled",
        Default = false,
        Flag = "AutoShootEnable",
        StatusIcon = "Warning",
        Callback = function(State)
            AutoShoot.Enabled = State
            if State and BootState.Complete then
                AutoShoot.LastShotTime, AutoShoot.LastAttemptTime = 0, 0
                ResetTargetCycle()
                RefreshSCPTargets()
                StartDamageWatcher()
                HookGunShot()
                StartAutoShoot()
            elseif not State then
                StopDamageWatcher()
                ResetTargetCycle()
            end
        end
    })
    EnabledToggle:Keybind({ Mode = "Toggle", Flag = "AutoShootKey" })

    AutoShoot.TargetDropdown = Section:Dropdown({
        Name = "TargetMode",
        Default = "All",
        Options = RefreshSCPTargets(),
        Flag = "AutoShootTargetMode",
        Callback = function(value)
            if value == "ZombiesOnly" or value == "SCPOnly" then value = "All" end -- Old config migration.
            local mode, selected
            if value == "All" then
                mode, selected = value, nil
            else
                mode = TargetNameModes[value] or AutoShoot.TargetMode
                selected = value
            end
            if mode ~= AutoShoot.TargetMode or selected ~= AutoShoot.SelectedTargetName then
                AutoShoot.PendingVisual = nil
                ResetTargetCycle()
            end
            AutoShoot.TargetMode = mode
            AutoShoot.SelectedTargetName = selected
        end
    })
    RefreshSCPTargets()

    Section:Dropdown({
        Name = "AimPoint",
        Default = "BestLimb",
        Options = { "BestLimb" },
        Flag = "AutoShootPart",
        Callback = function() AutoShoot.TargetPartName = "BestLimb" end
    })

    Section:Toggle({
        Name = "Humanizer",
        Default = true,
        Flag = "AutoShootHumanizer",
        StatusIcon = { Enabled = "Shield", Disabled = "Warning" },
        Callback = function(state)
            AutoShoot.Humanizer = state
            table.clear(HumanizerLastLimb)
        end
    })

    Section:Slider({
        Name = "HitChance",
        Min = 0,
        Max = 100,
        Default = 100,
        Decimals = 1,
        Flag = "AutoShootHitChance",
        Callback = function(value) AutoShoot.HitChance = math.clamp(tonumber(value) or 100, 0, 100) end
    })

    Section:Toggle({
        Name = "Line to hit point",
        Default = true,
        Flag = "VisualsEnabled",
        Callback = function(State) 
            Tracer.Enabled = State 
            HitIndicator.Enabled = State
            if not State then Tracer:Clear(); HitIndicator:Clear() end
        end
    })

    local DoorsSection = UnsafeSub:Section({ Name = "DoorControl", Side = "Left" })
    DoorsSection:Toggle({
        Name = "ActivateAllDoors",
        Default = false,
        Flag = "AutoActivateAllDoors",
        StatusIcon = "Warning",
        Callback = SetDoorsEnabled
    })
    local Notice = UnsafeSub:Section({ Name = "Notes", Side = "Right" })
    Notice:Paragraph({
        Title = "Feature Risks",
        Content = [[Features in this tab may change client behavior, automate actions, trigger game interactions, or send network requests to the server.

These actions may be detected by the game and can lead to a kick, account restrictions, or a ban. Risk varies by feature and by the game's checks.

A green shield indicates that risk-reduction measures are active for the associated feature. These measures are intended to reduce detection risk, but do not guarantee protection from detection or account penalties.

An amber warning indicates that the associated feature carries risk. It may remain visible while the feature is disabled, as a reminder before use. A warning can also appear alongside a shield: risk-reduction measures do not remove all risk.

Only use automation where the game's rules allow it.]]
    })

    return Window
end

-- 5. Construct the menu after all boot steps have finished.
local WasSilent = Library.Silent
Library.Silent = true
local Built, BuildResult = Actions:Run("ui.commit", BuildMainUI, StepDuration)
Library.Silent = WasSilent

if not Built then
    BootState.Aborted = true
    table.insert(BootState.Errors, { Name = "ui.commit", Error = BuildResult })
    if Window then Window:SetOpen(false) end
    if Watermark then Watermark:SetVisible(false) end
    if Keybinds then Keybinds:SetVisible(false) end
    HitIndicator:Clear()
    Tracer:Clear()
    warn("[Nemesis] ui.commit: " .. tostring(BuildResult))
    Actions:Fail("ui.commit: " .. tostring(BuildResult), 15)
    Actions:SetTitle("ui.panic")
    return { Library = Library, Actions = Actions, Boot = BootState }
end

BootState.Complete = true
ReportSuccessfulLogin(AuthContext)
BootBackdrop:Hide()
SlideHUDPanels()
StartEquipStateWatcher()
if Chams.Enabled then ApplyChams(true) end
if AutoShoot.Enabled then StartDamageWatcher(); HookGunShot(); StartAutoShoot() end
Actions:SetTitle("Actions list")
Library:Thread(function()
    while BootAlive() do
        task.wait(1)
        if not BootAlive() then break end
        RefreshSCPTargets()
        BindEquipDamage()
        RefreshEquipState()
    end
end)
Library:Notification({
    Name = "Loaded",
    Description = "The library initialized successfully.",
    Icon = "sparkles",
    Duration = 3
})

return {
    Library = Library,
    Window = Window,
    Watermark = Watermark,
    Keybinds = Keybinds,
    Actions = Actions,
    Tabs = Tabs,
    Boot = BootState,
    AutoShoot = AutoShoot,
    Tracer = Tracer,
    HitIndicator = HitIndicator,
    Chams = Chams
}
