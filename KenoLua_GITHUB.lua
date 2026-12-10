if _G.JelyzxConnections then
    for _, conn in ipairs(_G.JelyzxConnections) do
        pcall(function() conn:Disconnect() end)
    end
end
_G.JelyzxConnections = {}

local Services = setmetatable({}, {
    __index = function(_, serviceName) return game:GetService(serviceName) end
})

local Players = Services.Players
local UserInputService = Services.UserInputService
local RunService = Services.RunService
local CoreGui = Services.CoreGui
local Workspace = Services.Workspace
local TweenService = Services.TweenService
local SoundService = Services.SoundService
local Lighting = Services.Lighting

local LocalPlayer = Players.LocalPlayer

-- KENO XYTER CONFIGURATION
-- Public settings only. Never place API secrets or private signing keys in this client file.
local KENO_CONFIG = {
    api_url = "https://kenoxyter.my.id/license-manager/api/validate.php",
    key_file = "KenoXyter_key.txt",
    max_key_length = 256,
    max_response_bytes = 65536,
}
local KENO_AUTHORIZED = false
local KENO_EXPIRES = nil -- unix timestamp; nil is accepted only for explicit permanent licenses.

local function kenoGetRequestFunction()
    if type(request) == "function" then return request end
    if type(http_request) == "function" then return http_request end
    if syn and type(syn.request) == "function" then return syn.request end
    if http and type(http.request) == "function" then return http.request end
    return nil
end

local function kenoValidate(keyText)
    keyText = tostring(keyText or ""):gsub("%s+", "")
    if keyText == "" or #keyText > KENO_CONFIG.max_key_length then
        return false, "\070\111\114\109\097\116\032\107\101\121\032\116\105\100\097\107\032\118\097\108\105\100\046"
    end

    local requestFn = kenoGetRequestFunction()
    if not requestFn then
        return false, "\069\120\101\099\117\116\111\114\032\116\105\100\097\107\032\109\101\110\121\101\100\105\097\107\097\110\032\072\084\084\080\032\114\101\113\117\101\115\116\046"
    end

    local nonce = tostring(math.random(100000, 999999)) .. "-" .. tostring(os.time())
    local payload = {
        username = LocalPlayer.Name,
        key = keyText,
        device_id = "rbx:" .. tostring(LocalPlayer.UserId),
        nonce = nonce
    }

    local okEncode, body = pcall(function()
        return Services.HttpService:JSONEncode(payload)
    end)
    if not okEncode or type(body) ~= "string" then
        return false, "\071\097\103\097\108\032\109\101\109\098\117\097\116\032\100\097\116\097\032\118\097\108\105\100\097\115\105\046"
    end

    local okRequest, response = pcall(function()
        return requestFn({
            Url = KENO_CONFIG.api_url,
            Method = "POST",
            Headers = {
                ["Content-Type"] = "application/json",
                ["Accept"] = "application/json"
            },
            Body = body
        })
    end)
    if not okRequest or type(response) ~= "table" then
        return false, "\075\111\110\101\107\115\105\032\107\101\032\115\101\114\118\101\114\032\108\105\115\101\110\115\105\032\103\097\103\097\108\046\032\067\111\098\097\032\108\097\103\105\046"
    end

    local statusCode = tonumber(response.StatusCode or response.Status or response.status_code)
    if statusCode and (statusCode < 200 or statusCode >= 300) then
        return false, "\083\101\114\118\101\114\032\108\105\115\101\110\115\105\032\109\101\110\103\101\109\098\097\108\105\107\097\110\032\072\084\084\080\032" .. tostring(statusCode) .. "."
    end

    local responseBody = response.Body or response.body
    if type(responseBody) ~= "string" or #responseBody == 0 or #responseBody > KENO_CONFIG.max_response_bytes then
        return false, "\082\101\115\112\111\110\115\032\115\101\114\118\101\114\032\107\111\115\111\110\103\032\097\116\097\117\032\117\107\117\114\097\110\110\121\097\032\116\105\100\097\107\032\118\097\108\105\100\046"
    end

    local okDecode, result = pcall(function()
        return Services.HttpService:JSONDecode(responseBody)
    end)
    if not okDecode or type(result) ~= "table" then
        return false, "\082\101\115\112\111\110\115\032\115\101\114\118\101\114\032\098\117\107\097\110\032\074\083\079\078\032\121\097\110\103\032\118\097\108\105\100\046"
    end

    if result.ok == true and result.status == "SUCCESS" then
        if result.permanent == true then
            KENO_EXPIRES = nil
        else
            local expiresAt = tonumber(result.expires_at)
            if not expiresAt or expiresAt <= os.time() then
                return false, "\083\101\114\118\101\114\032\116\105\100\097\107\032\109\101\109\098\101\114\105\107\097\110\032\109\097\115\097\032\097\107\116\105\102\032\108\105\115\101\110\115\105\032\121\097\110\103\032\118\097\108\105\100\046"
            end
            KENO_EXPIRES = expiresAt
        end
        return true, "\076\105\115\101\110\115\105\032\097\107\116\105\102\046"
    end

    local messages = {
        INVALID_KEY = "\075\101\121\032\116\105\100\097\107\032\100\105\116\101\109\117\107\097\110\046",
        KEY_DISABLED = "\075\101\121\032\100\105\110\111\110\097\107\116\105\102\107\097\110\032\111\108\101\104\032\097\100\109\105\110\046",
        EXPIRED = "\077\097\115\097\032\097\107\116\105\102\032\107\101\121\032\115\117\100\097\104\032\104\097\098\105\115\046",
        USERNAME_MISMATCH = "\075\101\121\032\100\105\098\117\097\116\032\117\110\116\117\107\032\117\115\101\114\110\097\109\101\032\082\111\098\108\111\120\032\108\097\105\110\046",
        DEVICE_MISMATCH = "\075\101\121\032\115\117\100\097\104\032\116\101\114\105\107\097\116\032\107\101\032\097\107\117\110\032\082\111\098\108\111\120\032\108\097\105\110\046\032\072\117\098\117\110\103\105\032\097\100\109\105\110\032\117\110\116\117\107\032\114\101\115\101\116\032\100\101\118\105\099\101\046",
        RATE_LIMITED = "\084\101\114\108\097\108\117\032\098\097\110\121\097\107\032\112\101\114\099\111\098\097\097\110\046\032\084\117\110\103\103\117\032\115\101\098\101\110\116\097\114\046",
        MISSING_FIELDS = "\068\097\116\097\032\118\097\108\105\100\097\115\105\032\116\105\100\097\107\032\108\101\110\103\107\097\112\046"
    }
    return false, messages[result.status] or ("\086\097\108\105\100\097\115\105\032\103\097\103\097\108\058\032" .. tostring(result.status or "UNKNOWN"))
end

local KENO_KEY_FILE = KENO_CONFIG.key_file
local function kenoReadSavedKey()
    local ok, data = pcall(function() return readfile and readfile(KENO_KEY_FILE) end)
    if ok and type(data) == "string" then return (data:gsub("%s+", "")) end
    return ""
end
local function kenoSaveKey(k)
    pcall(function() if writefile then writefile(KENO_KEY_FILE, k) end end)
end

local function kenoShowLicenseGate()
    local TweenService = Services.TweenService
    local guiParent = nil
    pcall(function() if gethui then guiParent = gethui() end end)
    if not guiParent then guiParent = CoreGui end
    if not guiParent then guiParent = LocalPlayer:WaitForChild("PlayerGui") end
    local oldGate = guiParent:FindFirstChild("KENO_XYTER_LICENSE_GATE")
    if oldGate then oldGate:Destroy() end

    -- ===== palet & helper =====
    local COL = {
        card    = Color3.fromRGB(10, 14, 26),
        field   = Color3.fromRGB(17, 24, 42),
        line    = Color3.fromRGB(36, 50, 82),
        blue    = Color3.fromRGB(59, 130, 246),
        crimson = Color3.fromRGB(239, 54, 74),
        green   = Color3.fromRGB(52, 211, 153),
        red     = Color3.fromRGB(248, 113, 113),
        text    = Color3.fromRGB(235, 241, 255),
        muted   = Color3.fromRGB(128, 146, 182),
        dim     = Color3.fromRGB(72, 90, 124),
    }

    local function new(class, props, parent)
        local obj = Instance.new(class)
        for k, v in pairs(props or {}) do obj[k] = v end
        obj.Parent = parent
        return obj
    end
    local function round(obj, r)
        return new("UICorner", {CornerRadius = UDim.new(0, r)}, obj)
    end
    local function tween(obj, t, props, style, dir)
        local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
        tw:Play()
        return tw
    end

    local CARD_W, CARD_H = 392, 286
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(900, 500)
    local fit = math.clamp(math.min((vp.X * 0.92) / CARD_W, (vp.Y * 0.9) / CARD_H), 0.55, 1)

    -- ===== layar =====
    local screen = new("ScreenGui", {
        Name = "KENO_XYTER_LICENSE_GATE",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 100,
    }, guiParent)

    local dim = new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(2, 5, 12),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, screen)
    tween(dim, 0.35, {BackgroundTransparency = 0.35})

    local card = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(CARD_W, CARD_H),
        BackgroundColor3 = COL.card,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, dim)
    round(card, 20)

    local scale = new("UIScale", {Scale = fit * 0.85}, card)
    tween(scale, 0.45, {Scale = fit}, Enum.EasingStyle.Back)

    -- border gradient berputar
    local stroke = new("UIStroke", {
        Thickness = 2,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Color = Color3.fromRGB(255, 255, 255),
    }, card)
    local strokeGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, COL.crimson),
            ColorSequenceKeypoint.new(0.5, COL.blue),
            ColorSequenceKeypoint.new(1, COL.crimson),
        }),
    }, stroke)
    task.spawn(function()
        while screen.Parent do
            strokeGrad.Rotation = (strokeGrad.Rotation + 2) % 360
            task.wait(0.03)
        end
    end)

    -- glow atas
    local glow = new("Frame", {
        Size = UDim2.new(1, 0, 0, 130),
        BackgroundColor3 = COL.blue,
        BorderSizePixel = 0,
    }, card)
    new("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.84),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, glow)

    -- ===== header =====
    local logo = new("Frame", {
        Position = UDim2.fromOffset(22, 20),
        Size = UDim2.fromOffset(38, 38),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
    }, card)
    round(logo, 11)
    new("UIGradient", {
        Rotation = 45,
        Color = ColorSequence.new(COL.crimson, COL.blue),
    }, logo)
    new("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        Text = "K",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 20,
    }, logo)

    new("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(70, 20),
        Size = UDim2.new(1, -92, 0, 22),
        Font = Enum.Font.GothamBlack,
        RichText = true,
        Text = '<font color="#ef364a">KENO</font> <font color="#3b82f6">XYTER</font>',
        TextSize = 20,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)
    new("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(70, 43),
        Size = UDim2.new(1, -92, 0, 14),
        Font = Enum.Font.GothamMedium,
        Text = "LICENSE VERIFICATION",
        TextColor3 = COL.muted,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)

    -- chip akun
    local chip = new("TextLabel", {
        Position = UDim2.fromOffset(22, 70),
        Size = UDim2.fromOffset(0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Color3.fromRGB(20, 29, 50),
        Font = Enum.Font.GothamMedium,
        Text = "Roblox  \u{2022}  " .. LocalPlayer.Name,
        TextColor3 = Color3.fromRGB(196, 210, 236),
        TextSize = 11,
    }, card)
    round(chip, 12)
    new("UIPadding", {
        PaddingLeft = UDim.new(0, 24),
        PaddingRight = UDim.new(0, 12),
    }, chip)
    local chipDot = new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, -15, 0.5, 0),
        Size = UDim2.fromOffset(6, 6),
        BackgroundColor3 = COL.green,
        BorderSizePixel = 0,
    }, chip)
    round(chipDot, 3)

    -- ===== input key =====
    new("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(24, 104),
        Size = UDim2.new(1, -48, 0, 12),
        Font = Enum.Font.GothamBold,
        Text = "LICENSE KEY",
        TextColor3 = COL.dim,
        TextSize = 9,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)

    local inputWrap = new("Frame", {
        Position = UDim2.fromOffset(22, 119),
        Size = UDim2.new(1, -44, 0, 42),
        BackgroundColor3 = COL.field,
        BorderSizePixel = 0,
    }, card)
    round(inputWrap, 12)
    local inputStroke = new("UIStroke", {Color = COL.line, Thickness = 1.2}, inputWrap)

    local canPaste = type(getclipboard) == "function"
    local input = new("TextBox", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, canPaste and -78 or -28, 1, 0),
        TextColor3 = Color3.fromRGB(255, 255, 255),
        PlaceholderText = "KX-XXXX-XXXXX",
        PlaceholderColor3 = Color3.fromRGB(90, 108, 144),
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Text = "",
    }, inputWrap)
    input.Focused:Connect(function()
        tween(inputStroke, 0.15, {Color = COL.blue})
    end)
    input.FocusLost:Connect(function()
        tween(inputStroke, 0.15, {Color = COL.line})
    end)

    if canPaste then
        local paste = new("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.fromOffset(54, 28),
            BackgroundColor3 = Color3.fromRGB(30, 43, 72),
            AutoButtonColor = true,
            Text = "PASTE",
            TextColor3 = COL.blue,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
        }, inputWrap)
        round(paste, 8)
        paste.Activated:Connect(function()
            local ok, txt = pcall(getclipboard)
            if ok and type(txt) == "string" then input.Text = (txt:gsub("%s+", "")) end
        end)
    end

    -- ===== tombol verifikasi =====
    -- Catatan: UIGradient ikut mewarnai TEKS milik TextButton itu sendiri,
    -- itu sebab tulisan "VERIFY KEY" dulu tidak kelihatan. Sekarang gradient
    -- ada di tombol (tanpa teks) dan tulisan ada di TextLabel anak yang terpisah.
    local button = new("TextButton", {
        Position = UDim2.fromOffset(22, 173),
        Size = UDim2.new(1, -44, 0, 44),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        AutoButtonColor = false,
        Text = "",
        ClipsDescendants = true,
    }, card)
    round(button, 12)
    local btnGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, COL.crimson),
            ColorSequenceKeypoint.new(1, COL.blue),
        }),
    }, button)
    local btnScale = new("UIScale", {Scale = 1}, button)

    -- kilau yang bergerak
    local shine = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.2, 0, 0.5, 0),
        Size = UDim2.new(0, 46, 2, 0),
        Rotation = 20,
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        ZIndex = 2,
    }, button)
    new("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.78),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, shine)
    task.spawn(function()
        while screen.Parent do
            shine.Position = UDim2.new(-0.2, 0, 0.5, 0)
            local tw = tween(shine, 1.1, {Position = UDim2.new(1.2, 0, 0.5, 0)}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
            tw.Completed:Wait()
            task.wait(1.6)
        end
    end)

    local btnLabel = new("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        Text = "VERIFY KEY",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 14,
        ZIndex = 3,
    }, button)
    new("UIStroke", {
        Thickness = 1,
        Color = Color3.fromRGB(10, 10, 40),
        Transparency = 0.45,
    }, btnLabel)

    button.MouseEnter:Connect(function()
        tween(btnScale, 0.15, {Scale = 1.02})
    end)
    button.MouseLeave:Connect(function()
        tween(btnScale, 0.15, {Scale = 1})
    end)
    button.MouseButton1Down:Connect(function()
        tween(btnScale, 0.08, {Scale = 0.97})
    end)
    button.MouseButton1Up:Connect(function()
        tween(btnScale, 0.12, {Scale = 1.02})
    end)

    -- ===== status =====
    local statusPill = new("Frame", {
        Position = UDim2.fromOffset(22, 227),
        Size = UDim2.new(1, -44, 0, 26),
        BackgroundColor3 = Color3.fromRGB(20, 29, 50),
        BackgroundTransparency = 0.2,
        BorderSizePixel = 0,
    }, card)
    round(statusPill, 9)
    local statusDot = new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 11, 0.5, 0),
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = COL.muted,
        BorderSizePixel = 0,
    }, statusPill)
    round(statusDot, 4)
    local status = new("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(26, 0),
        Size = UDim2.new(1, -34, 1, 0),
        Font = Enum.Font.GothamMedium,
        Text = "Masukkan key untuk melanjutkan.",
        TextColor3 = COL.muted,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, statusPill)

    new("TextLabel", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(22, 262),
        Size = UDim2.new(1, -44, 0, 14),
        Font = Enum.Font.Gotham,
        Text = "kenoxyter.my.id",
        TextColor3 = COL.dim,
        TextSize = 10,
    }, card)

    local function setStatus(text, kind)
        status.Text = text
        local c, bg = COL.muted, Color3.fromRGB(20, 29, 50)
        if kind == "ok" then
            c, bg = COL.green, Color3.fromRGB(14, 50, 44)
        elseif kind == "err" then
            c, bg = COL.red, Color3.fromRGB(58, 24, 34)
        elseif kind == "info" then
            c, bg = COL.blue, Color3.fromRGB(16, 30, 64)
        end
        tween(status, 0.15, {TextColor3 = c})
        tween(statusDot, 0.15, {BackgroundColor3 = c})
        tween(statusPill, 0.15, {BackgroundColor3 = bg})
    end

    local function shake()
        for i = 1, 6 do
            card.Position = UDim2.new(0.5, (i % 2 == 0) and 9 or -9, 0.5, 0)
            task.wait(0.04)
        end
        card.Position = UDim2.fromScale(0.5, 0.5)
    end

    -- ===== logika verifikasi (tidak diubah) =====
    local busy = false
    local function doVerify(keyText)
        if busy then return end
        keyText = tostring(keyText or ""):gsub("%s+", "")
        if keyText == "" then
            setStatus("Masukkan key terlebih dahulu.", "err")
            task.spawn(shake)
            return
        end
        busy = true
        btnLabel.Text = "MEMVERIFIKASI"
        tween(btnScale, 0.1, {Scale = 1})
        setStatus("Menghubungkan ke server lisensi...", "info")

        -- animasi titik-titik saat loading
        task.spawn(function()
            local n = 0
            while busy and screen.Parent do
                n = (n % 3) + 1
                btnLabel.Text = "MEMVERIFIKASI" .. string.rep(".", n)
                task.wait(0.3)
            end
        end)

        local valid, message = kenoValidate(keyText)
        busy = false
        if valid then
            kenoSaveKey(keyText)
            setStatus(message, "ok")
            btnLabel.Text = "AKSES DITERIMA"
            btnGrad.Color = ColorSequence.new(Color3.fromRGB(16, 185, 129), Color3.fromRGB(34, 211, 238))
            KENO_AUTHORIZED = true
            task.wait(0.6)
            tween(scale, 0.25, {Scale = fit * 0.9})
            tween(dim, 0.25, {BackgroundTransparency = 1})
            task.wait(0.28)
            screen:Destroy()
        else
            setStatus(message, "err")
            btnLabel.Text = "VERIFY KEY"
            task.spawn(shake)
        end
    end

    button.Activated:Connect(function() doVerify(input.Text) end)
    input.FocusLost:Connect(function(enter) if enter then doVerify(input.Text) end end)

    -- key tersimpan: otomatis diverifikasi
    local saved = kenoReadSavedKey()
    if saved ~= "" then
        input.Text = saved
        task.spawn(function()
            task.wait(0.6)
            if screen.Parent then doVerify(saved) end
        end)
    end

    repeat task.wait() until KENO_AUTHORIZED
