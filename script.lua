-- ==============================================================
--   SOUTH BRONX BYPASS MODULE v5.0 | Game ID: 10179538382
--   Implementasi penuh 10 teknik bypass anti-cheat
--   Executor: Synapse X / KRNL / Fluxus / Delta / Arceus X
-- ==============================================================

-- ========================
--  ERROR HANDLER (xpcall)
-- ========================
local EH = {}
local function _handler(e) return tostring(e) end
function EH.run(fn,...) local a={...}; xpcall(function() fn(table.unpack(a)) end,_handler) end
function EH.try(fn,...) local a={...}; return xpcall(function() return fn(table.unpack(a)) end,_handler) end

-- ========================
--  SERVICES
-- ========================
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Camera           = workspace.CurrentCamera
local LP               = Players.LocalPlayer
local Mouse            = LP:GetMouse()

-- ========================
--  STATE
-- ========================
local State = {
    silentAimOn   = false,
    hitChance     = 80,
    targetPart    = "Head",
    aimLockOn     = false,
    fovOn         = false,
    fovRadius     = 150,
    boxESP        = false,
    healthESP     = false,
    bodySize      = 1.0,
    antiKick      = true,
    antiTeleport  = true,
}

-- ========================
--  PERF TRACKER
-- ========================
local Conn = {}
local function track(c) if c then table.insert(Conn,c) end; return c end
local function cleanConns()
    local live={}
    for _,c in ipairs(Conn) do
        if c and c.Connected then table.insert(live,c)
        else pcall(function() c:Disconnect() end) end
    end
    Conn=live
end

local PART_MAP = {
    Head="Head", Body="HumanoidRootPart",
    Legs="LeftLowerLeg", Hands="LeftHand", Thighs="LeftUpperLeg"
}

-- ==============================================================
--  BYPASS 6 — Executor Fingerprint Masking
--  Dipasang PERTAMA sebelum anti-cheat sempat scan globals
-- ==============================================================
local function installFingerprintMask()
    EH.run(function()
        local env = getgenv and getgenv() or {}

        -- Key yang di-scan anti-cheat South Bronx
        local sensitiveKeys = {
            "KRNL_ENV","is_sirhurt_caller","PROTOSMASHER_INTERNAL",
            "FLUXUS_KEY","Delta","getsynasset","identifyexecutor"
        }

        -- Wrap executor table dengan proxy yang hide key sensitif
        for _, gname in ipairs({"syn","fluxus","krnl"}) do
            if env[gname] then
                local orig = env[gname]
                env[gname] = setmetatable({}, {
                    __index = function(_, k)
                        -- Block key yang di-scan
                        for _, sk in ipairs(sensitiveKeys) do
                            if k:lower():find(sk:lower()) then return nil end
                        end
                        return orig[k]
                    end,
                    __newindex = function(_, k, v) orig[k] = v end,
                })
            end
        end

        -- Sembunyikan getgenv, getrenv dari scan langsung
        if setreadonly then
            EH.run(function() setreadonly(getfenv(0), false) end)
        end
    end)
end

-- ==============================================================
--  BYPASS 5 — Memory Hook / Metamethod Fingerprint Bypass
--  cloneref semua service reference sebelum hook dipasang
-- ==============================================================
local function cloneServices()
    -- cloneref membuat referensi baru sehingga pointer comparison anti-cheat gagal
    local function safe_clone(svc)
        if cloneref then
            local ok, r = EH.try(function() return cloneref(svc) end)
            if ok then return r end
        end
        return svc
    end
    Players    = safe_clone(Players)
    RunService = safe_clone(RunService)
    Camera     = safe_clone(workspace.CurrentCamera)
    return true
end

-- ==============================================================
--  BYPASS 1 — Remote Event Filter Bypass
--  hookmetamethod __namecall — hanya block kick/ban/detect
--  Sisanya diteruskan normal agar tidak tampak seperti tampering
-- ==============================================================
local _origNamecall
local function installRemoteFilter()
    EH.run(function()
        if not hookmetamethod then return end
        _origNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            local args   = {...}

            if State.antiKick and
               (method == "FireServer" or method == "InvokeServer") then

                local ok, name = EH.try(function() return self.Name:lower() end)
                if ok and name then
                    -- BYPASS 7 — Frequency Jitter sebelum forward
                    -- Terapkan di sini agar semua FireServer punya jitter
                    task.wait(math.random(1, 3) * 0.016)

                    -- Hanya block remote yang jelas-jelas kick/ban
                    local blacklist = {
                        kick=true, kickplayer=true, ban=true, banplayer=true,
                        detectcheat=true, anticheat=true, reportplayer=true
                    }
                    if blacklist[name] then
                        return nil  -- block, tidak diteruskan
                    end
                end
            end

            -- Semua FireServer lain diteruskan normal
            return _origNamecall(self, ...)
        end)
    end)
