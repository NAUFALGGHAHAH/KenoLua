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

-- KENO XYTER license gate: set this to the public HTTPS endpoint on your cPanel.
local KENO_API_URL = "https://kenoxyter.my.id/license-manager/api/validate.php"
local KENO_AUTHORIZED = false
local KENO_EXPIRES = nil -- unix time (nil = permanen)

local function kenoGetRequestFunction()
    if type(request) == "function" then return request end
    if type(http_request) == "function" then return http_request end
    if syn and type(syn.request) == "function" then return syn.request end
    if http and type(http.request) == "function" then return http.request end
    return nil
end

local function kenoValidate(keyText)
    local requestFn = kenoGetRequestFunction()
    if not requestFn then
        return false, "Executor tidak menyediakan HTTP request POST."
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
    if not okEncode then return false, "Gagal membuat data validasi." end

    local okRequest, response = pcall(function()
        return requestFn({
            Url = KENO_API_URL,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = body
        })
    end)
    if not okRequest or type(response) ~= "table" then
        return false, "Koneksi ke server lisensi gagal. Coba lagi."
    end

    local responseBody = response.Body or response.body or ""
    local okDecode, result = pcall(function()
        return Services.HttpService:JSONDecode(responseBody)
    end)
    if not okDecode or type(result) ~= "table" then
        return false, "Respons server tidak valid. Periksa URL API dan HTTPS."
    end
    if result.ok == true and result.status == "SUCCESS" then
        KENO_EXPIRES = tonumber(result.expires_at)
        return true, "Lisensi aktif."
    end

    local messages = {
        INVALID_KEY = "Key tidak ditemukan.",
        KEY_DISABLED = "Key dinonaktifkan oleh admin.",
        EXPIRED = "Masa aktif key sudah habis.",
        USERNAME_MISMATCH = "Key dibuat untuk username Roblox lain.",
        DEVICE_MISMATCH = "Key sudah terikat ke akun Roblox lain. Hubungi admin untuk reset device.",
        RATE_LIMITED = "Terlalu banyak percobaan. Tunggu sebentar.",
        MISSING_FIELDS = "Data validasi tidak lengkap."
    }
    return false, messages[result.status] or ("Validasi gagal: " .. tostring(result.status or "UNKNOWN"))
end