end

kenoShowLicenseGate()
if not KENO_AUTHORIZED then return end

local function getGuiParent()
    local parent = nil
    pcall(function() if gethui then parent = gethui() end end)
    if not parent then
        pcall(function()
            if syn and syn.protect_gui then
                syn.protect_gui(CoreGui)
                parent = CoreGui
            end
        end)
    end
    return parent or (LocalPlayer:WaitForChild("PlayerGui", 5) or CoreGui)
end

local parentGui = getGuiParent()
local oldGui = parentGui:FindFirstChild("JELYZX_V20_FULL_GUI") or LocalPlayer.PlayerGui:FindFirstChild("JELYZX_V20_FULL_GUI")
if oldGui then oldGui:Destroy() end

-- ===== Countdown key (jalan mundur) =====
do
    local old = parentGui:FindFirstChild("KENO_LICENSE_TIMER")
    if old then old:Destroy() end
    local tg = Instance.new("ScreenGui")
    tg.Name = "KENO_LICENSE_TIMER"
    tg.ResetOnSpawn = false
    tg.IgnoreGuiInset = true
    tg.DisplayOrder = 50
    tg.Parent = parentGui
    local pill = Instance.new("TextLabel")
    pill.Size = UDim2.new(0, 150, 0, 22)
    pill.Position = UDim2.new(0.5, -75, 0, 6)
    pill.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
    pill.BackgroundTransparency = 0.25
    pill.TextColor3 = Color3.fromRGB(94, 234, 212)
    pill.Font = Enum.Font.GothamBold
    pill.TextSize = 11
    pill.Parent = tg
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    task.spawn(function()
        while tg.Parent do
            if not KENO_EXPIRES then
                pill.Text = "KEY: PERMANEN"
            else
                local left = KENO_EXPIRES - os.time()
                if left <= 0 then
                    pill.Text = "KEY HABIS"
                    pill.TextColor3 = Color3.fromRGB(248, 113, 113)
                    task.wait(1.5)
                    local g = parentGui:FindFirstChild("JELYZX_V20_FULL_GUI")
                    if g then g:Destroy() end
                    tg:Destroy()
                    break
                end
                local d = math.floor(left / 86400)
                local h = math.floor(left % 86400 / 3600)
                local m = math.floor(left % 3600 / 60)
                local sec = left % 60
                pill.Text = string.format("KEY %s%02d:%02d:%02d", d > 0 and (d .. "h ") or "", h, m, sec)
                pill.TextColor3 = left < 3600 and Color3.fromRGB(251, 191, 36) or Color3.fromRGB(94, 234, 212)
            end
            task.wait(1)
        end
    end)
end

-- ==================== KENO XYTER FEATURES ====================
if _G.JelyzxConnections then
    for _, conn in ipairs(_G.JelyzxConnections) do
        pcall(function() conn:Disconnect() end)
    end
end
_G.JelyzxConnections = {}

local Services = setmetatable({}, {
    __index = function(_, serviceName) return game:GetService(serviceName) end
})

local Players = Services.Players
local UserInputService = Services.UserInputService
local RunService = Services.RunService
local CoreGui = Services.CoreGui
local Workspace = Services.Workspace
local VirtualUser = Services.VirtualUser
local TweenService = Services.TweenService
local SoundService = Services.SoundService
local SetClipboard = setclipboard or toclipboard or function() end

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

local function getGuiParent()
    local parent = nil
    pcall(function() if gethui then parent = gethui() end end)
    if not parent then
        pcall(function()
            if syn and syn.protect_gui then
                syn.protect_gui(CoreGui)
                parent = CoreGui
            end
        end)
    end
    return parent or (LocalPlayer:WaitForChild("PlayerGui", 5) or CoreGui)
end

local parentGui = getGuiParent()
local oldGui = parentGui:FindFirstChild("JELYZX_V20_FULL_GUI") or LocalPlayer.PlayerGui:FindFirstChild("JELYZX_V20_FULL_GUI")
if oldGui then oldGui:Destroy() end

-- ASSETS ID UPDATED
local RAW_ID = "111989994218720"
local SHOWCASE_ID = "129775661697970"
local WA_ICON_ID = "129838440163232"
local LOGO_ICON_ID = "rbxassetid://111989994218720"
local LOGO_HIDE_ID = "rbxassetid://102976018150012"
local LOGO_CLOSE_ID = "rbxassetid://132261474823036"

local CUSTOM_LOGO_ID = "rbxthumb://type=Asset&id=" .. RAW_ID .. "&w=420&h=420"
local SHOWCASE_LOGO_ID = "rbxthumb://type=Asset&id=" .. SHOWCASE_ID .. "&w=420&h=420"
local WA_LOGO_ID = "rbxthumb://type=Asset&id=" .. WA_ICON_ID .. "&w=420&h=420"

-- SOUND SYSTEM
local function playSound(soundId, volume)
    task.spawn(function()
        local sound = Instance.new("Sound")
        sound.SoundId = "rbxassetid://" .. tostring(soundId)
        sound.Volume = volume or 0.5
        sound.Parent = SoundService
        sound:Play()
        sound.Ended:Connect(function()
            sound:Destroy()
        end)
    end)
end

local SOUND_UI_OPEN = "6112625298"
local SOUND_TOGGLE_ON = "8486683243"
local SOUND_TOGGLE_OFF = "131390520971848"

local ColorMap = {
    ["Biru Cyan"]  = Color3.fromRGB(0, 240, 255),
    ["Hijau Neon"] = Color3.fromRGB(0, 255, 150),
    ["Merah"]      = Color3.fromRGB(255, 45, 65),
    ["Kuning"]     = Color3.fromRGB(255, 220, 0),
    ["Ungu"]       = Color3.fromRGB(180, 50, 255),
    ["Pink Neon"]  = Color3.fromRGB(255, 20, 147),
    ["Oranye"]     = Color3.fromRGB(255, 140, 0),
    ["Putih"]      = Color3.fromRGB(255, 255, 255),
    ["Emas"]       = Color3.fromRGB(255, 215, 0),
    ["Lime"]       = Color3.fromRGB(50, 205, 50),
    ["Biru Tua"]   = Color3.fromRGB(30, 144, 255)
}

local State = {
    AimbotEnabled = false,
    AimbotHoldKey = false,
    MenuKey = Enum.KeyCode.Insert,
    AimbotKey = Enum.KeyCode.Insert,
    
    Smoothness = 0.15, 
    DirectLock = false,
    TargetPart = "Head",
    WallCheck = false,
    FOVRadius = 150,
    ShowFOV = false,
    FOVColor = Color3.fromRGB(0, 240, 255),
    Prediction = false, 
    PredictionMult = 0.01,
    LockColor = Color3.fromRGB(255, 30, 30),
    
    SpawnFullHealth = false,
    InvisibleMode = false,

    CustomCrosshair = false,
    CrosshairType = "Silang (+)",
    CrosshairColorName = "Hijau Neon",
    CrosshairColor = Color3.fromRGB(0, 255, 150),

    ESP_CornerBox = false,
    ESP_HealthBar = false,
    ESP_Skeleton = false,
    ESP_Tracers = false,
    ESP_TracerPos = "Bawah Tengah",
    ESP_HeadDots = false,
    ESP_Names = false,
    ESP_TeamCheck = false,
    ESP_MaxDistance = 999999,
    ESPColor = Color3.fromRGB(0, 240, 255),
    ESPRGB = false,

    ESP_GradientBox = false,
    ESP_FilledBox = false,

    HitboxExpander = false,
    HitboxSize = 15,

    HitMarker = false,
    HitSound = false,
    CustomHitSoundId = "8632670510",
    HitMarkerSize = 8,

    LYR360Enabled = false,
    LYR360Val = 135,
    LYRFisheyeDegree = 1.8,

    RealGepengEnabled = false,
    GepengRatio = 0.35,

    WalkSpeedVal = 50,
    JumpPowerVal = 50,
    NoclipEnabled = false,
    InfiniteJump = false,
    FlyEnabled = false,
    FlySpeed = 50,
    FlyUp = false,
    FlyDown = false,

    FreecamEnabled = false,
    FreecamSpeed = 50,
    FreecamSensitivity = 1,
    FreecamCFrame = CFrame.new(),
    FC_Fwd = false, FC_Bwd = false, FC_Left = false, FC_Right = false, FC_Up = false, FC_Down = false,

    SpectateEnabled = false,
    SpectateTargetIndex = 1,

    SmoothMovement = false,
    SmoothFactor = 0.25,
    FiveMBlink = false,
    BlinkIntensity = 15,
    RollingSpeed = 45,
    IsRolling = false,

    SpinBotEnabled = false,
    SpinSpeed = 30,

    AntiAFK = true,
    ScriptActive = true
}

local ColorGold = Color3.fromRGB(255, 215, 0)
local ColorGodmode = Color3.fromRGB(255, 0, 128)

local function isAdminPlayer(plr)
    if not plr then return false end
    if plr:GetRankInGroup(game.PlaceId) > 100 then return true end
    local name = plr.Name:lower()
    if name:find("admin") or name:find("mod") or name:find("owner") or name:find("dev") then return true end
    if plr.Character and (plr.Character:FindFirstChild("AdminTitle") or plr.Character:FindFirstChild("StaffTag")) then return true end
    return false
end

local function isGodmodePlayer(plr)
    if not plr or not plr.Character then return false end
    local hum = plr.Character:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    if hum.Health > hum.MaxHealth or hum.MaxHealth > 10000 then return true end
    if plr.Character:FindFirstChildOfClass("ForceField") then return true end
    return false
end

local CurrentActiveTarget = nil

-- GUI BASE
local gui = Instance.new("ScreenGui")
gui.Name = "JELYZX_V20_FULL_GUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = parentGui

-- FLOATING NOTIFICATION SYSTEM (UPGRADED HIGH-TECH LOOK)
local notificationHolder = Instance.new("Frame")
notificationHolder.Name = "NotificationContainer"
notificationHolder.Size = UDim2.new(0, 260, 1, -20)
notificationHolder.Position = UDim2.new(1, -270, 0, 10)
notificationHolder.BackgroundTransparency = 1
notificationHolder.Parent = gui