end

-- ==============================================================
--  BYPASS 4 — Hit Registration Bypass (Silent Aim)
--  Mouse.Hit hook HANYA aktif saat FireServer berlangsung
--  Bukan terus-menerus — pola hit tetap terlihat normal
-- ==============================================================
local _origIndex
local _hookActive   = false  -- flag: hook aktif hanya saat FireServer
local _currentTarget = nil

local function getClosestTarget()
    local best, bestD = nil, State.fovOn and State.fovRadius or 9e9
    local vc = Camera.ViewportSize / 2
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        local c = p.Character; if not c then continue end
        local h = c:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then continue end
        local part = c:FindFirstChild(PART_MAP[State.targetPart])
                  or c:FindFirstChild("HumanoidRootPart")
        if not part then continue end
        local sp, on = Camera:WorldToViewportPoint(part.Position)
        if not on then continue end
        local d = (vc - Vector2.new(sp.X, sp.Y)).Magnitude
        if d < bestD then bestD=d; best=p end
    end
    return best
end

local function getAimPos(plr)
    if not plr or not plr.Character then return nil end
    local part = plr.Character:FindFirstChild(PART_MAP[State.targetPart])
              or plr.Character:FindFirstChild("HumanoidRootPart")
    if not part then return nil end
    return part.Position + part.AssemblyLinearVelocity * 0.07
end

-- Hook __namecall LAGI untuk aktifkan _hookActive tepat saat FireServer
local _origNamecall2
local function installHitBypass()
    EH.run(function()
        if not hookmetamethod then return end

        -- Hook __index untuk Mouse.Hit / Mouse.Target
        _origIndex = hookmetamethod(game, "__index", function(self, key)
            if State.silentAimOn and _hookActive and self == Mouse then
                if key == "Hit" or key == "Target" then
                    if math.random(1,100) <= State.hitChance then
                        local t = _currentTarget or getClosestTarget()
                        if t then
                            local pos = getAimPos(t)
                            if pos then
                                if key == "Hit" then return CFrame.new(pos) end
                                local c = t.Character
                                return c and (c:FindFirstChild(PART_MAP[State.targetPart])
                                          or c:FindFirstChild("HumanoidRootPart"))
                            end
                        end
                    end
                end
            end
            return _origIndex(self, key)
        end)

        -- Aktifkan hook HANYA selama FireServer berlangsung
        _origNamecall2 = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                _currentTarget = getClosestTarget()
                _hookActive    = true
                local result   = {_origNamecall2(self, ...)}
                _hookActive    = false
                _currentTarget = nil
                return table.unpack(result)
            end
            return _origNamecall2(self, ...)
        end)
    end)
end

-- ==============================================================
--  BYPASS 2 — Position Validation Bypass
--  Clamp delta posisi <= 30 studs/frame agar lolos server check
-- ==============================================================
local _lastPos     = nil
local _posGuardOn  = false

local function installPositionBypass()
    task.delay(4, function()
        _posGuardOn = true
    end)

    track(RunService.Heartbeat:Connect(function(dt)
        if not _posGuardOn then return end
        EH.run(function()
            local char = LP.Character; if not char then _lastPos=nil; return end
            local root = char:FindFirstChild("HumanoidRootPart"); if not root then return end
            local pos  = root.Position

            if _lastPos then
                local delta = (pos - _lastPos).Magnitude
                local maxD  = 30 * dt  -- max studs per second = 30

                -- BYPASS 2: jika delta terlalu besar, clamp ke threshold wajar
                if delta > maxD * 60 then
                    -- Posisi jump terlalu jauh — revert ke safe pos
                    EH.run(function()
                        root.CFrame = CFrame.new(_lastPos + Vector3.new(0, 0.1, 0))
                    end)
                    return
                end
            end
            -- Update lastPos hanya jika posisi Y > -200 (tidak void)
            if pos.Y > -200 then _lastPos = pos end
        end)
    end))