local function kenoShowLicenseGate()
    local guiParent = nil
    pcall(function() if gethui then guiParent = gethui() end end)
    if not guiParent then guiParent = CoreGui end
    if not guiParent then guiParent = LocalPlayer:WaitForChild("PlayerGui") end

    local screen = Instance.new("ScreenGui")
    screen.Name = "KENO_XYTER_LICENSE_GATE"
    screen.ResetOnSpawn = false
    screen.Parent = guiParent

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromOffset(360, 205)
    frame.Position = UDim2.new(0.5, -180, 0.5, -102)
    frame.BackgroundColor3 = Color3.fromRGB(13, 17, 28)
    frame.BorderSizePixel = 0
    frame.Parent = screen
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
    local stroke = Instance.new("UIStroke", frame)
    stroke.Color = Color3.fromRGB(0, 220, 255)
    stroke.Thickness = 1.5

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromOffset(18, 14)
    title.Size = UDim2.new(1, -36, 0, 28)
    title.Font = Enum.Font.GothamBold
    title.Text = "KENO XYTER | LICENSE"
    title.TextColor3 = Color3.fromRGB(0, 225, 255)
    title.TextSize = 16
    title.Parent = frame

    local info = Instance.new("TextLabel")
    info.BackgroundTransparency = 1
    info.Position = UDim2.fromOffset(18, 45)
    info.Size = UDim2.new(1, -36, 0, 22)
    info.Font = Enum.Font.Gotham
    info.Text = "Roblox: " .. LocalPlayer.Name
    info.TextColor3 = Color3.fromRGB(205, 215, 230)
    info.TextSize = 12
    info.TextXAlignment = Enum.TextXAlignment.Left
    info.Parent = frame

    local input = Instance.new("TextBox")
    input.Position = UDim2.fromOffset(18, 78)
    input.Size = UDim2.new(1, -36, 0, 38)
    input.BackgroundColor3 = Color3.fromRGB(27, 35, 52)
    input.TextColor3 = Color3.fromRGB(255, 255, 255)
    input.PlaceholderText = "Masukkan license key"
    input.PlaceholderColor3 = Color3.fromRGB(130, 145, 165)
    input.Font = Enum.Font.Gotham
    input.TextSize = 13
    input.ClearTextOnFocus = false
    input.Text = ""
    input.Parent = frame
    Instance.new("UICorner", input).CornerRadius = UDim.new(0, 7)

    local button = Instance.new("TextButton")
    button.Position = UDim2.fromOffset(18, 126)
    button.Size = UDim2.new(1, -36, 0, 34)
    button.BackgroundColor3 = Color3.fromRGB(0, 160, 190)
    button.Text = "VERIFY KEY"
    button.TextColor3 = Color3.fromRGB(255, 255, 255)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 13
    button.Parent = frame
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)

    local status = Instance.new("TextLabel")
    status.BackgroundTransparency = 1
    status.Position = UDim2.fromOffset(18, 165)
    status.Size = UDim2.new(1, -36, 0, 25)
    status.Font = Enum.Font.Gotham
    status.Text = "Key diperlukan untuk melanjutkan."
    status.TextColor3 = Color3.fromRGB(190, 200, 215)
    status.TextSize = 11
    status.TextWrapped = true
    status.Parent = frame

    local busy = false
    button.Activated:Connect(function()
        if busy then return end
        local keyText = tostring(input.Text or ""):gsub("%s+", "")
        if keyText == "" then
            status.Text = "Masukkan key terlebih dahulu."
            return
        end
        busy = true
        button.Text = "CHECKING..."
        status.Text = "Menghubungkan ke server lisensi..."
        local valid, message = kenoValidate(keyText)
        status.Text = message
        if valid then
            KENO_AUTHORIZED = true
            button.Text = "ACCESS GRANTED"
            task.wait(0.35)
            screen:Destroy()
        else
            button.Text = "VERIFY KEY"
        end
        busy = false
    end)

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

local RAW_ID = "111989994218720"
local SHOWCASE_ID = "129775661697970"
local LOGO_ICON_ID = "rbxassetid://" .. RAW_ID
local LOGO_HIDE_ID = "rbxassetid://102976018150012"
local LOGO_CLOSE_ID = "rbxassetid://132261474823036"
local TAB_ICON_ID = "rbxassetid://11956062417"

local CUSTOM_LOGO_ID = "rbxthumb://type=Asset&id=" .. RAW_ID .. "&w=420&h=420"
local SHOWCASE_LOGO_ID = "rbxthumb://type=Asset&id=" .. SHOWCASE_ID .. "&w=420&h=420"

local Options = {
    PlayIntro = true,
    SoundEnabled = true
}

local function playSound(soundId, volume)
    if not Options.SoundEnabled then return end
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
local SOUND_NOTIF = "4590657391"

local State = {
    ScriptActive = true
}

local gui = Instance.new("ScreenGui")
gui.Name = "JELYZX_V20_FULL_GUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = parentGui

local notificationHolder = Instance.new("Frame")
notificationHolder.Name = "NotificationContainer"
notificationHolder.Size = UDim2.new(0, 300, 1, -20)
notificationHolder.Position = UDim2.new(1, -315, 0, 10)
notificationHolder.BackgroundTransparency = 1
notificationHolder.Parent = gui

local notifLayout = Instance.new("UIListLayout")
notifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
notifLayout.SortOrder = Enum.SortOrder.LayoutOrder
notifLayout.Padding = UDim.new(0, 10)
notifLayout.Parent = notificationHolder