local notifLayout = Instance.new("UIListLayout")
notifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
notifLayout.SortOrder = Enum.SortOrder.LayoutOrder
notifLayout.Padding = UDim.new(0, 8)
notifLayout.Parent = notificationHolder

local function showNotification(title, msg, duration)
    duration = duration or 3
    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 54)
    card.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
    card.BackgroundTransparency = 0.15
    card.Position = UDim2.new(1.2, 0, 0, 0)
    card.ClipsDescendants = true
    card.Parent = notificationHolder
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

    local stroke = Instance.new("UIStroke", card)
    stroke.Color = Color3.fromRGB(255, 45, 65)
    stroke.Thickness = 1.2

    local accentLine = Instance.new("Frame")
    accentLine.Size = UDim2.new(0, 4, 1, 0)
    accentLine.BackgroundColor3 = Color3.fromRGB(0, 240, 255)
    accentLine.BorderSizePixel = 0
    accentLine.Parent = card

    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(1, -20, 0, 18)
    titleLbl.Position = UDim2.new(0, 12, 0, 6)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = title:upper()
    titleLbl.Font = Enum.Font.GothamBlack
    titleLbl.TextColor3 = Color3.fromRGB(0, 240, 255)
    titleLbl.TextSize = 10
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.Parent = card

    local msgLbl = Instance.new("TextLabel")
    msgLbl.Size = UDim2.new(1, -20, 0, 22)
    msgLbl.Position = UDim2.new(0, 12, 0, 22)
    msgLbl.BackgroundTransparency = 1
    msgLbl.Text = msg
    msgLbl.Font = Enum.Font.Gotham
    msgLbl.TextColor3 = Color3.fromRGB(240, 245, 255)
    msgLbl.TextSize = 9
    msgLbl.TextXAlignment = Enum.TextXAlignment.Left
    msgLbl.Parent = card

    local progress = Instance.new("Frame")
    progress.Size = UDim2.new(1, 0, 0, 2)
    progress.Position = UDim2.new(0, 0, 1, -2)
    progress.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
    progress.BorderSizePixel = 0
    progress.Parent = card

    TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, 0, 0, 0)
    }):Play()

    TweenService:Create(progress, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
        Size = UDim2.new(0, 0, 0, 2)
    }):Play()

    task.spawn(function()
        task.wait(duration)
        local exit = TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
            Position = UDim2.new(1.2, 0, 0, 0)
        })
        exit:Play()
        exit.Completed:Wait()
        card:Destroy()
    end)
end

-- HIT MARKER DRAWING & SYSTEM
local hitLines = {}
for i = 1, 4 do
    local l = Drawing.new("Line")
    l.Thickness = 1.5
    l.Color = Color3.fromRGB(255, 45, 65)
    l.Visible = false
    hitLines[i] = l
end

local function triggerHitMarker()
    if State.HitSound then
        playSound(State.CustomHitSoundId, 0.8)
    end
    if State.HitMarker then
        local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        local gap = 4
        local len = State.HitMarkerSize
        
        hitLines[1].From = Vector2.new(center.X - gap - len, center.Y - gap - len)
        hitLines[1].To = Vector2.new(center.X - gap, center.Y - gap)
        
        hitLines[2].From = Vector2.new(center.X + gap, center.Y - gap)
        hitLines[2].To = Vector2.new(center.X + gap + len, center.Y - gap - len)

        hitLines[3].From = Vector2.new(center.X - gap - len, center.Y + gap + len)
        hitLines[3].To = Vector2.new(center.X - gap, center.Y + gap)

        hitLines[4].From = Vector2.new(center.X + gap, center.Y + gap)
        hitLines[4].To = Vector2.new(center.X + gap + len, center.Y + gap + len)

        for _, l in ipairs(hitLines) do l.Visible = true end
        task.delay(0.15, function()
            for _, l in ipairs(hitLines) do l.Visible = false end
        end)
    end
end

-- DRAWING CROSSHAIR & FOV
local fovCircle = Drawing.new("Circle")
fovCircle.Thickness = 1.5
fovCircle.NumSides = 64
fovCircle.Filled = false
fovCircle.Transparency = 0.85
fovCircle.Color = State.FOVColor
fovCircle.Visible = State.ShowFOV

local chLines = {}
for i = 1, 4 do
    local l = Drawing.new("Line")
    l.Thickness = 1.5
    l.Visible = false
    chLines[i] = l
end

local chCircle = Drawing.new("Circle")
chCircle.Thickness = 1.5
chCircle.Filled = false
chCircle.Visible = false

local function hideAllCrosshair()
    for _, l in ipairs(chLines) do l.Visible = false end
    chCircle.Visible = false
end

-- FLY TOUCH UI
local flyControls = Instance.new("Frame")
flyControls.Name = "ModernFlyUI"
flyControls.Size = UDim2.new(0, 75, 0, 160)
flyControls.Position = UDim2.new(1, -90, 0.5, -80)
flyControls.BackgroundColor3 = Color3.fromRGB(12, 15, 24)
flyControls.BackgroundTransparency = 0.35
flyControls.Visible = false
flyControls.Parent = gui
Instance.new("UICorner", flyControls).CornerRadius = UDim.new(0, 16)

local flyStroke = Instance.new("UIStroke", flyControls)
flyStroke.Color = Color3.fromRGB(0, 240, 255)
flyStroke.Thickness = 1.5
flyStroke.Transparency = 0.3

local flyTitle = Instance.new("TextLabel")
flyTitle.Size = UDim2.new(1, 0, 0, 20)
flyTitle.Position = UDim2.new(0, 0, 0, 4)
flyTitle.BackgroundTransparency = 1
flyTitle.Text = "FLY SYSTEM"
flyTitle.Font = Enum.Font.GothamBlack
flyTitle.TextColor3 = Color3.fromRGB(200, 210, 230)
flyTitle.TextSize = 8
flyTitle.Parent = flyControls

local btnUp = Instance.new("TextButton")
btnUp.Size = UDim2.new(0, 61, 0, 60)
btnUp.Position = UDim2.new(0.5, -30, 0, 26)
btnUp.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
btnUp.BackgroundTransparency = 0.2
btnUp.Text = "▲\nUP"
btnUp.TextColor3 = Color3.fromRGB(0, 255, 170)
btnUp.Font = Enum.Font.GothamBlack
btnUp.TextSize = 11
btnUp.Parent = flyControls
Instance.new("UICorner", btnUp).CornerRadius = UDim.new(0, 12)

local btnDown = Instance.new("TextButton")
btnDown.Size = UDim2.new(0, 61, 0, 60)
btnDown.Position = UDim2.new(0.5, -30, 0, 92)
btnDown.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
btnDown.BackgroundTransparency = 0.2
btnDown.Text = "▼\nDOWN"
btnDown.TextColor3 = Color3.fromRGB(255, 55, 80)
btnDown.Font = Enum.Font.GothamBlack
btnDown.TextSize = 11
btnDown.Parent = flyControls
Instance.new("UICorner", btnDown).CornerRadius = UDim.new(0, 12)

btnUp.MouseButton1Down:Connect(function() State.FlyUp = true end)
btnUp.MouseButton1Up:Connect(function() State.FlyUp = false end)
btnUp.InputEnded:Connect(function() State.FlyUp = false end)
btnDown.MouseButton1Down:Connect(function() State.FlyDown = true end)
btnDown.MouseButton1Up:Connect(function() State.FlyDown = false end)
btnDown.InputEnded:Connect(function() State.FlyDown = false end)

-- FREECAM TOUCH UI OVERLAY
local freecamControls = Instance.new("Frame")
freecamControls.Name = "FreecamUI"
freecamControls.Size = UDim2.new(0, 160, 0, 160)
freecamControls.Position = UDim2.new(0, 20, 0.5, -80)
freecamControls.BackgroundColor3 = Color3.fromRGB(12, 15, 24)
freecamControls.BackgroundTransparency = 0.35
freecamControls.Visible = false
freecamControls.Parent = gui
Instance.new("UICorner", freecamControls).CornerRadius = UDim.new(0, 16)

local fcStroke = Instance.new("UIStroke", freecamControls)
fcStroke.Color = Color3.fromRGB(255, 45, 65)
fcStroke.Thickness = 1.5

local function createFCBtn(text, pos, size, pressFn, releaseFn)
    local b = Instance.new("TextButton")
    b.Size = size
    b.Position = pos
    b.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
    b.BackgroundTransparency = 0.2
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.Parent = freecamControls
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
    b.MouseButton1Down:Connect(pressFn)
    b.MouseButton1Up:Connect(releaseFn)
    b.InputEnded:Connect(releaseFn)
    return b
end

createFCBtn("▲", UDim2.new(0.35, 0, 0.08, 0), UDim2.new(0, 45, 0, 45), function() State.FC_Fwd = true end, function() State.FC_Fwd = false end)
createFCBtn("▼", UDim2.new(0.35, 0, 0.62, 0), UDim2.new(0, 45, 0, 45), function() State.FC_Bwd = true end, function() State.FC_Bwd = false end)
createFCBtn("◄", UDim2.new(0.05, 0, 0.35, 0), UDim2.new(0, 45, 0, 45), function() State.FC_Left = true end, function() State.FC_Left = false end)
createFCBtn("►", UDim2.new(0.65, 0, 0.35, 0), UDim2.new(0, 45, 0, 45), function() State.FC_Right = true end, function() State.FC_Right = false end)

local fcUpDownFrame = Instance.new("Frame")
fcUpDownFrame.Size = UDim2.new(0, 50, 0, 100)
fcUpDownFrame.Position = UDim2.new(0, 190, 0.5, -50)
fcUpDownFrame.BackgroundColor3 = Color3.fromRGB(12, 15, 24)
fcUpDownFrame.BackgroundTransparency = 0.35
fcUpDownFrame.Visible = false
fcUpDownFrame.Parent = gui
Instance.new("UICorner", fcUpDownFrame).CornerRadius = UDim.new(0, 12)

local fcUpBtn = Instance.new("TextButton")
fcUpBtn.Size = UDim2.new(0, 40, 0, 40)
fcUpBtn.Position = UDim2.new(0.5, -20, 0, 6)
fcUpBtn.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
fcUpBtn.Text = "UP"
fcUpBtn.TextColor3 = Color3.fromRGB(0, 255, 170)
fcUpBtn.Font = Enum.Font.GothamBold
fcUpBtn.TextSize = 9
fcUpBtn.Parent = fcUpDownFrame
Instance.new("UICorner", fcUpBtn).CornerRadius = UDim.new(0, 8)

local fcDownBtn = Instance.new("TextButton")
fcDownBtn.Size = UDim2.new(0, 40, 0, 54)
fcDownBtn.Position = UDim2.new(0.5, -20, 0, 54)
fcDownBtn.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
fcDownBtn.Text = "DN"
fcDownBtn.TextColor3 = Color3.fromRGB(255, 55, 80)
fcDownBtn.Font = Enum.Font.GothamBold
fcDownBtn.TextSize = 9
fcDownBtn.Parent = fcUpDownFrame
Instance.new("UICorner", fcDownBtn).CornerRadius = UDim.new(0, 8)

fcUpBtn.MouseButton1Down:Connect(function() State.FC_Up = true end)
fcUpBtn.MouseButton1Up:Connect(function() State.FC_Up = false end)
fcUpBtn.InputEnded:Connect(function() State.FC_Up = false end)
fcDownBtn.MouseButton1Down:Connect(function() State.FC_Down = true end)
fcDownBtn.MouseButton1Up:Connect(function() State.FC_Down = false end)
fcDownBtn.InputEnded:Connect(function() State.FC_Down = false end)

-- ADVANCED SPECTATE CARD UI
local spectateCard = Instance.new("Frame")
spectateCard.Name = "SpectateCard"
spectateCard.Size = UDim2.new(0, 230, 0, 80)
spectateCard.Position = UDim2.new(0.5, -115, 0.85, 0)
spectateCard.BackgroundColor3 = Color3.fromRGB(12, 15, 24)
spectateCard.BackgroundTransparency = 0.2
spectateCard.Visible = false
spectateCard.Parent = gui
Instance.new("UICorner", spectateCard).CornerRadius = UDim.new(0, 12)

local specStroke = Instance.new("UIStroke", spectateCard)
specStroke.Color = Color3.fromRGB(0, 240, 255)
specStroke.Thickness = 1.5

local specName = Instance.new("TextLabel")
specName.Size = UDim2.new(1, -20, 0, 20)
specName.Position = UDim2.new(0, 10, 0, 6)
specName.BackgroundTransparency = 1
specName.Text = "Target: None"
specName.Font = Enum.Font.GothamBlack
specName.TextColor3 = Color3.fromRGB(255, 255, 255)
specName.TextSize = 11
specName.Parent = spectateCard

local specInfo = Instance.new("TextLabel")
specInfo.Size = UDim2.new(1, -20, 0, 16)
specInfo.Position = UDim2.new(0, 10, 0, 26)
specInfo.BackgroundTransparency = 1
specInfo.Text = "HP: 100/100 | Dist: 0m"
specInfo.Font = Enum.Font.GothamMedium
specInfo.TextColor3 = Color3.fromRGB(0, 240, 255)
specInfo.TextSize = 9
specInfo.Parent = spectateCard

local specPrev = Instance.new("TextButton")
specPrev.Size = UDim2.new(0, 65, 0, 22)
specPrev.Position = UDim2.new(0, 10, 0, 48)
specPrev.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
specPrev.Text = "< PREV"
specPrev.TextColor3 = Color3.fromRGB(255, 255, 255)
specPrev.Font = Enum.Font.GothamBold
specPrev.TextSize = 8
specPrev.Parent = spectateCard
Instance.new("UICorner", specPrev).CornerRadius = UDim.new(0, 6)

local specNext = Instance.new("TextButton")
specNext.Size = UDim2.new(0, 65, 0, 22)
specNext.Position = UDim2.new(1, -75, 0, 48)
specNext.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
specNext.Text = "NEXT >"
specNext.TextColor3 = Color3.fromRGB(255, 255, 255)
specNext.Font = Enum.Font.GothamBold
specNext.TextSize = 8
specNext.Parent = spectateCard
Instance.new("UICorner", specNext).CornerRadius = UDim.new(0, 6)

local specHide = Instance.new("TextButton")
specHide.Size = UDim2.new(0, 65, 0, 22)
specHide.Position = UDim2.new(0.5, -32, 0, 48)
specHide.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
specHide.Text = "UNFOCUS"
specHide.TextColor3 = Color3.fromRGB(255, 255, 255)
specHide.Font = Enum.Font.GothamBold
specHide.TextSize = 8
specHide.Parent = spectateCard
Instance.new("UICorner", specHide).CornerRadius = UDim.new(0, 6)

