-- Roblox Reality GUI + Pucci (MIH Centaur Clock-Face Stand + 100,000 hr/s 45s Server-Hop Universe Reset + Auto-Reexec Config + Multi-Dir Dash + MIH Slash Cut + Smooth Run/Brake/Idle Anims) & Naoya (Anime 24FPS + Custom Stadium Loop, Inertia Slide & Reset Accel + Smooth Run/Brake/Idle Anims) + Mobile Object Pooling Edition + Isolated Web Add-on Client
-- FIXED: wrapped GUI in buildGui() (Luau 200-local limit), fixed CFrame blending, fixed followHead default

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local parentGui = (pcall(function() return CoreGui end) and CoreGui) or LocalPlayer:WaitForChild("PlayerGui")

if getgenv().RealityCleanupFn then
	pcall(getgenv().RealityCleanupFn)
end

getgenv().RealityGuiGen = (getgenv().RealityGuiGen or 0) + 1
local gen = getgenv().RealityGuiGen

local UNIVERSE_RESET_THRESHOLD = 100000 -- 100,000 gio/s
local UNIVERSE_RESET_DURATION = 45.0 -- 45 giay
local ADDON_API_BASE = "https://addon-p7yc.onrender.com"
local SECURITY_API_BASE = "https://security-reality.onrender.com"

local savedCarryConfig = getgenv().RealityCarryConfig
getgenv().RealityCarryConfig = nil

local state = {
	viewMode = (savedCarryConfig and savedCarryConfig.viewMode) or "Shoulder",
	followHead = not (savedCarryConfig and savedCarryConfig.followHead == false),
	headStrength = (savedCarryConfig and savedCarryConfig.headStrength) or 0.85,
	gfxMode = (savedCarryConfig and savedCarryConfig.gfxMode) or "Cinematic",
	timeMode = (savedCarryConfig and savedCarryConfig.timeMode) or "Chieu",
	characterStyle = (savedCarryConfig and savedCarryConfig.characterStyle) or "Pucci",
	mihEnabled = false,
	mihBaseRate = (savedCarryConfig and savedCarryConfig.mihBaseRate) or 12.0,
	mihAccel = (savedCarryConfig and savedCarryConfig.mihAccel) or 22.0,
	mihCurrentRate = 0.0,
	mountainRunActive = false,
	pitchScale = (savedCarryConfig and savedCarryConfig.pitchScale) or 1.0,
	universeIndex = (savedCarryConfig and savedCarryConfig.universeIndex) or 1,
}

-- ============================================================================
-- ISOLATED WEB ADDON STATE (TACH BIET HOAN TOAN VOI PUCCI / NAOYA MAC DINH)
-- ============================================================================
local webAddonState = {
	username = (savedCarryConfig and savedCarryConfig.webUsername) or "",
	token = (savedCarryConfig and savedCarryConfig.webToken) or "",
	status = (savedCarryConfig and savedCarryConfig.webToken and savedCarryConfig.webToken ~= "")
		and "Da luu phien (bam Dong bo)"
		or "Chua dang nhap",
	activeAddonId = nil,
	list = {},
}

local refreshCharSpecialUI = nil
local refreshGfxAndTimeButtons = nil
local refreshMihButton = nil
local refreshAddonListUI = nil
local statusLbl = nil

local SkillRT = {
	speedExtra = 0,
	speedUntil = 0,
	animT0 = 0,
	animDur = 0,
	anims = { slash = true, punch = true, kick = true, spin = true, crouch = true, charge = true, raise = true },
	keys = { R = Enum.KeyCode.R, T = Enum.KeyCode.T, F = Enum.KeyCode.F, G = Enum.KeyCode.G, Z = Enum.KeyCode.Z, X = Enum.KeyCode.X, C = Enum.KeyCode.C, V = Enum.KeyCode.V },
	order = { "R", "T", "F", "G", "Z", "X", "C", "V" },
	dirs = { forward = true, back = true, left = true, right = true },
	spec = {
		dash = { speed = { 40, 300, 120 }, time = { 0.05, 1.2, 0.25 } },
		teleport = { dist = { 5, 150, 40 } },
		leap = { power = { 20, 200, 70 }, forward = { 0, 150, 40 } },
		speed_burst = { add = { 10, 150, 40 }, time = { 0.5, 10, 3 } },
		shockwave = { radius = { 6, 40, 16 }, push = { 45, 200, 120 } },
		afterimage = {},
		wave = { radius = { 6, 40, 14 } },
		wait = { time = { 0.05, 1.5, 0.3 } },
		anim = { time = { 0.1, 2, 0.4 } },
	},
}

function SkillRT.sanitize(list)
	local out = {}
	if typeof(list) ~= "table" then return out end
	local used = {}
	for _, sk in ipairs(list) do
		if #out >= 4 then break end
		if typeof(sk) == "table" and typeof(sk.actions) == "table" then
			local key = string.upper(tostring(sk.key or ""))
			if not SkillRT.keys[key] or used[key] then
				key = nil
				for _, k in ipairs(SkillRT.order) do
					if not used[k] then
						key = k
						break
					end
				end
			end
			if key then
				local acts = {}
				local waitTotal = 0
				for _, a in ipairs(sk.actions) do
					if #acts >= 6 then break end
					local def = typeof(a) == "table" and SkillRT.spec[tostring(a.type)] or nil
					if def then
						local clean = { type = tostring(a.type) }
						for pname, r in pairs(def) do
							clean[pname] = math.clamp(tonumber(a[pname]) or r[3], r[1], r[2])
						end
						if clean.type == "dash" or clean.type == "teleport" or clean.type == "leap" then
							clean.dir = SkillRT.dirs[tostring(a.dir)] and tostring(a.dir) or "forward"
						end
						if clean.type == "anim" then
							clean.name = SkillRT.anims[tostring(a.name)] and tostring(a.name) or "slash"
						end
						if clean.type == "wait" then
							waitTotal += clean.time
							if waitTotal > 3 then
								clean.time = math.max(0.05, clean.time - (waitTotal - 3))
							end
						end
						table.insert(acts, clean)
					end
				end
				if #acts > 0 then
					used[key] = true
					table.insert(out, {
						key = key,
						name = tostring(sk.name or ("Skill " .. key)):sub(1, 16),
						cooldown = math.clamp(tonumber(sk.cooldown) or 3, 0.3, 30),
						actions = acts,
						cdEnd = 0,
					})
				end
			end
		end
	end
	return out
end

local GfxRT = { vig = 0 }
local CharFX = { objs = {}, trails = {} }
local AntiHook = {
	events = {},
	conns = {},
	lastReport = {},
	streak = {},
	toastToken = 0,
	learnUntil = 0,
	challenge = "",
	cfg = { grace = 30, confirm = 2, cooldown = 12 },
}
local WeatherRT = {
	mode = (savedCarryConfig and savedCarryConfig.weatherMode) or "none",
	intensity = (savedCarryConfig and savedCarryConfig.weatherIntensity) or 3,
	flash = 0,
	baseExp = 0,
	nextBolt = 0,
}
local SlideRT = { active = false, vel = Vector3.zero, init = 0, lastSpd = 0, lastDir = Vector3.zero, lastT = 0, airT = 0, dust = 0 }

local function buildCarryConfig()
	return {
		viewMode = state.viewMode,
		followHead = state.followHead,
		headStrength = state.headStrength,
		gfxMode = state.gfxMode,
		timeMode = state.timeMode,
		characterStyle = state.characterStyle,
		mihBaseRate = state.mihBaseRate,
		mihAccel = state.mihAccel,
		pitchScale = state.pitchScale,
		universeIndex = state.universeIndex,
		weatherMode = WeatherRT.mode,
		weatherIntensity = WeatherRT.intensity,
		webUsername = webAddonState.username,
		webToken = webAddonState.token,
	}
end

local function queueAutoReexecWithConfig(cfg)
	local queueFn = (getgenv and getgenv().queue_on_teleport)
		or queue_on_teleport
		or (syn and syn.queue_on_teleport)
		or (fluxus and fluxus.queue_on_teleport)
	if typeof(queueFn) ~= "function" then
		return false
	end

	local encoded = HttpService:JSONEncode(cfg)
	local payload = string.format([[
		if getgenv then
			getgenv().RealityCarryConfig = game:GetService("HttpService"):JSONDecode(%q)
		end
	]], encoded)

	local src = getgenv().RealityScriptSource
	if typeof(src) == "string" and #src > 0 then
		payload = payload .. "\n" .. src
	elseif typeof(readfile) == "function" and typeof(isfile) == "function" then
		for _, path in ipairs({ "RealityGUI.lua", "reality.lua", "Reality.lua" }) do
			local ok, exists = pcall(isfile, path)
			if ok and exists then
				local rOk, content = pcall(readfile, path)
				if rOk and typeof(content) == "string" and #content > 0 then
					payload = payload .. "\n" .. content
					break
				end
			end
		end
	end

	local ok = pcall(queueFn, payload)
	return ok == true
end