local function showNotification(title, msg, duration)
    duration = duration or 3
    playSound(SOUND_NOTIF, 0.6)

    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 64)
    card.BackgroundColor3 = Color3.fromRGB(15, 18, 28)
    card.BackgroundTransparency = 0.15
    card.Position = UDim2.new(1.3, 0, 0, 0)
    card.ClipsDescendants = true
    card.Parent = notificationHolder

    local corner = Instance.new("UICorner", card)
    corner.CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke", card)
    stroke.Color = Color3.fromRGB(0, 240, 255)
    stroke.Thickness = 1.5
    stroke.Transparency = 0.3

    local grad = Instance.new("UIGradient", card)
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 65)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(15, 18, 28)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 240, 255))
    })
    grad.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.8),
        NumberSequenceKeypoint.new(0.5, 0.2),
        NumberSequenceKeypoint.new(1, 0.8)
    })
    grad.Rotation = 45

    local iconFrame = Instance.new("Frame")
    iconFrame.Size = UDim2.new(0, 40, 0, 40)
    iconFrame.Position = UDim2.new(0, 10, 0.5, -20)
    iconFrame.BackgroundColor3 = Color3.fromRGB(25, 30, 45)
    iconFrame.BorderSizePixel = 0
    iconFrame.Parent = card
    Instance.new("UICorner", iconFrame).CornerRadius = UDim.new(0, 8)

    local iconImg = Instance.new("ImageLabel")
    iconImg.Size = UDim2.new(0.8, 0, 0.8, 0)
    iconImg.Position = UDim2.new(0.1, 0, 0.1, 0)
    iconImg.BackgroundTransparency = 1
    iconImg.Image = LOGO_ICON_ID
    iconImg.Parent = iconFrame
    Instance.new("UICorner", iconImg).CornerRadius = UDim.new(0, 6)

    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(1, -65, 0, 20)
    titleLbl.Position = UDim2.new(0, 58, 0, 10)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Text = title:upper()
    titleLbl.Font = Enum.Font.GothamBlack
    titleLbl.TextColor3 = Color3.fromRGB(0, 240, 255)
    titleLbl.TextSize = 11
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.Parent = card

    local msgLbl = Instance.new("TextLabel")
    msgLbl.Size = UDim2.new(1, -65, 0, 20)
    msgLbl.Position = UDim2.new(0, 58, 0, 30)
    msgLbl.BackgroundTransparency = 1
    msgLbl.Text = msg
    msgLbl.Font = Enum.Font.GothamMedium
    msgLbl.TextColor3 = Color3.fromRGB(230, 235, 250)
    msgLbl.TextSize = 9.5
    msgLbl.TextXAlignment = Enum.TextXAlignment.Left
    msgLbl.Parent = card

    local progressBarBg = Instance.new("Frame")
    progressBarBg.Size = UDim2.new(1, -16, 0, 3)
    progressBarBg.Position = UDim2.new(0, 8, 1, -6)
    progressBarBg.BackgroundColor3 = Color3.fromRGB(20, 25, 40)
    progressBarBg.BorderSizePixel = 0
    progressBarBg.ClipsDescendants = true
    progressBarBg.Parent = card
    Instance.new("UICorner", progressBarBg).CornerRadius = UDim.new(1, 0)

    local progressBarFill = Instance.new("Frame")
    progressBarFill.Size = UDim2.new(1, 0, 1, 0)
    progressBarFill.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
    progressBarFill.BorderSizePixel = 0
    progressBarFill.Parent = progressBarBg
    Instance.new("UICorner", progressBarFill).CornerRadius = UDim.new(1, 0)

    local barGrad = Instance.new("UIGradient", progressBarFill)
    barGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 65)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 240, 255))
    })

    TweenService:Create(card, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, 0, 0, 0)
    }):Play()

    TweenService:Create(progressBarFill, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
        Size = UDim2.new(0, 0, 1, 0)
    }):Play()

    task.spawn(function()
        task.wait(duration)
        if card and card.Parent then
            local exitTween = TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                Position = UDim2.new(1.3, 0, 0, 0),
                BackgroundTransparency = 1
            })
            exitTween:Play()
            exitTween.Completed:Wait()
            card:Destroy()
        end
    end)