-- MAIN UI PANEL
local main = Instance.new("Frame")
main.Size = UDim2.new(0, 0, 0, 0)
main.Position = UDim2.new(0.5, 0, 0.5, 0)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = Color3.fromRGB(11, 13, 20)
main.BackgroundTransparency = 0.25
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Visible = false
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local mainStroke = Instance.new("UIStroke", main)
mainStroke.Color = Color3.fromRGB(255, 45, 65)
mainStroke.Thickness = 1.8
mainStroke.Transparency = 0.15

-- FLOATING PARTICLES SYSTEM (BINTIK-BINTIK MELAYANG DI BACKGROUND)
local particleHolder = Instance.new("Frame")
particleHolder.Name = "ParticleHolder"
particleHolder.Size = UDim2.new(1, 0, 1, 0)
particleHolder.BackgroundTransparency = 1
particleHolder.ClipsDescendants = true
particleHolder.Parent = main

local particles = {}
for i = 1, 20 do
    local p = Instance.new("Frame")
    p.Size = UDim2.new(0, math.random(2, 4), 0, math.random(2, 4))
    p.Position = UDim2.new(math.random(), 0, math.random(), 0)
    p.BackgroundColor3 = (i % 2 == 0) and Color3.fromRGB(0, 240, 255) or Color3.fromRGB(255, 45, 65)
    p.BackgroundTransparency = math.random(3, 7) / 10
    p.BorderSizePixel = 0
    p.Parent = particleHolder
    Instance.new("UICorner", p).CornerRadius = UDim.new(1, 0)
    
    table.insert(particles, {
        Frame = p,
        SpeedY = math.random(10, 30) / 1000,
        SpeedX = (math.random(-10, 10)) / 1000
    })
end

local particleConn = RunService.RenderStepped:Connect(function()
    if not main.Visible then return end
    for _, pt in ipairs(particles) do
        local currentX = pt.Frame.Position.X.Scale
        local currentY = pt.Frame.Position.Y.Scale
        
        local newY = currentY - pt.SpeedY
        local newX = currentX + pt.SpeedX
        
        if newY < -0.05 then newY = 1.05 end
        if newX < -0.05 then newX = 1.05 elseif newX > 1.05 then newX = -0.05 end
        
        pt.Frame.Position = UDim2.new(newX, 0, newY, 0)
    end
end)
table.insert(_G.JelyzxConnections, particleConn)

-- OVERLAY INTRO
local introBg = Instance.new("Frame")
introBg.Name = "IntroOverlay"
introBg.Size = UDim2.new(1, 0, 1, 0)
introBg.BackgroundColor3 = Color3.fromRGB(3, 4, 7)
introBg.BackgroundTransparency = 0.1
introBg.BorderSizePixel = 0
introBg.Parent = gui

local introCard = Instance.new("Frame")
introCard.Size = UDim2.new(0, 380, 0, 210)
introCard.Position = UDim2.new(0.5, 0, 0.5, 0)
introCard.AnchorPoint = Vector2.new(0.5, 0.5)
introCard.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
introCard.BackgroundTransparency = 0.15
introCard.BorderSizePixel = 0
introCard.ClipsDescendants = false
introCard.Parent = introBg
Instance.new("UICorner", introCard).CornerRadius = UDim.new(0, 16)

local introStroke = Instance.new("UIStroke", introCard)
introStroke.Color = Color3.fromRGB(255, 45, 65)
introStroke.Thickness = 2
introStroke.Transparency = 0.2

local bgLogoOld = Instance.new("ImageLabel")
bgLogoOld.Size = UDim2.new(1, 0, 1, 0)
bgLogoOld.Position = UDim2.new(0, 0, 0, 0)
bgLogoOld.BackgroundTransparency = 1
bgLogoOld.Image = CUSTOM_LOGO_ID
bgLogoOld.ImageTransparency = 0.20 
bgLogoOld.ScaleType = Enum.ScaleType.Fit
bgLogoOld.Parent = introCard

local showcaseLogo = Instance.new("ImageLabel")
showcaseLogo.Size = UDim2.new(0, 0, 0, 0)
showcaseLogo.Position = UDim2.new(0.5, 0, 0, 2)
showcaseLogo.AnchorPoint = Vector2.new(0.5, 0)
showcaseLogo.BackgroundTransparency = 1
showcaseLogo.Image = SHOWCASE_LOGO_ID
showcaseLogo.ImageTransparency = 1
showcaseLogo.Parent = introCard

TweenService:Create(showcaseLogo, TweenInfo.new(1.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
    Size = UDim2.new(0, 56, 0, 56),
    ImageTransparency = 0
}):Play()

task.spawn(function()
    task.wait(1.2)
    while showcaseLogo and showcaseLogo.Parent do
        TweenService:Create(showcaseLogo, TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
            Size = UDim2.new(0, 60, 0, 60)
        }):Play()
        task.wait(1.0)
        TweenService:Create(showcaseLogo, TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
            Size = UDim2.new(0, 56, 0, 56)
        }):Play()
        task.wait(1.0)
    end
end)

local introTitle = Instance.new("TextLabel")
introTitle.Size = UDim2.new(1, 0, 0, 26)
introTitle.Position = UDim2.new(0, 0, 0, 62)
introTitle.BackgroundTransparency = 1
introTitle.Font = Enum.Font.GothamBlack
introTitle.Text = "<font color=\"#FFFFFF\">NOPAL</font> <font color=\"#FF2D41\">JLXC</font> <font color=\"#00F0FF\">SYSTEM</font>"
introTitle.RichText = true
introTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
introTitle.TextSize = 17
introTitle.Parent = introCard

local statusText = Instance.new("TextLabel")
statusText.Size = UDim2.new(1, 0, 0, 16)
statusText.Position = UDim2.new(0, 0, 0, 92)
statusText.BackgroundTransparency = 1
statusText.Font = Enum.Font.GothamBold
statusText.Text = "INITIALIZING ENGINE CORE..."
statusText.TextColor3 = Color3.fromRGB(0, 240, 255)
statusText.TextSize = 9.5
statusText.Parent = introCard

local barContainer = Instance.new("Frame")
barContainer.Size = UDim2.new(0, 300, 0, 12)
barContainer.Position = UDim2.new(0.5, -150, 0, 118)
barContainer.BackgroundColor3 = Color3.fromRGB(15, 18, 28)
barContainer.BorderSizePixel = 0
barContainer.Parent = introCard
Instance.new("UICorner", barContainer).CornerRadius = UDim.new(1, 0)

local barStroke = Instance.new("UIStroke", barContainer)
barStroke.Color = Color3.fromRGB(255, 45, 65)
barStroke.Thickness = 1.2
barStroke.Transparency = 0.4

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
barFill.BorderSizePixel = 0
barFill.ClipsDescendants = true
barFill.Parent = barContainer
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

local barGradient = Instance.new("UIGradient", barFill)
barGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 65)),
    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 120, 0)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 240, 255))
})

local percentText = Instance.new("TextLabel")
percentText.Size = UDim2.new(1, 0, 0, 16)
percentText.Position = UDim2.new(0, 0, 0, 138)
percentText.BackgroundTransparency = 1
percentText.Font = Enum.Font.GothamBlack
percentText.Text = "0%"
percentText.TextColor3 = Color3.fromRGB(220, 230, 255)
percentText.TextSize = 11
percentText.Parent = introCard

task.spawn(function()
    local steps = {
        {p = 0.25, t = "INITIALIZING ENGINE CORE...", d = 1.0},
        {p = 0.55, t = "INJECTING SMOOTH MOTION & FIVEM BLINK...", d = 1.1},
        {p = 0.85, t = "OPTIMIZING ESP & COMBAT SYSTEM...", d = 1.1},
        {p = 1.00, t = "SYSTEM READY! WELCOME NOPAL JLXC", d = 0.8}
    }

    local currentPercent = 0
    for _, step in ipairs(steps) do
        TweenService:Create(barFill, TweenInfo.new(step.d, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out), {
            Size = UDim2.new(step.p, 0, 1, 0)
        }):Play()
        statusText.Text = step.t
        
        local targetPercent = math.floor(step.p * 100)
        local startPercent = currentPercent
        local stepsCount = targetPercent - startPercent
        local delayPerStep = step.d / math.max(stepsCount, 1)

        task.spawn(function()
            for i = startPercent + 1, targetPercent do
                percentText.Text = i .. "%"
                currentPercent = i
                task.wait(delayPerStep)
            end
        end)
        
        task.wait(step.d)
    end
    
    task.wait(0.3)
    
    local closeIntro = TweenService:Create(introCard, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
        Size = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1
    })
    local fadeBg = TweenService:Create(introBg, TweenInfo.new(0.35), {BackgroundTransparency = 1})
    
    closeIntro:Play()
    fadeBg:Play()
    
    closeIntro.Completed:Wait()
    introBg:Destroy()
    
    main.Visible = true
    playSound(SOUND_UI_OPEN, 0.7)
    TweenService:Create(main, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, 420, 0, 260)
    }):Play()
    showNotification("NOPAL JLXC", "Script Successfully Loaded!", 3)
end)

-- TOP BAR & NAVIGATION
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 38)
topBar.BackgroundTransparency = 1
topBar.Parent = main

local logoHolder = Instance.new("Frame")
logoHolder.Size = UDim2.new(0, 28, 0, 28)
logoHolder.Position = UDim2.new(0, 8, 0.5, -14)
logoHolder.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
logoHolder.BorderSizePixel = 0
logoHolder.Parent = topBar
Instance.new("UICorner", logoHolder).CornerRadius = UDim.new(0, 6)

local logoIcon = Instance.new("ImageLabel")
logoIcon.Size = UDim2.new(1, 0, 1, 0)
logoIcon.BackgroundTransparency = 1
logoIcon.Image = LOGO_ICON_ID
logoIcon.Parent = logoHolder
Instance.new("UICorner", logoIcon).CornerRadius = UDim.new(0, 6)

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -140, 1, 0)
titleLbl.Position = UDim2.new(0, 42, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.Text = "NOPAL <font color=\"#FF2D41\">JLXC</font> <font color=\"#6C7B9B\">| BETA CPB JELYZX</font>"
titleLbl.RichText = true
titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLbl.TextSize = 10
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = topBar

-- TOMBOL CLOSE BARU (IMAGE ID 132261474823036)
local closeBtn = Instance.new("ImageButton")
closeBtn.Size = UDim2.new(0, 20, 0, 20)
closeBtn.Position = UDim2.new(1, -28, 0.5, -10)
closeBtn.BackgroundTransparency = 1
closeBtn.Image = LOGO_CLOSE_ID
closeBtn.Parent = topBar

-- TOMBOL MINIMIZE / HIDE BARU (IMAGE ID 102976018150012)
local minBtn = Instance.new("ImageButton")
minBtn.Size = UDim2.new(0, 20, 0, 20)
minBtn.Position = UDim2.new(1, -54, 0.5, -10)
minBtn.BackgroundTransparency = 1
minBtn.Image = LOGO_HIDE_ID
minBtn.Parent = topBar

-- SIDEBAR MENU (SCROLLABLE UNTUK TAB SANGAT BANYAK)
local sidebar = Instance.new("ScrollingFrame")
sidebar.Size = UDim2.new(0, 115, 1, -44)
sidebar.Position = UDim2.new(0, 8, 0, 42)
sidebar.BackgroundTransparency = 1
sidebar.ScrollBarThickness = 2
sidebar.ScrollBarImageColor3 = Color3.fromRGB(0, 240, 255)
sidebar.AutomaticCanvasSize = Enum.AutomaticSize.Y
sidebar.Parent = main

local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, 4)
sideLayout.Parent = sidebar

local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -135, 1, -48)
contentArea.Position = UDim2.new(0, 127, 0, 42)
contentArea.BackgroundTransparency = 1
contentArea.Parent = main

-- SEARCH BAR CONTAINER
local searchBoxFrame = Instance.new("Frame")
searchBoxFrame.Size = UDim2.new(1, 0, 0, 22)
searchBoxFrame.Position = UDim2.new(0, 0, 0, 0)
searchBoxFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
searchBoxFrame.BackgroundTransparency = 0.3
searchBoxFrame.Parent = contentArea
Instance.new("UICorner", searchBoxFrame).CornerRadius = UDim.new(0, 5)

local searchIcon = Instance.new("TextLabel")
searchIcon.Size = UDim2.new(0, 20, 1, 0)
searchIcon.BackgroundTransparency = 1
searchIcon.Text = "🔍"
searchIcon.TextSize = 9
searchIcon.Parent = searchBoxFrame

local searchInput = Instance.new("TextBox")
searchInput.Size = UDim2.new(1, -24, 1, 0)
searchInput.Position = UDim2.new(0, 22, 0, 0)
searchInput.BackgroundTransparency = 1
searchInput.PlaceholderText = "Quick Search Tab / Feature..."
searchInput.PlaceholderColor3 = Color3.fromRGB(120, 130, 155)
searchInput.Text = ""
searchInput.TextColor3 = Color3.fromRGB(255, 255, 255)
searchInput.Font = Enum.Font.GothamMedium
searchInput.TextSize = 8.5
searchInput.TextXAlignment = Enum.TextXAlignment.Left
searchInput.Parent = searchBoxFrame

local menuVisible = true
local function toggleMenuUI()
    menuVisible = not menuVisible
    sidebar.Visible = menuVisible
    contentArea.Visible = menuVisible
    TweenService:Create(main, TweenInfo.new(0.2), {
        Size = menuVisible and UDim2.new(0, 420, 0, 260) or UDim2.new(0, 420, 0, 38)
    }):Play()
end

minBtn.MouseButton1Click:Connect(toggleMenuUI)

local dragging, dragStart, startPos
topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true; dragStart = input.Position; startPos = main.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

local tabs = {}
local registeredElements = {}

