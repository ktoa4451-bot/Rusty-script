local Players = game:GetService("Players")
local RS = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TS = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local VIM; pcall(function() VIM = game:GetService("VirtualInputManager") end)
local lp = Players.LocalPlayer

-- имена ресурсов для автофарма (правь под игру или через меню)
local KEYS = {"tree","ore","rock","stone","metal","sulfur","Дерев","дерев","Руда","руда","Камен","камен","Метал","метал","Сера","сера"}
-- имена лута для ESP (ящики, дропы)
local LKEYS = {"crate","loot","chest","box","drop","supply","Ящик","ящик","Сундук","сундук","Лут","лут"}

local S = {esp=false, hit=false, atk=false, prompt=false, farm=false,
           speed=false, inf=false, noclip=false, bright=false,
           box=false, name=false, hp=false, tracer=false,
           aim=false, wall=true, team=false, body=false, silent=false, xray=false, fps=false, oesp=false}
local CFG = {speed=28, hit=9, reach=7, fov=120, smooth=6, espDist=800,
             farmR=150, ui=100, acc=1, oDist=300}
local hasDrawing = pcall(function() local t = Drawing.new("Line"); t:Remove() end)
local xrayOn, xrayOff, optOn, optOff, installSilent -- задаются ниже
local targets, bad, lootList, lootTags = {}, {}, {}, {}

-- сохранение настроек (если executor умеет writefile/readfile)
local HS = game:GetService("HttpService")
local FILE = "rusty_cfg.json"
local function saveCfg()
    if not writefile then return end
    pcall(function() writefile(FILE, HS:JSONEncode({CFG = CFG, KEYS = KEYS, LKEYS = LKEYS})) end)
end
do
    if readfile and isfile and isfile(FILE) then
        pcall(function()
            local d = HS:JSONDecode(readfile(FILE))
            for k, v in pairs(d.CFG or {}) do
                if CFG[k] ~= nil and type(v) == "number" then CFG[k] = v end
            end
            if type(d.KEYS) == "table" and #d.KEYS > 0 then KEYS = d.KEYS end
            if type(d.LKEYS) == "table" and #d.LKEYS > 0 then LKEYS = d.LKEYS end
        end)
    end
end