end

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

local function openMainUI()
    main.Visible = true
    playSound(SOUND_UI_OPEN, 0.7)
    TweenService:Create(main, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, 420, 0, 260)
    }):Play()
    showNotification("NOPAL JLXC", "Script Successfully Loaded!", 3)
end

if Options.PlayIntro then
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
            {p = 0.55, t = "INJECTING SMOOTH MOTION...", d = 1.1},
            {p = 0.85, t = "OPTIMIZING SYSTEM...", d = 1.1},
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

        openMainUI()
    end)
else
    openMainUI()
end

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
titleLbl.Size = UDim2.new(1, -210, 1, 0)
titleLbl.Position = UDim2.new(0, 42, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.Text = "NOPAL <font color=\"#FF2D41\">JLXC</font> <font color=\"#6C7B9B\">| BETA CPB JELYZX</font>"
titleLbl.RichText = true
titleLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLbl.TextSize = 10
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Parent = topBar

local searchBoxFrame = Instance.new("Frame")
searchBoxFrame.Size = UDim2.new(0, 130, 0, 22)
searchBoxFrame.Position = UDim2.new(1, -200, 0.5, -11)
searchBoxFrame.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
searchBoxFrame.BackgroundTransparency = 0.3
searchBoxFrame.Parent = topBar
Instance.new("UICorner", searchBoxFrame).CornerRadius = UDim.new(0, 5)

local searchIcon = Instance.new("TextLabel")
searchIcon.Size = UDim2.new(0, 18, 1, 0)
searchIcon.BackgroundTransparency = 1
searchIcon.Text = "🔍"
searchIcon.TextSize = 8.5
searchIcon.Parent = searchBoxFrame

local searchInput = Instance.new("TextBox")
searchInput.Size = UDim2.new(1, -20, 1, 0)
searchInput.Position = UDim2.new(0, 18, 0, 0)
searchInput.BackgroundTransparency = 1
searchInput.PlaceholderText = "Search feature..."
searchInput.PlaceholderColor3 = Color3.fromRGB(120, 130, 155)
searchInput.Text = ""
searchInput.TextColor3 = Color3.fromRGB(255, 255, 255)
searchInput.Font = Enum.Font.GothamMedium
searchInput.TextSize = 8
searchInput.TextXAlignment = Enum.TextXAlignment.Left
searchInput.Parent = searchBoxFrame

local closeBtn = Instance.new("ImageButton")
closeBtn.Size = UDim2.new(0, 20, 0, 20)
closeBtn.Position = UDim2.new(1, -28, 0.5, -10)
closeBtn.BackgroundTransparency = 1
closeBtn.Image = LOGO_CLOSE_ID
closeBtn.Parent = topBar

local minBtn = Instance.new("ImageButton")
minBtn.Size = UDim2.new(0, 20, 0, 20)
minBtn.Position = UDim2.new(1, -54, 0.5, -10)
minBtn.BackgroundTransparency = 1
minBtn.Image = LOGO_HIDE_ID
minBtn.Parent = topBar

local sidebar = Instance.new("ScrollingFrame")
sidebar.Size = UDim2.new(0, 115, 1, -48)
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
table.insert(_G.JelyzxConnections, UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end))
table.insert(_G.JelyzxConnections, UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
end))

local tabs = {}
local registeredElements = {}