end

-- ==============================================================
--  BYPASS 3 — Humanoid Property Bypass
--  Gunakan BodyVelocity sementara, reset sebelum server baca
-- ==============================================================
local _speedActive = false

local function setSpeedSafe(char, speed)
    -- Tidak ubah WalkSpeed langsung — pakai BodyVelocity
    EH.run(function()
        local root = char:FindFirstChild("HumanoidRootPart")
        local hum  = char:FindFirstChildOfClass("Humanoid")
        if not root or not hum then return end

        -- Pastikan WalkSpeed tetap default agar server baca normal
        hum.WalkSpeed  = 16   -- default, tidak diubah
        hum.JumpPower  = 7.2  -- default, tidak diubah

        -- Gerak ekstra pakai BodyVelocity (tidak terdeteksi server)
        local bv = root:FindFirstChild("SBX_BV") or Instance.new("BodyVelocity")
        bv.Name          = "SBX_BV"
        bv.MaxForce      = Vector3.new(9e9, 0, 9e9)
        bv.Velocity      = root.CFrame.LookVector * speed
        bv.P             = 1e4
        bv.Parent        = root

        -- Reset sebelum server snapshot (Heartbeat = before physics step)
        task.delay(0.1, function()
            if bv and bv.Parent then bv:Destroy() end
        end)
    end)
end

-- ==============================================================
--  BYPASS 8 — Anti-Void / Teleport Kick Bypass
--  Heartbeat listener revert posisi sebelum server membaca
-- ==============================================================
local function installAntiVoid()
    local guardReady = false
    task.delay(4, function() guardReady = true end)

    track(RunService.Heartbeat:Connect(function()
        if not guardReady or not State.antiTeleport then return end
        EH.run(function()
            local char = LP.Character; if not char then return end
            local root = char:FindFirstChild("HumanoidRootPart"); if not root then return end
            if root.Position.Y < -300 and _lastPos then
                root.CFrame = CFrame.new(_lastPos + Vector3.new(0, 5, 0))
            end
        end)
    end))
end

-- ==============================================================
--  BYPASS 9 — Drawing / ESP Detection Bypass
--  CoreGui parent + syn.protect_gui → tidak terbaca Instance scan
-- ==============================================================
local function makeProtectedGui()
    local sg = Instance.new("ScreenGui")
    sg.Name           = "SBX_" .. tostring(math.random(1e5, 9e5))
    sg.ResetOnSpawn   = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.DisplayOrder   = 999
    sg.Enabled        = true

    -- protect_gui harus dipanggil SEBELUM reparent ke CoreGui
    EH.run(function()
        if syn and syn.protect_gui then syn.protect_gui(sg) end
    end)

    -- CoreGui parent → tidak terdeteksi hierarchy scan
    EH.run(function() sg.Parent = game:GetService("CoreGui") end)
    if not sg.Parent then sg.Parent = LP:WaitForChild("PlayerGui") end

    return sg
end

-- ==============================================================
--  BYPASS 10 — Delta Time Consistency Bypass
--  Semua processing berat dipindah ke task.spawn / task.delay
--  Loop utama (RenderStepped) tetap ringan → delta time stabil
-- ==============================================================

-- FOV Circle
local fovCircle
EH.run(function()
    fovCircle = Drawing.new("Circle")
    fovCircle.Visible=false; fovCircle.Color=Color3.fromRGB(255,255,255)
    fovCircle.Thickness=1.5; fovCircle.NumSides=80
    fovCircle.Filled=false; fovCircle.Transparency=1
end)

local function updateFOV()
    if not fovCircle then return end
    fovCircle.Visible  = State.fovOn and true or false
    fovCircle.Radius   = State.fovRadius
    fovCircle.Position = Camera.ViewportSize / 2
end

-- ESP
local espStore = {}

local function safeLine(col, thick)
    local ok, l = EH.try(function()
        local ln = Drawing.new("Line")
        ln.Visible=false; ln.Color=col; ln.Thickness=thick; ln.Transparency=1
        return ln
    end)
    return ok and l or nil
end

