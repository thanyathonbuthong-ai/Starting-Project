--[[
	╔═══════════════════════════════════════════════════════════════════════════╗
	║  NierUI · a NieR: Automata–inspired UI library for Roblox                  ║
	║  Single file · no dependencies · works in Studio and executor environments  ║
	║  (loadstring). Toggles, sliders, buttons, tabs, dropdowns, keybinds,        ║
	║  text boxes, colour pickers, notifications, dialogs, config saving,        ║
	║  sounds and a boot sequence.                                               ║
	╚═══════════════════════════════════════════════════════════════════════════╝

	Quick start
	----------
		local NierUI = loadstring(game:HttpGet("https://your-host/NierUI.lua"))()
		local Window = NierUI:CreateWindow({ Title = "MY HUB" })
		local Tab    = Window:CreateTab("Combat")
		Tab:CreateToggle({ Name = "Enabled", Default = false, Callback = function(v) end })
		Tab:CreateSlider({ Name = "FOV", Min = 10, Max = 180, Default = 90, Callback = function(v) end })
		NierUI:Notify({ Title = "ALERT", Description = "Enemy spotted", Type = "Alert" })

	See README.md for the full API reference.
]]

-- Some executors expose an incomplete Enum table (for example no Enum.SortType).
-- Every enum access goes through E(), which returns nil instead of erroring; the
-- property is then left at Roblox's default (see New) or an explicit fallback is used.
local function E(enumName, itemName)
	local ok, value = pcall(function()
		return Enum[enumName][itemName]
	end)
	if ok then
		return value
	end
	return nil
end

local NierUI = {}
NierUI.Version = "1.1.0"
NierUI.Unloaded = false
NierUI.Window = nil

-- ─────────────────────────────────────────────────────────────────────────────
-- Settings (change before creating the window)
-- ─────────────────────────────────────────────────────────────────────────────
NierUI.Settings = {
	Keybind = E("KeyCode", "RightShift"), -- toggles the window
	OpenOnStart = true,                -- open the window after the boot sequence
	BootSequence = true,               -- play the typed boot screen on load
	BootLines = nil,                   -- optional: table of strings shown during boot
	SoundEnabled = true,
	Volume = 0.5,
	HoverSounds = true,                -- quiet tick when hovering rows
	NotificationDuration = 5,          -- seconds
	AutoScale = true,                  -- shrink the window on small screens
	MinScale = 0.65,
	MaxScale = 1,
	Draggable = true,
	BackdropTransparency = 0.6,        -- dims the game while the window is open (1 = off)
	SaveFolder = "NierUI_Configs",     -- folder used by SaveConfig/LoadConfig (executors with a filesystem)
}

-- Sound ids. Accepts numbers or "rbxassetid://..." strings. nil disables a sound.
-- The defaults use Roblox's built-in electronicping sound, pitch-shifted per event, so audio
-- works without uploading anything.
-- For the full NieR-style pack (and the female voice lines) upload the files in the
-- Sounds folder to Roblox and paste the ids here — see README "Sounds".
NierUI.Sounds = {
	Open = "rbxasset://sounds/electronicpingshort.wav",
	Close = "rbxasset://sounds/electronicpingshort.wav",
	Tab = "rbxasset://sounds/electronicpingshort.wav",
	Click = "rbxasset://sounds/electronicpingshort.wav",
	Hover = "rbxasset://sounds/electronicpingshort.wav",
	ToggleOn = "rbxasset://sounds/electronicpingshort.wav",
	ToggleOff = "rbxasset://sounds/electronicpingshort.wav",
	SliderTick = "rbxasset://sounds/electronicpingshort.wav",
	SliderRelease = "rbxasset://sounds/electronicpingshort.wav",
	Notify = "rbxasset://sounds/electronicpingshort.wav",
	Error = "rbxasset://sounds/electronicpingshort.wav",
	Dialog = "rbxasset://sounds/electronicpingshort.wav",
	Type = "rbxasset://sounds/electronicpingshort.wav",
	Boot = "rbxasset://sounds/electronicpingshort.wav",
	-- Voice lines (female announcer). nil by default because they need uploaded assets.
	VoiceAlert = nil,
	VoiceWarning = nil,
	VoiceNotify = nil,
	VoiceReady = nil,
}

-- Playback modifiers (speed / volume) applied to each sound.
local SoundDef = {
	Open = { Speed = 0.7, Volume = 1 }, Close = { Speed = 0.5, Volume = 0.8 }, Tab = { Speed = 1.6, Volume = 0.7 },
	Click = { Speed = 1.4, Volume = 0.8 }, Hover = { Speed = 2.4, Volume = 0.18 }, ToggleOn = { Speed = 1.3, Volume = 0.7 },
	ToggleOff = { Speed = 1.0, Volume = 0.7 }, SliderTick = { Speed = 2.6, Volume = 0.35 }, SliderRelease = { Speed = 1.8, Volume = 0.5 },
	Notify = { Speed = 1, Volume = 0.9 }, Error = { Speed = 0.45, Volume = 0.9 }, Dialog = { Speed = 1.2, Volume = 0.8 },
	Type = { Speed = 3.0, Volume = 0.12 }, Boot = { Speed = 0.8, Volume = 0.7 },
	VoiceAlert = { Speed = 1, Volume = 1.7 }, VoiceWarning = { Speed = 1, Volume = 1.7 },
	VoiceNotify = { Speed = 1, Volume = 1.7 }, VoiceReady = { Speed = 1, Volume = 1.7 },
}