local function createTab(name, iconId)
    local tabBtn = Instance.new("TextButton")
    tabBtn.Size = UDim2.new(1, -4, 0, 24)
    tabBtn.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
    tabBtn.BackgroundTransparency = 0.4
    tabBtn.Text = ""
    tabBtn.Parent = sidebar
    Instance.new("UICorner", tabBtn).CornerRadius = UDim.new(0, 5)

    if iconId then
        local icon = Instance.new("ImageLabel")
        icon.Size = UDim2.new(0, 14, 0, 14)
        icon.Position = UDim2.new(0, 8, 0.5, -7)
        icon.BackgroundTransparency = 1
        icon.Image = iconId
        icon.Parent = tabBtn
    end

    local textLbl = Instance.new("TextLabel")
    textLbl.Size = UDim2.new(1, iconId and -26 or -12, 1, 0)
    textLbl.Position = UDim2.new(0, iconId and 24 or 6, 0, 0)
    textLbl.BackgroundTransparency = 1
    textLbl.Text = name
    textLbl.TextColor3 = Color3.fromRGB(140, 150, 175)
    textLbl.Font = Enum.Font.GothamMedium
    textLbl.TextSize = 8.5
    textLbl.TextXAlignment = Enum.TextXAlignment.Left
    textLbl.Parent = tabBtn

    local container = Instance.new("ScrollingFrame")
    container.Size = UDim2.new(1, 0, 1, 0)
    container.Position = UDim2.new(0, 0, 0, 0)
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
            t.TextLbl.TextColor3 = Color3.fromRGB(140, 150, 175)
            t.Container.Visible = false
        end
        tabBtn.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
        tabBtn.BackgroundTransparency = 0
        textLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
        container.Visible = true
    end)

    table.insert(tabs, {Name = name, Btn = tabBtn, TextLbl = textLbl, Container = container})
    if #tabs == 1 then
        tabBtn.BackgroundColor3 = Color3.fromRGB(255, 45, 65)
        tabBtn.BackgroundTransparency = 0
        textLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
        container.Visible = true
    end
    return container
end

searchInput:GetPropertyChangedSignal("Text"):Connect(function()
    local query = searchInput.Text:lower()
    for _, item in ipairs(registeredElements) do
        if query == "" then
            item.Frame.Visible = true
        else
            item.Frame.Visible = item.Text:lower():find(query, 1, true) ~= nil
        end
    end
end)

-- ==================== TAB BERANDA ====================
local configTab = createTab("Beranda", TAB_ICON_ID)

local testNotifBtn = Instance.new("TextButton")
testNotifBtn.Size = UDim2.new(1, 0, 0, 28)
testNotifBtn.BackgroundColor3 = Color3.fromRGB(22, 28, 42)
testNotifBtn.Text = "🧪 Test Notification"
testNotifBtn.TextColor3 = Color3.fromRGB(0, 240, 255)
testNotifBtn.Font = Enum.Font.GothamBold
testNotifBtn.TextSize = 9.5
testNotifBtn.Parent = configTab
Instance.new("UICorner", testNotifBtn).CornerRadius = UDim.new(0, 6)

testNotifBtn.MouseButton1Click:Connect(function()
    showNotification("TEST NOTIFICATION", "Notifikasi berjalan normal!", 3)
end)

table.insert(registeredElements, {Frame = testNotifBtn, Text = "Test Notification"})

-- ==================== TAB GRAFIK (LOW GRAPHICS) ====================
local gfxTab = createTab("Grafik", TAB_ICON_ID)
local gfxToggles = {}

local function makeStore()
    return setmetatable({}, {__mode = "k"})
end

local function setProp(store, inst, prop, value)
    local saved = store[inst]
    if not saved then saved = {}; store[inst] = saved end
    if saved[prop] == nil then
        local ok, cur = pcall(function() return inst[prop] end)
        if ok then saved[prop] = cur end
    end
    pcall(function() inst[prop] = value end)
end

local function restoreStore(store)
    for inst, props in pairs(store) do
        if inst and inst.Parent then
            for prop, val in pairs(props) do
                pcall(function() inst[prop] = val end)
            end
        end
    end
    table.clear(store)
end