local function findNewServerId()
	local placeId = game.PlaceId
	local currentJobId = game.JobId
	local cursor = ""

	for _ = 1, 3 do
		local url = string.format(
			"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
			placeId,
			cursor ~= "" and ("&cursor=" .. cursor) or ""
		)
		local ok, raw = pcall(function()
			return game:HttpGet(url)
		end)
		if not ok or typeof(raw) ~= "string" then
			break
		end
		local dOk, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if not dOk or typeof(decoded) ~= "table" or typeof(decoded.data) ~= "table" then
			break
		end

		local candidates = {}
		for _, srv in ipairs(decoded.data) do
			if typeof(srv) == "table" and typeof(srv.id) == "string" and srv.id ~= currentJobId then
				local playing = tonumber(srv.playing) or 0
				local maxPlayers = tonumber(srv.maxPlayers) or 0
				if maxPlayers > 0 and playing < maxPlayers then
					table.insert(candidates, srv.id)
				end
			end
		end

		if #candidates > 0 then
			return candidates[math.random(1, #candidates)]
		end

		if typeof(decoded.nextPageCursor) == "string" and decoded.nextPageCursor ~= "" then
			cursor = decoded.nextPageCursor
		else
			break
		end
	end

	return nil
end

local origLighting = {
	Technology = (pcall(function() return Lighting.Technology end) and Lighting.Technology) or nil,
	ClockTime = Lighting.ClockTime,
	GlobalShadows = Lighting.GlobalShadows,
	Brightness = Lighting.Brightness,
	ExposureCompensation = Lighting.ExposureCompensation,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	ColorShift_Top = Lighting.ColorShift_Top,
	ColorShift_Bottom = Lighting.ColorShift_Bottom,
	EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
	EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
	ShadowSoftness = (pcall(function() return Lighting.ShadowSoftness end) and Lighting.ShadowSoftness) or nil,
}

do
	local sk0 = Lighting:FindFirstChildOfClass("Sky")
	if sk0 then
		origLighting.StarCount = sk0.StarCount
		origLighting.SunAngularSize = sk0.SunAngularSize
	end
end

local origCamera = {
	CameraMode = LocalPlayer.CameraMode,
	CameraMinZoomDistance = LocalPlayer.CameraMinZoomDistance,
	CameraMaxZoomDistance = LocalPlayer.CameraMaxZoomDistance,
	FieldOfView = Camera and Camera.FieldOfView or 70,
}

local mihRingPart = nil
local mihRingAngle = 0
local afterimageTimer = 0
local shockwaveTimer = 0

-- Universe Reset (45s sequence when rate >= 100,000 hr/s -> Server Hop + Auto-Reexec Config)
local universeResetActive = false
local universeResetElapsed = 0
local universeResetWaveTimer = 0
local universeHopInProgress = false
local universeWhiteoutActive = false
local universeWhiteoutTimer = 0
local universeWhiteoutFrame = nil

-- Stand MIH: phan tren dang nguoi voi mat dong ho quay theo gia toc, phan duoi la than ngua
local standModel = nil
local standCore = nil
local standClockDial = nil
local standClockHand = nil
local standWingL = nil
local standWingR = nil
local standHorseLegFL = nil
local standHorseLegFR = nil
local standHorseLegBL = nil
local standHorseLegBR = nil
local standHorseTail = nil
local standCurrentCF = nil
local standClockAngle = 0
local standUnfoldProgress = 0
local standSlashSwingTimer = 0

local debrisFolder = nil
local pushCooldown = {} -- [BasePart] = os.clock()
local sphereScanTimer = 0
local currentShatterRadius = 10.0

local savedCharCollide = {} -- [BasePart] = boolean
local noclipActive = false

-- Player Procedural Animation (Chay / Phanh lai / Dung nghi + Blend muot khong giat cuc)
local savedJointC0 = {} -- [Motor6D] = CFrame
local currentJointDelta = {} -- [Motor6D] = CFrame
local playerAnimPhase = 0
local playerSlashAnimTimer = 0
local playerSlashCombo = 0
local brakeBlend = 0
local runBlend = 0
local idleBlend = 1
local prevMoveSpeed = 0

local poolFolder = nil
local ghostPool = {}
local wavePool = {}
local dustPool = {}
local slashArcPool = {}
local activeGhosts = {}
local activeShockwaves = {}
local activeDustPuffs = {}
local activeSlashArcs = {}
local MAX_GHOSTS = 48
local MAX_WAVES = 20
local MAX_DUST = 56
local MAX_SLASH_ARCS = 16
local HIDDEN_CF = CFrame.new(0, -9000, 0)

local pucciDashActive = false
local pucciDashTimer = 0
local pucciDashDuration = 0.22
local pucciDashCooldownEnd = 0
local pucciDashCooldown = 0.55
local pucciDashChainCount = 0
local pucciDashChainResetTime = 0
local pucciDashDir = Vector3.zero
local pucciDashTrailTimer = 0

-- Pucci MIH Slash
local pucciSlashCooldownEnd = 0
local pucciSlashCooldown = 0.45
local pucciSlashCombo = 0

local naoyaFrameInterval = 1 / 24
local naoyaFrameAccum = 0
local naoyaTickCount = 0
local naoyaStepVel = Vector3.zero
local naoyaStepWalkSpeed = 16
local naoyaSlideVel = Vector3.zero
local naoyaSlideInitialSpeed = 0
local naoyaWasMoving = false

local BASE_PITCH_RX = 260
local BASE_PITCH_RZ = 175
local mountainAnchor = nil
local mountainAngle = 0
local mountainMarkerFolder = nil
local mountainDustTimer = 0

local function getPitchRadii()
	return BASE_PITCH_RX * state.pitchScale, BASE_PITCH_RZ * state.pitchScale
end

local function ensurePoolFolder()
	if poolFolder and poolFolder.Parent then
		return poolFolder
	end
	local old = workspace:FindFirstChild("Reality_EffectPool")
	if old then pcall(function() old:Destroy() end) end
	local f = Instance.new("Folder")
	f.Name = "Reality_EffectPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function acquireGhostPart()
	local p = table.remove(ghostPool)
	if not p or not p.Parent then
		if #activeGhosts >= MAX_GHOSTS then
			local oldest = table.remove(activeGhosts, 1)
			if oldest and oldest.part and oldest.part.Parent then
				p = oldest.part
			end
		end
	end
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Name = "Reality_PoolGhost"
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Parent = ensurePoolFolder()
	end
	return p
end

local function releaseGhostPart(p)
	if not p or not p.Parent then return end
	p.Transparency = 1
	p.CFrame = HIDDEN_CF
	if #ghostPool < MAX_GHOSTS then
		table.insert(ghostPool, p)
	else
		pcall(function() p:Destroy() end)
	end
end

local function acquireWavePart()
	local p = table.remove(wavePool)
	if not p or not p.Parent then
		if #activeShockwaves >= MAX_WAVES then
			local oldest = table.remove(activeShockwaves, 1)
			if oldest and oldest.part and oldest.part.Parent then
				p = oldest.part
			end
		end
	end
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Name = "Reality_PoolWave"
		p.Shape = Enum.PartType.Cylinder
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Parent = ensurePoolFolder()
	end
	return p
end

local function releaseWavePart(p)
	if not p or not p.Parent then return end
	p.Transparency = 1
	p.CFrame = HIDDEN_CF
	if #wavePool < MAX_WAVES then
		table.insert(wavePool, p)
	else
		pcall(function() p:Destroy() end)
	end
end

local function acquireDustPart()
	local p = table.remove(dustPool)
	if not p or not p.Parent then
		if #activeDustPuffs >= MAX_DUST then
			local oldest = table.remove(activeDustPuffs, 1)
			if oldest and oldest.part and oldest.part.Parent then
				p = oldest.part
			end
		end
	end
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Name = "Reality_PoolDust"
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Parent = ensurePoolFolder()
	end
	return p
end

local function releaseDustPart(p)
	if not p or not p.Parent then return end
	p.Transparency = 1
	p.CFrame = HIDDEN_CF
	if #dustPool < MAX_DUST then
		table.insert(dustPool, p)
	else
		pcall(function() p:Destroy() end)
	end
end

local function acquireSlashArcPart()
	local p = table.remove(slashArcPool)
	if not p or not p.Parent then
		if #activeSlashArcs >= MAX_SLASH_ARCS then
			local oldest = table.remove(activeSlashArcs, 1)
			if oldest and oldest.part and oldest.part.Parent then
				p = oldest.part
			end
		end
	end
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Name = "Reality_PoolSlashArc"
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Parent = ensurePoolFolder()
	end
	return p
end

local function releaseSlashArcPart(p)
	if not p or not p.Parent then return end
	p.Transparency = 1
	p.CFrame = HIDDEN_CF
	if #slashArcPool < MAX_SLASH_ARCS then
		table.insert(slashArcPool, p)
	else
		pcall(function() p:Destroy() end)
	end
end

local function clearPooledVisuals()
	for i = #activeGhosts, 1, -1 do
		releaseGhostPart(activeGhosts[i].part)
		table.remove(activeGhosts, i)
	end
	for i = #activeShockwaves, 1, -1 do
		releaseWavePart(activeShockwaves[i].part)
		table.remove(activeShockwaves, i)
	end
	for i = #activeDustPuffs, 1, -1 do
		releaseDustPart(activeDustPuffs[i].part)
		table.remove(activeDustPuffs, i)
	end
	for i = #activeSlashArcs, 1, -1 do
		releaseSlashArcPart(activeSlashArcs[i].part)
		table.remove(activeSlashArcs, i)
	end
end

local function setCharacterNoclip(char, enable)
	if not char then return end
	if enable then
		noclipActive = true
		pcall(function()
			for _, p in ipairs(char:GetDescendants()) do
				if p:IsA("BasePart") then
					if savedCharCollide[p] == nil then
						savedCharCollide[p] = p.CanCollide
					end
					p.CanCollide = false
				end
			end
		end)
	elseif noclipActive then
		noclipActive = false
		pcall(function()
			for p, origCollide in pairs(savedCharCollide) do
				if p and p.Parent and p:IsA("BasePart") then
					p.CanCollide = origCollide
				end
			end
		end)
		table.clear(savedCharCollide)
	end
end

-- ============================================================================
-- WEB ADDON HELPERS (CONFIG SANITIZER + HTTP CALLS + APPLY)
-- ============================================================================
local function httpPostJson(url, bodyTable, bearerToken)
	local reqFn = (syn and syn.request)
		or (http and http.request)
		or http_request
		or request
		or (getgenv and (getgenv().request or getgenv().http_request))

	local headers = {
		["Content-Type"] = "application/json",
	}
	if bearerToken and bearerToken ~= "" then
		headers["Authorization"] = "Bearer " .. bearerToken
	end

	local encodedBody = HttpService:JSONEncode(bodyTable or {})

	if typeof(reqFn) == "function" then
		local ok, res = pcall(function()
			return reqFn({
				Url = url,
				Method = "POST",
				Headers = headers,
				Body = encodedBody,
			})
		end)
		if ok and typeof(res) == "table" and typeof(res.Body) == "string" then
			local dOk, decoded = pcall(function()
				return HttpService:JSONDecode(res.Body)
			end)
			if dOk and typeof(decoded) == "table" then
				return true, decoded
			end
			return false, "Loi doc JSON tu API"
		end
		return false, "Khong goi duoc HTTP request"
	end

	return false, "Executor khong ho tro HTTP POST"
end

local function httpGetJson(url, bearerToken)
	local reqFn = (syn and syn.request)
		or (http and http.request)
		or http_request
		or request
		or (getgenv and (getgenv().request or getgenv().http_request))

	local headers = {}
	if bearerToken and bearerToken ~= "" then
		headers["Authorization"] = "Bearer " .. bearerToken
	end

	if typeof(reqFn) == "function" then
		local ok, res = pcall(function()
			return reqFn({
				Url = url,
				Method = "GET",
				Headers = headers,
			})
		end)
		if ok and typeof(res) == "table" and typeof(res.Body) == "string" then
			local dOk, decoded = pcall(function()
				return HttpService:JSONDecode(res.Body)
			end)
			if dOk and typeof(decoded) == "table" then
				return true, decoded
			end
			return false, "Loi doc JSON tu API"
		end
	end

	local gOk, raw = pcall(function()
		return game:HttpGet(url)
	end)
	if gOk and typeof(raw) == "string" then
		local dOk, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if dOk and typeof(decoded) == "table" then
			return true, decoded
		end
	end

	return false, "Khong lay duoc danh sach add-on"
end

local function normalizeColor3(rgbArr, fallback)
	if typeof(rgbArr) == "table" and #rgbArr >= 3 then
		local r = math.clamp(tonumber(rgbArr[1]) or fallback.R * 255, 0, 255)
		local g = math.clamp(tonumber(rgbArr[2]) or fallback.G * 255, 0, 255)
		local b = math.clamp(tonumber(rgbArr[3]) or fallback.B * 255, 0, 255)
		return Color3.fromRGB(r, g, b)
	end
	return fallback
end

local function sanitizeAddonItem(raw, idx)
	if typeof(raw) ~= "table" then return nil end
	local cfg = (typeof(raw.config) == "table" and raw.config) or raw
	local moves = (typeof(cfg.moves) == "table" and cfg.moves) or {}
	local visuals = (typeof(cfg.visuals) == "table" and cfg.visuals) or {}

	local id = tostring(raw.id or raw.slug or ("addon_" .. tostring(idx)))
	local label = tostring(raw.label or raw.name or id):sub(1, 32)
	local walkBase = math.clamp(tonumber(cfg.walkBase) or 16, 6, 120)
	local jumpBase = math.clamp(tonumber(cfg.jumpBase) or 45, 10, 150)
	local accelMult = math.clamp(tonumber(cfg.accelMult) or 1.0, 0.2, 5.0)

	return {
		id = id,
		label = label,
		accentColor = normalizeColor3(raw.accentColor or raw.accent_color or cfg.accentColor, Color3.fromRGB(95, 175, 255)),
		walkBase = walkBase,
		jumpBase = jumpBase,
		accelMult = accelMult,
		afterimageColor = normalizeColor3(visuals.afterimageColor, Color3.fromRGB(145, 205, 255)),
		waveColor = normalizeColor3(visuals.waveColor, Color3.fromRGB(185, 225, 255)),
		dashEnabled = (moves.dash == true),
		slashEnabled = (moves.slash == true),
		frameStep24 = (moves.frameStep24 == true),
		stepAccum = 0,
		skills = SkillRT.sanitize(cfg.skills),
	}
end

local function getActiveWebAddon()
	if not webAddonState.activeAddonId then return nil end
	for _, item in ipairs(webAddonState.list) do
		if item.id == webAddonState.activeAddonId then
			return item
		end
	end
	return nil
end

local function clearActiveWebAddon()
	webAddonState.activeAddonId = nil
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		local bonus = (state.mihCurrentRate > 0.01)
			and ((state.characterStyle == "Naoya")
				and math.clamp(1.0 + (math.max(0, state.mihCurrentRate - state.mihBaseRate) ^ 1.18) * 1.65, 1.0, 260)
				or math.clamp((state.mihCurrentRate ^ 0.72) * 4.2, 0, 185))
			or 0
		hum.WalkSpeed = (state.characterStyle == "Naoya" and 16 or 15) + bonus
		hum.JumpPower = 45 + math.clamp(bonus * 0.16, 0, 26)
	end
	if refreshCharSpecialUI then
		refreshCharSpecialUI()
	end
end

local function toggleWebAddon(addonId)
	if webAddonState.activeAddonId == addonId then
		clearActiveWebAddon()
		return
	end
	for _, item in ipairs(webAddonState.list) do
		if item.id == addonId then
			item.stepAccum = 0
			webAddonState.activeAddonId = item.id
			local char = LocalPlayer.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				hum.WalkSpeed = item.walkBase
				hum.JumpPower = item.jumpBase
			end
			if refreshCharSpecialUI then
				refreshCharSpecialUI()
			end
			return
		end
	end
end

local function applyAddonListFromPayload(payload)
	local rawList = (typeof(payload) == "table" and typeof(payload.addons) == "table" and payload.addons) or {}
	local cleanList = {}
	for i, item in ipairs(rawList) do
		local okItem = sanitizeAddonItem(item, i)
		if okItem then
			table.insert(cleanList, okItem)
		end
	end
	webAddonState.list = cleanList

	local stillExists = false
	for _, item in ipairs(cleanList) do
		if item.id == webAddonState.activeAddonId then
			stillExists = true
			break
		end
	end
	if not stillExists then
		clearActiveWebAddon()
	end

	if refreshAddonListUI then
		refreshAddonListUI()
	end
end

local function loginAndSyncWebAddons(usernameInput, passwordInput)
	local u = tostring(usernameInput or ""):match("^%s*(.-)%s*$")
	local p = tostring(passwordInput or "")

	if u == "" or p == "" then
		webAddonState.status = "Nhap du username & password"
		if refreshAddonListUI then refreshAddonListUI() end
		return false
	end

	webAddonState.status = "Dang dang nhap..."
	if refreshAddonListUI then refreshAddonListUI() end

	local ok, res = httpPostJson(ADDON_API_BASE .. "/api/login", {
		username = u,
		password = p,
	}, nil)

	if not ok or not res or res.ok ~= true then
		webAddonState.status = tostring((res and res.error) or "Sai tai khoan hoac loi mang"):sub(1, 36)
		if refreshAddonListUI then refreshAddonListUI() end
		return false
	end

	webAddonState.username = tostring(res.username or u)
	webAddonState.token = tostring(res.token or "")
	if AntiHook.seal then AntiHook.seal() end
	applyAddonListFromPayload(res)
	webAddonState.status = string.format("Acc: %s (%d add-on)", webAddonState.username, #webAddonState.list)
	if refreshAddonListUI then refreshAddonListUI() end
	return true
end

local function syncWebAddonsOnly()
	if webAddonState.token == "" then
		webAddonState.status = "Chua co phien dang nhap"
		if refreshAddonListUI then refreshAddonListUI() end
		return false
	end

	webAddonState.status = "Dang dong bo add-on..."
	if refreshAddonListUI then refreshAddonListUI() end

	local ok, res = httpGetJson(ADDON_API_BASE .. "/api/addons", webAddonState.token)
	if not ok or not res or res.ok ~= true then
		webAddonState.status = tostring((res and res.error) or "Loi dong bo add-on"):sub(1, 36)
		if refreshAddonListUI then refreshAddonListUI() end
		return false
	end

	applyAddonListFromPayload(res)
	webAddonState.status = string.format("Acc: %s (%d add-on)", webAddonState.username, #webAddonState.list)
	if refreshAddonListUI then refreshAddonListUI() end
	return true
end

local function logoutWebAccount()
	clearActiveWebAddon()
	webAddonState.token = ""
	if AntiHook.seal then AntiHook.seal() end
	webAddonState.list = {}
	webAddonState.status = "Da dang xuat"
	if refreshAddonListUI then refreshAddonListUI() end
end

-- ---------- Player Smooth Animations: Chay (Run) / Phanh lai (Brake) / Dung nghi (Idle) ----------
local ANIM_JOINT_NAMES = {
	"Neck", "Waist", "Root",
	"Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip",
	"RightUpperArm", "LeftUpperArm", "RightUpperLeg", "LeftUpperLeg", "UpperTorso",
	"RightShoulder", "LeftShoulder", "RightHip", "LeftHip", "RootJoint", "RightKnee", "LeftKnee",
}

local function restorePlayerJoints()
	for joint, origC0 in pairs(savedJointC0) do
		if joint and joint.Parent and joint:IsA("Motor6D") then
			pcall(function()
				joint.C0 = origC0
			end)
		end
	end
	table.clear(savedJointC0)
	table.clear(currentJointDelta)
	brakeBlend = 0
	runBlend = 0
	idleBlend = 1
	prevMoveSpeed = 0
end

local function setSmoothJointTarget(joint, targetDeltaCF, blendAlpha)
	if not joint or not joint.Parent or not joint:IsA("Motor6D") then return end
	if savedJointC0[joint] == nil then
		savedJointC0[joint] = joint.C0
	end
	local prevDelta = currentJointDelta[joint] or CFrame.identity
	local nextDelta = prevDelta:Lerp(targetDeltaCF, math.clamp(blendAlpha, 0, 1))
	currentJointDelta[joint] = nextDelta
	joint.C0 = savedJointC0[joint] * nextDelta
end

local function findJoints(char)
	local joints = {}
	if not char then return joints end
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("Motor6D") then
			for _, jName in ipairs(ANIM_JOINT_NAMES) do
				if desc.Name == jName then
					joints[jName] = desc
					break
				end
			end
		end
	end
	return joints
end

-- FIX: CFrame khong the nhan voi so hoac cong voi CFrame, dung Lerp de blend 3 trang thai
local function blend3(a, wa, b, wb, c, wc)
	local ab = a:Lerp(b, wb / math.max(0.0001, wa + wb))
	return ab:Lerp(c, wc / math.max(0.0001, wa + wb + wc))
end

-- Doi mot phep xoay (quanh truc X cua than nguoi, o he toa do cha) thanh delta cua khop,
-- dung duoc ca cho R6 lan R15 (X duong: phan tren ngoi nguoi ngat ra sau, chan treo xuong vung ra truoc)
function SkillRT.jd(joint, rotCF, vParent)
	local c0 = savedJointC0[joint] or joint.C0
	local rot = c0.Rotation
	local d = rot:Inverse() * rotCF * rot
	if vParent then
		d = CFrame.new(rot:VectorToObjectSpace(vParent)) * d
	end
	return d
end

local function updateCharacterAnimation(dt, char, hum, root, speedFactor, isAirborne, isSliding)
	if not char or not hum or not root or hum.Health <= 0 then
		restorePlayerJoints()
		return
	end

	if playerSlashAnimTimer > 0 then
		playerSlashAnimTimer = math.max(0, playerSlashAnimTimer - dt)
	end

	local activeAddon = getActiveWebAddon()
	local isNaoya = (state.characterStyle == "Naoya") or (activeAddon and activeAddon.frameStep24)
	local skAnim, skE, skP = nil, 0, 0
	if SkillRT.animName and os.clock() < SkillRT.animT0 + SkillRT.animDur then
		skAnim = SkillRT.animName
		skP = math.clamp((os.clock() - SkillRT.animT0) / SkillRT.animDur, 0, 1)
		skE = math.sin(skP * math.pi)
	end
	local activeMode = isNaoya
		or activeAddon ~= nil
		or skAnim ~= nil
		or state.mihEnabled
		or state.mihCurrentRate > 0.2
		or pucciDashActive
		or playerSlashAnimTimer > 0
		or brakeBlend > 0.015
		or isSliding

	if not activeMode then
		restorePlayerJoints()
		return
	end

	local horizVel = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
	local moveSpeed = horizVel.Magnitude
	local speedDelta = moveSpeed - prevMoveSpeed
	prevMoveSpeed = moveSpeed

	local hasInput = hum.MoveDirection.Magnitude > 0.05 or state.mountainRunActive or pucciDashActive
	local isRunningNow = hasInput or moveSpeed > 3.5 or isSliding
	local isBrakingNow = isSliding or (not isAirborne and not hasInput and moveSpeed > 3.0) or (not isAirborne and speedDelta < -18 * dt and moveSpeed > 4.0)

	local stateRate = isNaoya and 11.5 or 13.5
	local stateAlpha = 1 - math.exp(-stateRate * dt)

	local targetBrake = isBrakingNow and math.clamp((moveSpeed / 36) + (isSliding and 0.45 or 0), 0.25, 1.0) or 0
	if isBrakingNow then
		brakeBlend += (targetBrake - brakeBlend) * (1 - math.exp(-16 * dt))
	else
		brakeBlend *= math.exp(-7.5 * dt)
		if brakeBlend < 0.01 then brakeBlend = 0 end
	end

	local targetRun = isRunningNow and 1 or 0
	local targetIdle = (not isRunningNow and brakeBlend < 0.08) and 1 or 0
	runBlend += (targetRun - runBlend) * stateAlpha
	idleBlend += (targetIdle - idleBlend) * stateAlpha
	local normSum = math.max(0.001, runBlend + idleBlend + brakeBlend)
	local wRun = runBlend / normSum
	local wIdle = idleBlend / normSum
	local wBrake = brakeBlend / normSum

	local animDt = dt
	if isNaoya then
		naoyaFrameAccum += dt
		local stepped = false
		while naoyaFrameAccum >= naoyaFrameInterval do
			naoyaFrameAccum -= naoyaFrameInterval
			stepped = true
		end
		if not stepped and playerSlashAnimTimer <= 0 and brakeBlend <= 0.02 and not skAnim then
			return
		end
		animDt = naoyaFrameInterval
	end

	local targetFreq = isNaoya
		and math.clamp(11.5 + speedFactor * 14, 11.5, 28)
		or math.clamp(7.5 + speedFactor * 12 + (pucciDashActive and 7 or 0), 7.5, 25)
	local activeFreq = (targetFreq * wRun) + (2.0 * wIdle) + (4.5 * wBrake)
	playerAnimPhase += animDt * activeFreq

	local joints = findJoints(char)
	local swing = math.sin(playerAnimPhase)
	local cosSwing = math.cos(playerAnimPhase)
	local breath = math.sin(playerAnimPhase * 0.85)

	local runLean = isNaoya
		and math.rad(math.clamp(20 + speedFactor * 26, 20, 48))
		or math.rad(math.clamp(12 + speedFactor * 18 + (pucciDashActive and 14 or 0), 12, 34))
	local runArmAmp = isNaoya and (0.88 + math.clamp(speedFactor * 0.4, 0, 0.5)) or (0.68 + math.clamp(speedFactor * 0.35, 0, 0.45))
	local runLegAmp = isAirborne and 0.32 or (0.98 + math.clamp(speedFactor * 0.45, 0, 0.5))

	local idleTorsoTilt = math.rad(-2.5 + breath * 1.2)
	local idleArmR = CFrame.Angles(math.rad(-4 + breath * 3.5), 0, math.rad(8 + breath * 1.5))
	local idleArmL = CFrame.Angles(math.rad(-4 - breath * 3.5), 0, math.rad(-8 - breath * 1.5))
	local idleLegR = CFrame.Angles(math.rad(-2), 0, math.rad(-2))
	local idleLegL = CFrame.Angles(math.rad(2), 0, math.rad(2))

	local brakeTorsoTilt = math.rad(16 + wBrake * 10)
	local brakeArmR = CFrame.Angles(math.rad(-32), math.rad(-14), math.rad(24))
	local brakeArmL = CFrame.Angles(math.rad(-24), math.rad(14), math.rad(-24))
	local brakeLegR = CFrame.Angles(math.rad(-36), 0, math.rad(-6))
	local brakeLegL = CFrame.Angles(math.rad(28), 0, math.rad(6))

	local slashRatio = (playerSlashAnimTimer > 0) and math.sin((1 - (playerSlashAnimTimer / 0.24)) * math.pi) or 0
	local slashSign = (playerSlashCombo == 1) and -1 or 1
	local jointAlpha = 1 - math.exp(-(isNaoya and 13 or 16) * dt)

	pcall(function()
		local rArm = joints["Right Shoulder"] or joints["RightShoulder"] or joints["RightUpperArm"]
		local lArm = joints["Left Shoulder"] or joints["LeftShoulder"] or joints["LeftUpperArm"]

		local runArmR = isNaoya
			and CFrame.Angles(-swing * runArmAmp - math.rad(22), math.rad(12), math.rad(8))
			or CFrame.Angles(-swing * runArmAmp + (pucciDashActive and math.rad(-32) or 0), 0, math.rad(10))
		local runArmL = isNaoya
			and CFrame.Angles(swing * runArmAmp - math.rad(22), math.rad(-12), math.rad(-8))
			or CFrame.Angles(swing * runArmAmp + (pucciDashActive and math.rad(-20) or 0), 0, math.rad(-10))

		local targetArmR = blend3(runArmR, wRun, idleArmR, wIdle, brakeArmR, wBrake)
		local targetArmL = blend3(runArmL, wRun, idleArmL, wIdle, brakeArmL, wBrake)

		if slashRatio > 0 and state.characterStyle == "Pucci" and not activeAddon then
			targetArmR = targetArmR * CFrame.Angles(math.rad(-95 * slashRatio), math.rad(36 * slashSign * slashRatio), math.rad(-22 * slashRatio))
			targetArmL = targetArmL * CFrame.Angles(math.rad(24 * slashRatio), 0, math.rad(-16 * slashRatio))
		end

		local poseW = math.clamp(brakeBlend * 1.3, 0, 1) -- trong so tu the PHANH (nga ra sau)
		local ov = skAnim and SkillRT.overlay(skAnim, skE, skP) or nil
		if ov then
			targetArmR = targetArmR * ov.armR
			targetArmL = targetArmL * ov.armL
		end

		if poseW > 0 and rArm and lArm then
			-- tay tha long, buong xuong (bu lai goc ngua cua than)
			targetArmR = targetArmR:Lerp(SkillRT.jd(rArm, CFrame.Angles(math.rad(-55), 0, 0)), poseW)
			targetArmL = targetArmL:Lerp(SkillRT.jd(lArm, CFrame.Angles(math.rad(-55), 0, 0)), poseW)
		end

		if rArm then setSmoothJointTarget(rArm, targetArmR, jointAlpha) end
		if lArm then setSmoothJointTarget(lArm, targetArmL, jointAlpha) end

		local rLeg = joints["Right Hip"] or joints["RightHip"] or joints["RightUpperLeg"]
		local lLeg = joints["Left Hip"] or joints["LeftHip"] or joints["LeftUpperLeg"]

		local runLegR = CFrame.Angles(swing * runLegAmp, 0, 0)
		local runLegL = CFrame.Angles(-swing * runLegAmp, 0, 0)

		local targetLegR = blend3(runLegR, wRun, idleLegR, wIdle, brakeLegR, wBrake)
		local targetLegL = blend3(runLegL, wRun, idleLegL, wIdle, brakeLegL, wBrake)

		if ov then
			targetLegR = targetLegR * ov.legR
			targetLegL = targetLegL * ov.legL
		end

		if poseW > 0 and rLeg and lLeg then
			-- chan phai duoi thang, chan trai co lai
			targetLegR = targetLegR:Lerp(SkillRT.jd(rLeg, CFrame.Angles(math.rad(8), 0, 0)), poseW)
			targetLegL = targetLegL:Lerp(SkillRT.jd(lLeg, CFrame.Angles(math.rad(68), 0, 0)), poseW)
		end
		local lKnee = joints["LeftKnee"]
		if lKnee and (poseW > 0 or currentJointDelta[lKnee] ~= nil) then
			local bend = SkillRT.jd(lKnee, CFrame.Angles(math.rad(-85), 0, 0))
			setSmoothJointTarget(lKnee, CFrame.identity:Lerp(bend, poseW), jointAlpha)
		end

		if rLeg then setSmoothJointTarget(rLeg, targetLegR, jointAlpha) end
		if lLeg then setSmoothJointTarget(lLeg, targetLegL, jointAlpha) end

		local torsoJoint = joints["Waist"] or joints["Root"]
		if torsoJoint then
			local runTwist = isNaoya and (cosSwing * 0.16) or (cosSwing * 0.08)
			local twist = (runTwist * wRun) + (breath * 0.02 * wIdle) + (cosSwing * 0.05 * wBrake)
			local slashTwist = (slashRatio > 0 and state.characterStyle == "Pucci" and not activeAddon) and (math.rad(22 * slashSign) * slashRatio) or 0
			local tiltX = (-runLean * wRun) + (idleTorsoTilt * wIdle) + (brakeTorsoTilt * wBrake)
			local torsoCF = CFrame.Angles(tiltX, twist + slashTwist, 0)
			if ov then torsoCF = torsoCF * ov.torso end
			if poseW > 0 then torsoCF = torsoCF:Lerp(CFrame.identity, poseW) end
			setSmoothJointTarget(torsoJoint, torsoCF, jointAlpha)
		end

		local rootJ = joints["Root"] or joints["RootJoint"]
		if rootJ and rootJ ~= torsoJoint and (poseW > 0 or currentJointDelta[rootJ] ~= nil) then
			-- ca nguoi nga ra sau 70 do va ha thap xuong
			local fall = SkillRT.jd(rootJ, CFrame.Angles(math.rad(70), 0, 0), Vector3.new(0, -1.1, 0))
			setSmoothJointTarget(rootJ, CFrame.identity:Lerp(fall, poseW), jointAlpha)
		end

		local neckJoint = joints["Neck"]
		if neckJoint then
			local headPitch = (-runLean * 0.25 * wRun) + (breath * 0.03 * wIdle) + (-brakeTorsoTilt * 0.55 * wBrake)
			local headYaw = (-cosSwing * 0.05 * wRun) + (breath * 0.02 * wIdle)
			local neckCF = CFrame.Angles(headPitch, headYaw, 0)
			if poseW > 0 then
				-- bu lai 70 do de mat van nhin thang ve phia truoc
				neckCF = neckCF:Lerp(SkillRT.jd(neckJoint, CFrame.Angles(math.rad(-70), 0, 0)), poseW)
			end
			setSmoothJointTarget(neckJoint, neckCF, jointAlpha)
		end
	end)
end

local function spawnSlashArcEffect(centerPos, dirUnit, tiltRad, scaleMult, customColor)
	local arc = acquireSlashArcPart()
	local m = scaleMult or 1.0
	local startSize = Vector3.new(10.5 * m, 0.14 * m, 0.36 * m)
	arc.Size = startSize
	arc.Color = customColor or Color3.fromRGB(242, 248, 255)
	arc.Transparency = 0.08

	local baseCF = CFrame.lookAt(centerPos, centerPos + dirUnit) * CFrame.Angles(0, 0, tiltRad or 0)
	arc.CFrame = baseCF

	table.insert(activeSlashArcs, {
		part = arc,
		age = 0,
		maxAge = 0.22,
		baseCF = baseCF,
		startSize = startSize,
		endSize = Vector3.new(14.5 * m, 0.03, 0.12),
	})
end

local function stepSlashArcs(dt)
	for i = #activeSlashArcs, 1, -1 do
		local item = activeSlashArcs[i]
		item.age += dt
		local p = item.part
		if not p or not p.Parent or item.age >= item.maxAge then
			releaseSlashArcPart(p)
			table.remove(activeSlashArcs, i)
		else
			local t = math.clamp(item.age / item.maxAge, 0, 1)
			local easeOut = 1 - ((1 - t) ^ 2)
			pcall(function()
				p.Size = item.startSize:Lerp(item.endSize, easeOut)
				p.Transparency = math.clamp(0.08 + t * 0.92, 0.08, 1)
				p.CFrame = item.baseCF
			end)
		end
	end
end

local function spawnShockwaveLine(pos, moveDir, speedFactor, customMaxSize, customColor)
	if not pos or not moveDir or moveDir.Magnitude < 0.05 then return end

	local activeAddon = getActiveWebAddon()
	local isNaoya = (not activeAddon and state.characterStyle == "Naoya") or (activeAddon and activeAddon.frameStep24)
	local wave = acquireWavePart()
	local startSize = isNaoya and (2.8 + speedFactor * 1.6) or (2.4 + speedFactor * 1.4)
	wave.Size = Vector3.new(isNaoya and 0.11 or 0.08, startSize, startSize)

	if customColor then
		wave.Color = customColor
	elseif universeResetActive then
		wave.Color = Color3.fromRGB(245, 248, 255)
	elseif isNaoya then
		wave.Color = speedFactor > 0.75 and Color3.fromRGB(215, 175, 255) or Color3.fromRGB(155, 195, 255)
	else
		wave.Color = speedFactor > 0.75 and Color3.fromRGB(220, 235, 255) or Color3.fromRGB(175, 205, 255)
	end

	local startTrans = isNaoya and 0.22 or 0.28
	wave.Transparency = startTrans

	local dirUnit = moveDir.Unit
	local lookCF = CFrame.lookAt(pos + Vector3.new(0, 0.35, 0), pos + Vector3.new(0, 0.35, 0) + dirUnit)
	local baseCF = lookCF * CFrame.Angles(0, math.rad(90), 0)
	wave.CFrame = baseCF

	table.insert(activeShockwaves, {
		part = wave,
		age = 0,
		maxAge = math.clamp((isNaoya and 0.24 or 0.28) - speedFactor * 0.08, 0.14, 0.32),
		startSize = startSize,
		maxSize = customMaxSize or ((isNaoya and 10.5 or 8.5) + speedFactor * 7.0),
		baseCF = baseCF,
		startTrans = startTrans,
		isNaoya = isNaoya,
	})
end

local function stepShockwaves(dt)
	for i = #activeShockwaves, 1, -1 do
		local item = activeShockwaves[i]
		item.age += dt
		local p = item.part
		if not p or not p.Parent or item.age >= item.maxAge then
			releaseWavePart(p)
			table.remove(activeShockwaves, i)
		else
			local t = math.clamp(item.age / item.maxAge, 0, 1)
			local easeOut = 1 - ((1 - t) ^ 2)
			local sz = item.startSize + (item.maxSize - item.startSize) * easeOut
			pcall(function()
				p.Size = Vector3.new(math.max(0.03, (item.isNaoya and 0.11 or 0.08) * (1 - t * 0.6)), sz, sz)
				p.Transparency = math.clamp(item.startTrans + t * (1 - item.startTrans), item.startTrans, 1)
				p.CFrame = item.baseCF
			end)
		end
	end
end

local function spawnAfterimage(char, speedRatio, customColor)
	if not char then return end
	local activeAddon = getActiveWebAddon()
	local isNaoya = (not activeAddon and state.characterStyle == "Naoya") or (activeAddon and activeAddon.frameStep24)
	local frameLife = isNaoya and (naoyaFrameInterval * 6.0) or 0.15
	local baseTrans = isNaoya and 0.44 or 0.76
	local col = customColor
		or (activeAddon and activeAddon.afterimageColor)
		or (isNaoya and Color3.fromRGB(195, 160, 255) or Color3.fromRGB(215, 225, 255))

	pcall(function()
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Transparency < 0.95 then
				local ghost = acquireGhostPart()
				ghost.Size = part.Size
				ghost.CFrame = part.CFrame
				ghost.Color = col
				local startTrans = math.clamp(baseTrans - speedRatio * 0.25, 0.22, 0.84)
				ghost.Transparency = startTrans

				table.insert(activeGhosts, {
					part = ghost,
					age = 0,
					maxAge = frameLife,
					startTrans = startTrans,
				})
			end
		end
	end)
end

local function stepAfterimages(dt)
	for i = #activeGhosts, 1, -1 do
		local item = activeGhosts[i]
		item.age += dt
		local p = item.part
		if not p or not p.Parent or item.age >= item.maxAge then
			releaseGhostPart(p)
			table.remove(activeGhosts, i)
		else
			local t = math.clamp(item.age / item.maxAge, 0, 1)
			p.Transparency = math.clamp(item.startTrans + t * (1 - item.startTrans), item.startTrans, 1)
		end
	end
end

local function ensureDebrisFolder()
	if debrisFolder and debrisFolder.Parent then
		return debrisFolder
	end
	local f = Instance.new("Folder")
	f.Name = "Reality_BrokenWallDebris"
	f.Parent = workspace
	debrisFolder = f
	return f
end

local function clearDebris()
	if debrisFolder and debrisFolder.Parent then
		pcall(function() debrisFolder:Destroy() end)
	end
	debrisFolder = nil
	table.clear(pushCooldown)
end

local function clearMountainMarkers()
	if mountainMarkerFolder and mountainMarkerFolder.Parent then
		pcall(function() mountainMarkerFolder:Destroy() end)
	end
	mountainMarkerFolder = nil
end

local function getPitchPoint(centerPos, angle)
	local rx, rz = getPitchRadii()
	return centerPos + Vector3.new(math.cos(angle) * rx, 0, math.sin(angle) * rz)
end

local function getPitchTangent(angle)
	local rx, rz = getPitchRadii()
	return Vector3.new(-math.sin(angle) * rx, 0, math.cos(angle) * rz).Unit
end

local function buildMountainMarkers(centerPos)
	clearMountainMarkers()
	if not centerPos then return end
	pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = "Reality_NaoyaMountainTrack"
		folder.Parent = workspace

		local segments = math.clamp(math.floor(72 * state.pitchScale), 48, 120)
		for i = 0, segments - 1 do
			local a0 = (i / segments) * math.pi * 2
			local a1 = ((i + 1) / segments) * math.pi * 2
			local p0 = getPitchPoint(centerPos, a0)
			local p1 = getPitchPoint(centerPos, a1)
			local mid = (p0 + p1) * 0.5
			local segLen = (p1 - p0).Magnitude + 0.6

			local rail = Instance.new("Part")
			rail.Name = "MountainTrackSeg"
			rail.Size = Vector3.new(2.2, 0.12, segLen)
			rail.CFrame = CFrame.lookAt(mid - Vector3.new(0, 2.55, 0), p1 - Vector3.new(0, 2.55, 0))
			rail.Color = (i % 2 == 0) and Color3.fromRGB(185, 150, 255) or Color3.fromRGB(130, 185, 255)
			rail.Material = Enum.Material.Neon
			rail.Transparency = 0.52
			rail.Anchored = true
			rail.CanCollide = false
			rail.CanTouch = false
			rail.CanQuery = false
			rail.CastShadow = false
			rail.Massless = true
			rail.Parent = folder
		end

		mountainMarkerFolder = folder
	end)
end

local function spawnDustPile(centerPos, baseColor, impactDir, scaleHint, countOverride, bloody)
	if not centerPos then return end
	local puffCount = countOverride or math.clamp(math.floor(5 + (scaleHint or 1) * 2.5), 4, 10)
	local dustTint = baseColor:Lerp(Color3.fromRGB(228, 224, 216), 0.65)
	local dustDark = Color3.fromRGB(195, 192, 186)
	if bloody then
		dustTint = Color3.fromRGB(165, 14, 20)
		dustDark = Color3.fromRGB(85, 6, 10)
	end

	for i = 1, puffCount do
		local puff = acquireDustPart()
		local startRadius = math.random(14, 26) * 0.1 * math.clamp(scaleHint or 1, 0.6, 1.8)
		local startSize = Vector3.new(startRadius, startRadius * 0.82, startRadius)
		puff.Size = startSize
		puff.Color = dustTint:Lerp(dustDark, math.random() * (bloody and 0.6 or 0.35))
		local startTrans = math.random(35, 55) * 0.01
		puff.Transparency = startTrans

		local offset = Vector3.new(
			(math.random() - 0.5) * 3.8,
			math.random() * 2.1 - 0.3,
			(math.random() - 0.5) * 3.8
		)
		local startPos = centerPos + offset
		puff.CFrame = CFrame.new(startPos)

		local driftDir = ((impactDir or Vector3.new(0, 0.3, 0)) * math.random(6, 15))
			+ Vector3.new((math.random() - 0.5) * 6, math.random(2, 7), (math.random() - 0.5) * 6)

		table.insert(activeDustPuffs, {
			part = puff,
			age = 0,
			maxAge = math.random(10, 18) * 0.1,
			pos = startPos,
			vel = driftDir,
			startSize = startSize,
			endSize = startSize * (math.random(15, 22) * 0.1),
			startTrans = startTrans,
		})
	end
end

local function stepDustPuffs(dt)
	for i = #activeDustPuffs, 1, -1 do
		local item = activeDustPuffs[i]
		item.age += dt
		local p = item.part
		if not p or not p.Parent or item.age >= item.maxAge then
			releaseDustPart(p)
			table.remove(activeDustPuffs, i)
		else
			local t = math.clamp(item.age / item.maxAge, 0, 1)
			local easeOut = 1 - ((1 - t) ^ 2)
			item.vel = item.vel * math.exp(-3.4 * dt)
			item.pos = item.pos + (item.vel * dt)
			pcall(function()
				p.Position = item.pos
				p.Size = item.startSize:Lerp(item.endSize, easeOut)
				p.Transparency = math.clamp(item.startTrans + (1 - item.startTrans) * (t ^ 1.35), 0, 1)
			end)
		end
	end
end

local function isProtectedPart(part, char)
	if not part or not part:IsA("BasePart") or not part.Parent then return true end
	if char and part:IsDescendantOf(char) then return true end
	if standModel and part:IsDescendantOf(standModel) then return true end
	if poolFolder and part:IsDescendantOf(poolFolder) then return true end
	if debrisFolder and part:IsDescendantOf(debrisFolder) then return true end
	if mountainMarkerFolder and part:IsDescendantOf(mountainMarkerFolder) then return true end
	if part.Name == "Baseplate" or part.Name == "Terrain" then return true end
	if part:IsA("SpawnLocation") or part:IsA("Seat") or part:IsA("VehicleSeat") then return true end
	return false
end

local function isSafeToShatter(part, char)
	if isProtectedPart(part, char) then return false end

	local sz = part.Size
	local maxAxis = math.max(sz.X, sz.Y, sz.Z)
	local minAxis = math.min(sz.X, sz.Y, sz.Z)
	if maxAxis > 110 or minAxis < 0.15 then return false end
	if sz.Y < 0.6 then return false end

	return true
end

local function sliceTargetInTwo(targetPart, slashOrigin, slashDir, slashNormal)
	if not targetPart or not targetPart.Parent or not targetPart:IsA("BasePart") then return end

	local folder = ensureDebrisFolder()
	local origCF = targetPart.CFrame
	local origSize = targetPart.Size
	local origColor = targetPart.Color
	local origMat = targetPart.Material
	local origTrans = targetPart.Transparency

	pcall(function()
		targetPart:Destroy()
	end)

	local localNormal = origCF:VectorToObjectSpace(slashNormal)
	local ax, ay, az = math.abs(localNormal.X), math.abs(localNormal.Y), math.abs(localNormal.Z)

	local halfA, halfB, splitOffsetA, splitOffsetB
	if ax >= ay and ax >= az then
		local w = math.max(0.25, origSize.X * 0.48)
		halfA = Vector3.new(w, math.max(0.25, origSize.Y), math.max(0.25, origSize.Z))
		halfB = halfA
		local shift = origCF:VectorToWorldSpace(Vector3.new(w * 0.55, 0, 0))
		splitOffsetA = shift
		splitOffsetB = -shift
	elseif ay >= ax and ay >= az then
		local h = math.max(0.25, origSize.Y * 0.48)
		halfA = Vector3.new(math.max(0.25, origSize.X), h, math.max(0.25, origSize.Z))
		halfB = halfA
		local shift = origCF:VectorToWorldSpace(Vector3.new(0, h * 0.55, 0))
		splitOffsetA = shift
		splitOffsetB = -shift
	else
		local d = math.max(0.25, origSize.Z * 0.48)
		halfA = Vector3.new(math.max(0.25, origSize.X), math.max(0.25, origSize.Y), d)
		halfB = halfA
		local shift = origCF:VectorToWorldSpace(Vector3.new(0, 0, d * 0.55))
		splitOffsetA = shift
		splitOffsetB = -shift
	end

	spawnDustPile(origCF.Position, origColor, slashDir, math.clamp(math.max(origSize.X, origSize.Y, origSize.Z) / 6, 0.8, 2.2), 7)

	local function makeHalf(offsetVec, sepSign)
		local p = Instance.new("Part")
		p.Name = "Reality_SlicedHalf"
		p.Size = (sepSign > 0) and halfA or halfB
		p.Color = origColor
		p.Material = origMat
		p.Transparency = math.clamp(origTrans, 0, 0.85)
		p.Anchored = false
		p.CanCollide = true
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.CFrame = origCF * CFrame.new(origCF:PointToObjectSpace(origCF.Position + offsetVec))
		p.Parent = folder

		local sepVel = (slashNormal * (sepSign * 26)) + (slashDir * 44) + Vector3.new(0, 14, 0)
		p.AssemblyLinearVelocity = sepVel
		p.AssemblyAngularVelocity = slashNormal * (sepSign * 14) + Vector3.new(
			(math.random() - 0.5) * 12,
			(math.random() - 0.5) * 12,
			(math.random() - 0.5) * 12
		)

		task.delay(2.4, function()
			if p and p.Parent then
				p:Destroy()
			end
		end)
	end

	makeHalf(splitOffsetA, 1)
	makeHalf(splitOffsetB, -1)
end

local function triggerPucciSlash()
	local activeAddon = getActiveWebAddon()
	if activeAddon then
		if not activeAddon.slashEnabled then return false end
	elseif state.characterStyle ~= "Pucci" then
		return false
	end

	local now = os.clock()
	if now < pucciSlashCooldownEnd then
		return false
	end

	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then return false end

	pucciSlashCooldownEnd = now + pucciSlashCooldown
	pucciSlashCombo = (pucciSlashCombo % 2) + 1
	playerSlashCombo = pucciSlashCombo
	playerSlashAnimTimer = 0.24
	standSlashSwingTimer = 0.24

	local slashDir = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if slashDir.Magnitude < 0.05 and Camera then
		slashDir = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	end
	if slashDir.Magnitude < 0.05 then
		slashDir = Vector3.new(0, 0, -1)
	end
	slashDir = slashDir.Unit

	local rightVec = Vector3.new(-slashDir.Z, 0, slashDir.X)
	local diagTilt = (pucciSlashCombo == 1) and math.rad(-32) or math.rad(32)
	local slashNormal = (rightVec * math.cos(diagTilt) + Vector3.new(0, math.sin(diagTilt), 0)).Unit

	local slashCenter = root.Position + (slashDir * 5.2) + Vector3.new(0, 0.8, 0)
	spawnSlashArcEffect(
		slashCenter,
		slashDir,
		diagTilt,
		1.0 + math.clamp(state.mihCurrentRate / 4000, 0, 0.6),
		activeAddon and activeAddon.accentColor or nil
	)
	spawnShockwaveLine(root.Position, slashDir, 1.35, 13, activeAddon and activeAddon.waveColor or nil)
	spawnAfterimage(char, 0.85, activeAddon and activeAddon.afterimageColor or Color3.fromRGB(225, 238, 255))

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = { char }
	if standModel then table.insert(ignoreList, standModel) end
	if poolFolder then table.insert(ignoreList, poolFolder) end
	if debrisFolder then table.insert(ignoreList, debrisFolder) end
	if mountainMarkerFolder then table.insert(ignoreList, mountainMarkerFolder) end
	overlapParams.FilterDescendantsInstances = ignoreList

	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInBox(CFrame.lookAt(slashCenter, slashCenter + slashDir), Vector3.new(8.5, 6.8, 8.5), overlapParams)
	end)

	if ok and parts then
		local processedModels = {}
		local cutBudget = 6
		for _, p in ipairs(parts) do
			if p:IsA("BasePart") and p.Parent and not isProtectedPart(p, char) then
				local otherModel = p:FindFirstAncestorOfClass("Model")
				if otherModel and otherModel:FindFirstChildOfClass("Humanoid") then
					if not processedModels[otherModel] then
						processedModels[otherModel] = true
						for _, limb in ipairs(otherModel:GetDescendants()) do
							if limb:IsA("BasePart") and limb.Transparency < 0.95 and cutBudget > 0 then
								cutBudget -= 1
								sliceTargetInTwo(limb, slashCenter, slashDir, slashNormal)
							end
						end
					end
				elseif isSafeToShatter(p, char) and cutBudget > 0 then
					cutBudget -= 1
					sliceTargetInTwo(p, slashCenter, slashDir, slashNormal)
				elseif not p.Anchored then
					local halfA = Instance.new("Part")
					halfA.Name = "Reality_SlashSplitProp"
					halfA.Size = Vector3.new(math.max(0.3, p.Size.X * 0.5), math.max(0.3, p.Size.Y), math.max(0.3, p.Size.Z))
					halfA.Color = p.Color
					halfA.Material = p.Material
					halfA.Anchored = false
					halfA.CanCollide = true
					halfA.CanTouch = false
					halfA.CanQuery = false
					halfA.CastShadow = false
					halfA.CFrame = p.CFrame * CFrame.new(-p.Size.X * 0.26, 0, 0)
					halfA.Parent = ensureDebrisFolder()

					local halfB = halfA:Clone()
					halfB.CFrame = p.CFrame * CFrame.new(p.Size.X * 0.26, 0, 0)
					halfB.Parent = ensureDebrisFolder()

					pcall(function() p:Destroy() end)
					halfA.AssemblyLinearVelocity = (slashDir * 58) - (slashNormal * 24) + Vector3.new(0, 16, 0)
					halfB.AssemblyLinearVelocity = (slashDir * 58) + (slashNormal * 24) + Vector3.new(0, 16, 0)
					task.delay(2.2, function()
						if halfA and halfA.Parent then halfA:Destroy() end
						if halfB and halfB.Parent then halfB:Destroy() end
					end)
				end
			end
		end
	end

	return true
end

local function shatterWallPart(part, impactPos, impactDir, impactSpeed)
	if not part or not part.Parent then return end

	local folder = ensureDebrisFolder()
	local origCF = part.CFrame
	local origSize = part.Size
	local origColor = part.Color
	local origMat = part.Material
	local origTrans = part.Transparency

	pcall(function()
		part:Destroy()
	end)

	local maxDim = math.max(origSize.X, origSize.Y, origSize.Z)
	local perAxisCap = maxDim >= 24 and 7 or (maxDim >= 12 and 5 or 4)
	local stepSize = maxDim >= 24 and 2.8 or 2.0

	local nx = math.clamp(math.ceil(origSize.X / stepSize), 2, perAxisCap)
	local ny = math.clamp(math.ceil(origSize.Y / stepSize), 2, perAxisCap)
	local nz = math.clamp(math.ceil(origSize.Z / math.max(1.2, stepSize * 0.72)), 2, perAxisCap)

	local maxChunks = 80
	while (nx * ny * nz) > maxChunks do
		if nx >= ny and nx >= nz and nx > 2 then
			nx -= 1
		elseif nz >= ny and nz > 2 then
			nz -= 1
		elseif ny > 2 then
			ny -= 1
		else
			break
		end
	end

	local pieceSize = Vector3.new(
		math.clamp((origSize.X / nx) * 0.92, 0.35, 5.0),
		math.clamp((origSize.Y / ny) * 0.92, 0.35, 5.0),
		math.clamp((origSize.Z / nz) * 0.92, 0.3, 4.0)
	)

	local centerRef = impactPos or origCF.Position
	local baseImpulse = math.clamp(impactSpeed * 0.58, 30, 115)

	spawnDustPile(origCF.Position, origColor, impactDir, math.clamp(maxDim / 8, 0.8, 2.0), 6)

	for ix = 0, nx - 1 do
		for iy = 0, ny - 1 do
			for iz = 0, nz - 1 do
				local chunk = Instance.new("Part")
				chunk.Name = "Reality_WallChunk"
				chunk.Size = pieceSize
				chunk.Color = origColor
				chunk.Material = origMat
				chunk.Transparency = math.clamp(origTrans, 0, 0.85)
				chunk.Anchored = false
				chunk.CanCollide = true
				chunk.CanTouch = false
				chunk.CanQuery = false
				chunk.CastShadow = false

				local lx = ((ix + 0.5) / nx - 0.5) * origSize.X
				local ly = ((iy + 0.5) / ny - 0.5) * origSize.Y
				local lz = ((iz + 0.5) / nz - 0.5) * origSize.Z

				chunk.CFrame = origCF * CFrame.new(lx, ly, lz)
				chunk.Parent = folder

				local radial = chunk.Position - centerRef
				if radial.Magnitude < 0.05 then
					radial = Vector3.new(math.random() - 0.5, math.random() * 0.5 + 0.2, math.random() - 0.5)
				end
				radial = radial.Unit

				local spread = Vector3.new(
					(math.random() - 0.5) * 44,
					math.random(12, 42),
					(math.random() - 0.5) * 44
				)
				chunk.AssemblyLinearVelocity = (impactDir * baseImpulse) + (radial * (baseImpulse * 0.58)) + spread
				chunk.AssemblyAngularVelocity = Vector3.new(
					(math.random() - 0.5) * 28,
					(math.random() - 0.5) * 28,
					(math.random() - 0.5) * 28
				)

				task.delay(1.6, function()
					if chunk and chunk.Parent then
						chunk:Destroy()
					end
				end)
			end
		end
	end
end

local function getDynamicSphereRadius(speedBonus)
	return math.clamp(10.0 + (speedBonus * 0.14), 10.0, 26.0)
end

local function shatterAndPushInSphere(root, char, moveDir, speedBonus, sphereRadius)
	if not root or speedBonus < 22 then return end

	local centerPos = root.Position
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = { char }
	if standModel then table.insert(ignoreList, standModel) end
	if poolFolder then table.insert(ignoreList, poolFolder) end
	if debrisFolder then table.insert(ignoreList, debrisFolder) end
	if mountainMarkerFolder then table.insert(ignoreList, mountainMarkerFolder) end
	overlapParams.FilterDescendantsInstances = ignoreList

	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInRadius(centerPos, sphereRadius, overlapParams)
	end)
	if not ok or not parts then return end

	local now = os.clock()
	local dirUnit = (moveDir and moveDir.Magnitude > 0.05) and moveDir.Unit or root.CFrame.LookVector
	local pushStrength = math.clamp(45 + speedBonus * 0.95, 45, 200)
	local shardBudget = math.clamp(3 + math.floor((sphereRadius - 10) / 4), 3, 6)

	for _, p in ipairs(parts) do
		local hitModel = p.Parent and p:FindFirstAncestorOfClass("Model")
		if hitModel and hitModel ~= char and hitModel:FindFirstChildOfClass("Humanoid") then
			-- tong nguoi: khong pha/day part, chi tao bui do mau
			if not pushCooldown[hitModel] or (now - pushCooldown[hitModel]) >= 0.12 then
				pushCooldown[hitModel] = now
				local hitRoot = hitModel:FindFirstChild("HumanoidRootPart") or p
				spawnDustPile(hitRoot.Position + Vector3.new(0, 0.6, 0), Color3.fromRGB(150, 12, 18), dirUnit, 1.3, 9, true)
			end
		elseif isSafeToShatter(p, char) and shardBudget > 0 then
			shardBudget -= 1
			local outDir = (p.Position - centerPos)
			outDir = outDir.Magnitude > 0.05 and outDir.Unit or dirUnit
			shatterWallPart(p, centerPos, (outDir * 0.65 + dirUnit * 0.35).Unit, speedBonus * 1.45)
		elseif not isProtectedPart(p, char) and not p.Anchored then
			if not pushCooldown[p] or (now - pushCooldown[p]) >= 0.12 then
				pushCooldown[p] = now
				local delta = p.Position - centerPos
				local dist = delta.Magnitude
				if dist > 0.01 then
					local falloff = 1 - math.clamp(dist / sphereRadius, 0, 0.7)
					local outDir = delta.Unit
					local combinedDir = ((outDir * 0.65) + (dirUnit * 0.35)).Unit
					local vel = combinedDir * (pushStrength * falloff) + Vector3.new(0, 18 * falloff, 0)
					pcall(function()
						p.AssemblyLinearVelocity = p.AssemblyLinearVelocity + vel
						p.AssemblyAngularVelocity = p.AssemblyAngularVelocity + Vector3.new(
							(math.random() - 0.5) * 18 * falloff,
							(math.random() - 0.5) * 18 * falloff,
							(math.random() - 0.5) * 18 * falloff
						)
					end)
				end
			end
		end
	end
end

local function destroyStand()
	if standModel and standModel.Parent then
		pcall(function() standModel:Destroy() end)
	end
	standModel = nil
	standCore = nil
	standClockDial = nil
	standClockHand = nil
	standWingL = nil
	standWingR = nil
	standHorseLegFL = nil
	standHorseLegFR = nil
	standHorseLegBL = nil
	standHorseLegBR = nil
	standHorseTail = nil
	standCurrentCF = nil
	standClockAngle = 0
	standUnfoldProgress = 0
	standSlashSwingTimer = 0
end

local function makeStandPart(parent, name, size, color, material, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = parent
	return p
end

local function ensureStand(root)
	if getActiveWebAddon() or state.characterStyle ~= "Pucci" then
		destroyStand()
		return
	end
	if not root then return end
	if standModel and standModel.Parent and standCore and standCore.Parent then
		return
	end
	destroyStand()

	pcall(function()
		local folder = Instance.new("Model")
		folder.Name = "Reality_MIH_Stand"
		folder.Parent = workspace

		local whiteArmor = Color3.fromRGB(238, 242, 255)
		local skyAccent = Color3.fromRGB(130, 185, 255)
		local goldTrim = Color3.fromRGB(235, 205, 120)
		local horseBodyCol = Color3.fromRGB(224, 232, 252)
		local clockFaceCol = Color3.fromRGB(248, 250, 255)
		local handCol = Color3.fromRGB(35, 45, 75)

		local core = makeStandPart(folder, "StandUpperTorso", Vector3.new(1.55, 1.32, 0.92), whiteArmor, Enum.Material.SmoothPlastic, 0.12)
		local headShell = makeStandPart(folder, "StandHeadShell", Vector3.new(1.18, 1.18, 1.12), whiteArmor, Enum.Material.SmoothPlastic, 0.12)
		local clockDial = makeStandPart(folder, "StandClockDial", Vector3.new(0.96, 0.96, 0.14), clockFaceCol, Enum.Material.Neon, 0.08)
		clockDial.Shape = Enum.PartType.Cylinder
		local clockHand = makeStandPart(folder, "StandClockHand", Vector3.new(0.11, 0.42, 0.09), handCol, Enum.Material.SmoothPlastic, 0.05)

		local armL = makeStandPart(folder, "StandArmL", Vector3.new(0.52, 1.72, 0.52), skyAccent, Enum.Material.SmoothPlastic, 0.18)
		local armR = makeStandPart(folder, "StandArmR", Vector3.new(0.52, 1.72, 0.52), skyAccent, Enum.Material.SmoothPlastic, 0.18)
		local wingL = makeStandPart(folder, "StandWingL", Vector3.new(1.65, 0.3, 0.42), goldTrim, Enum.Material.Neon, 0.22)
		local wingR = makeStandPart(folder, "StandWingR", Vector3.new(1.65, 0.3, 0.42), goldTrim, Enum.Material.Neon, 0.22)

		local horseBarrel = makeStandPart(folder, "StandHorseBarrel", Vector3.new(1.38, 1.05, 2.35), horseBodyCol, Enum.Material.SmoothPlastic, 0.14)
		local horseChest = makeStandPart(folder, "StandHorseChest", Vector3.new(1.44, 1.15, 0.72), skyAccent, Enum.Material.SmoothPlastic, 0.16)
		local legFL = makeStandPart(folder, "StandHorseLegFL", Vector3.new(0.42, 1.35, 0.46), whiteArmor, Enum.Material.SmoothPlastic, 0.16)
		local legFR = makeStandPart(folder, "StandHorseLegFR", Vector3.new(0.42, 1.35, 0.46), whiteArmor, Enum.Material.SmoothPlastic, 0.16)
		local legBL = makeStandPart(folder, "StandHorseLegBL", Vector3.new(0.44, 1.35, 0.48), whiteArmor, Enum.Material.SmoothPlastic, 0.16)
		local legBR = makeStandPart(folder, "StandHorseLegBR", Vector3.new(0.44, 1.35, 0.48), whiteArmor, Enum.Material.SmoothPlastic, 0.16)
		local horseTail = makeStandPart(folder, "StandHorseTail", Vector3.new(0.36, 1.25, 0.36), goldTrim, Enum.Material.Neon, 0.2)

		local function tagOffset(part, cfOffset)
			local ex, ey, ez = cfOffset:ToEulerAnglesXYZ()
			part:SetAttribute("ox", cfOffset.X)
			part:SetAttribute("oy", cfOffset.Y)
			part:SetAttribute("oz", cfOffset.Z)
			part:SetAttribute("rx", ex)
			part:SetAttribute("ry", ey)
			part:SetAttribute("rz", ez)
		end

		tagOffset(headShell, CFrame.new(0, 1.30, 0))
		tagOffset(clockDial, CFrame.new(0, 1.30, -0.56) * CFrame.Angles(0, 0, math.rad(90)))
		tagOffset(armL, CFrame.new(-1.12, 0.02, 0.12) * CFrame.Angles(math.rad(-20), 0, math.rad(14)))
		tagOffset(armR, CFrame.new(1.12, 0.02, 0.12) * CFrame.Angles(math.rad(-20), 0, math.rad(-14)))
		tagOffset(wingL, CFrame.new(-1.42, 0.65, 0.48) * CFrame.Angles(0, 0, math.rad(26)))
		tagOffset(wingR, CFrame.new(1.42, 0.65, 0.48) * CFrame.Angles(0, 0, math.rad(-26)))

		tagOffset(horseBarrel, CFrame.new(0, -1.05, 0.25))
		tagOffset(horseChest, CFrame.new(0, -0.98, -0.82))
		tagOffset(legFL, CFrame.new(-0.46, -2.10, -0.65))
		tagOffset(legFR, CFrame.new(0.46, -2.10, -0.65))
		tagOffset(legBL, CFrame.new(-0.46, -2.10, 1.15))
		tagOffset(legBR, CFrame.new(0.46, -2.10, 1.15))
		tagOffset(horseTail, CFrame.new(0, -1.35, 1.65) * CFrame.Angles(math.rad(28), 0, 0))

		standModel = folder
		standCore = core
		standClockDial = clockDial
		standClockHand = clockHand
		standWingL = wingL
		standWingR = wingR
		standHorseLegFL = legFL
		standHorseLegFR = legFR
		standHorseLegBL = legBL
		standHorseLegBR = legBR
		standHorseTail = horseTail
		standUnfoldProgress = 0
		standCurrentCF = root.CFrame

		pcall(function()
			local hl = Instance.new("Highlight")
			hl.Adornee = folder
			hl.FillColor = Color3.fromRGB(190, 220, 255)
			hl.FillTransparency = 0.82
			hl.OutlineColor = Color3.fromRGB(235, 205, 120)
			hl.OutlineTransparency = 0.25
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = folder
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(150, 200, 255)
			pl.Range = 11
			pl.Brightness = 1.6
			pl.Shadows = false
			pl.Parent = core
		end)
	end)
end

local function resolveDetachedStandCFrame(root, char, bobY, swayX, backDist, unfold)
	local origin = root.Position + Vector3.new(0, 0.52 + bobY, 0)
	local baseRot = root.CFrame.Rotation

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = { char }
	if standModel then table.insert(ignoreList, standModel) end
	if poolFolder then table.insert(ignoreList, poolFolder) end
	if debrisFolder then table.insert(ignoreList, debrisFolder) end
	if mountainMarkerFolder then table.insert(ignoreList, mountainMarkerFolder) end
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true

	local sideRight = (0.72 + swayX) * unfold
	local rearDist = backDist * unfold
	local desiredWorldOffset = (root.CFrame.LookVector * -rearDist) + (root.CFrame.RightVector * sideRight)
	local rayDir = desiredWorldOffset
	local rayLen = rayDir.Magnitude

	local safeOffset = desiredWorldOffset
	if rayLen > 0.01 then
		local hit = workspace:Raycast(origin, rayDir.Unit * (rayLen + 1.4), params)
		if hit then
			local allowedDist = math.max(0.25, (hit.Position - origin).Magnitude - 1.4)
			safeOffset = rayDir.Unit * math.min(rayLen, allowedDist)
		end
	end

	local candidatePos = origin + safeOffset
	if unfold > 0.15 then
		local probeDirs = {
			root.CFrame.LookVector * -1.2,
			root.CFrame.RightVector * 1.1,
			root.CFrame.RightVector * -1.1,
			Vector3.new(0, 1.3, 0),
		}
		for _, pDir in ipairs(probeDirs) do
			local pHit = workspace:Raycast(candidatePos, pDir, params)
			if pHit then
				local pushOut = pHit.Normal * math.max(0, 1.2 - pHit.Distance)
				candidatePos += pushOut
			end
		end
	end

	local fromRoot = candidatePos - origin
	if fromRoot.Magnitude > 4.2 then
		candidatePos = origin + fromRoot.Unit * 4.2
	end

	return CFrame.new(candidatePos) * baseRot
end

local function updateStandParts(dt, root, char, speedFactor, hoverPhase)
	if getActiveWebAddon() or state.characterStyle ~= "Pucci" then
		destroyStand()
		return
	end
	if not root or not standModel or not standCore or not standCore.Parent then return end

	if standSlashSwingTimer > 0 then
		standSlashSwingTimer = math.max(0, standSlashSwingTimer - dt)
	end

	standUnfoldProgress = math.clamp(standUnfoldProgress + dt * 5.2, 0, 1)
	local easeUnfold = 1 - ((1 - standUnfoldProgress) ^ 3)

	local bobY = math.sin(hoverPhase * 2.2) * (0.14 + speedFactor * 0.1) * easeUnfold
	local swayX = math.cos(hoverPhase * 1.4) * 0.12 * easeUnfold
	local backDist = 3.05 - math.clamp(speedFactor * 0.35, 0, 0.45)

	local desiredCF = resolveDetachedStandCFrame(root, char, bobY, swayX, backDist, easeUnfold)
	if not standCurrentCF then
		standCurrentCF = desiredCF
	end

	local followAlpha = 1 - math.exp(-math.clamp(22 + speedFactor * 16, 22, 42) * dt)
	standCurrentCF = standCurrentCF:Lerp(desiredCF, followAlpha)

	local resetBoost = universeResetActive and (45 + (universeResetElapsed / UNIVERSE_RESET_DURATION) * 140) or 0
	local accelSpinSpeed = math.clamp((state.mihCurrentRate * 0.55) + resetBoost, 0, 260)
	standClockAngle = (standClockAngle + accelSpinSpeed * dt) % (math.pi * 2)

	local gallopPhase = hoverPhase * (5.5 + speedFactor * 9.5 + (universeResetActive and 12 or 0))
	local gallopAmp = math.clamp((0.22 + speedFactor * 0.48) * easeUnfold, 0.05, 0.85)
	local slashSwingRatio = (standSlashSwingTimer > 0) and math.sin((1 - (standSlashSwingTimer / 0.24)) * math.pi) or 0

	pcall(function()
		standCore.CFrame = standCurrentCF
		for _, child in ipairs(standModel:GetChildren()) do
			if child:IsA("BasePart") and child ~= standCore then
				child.Anchored = true
				child.CanCollide = false
				child.CanTouch = false
				child.CanQuery = false
				child.AssemblyLinearVelocity = Vector3.zero
				child.AssemblyAngularVelocity = Vector3.zero

				local ox = (child:GetAttribute("ox") or 0) * easeUnfold
				local oy = (child:GetAttribute("oy") or 0) * easeUnfold
				local oz = (child:GetAttribute("oz") or 0) * easeUnfold
				local rx = (child:GetAttribute("rx") or 0) * easeUnfold
				local ry = (child:GetAttribute("ry") or 0) * easeUnfold
				local rz = (child:GetAttribute("rz") or 0) * easeUnfold

				local localCF = CFrame.new(ox, oy, oz) * CFrame.Angles(rx, ry, rz)
				if child == standWingL then
					localCF = localCF * CFrame.Angles(0, 0, math.sin(hoverPhase * 5) * (0.08 + speedFactor * 0.08))
				elseif child == standWingR then
					localCF = localCF * CFrame.Angles(0, 0, -math.sin(hoverPhase * 5) * (0.08 + speedFactor * 0.08))
				elseif child.Name == "StandArmR" and slashSwingRatio > 0 then
					localCF = CFrame.new(0, 0.12, -0.45 * slashSwingRatio) * localCF * CFrame.Angles(math.rad(-95 * slashSwingRatio), math.rad(45 * slashSwingRatio), math.rad(-35 * slashSwingRatio))
				elseif child == standHorseLegFL then
					localCF = localCF * CFrame.Angles(math.sin(gallopPhase) * gallopAmp, 0, 0)
				elseif child == standHorseLegFR then
					localCF = localCF * CFrame.Angles(math.sin(gallopPhase + 0.55) * gallopAmp, 0, 0)
				elseif child == standHorseLegBL then
					localCF = localCF * CFrame.Angles(math.sin(gallopPhase + math.pi) * gallopAmp, 0, 0)
				elseif child == standHorseLegBR then
					localCF = localCF * CFrame.Angles(math.sin(gallopPhase + math.pi + 0.55) * gallopAmp, 0, 0)
				elseif child == standHorseTail then
					localCF = localCF * CFrame.Angles(math.sin(gallopPhase * 0.8) * 0.25 * easeUnfold, math.cos(gallopPhase * 0.6) * 0.2 * easeUnfold, 0)
				elseif child == standClockDial then
					localCF = localCF * CFrame.Angles(standClockAngle, 0, 0)
				elseif child == standClockHand then
					local handPivot = CFrame.new(0, 1.30 * easeUnfold, -0.63 * easeUnfold) * CFrame.Angles(0, 0, -standClockAngle)
					localCF = handPivot * CFrame.new(0, 0.18, 0)
				end

				child.CFrame = standCurrentCF * localCF
			end
		end
	end)
end

local function clearMihRing()
	if mihRingPart and mihRingPart.Parent then
		pcall(function() mihRingPart:Destroy() end)
	end
	mihRingPart = nil
end

local function ensureMihRing(root)
	if not root then return end
	local activeAddon = getActiveWebAddon()
	local isNaoya = (state.characterStyle == "Naoya")
	local ringCol = activeAddon and activeAddon.accentColor
		or (isNaoya and Color3.fromRGB(185, 155, 255) or Color3.fromRGB(235, 240, 255))

	if mihRingPart and mihRingPart.Parent == root then
		pcall(function()
			mihRingPart.Color = ringCol
		end)
		return
	end
	clearMihRing()

	pcall(function()
		local ring = Instance.new("Part")
		ring.Name = "Reality_MihAbilityRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.06, 4.6, 4.6)
		ring.Color = ringCol
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.65
		ring.CanCollide = false
		ring.Anchored = true
		ring.Massless = true
		ring.Parent = root
		mihRingPart = ring
	end)
end

local function clearManagedEffects()
	for _, name in ipairs({ "Reality_CC", "Reality_Bloom", "Reality_Sun", "Reality_DOF", "Reality_Atm" }) do
		local obj = Lighting:FindFirstChild(name)
		if obj then obj:Destroy() end
	end
end

local function setOtherEffectsEnabled(enabled)
	for _, child in ipairs(Lighting:GetChildren()) do
		if not string.find(child.Name, "^Reality_") then
			if child:IsA("PostEffect") or child:IsA("Atmosphere") then
				pcall(function() child.Enabled = enabled end)
			end
		end
	end
end

local GFX_PRESETS = {
	-- CINEMATIC: dien anh, bloom manh, DoF, vignette, sao ban dem
	Cinematic = {
		Sang = {
			tech = "Future", softness = 0.25, clock = 9.5, bright = 2.7, exp = 0.2,
			amb = Color3.fromRGB(70, 80, 98), outAmb = Color3.fromRGB(135, 150, 175),
			top = Color3.fromRGB(255, 240, 215), bot = Color3.fromRGB(90, 110, 140),
			diff = 1.0, spec = 1.0, shadows = true, vig = 0.4, sunSize = 21,
			cc = { b = 0.02, c = 0.34, s = 0.3, tint = Color3.fromRGB(255, 248, 238) },
			bloom = { i = 0.55, size = 24, th = 1.35 },
			sun = { i = 0.22, sp = 0.85 },
			dof = { far = 0.3, dist = 36, rad = 30, near = 0.05 },
			atm = { d = 0.3, o = 0.12, col = Color3.fromRGB(205, 222, 248), dec = Color3.fromRGB(125, 150, 185), g = 0.4, h = 1.6 },
		},
		Chieu = {
			tech = "Future", softness = 0.3, clock = 17.6, bright = 2.8, exp = 0.28,
			amb = Color3.fromRGB(52, 54, 70), outAmb = Color3.fromRGB(120, 100, 88),
			top = Color3.fromRGB(255, 185, 115), bot = Color3.fromRGB(58, 66, 98),
			diff = 1.0, spec = 1.0, shadows = true, vig = 0.5, sunSize = 24,
			cc = { b = 0.02, c = 0.4, s = 0.34, tint = Color3.fromRGB(255, 232, 205) },
			bloom = { i = 0.8, size = 30, th = 1.1 },
			sun = { i = 0.3, sp = 0.9 },
			dof = { far = 0.5, dist = 28, rad = 22, near = 0.1 },
			atm = { d = 0.4, o = 0.25, col = Color3.fromRGB(248, 190, 150), dec = Color3.fromRGB(100, 100, 150), g = 0.7, h = 2.4 },
		},
		Toi = {
			tech = "Future", softness = 0.4, clock = 22, bright = 1.4, exp = 0.22,
			amb = Color3.fromRGB(26, 32, 52), outAmb = Color3.fromRGB(40, 52, 82),
			top = Color3.fromRGB(100, 130, 200), bot = Color3.fromRGB(18, 22, 40),
			diff = 0.9, spec = 1.0, shadows = true, vig = 0.55, stars = 3000, sunSize = 21,
			cc = { b = 0.02, c = 0.38, s = 0.2, tint = Color3.fromRGB(200, 218, 255) },
			bloom = { i = 0.9, size = 34, th = 0.95 },
			sun = nil,
			dof = { far = 0.5, dist = 24, rad = 18, near = 0.1 },
			atm = { d = 0.36, o = 0.18, col = Color3.fromRGB(58, 76, 122), dec = Color3.fromRGB(26, 34, 62), g = 0.25, h = 2.0 },
		},
	},
	-- CRISP: ro net, mau tuoi, bong sac, khong lam mo
	Crisp = {
		Sang = {
			tech = "ShadowMap", softness = 0.15, clock = 13, bright = 2.3, exp = 0.1,
			amb = Color3.fromRGB(100, 106, 118), outAmb = Color3.fromRGB(160, 170, 185),
			top = Color3.fromRGB(255, 252, 246), bot = Color3.fromRGB(118, 132, 152),
			diff = 0.85, spec = 0.9, shadows = true, vig = 0,
			cc = { b = 0.04, c = 0.3, s = 0.42, tint = Color3.fromRGB(250, 253, 255) },
			bloom = { i = 0.2, size = 14, th = 1.9 },
			sun = nil, dof = nil,
			atm = { d = 0.1, o = 0.04, col = Color3.fromRGB(222, 236, 252), dec = Color3.fromRGB(152, 176, 206), g = 0.1, h = 0.3 },
		},
		Chieu = {
			tech = "ShadowMap", softness = 0.18, clock = 16.8, bright = 2.2, exp = 0.12,
			amb = Color3.fromRGB(88, 84, 90), outAmb = Color3.fromRGB(148, 130, 116),
			top = Color3.fromRGB(255, 215, 165), bot = Color3.fromRGB(98, 108, 134),
			diff = 0.85, spec = 0.9, shadows = true, vig = 0,
			cc = { b = 0.04, c = 0.3, s = 0.4, tint = Color3.fromRGB(255, 244, 228) },
			bloom = { i = 0.26, size = 16, th = 1.7 },
			sun = nil, dof = nil,
			atm = { d = 0.14, o = 0.07, col = Color3.fromRGB(245, 212, 178), dec = Color3.fromRGB(125, 130, 160), g = 0.2, h = 0.5 },
		},
		Toi = {
			tech = "ShadowMap", softness = 0.2, clock = 20.8, bright = 1.6, exp = 0.15,
			amb = Color3.fromRGB(40, 48, 70), outAmb = Color3.fromRGB(56, 68, 100),
			top = Color3.fromRGB(125, 155, 220), bot = Color3.fromRGB(30, 36, 58),
			diff = 0.75, spec = 0.85, shadows = true, vig = 0, stars = 1500,
			cc = { b = 0.04, c = 0.28, s = 0.3, tint = Color3.fromRGB(220, 232, 255) },
			bloom = { i = 0.3, size = 16, th = 1.5 },
			sun = nil, dof = nil,
			atm = { d = 0.14, o = 0.07, col = Color3.fromRGB(72, 92, 138), dec = Color3.fromRGB(38, 48, 80), g = 0.1, h = 0.5 },
		},
	},
	-- FPS: nhe nhat, tat bong va hieu ung de tang khung hinh
	FPS = {
		Sang = {
			clock = 13.0, bright = 1.9, exp = 0, shadows = false, vig = 0,
			amb = Color3.fromRGB(115, 120, 130), outAmb = Color3.fromRGB(165, 170, 180),
			top = Color3.fromRGB(255, 255, 255), bot = Color3.fromRGB(140, 145, 155),
			diff = 0.2, spec = 0.2,
		},
		Chieu = {
			clock = 17.2, bright = 1.8, exp = 0, shadows = false, vig = 0,
			amb = Color3.fromRGB(105, 98, 92), outAmb = Color3.fromRGB(150, 135, 120),
			top = Color3.fromRGB(255, 220, 180), bot = Color3.fromRGB(110, 115, 130),
			diff = 0.2, spec = 0.2,
		},
		Toi = {
			clock = 21.0, bright = 1.3, exp = 0, shadows = false, vig = 0,
			amb = Color3.fromRGB(52, 60, 82), outAmb = Color3.fromRGB(68, 78, 108),
			top = Color3.fromRGB(130, 155, 210), bot = Color3.fromRGB(35, 42, 62),
			diff = 0.2, spec = 0.2,
		},
	},
}

local function applyVisuals(gfxMode, timeMode, keepClock)
	state.gfxMode = gfxMode
	state.timeMode = timeMode

	local modeTable = GFX_PRESETS[gfxMode] or GFX_PRESETS.Cinematic
	local p = modeTable[timeMode] or modeTable.Chieu

	pcall(function()
		clearManagedEffects()
		setOtherEffectsEnabled(false)

		if p.tech then
			pcall(function() Lighting.Technology = Enum.Technology[p.tech] end)
		elseif origLighting.Technology then
			pcall(function() Lighting.Technology = origLighting.Technology end)
		end

		if p.softness then
			pcall(function() Lighting.ShadowSoftness = p.softness end)
		elseif origLighting.ShadowSoftness then
			pcall(function() Lighting.ShadowSoftness = origLighting.ShadowSoftness end)
		end

		if not keepClock then
			Lighting.ClockTime = p.clock
		end
		Lighting.Brightness = p.bright
		Lighting.ExposureCompensation = p.exp
		Lighting.Ambient = p.amb
		Lighting.OutdoorAmbient = p.outAmb
		Lighting.ColorShift_Top = p.top
		Lighting.ColorShift_Bottom = p.bot
		Lighting.EnvironmentDiffuseScale = p.diff
		Lighting.EnvironmentSpecularScale = p.spec
		pcall(function() Lighting.GlobalShadows = (p.shadows ~= false) end)
		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky then
			pcall(function()
				sky.StarCount = p.stars or origLighting.StarCount or sky.StarCount
				sky.SunAngularSize = p.sunSize or origLighting.SunAngularSize or sky.SunAngularSize
			end)
		end
		if GfxRT.setVignette then
			GfxRT.setVignette(p.vig or 0)
		else
			GfxRT.vig = p.vig or 0
		end

		if p.cc then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "Reality_CC"
			cc.Brightness = p.cc.b
			cc.Contrast = p.cc.c
			cc.Saturation = p.cc.s
			cc.TintColor = p.cc.tint
			cc.Parent = Lighting
		end

		if p.bloom then
			local bloom = Instance.new("BloomEffect")
			bloom.Name = "Reality_Bloom"
			bloom.Intensity = p.bloom.i
			bloom.Size = p.bloom.size
			bloom.Threshold = p.bloom.th
			bloom.Parent = Lighting
		end

		if p.sun then
			local sun = Instance.new("SunRaysEffect")
			sun.Name = "Reality_Sun"
			sun.Intensity = p.sun.i
			sun.Spread = p.sun.sp
			sun.Parent = Lighting
		end

		if p.dof then
			local dof = Instance.new("DepthOfFieldEffect")
			dof.Name = "Reality_DOF"
			dof.FarIntensity = p.dof.far
			dof.FocusDistance = p.dof.dist
			dof.InFocusRadius = p.dof.rad
			dof.NearIntensity = p.dof.near
			dof.Parent = Lighting
		end

		if p.atm then
			local atm = Instance.new("Atmosphere")
			atm.Name = "Reality_Atm"
			atm.Density = p.atm.d
			atm.Offset = p.atm.o
			atm.Color = p.atm.col
			atm.Decay = p.atm.dec
			atm.Glare = p.atm.g
			atm.Haze = p.atm.h
			atm.Parent = Lighting
		end
	end)

	if WeatherRT.apply then
		pcall(WeatherRT.apply)
	end
end

local function applyViewMode(mode)
	state.viewMode = mode
	pcall(function()
		if mode == "FirstPerson" then
			LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
			LocalPlayer.CameraMinZoomDistance = 0.5
			LocalPlayer.CameraMaxZoomDistance = 0.5
		elseif mode == "Shoulder" then
			LocalPlayer.CameraMode = Enum.CameraMode.Classic
			LocalPlayer.CameraMinZoomDistance = 5.0
			LocalPlayer.CameraMaxZoomDistance = 10.5
		else
			LocalPlayer.CameraMode = Enum.CameraMode.Classic
			LocalPlayer.CameraMinZoomDistance = 0.5
			LocalPlayer.CameraMaxZoomDistance = 32
		end
	end)
end

local function getAccelSpeedBonus(rate)
	if rate <= 0.01 then return 0 end
	local activeAddon = getActiveWebAddon()
	if activeAddon then
		return math.clamp((rate ^ 0.72) * 3.8 * activeAddon.accelMult, 0, 220)
	end
	if state.characterStyle == "Naoya" then
		local prog = math.max(0, rate - state.mihBaseRate)
		local ramp = (prog ^ 1.18) * 1.65
		return math.clamp(1.0 + ramp, 1.0, 260)
	end
	return math.clamp((rate ^ 0.72) * 4.2, 0, 185)
end

local function setMountainRun(active)
	if active and (getActiveWebAddon() or state.characterStyle ~= "Naoya") then
		state.mountainRunActive = false
		mountainAnchor = nil
		clearMountainMarkers()
		return
	end

	local wasActive = state.mountainRunActive
	state.mountainRunActive = active
	mountainDustTimer = 0

	if active then
		local char = LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			local rx, _ = getPitchRadii()
			state.mihCurrentRate = state.mihBaseRate
			naoyaFrameAccum = 0
			naoyaTickCount = 0
			naoyaSlideVel = Vector3.zero
			naoyaSlideInitialSpeed = 0
			naoyaWasMoving = false
			mountainAngle = 0
			mountainAnchor = root.Position - Vector3.new(rx, 0, 0)
			buildMountainMarkers(mountainAnchor)
		end
	else
		if wasActive and state.characterStyle == "Naoya" then
			local char = LocalPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				local tangent = getPitchTangent(mountainAngle)
				local slideSpeed = math.clamp(42 + getAccelSpeedBonus(state.mihCurrentRate) * 0.8, 42, 180)
				naoyaSlideVel = tangent * slideSpeed
				naoyaSlideInitialSpeed = slideSpeed
			end
		end
		mountainAnchor = nil
		clearMountainMarkers()
	end
end

local function triggerPucciDash()
	local activeAddon = getActiveWebAddon()
	if activeAddon then
		if not activeAddon.dashEnabled then return false end
	elseif state.characterStyle ~= "Pucci" then
		return false
	end

	local now = os.clock()
	if now > pucciDashChainResetTime then
		pucciDashChainCount = 0
	end
	if pucciDashActive or now < pucciDashCooldownEnd then
		return false
	end

	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then return false end

	local dir = Vector3.zero
	if hum.MoveDirection.Magnitude > 0.05 then
		dir = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
	elseif Camera then
		local camLook = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
		if camLook.Magnitude > 0.05 then
			dir = camLook
		end
	end
	if dir.Magnitude < 0.05 then
		dir = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if dir.Magnitude < 0.05 then
		dir = Vector3.new(0, 0, -1)
	end

	pucciDashChainCount = (pucciDashChainCount % 2) + 1
	pucciDashChainResetTime = now + 1.35

	local activeCd = (pucciDashChainCount == 1) and 0.22 or pucciDashCooldown
	pucciDashDir = dir.Unit
	pucciDashActive = true
	pucciDashTimer = pucciDashDuration
	pucciDashCooldownEnd = now + activeCd
	pucciDashTrailTimer = 0

	setCharacterNoclip(char, true)
	spawnAfterimage(char, 1.0, activeAddon and activeAddon.afterimageColor or Color3.fromRGB(165, 215, 255))
	spawnShockwaveLine(root.Position, pucciDashDir, 1.55, nil, activeAddon and activeAddon.waveColor or nil)
	shatterAndPushInSphere(root, char, pucciDashDir, math.max(65, getAccelSpeedBonus(state.mihCurrentRate)), math.max(14, currentShatterRadius))
	return true
end

local function beginUniverseResetSequence()
	if universeResetActive or universeHopInProgress then return end
	universeResetActive = true
	universeResetElapsed = 0
	universeResetWaveTimer = 0
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		spawnShockwaveLine(root.Position, root.CFrame.LookVector, 1.8, 22)
	end
	if statusLbl then
		statusLbl.Text = string.format("100k/s! RESET VU TRU: %.1fs", UNIVERSE_RESET_DURATION)
	end
end

local function executeServerHopReset()
	if universeHopInProgress then return end
	universeHopInProgress = true
	universeResetActive = false
	universeResetElapsed = 0
	universeResetWaveTimer = 0
	universeWhiteoutActive = true
	universeWhiteoutTimer = 1.2

	state.universeIndex += 1
	state.mihEnabled = false
	state.mihCurrentRate = 0
	pucciDashActive = false
	pucciDashTimer = 0

	local carryCfg = buildCarryConfig()
	local queued = queueAutoReexecWithConfig(carryCfg)
	if not queued then
		getgenv().RealityCarryConfig = carryCfg
	end

	if statusLbl then
		statusLbl.Text = string.format("HOP SANG VU TRU #%d...", state.universeIndex)
	end

	task.spawn(function()
		local targetServerId = findNewServerId()
		local okTeleport = false

		if targetServerId then
			okTeleport = pcall(function()
				TeleportService:TeleportToPlaceInstance(game.PlaceId, targetServerId, LocalPlayer)
			end)
		end

		if not okTeleport then
			okTeleport = pcall(function()
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
		end

		task.wait(3.0)
		if getgenv().RealityGuiGen == gen and universeHopInProgress then
			universeHopInProgress = false
			local cycles = { "Sang", "Chieu", "Toi" }
			local nextTime = cycles[((state.universeIndex - 1) % #cycles) + 1]
			applyVisuals(state.gfxMode, nextTime, false)
			if refreshGfxAndTimeButtons then
				refreshGfxAndTimeButtons()
			end
			if refreshMihButton then
				refreshMihButton()
			end
			if statusLbl then
				statusLbl.Text = string.format("NEW UNIVERSE #%d (LOCAL)", state.universeIndex)
			end
		end
	end)
end

local function applyCharacterStyle(styleName)
	clearActiveWebAddon()
	state.characterStyle = (styleName == "Naoya") and "Naoya" or "Pucci"
	naoyaFrameAccum = 0
	naoyaTickCount = 0
	naoyaStepVel = Vector3.zero
	naoyaStepWalkSpeed = 16
	naoyaSlideVel = Vector3.zero
	naoyaSlideInitialSpeed = 0
	naoyaWasMoving = false
	playerSlashAnimTimer = 0
	if state.characterStyle ~= "Naoya" then
		setMountainRun(false)
	else
		pucciDashActive = false
		pucciDashTimer = 0
		universeResetActive = false
		universeResetElapsed = 0
	end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if state.characterStyle == "Naoya" then
		destroyStand()
	elseif root and state.mihEnabled then
		ensureStand(root)
	end
	if root and mihRingPart then
		ensureMihRing(root)
	end
	if refreshCharSpecialUI then
		refreshCharSpecialUI()
	end
	if refreshAddonListUI then
		refreshAddonListUI()
	end
end

local function applyCharacterDefaults(char)
	table.clear(savedCharCollide)
	restorePlayerJoints()
	noclipActive = false
	currentShatterRadius = 10.0
	pucciDashActive = false
	pucciDashTimer = 0
	pucciDashCooldownEnd = 0
	pucciDashChainCount = 0
	pucciSlashCooldownEnd = 0
	playerSlashAnimTimer = 0
	universeResetActive = false
	universeResetElapsed = 0
	naoyaFrameAccum = 0
	naoyaTickCount = 0
	naoyaStepVel = Vector3.zero
	naoyaStepWalkSpeed = 16
	naoyaSlideVel = Vector3.zero
	naoyaSlideInitialSpeed = 0
	naoyaWasMoving = false
	setMountainRun(false)
	clearMihRing()
	if CharFX.clear then CharFX.clear() end
	destroyStand()
	clearPooledVisuals()
	local hum = char:WaitForChild("Humanoid", 5)
	if not hum then return end
	hum.UseJumpPower = true
	local activeAddon = getActiveWebAddon()
	local speedBonus = getAccelSpeedBonus(state.mihCurrentRate)
	if activeAddon then
		hum.WalkSpeed = activeAddon.walkBase + speedBonus
		hum.JumpPower = activeAddon.jumpBase + math.clamp(speedBonus * 0.16, 0, 28)
	else
		hum.WalkSpeed = (state.characterStyle == "Naoya" and 16 or 15) + speedBonus
		hum.JumpPower = 45 + math.clamp(speedBonus * 0.16, 0, 26)
	end
	applyViewMode(state.viewMode)
end

if LocalPlayer.Character then
	task.spawn(applyCharacterDefaults, LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(applyCharacterDefaults)
applyVisuals(state.gfxMode, state.timeMode, false)

local mihPhase = 0
local standHoverPhase = 0
local guardTimer = 0

local function resetMihAcceleration()
	state.mihEnabled = false
	state.mihCurrentRate = 0
	mihPhase = 0
	currentShatterRadius = 10.0
	pucciDashActive = false
	pucciDashTimer = 0
	pucciDashChainCount = 0
	pucciSlashCooldownEnd = 0
	playerSlashAnimTimer = 0
	universeResetActive = false
	universeResetElapsed = 0
	universeHopInProgress = false
	universeWhiteoutActive = false
	universeWhiteoutTimer = 0
	if universeWhiteoutFrame then
		universeWhiteoutFrame.BackgroundTransparency = 1
		universeWhiteoutFrame.Visible = false
	end
	naoyaFrameAccum = 0
	naoyaTickCount = 0
	naoyaStepVel = Vector3.zero
	naoyaStepWalkSpeed = 16
	naoyaSlideVel = Vector3.zero
	naoyaSlideInitialSpeed = 0
	naoyaWasMoving = false
	setMountainRun(false)
	setCharacterNoclip(LocalPlayer.Character, false)
	restorePlayerJoints()
	clearMihRing()
	if CharFX.clear then CharFX.clear() end
	destroyStand()
	clearPooledVisuals()
	clearDebris()

	local activeAddon = getActiveWebAddon()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = activeAddon and activeAddon.walkBase or ((state.characterStyle == "Naoya") and 16 or 15)
		hum.JumpPower = activeAddon and activeAddon.jumpBase or 45
	end

	applyVisuals(state.gfxMode, state.timeMode, false)
	if statusLbl then
		local modeLabel = activeAddon and activeAddon.label or string.upper(state.characterStyle)
		statusLbl.Text = string.format("Reset %s ve 0", modeLabel)
	end
end

getgenv().RealityCleanupFn = function()
	pcall(resetMihAcceleration)
	pcall(function()
		if WeatherRT.fullReset then WeatherRT.fullReset() elseif WeatherRT.destroy then WeatherRT.destroy() end
	end)
	pcall(function()
		Lighting.ClockTime = origLighting.ClockTime
		pcall(function() Lighting.GlobalShadows = origLighting.GlobalShadows end)
		local skc = Lighting:FindFirstChildOfClass("Sky")
		if skc then
			pcall(function()
				skc.StarCount = origLighting.StarCount or skc.StarCount
				skc.SunAngularSize = origLighting.SunAngularSize or skc.SunAngularSize
			end)
		end
		if GfxRT.setVignette then GfxRT.setVignette(0) end
		Lighting.Brightness = origLighting.Brightness
		Lighting.ExposureCompensation = origLighting.ExposureCompensation
		Lighting.Ambient = origLighting.Ambient
		Lighting.OutdoorAmbient = origLighting.OutdoorAmbient
		Lighting.ColorShift_Top = origLighting.ColorShift_Top
		Lighting.ColorShift_Bottom = origLighting.ColorShift_Bottom
		Lighting.EnvironmentDiffuseScale = origLighting.EnvironmentDiffuseScale
		Lighting.EnvironmentSpecularScale = origLighting.EnvironmentSpecularScale
		if origLighting.Technology then Lighting.Technology = origLighting.Technology end
		if origLighting.ShadowSoftness then Lighting.ShadowSoftness = origLighting.ShadowSoftness end
		clearManagedEffects()
		setOtherEffectsEnabled(true)
	end)
	pcall(function()
		LocalPlayer.CameraMode = origCamera.CameraMode
		LocalPlayer.CameraMinZoomDistance = origCamera.CameraMinZoomDistance
		LocalPlayer.CameraMaxZoomDistance = origCamera.CameraMaxZoomDistance
		if workspace.CurrentCamera then
			workspace.CurrentCamera.FieldOfView = origCamera.FieldOfView
		end
	end)
	if poolFolder and poolFolder.Parent then
		pcall(function() poolFolder:Destroy() end)
	end
	if parentGui and parentGui:FindFirstChild("RealityControlGui") then
		pcall(function() parentGui.RealityControlGui:Destroy() end)
	end
end

function SkillRT.overlay(name, e, p)
	local I = CFrame.identity
	local o = { armR = I, armL = I, legR = I, legL = I, torso = I }
	local r = math.rad
	if name == "slash" then
		o.armR = CFrame.Angles(r(-95 * e), r(36 * e), r(-22 * e))
		o.armL = CFrame.Angles(r(24 * e), 0, r(-16 * e))
		o.torso = CFrame.Angles(0, r(22 * e), 0)
	elseif name == "punch" then
		o.armR = CFrame.Angles(r(-95 * e), 0, 0)
		o.armL = CFrame.Angles(r(35 * e), 0, r(-10 * e))
		o.torso = CFrame.Angles(r(-8 * e), r(-18 * e), 0)
	elseif name == "kick" then
		o.legR = CFrame.Angles(r(-85 * e), 0, 0)
		o.armR = CFrame.Angles(r(40 * e), 0, r(20 * e))
		o.armL = CFrame.Angles(r(-40 * e), 0, r(-20 * e))
		o.torso = CFrame.Angles(r(10 * e), 0, 0)
	elseif name == "spin" then
		local ease = p * p * (3 - 2 * p)
		o.torso = CFrame.Angles(0, ease * math.pi * 2, 0)
		o.armR = CFrame.Angles(0, 0, r(75 * e))
		o.armL = CFrame.Angles(0, 0, r(-75 * e))
	elseif name == "crouch" then
		o.torso = CFrame.Angles(r(-28 * e), 0, 0)
		o.legR = CFrame.Angles(r(-32 * e), 0, 0)
		o.legL = CFrame.Angles(r(-32 * e), 0, 0)
		o.armR = CFrame.Angles(r(-30 * e), 0, 0)
		o.armL = CFrame.Angles(r(-30 * e), 0, 0)
	elseif name == "charge" then
		o.torso = CFrame.Angles(r(-32 * e), 0, 0)
		o.armR = CFrame.Angles(r(50 * e), 0, r(15 * e))
		o.armL = CFrame.Angles(r(50 * e), 0, r(-15 * e))
	elseif name == "raise" then
		o.armR = CFrame.Angles(r(-165 * e), 0, 0)
		o.armL = CFrame.Angles(r(-165 * e), 0, 0)
		o.torso = CFrame.Angles(r(6 * e), 0, 0)
	end
	return o
end

function SkillRT.dir(root, name)
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if look.Magnitude < 0.05 then look = Vector3.new(0, 0, -1) end
	look = look.Unit
	local right = Vector3.new(-look.Z, 0, look.X)
	if name == "back" then return -look end
	if name == "left" then return -right end
	if name == "right" then return right end
	return look
end

function SkillRT.runAction(addon, a, char, hum, root)
	local t = a.type
	if t == "wait" then
		task.wait(a.time)
	elseif t == "teleport" then
		local d = SkillRT.dir(root, a.dir)
		spawnAfterimage(char, 1.0, addon.afterimageColor)
		spawnShockwaveLine(root.Position, d, 1.4, 12, addon.waveColor)
		root.CFrame = CFrame.new(root.Position + d * a.dist) * root.CFrame.Rotation
		spawnAfterimage(char, 1.0, addon.afterimageColor)
	elseif t == "dash" then
		local d = SkillRT.dir(root, a.dir)
		local t0 = os.clock()
		while os.clock() - t0 < a.time and root.Parent and hum.Health > 0 and getgenv().RealityGuiGen == gen do
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(d.X * a.speed, math.max(v.Y, -4), d.Z * a.speed)
			RunService.Heartbeat:Wait()
		end
	elseif t == "leap" then
		local d = SkillRT.dir(root, a.dir)
		root.AssemblyLinearVelocity = Vector3.new(d.X * a.forward, a.power, d.Z * a.forward)
	elseif t == "speed_burst" then
		SkillRT.speedExtra = a.add
		SkillRT.speedUntil = os.clock() + a.time
	elseif t == "shockwave" then
		local d = SkillRT.dir(root, "forward")
		spawnShockwaveLine(root.Position, d, 1.6, a.radius * 1.6, addon.waveColor)
		shatterAndPushInSphere(root, char, d, math.max(25, (a.push - 45) / 0.95), a.radius)
	elseif t == "anim" then
		SkillRT.animName = a.name
		SkillRT.animT0 = os.clock()
		SkillRT.animDur = a.time
	elseif t == "afterimage" then
		spawnAfterimage(char, 1.0, addon.afterimageColor)
	elseif t == "wave" then
		spawnShockwaveLine(root.Position, SkillRT.dir(root, "forward"), 1.4, a.radius, addon.waveColor)
	end
end

function SkillRT.trigger(skill)
	local addon = getActiveWebAddon()
	if not addon then return end
	local now = os.clock()
	if now < skill.cdEnd then return end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then return end
	skill.cdEnd = now + skill.cooldown
	task.spawn(function()
		for _, a in ipairs(skill.actions) do
			if getgenv().RealityGuiGen ~= gen or not root.Parent or hum.Health <= 0 then break end
			pcall(SkillRT.runAction, addon, a, char, hum, root)
		end
	end)
end

function SkillRT.onKey(keyCode)
	local addon = getActiveWebAddon()
	if not addon or not addon.skills then return end
	for _, sk in ipairs(addon.skills) do
		if SkillRT.keys[sk.key] == keyCode then
			SkillRT.trigger(sk)
			return
		end
	end
end

WeatherRT.intensity = math.clamp(math.floor((tonumber(WeatherRT.intensity) or 3) + 0.5), 1, 5)

WeatherRT.profiles = {
	nang = { bright = 1.12, exp = 0.08, sat = 0.1, con = 0.05, tint = Color3.fromRGB(255, 244, 225), sunrays = 0.38, atmD = 0.2, atmCol = Color3.fromRGB(215, 228, 246), haze = 0.5 },
	mua = {
		bright = 0.62, exp = -0.05, sat = -0.28, con = 0.05, tint = Color3.fromRGB(190, 205, 225), amb = Color3.fromRGB(105, 118, 138),
		atmD = 0.42, atmCol = Color3.fromRGB(150, 162, 178), haze = 2.6, glare = 0, sunrays = 0,
		rain = { 1200, 2200, 3400, 4800, 6500 }, ovRain = { 14, 28, 46, 66, 90 }, ovKind = "rain",
		hideSun = true, wet = true,
		cloud = { cover = { 0.55, 0.68, 0.8, 0.9, 1 }, dens = { 0.6, 0.7, 0.8, 0.9, 1 }, col = Color3.fromRGB(150, 156, 168) },
	},
	bao = {
		bright = 0.42, exp = -0.12, sat = -0.38, con = 0.12, tint = Color3.fromRGB(170, 185, 210), amb = Color3.fromRGB(80, 92, 112),
		atmD = 0.55, atmCol = Color3.fromRGB(110, 122, 140), haze = 3.2, glare = 0, sunrays = 0, storm = true,
		rain = { 1800, 3000, 4400, 6000, 8000 }, ovRain = { 30, 46, 62, 78, 90 }, ovKind = "storm",
		boltAvg = { 14, 10, 7, 4.5, 2.5 },
		hideSun = true, wet = true,
		cloud = { cover = { 0.8, 0.9, 0.95, 1, 1 }, dens = { 0.8, 0.9, 0.95, 1, 1 }, col = Color3.fromRGB(88, 94, 110) },
	},
	tuyet = {
		bright = 0.88, sat = -0.22, tint = Color3.fromRGB(225, 235, 255), amb = Color3.fromRGB(150, 160, 178),
		atmD = 0.36, atmCol = Color3.fromRGB(228, 234, 246), haze = 2.0, sunrays = 0.08,
		snow = { 400, 800, 1400, 2200, 3200 }, ovRain = { 14, 28, 42, 56, 70 }, ovKind = "snow",
		hideSun = true,
		cloud = { cover = { 0.5, 0.6, 0.7, 0.8, 0.9 }, dens = { 0.5, 0.6, 0.7, 0.8, 0.9 }, col = Color3.fromRGB(215, 220, 230) },
	},
	suong = {
		bright = 0.78, sat = -0.18, con = -0.05, tint = Color3.fromRGB(215, 220, 228), amb = Color3.fromRGB(135, 142, 152),
		atmD = { 0.35, 0.5, 0.65, 0.8, 0.92 }, haze = { 2, 3.2, 4.5, 6, 8 }, atmCol = Color3.fromRGB(205, 210, 218),
		glare = 0, offset = 0.25, sunrays = 0, fogOv = { 0.93, 0.87, 0.8, 0.72, 0.62 }, ovKind = "fog",
		hideSun = true,
		cloud = { cover = { 0.3, 0.4, 0.5, 0.6, 0.7 }, dens = { 0.4, 0.5, 0.6, 0.7, 0.8 }, col = Color3.fromRGB(205, 210, 218) },
	},
	cucquang = {
		clock = 23.5, bright = 0.95, exp = 0.1, sat = 0.12, tint = Color3.fromRGB(215, 235, 255),
		amb = Color3.fromRGB(34, 56, 70), out = Color3.fromRGB(46, 82, 96), top = Color3.fromRGB(110, 220, 180),
		atmD = 0.1, atmCol = Color3.fromRGB(70, 110, 140), haze = 0.3, stars = 4500, sunrays = 0, bloom = 0.9,
		aurora = true, auroraRate = { 2, 3.5, 5, 7, 10 }, auroraT = { 0.8, 0.72, 0.64, 0.56, 0.48 },
	},
}

function WeatherRT.fx(className, name)
	local o = Lighting:FindFirstChild(name)
	if not o then
		o = Instance.new(className)
		o.Name = name
		o.Parent = Lighting
	end
	return o
end

function WeatherRT.makeEmitterPart(f, name)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(64, 1, 64)
	part.Position = Vector3.new(0, 500, 0)
	part.Parent = f

	for i = 1, 3 do
		local rain = Instance.new("ParticleEmitter")
		rain.Name = "Rain" .. i
		rain.Rate = 0
		rain.Lifetime = NumberRange.new(0.5, 0.6)
		rain.Speed = NumberRange.new(80 + i * 4, 92 + i * 4)
		rain.EmissionDirection = Enum.NormalId.Bottom
		rain.SpreadAngle = Vector2.new(2, 2)
		rain.Acceleration = Vector3.new(6, 0, 0)
		rain.Size = NumberSequence.new(0.45 + i * 0.07)
		rain.Color = ColorSequence.new(Color3.fromRGB(210, 225, 245))
		rain.Transparency = NumberSequence.new(0.3)
		rain.LightEmission = 0.45
		rain.LockedToPart = false
		pcall(function()
			rain.Orientation = Enum.ParticleOrientation.VelocityParallel
			rain.Squash = NumberSequence.new(-3)
		end)
		rain.Parent = part
		table.insert(WeatherRT.rainEms, rain)
	end

	for i = 1, 2 do
		local snow = Instance.new("ParticleEmitter")
		snow.Name = "Snow" .. i
		snow.Rate = 0
		snow.Lifetime = NumberRange.new(5, 7)
		snow.Speed = NumberRange.new(5, 9)
		snow.EmissionDirection = Enum.NormalId.Bottom
		snow.SpreadAngle = Vector2.new(25, 25)
		snow.Acceleration = Vector3.new(3, 0, 2)
		snow.Size = NumberSequence.new(i == 1 and 0.5 or 0.8)
		snow.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		snow.Transparency = NumberSequence.new(0.05)
		snow.LightEmission = 0.5
		snow.RotSpeed = NumberRange.new(-60, 60)
		snow.Rotation = NumberRange.new(0, 360)
		snow.LockedToPart = false
		snow.Parent = part
		table.insert(WeatherRT.snowEms, snow)
	end
	return part
end

function WeatherRT.ensureFolder()
	if WeatherRT.folder and WeatherRT.folder.Parent then
		return WeatherRT.folder
	end
	local f = Instance.new("Folder")
	f.Name = "Reality_Weather"
	f.Parent = workspace
	WeatherRT.folder = f
	WeatherRT.rainEms = {}
	WeatherRT.snowEms = {}
	WeatherRT.emitPart = WeatherRT.makeEmitterPart(f, "EmitterTop")
	WeatherRT.emitPart2 = WeatherRT.makeEmitterPart(f, "EmitterFront")
	return f
end

function WeatherRT.destroyAurora()
	if WeatherRT.aurora then
		for _, r in ipairs(WeatherRT.aurora) do
			pcall(function() r.part:Destroy() end)
		end
	end
	WeatherRT.aurora = nil
end

function WeatherRT.buildAurora()
	WeatherRT.destroyAurora()
	local f = WeatherRT.ensureFolder()
	WeatherRT.aurora = {}
	local hues = {
		{ Color3.fromRGB(90, 255, 160), Color3.fromRGB(70, 220, 255) },
		{ Color3.fromRGB(110, 255, 190), Color3.fromRGB(150, 120, 255) },
		{ Color3.fromRGB(70, 230, 200), Color3.fromRGB(170, 110, 255) },
	}
	for i = 1, 3 do
		local pt = Instance.new("Part")
		pt.Name = "AuroraStrip"
		pt.Anchored = true
		pt.CanCollide = false
		pt.CanTouch = false
		pt.CanQuery = false
		pt.CastShadow = false
		pt.Transparency = 1
		pt.Size = Vector3.new(560, 1, 40)
		pt.Position = Vector3.new(0, 500, 0)
		pt.Parent = f

		local em = Instance.new("ParticleEmitter")
		em.Name = "AuroraGlow"
		pcall(function()
			em.Texture = "rbxasset://textures/particles/smoke_main.dds"
		end)
		em.Rate = 0
		em.Lifetime = NumberRange.new(9, 13)
		em.Speed = NumberRange.new(1, 4)
		em.EmissionDirection = Enum.NormalId.Top
		em.SpreadAngle = Vector2.new(25, 25)
		em.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 70),
			NumberSequenceKeypoint.new(0.5, 120),
			NumberSequenceKeypoint.new(1, 90),
		})
		em.Color = ColorSequence.new(hues[i][1], hues[i][2])
		em.LightEmission = 1
		em.LightInfluence = 0
		em.RotSpeed = NumberRange.new(-8, 8)
		em.Rotation = NumberRange.new(0, 360)
		em.LockedToPart = false
		em.Parent = pt

		table.insert(WeatherRT.aurora, { part = pt, em = em, ang = math.rad(-55 + (i - 1) * 55), phase = i * 2.1 })
	end
end

function WeatherRT.destroy()
	WeatherRT.destroyAurora()
	if WeatherRT.folder then
		pcall(function() WeatherRT.folder:Destroy() end)
	end
	WeatherRT.folder = nil
	WeatherRT.emitPart = nil
	WeatherRT.emitPart2 = nil
	WeatherRT.rainEms = nil
	WeatherRT.snowEms = nil
	WeatherRT.storm = false
end

-- ===== THOI TIET CHUYEN DAN DAN: mua nang dan, tat thi nhe dan; mat dat uot; an mat troi =====
WeatherRT.curMode = "none"
WeatherRT.blend = 0
WeatherRT.blendTarget = 0
WeatherRT.lvS = WeatherRT.intensity
WeatherRT.wetness = 0
WeatherRT.wetParts = {}
WeatherRT.wetCount = 0
WeatherRT.fadeIn = 12  -- giay de len toi da
WeatherRT.fadeOut = 8  -- giay de nhe han khi tat / doi

function WeatherRT.pickf(v, Lf)
	if type(v) ~= "table" then
		return v
	end
	local lo = math.clamp(math.floor(Lf), 1, #v)
	local hi = math.clamp(lo + 1, 1, #v)
	return v[lo] + (v[hi] - v[lo]) * (Lf - math.floor(Lf))
end

function WeatherRT.captureBase()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local cc = Lighting:FindFirstChild("Reality_CC")
	local atm = Lighting:FindFirstChild("Reality_Atm")
	local sun = Lighting:FindFirstChild("Reality_Sun")
	local bl = Lighting:FindFirstChild("Reality_Bloom")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local b = {
		bright = Lighting.Brightness,
		exp = Lighting.ExposureCompensation,
		amb = Lighting.Ambient,
		out = Lighting.OutdoorAmbient,
		top = Lighting.ColorShift_Top,
		clock = Lighting.ClockTime,
		spec = Lighting.EnvironmentSpecularScale,
		ccSat = cc and cc.Saturation or 0,
		ccCon = cc and cc.Contrast or 0,
		ccTint = cc and cc.TintColor or Color3.new(1, 1, 1),
		atmD = atm and atm.Density or 0,
		atmCol = atm and atm.Color or Color3.fromRGB(200, 205, 215),
		atmH = atm and atm.Haze or 0,
		atmG = atm and atm.Glare or 0,
		atmO = atm and atm.Offset or 0,
		sunI = sun and sun.Intensity or 0,
		blI = bl and bl.Intensity or 0,
		blTh = bl and bl.Threshold or 2,
		stars = sky and sky.StarCount or 3000,
		sunSize = sky and sky.SunAngularSize or 21,
		cover = clouds and clouds.Cover or 0,
		dens = clouds and clouds.Density or 0,
		ccol = clouds and clouds.Color or Color3.new(1, 1, 1),
	}
	pcall(function()
		b.soft = Lighting.ShadowSoftness
	end)
	WeatherRT.base = b
end

function WeatherRT.blendApply()
	local base = WeatherRT.base
	if not base then return end
	local pr = WeatherRT.profiles[WeatherRT.curMode] or {}
	local active = WeatherRT.profiles[WeatherRT.curMode] ~= nil and WeatherRT.blend > 0.0005
	local bb = active and WeatherRT.blend or 0
	local Lf = WeatherRT.lvS
	local t = 0.5 + (Lf - 1) * 0.25
	local m0 = math.clamp(t, 0, 1)
	local function lerpN(a, c, f)
		return a + (c - a) * f
	end

	pcall(function()
		-- anh sang chung
		local brightT = math.max(0.3, base.bright * (1 + ((pr.bright or 1) - 1) * t))
		Lighting.Brightness = lerpN(base.bright, brightT, bb)
		local expV = base.exp + (pr.exp or 0) * t * bb
		WeatherRT.baseExp = expV
		Lighting.ExposureCompensation = expV + WeatherRT.flash * 1.4
		Lighting.Ambient = base.amb:Lerp(pr.amb or base.amb, m0 * 0.6 * bb)
		Lighting.OutdoorAmbient = base.out:Lerp(pr.out or pr.amb or base.out, m0 * 0.7 * bb)
		Lighting.ColorShift_Top = base.top:Lerp(pr.top or base.top, m0 * 0.5 * bb)
		-- mat dat uot -> phan chieu moi truong manh hon
		Lighting.EnvironmentSpecularScale = math.min(2, base.spec + 0.9 * WeatherRT.wetness)
		if base.soft then
			pcall(function()
				Lighting.ShadowSoftness = lerpN(base.soft, 1, (pr.hideSun and 0.85 or 0) * bb)
			end)
		end

		-- dong ho (cuc quang chuyen sang dem tu tu)
		if pr.clock and bb > 0 then
			local clk = lerpN(base.clock, pr.clock, bb)
			WeatherRT.clock = clk
			WeatherRT.clockOverride = true
			Lighting.ClockTime = clk
		else
			WeatherRT.clock = nil
			if WeatherRT.clockOverride then
				WeatherRT.clockOverride = false
				Lighting.ClockTime = base.clock
			end
		end

		-- mau sac
		local cc = Lighting:FindFirstChild("Reality_CC")
		if not cc and (pr.sat or pr.con or pr.tint) then
			cc = WeatherRT.fx("ColorCorrectionEffect", "Reality_CC")
		end
		if cc then
			cc.Saturation = base.ccSat + (pr.sat or 0) * t * bb
			cc.Contrast = base.ccCon + (pr.con or 0) * t * bb
			cc.TintColor = base.ccTint:Lerp(pr.tint or base.ccTint, m0 * 0.7 * bb)
		end

		-- khi quyen / suong
		local atm = Lighting:FindFirstChild("Reality_Atm")
		if not atm and pr.atmD ~= nil then
			atm = WeatherRT.fx("Atmosphere", "Reality_Atm")
			atm.Density = base.atmD
			atm.Color = base.atmCol
			atm.Haze = base.atmH
			atm.Glare = base.atmG
			atm.Offset = base.atmO
		end
		if atm then
			if type(pr.atmD) == "table" then
				atm.Density = lerpN(base.atmD, WeatherRT.pickf(pr.atmD, Lf), bb)
			else
				atm.Density = lerpN(base.atmD, pr.atmD or base.atmD, m0 * bb)
			end
			if type(pr.haze) == "table" then
				atm.Haze = lerpN(base.atmH, WeatherRT.pickf(pr.haze, Lf), bb)
			else
				atm.Haze = lerpN(base.atmH, pr.haze or base.atmH, m0 * bb)
			end
			atm.Glare = lerpN(base.atmG, pr.glare or base.atmG, m0 * bb)
			atm.Offset = lerpN(base.atmO, pr.offset or base.atmO, m0 * bb)
			atm.Color = base.atmCol:Lerp(pr.atmCol or base.atmCol, m0 * bb)
		end

		-- tia nang mat troi
		local sunO = Lighting:FindFirstChild("Reality_Sun")
		if not sunO and pr.sunrays and pr.sunrays > 0 then
			sunO = WeatherRT.fx("SunRaysEffect", "Reality_Sun")
			sunO.Intensity = base.sunI
			sunO.Spread = 0.9
		end
		if sunO then
			local tgt = base.sunI
			if pr.sunrays ~= nil then
				tgt = (pr.sunrays <= 0) and 0 or pr.sunrays * math.clamp(t, 0.5, 1.5)
			end
			sunO.Intensity = lerpN(base.sunI, tgt, bb)
		end

		-- bloom
		local blO = Lighting:FindFirstChild("Reality_Bloom")
		if not blO and pr.bloom then
			blO = WeatherRT.fx("BloomEffect", "Reality_Bloom")
			blO.Intensity = base.blI
			blO.Threshold = base.blTh
		end
		if blO then
			if pr.bloom then
				blO.Intensity = lerpN(base.blI, math.max(base.blI, pr.bloom), bb)
				blO.Threshold = lerpN(base.blTh, math.min(base.blTh, 1.0), bb)
			else
				blO.Intensity = base.blI
				blO.Threshold = base.blTh
			end
		end

		-- bau troi: sao va an mat troi
		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky then
			pcall(function()
				sky.StarCount = math.floor(lerpN(base.stars, pr.stars or base.stars, bb) + 0.5)
				sky.SunAngularSize = lerpN(base.sunSize, pr.hideSun and 0 or base.sunSize, bb)
			end)
		end

		-- may che phu mat troi
		local terrain = workspace.Terrain
		local clouds = terrain:FindFirstChildOfClass("Clouds")
		if pr.cloud and bb > 0 then
			if not clouds then
				clouds = Instance.new("Clouds")
				clouds.Cover = 0
				clouds.Density = 0
				clouds.Parent = terrain
				WeatherRT.cloudsMade = clouds
			end
			clouds.Enabled = true
			clouds.Cover = lerpN(base.cover, WeatherRT.pickf(pr.cloud.cover, Lf), bb)
			clouds.Density = lerpN(base.dens, WeatherRT.pickf(pr.cloud.dens, Lf), bb)
			clouds.Color = base.ccol:Lerp(pr.cloud.col, bb)
		elseif clouds then
			if WeatherRT.cloudsMade == clouds then
				clouds:Destroy()
				WeatherRT.cloudsMade = nil
			else
				clouds.Cover = base.cover
				clouds.Density = base.dens
				clouds.Color = base.ccol
			end
		end
	end)

	-- hat roi: so luong nhan theo do manh hien tai
	local rainT = pr.rain and WeatherRT.pickf(pr.rain, Lf) or 0
	local snowT = pr.snow and WeatherRT.pickf(pr.snow, Lf) or 0
	if (rainT > 0 or snowT > 0 or pr.aurora) and bb > 0.01 then
		WeatherRT.ensureFolder()
	end
	if WeatherRT.rainEms then
		for _, em in ipairs(WeatherRT.rainEms) do
			em.Rate = rainT * bb / #WeatherRT.rainEms
		end
	end
	if WeatherRT.snowEms then
		for _, em in ipairs(WeatherRT.snowEms) do
			em.Rate = snowT * bb / #WeatherRT.snowEms
		end
	end
	if pr.aurora and bb > 0.01 then
		if not WeatherRT.aurora then
			WeatherRT.buildAurora()
		end
		local tmin = WeatherRT.pickf(pr.auroraT, Lf)
		local rate = WeatherRT.pickf(pr.auroraRate, Lf) * bb
		for _, r in ipairs(WeatherRT.aurora) do
			r.em.Rate = rate
			r.em.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.25, tmin),
				NumberSequenceKeypoint.new(0.75, tmin),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	elseif WeatherRT.aurora then
		WeatherRT.destroyAurora()
	end
	if bb <= 0.005 and WeatherRT.folder then
		WeatherRT.destroy()
	end

	WeatherRT.storm = (pr.storm == true) and bb > 0.4
	local avg = pr.boltAvg and WeatherRT.pickf(pr.boltAvg, Lf) or 8
	WeatherRT.boltAvg = avg / (0.5 + 0.5 * bb)

	WeatherRT.ovKind = (active and pr.ovKind) or nil
	WeatherRT.ovFog = (pr.fogOv and bb > 0) and (1 + (WeatherRT.pickf(pr.fogOv, Lf) - 1) * bb) or nil
	if WeatherRT.refreshOverlay then
		WeatherRT.refreshOverlay()
	end
end

-- duoc goi sau moi lan applyVisuals: nho lai baseline cua che do do hoa roi ap thoi tiet hien tai
function WeatherRT.apply()
	WeatherRT.captureBase()
	WeatherRT.blendApply()
end

function WeatherRT.set(mode, intensity)
	if intensity then
		WeatherRT.intensity = math.clamp(math.floor(intensity), 1, 5)
	end
	WeatherRT.mode = mode or "none"
end

function WeatherRT.bolt(root)
	local folder = WeatherRT.ensureFolder()
	local ang = math.random() * math.pi * 2
	local dist = math.random(120, 320)
	local base = root.Position + Vector3.new(math.cos(ang) * dist, -2, math.sin(ang) * dist)
	local top = base + Vector3.new(0, 320, 0)
	local prev = top
	local segs = 9
	for i = 1, segs do
		local nextP = top:Lerp(base, i / segs)
		if i < segs then
			nextP += Vector3.new((math.random() - 0.5) * 40, 0, (math.random() - 0.5) * 40)
		end
		local len = (nextP - prev).Magnitude
		if len > 0.1 then
			local seg = Instance.new("Part")
			seg.Anchored = true
			seg.CanCollide = false
			seg.CanTouch = false
			seg.CanQuery = false
			seg.CastShadow = false
			seg.Material = Enum.Material.Neon
			seg.Color = Color3.fromRGB(225, 232, 255)
			seg.Size = Vector3.new(1.4, 1.4, len)
			seg.CFrame = CFrame.lookAt((prev + nextP) / 2, nextP)
			seg.Parent = folder
			task.delay(0.18, function()
				if seg.Parent then
					seg:Destroy()
				end
			end)
		end
		prev = nextP
	end
	WeatherRT.flash = 1
end

function WeatherRT.restoreWet()
	for part, o in pairs(WeatherRT.wetParts) do
		if part.Parent then
			pcall(function()
				part.Reflectance = o.ref
				part.Color = o.col
			end)
		end
	end
	WeatherRT.wetParts = {}
	WeatherRT.wetCount = 0
end

function WeatherRT.wetScan(root)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ign = {}
	local ch = LocalPlayer.Character
	if ch then ign[#ign + 1] = ch end
	if WeatherRT.folder then ign[#ign + 1] = WeatherRT.folder end
	if poolFolder then ign[#ign + 1] = poolFolder end
	if debrisFolder then ign[#ign + 1] = debrisFolder end
	if standModel then ign[#ign + 1] = standModel end
	params.FilterDescendantsInstances = ign
	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInRadius(root.Position, 130, params)
	end)
	if not ok or not parts then return end
	local added = 0
	for _, part in ipairs(parts) do
		if WeatherRT.wetCount >= 400 or added >= 80 then break end
		if not WeatherRT.wetParts[part] and part:IsA("BasePart") and not part:IsA("Terrain") and part.Transparency < 0.6 then
			local sz = part.Size
			local mat = part.Material
			if sz.X * sz.Z >= 40 and part.CFrame.UpVector.Y > 0.9 and mat ~= Enum.Material.Glass and mat ~= Enum.Material.Neon and mat ~= Enum.Material.ForceField then
				local model = part:FindFirstAncestorOfClass("Model")
				if not (model and model:FindFirstChildOfClass("Humanoid")) then
					WeatherRT.wetParts[part] = { ref = part.Reflectance, col = part.Color }
					WeatherRT.wetCount += 1
					added += 1
				end
			end
		end
	end
end

-- mat dat uot: tang phan chieu + toi mau nhe cac mat san gan nguoi choi
function WeatherRT.wetStep(dt, root)
	local w = WeatherRT.wetness
	WeatherRT.wetAcc = (WeatherRT.wetAcc or 0) + dt
	if w < 0.01 and next(WeatherRT.wetParts) == nil then return end
	if WeatherRT.wetAcc < 0.3 then return end
	WeatherRT.wetAcc = 0
	if w < 0.01 then
		WeatherRT.restoreWet()
		return
	end
	local prof = WeatherRT.profiles[WeatherRT.curMode]
	local nowT = os.clock()
	if root and prof and prof.wet and WeatherRT.blend > 0.15 and nowT - (WeatherRT.lastScan or 0) > 1.2 then
		WeatherRT.lastScan = nowT
		WeatherRT.wetScan(root)
	end
	for part, o in pairs(WeatherRT.wetParts) do
		if part.Parent then
			part.Reflectance = math.clamp(o.ref + w * 0.32, 0, 0.6)
			part.Color = o.col:Lerp(Color3.fromRGB(14, 16, 22), w * 0.3)
		else
			WeatherRT.wetParts[part] = nil
			WeatherRT.wetCount -= 1
		end
	end
end

function WeatherRT.tick(dt, root)
	local want = WeatherRT.mode
	if WeatherRT.curMode ~= want and WeatherRT.blend <= 0.001 then
		WeatherRT.curMode = want
		WeatherRT.nextBolt = os.clock() + 2
	end
	WeatherRT.blendTarget = (WeatherRT.curMode == want and want ~= "none") and 1 or 0

	local oldB, oldL, oldW = WeatherRT.blend, WeatherRT.lvS, WeatherRT.wetness
	if WeatherRT.blend < WeatherRT.blendTarget then
		WeatherRT.blend = math.min(WeatherRT.blendTarget, WeatherRT.blend + dt / WeatherRT.fadeIn)
	elseif WeatherRT.blend > WeatherRT.blendTarget then
		WeatherRT.blend = math.max(WeatherRT.blendTarget, WeatherRT.blend - dt / WeatherRT.fadeOut)
	end
	local lvT = WeatherRT.intensity
	if WeatherRT.lvS < lvT then
		WeatherRT.lvS = math.min(lvT, WeatherRT.lvS + dt * 0.5)
	elseif WeatherRT.lvS > lvT then
		WeatherRT.lvS = math.max(lvT, WeatherRT.lvS - dt * 0.5)
	end

	local prof = WeatherRT.profiles[WeatherRT.curMode]
	local wetT = (prof and prof.wet) and (WeatherRT.blend * (0.5 + (WeatherRT.lvS - 1) * 0.125)) or 0
	if WeatherRT.wetness < wetT then
		WeatherRT.wetness = math.min(wetT, WeatherRT.wetness + dt * 0.08)
	elseif WeatherRT.wetness > wetT then
		WeatherRT.wetness = math.max(wetT, WeatherRT.wetness - dt * 0.035)
	end

	if oldB ~= WeatherRT.blend or oldL ~= WeatherRT.lvS or oldW ~= WeatherRT.wetness then
		WeatherRT.blendApply()
	end
	WeatherRT.wetStep(dt, root)
end

function WeatherRT.fullReset()
	WeatherRT.blend = 0
	WeatherRT.curMode = "none"
	WeatherRT.wetness = 0
	pcall(WeatherRT.blendApply)
	WeatherRT.restoreWet()
	WeatherRT.destroy()
end

function WeatherRT.step(dt, root)
	if WeatherRT.base then
		WeatherRT.tick(dt, root)
	end
	if WeatherRT.curMode == "none" or not WeatherRT.folder then return end
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local c = (cam and cam.CFrame.Position) or (root and root.Position) or Vector3.zero

	if root then
		local baseY = root.Position.Y + 40
		if WeatherRT.emitPart then
			WeatherRT.emitPart.Position = Vector3.new(root.Position.X, baseY, root.Position.Z)
		end
		if WeatherRT.emitPart2 then
			local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
			local flat = Vector3.new(look.X, 0, look.Z)
			flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1)
			WeatherRT.emitPart2.Position = Vector3.new(c.X, baseY, c.Z) + flat * 28
		end
	end

	if WeatherRT.aurora then
		for _, r in ipairs(WeatherRT.aurora) do
			local dirV = Vector3.new(math.sin(r.ang), 0, -math.cos(r.ang))
			local pos = c + dirV * 320 + Vector3.new(0, 150 + math.sin(now * 0.2 + r.phase) * 18, 0)
			r.part.CFrame = CFrame.lookAt(pos, pos + dirV)
		end
	end

	if WeatherRT.storm and root and now >= WeatherRT.nextBolt then
		local avg = WeatherRT.boltAvg or 8
		WeatherRT.nextBolt = now + avg * (0.6 + math.random() * 0.8)
		WeatherRT.bolt(root)
		task.delay(0.14, function()
			WeatherRT.flash = 0.8
		end)
		if WeatherRT.intensity >= 4 and math.random() < 0.5 then
			task.delay(0.35, function()
				if WeatherRT.storm and root.Parent then
					WeatherRT.bolt(root)
				end
			end)
		end
	end

	if WeatherRT.flash > 0.001 then
		WeatherRT.flash = WeatherRT.flash * math.exp(-9 * dt)
		WeatherRT.flashing = true
		pcall(function()
			Lighting.ExposureCompensation = WeatherRT.baseExp + WeatherRT.flash * 1.4
		end)
	elseif WeatherRT.flashing then
		WeatherRT.flashing = false
		pcall(function()
			Lighting.ExposureCompensation = WeatherRT.baseExp
		end)
	end
end

-- ============================================================================
-- ANTI HOOK (5 LOP): 1 Integrity | 2 Environment | 3 Runtime | 4 Server | 5 Alert
-- Co lop loc bao nham: baseline + cua so hoc + xac nhan 2 lan + cooldown
-- ============================================================================
function AntiHook.sum(str)
	local h = 5381
	for i = 1, #str do
		h = (h * 33 + string.byte(str, i)) % 4294967296
	end
	return h
end

function AntiHook.specString()
	local names = {}
	for k in pairs(SkillRT.spec) do
		names[#names + 1] = k
	end
	table.sort(names)
	local parts = {}
	for _, n in ipairs(names) do
		local sub = {}
		for pn, r in pairs(SkillRT.spec[n]) do
			sub[#sub + 1] = pn .. ":" .. r[1] .. "," .. r[2] .. "," .. r[3]
		end
		table.sort(sub)
		parts[#parts + 1] = n .. "{" .. table.concat(sub, ";") .. "}"
	end
	return table.concat(parts, "|")
end

function AntiHook.seal()
	AntiHook.tokenSum = AntiHook.sum(tostring(webAddonState.token) .. "|" .. tostring(webAddonState.username))
end

-- ---------- LOP 5: ALERT SYSTEM (ghi nhan + popup + bao server) ----------
function AntiHook.sendAlert(event, detail)
	-- Gui -> Reality Security Render API -> Supabase.
	-- Reports are unverified client signals; the server must not auto-ban from them.
	task.spawn(function()
		local payload = {
			event = tostring(event or "unknown"):sub(1, 100),
			detail = tostring(detail or ""):sub(1, 1000),
			runId = tostring(AntiHook.runId or ""),
			addonUsername = tostring(webAddonState.username or LocalPlayer.Name):sub(1, 100),
			robloxUserId = tonumber(LocalPlayer.UserId),
		}

		local ok, result = pcall(
			httpPostJson,
			SECURITY_API_BASE .. "/api/security/report",
			payload,
			nil
		)

		if not ok or result ~= true then
			warn("[Reality Security] Report request failed:", tostring(result))
		end
	end)
end

-- ---------- SECURITY BAN SYNC ----------
-- Public status endpoint only tells this client whether the account is banned.
-- Real enforcement must also happen in the Raw Host before serving source.
function AntiHook.showBanNotice(reason, duration, expiresAt)
	if AntiHook.banned then return end
	AntiHook.banned = true

	local message = tostring(reason or "Tai khoan da bi khoa truy cap."):sub(1, 180)
	local durationText = tostring(duration or "unknown")
	local expiryText = expiresAt and tostring(expiresAt) or "Vinh vien"

	-- Stop this GUI's loops and restore local changes.
	getgenv().RealityGuiGen = (getgenv().RealityGuiGen or gen) + 1
	pcall(function()
		if getgenv().RealityCleanupFn then
			getgenv().RealityCleanupFn()
		end
	end)
	pcall(restorePlayerJoints)
	pcall(function()
		setCharacterNoclip(LocalPlayer.Character, false)
	end)
	pcall(clearDebris)
	pcall(clearMountainMarkers)
	pcall(clearPooledVisuals)

	-- Keep the ban notice separate from RealityControlGui so cleanup won't remove it.
	pcall(function()
		local oldNotice = parentGui:FindFirstChild("RealityBanNotice")
		if oldNotice then oldNotice:Destroy() end

		local noticeGui = Instance.new("ScreenGui")
		noticeGui.Name = "RealityBanNotice"
		noticeGui.ResetOnSpawn = false
		noticeGui.IgnoreGuiInset = true
		noticeGui.DisplayOrder = 9999
		noticeGui.Parent = parentGui

		local shade = Instance.new("Frame")
		shade.Size = UDim2.fromScale(1, 1)
		shade.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
		shade.BackgroundTransparency = 0.12
		shade.BorderSizePixel = 0
		shade.Parent = noticeGui

		local panel = Instance.new("Frame")
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.5)
		panel.Size = UDim2.new(0.88, 0, 0, 220)
		panel.BackgroundColor3 = Color3.fromRGB(25, 28, 38)
		panel.BorderSizePixel = 0
		panel.Parent = shade
		Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(220, 75, 85)
		stroke.Thickness = 1.5
		stroke.Parent = panel

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(16, 14)
		title.Size = UDim2.new(1, -32, 0, 34)
		title.Font = Enum.Font.GothamBold
		title.Text = "REALITY ACCESS SUSPENDED"
		title.TextColor3 = Color3.fromRGB(255, 105, 115)
		title.TextSize = 19
		title.TextWrapped = true
		title.Parent = panel

		local body = Instance.new("TextLabel")
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromOffset(18, 58)
		body.Size = UDim2.new(1, -36, 0, 86)
		body.Font = Enum.Font.Gotham
		body.Text = "Ly do: " .. message
		body.TextColor3 = Color3.fromRGB(235, 238, 245)
		body.TextSize = 15
		body.TextWrapped = true
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.Parent = panel

		local meta = Instance.new("TextLabel")
		meta.BackgroundTransparency = 1
		meta.Position = UDim2.fromOffset(18, 150)
		meta.Size = UDim2.new(1, -36, 0, 46)
		meta.Font = Enum.Font.Code
		meta.Text = "Duration: " .. durationText .. "\nExpires: " .. expiryText
		meta.TextColor3 = Color3.fromRGB(175, 185, 205)
		meta.TextSize = 13
		meta.TextWrapped = true
		meta.TextYAlignment = Enum.TextYAlignment.Top
		meta.Parent = panel
	end)

	warn("[Reality Security] Access suspended: " .. message)
end

function AntiHook.checkBan()
	if AntiHook.banned then return true end

	local userId = tostring(LocalPlayer.UserId)
	local addonName = tostring(webAddonState.username or "")
	local query = "?robloxUserId=" .. HttpService:UrlEncode(userId)

	if addonName ~= "" then
		query = query .. "&addonUsername=" .. HttpService:UrlEncode(addonName)
	end

	local ok, result = httpGetJson(
		SECURITY_API_BASE .. "/api/security/check-ban" .. query,
		nil
	)

	-- Network/API errors fail open; they must not falsely lock out a player.
	if not ok or typeof(result) ~= "table" or result.success ~= true then
		return false
	end

	if result.banned == true then
		AntiHook.showBanNotice(
			"Tai khoan Roblox hoac add-on cua ban dang co lenh ban.",
			"Active",
			nil
		)
		return true
	end

	return false
end

function AntiHook.report(event, detail)
	local now = os.clock()
	if now - (AntiHook.lastReport[event] or -999) < AntiHook.cfg.cooldown then return end
	AntiHook.lastReport[event] = now
	table.insert(AntiHook.events, { t = os.time(), event = event, detail = tostring(detail or "") })
	if #AntiHook.events > 50 then
		table.remove(AntiHook.events, 1)
	end
	if AntiHook.show then
		AntiHook.show(event)
	else
		AntiHook.pendingEvent = event
	end
	AntiHook.sendAlert(event, detail)
end

-- ---------- LOC BAO NHAM: chi bao khi bat thuong lien tiep ----------
function AntiHook.confirm(key, bad)
	if not bad then
		AntiHook.streak[key] = 0
		return false
	end
	AntiHook.streak[key] = (AntiHook.streak[key] or 0) + 1
	return AntiHook.streak[key] >= AntiHook.cfg.confirm
end

function AntiHook.learning()
	return os.clock() < AntiHook.learnUntil
end

-- ---------- LOP 2: ENVIRONMENT CHECK ----------
AntiHook.envList = {
	{ "JSONEncode", function() return HttpService.JSONEncode end },
	{ "JSONDecode", function() return HttpService.JSONDecode end },
	{ "HttpGet", function() return game.HttpGet end },
	{ "request", function() return request end },
	{ "http_request", function() return http_request end },
	{ "syn.request", function() return syn and syn.request end },
	{ "setclipboard", function() return setclipboard end },
	{ "queue_on_teleport", function() return queue_on_teleport end },
	{ "Instance.new", function() return Instance.new end },
	{ "task.spawn", function() return task.spawn end },
	{ "pcall", function() return pcall end },
	{ "__namecall", function() local mt = getrawmetatable and getrawmetatable(game); return mt and rawget(mt, "__namecall") end },
	{ "__index", function() local mt = getrawmetatable and getrawmetatable(game); return mt and rawget(mt, "__index") end },
	{ "__newindex", function() local mt = getrawmetatable and getrawmetatable(game); return mt and rawget(mt, "__newindex") end },
}

function AntiHook.captureEnv()
	AntiHook.env = {}
	for _, r in ipairs(AntiHook.envList) do
		local ok, f = pcall(r[2])
		if ok and typeof(f) == "function" then
			local c, h = nil, nil
			if typeof(iscclosure) == "function" then
				pcall(function() c = iscclosure(f) end)
			end
			if typeof(isfunctionhooked) == "function" then
				pcall(function() h = isfunctionhooked(f) end)
			end
			local ok2, f2 = pcall(r[2])
			local stable = ok2 and rawequal(f, f2)
			table.insert(AntiHook.env, { name = r[1], get = r[2], fn = f, c = c, hooked = h, stable = stable })
		end
	end
end

function AntiHook.checkEnv()
	local why
	for _, r in ipairs(AntiHook.env) do
		local ok, cur = pcall(r.get)
		if ok and cur ~= nil then
			if r.stable and not rawequal(cur, r.fn) then
				why = r.name .. " replaced"
			elseif typeof(iscclosure) == "function" and r.c == true then
				local okc, nowC = pcall(iscclosure, cur)
				if okc and nowC == false then
					why = r.name .. " now lua-closure"
				end
			end
			if not why and typeof(isfunctionhooked) == "function" and r.hooked ~= true then
				local okh, h = pcall(isfunctionhooked, cur)
				if okh and h == true then
					why = r.name .. " hooked"
				end
			end
		end
		if why then break end
	end
	if why and AntiHook.learning() then
		-- hook cua game/executor luc moi vao: hoc lai baseline, khong bao
		AntiHook.captureEnv()
		AntiHook.streak.env = 0
		return
	end
	if AntiHook.confirm("env", why ~= nil) then
		AntiHook.report("hook environment", why)
	end
end

-- ---------- LOP 1: INTEGRITY CHECK ----------
AntiHook.ownList = {
	{ "http_post", function() return httpPostJson end },
	{ "http_get", function() return httpGetJson end },
	{ "login", function() return loginAndSyncWebAddons end },
	{ "sync", function() return syncWebAddonsOnly end },
	{ "sanitize", function() return sanitizeAddonItem end },
	{ "toggle_addon", function() return toggleWebAddon end },
	{ "dash", function() return triggerPucciDash end },
	{ "slash", function() return triggerPucciSlash end },
	{ "skill", function() return SkillRT.trigger end },
	{ "noclip", function() return setCharacterNoclip end },
	{ "alert", function() return AntiHook.report end },
}

function AntiHook.captureOwn()
	AntiHook.ownBase = {}
	for _, r in ipairs(AntiHook.ownList) do
		local ok, f = pcall(r[2])
		if ok and typeof(f) == "function" then
			local c, h = nil, nil
			if typeof(iscclosure) == "function" then
				pcall(function() c = iscclosure(f) end)
			end
			if typeof(isfunctionhooked) == "function" then
				pcall(function() h = isfunctionhooked(f) end)
			end
			table.insert(AntiHook.ownBase, { name = r[1], get = r[2], fn = f, c = c, hooked = h })
		end
	end
end

function AntiHook.checkOwn()
	local why
	for _, r in ipairs(AntiHook.ownBase) do
		local ok, cur = pcall(r.get)
		if ok then
			if not rawequal(cur, r.fn) then
				why = r.name .. " replaced"
			elseif typeof(iscclosure) == "function" and r.c == false then
				local okc, nowC = pcall(iscclosure, cur)
				if okc and nowC == true then
					why = r.name .. " c-closure"
				end
			end
			if not why and typeof(isfunctionhooked) == "function" and r.hooked ~= true then
				local okh, h = pcall(isfunctionhooked, cur)
				if okh and h == true then
					why = r.name .. " hooked"
				end
			end
		end
		if why then break end
	end
	if AntiHook.confirm("own", why ~= nil) then
		AntiHook.report("hook local", why)
	end

	local cWhy
	if AntiHook.sum(ADDON_API_BASE) ~= AntiHook.apiSum then
		cWhy = "api base changed"
	elseif AntiHook.sum(AntiHook.specString() .. tostring(UNIVERSE_RESET_THRESHOLD)) ~= AntiHook.specSum then
		cWhy = "constants changed"
	end
	if AntiHook.confirm("const", cWhy ~= nil) then
		AntiHook.report("integrity failure", cWhy)
	end
end

-- ---------- LOP 3: RUNTIME MONITOR ----------
function AntiHook.checkRuntime()
	local why
	if getmetatable(state) ~= nil or getmetatable(webAddonState) ~= nil or getmetatable(SkillRT) ~= nil or getmetatable(WeatherRT) ~= nil then
		why = "metatable on state"
	end
	local r = state.mihCurrentRate
	if not why and (typeof(r) ~= "number" or r ~= r or r == math.huge or r == -math.huge) then
		why = "state corrupted"
	end
	if not why and AntiHook.tokenSum and AntiHook.sum(tostring(webAddonState.token) .. "|" .. tostring(webAddonState.username)) ~= AntiHook.tokenSum then
		why = "session modified"
	end
	if not why then
		for name, c in pairs(AntiHook.conns) do
			if typeof(c) == "RBXScriptConnection" and not c.Connected then
				why = "loop " .. name .. " disconnected"
				break
			end
		end
	end
	if AntiHook.confirm("rt", why ~= nil) then
		AntiHook.report("runtime tampering", why)
	end
end

-- ---------- LOP 4: SERVER VALIDATION ----------
function AntiHook.verify()
	if webAddonState.token == "" then return end
	local ok, res = httpPostJson(ADDON_API_BASE .. "/api/session/verify", {
		runId = AntiHook.runId,
		challenge = AntiHook.challenge,
		alerts = #AntiHook.events,
	}, webAddonState.token)
	if ok and typeof(res) == "table" then
		if res.ok == true then
			AntiHook.challenge = tostring(res.challenge or "")
			AntiHook.streak.srv = 0
		elseif res.reason == "bad_challenge" then
			AntiHook.challenge = tostring(res.challenge or "")
			if AntiHook.confirm("srv", true) then
				AntiHook.report("integrity failure", "server challenge mismatch")
			end
		end
	end
end

-- ---------- EXECUTE LOG (gui start -> Reality Security) ----------
-- Log chi ghi nhan thong tin phien do client gui len; server danh dau client_unverified.
function AntiHook.logExecution()
	if AntiHook.executeLogSent then return end
	AntiHook.executeLogSent = true

	task.spawn(function()
		local payload = {
			runId = tostring(AntiHook.runId or ""),
			robloxUserId = tostring(LocalPlayer.UserId),
			robloxUsername = tostring(LocalPlayer.Name),
			addonUsername = tostring(webAddonState.username or ""),
			addonId = tostring(webAddonState.activeAddonId or ""),
			placeId = tostring(game.PlaceId),
		}

		local ok, result = pcall(
			httpPostJson,
			SECURITY_API_BASE .. "/api/security/execute",
			payload,
			nil
		)

		if not ok or typeof(result) ~= "table" or result.success ~= true then
			warn("[Reality Security] Execute log failed:", tostring(result))
		end
	end)
end

function AntiHook.start()
	AntiHook.runId = HttpService:GenerateGUID(false)
	AntiHook.logExecution()
	AntiHook.captureEnv()
	AntiHook.captureOwn()
	AntiHook.apiSum = AntiHook.sum(ADDON_API_BASE)
	AntiHook.specSum = AntiHook.sum(AntiHook.specString() .. tostring(UNIVERSE_RESET_THRESHOLD))
	AntiHook.seal()
	AntiHook.learnUntil = os.clock() + AntiHook.cfg.grace
	pcall(function()
		LocalPlayer.CharacterAdded:Connect(function()
			AntiHook.learnUntil = math.max(AntiHook.learnUntil, os.clock() + 8)
		end)
	end)
	getgenv().RealityAntiHookLog = AntiHook.events
	task.spawn(function()
		local lastVerify = os.clock() - 40
		while getgenv().RealityGuiGen == gen do
			task.wait(2)
			pcall(AntiHook.checkOwn)
			pcall(AntiHook.checkEnv)
			pcall(AntiHook.checkRuntime)
			if os.clock() - lastVerify >= 45 then
				lastVerify = os.clock()
				pcall(AntiHook.verify)
			end
		end
	end)

	-- First check after the GUI has time to finish initializing, then every 30s.
	task.spawn(function()
		task.wait(5)
		while getgenv().RealityGuiGen == gen and not AntiHook.banned do
			local ok, banned = pcall(AntiHook.checkBan)
			if ok and banned then break end
			task.wait(30)
		end
	end)
end

AntiHook.start()

function CharFX.clear()
	for _, o in ipairs(CharFX.objs) do
		pcall(function() o:Destroy() end)
	end
	table.clear(CharFX.objs)
	table.clear(CharFX.trails)
	CharFX.emitter = nil
	CharFX.light = nil
	CharFX.key = nil
	CharFX.char = nil
	CharFX.root = nil
end

function CharFX.build(char, root, key, c1, c2)
	CharFX.clear()
	CharFX.char = char
	CharFX.root = root
	CharFX.key = key

	local function track(o)
		table.insert(CharFX.objs, o)
		return o
	end

	local names = { "RightHand", "LeftHand", "RightFoot", "LeftFoot" }
	local alt = { "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
	for i = 1, 4 do
		local part = char:FindFirstChild(names[i]) or char:FindFirstChild(alt[i])
		if part and part:IsA("BasePart") then
			local a0 = track(Instance.new("Attachment"))
			a0.Position = Vector3.new(0, 0.45, 0)
			a0.Parent = part
			local a1 = track(Instance.new("Attachment"))
			a1.Position = Vector3.new(0, -0.45, 0)
			a1.Parent = part
			local tr = track(Instance.new("Trail"))
			tr.Attachment0 = a0
			tr.Attachment1 = a1
			tr.Lifetime = 0.32
			tr.MinLength = 0.05
			tr.FaceCamera = true
			tr.LightEmission = 1
			tr.Color = ColorSequence.new(c1, c2)
			tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
			tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
			tr.Enabled = false
			tr.Parent = part
			table.insert(CharFX.trails, tr)
		end
	end

	local em = track(Instance.new("ParticleEmitter"))
	em.Rate = 0
	em.Lifetime = NumberRange.new(0.5, 0.95)
	em.Speed = NumberRange.new(2, 7)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Drag = 2
	em.LightEmission = 1
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) })
	em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	em.Color = ColorSequence.new(c1, c2)
	em.Parent = root
	CharFX.emitter = em

	local pl = track(Instance.new("PointLight"))
	pl.Color = c1
	pl.Range = 12
	pl.Brightness = 1.2
	pl.Shadows = false
	pl.Parent = root
	CharFX.light = pl

	pcall(function()
		local hl = track(Instance.new("Highlight"))
		hl.Adornee = char
		hl.FillColor = c2
		hl.FillTransparency = 0.9
		hl.OutlineColor = c1
		hl.OutlineTransparency = 0.4
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = char
	end)
end

function CharFX.update(char, root, hum, speedFactor, active, key, c1, c2)
	if not active or not char or not root or not hum or hum.Health <= 0 then
		if CharFX.key then
			CharFX.clear()
		end
		return
	end
	if CharFX.key ~= key or CharFX.char ~= char or CharFX.root ~= root then
		CharFX.build(char, root, key, c1, c2)
	end
	local v = root.AssemblyLinearVelocity
	local horiz = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = horiz > 8 or pucciDashActive
	for _, tr in ipairs(CharFX.trails) do
		tr.Enabled = moving
		tr.Lifetime = 0.28 + math.clamp(speedFactor, 0, 1.5) * 0.25
	end
	if CharFX.emitter then
		CharFX.emitter.Rate = math.clamp(8 + speedFactor * 90 + (universeResetActive and 80 or 0), 8, 180)
	end
	if CharFX.light then
		CharFX.light.Brightness = math.clamp(0.8 + speedFactor * 2.2, 0.8, 3.4)
		CharFX.light.Range = 10 + math.clamp(speedFactor, 0, 1.5) * 10
	end
end

applyVisuals(state.gfxMode, state.timeMode, false)

AntiHook.conns.hb = RunService.Heartbeat:Connect(function(dt)
	if getgenv().RealityGuiGen ~= gen then return end
	dt = math.clamp(dt, 1 / 240, 0.05)
	stepShockwaves(dt)
	stepAfterimages(dt)
	stepDustPuffs(dt)
	stepSlashArcs(dt)

	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local activeAddon = getActiveWebAddon()
	local isNaoya = (not activeAddon and state.characterStyle == "Naoya") or (activeAddon and activeAddon.frameStep24)

	if universeWhiteoutActive then
		universeWhiteoutTimer -= dt
		if universeWhiteoutFrame then
			universeWhiteoutFrame.Visible = true
			local alpha = math.clamp(universeWhiteoutTimer / 1.2, 0, 1)
			universeWhiteoutFrame.BackgroundTransparency = 1 - (alpha ^ 0.65)
		end
		if universeWhiteoutTimer <= 0 then
			universeWhiteoutActive = false
			universeWhiteoutTimer = 0
			if universeWhiteoutFrame then
				universeWhiteoutFrame.BackgroundTransparency = 1
				universeWhiteoutFrame.Visible = false
			end
		end
	end

	if pucciDashActive then
		pucciDashTimer -= dt
		if pucciDashTimer <= 0 or not root or not hum or hum.Health <= 0 then
			pucciDashActive = false
			pucciDashTimer = 0
		end
	end

	local naoyaMovingNow = (not activeAddon and state.characterStyle == "Naoya") and (
		state.mountainRunActive
		or (state.mihEnabled and hum and hum.MoveDirection.Magnitude > 0.05)
	)

	if not activeAddon and state.characterStyle == "Naoya" and naoyaMovingNow and not naoyaWasMoving then
		state.mihCurrentRate = state.mihBaseRate
		naoyaFrameAccum = 0
		naoyaTickCount = 0
		naoyaStepWalkSpeed = 16
		naoyaSlideVel = Vector3.zero
		naoyaSlideInitialSpeed = 0
	end

	if not activeAddon and state.characterStyle == "Naoya" and not naoyaMovingNow and naoyaWasMoving and root then
		local slideDir = Vector3.zero
		if naoyaStepVel.Magnitude > 1 then
			slideDir = naoyaStepVel.Unit
		elseif root.AssemblyLinearVelocity.Magnitude > 2 then
			local hv = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
			if hv.Magnitude > 0.5 then slideDir = hv.Unit end
		end
		local slideSpd = math.clamp(36 + getAccelSpeedBonus(state.mihCurrentRate) * 0.72, 36, 165)
		if slideDir.Magnitude > 0.05 then
			naoyaSlideVel = slideDir * slideSpd
			naoyaSlideInitialSpeed = slideSpd
		end
		state.mihCurrentRate = 0
		naoyaStepVel = Vector3.zero
		naoyaStepWalkSpeed = 16
		if hum then
			hum.WalkSpeed = 16
		end
	end

	if not activeAddon and state.characterStyle == "Naoya" then
		naoyaWasMoving = naoyaMovingNow
	else
		naoyaWasMoving = false
		naoyaSlideVel = Vector3.zero
		naoyaSlideInitialSpeed = 0
	end

	if not activeAddon and state.characterStyle == "Naoya" then
		if state.mountainRunActive or state.mihEnabled then
			if state.mihCurrentRate < state.mihBaseRate then
				state.mihCurrentRate = state.mihBaseRate
			end
			local naoyaEase = math.clamp(0.45 + (state.mihCurrentRate / 180) * 1.15, 0.45, 1.6)
			state.mihCurrentRate = state.mihCurrentRate + (state.mihAccel * naoyaEase * dt)
		else
			state.mihCurrentRate = 0
		end
	elseif activeAddon then
		if state.mihEnabled then
			if state.mihCurrentRate < state.mihBaseRate then
				state.mihCurrentRate = state.mihBaseRate
			end
			state.mihCurrentRate = state.mihCurrentRate + (state.mihAccel * activeAddon.accelMult * dt)
		elseif state.mihCurrentRate > 0 then
			state.mihCurrentRate = math.max(0, state.mihCurrentRate - (math.max(25, state.mihCurrentRate * 0.7) * dt))
		end
	else
		if universeResetActive then
			state.mihCurrentRate = math.max(state.mihCurrentRate, UNIVERSE_RESET_THRESHOLD)
		elseif state.mihEnabled then
			if state.mihCurrentRate < state.mihBaseRate then
				state.mihCurrentRate = state.mihBaseRate
			end
			local scaleMult = state.mihCurrentRate >= 5000 and math.clamp(state.mihCurrentRate * 0.45, state.mihAccel, 45000) or state.mihAccel
			state.mihCurrentRate = state.mihCurrentRate + (scaleMult * dt)
			if state.mihCurrentRate >= UNIVERSE_RESET_THRESHOLD then
				state.mihCurrentRate = UNIVERSE_RESET_THRESHOLD
				beginUniverseResetSequence()
			end
		elseif state.mihCurrentRate > 0 then
			state.mihCurrentRate = math.max(0, state.mihCurrentRate - (math.max(25, state.mihCurrentRate * 0.7) * dt))
		end
	end

	if not activeAddon and state.characterStyle == "Pucci" and universeResetActive then
		if not state.mihEnabled then
			universeResetActive = false
			universeResetElapsed = 0
		else
			universeResetElapsed += dt
			universeResetWaveTimer += dt
			if universeResetWaveTimer >= 0.45 then
				universeResetWaveTimer = 0
				if root then
					local prog = math.clamp(universeResetElapsed / UNIVERSE_RESET_DURATION, 0, 1)
					spawnShockwaveLine(root.Position, root.CFrame.LookVector, 1.4 + prog, 16 + prog * 18)
				end
			end
			if universeResetElapsed >= UNIVERSE_RESET_DURATION then
				executeServerHopReset()
			end
		end
	end

	local streakActive = (state.mihCurrentRate >= 100) or universeResetActive
	local speedBonus = getAccelSpeedBonus(state.mihCurrentRate)
	local speedFactor = math.clamp(speedBonus / 140, 0, 1.8)
	currentShatterRadius = getDynamicSphereRadius(speedBonus)

	if char then
		if pucciDashActive or speedBonus >= 22 or state.mountainRunActive or universeResetActive or (not activeAddon and state.characterStyle == "Naoya" and naoyaSlideVel.Magnitude > 14) then
			setCharacterNoclip(char, true)
		else
			setCharacterNoclip(char, false)
		end
	end

	local naoyaSlidingNow = false
	if not activeAddon and state.characterStyle == "Naoya" and naoyaSlideVel.Magnitude > 0.4 and root then
		local slideDecay = math.exp(-4.3 * dt)
		naoyaSlideVel = naoyaSlideVel * slideDecay
		if naoyaSlideVel.Magnitude < 0.8 then
			naoyaSlideVel = Vector3.zero
			naoyaSlideInitialSpeed = 0
		else
			naoyaSlidingNow = true
			local curV = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(naoyaSlideVel.X, curV.Y, naoyaSlideVel.Z)
			local slideRatio = math.clamp(naoyaSlideVel.Magnitude / math.max(40, naoyaSlideInitialSpeed), 0.1, 1.0)
			mountainDustTimer += dt
			if mountainDustTimer >= 0.055 then
				mountainDustTimer = 0
				spawnDustPile(root.Position - Vector3.new(0, 2.2, 0), Color3.fromRGB(212, 204, 194), -naoyaSlideVel.Unit, 0.55 + slideRatio * 0.65, 4)
				if slideRatio > 0.35 then
					spawnAfterimage(char, slideRatio * 0.75, Color3.fromRGB(165, 200, 255))
				end
			end
			if naoyaSlideVel.Magnitude > 18 then
				sphereScanTimer += dt
				if sphereScanTimer >= 0.05 then
					sphereScanTimer = 0
					shatterAndPushInSphere(root, char, naoyaSlideVel.Unit, math.max(28, naoyaSlideVel.Magnitude * 0.45), 11)
				end
			end
		end
	end

	if hum and hum.Health > 0 then
		local baseWalk = activeAddon and activeAddon.walkBase or ((state.characterStyle == "Naoya") and 16 or 15)
		local baseJump = activeAddon and activeAddon.jumpBase or 45
		local targetWs = baseWalk + speedBonus + ((os.clock() < SkillRT.speedUntil) and SkillRT.speedExtra or 0)
		hum.JumpPower = baseJump + math.clamp(speedBonus * 0.16, 0, 28)

		if pucciDashActive and root then
			local dashSpeed = math.clamp(155 + speedBonus * 1.45, 155, 355)
			local curV = root.AssemblyLinearVelocity
			pcall(function()
				root.CFrame = CFrame.lookAt(root.Position, root.Position + pucciDashDir)
				root.AssemblyLinearVelocity = Vector3.new(pucciDashDir.X * dashSpeed, math.max(curV.Y, -4), pucciDashDir.Z * dashSpeed)
			end)
			pucciDashTrailTimer += dt
			if pucciDashTrailTimer >= 0.028 then
				pucciDashTrailTimer = 0
				spawnAfterimage(char, 1.0, activeAddon and activeAddon.afterimageColor or Color3.fromRGB(165, 215, 255))
				spawnShockwaveLine(root.Position, pucciDashDir, 1.55, nil, activeAddon and activeAddon.waveColor or nil)
			end
			shatterAndPushInSphere(root, char, pucciDashDir, math.max(60, speedBonus), math.max(14, currentShatterRadius))
		elseif not activeAddon and state.characterStyle == "Naoya" and state.mountainRunActive and root then
			local rx, rz = getPitchRadii()
			if not mountainAnchor then
				mountainAngle = 0
				mountainAnchor = root.Position - Vector3.new(rx, 0, 0)
				buildMountainMarkers(mountainAnchor)
			end

			local linearSpeed = math.clamp(75 + speedBonus * 1.45, 75, 290)
			local avgRadius = (rx + rz) * 0.5
			local angularVel = linearSpeed / math.max(25, avgRadius)
			mountainAngle += angularVel * dt

			local tangent = getPitchTangent(mountainAngle)
			local crestWave = math.sin(mountainAngle * 4) * (4.5 * math.clamp(state.pitchScale, 0.5, 1.6))
			local targetPos = getPitchPoint(mountainAnchor, mountainAngle) + Vector3.new(0, crestWave, 0)

			pcall(function()
				root.CFrame = CFrame.lookAt(targetPos, targetPos + tangent)
				root.AssemblyLinearVelocity = tangent * linearSpeed
			end)

			naoyaFrameAccum += dt
			while naoyaFrameAccum >= naoyaFrameInterval do
				naoyaFrameAccum -= naoyaFrameInterval
				naoyaTickCount += 1
				spawnAfterimage(char, math.clamp(0.45 + speedFactor * 0.65, 0.45, 1.0))
				if naoyaTickCount % 2 == 0 then
					spawnShockwaveLine(root.Position, tangent, math.clamp(0.35 + speedFactor, 0.35, 1.7))
				end
			end

			mountainDustTimer += dt
			if mountainDustTimer >= 0.08 then
				mountainDustTimer = 0
				spawnDustPile(root.Position - Vector3.new(0, 2.2, 0), Color3.fromRGB(185, 175, 165), -tangent, 1.0, 5)
			end

			sphereScanTimer += dt
			if sphereScanTimer >= 0.05 then
				sphereScanTimer = 0
				shatterAndPushInSphere(root, char, tangent, math.max(speedBonus, 45), currentShatterRadius)
			end
		elseif isNaoya and state.mihCurrentRate > 0.001 then
			naoyaFrameAccum += dt
			local triggeredFrame = false
			while naoyaFrameAccum >= naoyaFrameInterval do
				naoyaFrameAccum -= naoyaFrameInterval
				naoyaTickCount += 1
				triggeredFrame = true
			end

			if triggeredFrame then
				naoyaStepWalkSpeed = targetWs
				if math.abs(hum.WalkSpeed - naoyaStepWalkSpeed) > 0.1 then
					hum.WalkSpeed = naoyaStepWalkSpeed
				end

				if root and hum.MoveDirection.Magnitude > 0.05 then
					local extremeBoost = math.clamp(speedBonus * 0.95, 0, 210)
					local dirUnit = hum.MoveDirection.Unit
					local mod3 = naoyaTickCount % 3
					local frameMult = (mod3 == 1) and 1.38 or ((mod3 == 2) and 1.05 or 0.72)
					naoyaStepVel = dirUnit * ((naoyaStepWalkSpeed + extremeBoost) * frameMult)

					if speedBonus > 14 and mod3 == 1 then
						pcall(function()
							root.CFrame = root.CFrame + (dirUnit * math.clamp(speedFactor * 0.65, 0.25, 1.35))
						end)
					end

					if speedBonus > 8 then
						spawnAfterimage(char, math.clamp(speedFactor, 0.25, 1.0), activeAddon and activeAddon.afterimageColor or nil)
					end
					if speedBonus > 10 and (naoyaTickCount % 2 == 0) then
						spawnShockwaveLine(root.Position, dirUnit, math.clamp(speedFactor, 0.15, 1.6), nil, activeAddon and activeAddon.waveColor or nil)
					end
				else
					naoyaStepVel = Vector3.zero
				end
			end

			if root and hum.MoveDirection.Magnitude > 0.05 and naoyaStepVel.Magnitude > 0.1 then
				local currentVel = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(naoyaStepVel.X, currentVel.Y, naoyaStepVel.Z)

				sphereScanTimer += dt
				if sphereScanTimer >= 0.05 then
					sphereScanTimer = 0
					shatterAndPushInSphere(root, char, naoyaStepVel.Unit, speedBonus, currentShatterRadius)
				end
			end
		else
			if math.abs(hum.WalkSpeed - targetWs) > 0.25 or state.mihCurrentRate > 0 or activeAddon then
				hum.WalkSpeed = targetWs
			end

			if root and state.mihCurrentRate > 2 and hum.MoveDirection.Magnitude > 0.05 then
				local dashBoost = math.clamp(speedBonus * 0.65, 0, 120)
				local currentVel = root.AssemblyLinearVelocity
				local desiredHoriz = hum.MoveDirection.Unit * (hum.WalkSpeed + dashBoost)
				root.AssemblyLinearVelocity = Vector3.new(desiredHoriz.X, currentVel.Y, desiredHoriz.Z)

				if speedBonus > 14 then
					shockwaveTimer += dt
					local waveInterval = math.clamp(0.085 - speedFactor * 0.05, 0.025, 0.085)
					if shockwaveTimer >= waveInterval then
						shockwaveTimer = 0
						spawnShockwaveLine(root.Position, desiredHoriz.Unit, math.clamp(speedFactor, 0.1, 1.4), nil, activeAddon and activeAddon.waveColor or nil)
					end
				end

				sphereScanTimer += dt
				if sphereScanTimer >= 0.05 then
					sphereScanTimer = 0
					shatterAndPushInSphere(root, char, desiredHoriz.Unit, speedBonus, currentShatterRadius)
				end

				if speedBonus > 18 then
					afterimageTimer += dt
					local spawnInterval = math.clamp(0.045 - speedFactor * 0.03, 0.012, 0.045)
					if afterimageTimer >= spawnInterval then
						afterimageTimer = 0
						spawnAfterimage(char, math.clamp(speedFactor, 0.15, 1.0), activeAddon and activeAddon.afterimageColor or nil)
					end
				end
			end
		end
	end

	-- TRUOT QUAN TINH cho moi nhan vat (Pucci va add-on): chay nhanh roi dung se truot them mot doan
	do
		local naoyaOwn = (not activeAddon and state.characterStyle == "Naoya")
		if naoyaOwn or not hum or not root or hum.Health <= 0 then
			SlideRT.active = false
			SlideRT.vel = Vector3.zero
			SlideRT.lastSpd = 0
		else
			local nowT = os.clock()
			local sv = root.AssemblyLinearVelocity
			local shv = Vector3.new(sv.X, 0, sv.Z)
			local sspd = shv.Magnitude
			local sInput = hum.MoveDirection.Magnitude > 0.05 or pucciDashActive or state.mountainRunActive
			local sGrounded = hum.FloorMaterial ~= Enum.Material.Air

			if sInput then
				SlideRT.active = false
				SlideRT.vel = Vector3.zero
				if sGrounded and sspd > 5 then
					SlideRT.lastSpd = sspd
					SlideRT.lastDir = shv.Unit
					SlideRT.lastT = nowT
				end
			elseif not SlideRT.active and sGrounded and SlideRT.lastSpd >= 38 and (nowT - SlideRT.lastT) < 0.3 then
				local slideSpd = math.clamp(SlideRT.lastSpd * 0.9, 30, 190)
				SlideRT.vel = SlideRT.lastDir * slideSpd
				SlideRT.init = slideSpd
				SlideRT.active = true
				SlideRT.airT = 0
				SlideRT.lastSpd = 0
			end

			if SlideRT.active then
				SlideRT.vel = SlideRT.vel * math.exp(-3.2 * dt)
				if sGrounded then
					SlideRT.airT = 0
				else
					SlideRT.airT += dt
				end
				if SlideRT.vel.Magnitude < 3 or SlideRT.airT > 0.12 then
					SlideRT.active = false
					SlideRT.vel = Vector3.zero
				else
					root.AssemblyLinearVelocity = Vector3.new(SlideRT.vel.X, sv.Y, SlideRT.vel.Z)
					local slideRatio2 = math.clamp(SlideRT.vel.Magnitude / math.max(40, SlideRT.init), 0.1, 1)
					SlideRT.dust += dt
					if SlideRT.dust >= 0.055 then
						SlideRT.dust = 0
						spawnDustPile(root.Position - Vector3.new(0, 2.4, 0), Color3.fromRGB(212, 204, 194), -SlideRT.vel.Unit, 0.5 + slideRatio2 * 0.6, 3)
						if slideRatio2 > 0.4 then
							spawnAfterimage(char, slideRatio2 * 0.7)
						end
					end
				end
			end
		end
		if SlideRT.active then
			naoyaSlidingNow = true
		end
	end

	updateCharacterAnimation(dt, char, hum, root, speedFactor, hum and (hum.FloorMaterial == Enum.Material.Air) or false, naoyaSlidingNow)

	do
		local fxActive = state.mihCurrentRate > 0.001 or pucciDashActive or state.mihEnabled or universeResetActive or state.mountainRunActive or activeAddon ~= nil
		local fxKey, fc1, fc2
		if activeAddon then
			fxKey = "addon:" .. activeAddon.id
			fc1, fc2 = activeAddon.accentColor, activeAddon.waveColor
		elseif state.characterStyle == "Naoya" then
			fxKey = "naoya"
			fc1, fc2 = Color3.fromRGB(190, 150, 255), Color3.fromRGB(110, 170, 255)
		else
			fxKey = "pucci"
			fc1, fc2 = Color3.fromRGB(255, 236, 170), Color3.fromRGB(130, 185, 255)
		end
		CharFX.update(char, root, hum, speedFactor, fxActive, fxKey, fc1, fc2)
	end

	WeatherRT.step(dt, root)

	if state.mihCurrentRate > 0.001 or pucciDashActive or state.mihEnabled or universeResetActive or activeAddon then
		local visualRate = math.max(state.mihCurrentRate, pucciDashActive and 120 or 0, activeAddon and 15 or 0)
		local resetRateMult = universeResetActive and (1 + (universeResetElapsed / UNIVERSE_RESET_DURATION) * 2.5) or 1
		mihPhase += dt * math.clamp(2.0 + math.log10(1 + visualRate) * 8, 2.0, 24) * resetRateMult
		standHoverPhase += dt * (1.4 + speedFactor * 2.5) * resetRateMult
		if not isNaoya and not activeAddon and state.mihCurrentRate > 0.001 then
			local clockSpeed = universeResetActive and (180 + (universeResetElapsed / UNIVERSE_RESET_DURATION) * 420) or math.min(state.mihCurrentRate, 240)
			Lighting.ClockTime = (Lighting.ClockTime + dt * clockSpeed) % 24
		end

		local bloom = Lighting:FindFirstChild("Reality_Bloom")
		if not bloom then
			bloom = Instance.new("BloomEffect")
			bloom.Name = "Reality_Bloom"
			bloom.Parent = Lighting
		end

		local sun = Lighting:FindFirstChild("Reality_Sun")
		if not sun and state.gfxMode ~= "FPS" then
			sun = Instance.new("SunRaysEffect")
			sun.Name = "Reality_Sun"
			sun.Parent = Lighting
		end

		if universeResetActive and not activeAddon then
			local prog = math.clamp(universeResetElapsed / UNIVERSE_RESET_DURATION, 0, 1)
			local pulse = (math.sin(mihPhase * 3.5) + 1) * 0.5
			Lighting.Brightness = 2.4 + prog * 2.6 + pulse * 1.1
			Lighting.ExposureCompensation = 0.25 + prog * 0.65 + pulse * 0.25
			pcall(function()
				bloom.Intensity = 0.8 + prog * 0.85 + pulse * 0.35
				bloom.Size = 36 + prog * 20
				bloom.Threshold = 0.72
			end)
			if sun then
				pcall(function()
					sun.Intensity = 0.35 + prog * 0.45
					sun.Spread = 0.96
				end)
			end
			Lighting.ColorShift_Top = Color3.fromRGB(220, 235, 255):Lerp(Color3.fromRGB(255, 248, 235), prog)
			Lighting.OutdoorAmbient = Color3.fromRGB(160, 180, 220):Lerp(Color3.fromRGB(235, 240, 255), prog)
		elseif streakActive or pucciDashActive then
			local over100 = math.clamp((visualRate - 100) / 150, 0, 1)
			local sweepWave = (math.sin(mihPhase * 2.2) + 1) * 0.5
			Lighting.Brightness = 1.95 + sweepWave * (1.15 + over100 * 0.65)
			Lighting.ExposureCompensation = 0.18 + sweepWave * 0.22

			pcall(function()
				bloom.Intensity = 0.72 + sweepWave * 0.42
				bloom.Size = 32 + over100 * 12
				bloom.Threshold = 0.85
			end)

			if sun then
				pcall(function()
					sun.Intensity = 0.28 + sweepWave * 0.2
					sun.Spread = 0.94
				end)
			end

			local dayNightMix = (math.sin(mihPhase * 1.4) + 1) * 0.5
			if activeAddon then
				Lighting.ColorShift_Top = activeAddon.accentColor:Lerp(Color3.fromRGB(240, 245, 255), dayNightMix * 0.5)
			elseif isNaoya then
				Lighting.ColorShift_Top = Color3.fromRGB(205, 175, 255):Lerp(Color3.fromRGB(165, 215, 255), dayNightMix)
				Lighting.OutdoorAmbient = Color3.fromRGB(155, 135, 205):Lerp(Color3.fromRGB(115, 145, 210), dayNightMix)
			else
				Lighting.ColorShift_Top = Color3.fromRGB(255, 222, 170):Lerp(Color3.fromRGB(145, 190, 255), dayNightMix)
				Lighting.OutdoorAmbient = Color3.fromRGB(205, 180, 140):Lerp(Color3.fromRGB(95, 125, 195), dayNightMix)
			end
		end

		if root then
			ensureMihRing(root)
			if mihRingPart and mihRingPart.Parent then
				mihRingAngle += dt * (6 + speedFactor * 30) * resetRateMult
				local radius = 4.5 + speedFactor * 2.0 + (universeResetActive and 3.5 or 0)
				pcall(function()
					mihRingPart.Size = Vector3.new(0.06, radius, radius)
					mihRingPart.Transparency = math.clamp(0.7 - speedFactor * 0.35, 0.25, 0.72)
					mihRingPart.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.2, 0))
						* CFrame.Angles(0, mihRingAngle, math.rad(90))
				end)
			end

			if activeAddon or state.characterStyle ~= "Pucci" or not state.mihEnabled then
				destroyStand()
			else
				ensureStand(root)
				updateStandParts(dt, root, char, speedFactor, standHoverPhase)
			end
		end

		if statusLbl then
			local curSpd = root and math.floor(Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude) or 0
			if activeAddon then
				statusLbl.Text = string.format("ADDON: %s | %d chieu | %d st/s", activeAddon.label, activeAddon.skills and #activeAddon.skills or 0, curSpd)
			elseif universeHopInProgress then
				statusLbl.Text = string.format("HOP SANG VU TRU #%d...", state.universeIndex)
			elseif universeResetActive then
				local rem = math.max(0, UNIVERSE_RESET_DURATION - universeResetElapsed)
				statusLbl.Text = string.format("RESET VU TRU: %.1fs / 45s (100k/s)", rem)
			elseif state.characterStyle == "Naoya" then
				statusLbl.Text = string.format("NAOYA %s | %d st/s | R%.0f", state.mountainRunActive and "LOOP" or "24FPS", curSpd, currentShatterRadius)
			elseif pucciDashActive then
				statusLbl.Text = string.format("PUCCI DASH x%d | %d st/s", pucciDashChainCount, curSpd)
			else
				statusLbl.Text = string.format("PUCCI %.0f/s | %d st/s | R%.0f", state.mihCurrentRate, curSpd, currentShatterRadius)
			end
		end
	else
		if not isNaoya and not activeAddon then
			setCharacterNoclip(char, false)
			currentShatterRadius = 10.0
			clearMihRing()
			destroyStand()
			guardTimer += dt
			if guardTimer >= 0.6 then
				guardTimer = 0
				local modeTable = GFX_PRESETS[state.gfxMode] or GFX_PRESETS.Cinematic
				local p = modeTable[state.timeMode] or modeTable.Chieu
				pcall(function()
					local wantClock = WeatherRT.clock or p.clock
					if math.abs(Lighting.ClockTime - wantClock) > 0.05 then
						Lighting.ClockTime = wantClock
					end
					if Lighting:FindFirstChild("Reality_CC") == nil and p.cc then
						applyVisuals(state.gfxMode, state.timeMode, true)
					end
				end)
			end
		else
			clearMihRing()
			destroyStand()
		end
		if statusLbl then
			if activeAddon then
				statusLbl.Text = string.format("ADDON: %s | %d chieu (San sang)", activeAddon.label, activeAddon.skills and #activeAddon.skills or 0)
			elseif state.characterStyle == "Naoya" and naoyaSlideVel.Magnitude > 0.5 then
				statusLbl.Text = string.format("NAOYA TRUOT %.0f -> 0 st/s", naoyaSlideVel.Magnitude)
			else
				local cdRem = math.max(0, pucciDashCooldownEnd - os.clock())
				if state.characterStyle == "Pucci" and cdRem > 0.05 then
					statusLbl.Text = string.format("PUCCI | Dash CD: %.1fs", cdRem)
				elseif state.characterStyle == "Pucci" and state.universeIndex > 1 then
					statusLbl.Text = string.format("PUCCI | VU TRU #%d", state.universeIndex)
				else
					statusLbl.Text = string.format("%s | Giu MIH de reset", string.upper(state.characterStyle))
				end
			end
		end
	end
end)

local smoothOffset = Vector3.zero
local smoothRoll = 0
local laggedLookDir = nil
local prevRawLook = nil
local breathPhase = 0
local stepPhase = 0
local landingDip = 0
local wasAirborne = false
local shakeSeed = 0

AntiHook.conns.rs = RunService.RenderStepped:Connect(function(dt)
	if getgenv().RealityGuiGen ~= gen then return end
	dt = math.clamp(dt, 1 / 240, 0.05)

	Camera = workspace.CurrentCamera
	if not Camera then return end

	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local head = char and char:FindFirstChild("Head")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not head or not root or hum.Health <= 0 then
		smoothOffset = Vector3.zero
		smoothRoll = 0
		laggedLookDir = nil
		prevRawLook = nil
		landingDip = 0
		wasAirborne = false
		return
	end

	local rawCF = Camera.CFrame
	local rawLook = rawCF.LookVector
	local focusPos = root.Position + Vector3.new(0, 1.5, 0)
	local camDist = (rawCF.Position - focusPos).Magnitude
	local isThirdPerson = camDist > 2.2
	local fpComfortScale = isThirdPerson and 1.0 or 0.42
	local accelFactor = math.clamp(math.log10(1 + math.max(state.mihCurrentRate, pucciDashActive and 140 or 0)) * 0.55, 0, 1.6)

	local turnSpeed = 0
	if prevRawLook then
		local dot = math.clamp(prevRawLook:Dot(rawLook), -1, 1)
		turnSpeed = math.acos(dot) / dt
	end
	prevRawLook = rawLook

	local activeRot = rawCF.Rotation
	if not isThirdPerson then
		local fastFactor = math.clamp((turnSpeed - 1.0) / 5.0, 0, 1)
		local followRate = 32 - (fastFactor * 21)
		local lookAlpha = 1 - math.exp(-followRate * dt)

		if not laggedLookDir or laggedLookDir.Magnitude < 0.001 then
			laggedLookDir = rawLook
		else
			laggedLookDir = laggedLookDir:Lerp(rawLook, lookAlpha)
			if laggedLookDir.Magnitude > 0.001 then
				laggedLookDir = laggedLookDir.Unit
			else
				laggedLookDir = rawLook
			end
		end
		activeRot = CFrame.lookAt(rawCF.Position, rawCF.Position + laggedLookDir).Rotation
	else
		laggedLookDir = rawLook
	end

	local vel = root.AssemblyLinearVelocity
	local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local isAirborne = hum.FloorMaterial == Enum.Material.Air

	if wasAirborne and not isAirborne then
		landingDip = math.clamp(math.abs(vel.Y) * 0.01, 0.05, 0.22) * fpComfortScale
	end
	wasAirborne = isAirborne
	landingDip = landingDip * math.exp(-14 * dt)

	breathPhase += dt * math.clamp(2.0 + accelFactor * 3.5, 2.0, 12.0)
	local breathScale = (1.0 + math.clamp(accelFactor * 0.6, 0, 1.0)) * fpComfortScale
	local breathOffset = Vector3.new(
		math.sin(breathPhase * 0.5) * 0.015 * breathScale,
		math.sin(breathPhase) * 0.024 * breathScale,
		0
	)

	local stepOffset = Vector3.zero
	if not isAirborne and horizSpeed > 1.2 then
		stepPhase += dt * math.clamp(horizSpeed * (0.72 + accelFactor * 0.25), 6, 24)
		stepOffset = Vector3.new(
			math.cos(stepPhase * 0.5) * 0.11 * fpComfortScale,
			-math.abs(math.sin(stepPhase)) * 0.15 * fpComfortScale,
			math.sin(stepPhase * 0.5) * 0.05 * fpComfortScale
		)
	else
		stepPhase = 0
	end

	local microShake = Vector3.zero
	if accelFactor > 0.15 or pucciDashActive or universeResetActive then
		shakeSeed += dt * 44
		local resetShake = universeResetActive and (0.015 + (universeResetElapsed / UNIVERSE_RESET_DURATION) * 0.025) or 0
		local shakeAmp = (math.clamp(((pucciDashActive and 1.1 or accelFactor) - 0.15) * 0.024, 0, 0.036) + resetShake) * fpComfortScale
		microShake = Vector3.new(
			math.sin(shakeSeed * 1.7) * shakeAmp,
			math.cos(shakeSeed * 2.3) * shakeAmp,
			0
		)
	end

	local targetOffset = Vector3.zero
	local targetRoll = 0

	if state.followHead then
		local baseHeadPos = root.CFrame * Vector3.new(0, 1.5, 0)
		local relHead = head.Position - baseHeadPos
		local headRelLocal = activeRot:VectorToObjectSpace(relHead) * fpComfortScale

		local moveLocal = activeRot:VectorToObjectSpace(hum.MoveDirection)
		targetRoll = ((-moveLocal.X * 0.05) + (headRelLocal.X * 0.035) * state.headStrength) * fpComfortScale

		local combined = (headRelLocal * 1.75 + stepOffset + breathOffset + microShake - Vector3.new(0, landingDip, 0)) * state.headStrength
		targetOffset = Vector3.new(
			math.clamp(combined.X, -1.0, 1.0),
			math.clamp(combined.Y, -1.0, 1.0),
			math.clamp(combined.Z, -1.0, 1.0)
		)
	else
		targetOffset = (breathOffset + microShake - Vector3.new(0, landingDip * 0.5, 0)) * 0.5
	end

	smoothOffset = smoothOffset:Lerp(targetOffset, 1 - math.exp(-16 * dt))
	smoothRoll = smoothRoll + (targetRoll - smoothRoll) * (1 - math.exp(-14 * dt))

	local dashFovBoost = pucciDashActive and 16 or 0
	local resetFovBoost = universeResetActive and (8 + (universeResetElapsed / UNIVERSE_RESET_DURATION) * 14) or 0
	local targetFov = math.clamp(72 + (accelFactor * 22) + dashFovBoost + resetFovBoost + math.clamp((horizSpeed - 20) * 0.35, 0, 12), 70, 118)
	Camera.FieldOfView = Camera.FieldOfView + (targetFov - Camera.FieldOfView) * (1 - math.exp(-14 * dt))

	local worldShift = activeRot:VectorToWorldSpace(smoothOffset)
	if state.viewMode == "Shoulder" and isThirdPerson then
		worldShift += activeRot.RightVector * 1.35 + Vector3.new(0, 0.75, 0)
	end

	Camera.CFrame = CFrame.new(rawCF.Position + worldShift) * activeRot * CFrame.Angles(0, 0, smoothRoll)
end)

-- ============================================================================
-- GUI (boc trong ham rieng de khong vuot gioi han 200 bien local cua Luau)
-- ============================================================================
local function buildGui()

if parentGui:FindFirstChild("RealityControlGui") then
	parentGui.RealityControlGui:Destroy()
end

local sg = Instance.new("ScreenGui")
sg.Name = "RealityControlGui"
sg.ResetOnSpawn = false
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
sg.Parent = parentGui

local vigFrames = {}
do
	local defs = {
		{ UDim2.new(1, 0, 0.2, 0), UDim2.new(0, 0, 0, 0), 90 },
		{ UDim2.new(1, 0, 0.2, 0), UDim2.new(0, 0, 0.8, 0), 270 },
		{ UDim2.new(0.14, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0 },
		{ UDim2.new(0.14, 0, 1, 0), UDim2.new(0.86, 0, 0, 0), 180 },
	}
	for _, d in ipairs(defs) do
		local f = Instance.new("Frame")
		f.Size = d[1]
		f.Position = d[2]
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.ZIndex = 0
		f.Active = false
		f.Parent = sg
		local g = Instance.new("UIGradient")
		g.Rotation = d[3]
		g.Parent = f
		table.insert(vigFrames, { frame = f, grad = g })
	end
end

GfxRT.setVignette = function(strength)
	GfxRT.vig = strength or 0
	local edgeT = 1 - math.clamp(GfxRT.vig, 0, 1) * 0.75
	for _, v in ipairs(vigFrames) do
		v.frame.Visible = GfxRT.vig > 0.01
		v.grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, edgeT), NumberSequenceKeypoint.new(1, 1) })
	end
end
GfxRT.setVignette(GfxRT.vig or 0)

local weatherOv = Instance.new("Frame")
weatherOv.Name = "WeatherOverlay"
weatherOv.Size = UDim2.fromScale(1, 1)
weatherOv.BackgroundTransparency = 1
weatherOv.BorderSizePixel = 0
weatherOv.ZIndex = 0
weatherOv.Active = false
weatherOv.Parent = sg

local fogFrame = Instance.new("Frame")
fogFrame.Name = "FogLayer"
fogFrame.Size = UDim2.fromScale(1, 1)
fogFrame.BackgroundColor3 = Color3.fromRGB(215, 220, 228)
fogFrame.BackgroundTransparency = 1
fogFrame.BorderSizePixel = 0
fogFrame.Visible = false
fogFrame.Active = false
fogFrame.Parent = weatherOv

-- chi con lop suong phu man hinh; mua/tuyet roi truc tiep trong game bang hat 3D
WeatherRT.refreshOverlay = function()
	if WeatherRT.ovKind == "fog" and WeatherRT.ovFog then
		fogFrame.Visible = true
		fogFrame.BackgroundTransparency = WeatherRT.ovFog
	else
		fogFrame.Visible = false
	end
end
WeatherRT.refreshOverlay()

universeWhiteoutFrame = Instance.new("Frame")
universeWhiteoutFrame.Name = "UniverseWhiteout"
universeWhiteoutFrame.Size = UDim2.fromScale(1, 1)
universeWhiteoutFrame.Position = UDim2.fromScale(0, 0)
universeWhiteoutFrame.BackgroundColor3 = Color3.fromRGB(248, 250, 255)
universeWhiteoutFrame.BackgroundTransparency = 1
universeWhiteoutFrame.BorderSizePixel = 0
universeWhiteoutFrame.ZIndex = 50
universeWhiteoutFrame.Visible = false
universeWhiteoutFrame.Parent = sg

local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "ToggleBtn"
toggleBtn.Size = UDim2.fromOffset(92, 34)
toggleBtn.Position = UDim2.fromOffset(14, 80)
toggleBtn.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
toggleBtn.TextColor3 = Color3.fromRGB(240, 244, 255)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 12
toggleBtn.Text = "REALITY GUI"
toggleBtn.Active = true
toggleBtn.Draggable = true
toggleBtn.Parent = sg
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 8)

local quickActionBtn = Instance.new("TextButton")
quickActionBtn.Name = "QuickActionBtn"
quickActionBtn.Size = UDim2.fromOffset(92, 34)
quickActionBtn.Position = UDim2.fromOffset(112, 80)
quickActionBtn.BackgroundColor3 = Color3.fromRGB(55, 115, 220)
quickActionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
quickActionBtn.Font = Enum.Font.GothamBold
quickActionBtn.TextSize = 11
quickActionBtn.Text = "DASH (Q)"
quickActionBtn.Active = true
quickActionBtn.Draggable = true
quickActionBtn.Parent = sg
Instance.new("UICorner", quickActionBtn).CornerRadius = UDim.new(0, 8)

local quickSlashBtn = Instance.new("TextButton")
quickSlashBtn.Name = "QuickSlashBtn"
quickSlashBtn.Size = UDim2.fromOffset(82, 34)
quickSlashBtn.Position = UDim2.fromOffset(210, 80)
quickSlashBtn.BackgroundColor3 = Color3.fromRGB(185, 75, 235)
quickSlashBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
quickSlashBtn.Font = Enum.Font.GothamBold
quickSlashBtn.TextSize = 11
quickSlashBtn.Text = "SLASH (E)"
quickSlashBtn.Active = true
quickSlashBtn.Draggable = true
quickSlashBtn.Parent = sg
Instance.new("UICorner", quickSlashBtn).CornerRadius = UDim.new(0, 8)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(236, 392)
panel.Position = UDim2.fromOffset(14, 122)
panel.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = sg
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(0, 112, 0, 24)
title.Position = UDim2.fromOffset(8, 4)
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Text = "CREATIVE"
title.Parent = panel

local LINK_URL = "https://addon-p7yc.onrender.com/"
local LINK_TEXT = "addon-p7yc.onrender.com"

local subLbl = Instance.new("TextLabel")
subLbl.Size = UDim2.fromOffset(100, 14)
subLbl.Position = UDim2.fromOffset(8, 26)
subLbl.BackgroundTransparency = 1
subLbl.TextXAlignment = Enum.TextXAlignment.Left
subLbl.Font = Enum.Font.GothamMedium
subLbl.TextSize = 10
subLbl.TextColor3 = Color3.fromRGB(150, 160, 185)
subLbl.Text = "Make your own char"
subLbl.Parent = panel

local linkBtn = Instance.new("TextButton")
linkBtn.Size = UDim2.fromOffset(118, 14)
linkBtn.Position = UDim2.fromOffset(110, 26)
linkBtn.BackgroundTransparency = 1
linkBtn.TextXAlignment = Enum.TextXAlignment.Left
linkBtn.Font = Enum.Font.GothamMedium
linkBtn.TextSize = 9
linkBtn.TextColor3 = Color3.fromRGB(100, 170, 255)
linkBtn.Text = LINK_TEXT
linkBtn.Parent = panel

linkBtn.MouseButton1Click:Connect(function()
	local copied = false
	local cb = setclipboard or toclipboard or (syn and syn.write_clipboard) or (Clipboard and Clipboard.set)
	if typeof(cb) == "function" then
		copied = pcall(cb, LINK_URL)
	end
	pcall(function()
		game:GetService("GuiService"):OpenBrowserWindow(LINK_URL)
	end)
	linkBtn.Text = copied and "Da copy link!" or "Mo link trong trinh duyet"
	task.delay(1.6, function()
		if linkBtn.Parent then
			linkBtn.Text = LINK_TEXT
		end
	end)
end)

local function makeLabel(text, y)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -16, 0, 18)
	lbl.Position = UDim2.fromOffset(8, y + 16)
	lbl.BackgroundTransparency = 1
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamSemibold
	lbl.TextSize = 11
	lbl.TextColor3 = Color3.fromRGB(175, 182, 198)
	lbl.Text = text
	lbl.Parent = panel
	return lbl
end

local function makeBtn(text, x, y, w, h)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(w, h)
	btn.Position = UDim2.fromOffset(x, y + 16)
	btn.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
	btn.TextColor3 = Color3.fromRGB(230, 235, 245)
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 11
	btn.Text = text
	btn.Parent = panel
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	return btn
end

local function setActiveStyle(btn, active, activeColor)
	btn.BackgroundColor3 = active and (activeColor or Color3.fromRGB(65, 125, 220)) or Color3.fromRGB(34, 38, 48)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
end

local addonDrawerBtn = makeBtn("ADD-ON (WEB)", 122, 5, 106, 21)
addonDrawerBtn.BackgroundColor3 = Color3.fromRGB(45, 58, 86)
addonDrawerBtn.Position = UDim2.fromOffset(122, 5)

makeLabel("1. Nhan vat mac dinh (Pucci / Naoya)", 28)
local btnPucci = makeBtn("PUCCI (MIH)", 8, 48, 108, 26)
local btnNaoya = makeBtn("NAOYA (24FPS)", 120, 48, 108, 26)

local function refreshCharButtons()
	local addonActive = (getActiveWebAddon() ~= nil)
	setActiveStyle(btnPucci, not addonActive and state.characterStyle == "Pucci", Color3.fromRGB(165, 85, 235))
	setActiveStyle(btnNaoya, not addonActive and state.characterStyle == "Naoya", Color3.fromRGB(125, 95, 245))
end
refreshCharButtons()

makeLabel("2. Goc nhin", 78)
local btnFP = makeBtn("1st Person", 8, 98, 70, 26)
local btnSh = makeBtn("Shoulder", 83, 98, 70, 26)
local btnCl = makeBtn("Classic", 158, 98, 70, 26)

local function refreshViewButtons()
	setActiveStyle(btnFP, state.viewMode == "FirstPerson")
	setActiveStyle(btnSh, state.viewMode == "Shoulder")
	setActiveStyle(btnCl, state.viewMode == "Classic")
end
refreshViewButtons()

btnFP.MouseButton1Click:Connect(function() applyViewMode("FirstPerson"); refreshViewButtons() end)
btnSh.MouseButton1Click:Connect(function() applyViewMode("Shoulder"); refreshViewButtons() end)
btnCl.MouseButton1Click:Connect(function() applyViewMode("Classic"); refreshViewButtons() end)

makeLabel("3. Cam theo dau (Do nhay 0.1 - 2.0)", 128)
local btnHeadToggle = makeBtn(state.followHead and "Theo dau: BAT" or "Theo dau: TAT", 8, 148, 145, 26)
local strengthBox = Instance.new("TextBox")
strengthBox.Size = UDim2.fromOffset(70, 26)
strengthBox.Position = UDim2.fromOffset(158, 164)
strengthBox.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
strengthBox.TextColor3 = Color3.fromRGB(255, 255, 255)
strengthBox.Font = Enum.Font.GothamBold
strengthBox.TextSize = 11
strengthBox.Text = string.format("%.2f", state.headStrength)
strengthBox.ClearTextOnFocus = false
strengthBox.Parent = panel
Instance.new("UICorner", strengthBox).CornerRadius = UDim.new(0, 6)

setActiveStyle(btnHeadToggle, state.followHead)
btnHeadToggle.MouseButton1Click:Connect(function()
	state.followHead = not state.followHead
	btnHeadToggle.Text = state.followHead and "Theo dau: BAT" or "Theo dau: TAT"
	setActiveStyle(btnHeadToggle, state.followHead)
end)

strengthBox.FocusLost:Connect(function()
	local num = tonumber(strengthBox.Text)
	if num then
		state.headStrength = math.clamp(num, 0.1, 2.0)
	end
	strengthBox.Text = string.format("%.2f", state.headStrength)
end)

makeLabel("4. Che do do hoa & Thoi diem", 178)
local btnCin = makeBtn("Cinematic", 8, 198, 70, 24)
local btnCrisp = makeBtn("Crisp", 83, 198, 70, 24)
local btnFps = makeBtn("FPS", 158, 198, 70, 24)

local btnSang = makeBtn("Sang", 8, 226, 70, 24)
local btnChieu = makeBtn("Chieu", 83, 226, 70, 24)
local btnToi = makeBtn("Toi", 158, 226, 70, 24)

refreshGfxAndTimeButtons = function()
	setActiveStyle(btnCin, state.gfxMode == "Cinematic")
	setActiveStyle(btnCrisp, state.gfxMode == "Crisp")
	setActiveStyle(btnFps, state.gfxMode == "FPS")

	setActiveStyle(btnSang, state.timeMode == "Sang")
	setActiveStyle(btnChieu, state.timeMode == "Chieu")
	setActiveStyle(btnToi, state.timeMode == "Toi")
end
refreshGfxAndTimeButtons()

btnCin.MouseButton1Click:Connect(function() applyVisuals("Cinematic", state.timeMode, false); refreshGfxAndTimeButtons() end)
btnCrisp.MouseButton1Click:Connect(function() applyVisuals("Crisp", state.timeMode, false); refreshGfxAndTimeButtons() end)
btnFps.MouseButton1Click:Connect(function() applyVisuals("FPS", state.timeMode, false); refreshGfxAndTimeButtons() end)

btnSang.MouseButton1Click:Connect(function() applyVisuals(state.gfxMode, "Sang", false); refreshGfxAndTimeButtons() end)
btnChieu.MouseButton1Click:Connect(function() applyVisuals(state.gfxMode, "Chieu", false); refreshGfxAndTimeButtons() end)
btnToi.MouseButton1Click:Connect(function() applyVisuals(state.gfxMode, "Toi", false); refreshGfxAndTimeButtons() end)

makeLabel("5. Tang toc (Gia toc/s >= 0.5)", 256)
local btnMih = makeBtn("MIH: TAT", 8, 276, 145, 28)
local accelBox = Instance.new("TextBox")
accelBox.Size = UDim2.fromOffset(70, 28)
accelBox.Position = UDim2.fromOffset(158, 292)
accelBox.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
accelBox.TextColor3 = Color3.fromRGB(255, 255, 255)
accelBox.Font = Enum.Font.GothamBold
accelBox.TextSize = 11
accelBox.Text = tostring(state.mihAccel)
accelBox.ClearTextOnFocus = false
accelBox.Parent = panel
Instance.new("UICorner", accelBox).CornerRadius = UDim.new(0, 6)

local btnPucciDash = makeBtn("DASH (Q)", 8, 310, 108, 26)
local btnPucciSlash = makeBtn("SLASH (E)", 120, 310, 108, 26)
local btnMountain = makeBtn("VONG CHAY SAN: TAT", 8, 310, 145, 26)
local pitchScaleBox = Instance.new("TextBox")
pitchScaleBox.Size = UDim2.fromOffset(70, 26)
pitchScaleBox.Position = UDim2.fromOffset(158, 326)
pitchScaleBox.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
pitchScaleBox.TextColor3 = Color3.fromRGB(255, 255, 255)
pitchScaleBox.Font = Enum.Font.GothamBold
pitchScaleBox.TextSize = 11
pitchScaleBox.Text = string.format("%.1fx", state.pitchScale)
pitchScaleBox.ClearTextOnFocus = false
pitchScaleBox.Parent = panel
Instance.new("UICorner", pitchScaleBox).CornerRadius = UDim.new(0, 6)

refreshCharSpecialUI = function()
	local activeAddon = getActiveWebAddon()
	if activeAddon then
		btnMountain.Visible = false
		pitchScaleBox.Visible = false
		btnPucciDash.Visible = activeAddon.dashEnabled
		btnPucciSlash.Visible = activeAddon.slashEnabled
		quickSlashBtn.Visible = activeAddon.slashEnabled
		quickActionBtn.Visible = activeAddon.dashEnabled

		local remCd = math.max(0, pucciDashCooldownEnd - os.clock())
		if pucciDashActive then
			btnPucciDash.Text = "DASH: DANG LUOT!"
			btnPucciDash.BackgroundColor3 = activeAddon.accentColor
			quickActionBtn.Text = "LUOT!"
			quickActionBtn.BackgroundColor3 = activeAddon.accentColor
		elseif remCd > 0.05 then
			btnPucciDash.Text = string.format("DASH %.1fs", remCd)
			btnPucciDash.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
			quickActionBtn.Text = string.format("CD %.1fs", remCd)
			quickActionBtn.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
		else
			btnPucciDash.Text = "DASH (Q)"
			btnPucciDash.BackgroundColor3 = activeAddon.accentColor
			quickActionBtn.Text = "DASH (Q)"
			quickActionBtn.BackgroundColor3 = activeAddon.accentColor
		end

		local slashCd = math.max(0, pucciSlashCooldownEnd - os.clock())
		if slashCd > 0.05 then
			btnPucciSlash.Text = string.format("SLASH %.1fs", slashCd)
			btnPucciSlash.BackgroundColor3 = Color3.fromRGB(45, 38, 64)
			quickSlashBtn.Text = string.format("%.1fs", slashCd)
			quickSlashBtn.BackgroundColor3 = Color3.fromRGB(45, 38, 64)
		else
			btnPucciSlash.Text = "SLASH (E)"
			btnPucciSlash.BackgroundColor3 = activeAddon.accentColor
			quickSlashBtn.Text = "SLASH (E)"
			quickSlashBtn.BackgroundColor3 = activeAddon.accentColor
		end
		return
	end

	quickActionBtn.Visible = true
	local isNaoya = (state.characterStyle == "Naoya")
	btnMountain.Visible = isNaoya
	pitchScaleBox.Visible = isNaoya
	btnPucciDash.Visible = not isNaoya
	btnPucciSlash.Visible = not isNaoya
	quickSlashBtn.Visible = not isNaoya

	if isNaoya then
		btnMountain.Text = state.mountainRunActive and "VONG SAN: BAT" or "VONG SAN: TAT"
		btnMountain.BackgroundColor3 = state.mountainRunActive and Color3.fromRGB(145, 75, 245) or Color3.fromRGB(44, 38, 66)
		btnMountain.TextColor3 = Color3.fromRGB(255, 255, 255)

		quickActionBtn.Text = state.mountainRunActive and "SAN: BAT" or "SAN: TAT"
		quickActionBtn.BackgroundColor3 = state.mountainRunActive and Color3.fromRGB(145, 75, 245) or Color3.fromRGB(44, 38, 66)
	else
		local remCd = math.max(0, pucciDashCooldownEnd - os.clock())
		if pucciDashActive then
			btnPucciDash.Text = "DASH: DANG LUOT!"
			btnPucciDash.BackgroundColor3 = Color3.fromRGB(95, 165, 255)
			quickActionBtn.Text = "LUOT!"
			quickActionBtn.BackgroundColor3 = Color3.fromRGB(95, 165, 255)
		elseif remCd > 0.05 then
			btnPucciDash.Text = string.format("DASH (Q) %.1fs", remCd)
			btnPucciDash.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
			quickActionBtn.Text = string.format("CD %.1fs", remCd)
			quickActionBtn.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
		else
			btnPucciDash.Text = "DASH (Q)"
			btnPucciDash.BackgroundColor3 = Color3.fromRGB(65, 125, 220)
			quickActionBtn.Text = "DASH (Q)"
			quickActionBtn.BackgroundColor3 = Color3.fromRGB(65, 125, 220)
		end
		btnPucciDash.TextColor3 = Color3.fromRGB(255, 255, 255)

		local slashCd = math.max(0, pucciSlashCooldownEnd - os.clock())
		if slashCd > 0.05 then
			btnPucciSlash.Text = string.format("SLASH %.1fs", slashCd)
			btnPucciSlash.BackgroundColor3 = Color3.fromRGB(45, 38, 64)
			quickSlashBtn.Text = string.format("%.1fs", slashCd)
			quickSlashBtn.BackgroundColor3 = Color3.fromRGB(45, 38, 64)
		else
			btnPucciSlash.Text = "SLASH (E)"
			btnPucciSlash.BackgroundColor3 = Color3.fromRGB(185, 75, 235)
			quickSlashBtn.Text = "SLASH (E)"
			quickSlashBtn.BackgroundColor3 = Color3.fromRGB(185, 75, 235)
		end
		btnPucciSlash.TextColor3 = Color3.fromRGB(255, 255, 255)
	end
end
refreshCharSpecialUI()

btnMountain.MouseButton1Click:Connect(function()
	if getActiveWebAddon() or state.characterStyle ~= "Naoya" then return end
	setMountainRun(not state.mountainRunActive)
	refreshCharSpecialUI()
end)

pitchScaleBox.FocusLost:Connect(function()
	local raw = string.gsub(pitchScaleBox.Text, "x", "")
	local num = tonumber(raw)
	if num then
		state.pitchScale = math.clamp(num, 0.3, 2.5)
		if state.mountainRunActive and mountainAnchor then
			buildMountainMarkers(mountainAnchor)
		end
	end
	pitchScaleBox.Text = string.format("%.1fx", state.pitchScale)
end)

btnPucciDash.MouseButton1Click:Connect(function()
	triggerPucciDash()
	refreshCharSpecialUI()
end)

btnPucciSlash.MouseButton1Click:Connect(function()
	triggerPucciSlash()
	refreshCharSpecialUI()
end)

quickSlashBtn.MouseButton1Click:Connect(function()
	triggerPucciSlash()
	refreshCharSpecialUI()
end)

quickActionBtn.MouseButton1Click:Connect(function()
	local activeAddon = getActiveWebAddon()
	if activeAddon then
		triggerPucciDash()
	elseif state.characterStyle == "Naoya" then
		setMountainRun(not state.mountainRunActive)
	else
		triggerPucciDash()
	end
	refreshCharSpecialUI()
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if getgenv().RealityGuiGen ~= gen then return end
	if gameProcessed then return end
	local activeAddon = getActiveWebAddon()
	if activeAddon then SkillRT.onKey(input.KeyCode) end
	if activeAddon or state.characterStyle == "Pucci" then
		if input.KeyCode == Enum.KeyCode.Q then
			triggerPucciDash()
			refreshCharSpecialUI()
		elseif input.KeyCode == Enum.KeyCode.E then
			triggerPucciSlash()
			refreshCharSpecialUI()
		end
	end
end)

task.spawn(function()
	while getgenv().RealityGuiGen == gen do
		if (getActiveWebAddon() or state.characterStyle == "Pucci") and refreshCharSpecialUI then
			refreshCharSpecialUI()
		end
		if SkillRT.updateBar then SkillRT.updateBar() end
		task.wait(0.1)
	end
end)

btnPucci.MouseButton1Click:Connect(function()
	applyCharacterStyle("Pucci")
	refreshCharButtons()
end)
btnNaoya.MouseButton1Click:Connect(function()
	applyCharacterStyle("Naoya")
	refreshCharButtons()
end)

-- ============================================================================
-- ISOLATED WEB ADDON DRAWER (DANG NHAP USERNAME/PASSWORD + DANH SACH ADD-ON)
-- ============================================================================
local addonFrame = Instance.new("Frame")
addonFrame.Name = "WebAddonPanel"
addonFrame.Size = UDim2.fromOffset(236, 268)
addonFrame.Position = UDim2.fromOffset(256, 122)
addonFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
addonFrame.BorderSizePixel = 0
addonFrame.Active = true
addonFrame.Draggable = true
addonFrame.Visible = false
addonFrame.Parent = sg
Instance.new("UICorner", addonFrame).CornerRadius = UDim.new(0, 10)

addonDrawerBtn.MouseButton1Click:Connect(function()
	addonFrame.Visible = not addonFrame.Visible
	setActiveStyle(addonDrawerBtn, addonFrame.Visible, Color3.fromRGB(70, 120, 210))
end)

local userBox = Instance.new("TextBox")
userBox.Size = UDim2.fromOffset(108, 24)
userBox.Position = UDim2.fromOffset(8, 8)
userBox.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
userBox.TextColor3 = Color3.fromRGB(255, 255, 255)
userBox.PlaceholderText = "Username"
userBox.Font = Enum.Font.Gotham
userBox.TextSize = 11
userBox.Text = webAddonState.username
userBox.ClearTextOnFocus = false
userBox.Parent = addonFrame
Instance.new("UICorner", userBox).CornerRadius = UDim.new(0, 6)

local passBox = Instance.new("TextBox")
passBox.Size = UDim2.fromOffset(108, 24)
passBox.Position = UDim2.fromOffset(120, 8)
passBox.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
passBox.TextColor3 = Color3.fromRGB(255, 255, 255)
passBox.PlaceholderText = "Password"
passBox.Font = Enum.Font.Gotham
passBox.TextSize = 11
passBox.Text = ""
passBox.ClearTextOnFocus = false
passBox.Parent = addonFrame
Instance.new("UICorner", passBox).CornerRadius = UDim.new(0, 6)

local btnLoginSync = Instance.new("TextButton")
btnLoginSync.Size = UDim2.fromOffset(146, 24)
btnLoginSync.Position = UDim2.fromOffset(8, 36)
btnLoginSync.BackgroundColor3 = Color3.fromRGB(65, 125, 220)
btnLoginSync.TextColor3 = Color3.fromRGB(255, 255, 255)
btnLoginSync.Font = Enum.Font.GothamBold
btnLoginSync.TextSize = 10
btnLoginSync.Text = "DANG NHAP / DONG BO"
btnLoginSync.Parent = addonFrame
Instance.new("UICorner", btnLoginSync).CornerRadius = UDim.new(0, 6)

local btnLogout = Instance.new("TextButton")
btnLogout.Size = UDim2.fromOffset(68, 24)
btnLogout.Position = UDim2.fromOffset(160, 36)
btnLogout.BackgroundColor3 = Color3.fromRGB(52, 34, 38)
btnLogout.TextColor3 = Color3.fromRGB(245, 190, 195)
btnLogout.Font = Enum.Font.GothamBold
btnLogout.TextSize = 10
btnLogout.Text = "THOAT"
btnLogout.Parent = addonFrame
Instance.new("UICorner", btnLogout).CornerRadius = UDim.new(0, 6)

local addonStatusLbl = Instance.new("TextLabel")
addonStatusLbl.Size = UDim2.new(1, -16, 0, 16)
addonStatusLbl.Position = UDim2.fromOffset(8, 62)
addonStatusLbl.BackgroundTransparency = 1
addonStatusLbl.TextXAlignment = Enum.TextXAlignment.Left
addonStatusLbl.Font = Enum.Font.Gotham
addonStatusLbl.TextSize = 10
addonStatusLbl.TextColor3 = Color3.fromRGB(165, 180, 215)
addonStatusLbl.Text = webAddonState.status
addonStatusLbl.Parent = addonFrame

local addonScroll = Instance.new("ScrollingFrame")
addonScroll.Size = UDim2.new(1, -16, 0, 180)
addonScroll.Position = UDim2.fromOffset(8, 80)
addonScroll.BackgroundColor3 = Color3.fromRGB(24, 27, 35)
addonScroll.BorderSizePixel = 0
addonScroll.ScrollBarThickness = 4
addonScroll.CanvasSize = UDim2.fromOffset(0, 0)
addonScroll.Parent = addonFrame
Instance.new("UICorner", addonScroll).CornerRadius = UDim.new(0, 6)

local addonLayout = Instance.new("UIListLayout")
addonLayout.Padding = UDim.new(0, 4)
addonLayout.Parent = addonScroll

local skillBar = Instance.new("Frame")
skillBar.Name = "SkillBar"
skillBar.Size = UDim2.fromOffset(0, 44)
skillBar.AutomaticSize = Enum.AutomaticSize.X
skillBar.AnchorPoint = Vector2.new(0.5, 1)
skillBar.Position = UDim2.new(0.5, 0, 1, -70)
skillBar.BackgroundTransparency = 1
skillBar.Parent = sg

local skillLayout = Instance.new("UIListLayout")
skillLayout.FillDirection = Enum.FillDirection.Horizontal
skillLayout.Padding = UDim.new(0, 8)
skillLayout.Parent = skillBar

local skillButtons = {}

SkillRT.rebuildBar = function()
	for _, b in ipairs(skillBar:GetChildren()) do
		if b:IsA("TextButton") then
			b:Destroy()
		end
	end
	table.clear(skillButtons)
	local addon = getActiveWebAddon()
	if not addon or not addon.skills then return end
	for _, sk in ipairs(addon.skills) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(86, 44)
		b.BackgroundColor3 = addon.accentColor
		b.TextColor3 = Color3.fromRGB(255, 255, 255)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 11
		b.TextWrapped = true
		b.Text = sk.name .. " (" .. sk.key .. ")"
		b.Parent = skillBar
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.MouseButton1Click:Connect(function()
			SkillRT.trigger(sk)
		end)
		skillButtons[sk] = b
	end
end

SkillRT.updateBar = function()
	local addon = getActiveWebAddon()
	if not addon then return end
	for sk, b in pairs(skillButtons) do
		local rem = sk.cdEnd - os.clock()
		if rem > 0.05 then
			b.Text = string.format("%s %.1fs", sk.name, rem)
			b.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
		else
			b.Text = sk.name .. " (" .. sk.key .. ")"
			b.BackgroundColor3 = addon.accentColor
		end
	end
end

refreshAddonListUI = function()
	addonStatusLbl.Text = webAddonState.status
	if SkillRT.rebuildBar then SkillRT.rebuildBar() end
	refreshCharButtons()
	refreshCharSpecialUI()

	for _, child in ipairs(addonScroll:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	if #webAddonState.list == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, -8, 0, 28)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.TextSize = 10
		emptyLbl.TextColor3 = Color3.fromRGB(145, 155, 175)
		emptyLbl.Text = "Chua co add-on nao"
		emptyLbl.Parent = addonScroll
		addonScroll.CanvasSize = UDim2.fromOffset(0, 32)
		return
	end

	local rowH = 26
	for _, item in ipairs(webAddonState.list) do
		local isSelected = (webAddonState.activeAddonId == item.id)
		local rowBtn = Instance.new("TextButton")
		rowBtn.Size = UDim2.new(1, -8, 0, rowH)
		rowBtn.BackgroundColor3 = isSelected and item.accentColor or Color3.fromRGB(36, 40, 52)
		rowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		rowBtn.Font = Enum.Font.GothamBold
		rowBtn.TextSize = 10
		rowBtn.Text = (isSelected and "[BAT] " or "") .. item.label .. " (" .. tostring(item.skills and #item.skills or 0) .. " chieu)"
		rowBtn.Parent = addonScroll
		Instance.new("UICorner", rowBtn).CornerRadius = UDim.new(0, 6)

		rowBtn.MouseButton1Click:Connect(function()
			toggleWebAddon(item.id)
			refreshAddonListUI()
		end)
	end

	addonScroll.CanvasSize = UDim2.fromOffset(0, #webAddonState.list * (rowH + 4) + 4)
end
refreshAddonListUI()

btnLoginSync.MouseButton1Click:Connect(function()
	if passBox.Text == "" and webAddonState.token ~= "" then
		syncWebAddonsOnly()
	else
		loginAndSyncWebAddons(userBox.Text, passBox.Text)
	end
end)

btnLogout.MouseButton1Click:Connect(function()
	logoutWebAccount()
end)

if webAddonState.token ~= "" then
	task.spawn(function()
		task.wait(0.5)
		if getgenv().RealityGuiGen == gen then
			syncWebAddonsOnly()
		end
	end)
end

local pressStart = 0
local didHoldReset = false

refreshMihButton = function()
	btnMih.Text = state.mihEnabled and "MIH: BAT" or "MIH: TAT"
	btnMih.BackgroundColor3 = state.mihEnabled and Color3.fromRGB(165, 85, 235) or Color3.fromRGB(34, 38, 48)
	btnMih.TextColor3 = Color3.fromRGB(255, 255, 255)
end

btnMih.MouseButton1Down:Connect(function()
	pressStart = os.clock()
	didHoldReset = false
	task.delay(0.45, function()
		if pressStart > 0 and (os.clock() - pressStart) >= 0.44 and not didHoldReset then
			didHoldReset = true
			resetMihAcceleration()
			refreshMihButton()
			refreshCharSpecialUI()
		end
	end)
end)

btnMih.MouseButton1Up:Connect(function()
	local held = os.clock() - pressStart
	pressStart = 0
	if didHoldReset then
		didHoldReset = false
		return
	end
	if held < 0.45 then
		state.mihEnabled = not state.mihEnabled
		if not state.mihEnabled then
			universeResetActive = false
			universeResetElapsed = 0
			destroyStand()
		end
		refreshMihButton()
	end
end)

accelBox.FocusLost:Connect(function()
	local num = tonumber(accelBox.Text)
	if num and num >= 0.5 then
		state.mihAccel = num
	end
	accelBox.Text = string.format("%.1f", state.mihAccel)
end)

statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -16, 0, 18)
statusLbl.Position = UDim2.fromOffset(8, 360)
statusLbl.BackgroundTransparency = 1
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 10
statusLbl.TextColor3 = Color3.fromRGB(160, 175, 210)
statusLbl.Text = state.universeIndex > 1
	and string.format("PUCCI | VU TRU #%d", state.universeIndex)
	or "PUCCI | Giu MIH de reset"
statusLbl.Parent = panel

toggleBtn.MouseButton1Click:Connect(function()
	panel.Visible = not panel.Visible
end)

local weatherBtn = Instance.new("TextButton")
weatherBtn.Name = "WeatherBtn"
weatherBtn.Size = UDim2.fromOffset(82, 34)
weatherBtn.Position = UDim2.fromOffset(298, 80)
weatherBtn.BackgroundColor3 = Color3.fromRGB(45, 120, 150)
weatherBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
weatherBtn.Font = Enum.Font.GothamBold
weatherBtn.TextSize = 11
weatherBtn.Text = "THOI TIET"
weatherBtn.Active = true
weatherBtn.Draggable = true
weatherBtn.Parent = sg
Instance.new("UICorner", weatherBtn).CornerRadius = UDim.new(0, 8)

local weatherFrame = Instance.new("Frame")
weatherFrame.Name = "WeatherPanel"
weatherFrame.Size = UDim2.fromOffset(236, 200)
weatherFrame.Position = UDim2.fromOffset(498, 122)
weatherFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
weatherFrame.BorderSizePixel = 0
weatherFrame.Active = true
weatherFrame.Draggable = true
weatherFrame.Visible = false
weatherFrame.Parent = sg
Instance.new("UICorner", weatherFrame).CornerRadius = UDim.new(0, 10)

local weatherTitle = Instance.new("TextLabel")
weatherTitle.Size = UDim2.new(1, -16, 0, 22)
weatherTitle.Position = UDim2.fromOffset(8, 6)
weatherTitle.BackgroundTransparency = 1
weatherTitle.TextXAlignment = Enum.TextXAlignment.Left
weatherTitle.Font = Enum.Font.GothamBold
weatherTitle.TextSize = 12
weatherTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
weatherTitle.Text = "THOI TIET"
weatherTitle.Parent = weatherFrame

local weatherDefs = {
	{ "none", "TAT" }, { "nang", "NANG" }, { "mua", "MUA" },
	{ "bao", "BAO" }, { "tuyet", "TUYET" }, { "suong", "SUONG MU" },
	{ "cucquang", "CUC QUANG" },
}
local weatherBtns = {}

local function refreshWeatherButtons()
	for key, b in pairs(weatherBtns) do
		setActiveStyle(b, WeatherRT.mode == key, Color3.fromRGB(45, 140, 190))
	end
end

for i, d in ipairs(weatherDefs) do
	local col = (i - 1) % 3
	local row = math.floor((i - 1) / 3)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(70, 28)
	b.Position = UDim2.fromOffset(8 + col * 76, 34 + row * 34)
	b.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
	b.TextColor3 = Color3.fromRGB(230, 235, 245)
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 10
	b.Text = d[2]
	b.Parent = weatherFrame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	weatherBtns[d[1]] = b
	b.MouseButton1Click:Connect(function()
		WeatherRT.set(d[1])
		refreshWeatherButtons()
		if refreshGfxAndTimeButtons then
			refreshGfxAndTimeButtons()
		end
	end)
end

local weatherIntLbl = Instance.new("TextLabel")
weatherIntLbl.Size = UDim2.fromOffset(200, 18)
weatherIntLbl.Position = UDim2.fromOffset(8, 138)
weatherIntLbl.BackgroundTransparency = 1
weatherIntLbl.TextXAlignment = Enum.TextXAlignment.Left
weatherIntLbl.Font = Enum.Font.GothamSemibold
weatherIntLbl.TextSize = 11
weatherIntLbl.TextColor3 = Color3.fromRGB(175, 182, 198)
weatherIntLbl.Text = "Cap do (1 nhe - 5 cuc manh)"
weatherIntLbl.Parent = weatherFrame

local levelBtns = {}

local function refreshLevelButtons()
	for lv, b in ipairs(levelBtns) do
		setActiveStyle(b, WeatherRT.intensity == lv, Color3.fromRGB(45, 140, 190))
	end
end

for lv = 1, 5 do
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(40, 28)
	b.Position = UDim2.fromOffset(8 + (lv - 1) * 44, 160)
	b.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
	b.TextColor3 = Color3.fromRGB(230, 235, 245)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.Text = tostring(lv)
	b.Parent = weatherFrame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	levelBtns[lv] = b
	b.MouseButton1Click:Connect(function()
		WeatherRT.intensity = lv
		if WeatherRT.mode ~= "none" then
			WeatherRT.set(WeatherRT.mode)
		end
		refreshLevelButtons()
	end)
end
refreshLevelButtons()

weatherBtn.MouseButton1Click:Connect(function()
	weatherFrame.Visible = not weatherFrame.Visible
end)
refreshWeatherButtons()

local TweenService = game:GetService("TweenService")

local toast = Instance.new("Frame")
toast.Name = "AntiHookToast"
toast.AnchorPoint = Vector2.new(1, 0)
toast.Position = UDim2.new(1, 320, 0, 14)
toast.Size = UDim2.fromOffset(290, 78)
toast.BackgroundColor3 = Color3.fromRGB(38, 16, 20)
toast.BorderSizePixel = 0
toast.Visible = false
toast.ZIndex = 100
toast.Parent = sg
Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 8)

local toastStroke = Instance.new("UIStroke")
toastStroke.Color = Color3.fromRGB(235, 80, 90)
toastStroke.Thickness = 1.5
toastStroke.Parent = toast

local toastMsg = Instance.new("TextLabel")
toastMsg.Size = UDim2.new(1, -16, 0, 42)
toastMsg.Position = UDim2.fromOffset(8, 6)
toastMsg.BackgroundTransparency = 1
toastMsg.TextXAlignment = Enum.TextXAlignment.Left
toastMsg.TextYAlignment = Enum.TextYAlignment.Top
toastMsg.TextWrapped = true
toastMsg.Font = Enum.Font.SourceSansBold
toastMsg.TextSize = 17
toastMsg.TextColor3 = Color3.fromRGB(255, 225, 228)
toastMsg.Text = "Phát hiện hành vi hook, vui lòng dừng lại."
toastMsg.ZIndex = 101
toastMsg.Parent = toast

local toastEvt = Instance.new("TextLabel")
toastEvt.Size = UDim2.new(1, -16, 0, 20)
toastEvt.Position = UDim2.fromOffset(8, 52)
toastEvt.BackgroundTransparency = 1
toastEvt.TextXAlignment = Enum.TextXAlignment.Left
toastEvt.Font = Enum.Font.Code
toastEvt.TextSize = 14
toastEvt.TextColor3 = Color3.fromRGB(255, 150, 158)
toastEvt.Text = "EVENT: "
toastEvt.ZIndex = 101
toastEvt.Parent = toast

AntiHook.show = function(eventName)
	AntiHook.toastToken += 1
	local myToken = AntiHook.toastToken
	toastEvt.Text = "EVENT: " .. tostring(eventName)
	toast.Visible = true
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(1, -12, 0, 14) }):Play()
	task.delay(3, function()
		if AntiHook.toastToken ~= myToken then return end
		TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(1, 320, 0, 14) }):Play()
		task.delay(0.3, function()
			if AntiHook.toastToken == myToken then
				toast.Visible = false
			end
		end)
	end)
end

getgenv().RealityAntiHookTest = function(eventName)
	AntiHook.show(eventName or "hook local")
end

if AntiHook.pendingEvent then
	AntiHook.show(AntiHook.pendingEvent)
	AntiHook.pendingEvent = nil
end

end -- buildGui

buildGui()