-- Theme (change any value at any time with NierUI:SetTheme{ ... })
NierUI.Theme = {
	Text = Color3.fromRGB(226, 218, 196),          -- the signature beige
	TextDim = Color3.fromRGB(140, 134, 118),
	Background = Color3.fromRGB(30, 29, 27),       -- warm near-black
	BackgroundTransparency = 0.08,
	Accent = Color3.fromRGB(226, 218, 196),        -- selection colour (inverted text)
	AccentText = Color3.fromRGB(30, 29, 27),
	Line = Color3.fromRGB(130, 124, 108),
	LineTransparency = 0.35,
	Alert = Color3.fromRGB(206, 84, 54),           -- warning red
	Success = Color3.fromRGB(226, 218, 196),
	Accent2 = Color3.fromRGB(148, 170, 188),       -- cool steel blue: numerals and secondary details
	Panel = Color3.fromRGB(18, 19, 23),            -- tab column tint
	Font = nil,                                    -- a Font object or an Enum.Font (set below)
	WindowWidth = 680,
	WindowHeight = 440,
	CornerRadius = 6,
	BorderTransparency = 0.6,
	ScanlineTransparency = 0.9,                    -- faint horizontal lines across the window (1 = off)
	Separators = true,                             -- thin lines between rows
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Services & compatibility
-- ─────────────────────────────────────────────────────────────────────────────
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local GuiService = nil
pcall(function() GuiService = game:GetService("GuiService") end)

local taskSpawn = (task and task.spawn) or function(f, ...)
	local co = coroutine.create(f)
	coroutine.resume(co, ...)
	return co
end
local taskWait = (task and task.wait) or wait
local taskDelay = (task and task.delay) or function(t, f)
	taskSpawn(function()
		taskWait(t)
		f()
	end)
end

do
	-- Pick a thin monospaced font that resembles the NieR menus; fall back gracefully.
	local weight = E("FontWeight", "Light") or E("FontWeight", "Regular")
	local style = E("FontStyle", "Normal")
	local ok, f = false, nil
	ok, f = pcall(function() return Font.fromId("rbxasset://fonts/families/Inconsolata.json", weight, style) end)
	if not (ok and typeof(f) == "Font") then
		ok, f = pcall(function() return Font.fromName("Inconsolata", weight, style) end)
	end
	if not (ok and typeof(f) == "Font") then
		ok, f = pcall(function() return Font.fromEnum(E("Font", "Code")) end)
	end
	NierUI.Theme.Font = (ok and typeof(f) == "Font") and f or E("Font", "Code")   -- may be nil: labels then keep Roblox's default font
end

local CanvasGroupClass = "CanvasGroup"
do
	-- only use CanvasGroup when it really supports group transparency
	local ok = pcall(function()
		local probe = Instance.new("CanvasGroup")
		local _ = probe.GroupTransparency
		probe:Destroy()
	end)
	if not ok then
		CanvasGroupClass = "Frame"
	end
end

local GRAPHEMES_SUPPORTED = pcall(function()
	local l = Instance.new("TextLabel")
	l.MaxVisibleGraphemes = 0
	l:Destroy()
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Small utilities
-- ─────────────────────────────────────────────────────────────────────────────
-- Stand-in for a class the executor does not provide (seen with incomplete executor dumps).
-- Decorations such as corners, strokes and gradients are optional, so a missing one must never
-- stop the interface from building; it just accepts property writes and does nothing.
local NullInstance = {}
NullInstance.__index = NullInstance
function NullInstance:Destroy() end
function NullInstance:GetPropertyChangedSignal()
	return { Connect = function() return { Disconnect = function() end } end }
end
NullInstance.ChildAdded = NullInstance:GetPropertyChangedSignal()
NullInstance.ChildRemoved = NullInstance.ChildAdded

local function New(class, props, parent)
	local ok, inst = pcall(Instance.new, class)
	if not ok or inst == nil then
		inst = setmetatable({}, NullInstance)
	end
	for k, v in pairs(props or {}) do
		if v ~= nil then
			pcall(function()
				inst[k] = v
			end)
		end
	end
	if parent then
		pcall(function()
			inst.Parent = parent
		end)
	end
	return inst
end

local DEFAULT_EASING = E("EasingStyle", "Quint") or E("EasingStyle", "Quad") or E("EasingStyle", "Linear")
local DEFAULT_DIRECTION = E("EasingDirection", "Out") or E("EasingDirection", "In")

local function Tween(inst, time, props, style, direction, delay)
	-- a missing easing style/direction simply falls back to another one; if a tween cannot be
	-- created at all, the end state is applied immediately so the UI never gets stuck mid-way
	local ok, t = pcall(function()
		local info = TweenInfo.new(time, style or DEFAULT_EASING, direction or DEFAULT_DIRECTION, 0, false, delay or 0)
		local tween = TweenService:Create(inst, info, props)
		tween:Play()
		return tween
	end)
	if ok then
		return t
	end
	for key, value in pairs(props) do
		if value ~= nil then
			pcall(function() inst[key] = value end)
		end
	end
	return nil
end

local function Spaced(text)
	-- "SYSTEM" -> "S Y S T E M" (the letter-spaced look of the NieR headers)
	local out = {}
	local lastWasSpace = true
	for i = 1, #text do
		local ch = text:sub(i, i)
		if ch == " " then
			if not lastWasSpace then
				out[#out + 1] = "  "
			end
			lastWasSpace = true
		else
			out[#out + 1] = ch
			if i ~= #text then
				out[#out + 1] = " "
			end
			lastWasSpace = false
		end
	end
	return table.concat(out)
end

local function Hex(color)
	return string.format("%02X%02X%02X",
		math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end

local function ApplyFont(label)
	local font = NierUI.Theme.Font
	if typeof(font) == "Font" then
		label.FontFace = font
	elseif font ~= nil then
		label.Font = font
	end
end

-- Auto-sizing (needed for paragraphs, dropdowns, dialogs). nil when the enum is unavailable;
-- those elements then compute their heights manually.
local AUTOSIZE_Y = E("AutomaticSize", "Y")

-- Input classification. Falls back to comparing the enum item's Name when the
-- executor's Enum table lacks the UserInputType / KeyCode items we expect.
local function InputTypeName(input)
	local t = input.UserInputType
	return t ~= nil and t.Name or ""
end
local function IsPrimary(input)
	local name = InputTypeName(input)
	return name == "MouseButton1" or name == "Touch"
end
local function IsMovement(input)
	local name = InputTypeName(input)
	return name == "MouseMovement" or name == "Touch"
end
local function IsKeyboard(input)
	return InputTypeName(input) == "Keyboard"
end
local function IsKey(input, keyName)
	local code = input.KeyCode
	return code ~= nil and code.Name == keyName
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Defensive event connections. Some executors build the Roblox API from an
-- incomplete dump, so an event may simply not exist on a given class
-- (e.g. "Activated is not a valid member of CanvasGroup"). These helpers try the
-- expected member first and fall back to another mechanism instead of erroring.
-- ─────────────────────────────────────────────────────────────────────────────
local function EmptyConnection()
	return { Connected = false, Disconnect = function() end }
end

local function SafeConnect(obj, eventName, fn)
	local ok, conn = pcall(function()
		return obj[eventName]:Connect(fn)
	end)
	if ok and conn then
		return conn
	end
	return EmptyConnection()
end

local function SafePropertyChanged(obj, propName, fn)
	local ok, conn = pcall(function()
		return obj:GetPropertyChangedSignal(propName):Connect(fn)
	end)
	if ok and conn then
		return conn
	end
	return EmptyConnection()
end

-- Usable screen area (the Roblox top bar is excluded on phones). Falls back to 36 / 0.
local function ScreenInsets()
	local top, bottom = 36, 0
	pcall(function()
		local topLeft, bottomRight = GuiService:GetGuiInset()
		if topLeft then top = topLeft.Y end
		if bottomRight then bottom = bottomRight.Y end
	end)
	return top, bottom
end

local function Inside(obj, position)
	local okPos, origin = pcall(function() return obj.AbsolutePosition end)
	local okSize, size = pcall(function() return obj.AbsoluteSize end)
	if not (okPos and okSize and origin and size) then
		return false
	end
	return position.X >= origin.X and position.X <= origin.X + size.X and position.Y >= origin.Y and position.Y <= origin.Y + size.Y
end

-- fn(input) when a press starts on obj. Falls back to hit-testing global input.
local function OnPress(obj, fn)
	local ok, conn = pcall(function()
		return obj.InputBegan:Connect(fn)
	end)
	if ok and conn then
		return conn
	end
	return SafeConnect(UserInputService, "InputBegan", function(input)
		if IsPrimary(input) and Inside(obj, input.Position) then
			fn(input)
		end
	end)
end

-- Fires fn when obj is clicked / tapped. Tries, in order: Activated, MouseButton1Click,
-- press+release through InputBegan/InputEnded, and finally hit-testing global input.
local function OnActivated(obj, fn)
	local ok, conn = pcall(function()
		return obj.Activated:Connect(fn)
	end)
	if ok and conn then
		return conn
	end
	ok, conn = pcall(function()
		return obj.MouseButton1Click:Connect(fn)
	end)
	if ok and conn then
		return conn
	end
	local okBegan, began = pcall(function() return obj.InputBegan end)
	local okEnded, ended = pcall(function() return obj.InputEnded end)
	if okBegan and okEnded and began and ended then
		local pressed = false
		local c1 = began:Connect(function(input)
			if IsPrimary(input) then
				pressed = true
			end
		end)
		local c2 = ended:Connect(function(input)
			if pressed and IsPrimary(input) then
				pressed = false
				fn()
			end
		end)
		return {
			Connected = true,
			Disconnect = function()
				Disconnect(c1)
				Disconnect(c2)
			end,
		}
	end
	-- last resort: watch global input and test whether the press lands inside the object.
	-- Like Roblox, a press on an Active child (a button, a list...) is handled by that child
	-- instead, so it must not count as a click on this object.
	local function inside(position)
		if not Inside(obj, position) then
			return false
		end
		local ok, descendants = pcall(function() return obj:GetDescendants() end)
		if ok and descendants then
			for _, descendant in ipairs(descendants) do
				local okActive, active = pcall(function() return descendant.Active end)
				if okActive and active and Inside(descendant, position) then
					return false
				end
			end
		end
		return true
	end
	local pressed = false
	local c1 = SafeConnect(UserInputService, "InputBegan", function(input)
		if IsPrimary(input) and inside(input.Position) then
			pressed = true
		end
	end)
	local c2 = SafeConnect(UserInputService, "InputEnded", function(input)
		if pressed and IsPrimary(input) then
			pressed = false
			if inside(input.Position) then
				fn()
			end
		end
	end)
	return {
			Connected = true,
			Disconnect = function()
				Disconnect(c1)
				Disconnect(c2)
			end,
		}
end

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then
		return
	end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[NierUI] callback error: " .. tostring(err))
	end
end

local function Disconnect(conn)
	if conn then
		pcall(function() conn:Disconnect() end)
	end
end

local function IsGroup(obj)
	return obj ~= nil and obj:IsA("CanvasGroup")
end

-- Typewriter effect -----------------------------------------------------------
local TypewriterTokens = setmetatable({}, { __mode = "k" })

local function TypewriteStop(label)
	TypewriterTokens[label] = nil
	if GRAPHEMES_SUPPORTED then
		label.MaxVisibleGraphemes = -1
	end
end

-- Types `text` into `label`. opts: Speed (chars/sec), OnTick (called every 3rd char).
-- Returns a function that finishes the effect immediately.
local function Typewrite(label, text, opts)
	opts = opts or {}
	local speed = opts.Speed or 45
	local token = {}
	TypewriterTokens[label] = token
	label.Text = text
	if GRAPHEMES_SUPPORTED then
		label.MaxVisibleGraphemes = 0
	end
	local count = utf8.len(text) or #text
	taskSpawn(function()
		for i = 0, count do
			if TypewriterTokens[label] ~= token then
				return
			end
			if GRAPHEMES_SUPPORTED then
				label.MaxVisibleGraphemes = i
			end
			if opts.OnTick and i > 0 and i % 3 == 0 then
				opts.OnTick()
			end
			taskWait(1 / speed)
		end
		if TypewriterTokens[label] == token and GRAPHEMES_SUPPORTED then
			label.MaxVisibleGraphemes = -1
		end
	end)
	return function()
		TypewriteStop(label)
	end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Sounds
-- ─────────────────────────────────────────────────────────────────────────────
local Sounds = {}
local soundFolder = nil

local function NormalizeSoundId(id)
	if type(id) == "number" then
		return "rbxassetid://" .. id
	end
	return id
end

function Sounds.Create(name)
	if not soundFolder then
		return
	end
	local id = NierUI.Sounds[name]
	local existing = soundFolder:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	if id == nil then
		return
	end
	New("Sound", { Name = name, SoundId = NormalizeSoundId(id), Volume = 1 }, soundFolder)
end

function Sounds.Init(parent)
	soundFolder = New("Folder", { Name = "NierUI_Sounds" }, parent)
	for name in pairs(NierUI.Sounds) do
		Sounds.Create(name)
	end
	taskSpawn(function()
		local list = soundFolder:GetChildren()
		pcall(function() ContentProvider:PreloadAsync(list) end)
	end)
end

function Sounds.Play(name, mult)
	if not NierUI.Settings.SoundEnabled or not soundFolder or NierUI.Unloaded then
		return
	end
	local template = soundFolder:FindFirstChild(name)
	if not template then
		return
	end
	local def = SoundDef[name] or {}
	local s = template:Clone()
	s.Volume = NierUI.Settings.Volume * (def.Volume or 1) * (mult or 1)
	s.PlaybackSpeed = def.Speed or 1
	s.Parent = soundFolder
	local done = false
	local function cleanup()
		if done then
			return
		end
		done = true
		pcall(function() s:Destroy() end)
	end
	pcall(function() s.Ended:Once(cleanup) end)
	s:Play()
	taskDelay(8, cleanup)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Shared state
-- ─────────────────────────────────────────────────────────────────────────────
local Gui, NotifyHolder, GuiFolder = nil, nil, nil
local GlobalConns = {}
local Painters = {}                 -- element -> function(theme)
local AllElements = {}              -- array of all elements with config values
local ActivePopup = nil             -- { Layer = Frame, Close = fn }
local KeybindElements = {}          -- array of keybind elements
local ListeningKeybind = nil        -- keybind element currently waiting for a key
local CurrentDialog = nil
local BootOverlay = nil
local Toasts = {}
local OnInputBegan, RunBoot -- defined in the overlay/input section

local Window, Tab, Element = {}, {}, {}
Window.__index, Tab.__index, Element.__index = Window, Tab, Element

local function RegisterPainter(el, fn)
	Painters[el] = fn
	fn(NierUI.Theme)
end

local function ClosePopup()
	local popup = ActivePopup
	if not popup then
		return
	end
	ActivePopup = nil
	pcall(popup.Close)
end

local function RegisterPopup(popup)
	ClosePopup()
	ActivePopup = popup
end

local function KeyName(key)
	if key == nil then
		return "None"
	end
	if typeof(key) == "EnumItem" then
		return key.Name
	end
	return tostring(key)
end

local function FormatNumber(value, step)
	if step and step < 1 then
		local decimals = math.max(1, math.min(4, math.ceil(-math.log10(step))))
		return string.format("%." .. decimals .. "f", value)
	elseif step then
		return string.format("%d", math.floor(value + 0.5))
	end
	return tostring(value)
end

local function ResolveGuiParent()
	local candidates = {}
	pcall(function()
		if type(gethui) == "function" then
			local h = gethui()
			if h then
				table.insert(candidates, h)
			end
		end
	end)
	pcall(function() table.insert(candidates, game:GetService("CoreGui")) end)
	if LocalPlayer then
		pcall(function()
			local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
			if pg then
				table.insert(candidates, pg)
			end
		end)
	end
	for _, parent in ipairs(candidates) do
		-- probe: can we create a folder and a ScreenGui under this container?
		local ok = pcall(function()
			local f = Instance.new("Folder")
			f.Name = "NierUI_probe"
			f.Parent = parent
			local g = Instance.new("ScreenGui")
			g.Parent = f
			f:Destroy()
		end)
		if ok then
			return parent
		end
	end
	warn("[NierUI] Could not find a parent for the GUI (gethui / CoreGui / PlayerGui all failed)")
	return nil
end

local function BuildRoot()
	local parent = ResolveGuiParent()
	if parent then
		-- our own container, so unloading never touches anything we did not create
		local ok, folder = pcall(function()
			local f = Instance.new("Folder")
			f.Name = "NierUI"
			f.Parent = parent
			return f
		end)
		if ok then
			parent = folder
		end
	end
	Gui = New("ScreenGui", {
		Name = "NierUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000,
		ZIndexBehavior = E("ZIndexBehavior", "Sibling"),
	})
	Gui.Parent = parent
	GuiFolder = parent
	Sounds.Init(Gui)
	local insetTop = ScreenInsets()
	NotifyHolder = New("Frame", {
		Name = "Notifications", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, insetTop + 24), Size = UDim2.fromOffset(340, 0),
	}, Gui)
	table.insert(GlobalConns, SafeConnect(UserInputService, "InputBegan", function(input, gameProcessed)
		OnInputBegan(input, gameProcessed)
	end))
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Window
-- ─────────────────────────────────────────────────────────────────────────────
local TITLE_HEIGHT = 48
local FOOTER_HEIGHT = 30
local TAB_COLUMN_WIDTH = 204

function Window:_on(obj, eventName, fn)
	local conn = SafeConnect(obj, eventName, fn)
	table.insert(self._conns, conn)
	return conn
end

function Window:Press(obj, fn)
	local conn = OnPress(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Window:_activated(obj, fn)
	local conn = OnActivated(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Window:_iconButton(name, position)
	local theme = NierUI.Theme
	local button = New("TextButton", {
		Name = name, AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
		AnchorPoint = Vector2.new(1, 0.5), Position = position, Size = UDim2.fromOffset(26, 26), Active = true,
	}, self.TitleBar)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, button)
	local stroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 1, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, button)
	self:_on(button, "MouseEnter", function()
		Tween(stroke, 0.15, { Transparency = 0.2 })
		Tween(button, 0.15, { BackgroundTransparency = 0.9 })
		if NierUI.Settings.HoverSounds then Sounds.Play("Hover") end
	end)
	self:_on(button, "MouseLeave", function()
		Tween(stroke, 0.15, { Transparency = 1 })
		Tween(button, 0.15, { BackgroundTransparency = 1 })
	end)
	RegisterPainter(button, function(t)
		stroke.Color = t.Accent
		for _, child in ipairs(button:GetChildren()) do
			if child:IsA("Frame") then child.BackgroundColor3 = t.Text end
		end
	end)
	table.insert(self._painterKeys, button)
	return button
end

local function MakeHalftone(parent, painterKeys, options)
	-- 8x8 grid of tiny squares: the halftone motif used across the NieR menus
	local theme = NierUI.Theme
	options = options or {}
	local size = options.Size or 48
	local holder = New("Frame", {
		Name = "Halftone", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = options.Anchor or Vector2.new(1, 0), Position = options.Position or UDim2.new(1, -20, 0, 12),
		Size = UDim2.fromOffset(size, size),
	}, parent)
	local squares = {}
	local squareSize, gap = options.Square or 3, options.Gap or 6
	local rows = math.max(1, math.floor(size / gap))
	for row = 0, rows - 1 do
		for col = 0, rows - 1 do
			local square = New("Frame", {
				BackgroundColor3 = theme.Accent, BackgroundTransparency = 0.35 + (row + col) * 0.045, BorderSizePixel = 0,
				Size = UDim2.fromOffset(squareSize, squareSize), Position = UDim2.fromOffset(col * gap, row * gap),
			}, holder)
			squares[#squares + 1] = square
		end
	end
	RegisterPainter(holder, function(t)
		for _, square in ipairs(squares) do square.BackgroundColor3 = t.Accent end
	end)
	painterKeys[#painterKeys + 1] = holder
	return holder, squares
end

-- Faint horizontal scanlines tiled down the whole window (no image assets needed)
local function MakeScanlines(parent, height, painterKeys)
	local theme = NierUI.Theme
	local holder = New("Frame", { Name = "Scanlines", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0 }, parent)
	New("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = E("SortType", "LayoutOrder") }, holder)
	-- one 40px tile = 10 soft stripes; a NumberSequence allows 20 keypoints
	local keypoints = {}
	for i = 0, 19 do
		keypoints[#keypoints + 1] = NumberSequenceKeypoint.new(i / 19, (i % 2 == 0) and 0 or 1)
	end
	local sequence = NumberSequence.new(keypoints)
	local tiles = {}
	local count = math.max(1, math.ceil(height / 40))
	for i = 1, count do
		local tile = New("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i, ZIndex = 0,
		}, holder)
		New("UIGradient", { Rotation = 90, Transparency = sequence }, tile)
		tiles[#tiles + 1] = tile
	end
	RegisterPainter(holder, function(t)
		holder.Visible = (t.ScanlineTransparency or 1) < 1
		for _, tile in ipairs(tiles) do
			tile.BackgroundTransparency = t.ScanlineTransparency or 1
		end
	end)
	painterKeys[#painterKeys + 1] = holder
	return holder
end

function Window:_updateKeybindHint()
	local key = KeyName(NierUI.Settings.Keybind):upper()
	if key == "None" then
		self.KeybindHint.Text = ""
	else
		self.KeybindHint.Text = string.format("[%s]  MENU", key)
	end
	self:_updateFooter()
end

function Window:_updateFooter()
	self.Footer.Text = "[ESC]  BACK"
end

function Window:_updateNumeral(tab, instant)
	local index = table.find(self._tabs, tab) or 1
	self.Numeral.Text = string.format("%02d", index)
	if instant then
		self.Numeral.TextTransparency = 0.92
		self.Numeral.Position = UDim2.new(1, -22, 0, 2)
	else
		self.Numeral.TextTransparency = 1
		self.Numeral.Position = UDim2.new(1, -10, 0, 2)
		Tween(self.Numeral, 0.4, { TextTransparency = 0.92 })
		Tween(self.Numeral, 0.5, { Position = UDim2.new(1, -22, 0, 2) })
	end
end

function Window:_updateScale()
	if not Gui or not self.Root then
		return
	end
	local vw, vh = Gui.AbsoluteSize.X, Gui.AbsoluteSize.Y
	local scale = 1
	if NierUI.Settings.AutoScale and vw > 0 and vh > 0 then
		scale = math.clamp(math.min(vw / (self._width + 100), vh / (self._height + 90)), NierUI.Settings.MinScale, NierUI.Settings.MaxScale)
	end
	self._targetScale = scale
	if not self._open then
		self.Scale.Scale = scale
	else
		Tween(self.Scale, 0.25, { Scale = scale })
	end
end

function Window:_setupDrag()
	if not NierUI.Settings.Draggable then
		return
	end
	local dragging = false
	local moveConn, endConn
	self:Press(self.TitleBar, function(input)
		if not IsPrimary(input) then
			return
		end
		dragging = true
		local start = input.Position
		local startPosition = self.Root.Position
		Disconnect(moveConn)
		Disconnect(endConn)
		moveConn = SafeConnect(UserInputService, "InputChanged", function(move)
			if not dragging then
				return
			end
			if IsMovement(move) then
				local delta = move.Position - start
				local scale = self.Scale.Scale
				if scale <= 0 then scale = 1 end
				self.Root.Position = startPosition + UDim2.fromOffset(delta.X / scale, delta.Y / scale)
			end
		end)
		endConn = SafeConnect(UserInputService, "InputEnded", function(move)
			if IsPrimary(move) then
				dragging = false
				Disconnect(moveConn)
				Disconnect(endConn)
			end
		end)
	end)
end

function NierUI:CreateWindow(config)
	config = config or {}
	if NierUI.Unloaded then
		warn("[NierUI] The library has been unloaded; create a new instance instead")
		return nil
	end
	if NierUI.Window then
		NierUI.Window:Destroy()
	end
	if not Gui then
		BuildRoot()
	end

	local self = setmetatable({}, Window)
	NierUI.Window = self
	local theme = NierUI.Theme
	self.Title = config.Title or "NIER"
	self.SubTitle = config.SubTitle or ("NierUI v" .. NierUI.Version)
	self._open = false
	self._destroyed = false
	self._tabs = {}
	self._tabsByName = {}
	self._current = nil
	self._conns = {}
	self._painterKeys = {}
	self._width = config.Width or theme.WindowWidth
	self._height = config.Height or theme.WindowHeight
	local W, H = self._width, self._height
	local insetTop, insetBottom = ScreenInsets()

	-- Dims the game behind the window while it is open
	self.Backdrop = New("Frame", {
		Name = "Backdrop", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), ZIndex = 0,
	}, Gui)

	-- Root (a CanvasGroup so the whole window fades/scales as one unit), centred in the usable area
	self.Root = New(CanvasGroupClass, {
		Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, (insetTop - insetBottom) / 2),
		Size = UDim2.fromOffset(W, H), BackgroundColor3 = theme.Background, BackgroundTransparency = theme.BackgroundTransparency,
		BorderSizePixel = 0, ClipsDescendants = true, Visible = false, ZIndex = 1,
	}, Gui)
	if IsGroup(self.Root) then
		self.Root.GroupTransparency = 1
	end
	New("UICorner", { CornerRadius = UDim.new(0, theme.CornerRadius) }, self.Root)
	self.Border = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = theme.BorderTransparency, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, self.Root)
	self.Scale = New("UIScale", { Scale = 1 }, self.Root)

	-- Soft vertical gradient behind everything, then faint scanlines
	-- UIGradient multiplies the frame's background colour, so the carrier is white and only as transparent as the window itself
	local gradient = New("Frame", {
		Name = "Gradient", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = theme.BackgroundTransparency,
		BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0,
	}, self.Root)
	local backdropGradient = New("UIGradient", { Rotation = 90 }, gradient)
	self.Scanlines = MakeScanlines(self.Root, H, self._painterKeys)

	-- Tinted tab column
	self.ColumnTint = New("Frame", {
		Name = "ColumnTint", BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.25, BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0), Size = UDim2.new(0, TAB_COLUMN_WIDTH, 1, -FOOTER_HEIGHT), ZIndex = 0,
	}, self.Root)

	-- Title bar
	self.TitleBar = New("Frame", {
		Name = "TitleBar", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
		Active = NierUI.Settings.Draggable, ZIndex = 2,
	}, self.Root)
	-- thick short accent at the very top-left, under the title
	self.TopAccent = New("Frame", {
		Name = "TopAccent", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		Position = UDim2.new(0, 22, 0, 10), Size = UDim2.fromOffset(28, 2), ZIndex = 2,
	}, self.TitleBar)
	self.TitleSquare = New("Frame", {
		Name = "TitleSquare", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		Size = UDim2.fromOffset(6, 6), Position = UDim2.new(0, 22, 0.5, 7), ZIndex = 2,
	}, self.TitleBar)
	self.TitleLabel = New("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, Position = UDim2.new(0, 40, 0, 0), Size = UDim2.new(1, -200, 1, 0),
		TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Center"), TextSize = 17,
		TextColor3 = theme.Text, Text = Spaced(self.Title), TextTruncate = E("TextTruncate", "AtEnd"), ZIndex = 2,
	}, self.TitleBar)
	ApplyFont(self.TitleLabel)
	self.SubLabel = New("TextLabel", {
		Name = "SubTitle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 1, -FOOTER_HEIGHT),
		Size = UDim2.fromOffset(240, FOOTER_HEIGHT), TextXAlignment = E("TextXAlignment", "Right"),
		TextYAlignment = E("TextYAlignment", "Center"), TextSize = 11, TextColor3 = theme.Accent2, Text = self.SubTitle, ZIndex = 2,
	}, self.Root)
	ApplyFont(self.SubLabel)

	-- layout from the right edge: halftone (48px) | close | minimize
	self.CloseButton = self:_iconButton("Close", UDim2.new(1, -86, 0.5, 0))
	self.MinimizeButton = self:_iconButton("Minimize", UDim2.new(1, -118, 0.5, 0))
	-- Glyphs drawn with frames so no image assets are needed
	New("Frame", {
		BackgroundColor3 = theme.Text, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 1),
	}, self.MinimizeButton)
	for _, rotation in ipairs({ 45, -45 }) do
		New("Frame", {
			BackgroundColor3 = theme.Text, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(11, 1), Rotation = rotation,
		}, self.CloseButton)
	end

	-- Rules
	self.Lines = {}
	local function Rule(name, position, size)
		local line = New("Frame", {
			Name = name, BackgroundColor3 = theme.Line, BackgroundTransparency = theme.LineTransparency, BorderSizePixel = 0,
			Position = position, Size = size, ZIndex = 2,
		}, self.Root)
		self.Lines[#self.Lines + 1] = line
		return line
	end
	self.TitleRule = Rule("TitleLine", UDim2.new(0, 22, 0, TITLE_HEIGHT), UDim2.new(1, -22, 0, 1))
	Rule("ColumnLine", UDim2.new(0, TAB_COLUMN_WIDTH, 0, TITLE_HEIGHT + 1), UDim2.new(0, 1, 1, -(TITLE_HEIGHT + FOOTER_HEIGHT + 2)))
	Rule("FooterLine", UDim2.new(0, 22, 1, -FOOTER_HEIGHT), UDim2.new(1, -22, 0, 1))
	self.Halftone, self.HalftoneSquares = MakeHalftone(self.Root, self._painterKeys)

	-- Tab column
	self.TabColumn = New("Frame", {
		Name = "TabColumn", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, TITLE_HEIGHT + 1), Size = UDim2.new(0, TAB_COLUMN_WIDTH, 1, -(TITLE_HEIGHT + FOOTER_HEIGHT + 2)),
		ClipsDescendants = true, ZIndex = 2,
	}, self.Root)
	self.TabList = New("Frame", {
		Name = "TabList", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.new(0, 24, 0, 14), Size = UDim2.new(1, -20, 1, -44),
	}, self.TabColumn)
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = E("SortType", "LayoutOrder") }, self.TabList)
	self.KeybindHint = New("TextLabel", {
		Name = "KeybindHint", BackgroundTransparency = 1, Position = UDim2.new(0, 24, 1, -26), Size = UDim2.new(1, -30, 0, 14),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 11, TextColor3 = theme.TextDim, Text = "", ZIndex = 2,
	}, self.TabColumn)
	ApplyFont(self.KeybindHint)

	-- Content area, with a large faint index numeral behind the rows
	self.Content = New("Frame", {
		Name = "Content", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.new(0, TAB_COLUMN_WIDTH + 1, 0, TITLE_HEIGHT + 1),
		Size = UDim2.new(1, -(TAB_COLUMN_WIDTH + 1), 1, -(TITLE_HEIGHT + FOOTER_HEIGHT + 2)), ClipsDescendants = true, ZIndex = 2,
	}, self.Root)
	self.Numeral = New("TextLabel", {
		Name = "Numeral", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -22, 0, 2),
		Size = UDim2.fromOffset(140, 96), TextXAlignment = E("TextXAlignment", "Right"), TextYAlignment = E("TextYAlignment", "Top"),
		TextSize = 76, TextColor3 = theme.Accent2, TextTransparency = 0.92, Text = "01", ZIndex = 0,
	}, self.Content)
	ApplyFont(self.Numeral)
	self.PopupLayer = New("Frame", {
		Name = "PopupLayer", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 50, Visible = false,
	}, self.Root)

	-- Footer
	self.Footer = New("TextLabel", {
		Name = "Footer", BackgroundTransparency = 1, Position = UDim2.new(0, 22, 1, -FOOTER_HEIGHT), Size = UDim2.new(1, -270, 0, FOOTER_HEIGHT),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 11, TextColor3 = theme.TextDim, Text = "", ZIndex = 2,
	}, self.Root)
	ApplyFont(self.Footer)
	self:_updateKeybindHint()

	-- Closed-state pill: what the user sees while the window is hidden
	self.Pill = New(CanvasGroupClass, {
		Name = "Pill", BackgroundColor3 = theme.Background, BackgroundTransparency = 0.05, BorderSizePixel = 0,
		Position = UDim2.new(0, 16, 0, insetTop + 16), Size = UDim2.fromOffset(158, 34), Visible = false, Active = true, ZIndex = 2,
	}, Gui)
	New("UICorner", { CornerRadius = UDim.new(0, 8) }, self.Pill)
	self.PillStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.6, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, self.Pill)
	New("Frame", { BackgroundColor3 = theme.Accent, BorderSizePixel = 0, Position = UDim2.new(0, 14, 0.5, -4), Size = UDim2.fromOffset(8, 8) }, self.Pill)
	self.PillLabel = New("TextLabel", {
		Name = "PillLabel", BackgroundTransparency = 1, Position = UDim2.new(0, 30, 0, 0), Size = UDim2.new(1, -40, 1, 0),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 13, TextColor3 = theme.Text, Text = self.Title, TextTruncate = E("TextTruncate", "AtEnd"),
	}, self.Pill)
	ApplyFont(self.PillLabel)
	self.PillScale = New("UIScale", { Scale = 1 }, self.Pill)

	-- Connections
	self:_activated(self.MinimizeButton, function() self:Close() end)
	self:_activated(self.CloseButton, function() self:_requestUnload() end)
	self:_activated(self.Pill, function() self:Open() end)
	self:_on(self.Pill, "MouseEnter", function() Tween(self.PillStroke, 0.15, { Transparency = 0.15 }) end)
	self:_on(self.Pill, "MouseLeave", function() Tween(self.PillStroke, 0.15, { Transparency = 0.6 }) end)
	table.insert(self._conns, SafePropertyChanged(Gui, "AbsoluteSize", function() self:_updateScale() end))
	self:_setupDrag()

	RegisterPainter(self, function(t)
		self.Root.BackgroundColor3 = t.Background
		self.Root.BackgroundTransparency = t.BackgroundTransparency
		self.Border.Color = t.Accent
		self.Border.Transparency = t.BorderTransparency
		backdropGradient.Color = ColorSequence.new(t.Background:Lerp(Color3.new(1, 1, 1), 0.05), t.Background:Lerp(Color3.new(0, 0, 0), 0.12))
		self.ColumnTint.BackgroundColor3 = t.Panel
		self.TopAccent.BackgroundColor3 = t.Accent
		self.TitleSquare.BackgroundColor3 = t.Accent
		self.TitleLabel.TextColor3 = t.Text
		self.SubLabel.TextColor3 = t.Accent2
		for _, line in ipairs(self.Lines) do
			line.BackgroundColor3 = t.Line
			line.BackgroundTransparency = t.LineTransparency
		end
		self.KeybindHint.TextColor3 = t.TextDim
		self.Footer.TextColor3 = t.TextDim
		self.Numeral.TextColor3 = t.Accent2
		self.Pill.BackgroundColor3 = t.Background
		self.PillStroke.Color = t.Accent
		self.PillLabel.TextColor3 = t.Text
		ApplyFont(self.TitleLabel)
		ApplyFont(self.SubLabel)
		ApplyFont(self.KeybindHint)
		ApplyFont(self.Footer)
		ApplyFont(self.PillLabel)
		ApplyFont(self.Numeral)
	end)
	table.insert(self._painterKeys, self)

	self:_updateScale()

	local openNow = config.OpenOnStart
	if openNow == nil then
		openNow = NierUI.Settings.OpenOnStart
	end
	local boot = config.Boot
	if boot == nil then
		boot = NierUI.Settings.BootSequence
	end
	if boot then
		RunBoot(function()
			if self._destroyed then
				return
			end
			if openNow then
				self:Open()
			else
				self:ShowPill()
			end
		end)
	else
		if openNow then
			self:Open()
		else
			self:ShowPill()
		end
	end
	return self