local function createToggle(parent, text, callback, silentMaster)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 28)
    btn.BackgroundColor3 = Color3.fromRGB(22, 28, 42)
    btn.Text = ""
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -50, 1, 0)
    lbl.Position = UDim2.new(0, 8, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 9
    lbl.TextColor3 = Color3.fromRGB(230, 235, 250)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = btn

    local track = Instance.new("Frame")
    track.Size = UDim2.new(0, 30, 0, 14)
    track.Position = UDim2.new(1, -38, 0.5, -7)
    track.BackgroundColor3 = Color3.fromRGB(40, 45, 60)
    track.Parent = btn
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 10, 0, 10)
    knob.Position = UDim2.new(0, 2, 0.5, -5)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local obj = {On = false}

    function obj.Set(on, silent)
        if obj.On == on then return end
        obj.On = on
        TweenService:Create(track, TweenInfo.new(0.15), {
            BackgroundColor3 = on and Color3.fromRGB(255, 45, 65) or Color3.fromRGB(40, 45, 60)
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = on and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5)
        }):Play()
        task.spawn(callback, on)
        if not silent then
            showNotification("GRAFIK", text .. (on and " : ON" or " : OFF"), 2)
        end
    end

    btn.MouseButton1Click:Connect(function()
        obj.Set(not obj.On, false)
    end)

    table.insert(registeredElements, {Frame = btn, Text = text})
    if not silentMaster then table.insert(gfxToggles, obj) end
    return obj
end

-- Label kecil pemisah
local function createLabel(parent, text)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, 0, 0, 16)
    l.BackgroundTransparency = 1
    l.Text = text
    l.Font = Enum.Font.GothamBlack
    l.TextSize = 8.5
    l.TextColor3 = Color3.fromRGB(0, 240, 255)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Parent = parent
    return l
end

-- Stores (tiap fitur punya penyimpanan nilai asli sendiri)
local StoreMat = makeStore()
local StoreLight = makeStore()
local StoreFx = makeStore()
local StoreSky = makeStore()

-- ---------- 1. Low Graphics (material & texture) ----------
local lowGfxOn = false
local function lowGfxApply(inst)
    if inst:IsA("BasePart") then
        setProp(StoreMat, inst, "Material", Enum.Material.SmoothPlastic)
        setProp(StoreMat, inst, "Reflectance", 0)
        setProp(StoreMat, inst, "CastShadow", false)
    elseif inst:IsA("Decal") or inst:IsA("Texture") then
        setProp(StoreMat, inst, "Transparency", 1)
    elseif inst:IsA("SurfaceAppearance") then
        pcall(function() inst:Destroy() end)
    end
end

local function applyLowGfx()
    local n = 0
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if not lowGfxOn then return end
        if not inst:IsDescendantOf(LocalPlayer.Character or Instance.new("Folder")) then
            lowGfxApply(inst)
        end
        n += 1
        if n % 300 == 0 then task.wait() end
    end
end

local tLow = createToggle(gfxTab, "Low Graphics (Material/Texture)", function(on)
    lowGfxOn = on
    if on then
        applyLowGfx()
    else
        restoreStore(StoreMat)
    end
end)

-- ---------- 2. Shadow & Lighting ----------
local tLight = createToggle(gfxTab, "Matikan Shadow & Efek Cahaya", function(on)
    if on then
        setProp(StoreLight, Lighting, "GlobalShadows", false)
        setProp(StoreLight, Lighting, "FogEnd", 9e9)
        setProp(StoreLight, Lighting, "FogStart", 9e9)
        setProp(StoreLight, Lighting, "EnvironmentSpecularScale", 0)
        setProp(StoreLight, Lighting, "EnvironmentDiffuseScale", 0)
        for _, v in ipairs(Lighting:GetDescendants()) do
            if v:IsA("Atmosphere") then
                setProp(StoreLight, v, "Density", 0)
                setProp(StoreLight, v, "Haze", 0)
                setProp(StoreLight, v, "Glare", 0)
            elseif v:IsA("PostEffect") then
                setProp(StoreLight, v, "Enabled", false)
            end
        end
        local t = Workspace:FindFirstChildOfClass("Terrain")
        if t then
            setProp(StoreLight, t, "WaterWaveSize", 0)
            setProp(StoreLight, t, "WaterWaveSpeed", 0)
            setProp(StoreLight, t, "WaterReflectance", 0)
            setProp(StoreLight, t, "WaterTransparency", 1)
        end
    else
        restoreStore(StoreLight)
    end
end)