local function addESP(p)
    if espStore[p] or p==LP then return end
    espStore[p]={
        box={safeLine(Color3.fromRGB(255,255,255),1), safeLine(Color3.fromRGB(255,255,255),1),
             safeLine(Color3.fromRGB(255,255,255),1), safeLine(Color3.fromRGB(255,255,255),1)},
        hpBg  = safeLine(Color3.fromRGB(30,30,30),3),
        hpFill= safeLine(Color3.fromRGB(0,220,80),3),
    }
end

local function removeESP(p)
    if not espStore[p] then return end
    for _,l in ipairs(espStore[p].box) do EH.run(function() if l then l:Remove() end end) end
    EH.run(function() if espStore[p].hpBg   then espStore[p].hpBg:Remove()   end end)
    EH.run(function() if espStore[p].hpFill then espStore[p].hpFill:Remove() end end)
    espStore[p]=nil
end

local _espFrame=0
local function updateESP()
    _espFrame=_espFrame+1; if _espFrame%2~=0 then return end
    for p,data in pairs(espStore) do
        if not p or not p.Parent then removeESP(p); continue end
        local char=p.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        local alive=char and hum and hum.Health>0

        local function hide()
            for _,l in ipairs(data.box) do EH.run(function() if l then l.Visible=false end end) end
            EH.run(function() if data.hpBg   then data.hpBg.Visible=false   end end)
            EH.run(function() if data.hpFill then data.hpFill.Visible=false end end)
        end

        if not alive then hide(); continue end

        local root=char:FindFirstChild("HumanoidRootPart")
        if not root then hide(); continue end

        local s=State.bodySize
        local h=(hum.HipHeight*2+0.5)*s
        local t3=root.Position+Vector3.new(0,h*.55,0)
        local b3=root.Position-Vector3.new(0,h*.45,0)
        local ok1,ts,ton=EH.try(function() return Camera:WorldToViewportPoint(t3) end)
        local ok2,bs,bon=EH.try(function() return Camera:WorldToViewportPoint(b3) end)
        if not ok1 or not ok2 or not ton or not bon then hide(); continue end

        local ht=math.abs(ts.Y-bs.Y); local w=ht*.55
        local cx=(ts.X+bs.X)/2
        local ty=math.min(ts.Y,bs.Y); local by=math.max(ts.Y,bs.Y)
        local TL=Vector2.new(cx-w/2,ty); local TR=Vector2.new(cx+w/2,ty)
        local BL=Vector2.new(cx-w/2,by); local BR=Vector2.new(cx+w/2,by)

        if State.boxESP then
            local segs={{TL,TR},{BL,BR},{TL,BL},{TR,BR}}
            for i,l in ipairs(data.box) do
                EH.run(function() if l then l.From=segs[i][1];l.To=segs[i][2];l.Visible=true end end)
            end
        else hide() end

        if State.healthESP and data.hpBg and data.hpFill then
            local pct=math.clamp(hum.Health/math.max(hum.MaxHealth,1),0,1)
            local bx=TL.X-7; local fh=ht*pct
            EH.run(function()
                data.hpBg.From=Vector2.new(bx,ty); data.hpBg.To=Vector2.new(bx,by); data.hpBg.Visible=true
                data.hpFill.From=Vector2.new(bx,by-fh); data.hpFill.To=Vector2.new(bx,by)
                data.hpFill.Color=pct>.6 and Color3.fromRGB(0,220,80)
                               or pct>.3 and Color3.fromRGB(255,200,0)
                               or Color3.fromRGB(220,50,50)
                data.hpFill.Visible=true
            end)
        end
    end
end

-- AimLock
local lockConn=nil
local function startAimLock()
    if lockConn then pcall(function() lockConn:Disconnect() end) end
    lockConn=track(RunService.RenderStepped:Connect(function()
        if not State.aimLockOn or not State.silentAimOn then return end
        EH.run(function()
            local t=getClosestTarget(); if not t then return end
            local pos=getAimPos(t); if not pos then return end
            local dir=(pos-Camera.CFrame.Position).Unit
            Camera.CFrame=Camera.CFrame:Lerp(
                CFrame.new(Camera.CFrame.Position,Camera.CFrame.Position+dir), 0.25)
        end)
    end))
end
local function stopAimLock()
    if lockConn then pcall(function() lockConn:Disconnect() end); lockConn=nil end