end

function Window:ShowPill()
	if self.Pill.Visible then
		return
	end
	self.Pill.Visible = true
	self.PillScale.Scale = 0.85
	Tween(self.PillScale, 0.3, { Scale = 1 }, E("EasingStyle", "Back"), E("EasingDirection", "Out"))
	if IsGroup(self.Pill) then
		self.Pill.GroupTransparency = 1
		Tween(self.Pill, 0.25, { GroupTransparency = 0 })
	end
end

function Window:HidePill()
	if not self.Pill.Visible then
		return
	end
	local function finish()
		if self._open then
			self.Pill.Visible = false
		end
	end
	if IsGroup(self.Pill) then
		Tween(self.Pill, 0.18, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
		taskDelay(0.18, finish)
	else
		finish()
	end
end

function Window:IsOpen()
	return self._open
end

function Window:Open()
	if self._open or self._destroyed or NierUI.Unloaded then
		return
	end
	self._open = true
	Sounds.Play("Open")
	ClosePopup()
	self.Root.Visible = true
	if IsGroup(self.Root) then
		self.Root.GroupTransparency = 1
		Tween(self.Root, 0.35, { GroupTransparency = 0 })
	end
	-- the frame draws itself: border and title rule sweep in
	self.Border.Transparency = 1
	Tween(self.Border, 0.6, { Transparency = NierUI.Theme.BorderTransparency })
	self.TitleRule.Size = UDim2.new(0, 0, 0, 1)
	Tween(self.TitleRule, 0.5, { Size = UDim2.new(1, -22, 0, 1) }, nil, nil, 0.1)
	-- dim the game behind the window
	local dim = NierUI.Settings.BackdropTransparency
	self.Backdrop.Visible = dim < 1
	Tween(self.Backdrop, 0.35, { BackgroundTransparency = dim })
	self.Scale.Scale = 0.93
	Tween(self.Scale, 0.45, { Scale = self._targetScale }, E("EasingStyle", "Back"), E("EasingDirection", "Out"))
	self:HidePill()
	-- halftone squares cascade in
	for i, square in ipairs(self.HalftoneSquares or {}) do
		square.Visible = false
		taskDelay(0.05 + i * 0.012, function()
			if not self._destroyed and self._open then square.Visible = true end
		end)
	end
	for i, tab in ipairs(self._tabs) do
		tab:FadeIn(0.08 + (i - 1) * 0.04)
	end
	if self._current then
		self._current:Reveal()
		self:_updateNumeral(self._current, false)
	end
	Typewrite(self.TitleLabel, Spaced(self.Title), { Speed = 24 })
end

function Window:Close()
	if not self._open or self._destroyed then
		return
	end
	self._open = false
	Sounds.Play("Close")
	ClosePopup()
	Tween(self.Backdrop, 0.25, { BackgroundTransparency = 1 })
	if IsGroup(self.Root) then
		Tween(self.Root, 0.22, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	end
	Tween(self.Scale, 0.22, { Scale = (self._targetScale or 1) * 0.95 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	local token = self
	taskDelay(0.22, function()
		if not token._open then
			token.Root.Visible = false
			token.Backdrop.Visible = false
			token.Scale.Scale = token._targetScale
		end
	end)
	self:ShowPill()
end

function Window:Toggle()
	if self._open then
		self:Close()
	else
		self:Open()
	end
end

function Window:SetTitle(title)
	self.Title = title or self.Title
	self.TitleLabel.Text = Spaced(self.Title)
	self.PillLabel.Text = self.Title
end

function Window:CreateTab(name)
	return Tab.new(self, name)
end

function Window:GetTab(name)
	return self._tabsByName[name]
end

function Window:SelectTab(tab, instant)
	if typeof(tab) == "string" then
		tab = self._tabsByName[tab]
	elseif type(tab) == "number" then
		tab = self._tabs[tab]
	end
	if not tab or tab.Window ~= self or tab._destroyed then
		return
	end
	if tab == self._current then
		return
	end
	local previous = self._current
	self._current = tab
	self._pageToken = (self._pageToken or 0) + 1
	local token = self._pageToken
	if previous then
		previous:Deactivate(instant)
	end
	tab:Activate(instant, token)
	self:_updateNumeral(tab, instant)
	if not instant then
		Sounds.Play("Tab")
	end
end

function Window:_requestUnload()
	NierUI:Dialog({
		Title = "UNLOAD",
		Message = "Unload the interface? Every tab and setting will be removed.",
		Type = "Warning",
		Options = { "Confirm", "Cancel" },
		Callback = function(choice)
			if choice == "Confirm" then
				NierUI:Destroy()
			end
		end,
	})
end

function Window:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	ClosePopup()
	for _, tab in ipairs(self._tabs) do
		tab:Destroy()
	end
	self._tabs = {}
	for _, conn in ipairs(self._conns) do
		Disconnect(conn)
	end
	self._conns = {}
	for _, key in ipairs(self._painterKeys) do
		Painters[key] = nil
	end
	if self.Root then
		pcall(function() self.Root:Destroy() end)
	end
	if self.Pill then
		pcall(function() self.Pill:Destroy() end)
	end
	if self.Backdrop then
		pcall(function() self.Backdrop:Destroy() end)
	end
	TypewriteStop(self.TitleLabel)
	if NierUI.Window == self then
		NierUI.Window = nil
	end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Drag helper: calls onMove(position) while the primary button is held
-- ─────────────────────────────────────────────────────────────────────────────
local function BeginDrag(onMove, onEnd)
	local moveConn, endConn
	moveConn = SafeConnect(UserInputService, "InputChanged", function(move)
		if IsMovement(move) then
			onMove(move.Position)
		end
	end)
	endConn = SafeConnect(UserInputService, "InputEnded", function(move)
		if IsPrimary(move) then
			Disconnect(moveConn)
			Disconnect(endConn)
			if onEnd then
				onEnd()
			end
		end
	end)
	return function()
		Disconnect(moveConn)
		Disconnect(endConn)
	end
end


-- ─────────────────────────────────────────────────────────────────────────────
-- Element base class
-- ─────────────────────────────────────────────────────────────────────────────
function Element.new(kind, tab)
	local el = setmetatable({}, Element)
	el.Type = kind
	el.Tab = tab
	el.Destroyed = false
	el._conns = {}
	el.Value = nil
	el.Name = ""
	el._id = nil
	return el
end

function Element:Connect(signal, fn)
	local ok, conn = pcall(function() return signal:Connect(fn) end)
	if not ok then
		return EmptyConnection()
	end
	table.insert(self._conns, conn)
	return conn
end

function Element:On(obj, eventName, fn)
	local conn = SafeConnect(obj, eventName, fn)
	table.insert(self._conns, conn)
	return conn
end

function Element:Activated(obj, fn)
	local conn = OnActivated(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Element:Press(obj, fn)
	local conn = OnPress(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Element:Changed(obj, propName, fn)
	local conn = SafePropertyChanged(obj, propName, fn)
	table.insert(self._conns, conn)
	return conn
end

function Element:_register(config)
	config = config or {}
	if config.Flag ~= nil then
		self.Flag = config.Flag
	end
	if config.Name ~= nil then
		self.Name = tostring(config.Name)
	elseif config.Text ~= nil then
		self.Name = tostring(config.Text)
	end
	self._excludeFromConfig = config.ExcludeFromConfig == true
	self._id = (self.Tab and self.Tab.Name or "?") .. "/" .. tostring(config.Flag or config.Name or (self.Type .. (#AllElements + 1)))
	table.insert(AllElements, self)
	if self.Tab then
		table.insert(self.Tab._elements, self)
		self.Tab:_updateCanvas()
	end
end

-- Fallback canvas sizing for environments without AutomaticCanvasSize
function Tab:_updateCanvas()
	if AUTOSIZE_Y then
		return
	end
	local height = 32
	for _, el in ipairs(self._elements) do
		if not el.Destroyed and el.Root and el.Root.Visible then
			height += (el._height or el.Height or 30) + 3
		end
	end
	self.Scroll.CanvasSize = UDim2.new(0, 0, 0, height)
end

function Element:SetTitle(text)
	self.Name = text
	if self.TitleLabel then
		self.TitleLabel.Text = text
	end
end

function Element:SetVisible(visible)
	if self.Root then
		self.Root.Visible = visible and true or false
	end
end

function Element:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	for _, conn in ipairs(self._conns) do
		Disconnect(conn)
	end
	self._conns = {}
	Painters[self] = nil
	if self._isKeybind then
		local i = table.find(KeybindElements, self)
		if i then
			table.remove(KeybindElements, i)
		end
		if ListeningKeybind == self then
			ListeningKeybind = nil
		end
	end
	if ActivePopup and ActivePopup.Owner == self then
		ClosePopup()
	end
	if self.Root then
		pcall(function() self.Root:Destroy() end)
	end
	if self.Tab then
		local i = table.find(self.Tab._elements, self)
		if i then
			table.remove(self.Tab._elements, i)
		end
		self.Tab:_updateCanvas()
	end
	local j = table.find(AllElements, self)
	if j then
		table.remove(AllElements, j)
	end
	if self._onDestroy then
		self._onDestroy()
	end
end

-- Height-reveal animation used when a tab is shown
function Element:_reveal(delay)
	if not self.Height then
		self:_revealInstant()
		return
	end
	self.Root.Size = UDim2.new(1, 0, 0, 0)
	Tween(self.Root, 0.3, { Size = UDim2.new(1, 0, 0, self.Height) }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"), delay or 0)
end

function Element:_revealInstant()
	if self.Height then
		self.Root.Size = UDim2.new(1, 0, 0, self.Height)
	end
end

function Element:_showIfActive()
	local tab = self.Tab
	if tab and tab.Window and tab.Window._current == tab and tab.Window._open then
		self:_reveal(0.02)
	end
end

-- Hover / press behaviour shared by every interactive row
local function AttachHover(el, row, box, stroke, labels, headerOnly, restStroke)
	-- labels: array of { label = TextLabel, dim = boolean }
	-- auto-height rows (dropdowns: headerOnly) keep the selection box on their 30px header
	local expandedSize = UDim2.new(1, -4, 1, -4)
	local collapsedSize = UDim2.new(0, 0, 1, -4)
	if headerOnly then
		expandedSize = UDim2.new(1, -4, 0, 26)
		collapsedSize = UDim2.new(0, 0, 0, 26)
	end
	local okBullet, bullet = pcall(function() return row:FindFirstChild("Bullet") end)
	-- the title slides right from wherever the control placed it
	local titleRest = el.TitleLabel and el.TitleLabel.Position
	local function shifted(extra)
		if not titleRest then return UDim2.new(0, 10 + extra, 0, 0) end
		return UDim2.new(titleRest.X.Scale, titleRest.X.Offset + extra, titleRest.Y.Scale, titleRest.Y.Offset)
	end
	local function enter()
		Tween(box, 0.16, { Size = expandedSize, BackgroundTransparency = 0.94 })
		Tween(stroke, 0.16, { Transparency = 0.05 })
		-- the title slides right and a small square bullet appears, like the NieR menus
		if not headerOnly and el.TitleLabel then
			Tween(el.TitleLabel, 0.16, { Position = shifted(10) })
		end
		if okBullet and bullet then
			bullet.Visible = true
			bullet.Size = UDim2.fromOffset(0, 0)
			Tween(bullet, 0.16, { Size = UDim2.fromOffset(4, 4) })
		end
		if NierUI.Settings.HoverSounds then
			Sounds.Play("Hover")
		end
	end
	local function leave()
		Tween(box, 0.18, { Size = collapsedSize, BackgroundTransparency = 1 })
		Tween(stroke, 0.18, { Transparency = restStroke or 0.3 })
		if not headerOnly and el.TitleLabel then
			Tween(el.TitleLabel, 0.18, { Position = shifted(0) })
		end
		if okBullet and bullet then
			Tween(bullet, 0.12, { Size = UDim2.fromOffset(0, 0) })
			taskDelay(0.12, function()
				if not el.Destroyed and not el._hovering then bullet.Visible = false end
			end)
		end
	end
	el._hovering = false
	el._labels = labels
	el.Press = function()
		-- Inverted flash: beige fill with dark text for a moment
		box.BackgroundTransparency = 0
		for _, entry in ipairs(labels) do
			entry.label.TextColor3 = NierUI.Theme.AccentText
		end
		Sounds.Play("Click")
		taskDelay(0.07, function()
			if el.Destroyed then
				return
			end
			Tween(box, 0.12, { BackgroundTransparency = el._hovering and 0.94 or 1 })
			for _, entry in ipairs(labels) do
				entry.label.TextColor3 = entry.dim and NierUI.Theme.TextDim or NierUI.Theme.Text
			end
		end)
	end
	el:On(row, "MouseEnter", function()
		el._hovering = true
		enter()
	end)
	el:On(row, "MouseLeave", function()
		el._hovering = false
		leave()
	end)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Tab
-- ─────────────────────────────────────────────────────────────────────────────
local OPTION_HEIGHT = 24
local LIST_PADDING = 4

function Tab.new(window, name)
	local self = setmetatable({}, Tab)
	local theme = NierUI.Theme
	self.Name = name or ("Tab" .. (#window._tabs + 1))
	self.Window = window
	self._elements = {}
	self._order = 0
	self._destroyed = false
	self._conns = {}

	-- Button in the left column: an index numeral, the label, a marker square and an underline
	local index = #window._tabs + 1
	self.Button = New("TextButton", {
		Name = "TabButton", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 30), Text = "", Active = true, LayoutOrder = index,
	}, window.TabList)
	New("UICorner", { CornerRadius = UDim.new(0, 3) }, self.Button)
	self.ButtonHighlight = New("Frame", {
		Name = "Highlight", BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
	}, self.Button)
	self.Index = New("TextLabel", {
		Name = "Index", BackgroundTransparency = 1, Position = UDim2.new(0, 4, 0, 0), Size = UDim2.fromOffset(26, 30),
		TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Center"), TextSize = 11,
		TextColor3 = theme.Accent2, TextTransparency = 0.45, Text = string.format("%02d", index),
	}, self.Button)
	ApplyFont(self.Index)
	self.Label = New("TextLabel", {
		Name = "Label", BackgroundTransparency = 1, Position = UDim2.new(0, 32, 0, 0), Size = UDim2.new(1, -32, 1, 0),
		TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Center"), TextSize = 14,
		TextColor3 = theme.Text, TextTransparency = 0.5, Text = self.Name, TextTruncate = E("TextTruncate", "AtEnd"),
	}, self.Button)
	ApplyFont(self.Label)
	self.Marker = New("Frame", {
		Name = "Marker", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -14, 0.5, 0), Size = UDim2.fromOffset(3, 0),
	}, self.Button)
	self.Underline = New("Frame", {
		Name = "Underline", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		Position = UDim2.new(0, 32, 1, -6), Size = UDim2.fromOffset(0, 1),
	}, self.Button)

	-- Page: holds the scrolling list of elements
	self.Page = New(CanvasGroupClass, {
		Name = "Page", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(24, 0), Visible = false, ClipsDescendants = true,
	}, window.Content)
	if IsGroup(self.Page) then
		self.Page.GroupTransparency = 1
	end
	self.Scroll = New("ScrollingFrame", {
		Name = "Scroll", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = E("AutomaticSize", "Y"), ScrollBarThickness = 0,
		ScrollingDirection = E("ScrollingDirection", "Y"), ElasticBehavior = E("ElasticBehavior", "WhenScrollable"),
	}, self.Page)
	self.Layout = New("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = E("SortType", "LayoutOrder") }, self.Scroll)
	New("UIPadding", {
		PaddingTop = UDim.new(0, 16), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 14),
	}, self.Scroll)

	-- Custom scrollbar (thin beige thumb)
	self.Scrollbar = New("Frame", {
		Name = "Scrollbar", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 16), Size = UDim2.new(0, 3, 1, -32),
	}, self.Page)
	self.Thumb = New("Frame", {
		Name = "Thumb", BackgroundColor3 = theme.Accent, BackgroundTransparency = 0.45, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 30), Active = true,
	}, self.Scrollbar)

	local function updateThumb()
		local canvas = self.Scroll.AbsoluteCanvasSize.Y
		local windowSize = self.Scroll.AbsoluteWindowSize.Y
		local track = self.Scrollbar.AbsoluteSize.Y
		if canvas <= windowSize or track <= 0 then
			self.Thumb.Visible = false
			return
		end
		self.Thumb.Visible = true
		local height = math.max(24, track * windowSize / canvas)
		local maxScroll = canvas - windowSize
		local ratio = math.clamp(self.Scroll.CanvasPosition.Y / maxScroll, 0, 1)
		self.Thumb.Size = UDim2.new(1, 0, 0, height)
		self.Thumb.Position = UDim2.fromOffset(0, ratio * (track - height))
	end
	updateThumb()
	self:Changed(self.Scroll, "AbsoluteCanvasSize", updateThumb)
	self:Changed(self.Scroll, "AbsoluteWindowSize", updateThumb)
	self:Changed(self.Scroll, "CanvasPosition", updateThumb)
	self:Changed(self.Scrollbar, "AbsoluteSize", updateThumb)
	self:Press(self.Thumb, function(input)
		if not IsPrimary(input) then
			return
		end
		local start = input.Position.Y
		local startCanvas = self.Scroll.CanvasPosition.Y
		local track = self.Scrollbar.AbsoluteSize.Y
		local canvas = self.Scroll.AbsoluteCanvasSize.Y
		local windowSize = self.Scroll.AbsoluteWindowSize.Y
		local thumbHeight = self.Thumb.AbsoluteSize.Y
		local range = math.max(1, track - thumbHeight)
		BeginDrag(function(pos)
			local delta = pos.Y - start
			local maxScroll = canvas - windowSize
			self.Scroll.CanvasPosition = Vector2.new(0, math.clamp(startCanvas + delta / range * maxScroll, 0, maxScroll))
		end)
	end)

	self:Activated(self.Button,  function()
		window:SelectTab(self)
	end)
	self:On(self.Button, "MouseEnter", function()
		if window._current ~= self then
			Tween(self.Label, 0.15, { TextTransparency = 0.1 })
			Tween(self.ButtonHighlight, 0.15, { BackgroundTransparency = 0.94 })
			Tween(self.Underline, 0.15, { Size = UDim2.fromOffset(24, 1) })
		end
		if NierUI.Settings.HoverSounds then
			Sounds.Play("Hover")
		end
	end)
	self:On(self.Button, "MouseLeave", function()
		if window._current ~= self then
			Tween(self.Label, 0.15, { TextTransparency = 0.5 })
			Tween(self.ButtonHighlight, 0.15, { BackgroundTransparency = 1 })
			Tween(self.Underline, 0.15, { Size = UDim2.fromOffset(0, 1) })
		end
	end)

	RegisterPainter(self, function(t)
		self.Label.TextColor3 = t.Text
		self.Index.TextColor3 = t.Accent2
		self.Marker.BackgroundColor3 = t.Accent
		self.Underline.BackgroundColor3 = t.Accent
		self.ButtonHighlight.BackgroundColor3 = t.Accent
		self.Thumb.BackgroundColor3 = t.Accent
		ApplyFont(self.Label)
		ApplyFont(self.Index)
	end)

	table.insert(window._tabs, self)
	window._tabsByName[self.Name] = self
	if #window._tabs == 1 then
		window:SelectTab(self, true)
	end
	return self
end

function Tab:Connect(signal, fn)
	local ok, conn = pcall(function() return signal:Connect(fn) end)
	if not ok then
		return EmptyConnection()
	end
	table.insert(self._conns, conn)
	return conn
end

function Tab:On(obj, eventName, fn)
	local conn = SafeConnect(obj, eventName, fn)
	table.insert(self._conns, conn)
	return conn
end

function Tab:Activated(obj, fn)
	local conn = OnActivated(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Tab:Press(obj, fn)
	local conn = OnPress(obj, fn)
	table.insert(self._conns, conn)
	return conn
end

function Tab:Changed(obj, propName, fn)
	local conn = SafePropertyChanged(obj, propName, fn)
	table.insert(self._conns, conn)
	return conn
end

function Tab:SetTitle(name)
	self.Window._tabsByName[self.Name] = nil
	self.Name = name
	self.Label.Text = name
	self.Window._tabsByName[name] = self
end

function Tab:FadeIn(delay)
	if self._destroyed then
		return
	end
	self.Label.TextTransparency = 1
	if self.Window._current == self then
		Tween(self.Label, 0.25, { TextTransparency = 0 }, nil, nil, delay)
		Tween(self.Marker, 0.25, { Size = UDim2.fromOffset(3, 14) }, nil, nil, delay)
		Tween(self.Underline, 0.35, { Size = UDim2.fromOffset(56, 1) }, nil, nil, delay)
	else
		Tween(self.Label, 0.25, { TextTransparency = 0.5 }, nil, nil, delay)
	end
end

function Tab:IsActive()
	return self.Window._current == self
end

function Tab:Activate(instant, token)
	ClosePopup()
	local page = self.Page
	page.Visible = true
	if instant then
		page.Position = UDim2.fromOffset(0, 0)
		if IsGroup(page) then
			page.GroupTransparency = 0
		end
		self.Label.TextTransparency = 0
		self.Marker.Size = UDim2.fromOffset(3, 14)
		self.Underline.Size = UDim2.fromOffset(56, 1)
		for _, el in ipairs(self._elements) do
			el:_revealInstant()
		end
		return
	end
	page.Position = UDim2.fromOffset(28, 0)
	Tween(page, 0.32, { Position = UDim2.fromOffset(0, 0) }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
	if IsGroup(page) then
		Tween(page, 0.26, { GroupTransparency = 0 })
	end
	Tween(self.Label, 0.2, { TextTransparency = 0 })
	Tween(self.Marker, 0.25, { Size = UDim2.fromOffset(3, 14) })
	Tween(self.Underline, 0.35, { Size = UDim2.fromOffset(56, 1) }, nil, nil, 0.05)
	for i, el in ipairs(self._elements) do
		if not el.Destroyed and el.Height then
			el:_reveal(0.02 + math.min(i - 1, 10) * 0.03)
		end
	end
end

function Tab:Deactivate(instant)
	local page = self.Page
	if instant then
		page.Visible = false
		return
	end
	Tween(page, 0.16, { Position = UDim2.fromOffset(-20, 0) }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	if IsGroup(page) then
		Tween(page, 0.16, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	end
	Tween(self.Label, 0.16, { TextTransparency = 0.5 })
	Tween(self.Marker, 0.16, { Size = UDim2.fromOffset(3, 0) })
	Tween(self.Underline, 0.16, { Size = UDim2.fromOffset(0, 1) })
	taskDelay(0.17, function()
		if not self._destroyed and self.Window._current ~= self then
			page.Visible = false
		end
	end)
end

-- Re-run the reveal animation on the active tab (used when the window opens)
function Tab:Reveal()
	if not self:IsActive() then
		return
	end
	for i, el in ipairs(self._elements) do
		if not el.Destroyed and el.Height then
			el:_reveal(0.05 + math.min(i - 1, 10) * 0.03)
		end
	end
end

function Tab:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	for _, el in ipairs(self._elements) do
		el:Destroy()
	end
	self._elements = {}
	for _, conn in ipairs(self._conns) do
		Disconnect(conn)
	end
	Painters[self] = nil
	pcall(function() self.Button:Destroy() end)
	pcall(function() self.Page:Destroy() end)
	local i = table.find(self.Window._tabs, self)
	if i then
		table.remove(self.Window._tabs, i)
	end
	self.Window._tabsByName[self.Name] = nil
	if self.Window._current == self then
		self.Window._current = nil
		local nextTab = self.Window._tabs[1]
		if nextTab then
			self.Window:SelectTab(nextTab, false)
		end
	end
end

-- Row factory: the common frame for every element
function Tab:_row(height, rightReserve, title, name)
	local theme = NierUI.Theme
	self._order = self._order + 1
	local row = New("Frame", {
		Name = name or "Row", BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height or 30), Active = true, ClipsDescendants = true, LayoutOrder = self._order,
	}, self.Scroll)
	if not height then
		-- auto-height row: grows when available, otherwise sized explicitly by the element
		if AUTOSIZE_Y then
			row.AutomaticSize = AUTOSIZE_Y
		end
	end
	local box = New("Frame", {
		Name = "SelectBox", BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.new(0, 2, 0, 2), Size = UDim2.new(0, 0, 1, -4),
	}, row)
	local stroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.3, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, box)
	local bullet = New("Frame", {
		Name = "Bullet", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 11, 0, (height or 30) / 2), Size = UDim2.fromOffset(0, 0), Visible = false,
	}, row)
	if height and theme.Separators then
		-- a hairline between rows keeps long lists readable
		New("Frame", {
			Name = "Separator", BackgroundColor3 = theme.Line, BackgroundTransparency = 0.93, BorderSizePixel = 0,
			Position = UDim2.new(0, 10, 1, -1), Size = UDim2.new(1, -20, 0, 1),
		}, row)
	end
	local label
	if title then
		label = New("TextLabel", {
			Name = "Title", BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0, 0),
			Size = UDim2.new(1, -(rightReserve or 16), 0, height or 30), TextXAlignment = E("TextXAlignment", "Left"),
			TextYAlignment = E("TextYAlignment", "Center"), TextSize = 13, TextColor3 = theme.Text, Text = tostring(title),
			TextTruncate = E("TextTruncate", "AtEnd"),
		}, row)
		ApplyFont(label)
	end
	return row, box, stroke, label
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Toggle
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateToggle(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Toggle", self)
	local row, box, stroke, title = self:_row(30, 84, config.Name or "Toggle", "ToggleRow")
	el.Root, el.TitleLabel, el.Height = row, title, 30

	-- Pill switch: a 34x16 track whose round knob slides from left to right
	local square = New("Frame", {
		Name = "Box", BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(34, 16),
	}, row)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, square)
	local squareStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.55, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, square)
	local fill = New("Frame", {
		Name = "Fill", BackgroundColor3 = theme.TextDim, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(10, 10),
	}, row)
	-- the knob lives inside the track but keeps its own corner radius
	fill.Parent = square
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	local state = New("TextLabel", {
		Name = "State", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -56, 0.5, 0),
		Size = UDim2.fromOffset(36, 14), TextXAlignment = E("TextXAlignment", "Right"), TextSize = 11, TextColor3 = theme.TextDim, Text = "OFF",
	}, row)
	ApplyFont(state)

	local function paint(on, instant)
		state.Text = on and "ON" or "OFF"
		state.TextColor3 = on and theme.Accent2 or theme.TextDim
		local knobPos = UDim2.new(0, on and 21 or 3, 0.5, 0)
		local trackT, strokeT = on and 0.12 or 1, on and 0.1 or 0.55
		local knobColor = on and theme.AccentText or theme.TextDim
		if instant then
			fill.Position = knobPos
			square.BackgroundTransparency = trackT
			squareStroke.Transparency = strokeT
			fill.BackgroundColor3 = knobColor
			return
		end
		Tween(fill, 0.26, { Position = knobPos }, E("EasingStyle", "Back"), E("EasingDirection", "Out"))
		Tween(square, 0.22, { BackgroundTransparency = trackT })
		Tween(squareStroke, 0.22, { Transparency = strokeT })
		Tween(fill, 0.22, { BackgroundColor3 = knobColor })
	end

	function el:SetValue(value, silent)
		value = value and true or false
		local changed = value ~= el.Value
		el.Value = value
		paint(value, changed == false and silent == true)
		if changed and not silent then
			Sounds.Play(value and "ToggleOn" or "ToggleOff")
			SafeCall(config.Callback, value)
		end
	end

	local labels = { { label = title, dim = false }, { label = state, dim = true } }
	AttachHover(el, row, box, stroke, labels)
	el:Activated(row,  function()
		el.Press()
		el:SetValue(not el.Value)
	end)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		state.TextColor3 = el.Value and t.Accent2 or t.TextDim
		squareStroke.Color = t.Accent
		square.BackgroundColor3 = t.Accent
		fill.BackgroundColor3 = el.Value and t.AccentText or t.TextDim
	end)
	el:_register(config)
	el._getConfigValue = function() return el.Value end
	el._applyConfigValue = function(_, v) el:SetValue(v, true) end
	el:SetValue(config.Default, true)
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Slider
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateSlider(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Slider", self)
	local row, box, stroke, title = self:_row(46, 0, config.Name or "Slider", "SliderRow")
	el.Root, el.TitleLabel, el.Height = row, title, 46
	title.Size = UDim2.new(1, -20, 0, 18)
	title.Position = UDim2.new(0, 10, 0, 7)
	title.TextYAlignment = E("TextYAlignment", "Top")

	local track = New("Frame", {
		Name = "Track", BackgroundColor3 = theme.Line, BackgroundTransparency = 0.6, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 1, -15), Size = UDim2.new(1, -82, 0, 2), Active = true,
	}, row)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
	local fill = New("Frame", { Name = "Fill", BackgroundColor3 = theme.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, track)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	-- a faint ring behind the handle that brightens while the slider is used
	local halo = New("Frame", {
		Name = "Halo", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(16, 16),
	}, track)
	New("UICorner", { CornerRadius = UDim.new(1, 0) }, halo)
	local haloStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.9 }, halo)
	local handle = New("Frame", {
		Name = "Handle", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(7, 7), Rotation = 45,
	}, track)
	New("UICorner", { CornerRadius = UDim.new(0, 1) }, handle)
	local value = New("TextLabel", {
		Name = "Value", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 1, -15),
		Size = UDim2.fromOffset(56, 16), TextXAlignment = E("TextXAlignment", "Right"), TextSize = 12, TextColor3 = theme.Accent2, Text = "",
	}, row)
	ApplyFont(value)

	local min = config.Min or 0
	local max = config.Max or 100
	local step = config.Step or 1
	local suffix = config.Suffix or ""
	local range = (max - min)
	if range <= 0 then range = 1 end
	local lastTick = 0

	local function ratioOf(v)
		return math.clamp((v - min) / range, 0, 1)
	end

	local function update(v, silent, instant)
		v = math.clamp(v, min, max)
		v = min + math.round((v - min) / step) * step
		if v > max then v = max end
		local changed = el.Value == nil or math.abs(v - el.Value) > 1e-9
		el.Value = v
		local ratio = ratioOf(v)
		if instant then
			fill.Size = UDim2.fromScale(ratio, 1)
			handle.Position = UDim2.fromScale(ratio, 0.5)
			halo.Position = UDim2.fromScale(ratio, 0.5)
		else
			Tween(fill, 0.08, { Size = UDim2.fromScale(ratio, 1) })
			Tween(handle, 0.08, { Position = UDim2.fromScale(ratio, 0.5) })
			Tween(halo, 0.08, { Position = UDim2.fromScale(ratio, 0.5) })
		end
		if type(config.Format) == "function" then
			value.Text = tostring(config.Format(v))
		else
			value.Text = FormatNumber(v, step) .. suffix
		end
		if changed and not silent then
			SafeCall(config.Callback, v)
		end
	end

	function el:SetValue(v, silent)
		update(tonumber(v) or min, silent, false)
	end

	local function valueFromX(x)
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return el.Value
		end
		return min + math.clamp((x - track.AbsolutePosition.X) / width, 0, 1) * range
	end

	local function onDrag(position, fromInput)
		local v = valueFromX(position.X)
		local before = el.Value
		update(v, false, true)
		if math.abs(before - el.Value) > 1e-9 then
			local now = os.clock()
			if now - lastTick > 0.035 then
				lastTick = now
				Sounds.Play("SliderTick", 0.7 + 0.6 * ratioOf(el.Value))
			end
		end
	end

	el:Press(track,  function(input)
		if not IsPrimary(input) then
			return
		end
		lastTick = 0
		onDrag(input.Position)
		Tween(haloStroke, 0.12, { Transparency = 0.45 })
		Tween(halo, 0.12, { Size = UDim2.fromOffset(18, 18) })
		BeginDrag(onDrag, function()
			Sounds.Play("SliderRelease", 0.7 + 0.6 * ratioOf(el.Value))
			update(el.Value, true, false)
			Tween(haloStroke, 0.25, { Transparency = 0.9 })
			Tween(halo, 0.25, { Size = UDim2.fromOffset(16, 16) })
		end)
	end)

	local labels = { { label = title, dim = false }, { label = value, dim = false } }
	AttachHover(el, row, box, stroke, labels)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		value.TextColor3 = t.Accent2
		fill.BackgroundColor3 = t.Accent
		handle.BackgroundColor3 = t.Accent
		haloStroke.Color = t.Accent
		track.BackgroundColor3 = t.Line
	end)
	el:_register(config)
	el._getConfigValue = function() return el.Value end
	el._applyConfigValue = function(_, v) el:SetValue(v, true) end
	el.Value = nil
	update(config.Default or min, true, true)
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Button
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateButton(config)
	config = config or {}
	local el = Element.new("Button", self)
	local theme = NierUI.Theme
	local row, box, stroke, title = self:_row(32, 0, config.Name or "Button", "ButtonRow")
	el.Root, el.TitleLabel, el.Height = row, title, 32
	title.Position = UDim2.new(0, 0, 0, 0)
	title.Size = UDim2.new(1, 0, 1, 0)
	title.TextXAlignment = E("TextXAlignment", "Center")
	title.TextSize = 12
	-- Buttons keep a visible outline and a faint panel tint so they read as buttons
	row.BackgroundColor3 = theme.Panel
	row.BackgroundTransparency = 0.5
	New("UICorner", { CornerRadius = UDim.new(0, 4) }, row)
	New("UICorner", { CornerRadius = UDim.new(0, 4) }, box)
	stroke.Transparency = 0.55
	AttachHover(el, row, box, stroke, { { label = title, dim = true } }, false, 0.55)
	el:On(row, "MouseEnter", function()
		Tween(title, 0.15, { TextColor3 = theme.Text })
	end)
	el:On(row, "MouseLeave", function()
		Tween(title, 0.15, { TextColor3 = theme.TextDim })
	end)
	el:Activated(row,  function()
		el.Press()
		SafeCall(config.Callback)
	end)
	RegisterPainter(el, function(t)
		title.TextColor3 = el._hovering and t.Text or t.TextDim
		row.BackgroundColor3 = t.Panel
	end)
	el:_register(config)
	el._excludeFromConfig = true
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Dropdown / multi-select list
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateDropdown(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Dropdown", self)
	local options = {}
	for _, option in ipairs(config.Options or {}) do
		options[#options + 1] = option
	end
	local multi = config.Multi == true
	local row, box, stroke, title = self:_row(nil, 170, config.Name or "Dropdown", "DropdownRow")
	el.Root, el.TitleLabel = row, title
	local valueLabel = New("TextLabel", {
		Name = "Value", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -28, 0, 15),
		Size = UDim2.fromOffset(140, 14), TextXAlignment = E("TextXAlignment", "Right"), TextSize = 12, TextColor3 = theme.Text, Text = "",
		TextTruncate = E("TextTruncate", "AtEnd"),
	}, row)
	ApplyFont(valueLabel)
	-- Chevron drawn with two short bars; rotating the container flips it when the list opens
	local arrow = New("Frame", {
		Name = "Arrow", BackgroundTransparency = 1, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0, 15), Size = UDim2.fromOffset(12, 12),
	}, row)
	local arrowA = New("Frame", { Name = "A", BackgroundColor3 = theme.Text, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4, 5), Size = UDim2.fromOffset(6, 1.5), Rotation = 45 }, arrow)
	local arrowB = New("Frame", { Name = "B", BackgroundColor3 = theme.Text, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(6, 1.5), Rotation = 315 }, arrow)
	local list = New("ScrollingFrame", {
		Name = "List", BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.7, BorderSizePixel = 0, Position = UDim2.new(0, 6, 0, 30), Size = UDim2.new(1, -12, 0, 0),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = E("AutomaticSize", "Y"), ScrollBarThickness = 0, ScrollingDirection = E("ScrollingDirection", "Y"),
		ElasticBehavior = E("ElasticBehavior", "WhenScrollable"), ClipsDescendants = true, Visible = false,
	}, row)
	New("UICorner", { CornerRadius = UDim.new(0, 4) }, list)
	New("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = E("SortType", "LayoutOrder") }, list)
	New("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, LIST_PADDING), PaddingBottom = UDim.new(0, LIST_PADDING) }, list)

	local open = false
	local optionButtons = {}
	el.Value = multi and {} or nil
	el.Open = false

	local function isSelected(option)
		if multi then
			return el.Value[option] == true
		end
		return el.Value == option
	end

	local function displayText()
		if multi then
			local names = {}
			for _, option in ipairs(options) do
				if el.Value[option] then
					names[#names + 1] = tostring(option)
				end
			end
			if #names == 0 then
				return "None"
			end
			return table.concat(names, ", ")
		end
		if el.Value == nil then
			return "Select..."
		end
		return tostring(el.Value)
	end

	local function refresh()
		valueLabel.Text = displayText()
		for option, button in pairs(optionButtons) do
			local selected = isSelected(option)
			button.Marker.Visible = selected
			button.Label.TextColor3 = selected and theme.Text or theme.TextDim
		end
	end

	local function collapse(instant)
		open = false
		el.Open = false
		if ActivePopup and ActivePopup.Owner == el then
			ActivePopup = nil
		end
		el._height = 30
		if instant then
			list.Visible = false
			list.Size = UDim2.new(1, -12, 0, 0)
			row.Size = UDim2.new(1, 0, 0, 30)
			arrow.Rotation = 0
			if el.Tab then el.Tab:_updateCanvas() end
			return
		end
		Tween(list, 0.18, { Size = UDim2.new(1, -12, 0, 0) }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
		Tween(row, 0.18, { Size = UDim2.new(1, 0, 0, 30) }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
		Tween(arrow, 0.22, { Rotation = 0 }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
		if el.Tab then el.Tab:_updateCanvas() end
		taskDelay(0.18, function()
			if not open and not el.Destroyed then
				list.Visible = false
			end
		end)
	end

	local function expand()
		open = true
		el.Open = true
		list.Visible = true
		list.Size = UDim2.new(1, -12, 0, 0)
		local visible = math.min(#options, config.MaxVisible or 6)
		local listHeight = visible * OPTION_HEIGHT + LIST_PADDING * 2
		Tween(list, 0.28, { Size = UDim2.new(1, -12, 0, listHeight) }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
		Tween(row, 0.28, { Size = UDim2.new(1, 0, 0, 30 + listHeight) }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
		el._height = 30 + listHeight
		if el.Tab then el.Tab:_updateCanvas() end
		Tween(arrow, 0.26, { Rotation = 180 }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
		RegisterPopup({ Owner = el, Close = collapse })
		local i = 0
		for _, option in ipairs(options) do
			local button = optionButtons[option]
			if button then
				i += 1
				button.Label.TextTransparency = 1
				Tween(button.Label, 0.2, { TextTransparency = 0 }, nil, nil, (i - 1) * 0.02)
			end
		end
	end

	local function build()
		for option, button in pairs(optionButtons) do
			for _, conn in ipairs(button.conns) do
				Disconnect(conn)
			end
			button.Instance:Destroy()
		end
		optionButtons = {}
		for index, option in ipairs(options) do
			local button = New("TextButton", {
				Name = "Option", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
				Size = UDim2.new(1, 0, 0, OPTION_HEIGHT), Active = true, LayoutOrder = index,
			}, list)
			local highlight = New("Frame", {
				Name = "Highlight", BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
			}, button)
			New("UICorner", { CornerRadius = UDim.new(0, 3) }, highlight)
			local marker = New("Frame", {
				Name = "Marker", BackgroundColor3 = theme.Accent, BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(4, 4), Visible = false,
			}, button)
			local label = New("TextLabel", {
				Name = "Label", BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 0), Size = UDim2.new(1, -14, 1, 0),
				TextXAlignment = E("TextXAlignment", "Left"), TextSize = 12, TextColor3 = theme.TextDim, Text = tostring(option),
				TextTruncate = E("TextTruncate", "AtEnd"),
			}, button)
			ApplyFont(label)
			local entry = { Instance = button, Marker = marker, Label = label, Highlight = highlight, conns = {} }
			optionButtons[option] = entry
			local function connect(eventName, fn)
				entry.conns[#entry.conns + 1] = SafeConnect(button, eventName, fn)
			end
			connect("MouseEnter", function()
				Tween(highlight, 0.12, { BackgroundTransparency = 0.92 })
				if not isSelected(option) then
					Tween(label, 0.12, { TextColor3 = theme.Text })
				end
				if NierUI.Settings.HoverSounds then
					Sounds.Play("Hover")
				end
			end)
			connect("MouseLeave", function()
				Tween(highlight, 0.15, { BackgroundTransparency = 1 })
				if not isSelected(option) then
					Tween(label, 0.15, { TextColor3 = theme.TextDim })
				end
			end)
			entry.conns[#entry.conns + 1] = OnActivated(button, function()
				Sounds.Play("Click")
				if multi then
					if el.Value[option] then
						el.Value[option] = nil
					else
						el.Value[option] = true
					end
					refresh()
					SafeCall(config.Callback, el.Value)
				else
					el.Value = option
					refresh()
					collapse()
					SafeCall(config.Callback, option)
				end
			end)
		end
		refresh()
	end

	function el:SetValue(v, silent)
		if multi then
			local set = {}
			if type(v) == "table" then
				for k, val in pairs(v) do
					local key = (val == true) and k or val
					set[key] = true
				end
			end
			-- map names back onto the real option values
			for _, option in ipairs(options) do
				local name = tostring(option)
				if set[name] and set[option] == nil then
					set[option] = true
					set[name] = nil
				end
			end
			el.Value = set
		else
			el.Value = v
		end
		refresh()
		if not silent then
			SafeCall(config.Callback, el.Value)
		end
	end

	function el:SetOptions(newOptions)
		options = {}
		for _, option in ipairs(newOptions or {}) do
			options[#options + 1] = option
		end
		collapse(true)
		build()
	end

	local function toggle()
		if open then
			collapse()
		else
			expand()
		end
	end

	local labels = { { label = title, dim = false }, { label = valueLabel, dim = false } }
	AttachHover(el, row, box, stroke, labels, true)
	el:Activated(row,  function()
		el.Press()
		toggle()
	end)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		valueLabel.TextColor3 = t.Text
		arrowA.BackgroundColor3 = t.TextDim
		arrowB.BackgroundColor3 = t.TextDim
		list.BackgroundColor3 = t.Panel
		for _, button in pairs(optionButtons) do
			button.Marker.BackgroundColor3 = t.Accent
			button.Highlight.BackgroundColor3 = t.Accent
		end
	end)
	el._getConfigValue = function() return el.Value end
	el._applyConfigValue = function(_, v) el:SetValue(v, true) end
	el._onDestroy = function()
		for _, button in pairs(optionButtons) do
			for _, conn in ipairs(button.conns) do
				Disconnect(conn)
			end
		end
	end
	build()
	el:_register(config)
	if config.Default ~= nil then
		el:SetValue(config.Default, true)
	end
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Keybind
-- ─────────────────────────────────────────────────────────────────────────────
local function MatchesBind(input, bind)
	if typeof(bind) ~= "EnumItem" then
		return false
	end
	if bind.EnumType == "KeyCode" then
		return input.UserInputType == E("UserInputType", "Keyboard") and input.KeyCode == bind
	end
	return input.UserInputType == bind
end

function Tab:CreateKeybind(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Keybind", self)
	local row, box, stroke, title = self:_row(30, 120, config.Name or "Keybind", "KeybindRow")
	el.Root, el.TitleLabel, el.Height = row, title, 30
	el._isKeybind = true
	el._callback = config.Callback

	-- Key chip: a small tinted box with bracket marks either side of the key name
	local holder = New("Frame", {
		Name = "ValueBox", BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.45, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(96, 20),
	}, row)
	New("UICorner", { CornerRadius = UDim.new(0, 3) }, holder)
	local holderStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, holder)
	local bracketL = New("Frame", {
		Name = "BracketL", BackgroundColor3 = theme.Accent2, BackgroundTransparency = 0.45, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(1, 10),
	}, holder)
	local bracketR = New("Frame", {
		Name = "BracketR", BackgroundColor3 = theme.Accent2, BackgroundTransparency = 0.45, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -9, 0.5, 0), Size = UDim2.fromOffset(1, 10),
	}, holder)
	local value = New("TextLabel", {
		Name = "Value", BackgroundTransparency = 1, Position = UDim2.new(0, 14, 0, 0), Size = UDim2.new(1, -28, 1, 0), TextSize = 11,
		TextColor3 = theme.Accent2, Text = "None", TextTruncate = E("TextTruncate", "AtEnd"),
	}, holder)
	ApplyFont(value)

	local blinkToken = 0

	local function stopListening()
		if ListeningKeybind ~= el then
			return
		end
		ListeningKeybind = nil
		blinkToken += 1
		holderStroke.Transparency = 0.5
		value.TextTransparency = 0
		value.Text = KeyName(el.Value)
	end
	el._stopListening = function(bind)
		el.Value = bind
		value.Text = KeyName(bind)
		stopListening()
		Sounds.Play("ToggleOn")
	end

	function el:SetKey(bind, silent)
		el.Value = bind
		value.Text = KeyName(bind)
		if not silent then
			Sounds.Play("ToggleOn")
		end
	end

	local function startListening()
		if ListeningKeybind == el then
			stopListening()
			return
		end
		if ListeningKeybind and ListeningKeybind._stopListening then
			ListeningKeybind._stopListening(ListeningKeybind.Value)
		end
		ListeningKeybind = el
		holderStroke.Transparency = 0
		value.Text = "..."
		local token = blinkToken
		taskSpawn(function()
			while token == blinkToken and ListeningKeybind == el and not el.Destroyed do
				Tween(value, 0.3, { TextTransparency = 1 }, E("EasingStyle", "Sine"), E("EasingDirection", "InOut"))
				taskWait(0.3)
				Tween(value, 0.3, { TextTransparency = 0 }, E("EasingStyle", "Sine"), E("EasingDirection", "InOut"))
				taskWait(0.3)
			end
		end)
	end

	local labels = { { label = title, dim = false }, { label = value, dim = false } }
	AttachHover(el, row, box, stroke, labels)
	el:Activated(row,  function()
		el.Press()
		startListening()
	end)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		value.TextColor3 = t.Accent2
		holderStroke.Color = t.Accent
		holder.BackgroundColor3 = t.Panel
		bracketL.BackgroundColor3 = t.Accent2
		bracketR.BackgroundColor3 = t.Accent2
	end)
	table.insert(KeybindElements, el)
	el:_register(config)
	el._getConfigValue = function() return el.Value end
	el._applyConfigValue = function(_, v) el:SetKey(v, true) end
	el:SetKey(config.Default, true)
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Text box
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateTextBox(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("TextBox", self)
	local row, box, stroke, title = self:_row(30, 200, config.Name or "Text", "TextBoxRow")
	el.Root, el.TitleLabel, el.Height = row, title, 30

	local holder = New("Frame", {
		Name = "InputBox", BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.45, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(190, 22),
	}, row)
	New("UICorner", { CornerRadius = UDim.new(0, 3) }, holder)
	local holderStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, holder)
	local input = New("TextBox", {
		Name = "Input", BackgroundTransparency = 1, TextColor3 = theme.Text, PlaceholderColor3 = theme.TextDim,
		PlaceholderText = config.Placeholder or "", Text = "", Position = UDim2.new(0, 9, 0, 0), Size = UDim2.new(1, -18, 1, 0),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 12, ClearTextOnFocus = false, TextEditable = true,
	}, holder)
	ApplyFont(input)

	local function commit(text)
		if config.Numeric then
			local number = tonumber(text)
			if number then
				text = tostring(number)
			else
				text = "0"
			end
		end
		if text ~= el.Value then
			el.Value = text
			Sounds.Play("ToggleOn")
			SafeCall(config.Callback, text)
		end
		input.Text = text
	end

	function el:SetValue(text, silent)
		text = tostring(text or "")
		el.Value = text
		input.Text = text
		if not silent then
			SafeCall(config.Callback, text)
		end
	end

	el:On(input, "FocusLost",  function(enterPressed)
		Tween(holderStroke, 0.15, { Transparency = 0.5 })
		if enterPressed or config.CommitOnFocusLost ~= false then
			commit(input.Text)
		end
	end)
	el:On(input, "Focused", function()
		Tween(holderStroke, 0.15, { Transparency = 0 })
	end)
	local labels = { { label = title, dim = false } }
	AttachHover(el, row, box, stroke, labels)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		input.TextColor3 = t.Text
		input.PlaceholderColor3 = t.TextDim
		holderStroke.Color = t.Accent
		holder.BackgroundColor3 = t.Panel
	end)
	el:_register(config)
	el._getConfigValue = function() return el.Value end
	el._applyConfigValue = function(_, v) el:SetValue(v, true) end
	el.Value = config.Default or ""
	input.Text = el.Value
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Colour picker
-- ─────────────────────────────────────────────────────────────────────────────
local COLOR_PRESETS = {
	Color3.fromRGB(226, 218, 196), Color3.fromRGB(30, 29, 27), Color3.fromRGB(206, 84, 54), Color3.fromRGB(122, 118, 88),
	Color3.fromRGB(242, 238, 226), Color3.fromRGB(95, 106, 115), Color3.fromRGB(111, 167, 160), Color3.fromRGB(142, 124, 166),
}

local function ParseHex(text)
	text = tostring(text or ""):gsub("#", ""):gsub("%s", "")
	if #text ~= 6 then
		return nil
	end
	local r = tonumber(text:sub(1, 2), 16)
	local g = tonumber(text:sub(3, 4), 16)
	local b = tonumber(text:sub(5, 6), 16)
	if r and g and b then
		return Color3.fromRGB(r, g, b)
	end
	return nil
end

function Tab:CreateColorPicker(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("ColorPicker", self)
	local useAlpha = config.Alpha == true
	local row, box, stroke, title = self:_row(30, 150, config.Name or "Color", "ColorRow")
	el.Root, el.TitleLabel, el.Height = row, title, 30

	local defaultColor = config.Default or Color3.fromRGB(226, 218, 196)
	local h, s, v = defaultColor:ToHSV()
	local alpha = config.AlphaValue or 1
	el.Value = defaultColor
	el.Alpha = alpha

	local swatch = New("Frame", {
		Name = "Swatch", BackgroundColor3 = defaultColor, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(16, 16),
	}, row)
	New("UICorner", { CornerRadius = UDim.new(0, 3) }, swatch)
	local swatchStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.35, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, swatch)
	local hexLabel = New("TextLabel", {
		Name = "Hex", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -36, 0.5, 0),
		Size = UDim2.fromOffset(72, 14), TextXAlignment = E("TextXAlignment", "Right"), TextSize = 11, TextColor3 = theme.Accent2, Text = "",
	}, row)
	ApplyFont(hexLabel)

	local panel = nil

	local function currentColor()
		return Color3.fromHSV(h, s, v)
	end

	local function commit(silent)
		local color = currentColor()
		el.Value = color
		swatch.BackgroundColor3 = color
		hexLabel.Text = "#" .. Hex(color)
		if panel then
			panel:Refresh()
		end
		if not silent then
			SafeCall(config.Callback, color, el.Alpha)
		end
	end

	function el:SetColor(color, silent)
		if typeof(color) ~= "Color3" then
			return
		end
		h, s, v = color:ToHSV()
		commit(silent)
	end

	function el:SetAlpha(a, silent)
		el.Alpha = math.clamp(tonumber(a) or 1, 0, 1)
		commit(silent)
	end

	function el:SetValue(color, alpha, silent)
		if alpha ~= nil then
			el.Alpha = math.clamp(tonumber(alpha) or 1, 0, 1)
		end
		if typeof(color) == "Color3" then
			h, s, v = color:ToHSV()
		end
		commit(silent)
	end

	local function closePanel()
		if not panel then
			return
		end
		local p = panel
		panel = nil
		if ActivePopup and ActivePopup.Owner == el then
			ActivePopup = nil
		end
		if IsGroup(p.Frame) then
			Tween(p.Frame, 0.12, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
		end
		taskDelay(0.12, function()
			pcall(function() p.Frame:Destroy() end)
			if not ActivePopup then
				self.Window.PopupLayer.Visible = false
			end
		end)
	end

	local function openPanel()
		local layer = self.Window.PopupLayer
		layer.Visible = true
		local width = 248
		local height = useAlpha and 238 or 212
		local frame = New(CanvasGroupClass, {
			Name = "ColorPanel", BackgroundColor3 = theme.Background, BackgroundTransparency = 0, BorderSizePixel = 0,
			Size = UDim2.fromOffset(width, height), ClipsDescendants = true, Active = true,
		}, layer)
		New("UICorner", { CornerRadius = UDim.new(0, 6) }, frame)
		if IsGroup(frame) then
			frame.GroupTransparency = 1
			Tween(frame, 0.15, { GroupTransparency = 0 })
		end
		New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.25, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, frame)

		-- Position below the row, clamped inside the window
		local scale = self.Window.Scale.Scale
		local winPos = self.Window.Root.AbsolutePosition
		local rowPos = row.AbsolutePosition
		local x = (rowPos.X - winPos.X) / scale
		local y = (rowPos.Y - winPos.Y) / scale + row.AbsoluteSize.Y / scale + 3
		x = math.clamp(x, 4, self.Window._width - width - 4)
		y = math.clamp(y, 4, self.Window._height - height - 4)
		frame.Position = UDim2.fromOffset(x, y)

		local inner = width - 24
		local hue = Color3.fromHSV(h, 1, 1)
		local svBase = New("Frame", { Name = "SV", BackgroundColor3 = hue, BorderSizePixel = 0, Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(inner, 120), Active = true, ClipsDescendants = true }, frame)
		New("UICorner", { CornerRadius = UDim.new(0, 4) }, svBase)
		-- both overlays are opaque frames whose UIGradient fades them out (a transparent background would hide the gradient)
		local svWhite = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, svBase)
		New("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
		}, svWhite)
		local svBlack = New("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, svBase)
		New("UIGradient", {
			Rotation = 90, Color = ColorSequence.new(Color3.new(0, 0, 0), Color3.new(0, 0, 0)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
		}, svBlack)
		-- cursor: a white ring with a dark outline so it reads on any colour
		local cursor = New("Frame", { Name = "Cursor", BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14) }, svBase)
		local cursorOutline = New("Frame", { Name = "Outline", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, cursor)
		New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.25, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, cursorOutline)
		local cursorRing = New("Frame", { Name = "Ring", BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10) }, cursor)
		New("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, cursorRing)

		local hueBar = New("Frame", { Name = "Hue", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(12, 140), Size = UDim2.fromOffset(inner, 8), Active = true }, frame)
		New("UICorner", { CornerRadius = UDim.new(1, 0) }, hueBar)
		New("UIGradient", { Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)), ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 255)),
			ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)), ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
		}) }, hueBar)
		local hueCursor = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(6, 14) }, hueBar)
		New("UICorner", { CornerRadius = UDim.new(0, 2) }, hueCursor)
		New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.25, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, hueCursor)

		local alphaBar, alphaCursor, alphaFill
		local nextY = 140
		if useAlpha then
			nextY += 14
			alphaBar = New("Frame", { Name = "Alpha", BackgroundColor3 = Color3.fromRGB(110, 110, 110), BorderSizePixel = 0, Position = UDim2.fromOffset(12, nextY), Size = UDim2.fromOffset(inner, 8), Active = true }, frame)
			New("UICorner", { CornerRadius = UDim.new(1, 0) }, alphaBar)
			alphaFill = New("Frame", { Name = "AlphaFill", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, alphaBar)
			New("UICorner", { CornerRadius = UDim.new(1, 0) }, alphaFill)
			New("UIGradient", {
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1)),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
			}, alphaFill)
			alphaCursor = New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 14) }, alphaBar)
			New("UICorner", { CornerRadius = UDim.new(0, 2) }, alphaCursor)
			New("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.25, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, alphaCursor)
		end
		nextY += 20

		local hexBox = New("TextBox", {
			Name = "Hex", BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.45, TextColor3 = theme.Accent2, PlaceholderColor3 = theme.TextDim,
			Text = "#" .. Hex(currentColor()), Position = UDim2.fromOffset(12, nextY), Size = UDim2.fromOffset(inner, 20),
			TextXAlignment = E("TextXAlignment", "Left"), TextSize = 11, ClearTextOnFocus = true, TextEditable = true,
		}, frame)
		ApplyFont(hexBox)
		New("UICorner", { CornerRadius = UDim.new(0, 3) }, hexBox)
		New("UIPadding", { PaddingLeft = UDim.new(0, 8) }, hexBox)
		New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, hexBox)
		nextY += 24

		local presetFrame = New("Frame", { Name = "Presets", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(12, nextY), Size = UDim2.fromOffset(inner, 16) }, frame)
		New("UIListLayout", { Padding = UDim.new(0, 10), FillDirection = E("FillDirection", "Horizontal"), SortOrder = E("SortType", "LayoutOrder") }, presetFrame)
		for index, color in ipairs(COLOR_PRESETS) do
			local preset = New("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromOffset(16, 16), Active = true, LayoutOrder = index }, presetFrame)
			New("UICorner", { CornerRadius = UDim.new(0, 3) }, preset)
			New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = 0.6, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, preset)
			OnPress(preset, function(input)
				if IsPrimary(input) then
					h, s, v = color:ToHSV()
					commit(false)
				end
			end)
		end

		local p = { Frame = frame, conns = {} }
		panel = p

		function p:Refresh()
			local color = currentColor()
			svBase.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
			cursor.Position = UDim2.fromScale(s, 1 - v)
			hueCursor.Position = UDim2.fromScale(h, 0.5)
			if alphaFill then
				alphaFill.BackgroundColor3 = color
				alphaCursor.Position = UDim2.fromScale(el.Alpha, 0.5)
			end
			if not hexBox:IsFocused() then
				hexBox.Text = "#" .. Hex(color)
			end
		end

		local function relative(position, control)
			local size = control.AbsoluteSize
			local origin = control.AbsolutePosition
			if size.X <= 0 or size.Y <= 0 then
				return 0, 0
			end
			return math.clamp((position.X - origin.X) / size.X, 0, 1), math.clamp((position.Y - origin.Y) / size.Y, 0, 1)
		end

		p.conns[#p.conns + 1] = OnPress(svBase, function(input)
			if not IsPrimary(input) then
				return
			end
			local function move(pos)
				local rx, ry = relative(pos, svBase)
				s, v = rx, 1 - ry
				commit(false)
			end
			move(input.Position)
			BeginDrag(move)
		end)
		p.conns[#p.conns + 1] = OnPress(hueBar, function(input)
			if not IsPrimary(input) then
				return
			end
			local function move(pos)
				h = relative(pos, hueBar)
				commit(false)
			end
			move(input.Position)
			BeginDrag(move)
		end)
		if alphaBar then
			p.conns[#p.conns + 1] = OnPress(alphaBar, function(input)
				if not IsPrimary(input) then
					return
				end
				local function move(pos)
					el.Alpha = relative(pos, alphaBar)
					commit(false)
				end
				move(input.Position)
				BeginDrag(move)
			end)
		end
		p.conns[#p.conns + 1] = SafeConnect(hexBox, "FocusLost", function(enterPressed)
			local color = ParseHex(hexBox.Text)
			if color then
				h, s, v = color:ToHSV()
			end
			commit(false)
		end)
		p:Refresh()
		RegisterPopup({ Owner = el, Close = closePanel })
	end

	local function togglePanel()
		if panel then
			closePanel()
		else
			openPanel()
		end
	end

	local labels = { { label = title, dim = false }, { label = hexLabel, dim = true } }
	AttachHover(el, row, box, stroke, labels)
	el:Activated(row,  function()
		el.Press()
		togglePanel()
	end)
	RegisterPainter(el, function(t)
		title.TextColor3 = t.Text
		hexLabel.TextColor3 = t.TextDim
		swatchStroke.Color = t.Accent
	end)
	el._getConfigValue = function()
		local c = el.Value
		return { __c = true, r = c.R, g = c.G, b = c.B, a = el.Alpha }
	end
	el._applyConfigValue = function(_, v)
		if type(v) == "table" and v.__c then
			el:SetValue(Color3.new(v.r, v.g, v.b), v.a, true)
		end
	end
	el._onDestroy = function()
		if panel then
			for _, conn in ipairs(panel.conns) do
				Disconnect(conn)
			end
			ActivePopup = nil
			pcall(function() panel.Frame:Destroy() end)
			panel = nil
			self.Window.PopupLayer.Visible = false
		end
	end
	el:_register(config)
	commit(true)
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Passive elements: label, paragraph, section, separator, spacer
-- ─────────────────────────────────────────────────────────────────────────────
function Tab:CreateLabel(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Label", self)
	local dim = config.Dim ~= false
	local row = New("Frame", {
		Name = "LabelRow", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 22), ClipsDescendants = true,
		LayoutOrder = self._order + 1,
	}, self.Scroll)
	self._order += 1
	local label = New("TextLabel", {
		Name = "Text", BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0, 0), Size = UDim2.new(1, -20, 1, 0),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 12, TextColor3 = dim and theme.TextDim or theme.Text, Text = tostring(config.Text or ""),
		TextTruncate = E("TextTruncate", "AtEnd"),
	}, row)
	ApplyFont(label)
	el.Root, el.TitleLabel, el.Height = row, label, 22
	function el:SetText(text)
		label.Text = tostring(text or "")
	end
	RegisterPainter(el, function(t) label.TextColor3 = dim and t.TextDim or t.Text end)
	el:_register(config)
	el._excludeFromConfig = true
	el:_showIfActive()
	return el