local function createTab(name)
    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1, -4, 0, 24)
    tabBtn.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
    tabBtn.BackgroundTransparency = 0.4
    tabBtn.Text = name
    tabBtn.TextColor3 = Color3.fromRGB(140, 150, 175)
    tabBtn.Font = Enum.Font.GothamMedium
    tabBtn.TextSize = 8.5
    tabBtn.Parent = sidebar
    Instance.new("UICorner", tabBtn).CornerRadius = UDim.new(0, 5)

    local container = Instance.new("ScrollingFrame")
    container.Size = UDim2.new(1, 0, 1, -26)
    container.Position = UDim2.new(0, 0, 0, 26)
    container.BackgroundTransparency = 1
    container.ScrollBarThickness = 2
    container.ScrollBarImageColor3 = Color3.fromRGB(255, 45, 65)
    container.Visible = false
    container.Parent = contentArea
    container.AutomaticCanvasSize = Enum.AutomaticSize.Y

    local containerLayout = Instance.new("UIListLayout")
    containerLayout.Padding = UDim.new(0, 5)
    containerLayout.Parent = container

    tabBtn.MouseButton1Click:Connect(function()
        for _, t in pairs(tabs) do
            t.Btn.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
            t.Btn.BackgroundTransparency = 0.4
            t.Btn.TextColor3 = Color3.fromRGB(140, 150, 175)
            t.Container.Visible = false
        end
        tabBtn.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
        tabBtn.BackgroundTransparency = 0
        tabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        container.Visible = true
    end)

    table.insert(tabs, {Name = name, Btn = tabBtn, Container = container})
    if #tabs == 1 then
        tabBtn.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
        tabBtn.BackgroundTransparency = 0
        tabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        container.Visible = true
    end
    return container
end

-- QUICK SEARCH FILTER LOGIC
searchInput:GetPropertyChangedSignal("Text"):Connect(function()
    local query = searchInput.Text:lower()
    for _, item in ipairs(registeredElements) do
        if query == "" then
            item.Frame.Visible = true
        else
            if item.Text:lower():find(query) then
                item.Frame.Visible = true
            else
                item.Frame.Visible = false
            end
        end
    end
end)

local function addToggle(parent, text, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 24)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    table.insert(registeredElements, {Text = text, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.7, 0, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local switch = Instance.new("TextButton")
    switch.Size = UDim2.new(0, 30, 0, 14)
    switch.Position = UDim2.new(1, -34, 0.5, -7)
    switch.BackgroundColor3 = default and Color3.fromRGB(255, 45, 65) or Color3.fromRGB(30, 36, 50)
    switch.Text = ""
    switch.Parent = frame
    Instance.new("UICorner", switch).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size = UDim2.new(0, 10, 0, 10)
    dot.Position = default and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5)
    dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    dot.Parent = switch
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local state = default
    switch.MouseButton1Click:Connect(function()
        state = not state
        if state then playSound(SOUND_TOGGLE_ON, 0.6) else playSound(SOUND_TOGGLE_OFF, 0.6) end

        TweenService:Create(switch, TweenInfo.new(0.15), {BackgroundColor3 = state and Color3.fromRGB(255, 45, 65) or Color3.fromRGB(30, 36, 50)}):Play()
        TweenService:Create(dot, TweenInfo.new(0.15), {Position = state and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5)}):Play()
        showNotification("Setting Updated", text .. ": " .. (state and "ENABLED" or "DISABLED"), 2)
        callback(state)
    end)
end