-- ---------- 3. Partikel & Efek ----------
local fxOn = false
local function fxApply(v)
    if v:IsA("ParticleEmitter") or v:IsA("Trail") or v:IsA("Beam")
        or v:IsA("Smoke") or v:IsA("Fire") or v:IsA("Sparkles")
        or v:IsA("PointLight") or v:IsA("SpotLight") or v:IsA("SurfaceLight") then
        setProp(StoreFx, v, "Enabled", false)
    end
end

local tFx = createToggle(gfxTab, "Matikan Partikel/Efek/Lampu", function(on)
    fxOn = on
    if on then
        local n = 0
        for _, v in ipairs(Workspace:GetDescendants()) do
            if not fxOn then return end
            fxApply(v)
            n += 1
            if n % 300 == 0 then task.wait() end
        end
    else
        restoreStore(StoreFx)
    end
end)

-- ---------- 4. Langit & Awan ----------
local tSky = createToggle(gfxTab, "Matikan Awan & Dekorasi Terrain", function(on)
    if on then
        local t = Workspace:FindFirstChildOfClass("Terrain")
        if t then
            for _, c in ipairs(t:GetChildren()) do
                if c:IsA("Clouds") then setProp(StoreSky, c, "Enabled", false) end
            end
            setProp(StoreSky, t, "Decoration", false)
        end
    else
        restoreStore(StoreSky)
    end
end)

-- ---------- 5. Quality Level Minimum ----------
local oldQuality
local tQuality = createToggle(gfxTab, "Quality Level Minimum", function(on)
    pcall(function()
        local r = settings().Rendering
        if on then
            oldQuality = oldQuality or r.QualityLevel
            r.QualityLevel = Enum.QualityLevel.Level01
        elseif oldQuality then
            r.QualityLevel = oldQuality
        end
    end)
end)

-- ---------- 6. Hapus Tekstur Karakter Lain ----------
local hideOthersOn = false
local StoreChar = makeStore()
local function charApply(char)
    for _, v in ipairs(char:GetDescendants()) do
        if v:IsA("Accessory") then
            local h = v:FindFirstChild("Handle")
            if h then setProp(StoreChar, h, "Transparency", 1) end
        elseif v:IsA("Decal") or v:IsA("Texture") then
            setProp(StoreChar, v, "Transparency", 1)
        end
    end
end

local tChars = createToggle(gfxTab, "Sembunyikan Aksesoris Pemain Lain (manual)", function(on)
    hideOthersOn = on
    if on then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then charApply(plr.Character) end
        end
    else
        restoreStore(StoreChar)
    end
end, true)

-- ---------- 7. Unlock FPS ----------
local tFps = createToggle(gfxTab, "Unlock FPS (120)", function(on)
    if type(setfpscap) ~= "function" then
        showNotification("FPS", "Executor tidak support setfpscap. HP Roblox umumnya mentok 60 FPS.", 4)
        return
    end
    pcall(function() setfpscap(on and 120 or 60) end)
end, true)

-- ---------- 8. PRESET: Semua Low ----------
createLabel(gfxTab, "PRESET")
createToggle(gfxTab, "⚡ LOW GRAFIK FULL (Semua)", function(on)
    for _, t in ipairs(gfxToggles) do
        t.Set(on, true)
    end
    showNotification("GRAFIK", on and "Low Grafik FULL aktif" or "Grafik dikembalikan normal", 2)
end, true)