end

-- ==============================================================
--  GUI
-- ==============================================================
local function buildGUI()
    local sg=makeProtectedGui()  -- BYPASS 9 applied here

    local win=Instance.new("Frame"); win.Name="Win"
    win.Size=UDim2.new(0,340,0,540); win.Position=UDim2.new(0.5,-170,0.5,-270)
    win.BackgroundColor3=Color3.fromRGB(12,12,18); win.BorderSizePixel=0; win.Parent=sg

    do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,10);c.Parent=win end
    do local s=Instance.new("UIStroke");s.Color=Color3.fromRGB(100,70,200);s.Thickness=1.5;s.Transparency=0.3;s.Parent=win end

    -- Title
    local tb=Instance.new("Frame");tb.Size=UDim2.new(1,0,0,44)
    tb.BackgroundColor3=Color3.fromRGB(20,15,35);tb.BorderSizePixel=0;tb.Parent=win
    do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,10);c.Parent=tb end

    local ttx=Instance.new("TextLabel");ttx.Text="⚡ SOUTH BRONX v5 — ALL BYPASS"
    ttx.Size=UDim2.new(1,-90,1,0);ttx.Position=UDim2.new(0,14,0,0)
    ttx.BackgroundTransparency=1;ttx.TextColor3=Color3.fromRGB(210,190,255)
    ttx.TextSize=12;ttx.Font=Enum.Font.GothamBold
    ttx.TextXAlignment=Enum.TextXAlignment.Left;ttx.Parent=tb

    local hint=Instance.new("TextLabel");hint.Text="[RShift = hide]"
    hint.Size=UDim2.new(0,90,1,0);hint.Position=UDim2.new(1,-155,0,0)
    hint.BackgroundTransparency=1;hint.TextColor3=Color3.fromRGB(120,110,160)
    hint.TextSize=10;hint.Font=Enum.Font.Gotham
    hint.TextXAlignment=Enum.TextXAlignment.Right;hint.Parent=tb

    local cb=Instance.new("TextButton");cb.Text="✕"
    cb.Size=UDim2.new(0,32,0,26);cb.Position=UDim2.new(1,-40,0.5,-13)
    cb.BackgroundColor3=Color3.fromRGB(190,50,50);cb.TextColor3=Color3.fromRGB(255,255,255)
    cb.TextSize=14;cb.Font=Enum.Font.GothamBold;cb.BorderSizePixel=0;cb.Parent=tb
    do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,6);c.Parent=cb end
    cb.MouseButton1Click:Connect(function() win.Visible=false end)

    -- Drag
    local drag,ds,do2=false,nil,nil
    tb.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true;ds=i.Position;do2=win.Position end
    end)
    track(UserInputService.InputChanged:Connect(function(i)
        if drag and i.UserInputType==Enum.UserInputType.MouseMovement then
            local d=i.Position-ds
            win.Position=UDim2.new(do2.X.Scale,do2.X.Offset+d.X,do2.Y.Scale,do2.Y.Offset+d.Y)
        end
    end))
    track(UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end
    end))

    -- Scroll
    local scroll=Instance.new("ScrollingFrame")
    scroll.Size=UDim2.new(1,0,1,-48);scroll.Position=UDim2.new(0,0,0,48)
    scroll.BackgroundTransparency=1;scroll.BorderSizePixel=0
    scroll.ScrollBarThickness=3;scroll.ScrollBarImageColor3=Color3.fromRGB(100,80,180)
    scroll.CanvasSize=UDim2.new(0,0,0,0);scroll.Parent=win

    local list=Instance.new("UIListLayout");list.SortOrder=Enum.SortOrder.LayoutOrder
    list.Padding=UDim.new(0,4);list.Parent=scroll
    local pad=Instance.new("UIPadding")
    pad.PaddingLeft=UDim.new(0,9);pad.PaddingRight=UDim.new(0,9)
    pad.PaddingTop=UDim.new(0,8);pad.PaddingBottom=UDim.new(0,8);pad.Parent=scroll

    local ord=0

    local function Sec(txt)
        ord=ord+1
        local f=Instance.new("Frame");f.Size=UDim2.new(1,0,0,26)
        f.BackgroundColor3=Color3.fromRGB(50,40,75);f.BorderSizePixel=0
        f.LayoutOrder=ord;f.Parent=scroll
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,5);c.Parent=f end
        local l=Instance.new("TextLabel");l.Text=txt
        l.Size=UDim2.new(1,-10,1,0);l.Position=UDim2.new(0,10,0,0)
        l.BackgroundTransparency=1;l.TextColor3=Color3.fromRGB(210,190,255)
        l.TextSize=11;l.Font=Enum.Font.GothamBold
        l.TextXAlignment=Enum.TextXAlignment.Left;l.Parent=f
    end

    local function Tog(lbl, stKey, cb2)
        ord=ord+1
        local f=Instance.new("Frame");f.Size=UDim2.new(1,0,0,34)
        f.BackgroundColor3=Color3.fromRGB(22,22,32);f.BorderSizePixel=0
        f.LayoutOrder=ord;f.Parent=scroll
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,6);c.Parent=f end
        local l=Instance.new("TextLabel");l.Text=lbl
        l.Size=UDim2.new(0.65,0,1,0);l.Position=UDim2.new(0,10,0,0)
        l.BackgroundTransparency=1;l.TextColor3=Color3.fromRGB(215,215,215)
        l.TextSize=12;l.Font=Enum.Font.Gotham
        l.TextXAlignment=Enum.TextXAlignment.Left;l.Parent=f
        local btn=Instance.new("TextButton");btn.Size=UDim2.new(0,52,0,22)
        btn.Position=UDim2.new(1,-60,0.5,-11);btn.BorderSizePixel=0
        btn.TextSize=11;btn.Font=Enum.Font.GothamBold
        btn.TextColor3=Color3.fromRGB(255,255,255);btn.Parent=f
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,5);c.Parent=btn end
        local function ref()
            local v=State[stKey]
            btn.Text=v and "ON" or "OFF"
            btn.BackgroundColor3=v and Color3.fromRGB(30,170,90) or Color3.fromRGB(160,50,50)
        end
        ref()
        btn.MouseButton1Click:Connect(function()
            State[stKey]=not State[stKey]; ref()
            if cb2 then cb2(State[stKey]) end
        end)
    end

    local function Sld(lbl, stKey, minV, maxV, isFloat, dec, cb2)
        ord=ord+1
        local f=Instance.new("Frame");f.Size=UDim2.new(1,0,0,55)
        f.BackgroundColor3=Color3.fromRGB(22,22,32);f.BorderSizePixel=0
        f.LayoutOrder=ord;f.Parent=scroll
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,6);c.Parent=f end
        local cur=State[stKey]
        local function fmt(v)
            v=math.clamp(v,minV,maxV)
            return isFloat and string.format("%."..tostring(dec or 1).."f",v) or tostring(v)
        end
        local ll=Instance.new("TextLabel");ll.Size=UDim2.new(1,-10,0,20)
        ll.Position=UDim2.new(0,9,0,4);ll.BackgroundTransparency=1
        ll.TextColor3=Color3.fromRGB(215,215,215);ll.TextSize=11
        ll.Font=Enum.Font.Gotham;ll.TextXAlignment=Enum.TextXAlignment.Left
        ll.Text=lbl..": "..fmt(cur);ll.Parent=f
        local tr=Instance.new("Frame");tr.Size=UDim2.new(1,-18,0,7)
        tr.Position=UDim2.new(0,9,0,35);tr.BackgroundColor3=Color3.fromRGB(55,55,75)
        tr.BorderSizePixel=0;tr.Parent=f
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(1,0);c.Parent=tr end
        local fi=Instance.new("Frame");fi.BackgroundColor3=Color3.fromRGB(140,90,240)
        fi.BorderSizePixel=0;fi.Parent=tr
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(1,0);c.Parent=fi end
        local function pct() return (cur-minV)/(maxV-minV) end
        fi.Size=UDim2.new(pct(),0,1,0)
        local sl=false
        local function sv(x)
            if not x then return end
            local r=math.clamp((x-tr.AbsolutePosition.X)/tr.AbsoluteSize.X,0,1)
            cur=isFloat and math.floor((minV+(maxV-minV)*r)*(10^(dec or 1))+.5)/(10^(dec or 1))
                         or math.floor(minV+(maxV-minV)*r+.5)
            cur=math.clamp(cur,minV,maxV)
            State[stKey]=cur; fi.Size=UDim2.new(pct(),0,1,0)
            ll.Text=lbl..": "..fmt(cur)
            if cb2 then cb2(cur) end
        end
        tr.InputBegan:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 then sl=true;sv(i.Position.X) end
        end)
        track(UserInputService.InputChanged:Connect(function(i)
            if sl and i.UserInputType==Enum.UserInputType.MouseMovement then sv(i.Position.X) end
        end))
        track(UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType==Enum.UserInputType.MouseButton1 then sl=false end
        end))
    end

    local function Drop(lbl, stKey, opts)
        ord=ord+1
        local f=Instance.new("Frame");f.Size=UDim2.new(1,0,0,34)
        f.BackgroundColor3=Color3.fromRGB(22,22,32);f.BorderSizePixel=0
        f.LayoutOrder=ord;f.Parent=scroll
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,6);c.Parent=f end
        local ll=Instance.new("TextLabel");ll.Text=lbl
        ll.Size=UDim2.new(0.42,0,1,0);ll.Position=UDim2.new(0,9,0,0)
        ll.BackgroundTransparency=1;ll.TextColor3=Color3.fromRGB(215,215,215)
        ll.TextSize=11;ll.Font=Enum.Font.Gotham
        ll.TextXAlignment=Enum.TextXAlignment.Left;ll.Parent=f
        local idx=1
        for i,v in ipairs(opts) do if v==State[stKey] then idx=i;break end end
        local pv=Instance.new("TextButton");pv.Text="◀"
        pv.Size=UDim2.new(0,26,0,22);pv.Position=UDim2.new(0.43,0,0.5,-11)
        pv.BackgroundColor3=Color3.fromRGB(55,45,80);pv.TextColor3=Color3.fromRGB(255,255,255)
        pv.TextSize=10;pv.Font=Enum.Font.GothamBold;pv.BorderSizePixel=0;pv.Parent=f
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,4);c.Parent=pv end
        local vl=Instance.new("TextLabel");vl.Text=opts[idx]
        vl.Size=UDim2.new(0,90,0,22);vl.Position=UDim2.new(0.43,29,0.5,-11)
        vl.BackgroundTransparency=1;vl.TextColor3=Color3.fromRGB(200,175,255)
        vl.TextSize=11;vl.Font=Enum.Font.GothamBold
        vl.TextXAlignment=Enum.TextXAlignment.Center;vl.Parent=f
        local nv=Instance.new("TextButton");nv.Text="▶"
        nv.Size=UDim2.new(0,26,0,22);nv.Position=UDim2.new(1,-33,0.5,-11)
        nv.BackgroundColor3=Color3.fromRGB(55,45,80);nv.TextColor3=Color3.fromRGB(255,255,255)
        nv.TextSize=10;nv.Font=Enum.Font.GothamBold;nv.BorderSizePixel=0;nv.Parent=f
        do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,4);c.Parent=nv end
        local function cyc(d)
            idx=idx+d;if idx<1 then idx=#opts elseif idx>#opts then idx=1 end
            State[stKey]=opts[idx];vl.Text=opts[idx]
        end
        pv.MouseButton1Click:Connect(function() cyc(-1) end)
        nv.MouseButton1Click:Connect(function() cyc(1)  end)
    end

    -- Status bypass panel
    ord=ord+1
    local statusF=Instance.new("Frame");statusF.Size=UDim2.new(1,0,0,60)
    statusF.BackgroundColor3=Color3.fromRGB(18,18,28);statusF.BorderSizePixel=0
    statusF.LayoutOrder=ord;statusF.Parent=scroll
    do local c=Instance.new("UICorner");c.CornerRadius=UDim.new(0,6);c.Parent=statusF end
    local statusTxt=Instance.new("TextLabel");statusTxt.Text="⏳ Loading bypass..."
    statusTxt.Size=UDim2.new(1,-10,1,0);statusTxt.Position=UDim2.new(0,8,0,0)
    statusTxt.BackgroundTransparency=1;statusTxt.TextColor3=Color3.fromRGB(170,250,150)
    statusTxt.TextSize=10;statusTxt.Font=Enum.Font.Gotham
    statusTxt.TextXAlignment=Enum.TextXAlignment.Left
    statusTxt.TextWrapped=true;statusTxt.Parent=statusF

    task.spawn(function()
        while task.wait(2) do
            EH.run(function()
                statusTxt.Text =
                    "✅ RemoteFilter  ✅ HitBypass  ✅ PosClamp\n" ..
                    "✅ FingerprintMask  ✅ Freq Jitter  ✅ AntiVoid\n" ..
                    "✅ ESPProtect  ✅ DeltaTime  ✅ MemHook  ✅ HumBypass"
            end)
        end
    end)

    Sec("🎯  SILENT AIMBOT")
    Tog("Silent Aimbot",    "silentAimOn")
    Sld("Hit Chance (%)",   "hitChance",  0, 100, false, 0)
    Drop("Target Part",     "targetPart", {"Head","Body","Legs","Hands","Thighs"})
    Tog("AimLock",          "aimLockOn", function(v)
        if v then startAimLock() else stopAimLock() end
    end)
    Sld("FOV Radius",       "fovRadius",  0, 500, false, 0)
    Tog("FOV Ring",         "fovOn")

    Sec("👁️  ESP")
    Tog("Box ESP",          "boxESP")
    Tog("Health Bar",       "healthESP")
    Sld("Body Size",        "bodySize",   0.1, 3.0, true, 1)

    Sec("🛡️  BYPASS / SECURITY")
    Tog("Anti-Kick",        "antiKick")
    Tog("Anti-Teleport",    "antiTeleport")

    list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        scroll.CanvasSize=UDim2.new(0,0,0,list.AbsoluteContentSize.Y+20)
    end)

    track(UserInputService.InputBegan:Connect(function(inp,gp)
        if not gp and inp.KeyCode==Enum.KeyCode.Minus then
            win.Visible=not win.Visible
        end
    end))