local function addSlider(parent, text, min, max, default, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 30)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)

    table.insert(registeredElements, {Text = text, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.6, 0, 0, 12)
    lbl.Position = UDim2.new(0, 8, 0, 3)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local valInput = Instance.new("TextLabel")
    valInput.Size = UDim2.new(0.35, -8, 0, 12)
    valInput.Position = UDim2.new(0.65, 0, 0, 3)
    valInput.BackgroundTransparency = 1
    valInput.Text = tostring(default)
    valInput.Font = Enum.Font.GothamBold
    valInput.TextColor3 = Color3.fromRGB(255, 45, 65)
    valInput.TextSize = 9
    valInput.TextXAlignment = Enum.TextXAlignment.Right
    valInput.Parent = frame

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, -20, 0, 4)
    track.Position = UDim2.new(0, 10, 0, 20)
    track.BackgroundColor3 = Color3.fromRGB(28, 34, 48)
    track.BorderSizePixel = 0
    track.Parent = frame
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local pct = math.clamp((default - min) / (max - min), 0, 1)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(pct, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local fillGlow = Instance.new("ImageLabel")
    fillGlow.Size = UDim2.new(1, 10, 1, 10)
    fillGlow.Position = UDim2.new(0, -5, 0, -5)
    fillGlow.BackgroundTransparency = 1
    fillGlow.Image = "rbxassetid://5028857484"
    fillGlow.ImageColor3 = Color3.fromRGB(255, 45, 65)
    fillGlow.ImageTransparency = 0.6
    fillGlow.Parent = fill

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 10, 0, 10)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new(pct, 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.ZIndex = 2
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local knobStroke = Instance.new("UIStroke", knob)
    knobStroke.Color = Color3.fromRGB(255, 45, 65)
    knobStroke.Thickness = 1.5
    knobStroke.Transparency = 0.2

    local draggingBar = false
    local function update(inputX)
        local p = math.clamp((inputX - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        fill.Size = UDim2.new(p, 0, 1, 0)
        knob.Position = UDim2.new(p, 0, 0.5, 0)
        local v = math.floor(min + (max - min) * p)
        valInput.Text = tostring(v)
        callback(v)
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingBar = true
            TweenService:Create(knob, TweenInfo.new(0.1), {Size = UDim2.new(0, 12, 0, 12)}):Play()
            update(input.Position.X)
        end
    end)
    
    UserInputService.InputChanged:Connect(function(input)
        if draggingBar and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            update(input.Position.X)
        end
    end)
    
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            draggingBar = false
            TweenService:Create(knob, TweenInfo.new(0.1), {Size = UDim2.new(0, 10, 0, 10)}):Play()
        end
    end)
end

-- TEXT INPUT FIELD UNTUK CUSTOM SOUND ID
local function addTextBox(parent, text, defaultText, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 26)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    table.insert(registeredElements, {Text = text, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.55, 0, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local inputTxt = Instance.new("TextBox")
    inputTxt.Size = UDim2.new(0.4, 0, 0, 18)
    inputTxt.Position = UDim2.new(1, -105, 0.5, -9)
    inputTxt.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
    inputTxt.Text = defaultText
    inputTxt.TextColor3 = Color3.fromRGB(0, 240, 255)
    inputTxt.Font = Enum.Font.GothamBold
    inputTxt.TextSize = 8.5
    inputTxt.Parent = frame
    Instance.new("UICorner", inputTxt).CornerRadius = UDim.new(0, 4)

    inputTxt.FocusLost:Connect(function()
        callback(inputTxt.Text)
        showNotification("Hit Sound Updated", "Custom Sound ID set to " .. inputTxt.Text, 2)
    end)
end

local function addSelector(parent, text, options, defaultIndex, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 24)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    table.insert(registeredElements, {Text = text, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.45, 0, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 0, 16)
    btn.Position = UDim2.new(1, -104, 0.5, -8)
    btn.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
    btn.Text = options[defaultIndex] .. " ▼"
    btn.TextColor3 = Color3.fromRGB(255, 45, 65)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 8
    btn.Parent = frame
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

    local currIndex = defaultIndex
    btn.MouseButton1Click:Connect(function()
        currIndex = (currIndex % #options) + 1
        btn.Text = options[currIndex] .. " ▼"
        callback(options[currIndex])
    end)
end

local function addKeybind(parent, text, defaultKey, callback)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 26)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    table.insert(registeredElements, {Text = text, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.55, 0, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local bindBtn = Instance.new("TextButton")
    bindBtn.Size = UDim2.new(0, 75, 0, 18)
    bindBtn.Position = UDim2.new(1, -80, 0.5, -9)
    bindBtn.BackgroundColor3 = Color3.fromRGB(26, 32, 46)
    bindBtn.Text = defaultKey.Name
    bindBtn.TextColor3 = Color3.fromRGB(0, 240, 255)
    bindBtn.Font = Enum.Font.GothamBold
    bindBtn.TextSize = 8.5
    bindBtn.Parent = frame
    Instance.new("UICorner", bindBtn).CornerRadius = UDim.new(0, 4)

    local listening = false
    bindBtn.MouseButton1Click:Connect(function()
        listening = true
        bindBtn.Text = "..."
        bindBtn.TextColor3 = Color3.fromRGB(255, 220, 0)
    end)

    local conn = UserInputService.InputBegan:Connect(function(input, g)
        if listening and input.UserInputType == Enum.UserInputType.Keyboard then
            listening = false
            bindBtn.Text = input.KeyCode.Name
            bindBtn.TextColor3 = Color3.fromRGB(0, 240, 255)
            callback(input.KeyCode)
        end
    end)
    table.insert(_G.JelyzxConnections, conn)
end

local function addColorPalette(parent, titleText, colorListOptions, onColorSelect, onRainbowToggle)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, -6, 0, 68)
    frame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
    frame.BackgroundTransparency = 0.3
    frame.Parent = parent
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 5)

    table.insert(registeredElements, {Text = titleText, Frame = frame})

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -12, 0, 16)
    lbl.Position = UDim2.new(0, 8, 0, 4)
    lbl.BackgroundTransparency = 1
    lbl.Text = titleText
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextColor3 = Color3.fromRGB(220, 225, 240)
    lbl.TextSize = 9
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = frame

    local gridContainer = Instance.new("Frame")
    gridContainer.Size = UDim2.new(1, -16, 0, 42)
    gridContainer.Position = UDim2.new(0, 8, 0, 22)
    gridContainer.BackgroundTransparency = 1
    gridContainer.Parent = frame

    local gridLayout = Instance.new("UIGridLayout")
    gridLayout.CellSize = UDim2.new(0, 18, 0, 18)
    gridLayout.CellPadding = UDim2.new(0, 6, 0, 5)
    gridLayout.FillDirection = Enum.FillDirection.Horizontal
    gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
    gridLayout.Parent = gridContainer

    local activeStroke = nil

    local function selectColorBtn(btn, stroke, color, isRgb)
        if activeStroke then activeStroke.Enabled = false end
        activeStroke = stroke
        activeStroke.Enabled = true
        playSound(SOUND_TOGGLE_ON, 0.4)
        
        if isRgb then
            if onRainbowToggle then onRainbowToggle(true) end
        else
            if onRainbowToggle then onRainbowToggle(false) end
            if onColorSelect then onColorSelect(color) end
        end
    end

    for idx, item in ipairs(colorListOptions) do
        local colorBtn = Instance.new("TextButton")
        colorBtn.Size = UDim2.new(0, 18, 0, 18)
        colorBtn.BackgroundColor3 = item.Color
        colorBtn.Text = item.Name == "RGB" and "RGB KENOX" or ""
        colorBtn.TextSize = 9
        colorBtn.Parent = gridContainer
        Instance.new("UICorner", colorBtn).CornerRadius = UDim.new(1, 0)

        local btnStroke = Instance.new("UIStroke", colorBtn)
        btnStroke.Color = Color3.fromRGB(255, 255, 255)
        btnStroke.Thickness = 2
        btnStroke.Enabled = false

        if idx == 1 then
            selectColorBtn(colorBtn, btnStroke, item.Color, false)
        end

        colorBtn.MouseButton1Click:Connect(function()
            selectColorBtn(colorBtn, btnStroke, item.Color, item.Name == "RGB")
        end)
    end
end

-- TABS
local combatTab = createTab("Combat")
local espTab = createTab("ESP Config")
local resoTab = createTab("Resolusi")
local moveTab = createTab("Movement")
local configTab = createTab("Config")

local colorList = {"Biru Cyan", "Hijau Neon", "Merah", "Kuning", "Ungu", "Pink Neon", "Oranye", "Putih", "Emas", "Lime", "Biru Tua"}

local espPaletteList = {
    {Name = "Putih", Color = Color3.fromRGB(255, 255, 255)},
    {Name = "Merah", Color = Color3.fromRGB(255, 45, 65)},
    {Name = "Hijau Neon", Color = Color3.fromRGB(0, 255, 150)},
    {Name = "Biru Cyan", Color = Color3.fromRGB(0, 240, 255)},
    {Name = "Kuning", Color = Color3.fromRGB(255, 220, 0)},
    {Name = "Pink Neon", Color = Color3.fromRGB(255, 20, 147)},
    {Name = "Oranye", Color = Color3.fromRGB(255, 140, 0)},
    {Name = "Ungu", Color = Color3.fromRGB(180, 50, 255)},
    {Name = "Cyan Muda", Color = Color3.fromRGB(80, 220, 255)},
    {Name = "Magenta", Color = Color3.fromRGB(255, 0, 200)},
    {Name = "Lime", Color = Color3.fromRGB(50, 205, 50)},
    {Name = "Emas", Color = Color3.fromRGB(255, 215, 0)},
    {Name = "Biru Tua", Color = Color3.fromRGB(30, 144, 255)},
    {Name = "Pink Soft", Color = Color3.fromRGB(255, 150, 200)},
    {Name = "Hijau Tua", Color = Color3.fromRGB(0, 180, 80)},
    {Name = "RGB", Color = Color3.fromRGB(30, 30, 30)}
}

-- COMBAT TAB
addToggle(combatTab, "Camera Lock (Aimbot)", false, function(v) State.AimbotEnabled = v end)
addToggle(combatTab, "Instant Lock Mode", false, function(v) State.DirectLock = v end)
addSlider(combatTab, "Smoothness Speed", 1, 50, 5, function(v) State.Smoothness = v / 50 end)
addToggle(combatTab, "Movement Prediction", false, function(v) State.Prediction = v end)
addToggle(combatTab, "Wall Check (Ultra Presisi)", false, function(v) State.WallCheck = v end)
addSelector(combatTab, "Target Part", {"Head", "Torso", "HumanoidRootPart"}, 1, function(v) State.TargetPart = v end)
addToggle(combatTab, "Show FOV Circle", false, function(v) State.ShowFOV = v end)
addSlider(combatTab, "FOV Radius", 50, 1500, 150, function(v) State.FOVRadius = v end)
addSelector(combatTab, "Warna FOV Circle", colorList, 1, function(v)
    State.FOVColor = ColorMap[v] or Color3.fromRGB(0, 240, 255)
end)

addToggle(combatTab, "Hit Marker UI", false, function(v) State.HitMarker = v end)
addSlider(combatTab, "Hit Marker Size", 4, 20, 8, function(v) State.HitMarkerSize = v end)
addToggle(combatTab, "Hit Sound Feedback", false, function(v) State.HitSound = v end)
addTextBox(combatTab, "Custom Sound ID", "8632670510", function(v) State.CustomHitSoundId = v end)

addToggle(combatTab, "Invisible Mode (Full Ghost)", false, function(v) 
    State.InvisibleMode = v 
    if not v and LocalPlayer.Character then
        local myChar = LocalPlayer.Character
        for _, p in ipairs(myChar:GetDescendants()) do
            if p:IsA("BasePart") or p:IsA("Decal") or p:IsA("Texture") then
                if p.Name ~= "HumanoidRootPart" then 
                    p.Transparency = 0 
                    if p:IsA("BasePart") then p.LocalTransparencyModifier = 0 end
                end
            elseif p:IsA("BillboardGui") or p:IsA("SurfaceGui") then
                p.Enabled = true
            end
        end
    end
end)

addToggle(combatTab, "Show Custom Crosshair", false, function(v) State.CustomCrosshair = v end)
addSelector(combatTab, "Model Crosshair", {"Silang (+)", "Dot (.)", "Kotak (Square)", "X-Shape (X)", "Lingkaran (Circle)"}, 1, function(v) State.CrosshairType = v end)
addSelector(combatTab, "Warna Crosshair", colorList, 2, function(v)
    State.CrosshairColorName = v
    State.CrosshairColor = ColorMap[v] or Color3.fromRGB(0, 255, 150)
end)

addToggle(combatTab, "Hitbox Expander", false, function(v) State.HitboxExpander = v end)
addSlider(combatTab, "Hitbox Size", 0, 100, 15, function(v) State.HitboxSize = v end)
addToggle(combatTab, "Spawn Instant Full Health", false, function(v) State.SpawnFullHealth = v end)

-- ESP TAB
addToggle(espTab, "Precision Box ESP", false, function(v) State.ESP_CornerBox = v end)
addToggle(espTab, "Filled Animated Box ESP", false, function(v) State.ESP_FilledBox = v end)
addToggle(espTab, "Gradient Style ESP", false, function(v) State.ESP_GradientBox = v end)
addToggle(espTab, "Health Bar ESP", false, function(v) State.ESP_HealthBar = v end)
addToggle(espTab, "Skeleton ESP", false, function(v) State.ESP_Skeleton = v end)
addToggle(espTab, "Snapline Tracer", false, function(v) State.ESP_Tracers = v end)
addSelector(espTab, "Posisi Line Tracer", {"Bawah Tengah", "Tengah Tengah", "Atas Tengah"}, 1, function(v) State.ESP_TracerPos = v end)

addColorPalette(espTab, "Cor do ESP / Warna ESP", espPaletteList, function(selectedColor)
    State.ESPColor = selectedColor
end, function(isRainbow)
    State.ESPRGB = isRainbow
end)

addToggle(espTab, "Head Dot ESP", false, function(v) State.ESP_HeadDots = v end)
addToggle(espTab, "Overhead Name", false, function(v) State.ESP_Names = v end)
addToggle(espTab, "Team Check", false, function(v) State.ESP_TeamCheck = v end)

-- RESO TAB
addToggle(resoTab, "Mode Gepeng FiveM Real", false, function(v) 
    State.RealGepengEnabled = v 
    if not v and not State.LYR360Enabled then Camera.FieldOfView = 70 end
end)
addSlider(resoTab, "Tingkat Gepeng Ekstrem", 10, 80, 35, function(v) 
    State.GepengRatio = v / 100 
end)

addToggle(resoTab, "Mode LYR 360%", false, function(v) 
    State.LYR360Enabled = v 
    if not v and not State.RealGepengEnabled then Camera.FieldOfView = 70 end
end)
addSlider(resoTab, "FOVs 360 Wide", 80, 160, 135, function(v) 
    State.LYR360Val = v 
end)
addSlider(resoTab, "Curvature / Fisheye Roll", 1, 30, 18, function(v) 
    State.LYRFisheyeDegree = v / 10
end)

-- MOVEMENT & UTILITY TAB
addSlider(moveTab, "Walk Speed", 16, 500, 50, function(v) State.WalkSpeedVal = v end)
addSlider(moveTab, "Jump Power", 50, 1000, 100, function(v) State.JumpPowerVal = v end)

addToggle(moveTab, "Super Smooth Movement", false, function(v) State.SmoothMovement = v end)
addSlider(moveTab, "Smoothness Factor", 1, 50, 25, function(v) State.SmoothFactor = v / 100 end)

addToggle(moveTab, "FiveM Blink (POV Musuh)", false, function(v) State.FiveMBlink = v end)
addSlider(moveTab, "Blink Intensity (Lag)", 5, 50, 15, function(v) State.BlinkIntensity = v end)

addToggle(moveTab, "Infinite Jump", false, function(v) State.InfiniteJump = v end)
addToggle(moveTab, "Noclip Mode", false, function(v) State.NoclipEnabled = v end)
addToggle(moveTab, "Fly Mode UI (Hover Presisi)", false, function(v) 
    State.FlyEnabled = v 
    flyControls.Visible = v
end)
addSlider(moveTab, "Fly Speed", 20, 500, 100, function(v) State.FlySpeed = v end)

-- FREECAM & ADVANCED SPECTATE
addToggle(moveTab, "Freecam Mode (Touch UI)", false, function(v)
    State.FreecamEnabled = v
    freecamControls.Visible = v
    fcUpDownFrame.Visible = v
    if v then
        State.FreecamCFrame = Camera.CFrame
        Camera.CameraType = Enum.CameraType.Scriptable
    else
        Camera.CameraType = Enum.CameraType.Custom
    end
end)
addSlider(moveTab, "Freecam Speed", 10, 300, 50, function(v) State.FreecamSpeed = v end)

addToggle(moveTab, "Advanced Spectate Engine", false, function(v)
    State.SpectateEnabled = v
    spectateCard.Visible = v
    if not v then
        Camera.CameraSubject = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    end
end)

addToggle(moveTab, "Spinbot Karakter (Muter)", false, function(v) State.SpinBotEnabled = v end)
addSlider(moveTab, "Kecepatan Muter (Spin)", 10, 300, 50, function(v) State.SpinSpeed = v end)

-- CONFIG TAB
addKeybind(configTab, "Tecla do Menu (Menu Key)", Enum.KeyCode.Insert, function(key)
    State.MenuKey = key
end)

addKeybind(configTab, "Tecla do Aimbot (Aimbot Key)", Enum.KeyCode.Insert, function(key)
    State.AimbotKey = key
end)

-- PLAYER PROFILE CARD
local profileCard = Instance.new("Frame")
profileCard.Size = UDim2.new(1, -6, 0, 54)
profileCard.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
profileCard.BackgroundTransparency = 0.12
profileCard.Parent = configTab
Instance.new("UICorner", profileCard).CornerRadius = UDim.new(0, 6)

local pImg = Instance.new("ImageLabel")
pImg.Size = UDim2.new(0, 38, 0, 38)
pImg.Position = UDim2.new(0, 8, 0.5, -19)
pImg.BackgroundColor3 = Color3.fromRGB(25, 30, 45)
pImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150"
pImg.Parent = profileCard
Instance.new("UICorner", pImg).CornerRadius = UDim.new(1, 0)

local pName = Instance.new("TextLabel")
pName.Size = UDim2.new(1, -55, 0, 16)
pName.Position = UDim2.new(0, 52, 0, 8)
pName.BackgroundTransparency = 1
pName.Text = LocalPlayer.DisplayName .. "  •  @" .. LocalPlayer.Name
pName.Font = Enum.Font.GothamBold
pName.TextColor3 = Color3.fromRGB(255, 255, 255)
pName.TextSize = 9.5
pName.TextXAlignment = Enum.TextXAlignment.Left
pName.Parent = profileCard

local pStatus = Instance.new("TextLabel")
pStatus.Size = UDim2.new(1, -55, 0, 14)
pStatus.Position = UDim2.new(0, 52, 0, 26)
pStatus.BackgroundTransparency = 1
pStatus.Text = "● ACTIVE  |  USER ID: " .. tostring(LocalPlayer.UserId)
pStatus.Font = Enum.Font.GothamMedium
pStatus.TextColor3 = Color3.fromRGB(0, 255, 150)
pStatus.TextSize = 8.5
pStatus.TextXAlignment = Enum.TextXAlignment.Left
pStatus.Parent = profileCard

-- WHATSAPP CHANNEL CARD
local waCard = Instance.new("Frame")
waCard.Size = UDim2.new(1, -6, 0, 48)
waCard.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
waCard.BackgroundTransparency = 0.12
waCard.Parent = configTab
Instance.new("UICorner", waCard).CornerRadius = UDim.new(0, 6)

local waIconHolder = Instance.new("Frame")
waIconHolder.Size = UDim2.new(0, 32, 0, 32)
waIconHolder.Position = UDim2.new(0, 8, 0.5, -16)
waIconHolder.BackgroundColor3 = Color3.fromRGB(20, 30, 25)
waIconHolder.BorderSizePixel = 0
waIconHolder.Parent = waCard
Instance.new("UICorner", waIconHolder).CornerRadius = UDim.new(0, 6)

local waImg = Instance.new("ImageLabel")
waImg.Size = UDim2.new(1, -4, 1, -4)
waImg.Position = UDim2.new(0, 2, 0, 2)
waImg.BackgroundTransparency = 1
waImg.Image = WA_LOGO_ID
waImg.Parent = waIconHolder
Instance.new("UICorner", waImg).CornerRadius = UDim.new(0, 4)

local waTitle = Instance.new("TextLabel")
waTitle.Size = UDim2.new(1, -125, 0, 16)
waTitle.Position = UDim2.new(0, 46, 0, 8)
waTitle.BackgroundTransparency = 1
waTitle.Text = "Saluran WhatsApp"
waTitle.Font = Enum.Font.GothamBold
waTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
waTitle.TextSize = 9.5
waTitle.TextXAlignment = Enum.TextXAlignment.Left
waTitle.Parent = waCard

local waSubText = Instance.new("TextLabel")
waSubText.Size = UDim2.new(1, -125, 0, 14)
waSubText.Position = UDim2.new(0, 46, 0, 24)
waSubText.BackgroundTransparency = 1
waSubText.Text = "Klik untuk menyalin tautan"
waSubText.Font = Enum.Font.GothamMedium
waSubText.TextColor3 = Color3.fromRGB(150, 160, 180)
waSubText.TextSize = 7.5
waSubText.TextXAlignment = Enum.TextXAlignment.Left
waSubText.Parent = waCard

local waCopyBtn = Instance.new("TextButton")
waCopyBtn.Size = UDim2.new(0, 65, 0, 24)
waCopyBtn.Position = UDim2.new(1, -72, 0.5, -12)
waCopyBtn.BackgroundColor3 = Color3.fromRGB(37, 211, 102)
waCopyBtn.Text = "COPY"
waCopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
waCopyBtn.Font = Enum.Font.GothamBlack
waCopyBtn.TextSize = 9
waCopyBtn.Parent = waCard
Instance.new("UICorner", waCopyBtn).CornerRadius = UDim.new(0, 6)

waCopyBtn.MouseButton1Click:Connect(function()
    SetClipboard("https://whatsapp.com/channel/0029VbC9yKk3WHTOatMIGM0X")
    waCopyBtn.Text = "COPIED!"
    waCopyBtn.BackgroundColor3 = Color3.fromRGB(0, 240, 255)
    task.wait(2)
    waCopyBtn.Text = "COPY"
    waCopyBtn.BackgroundColor3 = Color3.fromRGB(37, 211, 102)
end)

-- LOCAL CONFIG MANAGER: stores only user-facing numeric/toggle preferences.
local CONFIG_FILE = "KenoXyter_Config_v2.json"
local configFields = {
    "ShowFOV", "FOVRadius", "HitMarker", "HitSound", "HitMarkerSize",
    "CustomCrosshair", "ESP_CornerBox", "ESP_HealthBar", "ESP_Skeleton",
    "ESP_Tracers", "ESP_HeadDots", "ESP_Names", "ESPRGB",
    "WalkSpeedVal", "JumpPowerVal", "SmoothMovement", "SmoothFactor",
    "FlySpeed", "FreecamSpeed", "SpinSpeed", "AntiAFK"
}

local function buildConfigPayload()
    local payload = {version = 2, saved_at = os.time(), settings = {}}
    for _, field in ipairs(configFields) do
        local value = State[field]
        if type(value) == "boolean" or type(value) == "number" then
            payload.settings[field] = value
        end
    end
    return payload
end

local function saveLocalConfig()
    if type(writefile) ~= "function" then
        return false, "Executor tidak mendukung penyimpanan file."
    end
    local ok, encoded = pcall(function()
        return Services.HttpService:JSONEncode(buildConfigPayload())
    end)
    if not ok then return false, "Gagal mengubah konfigurasi ke JSON." end
    local wrote = pcall(function() writefile(CONFIG_FILE, encoded) end)
    if not wrote then return false, "Gagal menulis file konfigurasi." end
    return true, "Konfigurasi berhasil disimpan."
end

local function loadLocalConfig()
    if type(readfile) ~= "function" or type(isfile) == "function" and not isfile(CONFIG_FILE) then
        return false, "File konfigurasi belum tersedia."
    end
    local ok, decoded = pcall(function()
        return Services.HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if not ok or type(decoded) ~= "table" or type(decoded.settings) ~= "table" then
        return false, "File konfigurasi rusak atau formatnya tidak cocok."
    end
    for _, field in ipairs(configFields) do
        local value = decoded.settings[field]
        if value ~= nil then
            local current = State[field]
            if type(value) == type(current) then State[field] = value end
        end
    end
    return true, "Konfigurasi berhasil dimuat."
end

local function addConfigAction(label, color, x, callback)
    local button = Instance.new("TextButton")
    button.Size = UDim2.new(0, 96, 0, 27)
    button.Position = UDim2.new(0, x, 0, 0)
    button.BackgroundColor3 = color
    button.BorderSizePixel = 0
    button.Text = label
    button.TextColor3 = Color3.fromRGB(255, 255, 255)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 9
    button.Parent = configActions
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)
    button.MouseButton1Click:Connect(callback)
    return button
end

local configActions = Instance.new("Frame")
configActions.Name = "ConfigActions"
configActions.Size = UDim2.new(1, -6, 0, 32)
configActions.BackgroundTransparency = 1
configActions.Parent = configTab
local configStatus = Instance.new("TextLabel")
configStatus.Size = UDim2.new(1, -6, 0, 22)
configStatus.BackgroundTransparency = 1
configStatus.Text = "CONFIG  •  LOCAL DEVICE"
configStatus.TextColor3 = Color3.fromRGB(130, 150, 180)
configStatus.Font = Enum.Font.GothamMedium
configStatus.TextSize = 8
configStatus.TextXAlignment = Enum.TextXAlignment.Left
configStatus.Parent = configTab

local saveConfigBtn = addConfigAction("SAVE CONFIG", Color3.fromRGB(0, 145, 125), 0, function()
    local ok, message = saveLocalConfig()
    configStatus.Text = (ok and "✓ " or "! ") .. message
    configStatus.TextColor3 = ok and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(255, 125, 125)
end)
local loadConfigBtn = addConfigAction("LOAD CONFIG", Color3.fromRGB(40, 105, 180), 101, function()
    local ok, message = loadLocalConfig()
    configStatus.Text = (ok and "✓ " or "! ") .. message
    configStatus.TextColor3 = ok and Color3.fromRGB(0, 255, 170) or Color3.fromRGB(255, 125, 125)
end)

-- GLOBAL KEYBIND EVENT HANDLER FOR PC/LAPTOP
local globalKeyConn = UserInputService.InputBegan:Connect(function(input, g)
    if g or not State.ScriptActive then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == State.MenuKey then
            toggleMenuUI()
        end
        if input.KeyCode == State.AimbotKey then
            State.AimbotHoldKey = true
            State.AimbotEnabled = true
            State.DirectLock = true
            State.WallCheck = true
            State.FOVRadius = 50
        end
    end
end)
table.insert(_G.JelyzxConnections, globalKeyConn)

local globalKeyEndedConn = UserInputService.InputEnded:Connect(function(input, g)
    if not State.ScriptActive then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == State.AimbotKey and State.AimbotHoldKey then
            State.AimbotHoldKey = false
            State.AimbotEnabled = false
        end
    end
end)
table.insert(_G.JelyzxConnections, globalKeyEndedConn)

-- FREECAM ROTATION TOUCH LOGIC
local isTouchDragging = false
local lastTouchPos = Vector2.new()
UserInputService.TouchStarted:Connect(function(touch, g)
    if not g and State.FreecamEnabled then
        isTouchDragging = true
        lastTouchPos = touch.Position
    end
end)
UserInputService.TouchMoved:Connect(function(touch, g)
    if isTouchDragging and State.FreecamEnabled then
        local delta = touch.Position - lastTouchPos
        lastTouchPos = touch.Position
        local yaw = -delta.X * 0.004 * State.FreecamSensitivity
        local pitch = -delta.Y * 0.004 * State.FreecamSensitivity
        State.FreecamCFrame = State.FreecamCFrame * CFrame.Angles(pitch, yaw, 0)
    end
end)
UserInputService.TouchEnded:Connect(function() isTouchDragging = false end)

-- SPECTATE NAVIGATION LOGIC
local function updateSpectateTarget(dir)
    local plrs = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character and p.Character:FindFirstChildOfClass("Humanoid") then
            table.insert(plrs, p)
        end
    end
    if #plrs == 0 then return end
    State.SpectateTargetIndex = State.SpectateTargetIndex + dir
    if State.SpectateTargetIndex > #plrs then State.SpectateTargetIndex = 1 end
    if State.SpectateTargetIndex < 1 then State.SpectateTargetIndex = #plrs end
    local targetPlr = plrs[State.SpectateTargetIndex]
    if targetPlr and targetPlr.Character then
        local hum = targetPlr.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            Camera.CameraSubject = hum
            specName.Text = "Target: " .. targetPlr.Name
            local hp = math.floor(hum.Health)
            local maxHp = math.floor(hum.MaxHealth)
            local dist = 0
            if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and targetPlr.Character:FindFirstChild("HumanoidRootPart") then
                dist = math.floor((LocalPlayer.Character.HumanoidRootPart.Position - targetPlr.Character.HumanoidRootPart.Position).Magnitude)
            end
            specInfo.Text = string.format("HP: %d/%d | Dist: %dm", hp, maxHp, dist)
        end
    end
end

specPrev.MouseButton1Click:Connect(function() updateSpectateTarget(-1) end)
specNext.MouseButton1Click:Connect(function() updateSpectateTarget(1) end)
specHide.MouseButton1Click:Connect(function()
    Camera.CameraSubject = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    specName.Text = "Target: Focused Self"
end)

-- KEYBIND ROLLING (TOMBOL 'C')
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed or not State.ScriptActive then return end
    if input.KeyCode == Enum.KeyCode.C and not State.IsRolling then
        local char = LocalPlayer.Character
        if char then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.MoveDirection.Magnitude > 0 then
                State.IsRolling = true
                task.spawn(function()
                    local moveDir = hum.MoveDirection
                    for i = 1, 10 do
                        hrp.CFrame = hrp.CFrame + (moveDir * (State.RollingSpeed / 10))
                        task.wait(0.01)
                    end
                    State.IsRolling = false
                end)
            end
        end
    end
end)

local function getCurrentColor()
    return State.ESPRGB and Color3.fromHSV((tick() % 3) / 3, 1, 1) or State.ESPColor
end

local function getExactTargetPart(character)
    if not character then return nil end
    local selected = State.TargetPart
    if selected == "Head" then
        return character:FindFirstChild("Head")
    elseif selected == "Torso" then
        return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart")
    else
        return character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("UpperTorso") or character:FindFirstChild("Head")
    end
end

-- WALL CHECK
local function checkWallObstructionBrutal(targetPart)
    if not targetPart or not targetPart.Parent then return false end
    local char = targetPart.Parent
    local camPos = Camera.CFrame.Position

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = {LocalPlayer.Character, char, Camera}
    rayParams.IgnoreWater = true

    local checkPoints = {targetPart.Position}
    local head = char:FindFirstChild("Head")
    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")

    if head and head ~= targetPart then table.insert(checkPoints, head.Position) end
    if torso and torso ~= targetPart then table.insert(checkPoints, torso.Position) end

    for _, point in ipairs(checkPoints) do
        local rayResult = Workspace:Raycast(camPos, point - camPos, rayParams)
        if not rayResult then return true end
    end
    return false
end

local function isCharacterAlive(char)
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then return false end
    return true
end

local function isTargetValidForAimbot(targetPart)
    if not targetPart or not targetPart.Parent then return false end
    local char = targetPart.Parent
    if not isCharacterAlive(char) then return false end

    local plr = Players:GetPlayerFromCharacter(char)
    if plr and State.ESP_TeamCheck and plr.Team == LocalPlayer.Team then return false end

    local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
    if not onScreen or screenPos.Z <= 0 then return false end

    local viewportCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    if (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude > State.FOVRadius then return false end
    
    if State.WallCheck and not checkWallObstructionBrutal(targetPart) then return false end

    return true
end

local function getBestTargetBrutal()
    if CurrentActiveTarget and isTargetValidForAimbot(CurrentActiveTarget) then return CurrentActiveTarget end
    local viewportCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local closestPart, minDistance = nil, State.FOVRadius

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            if State.ESP_TeamCheck and plr.Team == LocalPlayer.Team then continue end
            local targetPart = getExactTargetPart(plr.Character)
            
            if targetPart and isTargetValidForAimbot(targetPart) then
                local screenPos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
                if onScreen and screenPos.Z > 0 then
                    local distFromCenter = (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude
                    if distFromCenter < minDistance then
                        closestPart = targetPart; minDistance = distFromCenter
                    end
                end
            end
        end
    end
    CurrentActiveTarget = closestPart
    return closestPart
end

-- SPAWN FULL HEALTH
local function applyFullHealthOnSpawn(character)
    if not character then return end
    local hum = character:WaitForChild("Humanoid", 5)
    if hum and State.SpawnFullHealth then hum.Health = hum.MaxHealth end
end

if LocalPlayer.Character then applyFullHealthOnSpawn(LocalPlayer.Character) end
table.insert(_G.JelyzxConnections, LocalPlayer.CharacterAdded:Connect(applyFullHealthOnSpawn))

-- ESP ENGINE
local ESPObjects = {}
local function createDrawing(class, properties)
    local obj = Drawing.new(class)
    for prop, val in pairs(properties or {}) do obj[prop] = val end
    return obj
end

local function removePlayerESP(plr)
    if ESPObjects[plr] then
        for _, obj in pairs(ESPObjects[plr].Drawing) do pcall(function() obj:Remove() end) end
        ESPObjects[plr] = nil
    end
end

local function setupPlayerESP(plr)
    if plr == LocalPlayer or ESPObjects[plr] then return end
    local draw = {
        C1 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C2 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C3 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C4 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C5 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C6 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C7 = createDrawing("Line", {Thickness = 1.5, Visible = false}),
        C8 = createDrawing("Line", {Thickness = 1.5, Visible = false}),

        FilledBox = createDrawing("Square", {Thickness = 0, Filled = true, Transparency = 0.35, Visible = false}),

        HealthBarOutline = createDrawing("Square", {Thickness = 1, Filled = true, Color = Color3.fromRGB(0, 0, 0), Visible = false}),
        HealthBar = createDrawing("Square", {Thickness = 1, Filled = true, Visible = false}),
        HeadDot = createDrawing("Circle", {Radius = 3, Filled = true, Visible = false}),
        NameText = createDrawing("Text", {Size = 10, Center = true, Outline = true, Visible = false}),
        Tracer = createDrawing("Line", {Thickness = 1.2, Visible = false}),

        Skel1 = createDrawing("Line", {Thickness = 1.2, Visible = false}),
        Skel2 = createDrawing("Line", {Thickness = 1.2, Visible = false}),
        Skel3 = createDrawing("Line", {Thickness = 1.2, Visible = false}),
        Skel4 = createDrawing("Line", {Thickness = 1.2, Visible = false}),
        Skel5 = createDrawing("Line", {Thickness = 1.2, Visible = false})
    }
    
    -- DETEKSI DAMAGE UNTUK HITMARKER / SOUND FEEDBACK
    if plr.Character then
        local hum = plr.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            local lastHealth = hum.Health
            local conn = hum.HealthChanged:Connect(function(newHealth)
                if newHealth < lastHealth and CurrentActiveTarget and CurrentActiveTarget.Parent == plr.Character then
                    triggerHitMarker()
                end
                lastHealth = newHealth
            end)
            table.insert(_G.JelyzxConnections, conn)
        end
    end
    plr.CharacterAdded:Connect(function(char)
        local hum = char:WaitForChild("Humanoid", 5)
        if hum then
            local lastHealth = hum.Health
            local conn = hum.HealthChanged:Connect(function(newHealth)
                if newHealth < lastHealth and CurrentActiveTarget and CurrentActiveTarget.Parent == char then
                    triggerHitMarker()
                end
                lastHealth = newHealth
            end)
            table.insert(_G.JelyzxConnections, conn)
        end
    end)

    ESPObjects[plr] = {Player = plr, Drawing = draw}
end

for _, p in ipairs(Players:GetPlayers()) do setupPlayerESP(p) end
table.insert(_G.JelyzxConnections, Players.PlayerAdded:Connect(setupPlayerESP))
table.insert(_G.JelyzxConnections, Players.PlayerRemoving:Connect(removePlayerESP))

local function resetAllDrawings(draw)
    for _, item in pairs(draw) do item.Visible = false end
end

local function updateESPPosition()
    local viewX, viewY = Camera.ViewportSize.X, Camera.ViewportSize.Y

    for plr, data in pairs(ESPObjects) do
        local draw = data.Drawing
        local char = plr.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local head = char and char:FindFirstChild("Head")
        local hum = char and char:FindFirstChildOfClass("Humanoid")

        local isTeam = State.ESP_TeamCheck and (plr.Team == LocalPlayer.Team)
        local dist = hrp and (Camera.CFrame.Position - hrp.Position).Magnitude or 99999
        local isTargeted = CurrentActiveTarget and CurrentActiveTarget.Parent == char
        
        local activeColor = getCurrentColor()
        if isTargeted then
            activeColor = State.LockColor
        elseif isAdminPlayer(plr) then
            activeColor = ColorGold
        elseif isGodmodePlayer(plr) then
            activeColor = ColorGodmode
        end

        if char and hrp and head and hum and isCharacterAlive(char) and not isTeam and dist <= State.ESP_MaxDistance then
            if State.HitboxExpander then
                hrp.Size = Vector3.new(State.HitboxSize, State.HitboxSize, State.HitboxSize)
                hrp.Transparency = 0.7
                hrp.CanCollide = false
            else
                hrp.Size = Vector3.new(2, 2, 1)
                hrp.Transparency = 1
            end

            local hrpPos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
            if onScreen and hrpPos.Z > 0 then
                local headPos = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
                local legPos = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))

                local height = math.abs(headPos.Y - legPos.Y)
                local width = height * 0.65
                local minX, minY = hrpPos.X - (width / 2), headPos.Y

                if State.ESP_FilledBox or State.ESP_GradientBox then
                    draw.FilledBox.Size = Vector2.new(width, height)
                    draw.FilledBox.Position = Vector2.new(minX, minY)
                    
                    if State.ESP_GradientBox then
                        local pulse = math.abs(math.sin(tick() * 3))
                        draw.FilledBox.Color = activeColor:Lerp(Color3.fromRGB(0, 0, 0), pulse * 0.5)
                        draw.FilledBox.Transparency = 0.2 + (pulse * 0.3)
                    else
                        local pulseAlpha = 0.25 + (math.sin(tick() * 4) * 0.1)
                        draw.FilledBox.Color = activeColor
                        draw.FilledBox.Transparency = pulseAlpha
                    end
                    draw.FilledBox.Visible = true
                else
                    draw.FilledBox.Visible = false
                end

                if State.ESP_CornerBox then
                    local lineLen = width * 0.25
                    draw.C1.From = Vector2.new(minX, minY); draw.C1.To = Vector2.new(minX + lineLen, minY); draw.C1.Color = activeColor; draw.C1.Visible = true
                    draw.C2.From = Vector2.new(minX, minY); draw.C2.To = Vector2.new(minX, minY + lineLen); draw.C2.Color = activeColor; draw.C2.Visible = true
                    draw.C3.From = Vector2.new(minX + width, minY); draw.C3.To = Vector2.new(minX + width - lineLen, minY); draw.C3.Color = activeColor; draw.C3.Visible = true
                    draw.C4.From = Vector2.new(minX + width, minY); draw.C4.To = Vector2.new(minX + width, minY + lineLen); draw.C4.Color = activeColor; draw.C4.Visible = true
                    draw.C5.From = Vector2.new(minX, minY + height); draw.C5.To = Vector2.new(minX + lineLen, minY + height); draw.C5.Color = activeColor; draw.C5.Visible = true
                    draw.C6.From = Vector2.new(minX, minY + height); draw.C6.To = Vector2.new(minX, minY + height - lineLen); draw.C6.Color = activeColor; draw.C6.Visible = true
                    draw.C7.From = Vector2.new(minX + width, minY + height); draw.C7.To = Vector2.new(minX + width - lineLen, minY + height); draw.C7.Color = activeColor; draw.C7.Visible = true
                    draw.C8.From = Vector2.new(minX + width, minY + height); draw.C8.To = Vector2.new(minX + width, minY + height - lineLen); draw.C8.Color = activeColor; draw.C8.Visible = true
                else
                    for i = 1, 8 do draw["C"..i].Visible = false end
                end

                if State.ESP_HealthBar then
                    local healthPct = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
                    local barWidth = 2.5
                    local barX, barY = minX - barWidth - 4, minY
                    draw.HealthBarOutline.Size = Vector2.new(barWidth, height)
                    draw.HealthBarOutline.Position = Vector2.new(barX, barY)
                    draw.HealthBarOutline.Visible = true

                    local barHeight = height * healthPct
                    draw.HealthBar.Size = Vector2.new(barWidth, barHeight)
                    draw.HealthBar.Position = Vector2.new(barX, barY + (height - barHeight))
                    draw.HealthBar.Color = Color3.fromHSV(healthPct * 0.3, 1, 1)
                    draw.HealthBar.Visible = true
                else
                    draw.HealthBarOutline.Visible = false; draw.HealthBar.Visible = false
                end

                if State.ESP_Tracers then
                    local startPos = Vector2.new(viewX / 2, viewY)
                    if State.ESP_TracerPos == "Tengah Tengah" then startPos = Vector2.new(viewX / 2, viewY / 2)
                    elseif State.ESP_TracerPos == "Atas Tengah" then startPos = Vector2.new(viewX / 2, 0) end
                    draw.Tracer.From = startPos
                    draw.Tracer.To = Vector2.new(hrpPos.X, minY + height)
                    draw.Tracer.Color = activeColor; draw.Tracer.Visible = true
                else
                    draw.Tracer.Visible = false
                end

                if State.ESP_HeadDots then
                    draw.HeadDot.Position = Vector2.new(headPos.X, headPos.Y)
                    draw.HeadDot.Color = activeColor; draw.HeadDot.Visible = true
                else
                    draw.HeadDot.Visible = false
                end

                if State.ESP_Names then
                    draw.NameText.Text = string.format("%s [%dm]", plr.Name, math.floor(dist))
                    draw.NameText.Position = Vector2.new(hrpPos.X, minY - 14)
                    draw.NameText.Color = Color3.fromRGB(255, 255, 255)
                    draw.NameText.Visible = true
                else
                    draw.NameText.Visible = false
                end

                if State.ESP_Skeleton then
                    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or hrp
                    local leftArm = char:FindFirstChild("LeftHand") or char:FindFirstChild("Left Arm")
                    local rightArm = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
                    local leftLeg = char:FindFirstChild("LeftFoot") or char:FindFirstChild("Left Leg")
                    local rightLeg = char:FindFirstChild("RightFoot") or char:FindFirstChild("Right Leg")

                    local function connectParts(lineObj, p1, p2)
                        if p1 and p2 then
                            local pos1 = Camera:WorldToViewportPoint(p1.Position)
                            local pos2 = Camera:WorldToViewportPoint(p2.Position)
                            if pos1.Z > 0 and pos2.Z > 0 then
                                lineObj.From = Vector2.new(pos1.X, pos1.Y)
                                lineObj.To = Vector2.new(pos2.X, pos2.Y)
                                lineObj.Color = activeColor; lineObj.Visible = true
                                return
                            end
                        end
                        lineObj.Visible = false
                    end

                    connectParts(draw.Skel1, head, torso)
                    connectParts(draw.Skel2, torso, leftArm)
                    connectParts(draw.Skel3, torso, rightArm)
                    connectParts(draw.Skel4, torso, leftLeg)
                    connectParts(draw.Skel5, torso, rightLeg)
                else
                    draw.Skel1.Visible = false; draw.Skel2.Visible = false; draw.Skel3.Visible = false; draw.Skel4.Visible = false; draw.Skel5.Visible = false
                end
            else
                resetAllDrawings(draw)
            end
        else
            resetAllDrawings(draw)
        end
    end
end

-- FREECAM RENDER UPDATE
local function handleFreecamUpdate(dt)
    if not State.FreecamEnabled then return end
    local moveVec = Vector3.new()
    if State.FC_Fwd or UserInputService:IsKeyDown(Enum.KeyCode.W) then moveVec = moveVec + Vector3.new(0, 0, -1) end
    if State.FC_Bwd or UserInputService:IsKeyDown(Enum.KeyCode.S) then moveVec = moveVec + Vector3.new(0, 0, 1) end
    if State.FC_Left or UserInputService:IsKeyDown(Enum.KeyCode.A) then moveVec = moveVec + Vector3.new(-1, 0, 0) end
    if State.FC_Right or UserInputService:IsKeyDown(Enum.KeyCode.D) then moveVec = moveVec + Vector3.new(1, 0, 0) end
    if State.FC_Up or UserInputService:IsKeyDown(Enum.KeyCode.E) then moveVec = moveVec + Vector3.new(0, 1, 0) end
    if State.FC_Down or UserInputService:IsKeyDown(Enum.KeyCode.Q) then moveVec = moveVec + Vector3.new(0, -1, 0) end

    local speed = State.FreecamSpeed * dt
    State.FreecamCFrame = State.FreecamCFrame * CFrame.new(moveVec * speed)
    Camera.CFrame = State.FreecamCFrame
end

-- RENDER LOOP
local mainRenderConn = RunService.RenderStepped:Connect(function(deltaTime)
    if not State.ScriptActive then return end

    if State.FreecamEnabled then
        handleFreecamUpdate(deltaTime)
    else
        local baseCFrame = Camera.CFrame
        if State.AimbotEnabled then
            local targetPart = getBestTargetBrutal()
            if targetPart then
                local targetPos = targetPart.Position
                if State.Prediction and targetPart.Parent then
                    local hrp = targetPart.Parent:FindFirstChild("HumanoidRootPart")
                    if hrp then 
                        targetPos = targetPos + (hrp.AssemblyLinearVelocity * State.PredictionMult) 
                    end
                end

                local camPos = Camera.CFrame.Position
                local targetCFrame = CFrame.lookAt(camPos, targetPos)

                if State.DirectLock then
                    baseCFrame = targetCFrame
                else
                    local smoothness = math.clamp(State.Smoothness * 50, 1, 50)
                    local lerpAlpha = 1 - math.exp(-smoothness * deltaTime)
                    baseCFrame = Camera.CFrame:Lerp(targetCFrame, math.clamp(lerpAlpha, 0.01, 1))
                end
            else
                CurrentActiveTarget = nil
            end
        else
            CurrentActiveTarget = nil
        end

        if State.LYR360Enabled then
            Camera.FieldOfView = State.LYR360Val
            local fisheyeOffset = CFrame.Angles(0, 0, math.rad(math.sin(tick() * 2) * State.LYRFisheyeDegree))
            baseCFrame = baseCFrame * fisheyeOffset
        end

        if State.RealGepengEnabled then
            baseCFrame = baseCFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, State.GepengRatio, 0, 0, 0, 1)
        end

        Camera.CFrame = baseCFrame
    end

    if State.InvisibleMode and LocalPlayer.Character then
        local myChar = LocalPlayer.Character
        for _, item in ipairs(myChar:GetDescendants()) do
            if item:IsA("BasePart") then
                item.Transparency = 1
                item.LocalTransparencyModifier = 1
            elseif item:IsA("Decal") or item:IsA("Texture") then
                item.Transparency = 1
            elseif item:IsA("BillboardGui") or item:IsA("SurfaceGui") then
                item.Enabled = false
            end
        end
    end

    local viewportCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    fovCircle.Position = viewportCenter
    fovCircle.Radius = State.FOVRadius
    fovCircle.Color = CurrentActiveTarget and State.LockColor or State.FOVColor
    fovCircle.Visible = State.ShowFOV and State.AimbotEnabled

    hideAllCrosshair()
    if State.CustomCrosshair then
        local cColor = State.CrosshairColor
        local cType = State.CrosshairType
        
        if cType == "Silang (+)" then
            local len = 7
            chLines[1].From = Vector2.new(viewportCenter.X - len, viewportCenter.Y); chLines[1].To = Vector2.new(viewportCenter.X + len, viewportCenter.Y); chLines[1].Color = cColor; chLines[1].Visible = true
            chLines[2].From = Vector2.new(viewportCenter.X, viewportCenter.Y - len); chLines[2].To = Vector2.new(viewportCenter.X, viewportCenter.Y + len); chLines[2].Color = cColor; chLines[2].Visible = true
        elseif cType == "Dot (.)" then
            chCircle.Position = viewportCenter
            chCircle.Radius = 2.5
            chCircle.Filled = true
            chCircle.Color = cColor
            chCircle.Visible = true
        elseif cType == "Kotak (Square)" then
            local s = 5
            chLines[1].From = Vector2.new(viewportCenter.X - s, viewportCenter.Y - s); chLines[1].To = Vector2.new(viewportCenter.X + s, viewportCenter.Y - s); chLines[1].Color = cColor; chLines[1].Visible = true
            chLines[2].From = Vector2.new(viewportCenter.X + s, viewportCenter.Y - s); chLines[2].To = Vector2.new(viewportCenter.X + s, viewportCenter.Y + s); chLines[2].Color = cColor; chLines[2].Visible = true
            chLines[3].From = Vector2.new(viewportCenter.X + s, viewportCenter.Y + s); chLines[3].To = Vector2.new(viewportCenter.X - s, viewportCenter.Y + s); chLines[3].Color = cColor; chLines[3].Visible = true
            chLines[4].From = Vector2.new(viewportCenter.X - s, viewportCenter.Y + s); chLines[4].To = Vector2.new(viewportCenter.X - s, viewportCenter.Y - s); chLines[4].Color = cColor; chLines[4].Visible = true
        elseif cType == "X-Shape (X)" then
            local d = 5
            chLines[1].From = Vector2.new(viewportCenter.X - d, viewportCenter.Y - d); chLines[1].To = Vector2.new(viewportCenter.X + d, viewportCenter.Y + d); chLines[1].Color = cColor; chLines[1].Visible = true
            chLines[2].From = Vector2.new(viewportCenter.X + d, viewportCenter.Y - d); chLines[2].To = Vector2.new(viewportCenter.X - d, viewportCenter.Y + d); chLines[2].Color = cColor; chLines[2].Visible = true
        elseif cType == "Lingkaran (Circle)" then
            chCircle.Position = viewportCenter
            chCircle.Radius = 6
            chCircle.Filled = false
            chCircle.Color = cColor
            chCircle.Visible = true
        end
    end

    updateESPPosition()
end)
table.insert(_G.JelyzxConnections, mainRenderConn)

-- INFINITE JUMP
local function triggerJump()
    if State.InfiniteJump and State.ScriptActive then
        local char = LocalPlayer.Character
        if char then
            local hum = char:FindFirstChildOfClass("Humanoid")
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hum and hrp then
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
                hrp.AssemblyLinearVelocity = Vector3.new(hrp.AssemblyLinearVelocity.X, State.JumpPowerVal or 50, hrp.AssemblyLinearVelocity.Z)
            end
        end
    end
end

table.insert(_G.JelyzxConnections, UserInputService.JumpRequest:Connect(triggerJump))

-- STEPPED & PHYSICS ENGINE
local spinAngle = 0
local flyBodyVelocity = nil
local flyBodyGyro = nil
local blinkCounter = 0

local stepConn = RunService.Stepped:Connect(function(_, deltaTime)
    if not State.ScriptActive then return end
    pcall(function()
        local char = LocalPlayer.Character
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local hrp = char:FindFirstChild("HumanoidRootPart")

        if hum and hrp then
            hum.WalkSpeed = State.WalkSpeedVal
            hum.JumpPower = State.JumpPowerVal

            if State.SmoothMovement then
                local moveDir = hum.MoveDirection
                if moveDir.Magnitude > 0 then
                    hrp.AssemblyLinearVelocity = Vector3.new(
                        moveDir.X * State.WalkSpeedVal,
                        hrp.AssemblyLinearVelocity.Y,
                        moveDir.Z * State.WalkSpeedVal
                    )
                end
            end

            if State.FiveMBlink then
                blinkCounter = blinkCounter + deltaTime
                if blinkCounter >= 0.12 then
                    blinkCounter = 0
                    local offset = Vector3.new(math.random(-State.BlinkIntensity, State.BlinkIntensity), 0, math.random(-State.BlinkIntensity, State.BlinkIntensity))
                    hrp.CFrame = hrp.CFrame + (offset * 0.1)
                end
            end

            if State.SpinBotEnabled then
                spinAngle = (spinAngle + (State.SpinSpeed * 5 * deltaTime)) % 360
                hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, math.rad(spinAngle), 0)
            end

            if State.NoclipEnabled then
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then part.CanCollide = false end
                end
            end

            if State.FlyEnabled then
                if not flyBodyVelocity or not flyBodyVelocity.Parent then
                    flyBodyVelocity = Instance.new("BodyVelocity")
                    flyBodyVelocity.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
                    flyBodyVelocity.Parent = hrp
                end
                if not flyBodyGyro or not flyBodyGyro.Parent then
                    flyBodyGyro = Instance.new("BodyGyro")
                    flyBodyGyro.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
                    flyBodyGyro.Parent = hrp
                end

                local camCFrame = Camera.CFrame
                local flyDir = Vector3.new()
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then flyDir = flyDir + camCFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then flyDir = flyDir - camCFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then flyDir = flyDir - camCFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then flyDir = flyDir + camCFrame.RightVector end
                if State.FlyUp or UserInputService:IsKeyDown(Enum.KeyCode.Space) then flyDir = flyDir + Vector3.new(0, 1, 0) end
                if State.FlyDown or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then flyDir = flyDir - Vector3.new(0, 1, 0) end

                flyBodyVelocity.Velocity = flyDir * State.FlySpeed
                flyBodyGyro.CFrame = camCFrame
            else
                if flyBodyVelocity then flyBodyVelocity:Destroy(); flyBodyVelocity = nil end
                if flyBodyGyro then flyBodyGyro:Destroy(); flyBodyGyro = nil end
            end
        end
    end)
end)
table.insert(_G.JelyzxConnections, stepConn)

-- ANTI AFK SYSTEM
local antiAfkConn = LocalPlayer.Idled:Connect(function()
    if State.AntiAFK then
        VirtualUser:Button2Down(Vector2.new(0, 0), Camera.CFrame)
        task.wait(1)
        VirtualUser:Button2Up(Vector2.new(0, 0), Camera.CFrame)
    end
end)
table.insert(_G.JelyzxConnections, antiAfkConn)

-- CLOSE BUTTON HANDLER
closeBtn.MouseButton1Click:Connect(function()
    State.ScriptActive = false
    for _, conn in ipairs(_G.JelyzxConnections) do
        pcall(function() conn:Disconnect() end)
    end
    for _, data in pairs(ESPObjects) do
        for _, obj in pairs(data.Drawing) do pcall(function() obj:Remove() end) end
    end
    for _, l in ipairs(hitLines) do pcall(function() l:Remove() end) end
    for _, l in ipairs(chLines) do pcall(function() l:Remove() end) end
    pcall(function() fovCircle:Remove() end)
    pcall(function() chCircle:Remove() end)
    pcall(function() gui:Destroy() end)
end)