-- Objek baru ikut di-low-kan otomatis
table.insert(_G.JelyzxConnections, Workspace.DescendantAdded:Connect(function(inst)
    if lowGfxOn then pcall(lowGfxApply, inst) end
    if fxOn then pcall(fxApply, inst) end
end))

local function hookChar(plr)
    if plr == LocalPlayer then return end
    table.insert(_G.JelyzxConnections, plr.CharacterAdded:Connect(function(char)
        if hideOthersOn then
            task.wait(1)
            charApply(char)
        end
    end))
end
for _, plr in ipairs(Players:GetPlayers()) do hookChar(plr) end
table.insert(_G.JelyzxConnections, Players.PlayerAdded:Connect(hookChar))

-- ==================== TAB LUA EXECUTOR ====================
local execTab = createTab("Lua Executor", TAB_ICON_ID)

local execBox = Instance.new("TextBox")
execBox.Size = UDim2.new(1, 0, 0, 110)
execBox.BackgroundColor3 = Color3.fromRGB(22, 28, 42)
execBox.TextColor3 = Color3.fromRGB(230, 235, 250)
execBox.PlaceholderText = "-- tulis script Lua di sini"
execBox.PlaceholderColor3 = Color3.fromRGB(120, 130, 150)
execBox.Font = Enum.Font.Code
execBox.TextSize = 10
execBox.TextXAlignment = Enum.TextXAlignment.Left
execBox.TextYAlignment = Enum.TextYAlignment.Top
execBox.ClearTextOnFocus = false
execBox.MultiLine = true
execBox.TextWrapped = true
execBox.Text = ""
execBox.Parent = execTab
Instance.new("UICorner", execBox).CornerRadius = UDim.new(0, 6)
local execPad = Instance.new("UIPadding", execBox)
execPad.PaddingLeft = UDim.new(0, 6)
execPad.PaddingTop = UDim.new(0, 6)

local function makeExecBtn(text, color, callback)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, 0, 0, 28)
    b.BackgroundColor3 = Color3.fromRGB(22, 28, 42)
    b.Text = text
    b.TextColor3 = color
    b.Font = Enum.Font.GothamBold
    b.TextSize = 9.5
    b.Parent = execTab
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(callback)
    table.insert(registeredElements, {Frame = b, Text = text})
    return b
end

makeExecBtn("▶ Execute", Color3.fromRGB(0, 240, 255), function()
    local code = execBox.Text
    if code:gsub("%s+", "") == "" then
        showNotification("EXECUTOR", "Script masih kosong.", 2)
        return
    end
    if type(loadstring) ~= "function" then
        showNotification("EXECUTOR", "Executor kamu tidak support loadstring.", 3)
        return
    end
    local fn, compileErr = loadstring(code)
    if not fn then
        showNotification("SYNTAX ERROR", tostring(compileErr):sub(1, 80), 4)
        return
    end
    local ok, runErr = pcall(fn)
    if ok then
        showNotification("EXECUTOR", "Script berhasil dijalankan.", 2)
    else
        showNotification("RUNTIME ERROR", tostring(runErr):sub(1, 80), 4)
    end
end)

makeExecBtn("🗑 Clear", Color3.fromRGB(255, 45, 65), function()
    execBox.Text = ""
end)

-- ==================== CLOSE ====================
closeBtn.MouseButton1Click:Connect(function()
    State.ScriptActive = false
    -- kembalikan grafik ke normal sebelum menutup
    for _, t in ipairs(gfxToggles) do
        pcall(function() t.Set(false, true) end)
    end
    for _, conn in ipairs(_G.JelyzxConnections) do
        pcall(function() conn:Disconnect() end)
    end
    pcall(function() gui:Destroy() end)
    pcall(function() local t = parentGui:FindFirstChild("KENO_LICENSE_TIMER"); if t then t:Destroy() end end)
end)