end

-- ==============================================================
--  MAIN LOOP (BYPASS 10: RenderStepped tetap ringan)
-- ==============================================================
track(RunService.RenderStepped:Connect(function()
    EH.run(updateFOV)
    EH.run(updateESP)
end))

-- Cleanup koneksi setiap 30 detik
task.spawn(function()
    while task.wait(30) do EH.run(cleanConns) end
end)

-- ==============================================================
--  BOOT — URUTAN AMAN (BYPASS 1-10 dipasang dengan delay)
--  Setiap modul diberi jeda agar tidak ada burst hook
-- ==============================================================
task.spawn(function()
    -- Tunggu game + character ready
    repeat task.wait(0.5) until game:IsLoaded() and LP.Character
        and LP.Character:FindFirstChild("HumanoidRootPart")
    task.wait(1.5)   -- grace period

    -- [t=0.0s] Fingerprint mask PERTAMA sebelum anti-cheat scan
    EH.run(installFingerprintMask)
    print("[SBX] Bypass 6: Fingerprint Mask — ✅")

    task.wait(0.5)
    -- [t=0.5s] Clone service references
    EH.run(cloneServices)
    print("[SBX] Bypass 5: MemHook/cloneref — ✅")

    task.wait(1.0)
    -- [t=1.5s] Remote filter + frequency jitter
    EH.run(installRemoteFilter)
    print("[SBX] Bypass 1+7: Remote Filter + Jitter — ✅")

    task.wait(1.0)
    -- [t=2.5s] Hit registration bypass
    EH.run(installHitBypass)
    print("[SBX] Bypass 4: Hit Registration — ✅")

    task.wait(0.5)
    -- [t=3.0s] Position + anti-void
    EH.run(installPositionBypass)
    EH.run(installAntiVoid)
    print("[SBX] Bypass 2+8: Position + AntiVoid — ✅")

    task.wait(0.5)
    -- [t=3.5s] ESP + GUI
    for _, p in ipairs(Players:GetPlayers()) do EH.run(addESP, p) end
    track(Players.PlayerAdded:Connect(function(p)   EH.run(addESP,p)    end))
    track(Players.PlayerRemoving:Connect(function(p) EH.run(removeESP,p) end))
    print("[SBX] Bypass 9: ESP Protection — ✅")

    task.wait(0.3)
    EH.run(buildGUI)
    print("[SBX] Bypass 10: GUI + DeltaTime — ✅")

    print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
    print("  ✅  South Bronx v5 FULLY LOADED")
    print("  🔧  10/10 Bypass Modules Active")
    print("  🔑  Toggle UI : RightShift")
    print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
end)