end

function Tab:CreateParagraph(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Paragraph", self)
	self._order += 1
	local row = New("Frame", {
		Name = "ParagraphRow", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = AUTOSIZE_Y, LayoutOrder = self._order,
	}, self.Scroll)
	local label = New("TextLabel", {
		Name = "Text", BackgroundTransparency = 1, Position = UDim2.new(0, 10, 0, 4), Size = UDim2.new(1, -20, 0, 0),
		AutomaticSize = AUTOSIZE_Y, TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Top"),
		TextSize = 12, TextColor3 = theme.Text, TextTransparency = 0.25, TextWrapped = true, Text = tostring(config.Text or ""),
	}, row)
	ApplyFont(label)
	el.Root, el.TitleLabel = row, label
	local function estimateHeight(text)
		-- manual fallback when the client cannot auto-size: ~68 characters per line at 12px
		local lines = math.max(1, math.ceil(#tostring(text or "") / 68))
		return lines * 16 + 10
	end
	function el:SetText(text)
		label.Text = tostring(text or "")
		if not AUTOSIZE_Y then
			el._height = estimateHeight(text)
			row.Size = UDim2.new(1, 0, 0, el._height)
			if self._updateCanvas then self:_updateCanvas() end
		end
	end
	if not AUTOSIZE_Y then
		el:SetText(config.Text or "")
	end
	RegisterPainter(el, function(t) label.TextColor3 = t.Text end)
	el:_register(config)
	el._excludeFromConfig = true
	return el
end

function Tab:CreateSection(config)
	config = config or {}
	local theme = NierUI.Theme
	local el = Element.new("Section", self)
	local row, _, _, title = self:_row(30, 0, config.Name and Spaced(config.Name) or "", "SectionRow")
	el.Root, el.TitleLabel, el.Height = row, title, 30
	title.TextSize = 12
	title.TextColor3 = theme.TextDim
	title.TextYAlignment = E("TextYAlignment", "Top")
	title.Position = UDim2.new(0, 10, 0, 5)
	local line = New("Frame", { Name = "Line", BackgroundColor3 = theme.Line, BackgroundTransparency = theme.LineTransparency, BorderSizePixel = 0, Position = UDim2.new(0, 10, 1, -6), Size = UDim2.new(1, -20, 0, 1) }, row)
	function el:SetText(text)
		title.Text = Spaced(tostring(text or ""))
	end
	RegisterPainter(el, function(t)
		title.TextColor3 = t.TextDim
		line.BackgroundColor3 = t.Line
		line.BackgroundTransparency = t.LineTransparency
	end)
	el:_register(config)
	el._excludeFromConfig = true
	el:_showIfActive()
	return el
end

function Tab:CreateSeparator()
	local theme = NierUI.Theme
	local el = Element.new("Separator", self)
	self._order += 1
	local row = New("Frame", { Name = "SeparatorRow", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 9), LayoutOrder = self._order }, self.Scroll)
	local line = New("Frame", { BackgroundColor3 = theme.Line, BackgroundTransparency = theme.LineTransparency, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.new(1, -20, 0, 1) }, row)
	el.Root, el.Height = row, 9
	RegisterPainter(el, function(t)
		line.BackgroundColor3 = t.Line
		line.BackgroundTransparency = t.LineTransparency
	end)
	el:_register()
	el._excludeFromConfig = true
	el:_showIfActive()
	return el
end

function Tab:CreateSpacer(config)
	config = config or {}
	local el = Element.new("Spacer", self)
	local height = math.max(0, tonumber(config.Height) or 8)
	self._order += 1
	local row = New("Frame", { Name = "SpacerRow", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, height), LayoutOrder = self._order }, self.Scroll)
	el.Root, el.Height = row, height
	el:_register(config)
	el._excludeFromConfig = true
	el:_showIfActive()
	return el
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Notifications
-- ─────────────────────────────────────────────────────────────────────────────
local TOAST_WIDTH, TOAST_HEIGHT, TOAST_GAP = 320, 64, 8

-- Keep toasts clear of the centred window on narrower screens
local function ToastWidth()
	local width = TOAST_WIDTH
	local window = NierUI.Window
	if Gui and window and window.Root then
		local free = Gui.AbsoluteSize.X / 2 - window.Root.AbsoluteSize.X / 2 - 32
		width = math.clamp(free, 230, TOAST_WIDTH)
	end
	return width
end

local function PlayVoice(name, fallback)
	if NierUI.Sounds[name] then
		Sounds.Play(name)
	elseif fallback then
		Sounds.Play(fallback)
	end
end

local function LayoutToasts()
	local y = 0
	for _, toast in ipairs(Toasts) do
		toast._y = y
		Tween(toast.Canvas, 0.3, { Position = UDim2.new(0, 0, 0, y) }, E("EasingStyle", "Quint"), E("EasingDirection", "Out"))
		y += TOAST_HEIGHT + TOAST_GAP
	end
end

local function DismissToast(toast)
	if toast._closing then
		return
	end
	toast._closing = true
	local index = table.find(Toasts, toast)
	if index then
		table.remove(Toasts, index)
	end
	LayoutToasts()
	if IsGroup(toast.Canvas) then
		Tween(toast.Canvas, 0.25, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	end
	Tween(toast.Canvas, 0.25, { Position = UDim2.new(0, 40, 0, toast._y or 0) }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	taskDelay(0.26, function()
		pcall(function() toast.Canvas:Destroy() end)
	end)
end

-- NierUI:Notify{ Title, Description, Type = "Default"|"Alert"|"Warning"|"Success"|"Error", Duration, Voice }
-- or the shorthand NierUI:Notify("Title", "Description")
function NierUI:Notify(config, description)
	if type(config) == "string" then
		config = { Title = config, Description = description }
	end
	config = config or {}
	if NierUI.Unloaded or not Gui then
		return
	end
	local theme = NierUI.Theme
	local kind = config.Type or "Default"
	local alert = kind == "Alert" or kind == "Error"
	local accent = alert and theme.Alert or theme.Accent

	local toast = {}
	toast.Canvas = New(CanvasGroupClass, {
		Name = "Toast", BackgroundColor3 = theme.Background, BackgroundTransparency = 0.04,
		BorderSizePixel = 0, Size = UDim2.fromOffset(ToastWidth(), TOAST_HEIGHT), ClipsDescendants = true, Active = true,
	}, NotifyHolder)
	if IsGroup(toast.Canvas) then
		toast.Canvas.GroupTransparency = 1
	end
	New("UICorner", { CornerRadius = UDim.new(0, 6) }, toast.Canvas)
	New("UIStroke", { Color = theme.Line, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, toast.Canvas)
	toast.Marker = New("Frame", { Name = "Marker", BackgroundColor3 = accent, BorderSizePixel = 0, Size = UDim2.new(0, 3, 1, 0) }, toast.Canvas)
	toast.Icon = New("Frame", {
		Name = "Icon", BackgroundColor3 = accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 17, 0, 15),
		Size = UDim2.fromOffset(6, 6),
	}, toast.Canvas)
	toast.Title = New("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, Position = UDim2.new(0, 30, 0, 9), Size = UDim2.new(1, -44, 0, 12),
		TextXAlignment = E("TextXAlignment", "Left"), TextSize = 11, TextColor3 = alert and theme.Alert or theme.Accent2,
		Text = Spaced(string.upper(tostring(config.Title or "Notification"))),
	}, toast.Canvas)
	ApplyFont(toast.Title)
	toast.Desc = New("TextLabel", {
		Name = "Description", BackgroundTransparency = 1, Position = UDim2.new(0, 18, 0, 26), Size = UDim2.new(1, -36, 0, 30),
		TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Top"), TextSize = 13, TextColor3 = theme.Text,
		TextWrapped = true, TextTruncate = E("TextTruncate", "AtEnd"), Text = "",
	}, toast.Canvas)
	ApplyFont(toast.Desc)
	toast.Progress = New("Frame", {
		Name = "Progress", BackgroundColor3 = accent, BackgroundTransparency = 0.35, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -7), Size = UDim2.new(1, -36, 0, 1),
	}, toast.Canvas)

	table.insert(Toasts, toast)
	LayoutToasts()
	toast.Canvas.Position = UDim2.new(0, 40, 0, toast._y or 0)
	Tween(toast.Canvas, 0.38, { Position = UDim2.new(0, 0, 0, toast._y or 0) }, E("EasingStyle", "Expo"), E("EasingDirection", "Out"))
	if IsGroup(toast.Canvas) then
		Tween(toast.Canvas, 0.3, { GroupTransparency = 0 })
	end
	Typewrite(toast.Desc, tostring(config.Description or ""), { Speed = 70 })

	if alert then
		PlayVoice("VoiceAlert", "Error")
	elseif kind == "Warning" then
		PlayVoice("VoiceWarning", "Notify")
	elseif config.Voice then
		PlayVoice("VoiceNotify", "Notify")
	else
		Sounds.Play("Notify")
	end

	local duration = tonumber(config.Duration) or NierUI.Settings.NotificationDuration
	if duration > 0 then
		Tween(toast.Progress, duration, { Size = UDim2.new(0, 0, 0, 1) }, E("EasingStyle", "Linear"))
		taskDelay(duration, function()
			DismissToast(toast)
		end)
	end
	OnActivated(toast.Canvas, function()
		DismissToast(toast)
	end)
	return toast
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Dialog (with voice alert)
-- ─────────────────────────────────────────────────────────────────────────────
local function DestroyDialog()
	local dialog = CurrentDialog
	if not dialog then
		return
	end
	CurrentDialog = nil
	Disconnect(dialog.Conn)
	pcall(function() dialog.Overlay:Destroy() end)
end

local function CloseDialog(choice)
	local dialog = CurrentDialog
	if not dialog then
		return
	end
	CurrentDialog = nil
	Disconnect(dialog.Conn)
	SafeCall(dialog.Config.Callback, choice)
	if IsGroup(dialog.Box) then
		Tween(dialog.Box, 0.18, { GroupTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	end
	Tween(dialog.Overlay, 0.18, { BackgroundTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
	taskDelay(0.19, function()
		pcall(function() dialog.Overlay:Destroy() end)
	end)
end

local function RunDialog(config)
	config = config or {}
	if NierUI.Unloaded or not Gui then
		return nil
	end
	CloseDialog(nil)
	local theme = NierUI.Theme
	local kind = config.Type or "Default"
	local alert = kind == "Alert" or kind == "Warning"

	local dialog = { Config = config }
	local overlay = New("Frame", {
		Name = "Dialog", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), ZIndex = 100,
	}, Gui)
	dialog.Overlay = overlay
	Tween(overlay, 0.2, { BackgroundTransparency = 0.45 })

	local messageText = tostring(config.Message or "")
	local box = New(CanvasGroupClass, {
		Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 16),
		Size = UDim2.new(0, 460, 0, AUTOSIZE_Y and 0 or (94 + math.max(1, math.ceil(#messageText / 46)) * 18)),
		AutomaticSize = AUTOSIZE_Y, BackgroundColor3 = theme.Background, BackgroundTransparency = 0, BorderSizePixel = 0,
		Active = true,
	}, overlay)
	dialog.Box = box
	local accent = alert and theme.Alert or theme.Accent
	New("UICorner", { CornerRadius = UDim.new(0, 6) }, box)
	New("UIStroke", { Color = accent, Thickness = 1, Transparency = 0.25, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, box)
	New("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = E("SortType", "LayoutOrder") }, box)
	New("UIPadding", { PaddingTop = UDim.new(0, 24), PaddingBottom = UDim.new(0, 22), PaddingLeft = UDim.new(0, 26), PaddingRight = UDim.new(0, 26) }, box)

	local title = New("TextLabel", {
		Name = "Title", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), TextXAlignment = E("TextXAlignment", "Left"),
		TextSize = 15, TextColor3 = alert and theme.Alert or theme.Text, Text = Spaced(string.upper(tostring(config.Title or "Alert"))), LayoutOrder = 1,
	}, box)
	ApplyFont(title)
	-- the same title treatment as the main window: a short accent bar above and a square before the text
	New("UIPadding", { PaddingLeft = UDim.new(0, 18) }, title)
	New("Frame", { Name = "Square", BackgroundColor3 = accent, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(6, 6) }, title)
	New("Frame", { Name = "Accent", BackgroundColor3 = accent, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, -10), Size = UDim2.fromOffset(28, 2) }, title)
	local message = New("TextLabel", {
		Name = "Message", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = E("AutomaticSize", "Y"),
		TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Top"), TextSize = 13, TextColor3 = theme.Text,
		TextWrapped = true, Text = "", LayoutOrder = 2,
	}, box)
	ApplyFont(message)

	local options = config.Options or { "OK" }
	local optionsFrame = New("Frame", { Name = "Options", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 3 }, box)
	New("UIListLayout", { Padding = UDim.new(0, 8), FillDirection = E("FillDirection", "Horizontal"), HorizontalAlignment = E("HorizontalAlignment", "Right"), SortOrder = E("SortType", "LayoutOrder") }, optionsFrame)
	for index, option in ipairs(options) do
		local primary = index == 1
		local button = New("TextButton", {
			Name = "Option", AutoButtonColor = false, BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, BorderSizePixel = 0,
			Size = UDim2.new(0, 118, 1, 0), Text = tostring(option), TextSize = 12, TextColor3 = primary and theme.Text or theme.TextDim,
			Active = true, LayoutOrder = index,
		}, optionsFrame)
		ApplyFont(button)
		New("UICorner", { CornerRadius = UDim.new(0, 4) }, button)
		local restStroke = primary and 0.15 or 0.5
		local buttonStroke = New("UIStroke", { Color = theme.Accent, Thickness = 1, Transparency = restStroke, ApplyStrokeMode = E("ApplyStrokeMode", "Border") }, button)
		SafeConnect(button, "MouseEnter", function()
			Tween(button, 0.12, { BackgroundTransparency = 0 })
			Tween(buttonStroke, 0.12, { Transparency = 0 })
			button.TextColor3 = theme.AccentText
			if NierUI.Settings.HoverSounds then
				Sounds.Play("Hover")
			end
		end)
		SafeConnect(button, "MouseLeave", function()
			Tween(button, 0.12, { BackgroundTransparency = 1 })
			Tween(buttonStroke, 0.12, { Transparency = restStroke })
			button.TextColor3 = primary and theme.Text or theme.TextDim
		end)
		OnActivated(button, function()
			Sounds.Play("Click")
			CloseDialog(option)
		end)
	end

	local scale = New("UIScale", { Scale = 0.94 }, box)
	if IsGroup(box) then
		box.GroupTransparency = 1
		Tween(box, 0.25, { GroupTransparency = 0 })
	end
	Tween(scale, 0.3, { Scale = 1 }, E("EasingStyle", "Back"), E("EasingDirection", "Out"))

	dialog.Conn = SafeConnect(UserInputService, "InputBegan", function(input, gameProcessed)
		if IsKeyboard(input) and IsKey(input, "Escape") and not gameProcessed then
			CloseDialog(nil)
		end
	end)
	CurrentDialog = dialog

	Sounds.Play("Dialog")
	if alert then
		PlayVoice("VoiceWarning", "Notify")
	else
		PlayVoice("VoiceNotify", "Notify")
	end
	Typewrite(message, messageText, { Speed = 90 })
	return {
		Close = function(choice)
			CloseDialog(choice)
		end,
	}
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Boot sequence
-- ─────────────────────────────────────────────────────────────────────────────
local function DefaultBootLines()
	return {
		"N I E R   U I      //      SYSTEM BOOT",
		"",
		"> LOADING INTERFACE ............ OK",
		"> ESTABLISHING LINK ............ OK",
		"> AUTHENTICATING USER .......... OK",
		"",
		"> SYSTEM READY",
	}
end

function RunBoot(done)
	if not Gui then
		BuildRoot()
	end
	if NierUI.Unloaded then
		return
	end
	local lines = NierUI.Settings.BootLines or DefaultBootLines()
	local overlay = New("Frame", {
		Name = "Boot", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1), ZIndex = 200,
	}, Gui)
	BootOverlay = overlay
	local theme = NierUI.Theme
	-- heading: the library name in wide letter-spacing with a rule beneath it
	local heading = New("TextLabel", {
		Name = "Heading", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 48, 0.5, -154),
		Size = UDim2.new(1, -96, 0, 34), TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Bottom"),
		TextSize = 28, TextColor3 = theme.Accent, Text = Spaced("NIER UI"),
	}, overlay)
	ApplyFont(heading)
	local rule = New("Frame", {
		Name = "Rule", BackgroundColor3 = theme.Accent, BackgroundTransparency = 0.5, BorderSizePixel = 0,
		Position = UDim2.new(0, 48, 0.5, -146), Size = UDim2.fromOffset(140, 1),
	}, overlay)
	local subrule = New("Frame", {
		Name = "SubRule", BackgroundColor3 = theme.Line, BackgroundTransparency = 0.7, BorderSizePixel = 0,
		Position = UDim2.new(0, 196, 0.5, -146), Size = UDim2.new(1, -244, 0, 1),
	}, overlay)
	-- a large halftone grid on the right cascades in while the log types
	local halftone, squares = MakeHalftone(overlay, {}, { Position = UDim2.new(1, -120, 0.5, -100), Size = 96, Square = 6, Gap = 12 })
	local label = New("TextLabel", {
		Name = "Text", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 48, 0.5, 0),
		Size = UDim2.new(1, -96, 0, 240), TextXAlignment = E("TextXAlignment", "Left"), TextYAlignment = E("TextYAlignment", "Top"),
		TextSize = 13, TextColor3 = theme.Text, TextTransparency = 0.1, Text = "",
	}, overlay)
	ApplyFont(label)
	for i, square in ipairs(squares) do
		square.Visible = false
		taskDelay(0.1 + i * 0.015, function()
			if not NierUI.Unloaded and overlay.Parent then square.Visible = true end
		end)
	end
	local hint = New("TextLabel", {
		Name = "Hint", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 48, 1, -36),
		Size = UDim2.new(1, -96, 0, 16), TextXAlignment = E("TextXAlignment", "Left"), TextSize = 11, TextColor3 = NierUI.Theme.TextDim,
		TextTransparency = 0.3, Text = "[ ANY KEY ]  SKIP",
	}, overlay)
	ApplyFont(hint)
	local barBack = New("Frame", {
		Name = "BarBack", BackgroundColor3 = NierUI.Theme.Line, BackgroundTransparency = 0.75, BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 48, 0.5, 132), Size = UDim2.new(1, -96, 0, 1),
	}, overlay)
	local bar = New("Frame", { Name = "Bar", BackgroundColor3 = NierUI.Theme.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, barBack)

	local total = 0
	for _, line in ipairs(lines) do
		total += #line
	end
	if total <= 0 then
		total = 1
	end

	local skipped = false
	local conn = SafeConnect(UserInputService, "InputBegan", function()
		skipped = true
	end)

	taskSpawn(function()
		local buffer = {}
		local typed = 0
		local function flush()
			label.Text = table.concat(buffer)
			bar.Size = UDim2.fromScale(typed / total, 1)
		end
		Sounds.Play("Boot")
		for lineIndex, line in ipairs(lines) do
			if lineIndex > 1 then
				buffer[#buffer + 1] = "\n"
				flush()
				taskWait(0.08)
			end
			for i = 1, #line do
				if skipped or NierUI.Unloaded then
					break
				end
				buffer[#buffer + 1] = line:sub(i, i)
				typed += 1
				flush()
				if i % 5 == 0 then
					Sounds.Play("Type")
				end
				taskWait(0.014)
			end
		end
		if not skipped then
			taskWait(0.45)
			PlayVoice("VoiceReady", "Notify")
			taskWait(0.2)
		end
		Disconnect(conn)
		Tween(overlay, 0.5, { BackgroundTransparency = 1 }, E("EasingStyle", "Quint"), E("EasingDirection", "In"))
		Tween(label, 0.3, { TextTransparency = 1 })
		Tween(heading, 0.3, { TextTransparency = 1 })
		Tween(rule, 0.3, { BackgroundTransparency = 1 })
		Tween(subrule, 0.3, { BackgroundTransparency = 1 })
		Tween(halftone, 0.3, { BackgroundTransparency = 1 })
		Tween(hint, 0.3, { TextTransparency = 1 })
		Tween(barBack, 0.3, { BackgroundTransparency = 1 })
		taskWait(0.5)
		if BootOverlay == overlay then
			BootOverlay = nil
		end
		pcall(function() overlay:Destroy() end)
		if done then
			done()
		end
	end)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Global input handling
-- ─────────────────────────────────────────────────────────────────────────────
OnInputBegan = function(input, gameProcessed)
	if NierUI.Unloaded then
		return
	end
	local window = NierUI.Window

	-- A keybind element is waiting for the user to press a key
	if ListeningKeybind then
		if not gameProcessed then
			local el = ListeningKeybind
			if IsKeyboard(input) and IsKey(input, "Escape") then
				el._stopListening(nil)
			elseif IsKeyboard(input) then
				el._stopListening(input.KeyCode)
			else
				el._stopListening(input.UserInputType)
			end
		end
		return
	end

	if IsKeyboard(input) then
		if IsKey(input, "Escape") and not gameProcessed then
			if CurrentDialog then
				CloseDialog(nil)
			elseif ActivePopup then
				ClosePopup()
			end
			return
		end
		if gameProcessed then
			return
		end
		if window and input.KeyCode == NierUI.Settings.Keybind then
			window:Toggle()
			return
		end
		for _, el in ipairs(KeybindElements) do
			if not el.Destroyed and MatchesBind(input, el.Value) then
				SafeCall(el._callback)
			end
		end
		return
	end

	if gameProcessed then
		return
	end
	-- A click anywhere outside closes an open popup
	local clicked = InputTypeName(input)
	if ActivePopup and (clicked == "MouseButton1" or clicked == "MouseButton2" or clicked == "Touch") then
		-- a press on the control that owns the popup is handled by that control, not by us
		local owner = ActivePopup.Owner
		local target = owner and (owner.Root or owner)
		if not (target and Inside(target, input.Position)) then
			ClosePopup()
		end
	end
end

function NierUI:Dialog(config)
	return RunDialog(config)
end
function NierUI:CloseDialog(choice)
	CloseDialog(choice)
end
function NierUI:DestroyDialog()
	DestroyDialog()
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Config saving / loading (executors that expose a filesystem)
-- ─────────────────────────────────────────────────────────────────────────────
local UnloadCallbacks = {}

local function ConfigFolder()
	return NierUI.Settings.SaveFolder
end

local function ConfigPath(name)
	return ConfigFolder() .. "/" .. tostring(name) .. ".json"
end

local function EncodeValue(value)
	local kind = typeof(value)
	if kind == "EnumItem" then
		return { __e = true, t = value.EnumType, n = value.Name }
	elseif kind == "table" then
		if value.__c or value.__set then
			return value
		end
		-- a multi-select set: store the option names in a stable order
		local items = {}
		for key in pairs(value) do
			items[#items + 1] = tostring(key)
		end
		table.sort(items)
		return { __set = true, items = items }
	end
	return value
end

local function DecodeValue(value)
	if type(value) ~= "table" then
		return value
	end
	if value.__e then
		local ok, item = pcall(function() return Enum[value.t][value.n] end)
		return ok and item or nil
	elseif value.__set then
		local set = {}
		for _, name in ipairs(value.items or {}) do
			set[name] = true
		end
		return set
	end
	return value
end

function NierUI:SaveConfig(name)
	if type(writefile) ~= "function" then
		warn("[NierUI] SaveConfig: writefile is not available in this environment")
		return false
	end
	name = tostring(name or "config")
	local data = {}
	for _, el in ipairs(AllElements) do
		if not el.Destroyed and not el._excludeFromConfig and el._getConfigValue then
			data[el._id] = EncodeValue(el:_getConfigValue())
		end
	end
	local ok, err = pcall(function()
		if type(makefolder) == "function" then
			pcall(makefolder, ConfigFolder())
		end
		writefile(ConfigPath(name), HttpService:JSONEncode(data))
	end)
	if not ok then
		warn("[NierUI] SaveConfig failed: " .. tostring(err))
	end
	return ok
end

function NierUI:LoadConfig(name)
	if type(readfile) ~= "function" then
		return false
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(ConfigPath(name or "config")))
	end)
	if not ok or type(data) ~= "table" then
		return false
	end
	for _, el in ipairs(AllElements) do
		local raw = data[el._id]
		if raw ~= nil and not el._excludeFromConfig and el._applyConfigValue then
			pcall(el._applyConfigValue, el, DecodeValue(raw))
		end
	end
	return true
end

function NierUI:GetConfigs()
	local names = {}
	if type(listfiles) ~= "function" then
		return names
	end
	local ok, files = pcall(listfiles, ConfigFolder())
	if not ok then
		return names
	end
	for _, path in ipairs(files) do
		local name = string.match(tostring(path), "([^/\\]+)%.json$")
		if name then
			names[#names + 1] = name
		end
	end
	table.sort(names)
	return names
end

function NierUI:DeleteConfig(name)
	if type(delfile) ~= "function" then
		return false
	end
	local ok = pcall(delfile, ConfigPath(name))
	return ok
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Public API
-- ─────────────────────────────────────────────────────────────────────────────
function NierUI:SetTheme(theme)
	for key, value in pairs(theme or {}) do
		if NierUI.Theme[key] ~= nil then
			NierUI.Theme[key] = value
		end
	end
	local window = NierUI.Window
	if window and not window._destroyed then
		window._width, window._height = NierUI.Theme.WindowWidth, NierUI.Theme.WindowHeight
		window.Root.Size = UDim2.fromOffset(window._width, window._height)
		window:_updateScale()
	end
	for _, painter in pairs(Painters) do
		pcall(painter, NierUI.Theme)
	end
end

function NierUI:GetTheme()
	return table.clone(NierUI.Theme)
end

function NierUI:SetSound(name, id, speed, volume)
	if name == nil then
		return
	end
	NierUI.Sounds[name] = id
	local def = SoundDef[name]
	if speed or volume then
		def = def or {}
		def.Speed = speed or def.Speed or 1
		def.Volume = volume or def.Volume or 1
		SoundDef[name] = def
	end
	Sounds.Create(name)
end

-- Replace every sound at once: NierUI:SetSounds{ Click = 123, Tab = 456, ... }
function NierUI:SetSounds(ids)
	for name, id in pairs(ids or {}) do
		self:SetSound(name, id)
	end
end

function NierUI:SetSoundMix(name, speed, volume)
	local def = SoundDef[name] or {}
	def.Speed = speed or def.Speed or 1
	def.Volume = volume or def.Volume or 1
	SoundDef[name] = def
end

function NierUI:SetVolume(volume)
	NierUI.Settings.Volume = math.clamp(tonumber(volume) or 0.5, 0, 1)
end

function NierUI:SetSoundEnabled(enabled)
	NierUI.Settings.SoundEnabled = enabled and true or false
end

function NierUI:SetKeybind(key)
	NierUI.Settings.Keybind = key
	if NierUI.Window then
		NierUI.Window:_updateKeybindHint()
	end
end

function NierUI:GetWindow()
	return NierUI.Window
end

function NierUI:Toggle()
	if NierUI.Window then
		NierUI.Window:Toggle()
	end
end

function NierUI:OnUnload(callback)
	if type(callback) == "function" then
		table.insert(UnloadCallbacks, callback)
	end
end

function NierUI:Destroy()
	if NierUI.Unloaded then
		return
	end
	NierUI.Unloaded = true
	DestroyDialog()
	ClosePopup()
	ActivePopup = nil
	for _, conn in ipairs(GlobalConns) do
		Disconnect(conn)
	end
	GlobalConns = {}
	local window = NierUI.Window
	if window then
		window:Destroy()
	end
	for _, toast in ipairs(Toasts) do
		pcall(function() toast.Canvas:Destroy() end)
	end
	table.clear(Toasts)
	if BootOverlay then
		pcall(function() BootOverlay:Destroy() end)
		BootOverlay = nil
	end
	for _, el in ipairs(AllElements) do
		pcall(function() el:Destroy() end)
	end
	table.clear(AllElements)
	if Gui then
		pcall(function() Gui:Destroy() end)
	end
	-- remove the container folder we created under CoreGui / PlayerGui
	if GuiFolder then
		pcall(function() GuiFolder:Destroy() end)
	end
	Gui, NotifyHolder, soundFolder, GuiFolder = nil, nil, nil, nil
	for _, callback in ipairs(UnloadCallbacks) do
		SafeCall(callback)
	end
end

pcall(function()
	if type(getgenv) == "function" then
		getgenv().NierUI = NierUI
	end
end)

return NierUI