local running = true
local conns = {}
local cleanups = {}
local gui
local function conn(c) conns[#conns + 1] = c return c end

local function char() return lp.Character end
local function hum() local c = char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function root() local c = char(); return c and c:FindFirstChild("HumanoidRootPart") end

local orig = {Brightness=Lighting.Brightness, ClockTime=Lighting.ClockTime,
              FogEnd=Lighting.FogEnd, GlobalShadows=Lighting.GlobalShadows}
local function restoreLight() for k, v in pairs(orig) do Lighting[k] = v end end

local function clearESP(c)
    local h = c:FindFirstChild("ESP_H"); if h then h:Destroy() end
    local head = c:FindFirstChild("Head")
    local t = head and head:FindFirstChild("ESP_T"); if t then t:Destroy() end
end
local function restoreHit()
    for _, p in ipairs(Players:GetPlayers()) do
        local r = p ~= lp and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if r then r.Size = Vector3.new(2, 2, 1); r.Transparency = 1 end
    end
end

local function unload()
    running = false
    for k in pairs(S) do S[k] = false end
    pcall(restoreHit)
    pcall(restoreLight)
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then pcall(clearESP, p.Character) end
    end
    local h = hum(); if h then h.WalkSpeed = 16 end
    for _, f in ipairs(cleanups) do pcall(f) end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    if gui then gui:Destroy() end
end

local env = getgenv and getgenv() or _G
if env.RustyUnload then pcall(env.RustyUnload) end
env.RustyUnload = unload

-- ============ UI ============
local C = {
    bg = Color3.fromRGB(16, 16, 22), panel = Color3.fromRGB(30, 30, 40),
    side = Color3.fromRGB(22, 22, 30), accent = Color3.fromRGB(88, 118, 255),
    off = Color3.fromRGB(62, 62, 76), text = Color3.fromRGB(235, 235, 245),
    dim = Color3.fromRGB(150, 150, 170), red = Color3.fromRGB(220, 70, 80),
}
local ACC = {
    {"Синий", Color3.fromRGB(88, 118, 255)}, {"Фиолетовый", Color3.fromRGB(150, 110, 255)},
    {"Розовый", Color3.fromRGB(255, 110, 190)}, {"Зелёный", Color3.fromRGB(70, 200, 120)},
    {"Оранжевый", Color3.fromRGB(255, 150, 60)},
}
if ACC[CFG.acc] then C.accent = ACC[CFG.acc][2] end
local themeHooks = {}
local function applyAccent()
    for _, f in ipairs(themeHooks) do pcall(f) end
end

local function new(cls, props, parent)
    local o = Instance.new(cls)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function corner(o, r) new("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o) end

gui = Instance.new("ScreenGui")
gui.Name = "RustyMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999
local okp = pcall(function() gui.Parent = gethui and gethui() or game:GetService("CoreGui") end)
if not okp then gui.Parent = lp:WaitForChild("PlayerGui") end

local function drag(handle, target)
    local dragging, start, startPos = false
    local state = {moved = false}
    conn(handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging, state.moved = true, false
            start, startPos = i.Position, target.Position
            i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end))
    conn(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = i.Position - start
            if d.Magnitude > 6 then state.moved = true end
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                        startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    return state
end

-- уведомления
local toastL = new("TextLabel", {
    Size = UDim2.new(0, 220, 0, 28), Position = UDim2.new(0.5, -110, 0, 64),
    BackgroundColor3 = C.bg, BackgroundTransparency = 1, TextTransparency = 1,
    TextColor3 = C.text, Font = Enum.Font.GothamMedium, TextSize = 14, Text = "",
}, gui)
corner(toastL, 14)
local toastId = 0
local function toast(t)
    toastId += 1
    local id = toastId
    toastL.Text = t
    toastL.BackgroundTransparency, toastL.TextTransparency = 0.15, 0
    task.delay(1.6, function()
        if id == toastId and running then
            TS:Create(toastL, TweenInfo.new(0.3), {BackgroundTransparency = 1, TextTransparency = 1}):Play()
        end
    end)
end

-- окно
local win = new("Frame", {
    Size = UDim2.new(0, 380, 0, 270), Position = UDim2.new(0, 70, 0.12, 0),
    BackgroundColor3 = C.bg, Active = true,
}, gui)
corner(win, 12)
local winStroke = new("UIStroke", {Color = C.accent, Transparency = 0.6, Thickness = 1}, win)
local uiScale = new("UIScale", {Scale = math.clamp(CFG.ui, 60, 140) / 100}, win)
themeHooks[#themeHooks + 1] = function() winStroke.Color = C.accent end

local top = new("Frame", {Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1}, win)
new("TextLabel", {
    Size = UDim2.new(1, -90, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1,
    Text = "Ржавый  •  меню", TextColor3 = C.text, Font = Enum.Font.GothamBold,
    TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left,
}, top)
drag(top, win)

local function topBtn(txt, x, col)
    local b = new("TextButton", {
        Size = UDim2.new(0, 26, 0, 22), Position = UDim2.new(1, x, 0, 5),
        BackgroundColor3 = col, Text = txt, TextColor3 = C.text,
        Font = Enum.Font.GothamBold, TextSize = 14, AutoButtonColor = true,
    }, top)
    corner(b, 6)
    return b
end
local minB = topBtn("–", -64, C.off)
local closeB = topBtn("✕", -34, C.red)

-- плавающая кнопка
local bubble = new("TextButton", {
    Size = UDim2.new(0, 44, 0, 44), Position = UDim2.new(0, 16, 0.5, -22),
    BackgroundColor3 = C.accent, Text = "≡", TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold, TextSize = 24,
}, gui)
corner(bubble, 22)
themeHooks[#themeHooks + 1] = function() bubble.BackgroundColor3 = C.accent end
local bst = drag(bubble, bubble)
local function setOpen(v) win.Visible = v end
bubble.MouseButton1Click:Connect(function()
    if not bst.moved then setOpen(not win.Visible) end
end)
minB.MouseButton1Click:Connect(function() setOpen(false) end)
closeB.MouseButton1Click:Connect(unload)

-- боковая панель и страницы
local side = new("Frame", {
    Size = UDim2.new(0, 84, 1, -38), Position = UDim2.new(0, 6, 0, 32),
    BackgroundColor3 = C.side,
}, win)
corner(side, 10)
new("UIListLayout", {Padding = UDim.new(0, 4)}, side)
new("UIPadding", {PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5)}, side)

local pages, tabBtns, curTab = {}, {}, nil
local function selectTab(name)
    curTab = name
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabBtns) do
        b.BackgroundColor3 = (n == name) and C.accent or C.side
        b.TextColor3 = (n == name) and Color3.new(1, 1, 1) or C.dim
    end
end
local function addTab(name)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.side, Text = name,
        TextColor3 = C.dim, Font = Enum.Font.GothamMedium, TextSize = 14,
    }, side)
    corner(b, 8)
    local p = new("ScrollingFrame", {
        Size = UDim2.new(1, -102, 1, -40), Position = UDim2.new(0, 96, 0, 34),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, win)
    new("UIListLayout", {Padding = UDim.new(0, 6)}, p)
    new("UIPadding", {PaddingTop = UDim.new(0, 2), PaddingRight = UDim.new(0, 6)}, p)
    pages[name], tabBtns[name] = p, b
    b.MouseButton1Click:Connect(function() selectTab(name) end)
    return p
end

-- элементы
local function toggle(page, text, key, cb)
    local row = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.panel, Text = "", AutoButtonColor = false,
    }, page)
    corner(row, 8)
    new("TextLabel", {
        Size = UDim2.new(1, -64, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
        Text = text, TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local sw = new("Frame", {Size = UDim2.new(0, 38, 0, 20), Position = UDim2.new(1, -48, 0.5, -10), BackgroundColor3 = C.off}, row)
    corner(sw, 10)
    local knob = new("Frame", {Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, 2, 0.5, -8), BackgroundColor3 = Color3.new(1, 1, 1)}, sw)
    corner(knob, 8)
    local function render()
        local on = S[key]
        TS:Create(sw, TweenInfo.new(0.15), {BackgroundColor3 = on and C.accent or C.off}):Play()
        TS:Create(knob, TweenInfo.new(0.15), {Position = on and UDim2.new(0, 20, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)}):Play()
    end
    themeHooks[#themeHooks + 1] = function()
        sw.BackgroundColor3 = S[key] and C.accent or C.off
    end
    row.MouseButton1Click:Connect(function()
        S[key] = not S[key]
        render()
        toast(text .. (S[key] and ": вкл" or ": выкл"))
        if cb then cb(S[key]) end
    end)
end

local function slider(page, text, key, min, max, cb)
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.panel}, page)
    corner(row, 8)
    new("TextLabel", {
        Size = UDim2.new(1, -70, 0, 24), Position = UDim2.new(0, 10, 0, 4), BackgroundTransparency = 1,
        Text = text, TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local val = new("TextLabel", {
        Size = UDim2.new(0, 50, 0, 24), Position = UDim2.new(1, -60, 0, 4), BackgroundTransparency = 1,
        Text = tostring(CFG[key]), TextColor3 = C.accent, Font = Enum.Font.GothamBold,
        TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right,
    }, row)
    local hit = new("TextButton", {
        Size = UDim2.new(1, -20, 0, 24), Position = UDim2.new(0, 10, 0, 26),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
    }, row)
    local track = new("Frame", {Size = UDim2.new(1, 0, 0, 6), Position = UDim2.new(0, 0, 0.5, -3), BackgroundColor3 = C.off}, hit)
    corner(track, 3)
    local fill = new("Frame", {Size = UDim2.new((CFG[key] - min) / (max - min), 0, 1, 0), BackgroundColor3 = C.accent}, track)
    corner(fill, 3)
    themeHooks[#themeHooks + 1] = function()
        fill.BackgroundColor3 = C.accent
        val.TextColor3 = C.accent
    end
    local dragging = false
    local function setX(x)
        local a = math.clamp((x - hit.AbsolutePosition.X) / hit.AbsoluteSize.X, 0, 1)
        local v = math.floor(min + (max - min) * a + 0.5)
        CFG[key] = v
        fill.Size = UDim2.new(a, 0, 1, 0)
        val.Text = tostring(v)
        if cb then cb(v) end
    end
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            page.ScrollingEnabled = false
            setX(i.Position.X)
        end
    end)
    conn(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
            setX(i.Position.X)
        end
    end))
    conn(UIS.InputEnded:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1) then
            dragging = false
            page.ScrollingEnabled = true
            saveCfg()
        end
    end))
end

local function button(page, text, cb)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.accent, Text = text,
        TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamMedium, TextSize = 13,
    }, page)
    corner(b, 8)
    themeHooks[#themeHooks + 1] = function() b.BackgroundColor3 = C.accent end
    b.MouseButton1Click:Connect(cb)
    return b
end

local function swatches(page)
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.panel}, page)
    corner(row, 8)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8),
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }, row)
    new("UIPadding", {PaddingLeft = UDim.new(0, 10)}, row)
    for i, a in ipairs(ACC) do
        local b = new("TextButton", {Size = UDim2.new(0, 28, 0, 28), BackgroundColor3 = a[2], Text = ""}, row)
        corner(b, 14)
        b.MouseButton1Click:Connect(function()
            C.accent = a[2]
            CFG.acc = i
            saveCfg()
            applyAccent()
            toast("Цвет: " .. a[1])
        end)
    end
end

local function input(page, label, initial, cb)
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = C.panel}, page)
    corner(row, 8)
    new("TextLabel", {
        Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 4), BackgroundTransparency = 1,
        Text = label, TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local tb = new("TextBox", {
        Size = UDim2.new(1, -20, 0, 26), Position = UDim2.new(0, 10, 0, 26),
        BackgroundColor3 = C.off, Text = initial, PlaceholderText = "имена через запятую",
        TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 13, ClearTextOnFocus = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, row)
    corner(tb, 6)
    tb.FocusLost:Connect(function() cb(tb.Text) end)
    return tb
end

-- вкладки
local pCombat = addTab("Бой")
local pAim = addTab("Аим")
local pFarm = addTab("Фарм")
local pPlayer = addTab("Игрок")
local pVisual = addTab("Визуал")
local pMenu = addTab("Меню")

toggle(pCombat, "Авто-удар", "atk")
slider(pCombat, "Дальность удара", "reach", 4, 20)
toggle(pCombat, "Хитбоксы", "hit", function(v) if not v then restoreHit() end end)
slider(pCombat, "Размер хитбокса (до 1000)", "hit", 4, 1000)

toggle(pFarm, "Авто-фарм", "farm")
toggle(pFarm, "Авто-сбор (E)", "prompt", function(v)
    if v and not fireproximityprompt then toast("В этом executor нет fireproximityprompt") end
end)
slider(pFarm, "Радиус поиска ресурсов", "farmR", 30, 500)

local keyBox = input(pFarm, "Что фармить (имя объекта)", table.concat(KEYS, ","), function(t)
    local list = {}
    for s in t:gmatch("[^,]+") do
        s = s:match("^%s*(.-)%s*$")
        if #s > 0 then list[#list + 1] = s end
    end
    if #list > 0 then
        KEYS = list
        targets = {}
        saveCfg()
        toast("Список ресурсов обновлён")
    end
end)

button(pFarm, "Узнать имя: наведи прицел на дерево", function()
    local cam = workspace.CurrentCamera
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = {char()}
    local res = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 40, rp)
    if not res or not res.Instance or res.Instance:IsA("Terrain") then
        toast("Ничего не найдено, подойди ближе")
        return
    end
    local o = res.Instance
    local m = o:FindFirstAncestorOfClass("Model")
    local name = (m and m ~= workspace and m.Name) or o.Name
    local chain, x = {}, o
    while x and x ~= workspace do chain[#chain + 1] = x.Name; x = x.Parent end
    print("[Ржавый] цепочка объекта:", table.concat(chain, " < "))
    KEYS = {name}
    targets = {}
    keyBox.Text = name
    saveCfg()
    toast("Ресурс: " .. name)
end)

toggle(pPlayer, "Скорость", "speed", function(v) if not v then local h = hum(); if h then h.WalkSpeed = 16 end end end)
slider(pPlayer, "Значение скорости", "speed", 16, 60)
toggle(pPlayer, "Беск. прыжок", "inf")
toggle(pPlayer, "Noclip", "noclip")

local function needDraw(v)
    if v and not hasDrawing then toast("Drawing не поддерживается в этом executor") end
end

toggle(pAim, "Аимбот", "aim")
toggle(pAim, "Silent Aim", "silent", function(v) if v then installSilent() end end)
toggle(pAim, "Проверка стен", "wall")
toggle(pAim, "Не целить своих", "team")
toggle(pAim, "Цель: торс (вместо головы)", "body")
slider(pAim, "Радиус FOV", "fov", 20, 400)
slider(pAim, "Плавность", "smooth", 1, 20)

toggle(pVisual, "Подсветка игроков", "esp")
toggle(pVisual, "ESP: рамки", "box", needDraw)
toggle(pVisual, "ESP: ники", "name", needDraw)
toggle(pVisual, "ESP: здоровье", "hp", needDraw)
toggle(pVisual, "ESP: линии", "tracer", needDraw)
slider(pVisual, "Дальность ESP", "espDist", 100, 3000)
toggle(pVisual, "ESP лута и ящиков", "oesp")
slider(pVisual, "Дальность лута", "oDist", 30, 800)
input(pVisual, "Что подсвечивать (лут)", table.concat(LKEYS, ","), function(t)
    local list = {}
    for s in t:gmatch("[^,]+") do
        s = s:match("^%s*(.-)%s*$")
        if #s > 0 then list[#list + 1] = s end
    end
    if #list > 0 then
        LKEYS = list
        lootList = {}
        saveCfg()
        toast("Список лута обновлён")
    end
end)
toggle(pVisual, "X-Ray", "xray", function(v) if v then task.spawn(xrayOn) else xrayOff() end end)
toggle(pVisual, "Яркость", "bright", function(v) if not v then restoreLight() end end)
toggle(pVisual, "Оптимизация FPS", "fps", function(v) if v then task.spawn(optOn) else optOff() end end)

slider(pMenu, "Размер меню, %", "ui", 60, 140, function(v) uiScale.Scale = v / 100 end)
swatches(pMenu)
button(pMenu, "Сбросить настройки", function()
    if delfile and isfile and isfile(FILE) then pcall(delfile, FILE) end
    toast("Сброшено, перезапусти скрипт")
end)
button(pMenu, "Выгрузить скрипт", unload)

selectTab("Бой")

-- ============ ЛОГИКА ============
local function applyESP(p)
    local c = p.Character
    if not c then return end
    if not c:FindFirstChild("ESP_H") then
        local h = Instance.new("Highlight")
        h.Name = "ESP_H"
        h.FillColor = Color3.fromRGB(255, 60, 60)
        h.FillTransparency = 0.6
        h.Parent = c
    end
    local head = c:FindFirstChild("Head")
    if head and not head:FindFirstChild("ESP_T") then
        local g = Instance.new("BillboardGui")
        g.Name = "ESP_T"
        g.Size = UDim2.new(0, 120, 0, 24)
        g.AlwaysOnTop = true
        g.StudsOffset = Vector3.new(0, 2.5, 0)
        local l = Instance.new("TextLabel", g)
        l.Size = UDim2.new(1, 0, 1, 0)
        l.BackgroundTransparency = 1
        l.TextColor3 = Color3.new(1, 1, 1)
        l.TextStrokeTransparency = 0
        l.TextSize = 13
        l.Font = Enum.Font.GothamBold
        g.Parent = head
    end
    local r, mr = c:FindFirstChild("HumanoidRootPart"), root()
    local lab = head and head:FindFirstChild("ESP_T") and head.ESP_T:FindFirstChildOfClass("TextLabel")
    if lab and r and mr then
        lab.Text = p.Name .. " [" .. math.floor((r.Position - mr.Position).Magnitude) .. "]"
    end
end

task.spawn(function()
    while running do
        task.wait(0.5)
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp and p.Character then
                if S.esp then applyESP(p) else clearESP(p.Character) end
                local r = p.Character:FindFirstChild("HumanoidRootPart")
                if r and S.hit then
                    r.Size = Vector3.new(CFG.hit, CFG.hit, CFG.hit)
                    r.Transparency = CFG.hit > 30 and 1 or 0.7
                    r.CanCollide = false
                end
            end
        end
    end
end)

-- поиск ресурсов
local function isTarget(n)
    local l = n:lower()
    for _, k in ipairs(KEYS) do
        if n:sub(1, #k) == k or l:sub(1, #k) == k:lower() then return true end
    end
end
task.spawn(function()
    while running do
        if S.atk or S.farm then
            local list, i = {}, 0
            for _, d in ipairs(workspace:GetDescendants()) do
                i += 1
                if i % 3000 == 0 then task.wait() end
                if (d:IsA("Model") or d:IsA("BasePart")) and isTarget(d.Name)
                    and not (d.Parent and d.Parent ~= workspace and isTarget(d.Parent.Name))
                    and not Players:GetPlayerFromCharacter(d) then
                    list[#list + 1] = d
                end
            end
            targets = list
        end
        task.wait(4)
    end
end)

local function nearest()
    local r = root()
    if not r then return end
    local bp, bd, bo
    for _, o in ipairs(targets) do
        if o.Parent and not (bad[o] and bad[o] > os.clock()) then
            local ok2, pos = pcall(function()
                return o:IsA("Model") and o:GetPivot().Position or o.Position
            end)
            if ok2 then
                local d = (pos - r.Position).Magnitude
                if d <= CFG.farmR and (not bd or d < bd) then bd, bp, bo = d, pos, o end
            end
        end
    end
    return bp, bd, bo
end

-- кнопка «Удар»
local punchBtn
local PUNCH = {["Удар"]=true, ["Ударить"]=true, ["Атака"]=true, ["Attack"]=true, ["Hit"]=true}
local lastFind = 0
local function findPunch()
    if punchBtn and punchBtn.Parent then return punchBtn end
    if os.clock() - lastFind < 3 then return end
    lastFind = os.clock()
    local pg = lp:FindFirstChild("PlayerGui")
    if not pg then return end
    for _, d in ipairs(pg:GetDescendants()) do
        if (d:IsA("TextLabel") or d:IsA("TextButton")) and PUNCH[d.Text] then
            local b = d:IsA("GuiButton") and d or d:FindFirstAncestorWhichIsA("GuiButton")
            if b then punchBtn = b return b end
        end
    end
end

local function punch()
    local b = findPunch()
    if b then
        pcall(function()
            if getconnections then
                for _, ev in ipairs({b.MouseButton1Down, b.MouseButton1Click, b.Activated, b.TouchTap}) do
                    for _, c in ipairs(getconnections(ev)) do pcall(function() c:Fire() end) end
                end
            end
        end)
        if VIM then
            pcall(function()
                local p = b.AbsolutePosition + b.AbsoluteSize / 2 + GuiService:GetGuiInset()
                VIM:SendMouseButtonEvent(p.X, p.Y, 0, true, game, 0)
                VIM:SendMouseButtonEvent(p.X, p.Y, 0, false, game, 0)
            end)
        end
    end
    local c = char()
    local tool = c and c:FindFirstChildOfClass("Tool")
    if tool then pcall(function() tool:Activate() end) end
    if not b and VIM then -- кнопки нет: тап по центру экрана
        pcall(function()
            local v = workspace.CurrentCamera.ViewportSize / 2
            VIM:SendMouseButtonEvent(v.X, v.Y, 0, true, game, 0)
            VIM:SendMouseButtonEvent(v.X, v.Y, 0, false, game, 0)
        end)
    end
end

local cur, curT, curD
task.spawn(function()
    while running do
        task.wait(0.25)
        if S.atk or S.farm then
            local r, h = root(), hum()
            if r and h then
                local tp, td, obj = nearest()
                if obj ~= cur then cur, curT, curD = obj, os.clock(), td end
                if S.farm and tp and td > CFG.reach then
                    h:MoveTo(tp)
                    if os.clock() - curT > 4 then
                        if curD - td < 1.5 then
                            bad[obj] = os.clock() + 30 -- застряли: пропускаем цель на 30 сек
                            h.Jump = true
                            cur = nil
                        else
                            curT, curD = os.clock(), td
                        end
                    end
                elseif obj then
                    curT, curD = os.clock(), td
                end
                local hit = false
                if tp and td <= CFG.reach + 3 then
                    local cam = workspace.CurrentCamera
                    cam.CFrame = CFrame.lookAt(cam.CFrame.Position, tp)
                    hit = true
                end
                for _, p in ipairs(Players:GetPlayers()) do
                    local tr = p ~= lp and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
                    if tr and (tr.Position - r.Position).Magnitude < CFG.reach + 7 then hit = true break end
                end
                if hit then punch() end
            end
        end
    end
end)

-- авто-сбор подсказок
local prompts = {}
local function addP(p) if p:IsA("ProximityPrompt") then prompts[p] = true end end
task.spawn(function()
    local i = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        addP(d)
        i += 1
        if i % 3000 == 0 then task.wait() end
    end
end)
conn(workspace.DescendantAdded:Connect(addP))

task.spawn(function()
    while running do
        task.wait(0.3)
        local r = root()
        if S.prompt and r and fireproximityprompt then
            for p in pairs(prompts) do
                if not p.Parent then
                    prompts[p] = nil
                elseif p.Enabled then
                    local par = p.Parent
                    local ok3, pos = pcall(function()
                        if par:IsA("BasePart") then return par.Position end
                        if par:IsA("Attachment") then return par.WorldPosition end
                        if par:IsA("Model") then return par:GetPivot().Position end
                    end)
                    if ok3 and pos and (pos - r.Position).Magnitude <= p.MaxActivationDistance + 1 then
                        p.HoldDuration = 0
                        pcall(fireproximityprompt, p)
                    end
                end
            end
        end
    end
end)

-- игрок
conn(UIS.JumpRequest:Connect(function()
    if S.inf then
        local h = hum()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

conn(RS.Heartbeat:Connect(function()
    local h = hum()
    if h and S.speed then h.WalkSpeed = CFG.speed end
    if S.bright then
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 1e6
        Lighting.GlobalShadows = false
    end
end))

conn(RS.Stepped:Connect(function()
    if S.noclip and char() then
        for _, p in ipairs(char():GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end
end))

-- ============ ESP (Drawing) ============
local esp = {}
local fovRing
if hasDrawing then
    pcall(function()
        fovRing = Drawing.new("Circle")
        fovRing.Thickness, fovRing.NumSides, fovRing.Filled = 1, 64, false
        fovRing.Color = C.accent
        fovRing.Visible = false
    end)
end

local function newESP()
    local d = {
        box = Drawing.new("Square"), name = Drawing.new("Text"),
        hpBg = Drawing.new("Line"), hp = Drawing.new("Line"), tr = Drawing.new("Line"),
    }
    d.box.Thickness, d.box.Filled, d.box.Color = 1, false, C.accent
    d.name.Size, d.name.Center, d.name.Outline, d.name.Color = 13, true, true, C.text
    d.hpBg.Thickness, d.hpBg.Color = 3, Color3.new(0, 0, 0)
    d.hp.Thickness = 1.5
    d.tr.Thickness, d.tr.Color = 1, C.accent
    return d
end
local function hideESP(d) for _, o in pairs(d) do o.Visible = false end end
local function killESP(p)
    local d = esp[p]
    if d then
        for _, o in pairs(d) do pcall(function() o:Remove() end) end
        esp[p] = nil
    end
end
conn(Players.PlayerRemoving:Connect(killESP))
cleanups[#cleanups + 1] = function()
    for p in pairs(esp) do killESP(p) end
    if fovRing then pcall(function() fovRing:Remove() end) end
end

conn(RS.RenderStepped:Connect(function()
    if not hasDrawing then return end
    local cam = workspace.CurrentCamera
    if fovRing then
        fovRing.Visible = S.aim or S.silent
        if S.aim or S.silent then
            fovRing.Radius = CFG.fov
            fovRing.Color = C.accent
            fovRing.Position = cam.ViewportSize / 2
        end
    end
    local any = S.box or S.name or S.hp or S.tracer
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local c = p.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            local head = c and c:FindFirstChild("Head")
            local h = c and c:FindFirstChildOfClass("Humanoid")
            local d = esp[p]
            local shown = false
            if any and r and head and h and h.Health > 0 then
                local ps, on = cam:WorldToViewportPoint(r.Position)
                if on and ps.Z <= CFG.espDist then
                    d = d or newESP()
                    esp[p] = d
                    local top = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.9, 0))
                    local bot = cam:WorldToViewportPoint(r.Position - Vector3.new(0, 3, 0))
                    local hgt = math.abs(bot.Y - top.Y)
                    local wid = hgt / 2
                    local x, y = ps.X - wid / 2, top.Y
                    d.box.Visible = S.box
                    d.box.Color, d.tr.Color = C.accent, C.accent
                    d.box.Position, d.box.Size = Vector2.new(x, y), Vector2.new(wid, hgt)
                    d.name.Visible = S.name
                    d.name.Text = p.Name .. " [" .. math.floor(ps.Z) .. "]"
                    d.name.Position = Vector2.new(ps.X, y - 16)
                    d.hpBg.Visible, d.hp.Visible = S.hp, S.hp
                    if S.hp then
                        local k = math.clamp(h.Health / math.max(h.MaxHealth, 1), 0, 1)
                        d.hpBg.From, d.hpBg.To = Vector2.new(x - 5, y), Vector2.new(x - 5, y + hgt)
                        d.hp.From, d.hp.To = Vector2.new(x - 5, y + hgt), Vector2.new(x - 5, y + hgt - hgt * k)
                        d.hp.Color = Color3.fromRGB(255 * (1 - k), 255 * k, 60)
                    end
                    d.tr.Visible = S.tracer
                    if S.tracer then
                        d.tr.From = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y)
                        d.tr.To = Vector2.new(ps.X, ps.Y)
                    end
                    shown = true
                end
            end
            if not shown and d then hideESP(d) end
        end
    end
end))

-- ============ Аимбот ============
local function visible(part, c)
    local cam = workspace.CurrentCamera
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = {char(), c}
    return workspace:Raycast(cam.CFrame.Position, part.Position - cam.CFrame.Position, rp) == nil
end

local function closest()
    local cam = workspace.CurrentCamera
    local ctr = cam.ViewportSize / 2
    local best, bd
    for _, p in ipairs(Players:GetPlayers()) do
        local c = p ~= lp and p.Character
        local head = c and c:FindFirstChild(S.body and "HumanoidRootPart" or "Head")
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if head and h and h.Health > 0 and not (S.team and p.Team ~= nil and p.Team == lp.Team) then
            local sp, on = cam:WorldToViewportPoint(head.Position)
            if on then
                local d = (Vector2.new(sp.X, sp.Y) - ctr).Magnitude
                if d < CFG.fov and (not bd or d < bd) and (not S.wall or visible(head, c)) then
                    best, bd = head, d
                end
            end
        end
    end
    return best
end

conn(RS.RenderStepped:Connect(function()
    if not S.aim then return end
    local t = closest()
    if t then
        local cam = workspace.CurrentCamera
        local a = math.clamp(1 / CFG.smooth, 0.03, 1)
        cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, t.Position), a)
    end
end))

-- ============ X-Ray ============
local xr = {}
xrayOff = function()
    for o in pairs(xr) do pcall(function() o.LocalTransparencyModifier = 0 end) end
    xr = {}
end
xrayOn = function()
    local i = 0
    for _, o in ipairs(workspace:GetDescendants()) do
        i += 1
        if i % 3000 == 0 then
            task.wait()
            if not S.xray then return end
        end
        if o:IsA("BasePart") and not o:IsA("Terrain") and not xr[o] then
            local m = o:FindFirstAncestorOfClass("Model")
            if not (m and m:FindFirstChildOfClass("Humanoid")) then
                xr[o] = true
                pcall(function() o.LocalTransparencyModifier = 0.8 end)
            end
        end
    end
end
task.spawn(function()
    while running do
        if S.xray then xrayOn() end
        task.wait(3)
    end
end)
cleanups[#cleanups + 1] = function() xrayOff() end

-- ============ Оптимизация FPS ============
local optBak, q0 = {}, nil
optOn = function()
    Lighting.GlobalShadows = false
    pcall(function()
        q0 = q0 or settings().Rendering.QualityLevel
        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
    end)
    for _, e in ipairs(Lighting:GetChildren()) do
        if e:IsA("PostEffect") and optBak[e] == nil then
            optBak[e] = e.Enabled
            e.Enabled = false
        end
    end
    local i = 0
    for _, o in ipairs(workspace:GetDescendants()) do
        i += 1
        if i % 3000 == 0 then task.wait() end
        if (o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam")) and optBak[o] == nil then
            optBak[o] = o.Enabled
            o.Enabled = false
        end
    end
end
optOff = function()
    for o, v in pairs(optBak) do pcall(function() o.Enabled = v end) end
    optBak = {}
    pcall(function() Lighting.GlobalShadows = orig.GlobalShadows end)
    pcall(function() if q0 then settings().Rendering.QualityLevel = q0 end end)
end
cleanups[#cleanups + 1] = function() optOff() end

-- ============ ESP лута ============
local function lootMatch(n)
    local l = n:lower()
    for _, k in ipairs(LKEYS) do
        if l:find(k:lower(), 1, true) then return true end
    end
end
local function partOf(o)
    if o:IsA("BasePart") then return o end
    return o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart", true)
end
local function clearLoot()
    for _, g in pairs(lootTags) do pcall(function() g:Destroy() end) end
    lootTags = {}
end
cleanups[#cleanups + 1] = clearLoot

task.spawn(function()
    while running do
        if S.oesp then
            local list, i = {}, 0
            for _, d in ipairs(workspace:GetDescendants()) do
                i += 1
                if i % 3000 == 0 then task.wait() end
                if (d:IsA("Model") or d:IsA("BasePart")) and lootMatch(d.Name)
                    and not (d.Parent and d.Parent:IsA("Model") and lootMatch(d.Parent.Name))
                    and not Players:GetPlayerFromCharacter(d) then
                    list[#list + 1] = d
                end
            end
            lootList = list
        end
        task.wait(5)
    end
end)

task.spawn(function()
    while running do
        task.wait(0.5)
        if not S.oesp then
            if next(lootTags) then clearLoot() end
        else
            local r = root()
            if r then
                local near, seen = {}, {}
                for _, o in ipairs(lootList) do
                    if o.Parent then
                        local p = partOf(o)
                        if p then
                            local d = (p.Position - r.Position).Magnitude
                            if d <= CFG.oDist then near[#near + 1] = {o, p, d} end
                        end
                    end
                end
                table.sort(near, function(a, b) return a[3] < b[3] end)
                for i = 1, math.min(#near, 60) do
                    local o, p, d = near[i][1], near[i][2], near[i][3]
                    seen[o] = true
                    local g = lootTags[o]
                    if not g or not g.Parent then
                        g = Instance.new("BillboardGui")
                        g.Name = "ESP_L"
                        g.Size = UDim2.new(0, 140, 0, 20)
                        g.AlwaysOnTop = true
                        local l = Instance.new("TextLabel", g)
                        l.Size = UDim2.new(1, 0, 1, 0)
                        l.BackgroundTransparency = 1
                        l.TextColor3 = Color3.fromRGB(255, 210, 80)
                        l.TextStrokeTransparency = 0
                        l.TextSize = 12
                        l.Font = Enum.Font.GothamBold
                        g.Parent = p
                        lootTags[o] = g
                    end
                    local lab = g:FindFirstChildOfClass("TextLabel")
                    if lab then lab.Text = o.Name .. " [" .. math.floor(d) .. "]" end
                end
                for o, g in pairs(lootTags) do
                    if not seen[o] then
                        pcall(function() g:Destroy() end)
                        lootTags[o] = nil
                    end
                end
            end
        end
    end
end)

-- ============ Silent Aim ============
local silentPart
local hooked = false
installSilent = function()
    if hooked then return end
    if not (hookmetamethod and getnamecallmethod and checkcaller and newcclosure) then
        toast("Silent Aim не поддерживается в этом executor")
        return
    end
    local ok = pcall(function()
        local oldNC
        oldNC = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            if S.silent and silentPart and not checkcaller() then
                local m = getnamecallmethod()
                if self == workspace then
                    local a = table.pack(...)
                    if m == "Raycast" and typeof(a[1]) == "Vector3" and typeof(a[2]) == "Vector3" then
                        a[2] = (silentPart.Position - a[1]).Unit * a[2].Magnitude
                        return oldNC(self, table.unpack(a, 1, a.n))
                    elseif (m == "FindPartOnRay" or m == "FindPartOnRayWithIgnoreList"
                        or m == "FindPartOnRayWithWhitelist") and typeof(a[1]) == "Ray" then
                        local o = a[1].Origin
                        a[1] = Ray.new(o, (silentPart.Position - o).Unit * a[1].Direction.Magnitude)
                        return oldNC(self, table.unpack(a, 1, a.n))
                    end
                end
            end
            return oldNC(self, ...)
        end))
        local oldIdx
        oldIdx = hookmetamethod(game, "__index", newcclosure(function(self, k)
            if (k == "Hit" or k == "Target") and S.silent and silentPart and not checkcaller()
                and typeof(self) == "Instance" and self:IsA("Mouse") then
                if k == "Hit" then return silentPart.CFrame end
                return silentPart
            end
            return oldIdx(self, k)
        end))
    end)
    hooked = ok
    if not ok then toast("Не удалось включить Silent Aim") end
end

conn(RS.Heartbeat:Connect(function()
    silentPart = S.silent and closest() or nil
end))
cleanups[#cleanups + 1] = function() silentPart = nil end

-- анти-афк
conn(lp.Idled:Connect(function()
    pcall(function()
        local VU = game:GetService("VirtualUser")
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end)
end))

-- RightShift прячет/показывает меню (ПК)
conn(UIS.InputBegan:Connect(function(i, gp)
    if not gp and i.KeyCode == Enum.KeyCode.RightShift then setOpen(not win.Visible) end
end))

toast("Меню загружено")
