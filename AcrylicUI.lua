--[[
	AcrylicUI v1.0.0
	Acrylic-glass interface library for Roblox executor scripts.

	Single file. No asset dependencies. Drag, resize, minimize,
	tabs, sections, toggles, sliders, dropdowns, multi-dropdowns,
	inputs, keybinds, color pickers, dialogs, toasts, tooltips,
	config save/load.

	Usage:
		local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/you/AcrylicUI/main/AcrylicUI.lua"))()
		local Window = Library:CreateWindow({ Title = "My Hub", Subtitle = "v1.0", ToggleKey = "RightShift" })
		local Tab = Window:Tab("Aimbot", "\226\151\142")
		local Sec = Tab:Section("Targeting", "left")
		Sec:Toggle({ Name = "Enabled", Default = true, Flag = "aim_enabled", Callback = function(v) end })
]]

local Library = {}
Library.__index = Library
Library.Version = "1.0.0"
Library.Flags = {}
Library.Windows = {}
Library._elements = {}
Library._configFolder = "AcrylicUI"

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")

local Theme = {
	Accent = Color3.fromRGB(142, 128, 255),
	AccentDark = Color3.fromRGB(104, 92, 210),
	Background = Color3.fromRGB(17, 17, 21),
	Panel = Color3.fromRGB(27, 27, 33),
	PanelLight = Color3.fromRGB(40, 40, 49),
	Text = Color3.fromRGB(240, 240, 246),
	SubText = Color3.fromRGB(150, 150, 168),
	Outline = Color3.fromRGB(255, 255, 255),
	Success = Color3.fromRGB(94, 214, 143),
	Warning = Color3.fromRGB(255, 193, 92),
	Danger = Color3.fromRGB(255, 96, 112),
	Info = Color3.fromRGB(122, 172, 255),
	Font = Enum.Font.Gotham,
	FontMedium = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
}
Library.Theme = Theme

-- internals ---------------------------------------------------------------

local function new(class, props, parent)
	local inst = Instance.new(class)
	local par = parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			par = v
		else
			inst[k] = v
		end
	end
	inst.Parent = par
	return inst
end

local function corner(obj, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, obj)
end

local function stroke(obj, color, thickness, transparency)
	return new("UIStroke", {
		Color = color or Theme.Outline,
		Thickness = thickness or 1,
		Transparency = transparency or 0.85,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, obj)
end

local function padding(obj, left, right, top, bottom)
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, left or 0),
		PaddingRight = UDim.new(0, right or left or 0),
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or top or 0),
	}, obj)
end

local function listLayout(obj, gap, order)
	return new("UIListLayout", {
		Padding = UDim.new(0, gap or 0),
		SortOrder = order or Enum.SortOrder.LayoutOrder,
	}, obj)
end

local function label(parent, props)
	local p = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Theme.Font,
		Text = "",
		TextColor3 = Theme.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
	}
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	return new("TextLabel", p, parent)
end

local function button(parent, props)
	local p = {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.fromScale(1, 1),
	}
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	return new("TextButton", p, parent)
end

local function tween(inst, props, duration, style, direction)
	local t = TweenService:Create(
		inst,
		TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function trim(value, maxLen)
	value = tostring(value or "")
	if #value > maxLen then
		return string.sub(value, 1, math.max(maxLen - 3, 1)) .. "..."
	end
	return value
end

local function roundTo(value, step, decimals)
	if step and step > 0 then
		value = math.floor(value / step + 0.5) * step
	end
	local mult = 10 ^ (decimals or 0)
	return math.floor(value * mult + 0.5) / mult
end

local function formatNumber(value, decimals)
	decimals = decimals or 0
	if decimals <= 0 then
		return tostring(math.floor(value + 0.5))
	end
	return string.format("%." .. decimals .. "f", value)
end

local function toKeyCode(value, fallback)
	if typeof(value) == "EnumItem" and value.EnumType == Enum.KeyCode then
		return value
	end
	if type(value) == "string" then
		local ok, kc = pcall(function()
			return Enum.KeyCode[value]
		end)
		if ok and kc then
			return kc
		end
	end
	return fallback
end

local function keyName(value)
	if typeof(value) == "EnumItem" then
		return value.Name
	end
	return tostring(value or "None")
end

local function guiParent()
	local ok, hui = pcall(function()
		if gethui then
			return gethui()
		end
		return nil
	end)
	if ok and hui then
		return hui
	end
	local ok2, cg = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok2 and cg then
		local ok3 = pcall(function()
			local probe = Instance.new("Folder")
			probe.Parent = cg
			probe:Destroy()
		end)
		if ok3 then
			return cg
		end
	end
	return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local function protect(gui)
	if protectgui then
		pcall(protectgui, gui)
	end
	local env = getgenv and getgenv()
	if env and env.syn and env.syn.protect_gui then
		pcall(env.syn.protect_gui, gui)
	end
	if syn and syn.protect_gui then
		pcall(syn.protect_gui, gui)
	end
end

local function mountGui(gui)
	local ok = pcall(function()
		gui.Parent = guiParent()
	end)
	if not ok then
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
end

-- base element ------------------------------------------------------------

local Element = {}
Element.__index = Element

function Element:_init(flag, default, callback)
	self.Flag = flag
	self.Value = default
	self._callbacks = {}
	self.Connections = {}
	if callback then
		table.insert(self._callbacks, callback)
	end
	if flag then
		Library.Flags[flag] = default
		Library._elements[flag] = self
	end
	return self
end

function Element:OnChanged(fn)
	table.insert(self._callbacks, fn)
	return fn
end

function Element:_fire(value)
	self.Value = value
	if self.Flag then
		Library.Flags[self.Flag] = value
	end
	for _, fn in ipairs(self._callbacks) do
		local ok, err = pcall(fn, value)
		if not ok then
			warn("[AcrylicUI] callback error: " .. tostring(err))
		end
	end
end

function Element:Set(value)
	self.Value = value
	if self.Flag then
		Library.Flags[self.Flag] = value
	end
	if self._apply then
		self._apply(value)
	end
end

function Element:Get()
	return self.Value
end

function Element:SetVisible(visible)
	if self.Row then
		self.Row.Visible = visible
	end
end

function Element:_serialize(value)
	return value
end

function Element:_deserialize(value)
	return value
end

local function hexColor(color)
	return string.format(
		"#%02X%02X%02X",
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

-- window ------------------------------------------------------------------

local Window = {}
Window.__index = Window

function Library:CreateWindow(config)
	config = config or {}
	local winSize = config.Size or Vector2.new(720, 470)
	winSize = Vector2.new(math.max(winSize.X, 640), math.max(winSize.Y, 340))

	local gui = new("ScreenGui", {
		Name = "AcrylicUI_" .. tostring(math.random(100000, 999999)),
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
		Enabled = true,
	})
	protect(gui)
	mountGui(gui)

	local win = setmetatable({
		GUI = gui,
		Size = winSize,
		Tabs = {},
		Windows = Library.Windows,
		Minimized = false,
		Closed = false,
		Title = config.Title or "AcrylicUI",
		Subtitle = config.Subtitle or "v" .. Library.Version,
		ToggleKey = toKeyCode(config.ToggleKey, Enum.KeyCode.RightShift),
		Popup = nil,
	}, Window)
	table.insert(Library.Windows, win)

	local blur = nil
	if config.Acrylic ~= false then
		local ok, result = pcall(function()
			return new("BlurEffect", {
				Name = "AcrylicUIBlur",
				Size = config.BlurSize or 18,
				Enabled = true,
			}, Lighting)
		end)
		if ok then
			blur = result
		end
	end
	win.Blur = blur

	local root = new("Frame", {
		Name = "Root",
		Size = UDim2.fromOffset(winSize.X + 8, winSize.Y + 8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 1,
	}, gui)

	local shadow = new("Frame", {
		Name = "Shadow",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, root)
	corner(shadow, 18)
	stroke(shadow, Theme.Accent, 1, 0.92)

	local main = new("Frame", {
		Name = "Main",
		Size = UDim2.fromOffset(winSize.X, winSize.Y),
		Position = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Theme.Background,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 2,
	}, root)
	corner(main, 14)
	stroke(main, Theme.Outline, 1, 0.85)

	local sheen = new("Frame", {
		Name = "Sheen",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 1,
		Active = false,
	}, main)
	corner(sheen, 14)
	new("UIGradient", {
		Rotation = 118,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.955),
			NumberSequenceKeypoint.new(0.45, 1),
			NumberSequenceKeypoint.new(0.55, 0.99),
			NumberSequenceKeypoint.new(1, 0.965),
		}),
	}, sheen)

	local topbar = new("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 10,
	}, main)

	local logo = new("Frame", {
		Name = "Logo",
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.fromOffset(16, 10),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 11,
	}, topbar)
	corner(logo, 8)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Theme.Accent, Color3.fromRGB(96, 88, 200)),
	}, logo)
	label(logo, {
		Name = "Letter",
		Text = string.sub(win.Title, 1, 1):upper(),
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 12,
	})

	local title = label(topbar, {
		Name = "Title",
		Text = win.Title,
		Font = Theme.FontBold,
		TextSize = 14,
		Position = UDim2.fromOffset(54, 8),
		Size = UDim2.new(1, -190, 0, 17),
		ZIndex = 11,
	})
	local subtitle = label(topbar, {
		Name = "Subtitle",
		Text = win.Subtitle,
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(54, 25),
		Size = UDim2.new(1, -190, 0, 14),
		ZIndex = 11,
	})

	local closeButton = button(topbar, {
		Name = "Close",
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.new(1, -38, 0, 11),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	corner(closeButton, 7)
	label(closeButton, {
		Text = "✕",
		TextSize = 13,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 13,
	})
	local minimizeButton = button(topbar, {
		Name = "Minimize",
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.new(1, -68, 0, 11),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 1,
		ZIndex = 12,
	})
	corner(minimizeButton, 7)
	local minimizeGlyph = label(minimizeButton, {
		Text = "−",
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 13,
	})

	closeButton.MouseEnter:Connect(function()
		tween(closeButton, { BackgroundTransparency = 0.82 }, 0.12)
	end)
	closeButton.MouseLeave:Connect(function()
		tween(closeButton, { BackgroundTransparency = 1 }, 0.12)
	end)

	local sidebar = new("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, 152, 1, -48),
		Position = UDim2.fromOffset(0, 48),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.955,
		BorderSizePixel = 0,
		ZIndex = 8,
	}, main)
	corner(sidebar, 0)
	local sidebarLine = new("Frame", {
		Name = "Line",
		Size = UDim2.new(0, 1, 1, 0),
		Position = UDim2.new(1, -1, 0, 0),
		BackgroundColor3 = Theme.Outline,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		ZIndex = 9,
	}, sidebar)

	local searchBox = new("TextBox", {
		Name = "Search",
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 10),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.94,
		BorderSizePixel = 0,
		Font = Theme.Font,
		Text = "",
		TextSize = 12,
		TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		PlaceholderText = "⌕  Search",
		PlaceholderColor3 = Theme.SubText,
		ClearTextOnFocus = false,
		ZIndex = 9,
	}, sidebar)
	corner(searchBox, 8)
	stroke(searchBox, Theme.Outline, 1, 0.94)
	padding(searchBox, 10, 8, 0, 0)

	local tabList = new("ScrollingFrame", {
		Name = "Tabs",
		Size = UDim2.new(1, -20, 1, -100),
		Position = UDim2.fromOffset(10, 48),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Theme.Outline,
		ScrollBarImageTransparency = 0.85,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 9,
	}, sidebar)
	listLayout(tabList, 4)

	local footer = new("Frame", {
		Name = "Footer",
		Size = UDim2.new(1, -20, 0, 36),
		Position = UDim2.new(0, 10, 1, -46),
		BackgroundTransparency = 1,
		ZIndex = 9,
	}, sidebar)
	label(footer, {
		Name = "ToggleHint",
		Text = "Toggle · " .. win.ToggleKey.Name,
		TextSize = 10,
		TextColor3 = Theme.SubText,
		Size = UDim2.new(1, 0, 0, 14),
	})
	label(footer, {
		Name = "Version",
		Text = win.Title .. " · AcrylicUI",
		TextSize = 9,
		TextColor3 = Theme.SubText,
		TextTransparency = 0.25,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 14),
	})

	local content = new("Frame", {
		Name = "Content",
		Size = UDim2.new(1, -152, 1, -48),
		Position = UDim2.fromOffset(152, 48),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, main)

	local headerTitle = label(content, {
		Name = "HeaderTitle",
		Text = "Tab",
		Font = Theme.FontBold,
		TextSize = 17,
		Position = UDim2.fromOffset(18, 10),
		Size = UDim2.new(1, -36, 0, 21),
		ZIndex = 6,
	})
	local headerSub = label(content, {
		Name = "HeaderSub",
		Text = "",
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(18, 31),
		Size = UDim2.new(1, -36, 0, 14),
		ZIndex = 6,
	})
	local headerLine = new("Frame", {
		Name = "HeaderLine",
		Size = UDim2.new(1, -36, 0, 1),
		Position = UDim2.fromOffset(18, 54),
		BackgroundColor3 = Theme.Outline,
		BackgroundTransparency = 0.94,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, content)

	local pageHolder = new("Frame", {
		Name = "Pages",
		Size = UDim2.new(1, 0, 1, -56),
		Position = UDim2.fromOffset(0, 56),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 6,
	}, content)

	win.Root = root
	win.Main = main
	win.Shadow = shadow
	win.Topbar = topbar
	win.Sidebar = sidebar
	win.Content = content
	win.PageHolder = pageHolder
	win.TabList = tabList
	win.SearchBox = searchBox
	win.HeaderTitle = headerTitle
	win.HeaderSub = headerSub
	win.MinimizeGlyph = minimizeGlyph
	win.MinimizeButton = minimizeButton

	-- minimize / close -----------------------------------------------------
	function win:Minimize()
		self.Minimized = not self.Minimized
		local minimized = self.Minimized
		if not minimized then
			self.Sidebar.Visible = true
			self.Content.Visible = true
		end
		self.MinimizeGlyph.Text = minimized and "□" or "−"
		tween(self.Main, { Size = UDim2.fromOffset(self.Size.X, minimized and 48 or self.Size.Y) }, 0.22)
		tween(self.Root, { Size = UDim2.fromOffset(self.Size.X + 8, minimized and 56 or self.Size.Y + 8) }, 0.22)
		task.delay(0.2, function()
			if self.Minimized then
				self.Sidebar.Visible = false
				self.Content.Visible = false
			end
		end)
	end

	function win:Toggle()
		if self.Closed then
			return
		end
		self.GUI.Enabled = not self.GUI.Enabled
	end

	function win:Show()
		self.GUI.Enabled = true
	end

	function win:Hide()
		self.GUI.Enabled = false
	end

	function win:Destroy()
		self.Closed = true
		if self._toggleConn then
			self._toggleConn:Disconnect()
			self._toggleConn = nil
		end
		if self.PopupOnClose then
			pcall(self.PopupOnClose)
			self.PopupOnClose = nil
		end
		if self.Popup then
			self.Popup:Destroy()
			self.Popup = nil
		end
		if self.PopupScrim then
			self.PopupScrim:Destroy()
			self.PopupScrim = nil
		end
		self.PopupOwner = nil
		for _, tab in ipairs(self.Tabs) do
			for _, section in ipairs(tab.Sections) do
				for _, element in ipairs(section.Elements) do
					for _, conn in ipairs(element.Connections or {}) do
						conn:Disconnect()
					end
					element.Connections = {}
					if element.Flag then
						if Library._elements[element.Flag] == element then
							Library._elements[element.Flag] = nil
							Library.Flags[element.Flag] = nil
						end
					end
					if Library._listeningKeybind == element then
						Library._listeningKeybind = nil
					end
				end
			end
		end
		if self.Blur then
			self.Blur:Destroy()
		end
		self.GUI:Destroy()
		local index = table.find(Library.Windows, self)
		if index then
			table.remove(Library.Windows, index)
		end
	end

	win.Close = win.Destroy

	minimizeButton.MouseButton1Click:Connect(function()
		win:Minimize()
	end)
	closeButton.MouseButton1Click:Connect(function()
		win:Destroy()
	end)
	minimizeButton.MouseEnter:Connect(function()
		tween(minimizeButton, { BackgroundTransparency = 0.9 }, 0.12)
	end)
	minimizeButton.MouseLeave:Connect(function()
		tween(minimizeButton, { BackgroundTransparency = 1 }, 0.12)
	end)

	-- drag -----------------------------------------------------------------
	local dragging = false
	topbar.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local point = input.Position
		for _, control in ipairs({ closeButton, minimizeButton }) do
			local controlPos = control.AbsolutePosition
			local controlSize = control.AbsoluteSize
			if point.X >= controlPos.X and point.X <= controlPos.X + controlSize.X
				and point.Y >= controlPos.Y and point.Y <= controlPos.Y + controlSize.Y then
				return
			end
		end
		dragging = true
		local abs = root.AbsolutePosition
		root.AnchorPoint = Vector2.zero
		root.Position = UDim2.fromOffset(abs.X, abs.Y)
		local startMouse = input.Position
		local startPos = root.Position
		local moveConn
		moveConn = UserInputService.InputChanged:Connect(function(inp)
			if not dragging then
				return
			end
			if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
				local delta = inp.Position - startMouse
				root.Position = UDim2.fromOffset(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
			end
		end)
		local endConn
		endConn = UserInputService.InputEnded:Connect(function(inp)
			if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			dragging = false
			if moveConn then
				moveConn:Disconnect()
			end
			endConn:Disconnect()
			local camera = workspace.CurrentCamera
			local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
			local pos = root.AbsolutePosition
			local x = math.clamp(pos.X, -root.AbsoluteSize.X + 160, viewport.X - 120)
			local y = math.clamp(pos.Y, 0, viewport.Y - 40)
			root.Position = UDim2.fromOffset(x, y)
		end)
	end)

	-- resize ---------------------------------------------------------------
	if config.Resizable ~= false then
		local grip = new("TextButton", {
			Name = "ResizeGrip",
			Text = "◢",
			Font = Theme.Font,
			TextSize = 10,
			TextColor3 = Theme.SubText,
			TextTransparency = 0.35,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(1, -20, 1, -20),
			ZIndex = 12,
		}, main)
		grip.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local startMouse = input.Position
			local startSize = Vector2.new(main.AbsoluteSize.X, main.AbsoluteSize.Y)
			local moveConn
			moveConn = UserInputService.InputChanged:Connect(function(inp)
				if inp.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end
				local delta = inp.Position - startMouse
				local camera = workspace.CurrentCamera
				local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
				local w = math.clamp(startSize.X + delta.X, 640, math.max(viewport.X - 60, 640))
				local h = math.clamp(startSize.Y + delta.Y, 340, math.max(viewport.Y - 60, 340))
				win.Size = Vector2.new(w, h)
				main.Size = UDim2.fromOffset(w, h)
				root.Size = UDim2.fromOffset(w + 8, h + 8)
			end)
			local endConn
			endConn = UserInputService.InputEnded:Connect(function(inp)
				if inp.UserInputType ~= Enum.UserInputType.MouseButton1 then
					return
				end
				if moveConn then
					moveConn:Disconnect()
				end
				endConn:Disconnect()
			end)
		end)
	end

	-- toggle key -----------------------------------------------------------
	win._toggleConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if Library._listeningKeybind then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == win.ToggleKey then
			win:Toggle()
		end
	end)

	-- search ---------------------------------------------------------------
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		win:_filterTabs(searchBox.Text)
	end)

	win:_filterTabs("")
	return win
end

function Window:_filterTabs(query)
	query = string.lower(query or "")
	local firstVisible = nil
	for _, tab in ipairs(self.Tabs) do
		local visible = query == "" or string.find(string.lower(tab.Name), query, 1, true) ~= nil
		tab.Button.Visible = visible
		if visible and not firstVisible then
			firstVisible = tab
		end
	end
	if self.CurrentTab and not self.CurrentTab.Button.Visible and firstVisible then
		self:SelectTab(firstVisible)
	end
end

function Window:SelectTab(tab)
	if self.CurrentTab == tab then
		return
	end
	for _, t in ipairs(self.Tabs) do
		t.Selected = (t == tab)
		t.Page.Visible = t.Selected
		t._refresh()
	end
	self.CurrentTab = tab
	self.HeaderTitle.Text = tab.Name
	self.HeaderSub.Text = tab.Description or ""
end

-- tabs --------------------------------------------------------------------

local Tab = {}
Tab.__index = Tab

function Window:Tab(name, icon, description)
	local page = new("ScrollingFrame", {
		Name = "Page_" .. name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Outline,
		ScrollBarImageTransparency = 0.75,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		Visible = false,
		ZIndex = 6,
	}, self.PageHolder)
	page.ClipsDescendants = true

	local left = new("Frame", {
		Name = "Left",
		Size = UDim2.new(0.5, -24, 0, 0),
		Position = UDim2.fromOffset(16, 10),
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 7,
	}, page)
	listLayout(left, 10)

	local right = new("Frame", {
		Name = "Right",
		Size = UDim2.new(0.5, -24, 0, 0),
		Position = UDim2.new(0.5, 8, 0, 10),
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 7,
	}, page)
	listLayout(right, 10)

	local tabButton = button(self.TabList, {
		Name = "Tab_" .. name,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		LayoutOrder = #self.Tabs + 1,
		ZIndex = 9,
	})
	corner(tabButton, 8)

	local bar = new("Frame", {
		Name = "Bar",
		Size = UDim2.fromOffset(3, 16),
		Position = UDim2.new(0, 0, 0.5, -8),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 10,
	}, tabButton)
	corner(bar, 2)

	local iconLabel = label(tabButton, {
		Name = "Icon",
		Text = icon or "◈",
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.fromOffset(20, 34),
		ZIndex = 10,
	})
	local nameLabel = label(tabButton, {
		Name = "Name",
		Text = name,
		Font = Theme.FontMedium,
		TextSize = 13,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -44, 0, 34),
		ZIndex = 10,
	})

	local tab = setmetatable({
		Window = self,
		Name = name,
		Icon = icon or "◈",
		Description = description or ("Configure " .. name),
		Button = tabButton,
		Page = page,
		Left = left,
		Right = right,
		Bar = bar,
		IconLabel = iconLabel,
		NameLabel = nameLabel,
		Sections = {},
		Selected = false,
	}, Tab)

	local function refresh(instant)
		local active = tab.Selected
		if instant then
			tabButton.BackgroundTransparency = active and 0.86 or 1
			nameLabel.TextColor3 = active and Theme.Text or Theme.SubText
			iconLabel.TextColor3 = active and Theme.Accent or Theme.SubText
			bar.Visible = active
		else
			tween(tabButton, { BackgroundTransparency = active and 0.86 or 1 }, 0.15)
			tween(nameLabel, { TextColor3 = active and Theme.Text or Theme.SubText }, 0.15)
			tween(iconLabel, { TextColor3 = active and Theme.Accent or Theme.SubText }, 0.15)
			bar.Visible = active
		end
	end
	tab._refresh = refresh

	tabButton.MouseEnter:Connect(function()
		if not tab.Selected then
			tween(tabButton, { BackgroundTransparency = 0.94 }, 0.12)
		end
	end)
	tabButton.MouseLeave:Connect(function()
		if not tab.Selected then
			tween(tabButton, { BackgroundTransparency = 1 }, 0.12)
		end
	end)
	tabButton.MouseButton1Click:Connect(function()
		tab.Window:SelectTab(tab)
	end)

	table.insert(self.Tabs, tab)

	local function updateCanvas()
		local height = math.max(left.AbsoluteSize.Y, right.AbsoluteSize.Y) + 24
		page.CanvasSize = UDim2.fromOffset(0, height)
	end
	tab._updateCanvas = updateCanvas
	left:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCanvas)
	right:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCanvas)

	if #self.Tabs == 1 then
		self:SelectTab(tab)
	end
	refresh(true)
	return tab
end

function Tab:Select()
	self.Window:SelectTab(self)
end

-- sections ----------------------------------------------------------------

local Section = {}
Section.__index = Section

function Tab:Section(name, side)
	side = (side == "right" or side == "Right") and "right" or "left"
	local parent = side == "right" and self.Right or self.Left
	local card = new("Frame", {
		Name = "Section_" .. name,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.18,
		BorderSizePixel = 0,
		LayoutOrder = #self.Sections + 1,
		ZIndex = 8,
	}, parent)
	corner(card, 10)
	stroke(card, Theme.Outline, 1, 0.94)
	padding(card, 12, 12, 10, 12)
	listLayout(card, 7)

	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		LayoutOrder = 0,
		ZIndex = 9,
	}, card)
	label(header, {
		Text = string.format('<font color="%s">▍</font> %s', hexColor(Theme.Accent), name),
		Font = Theme.FontMedium,
		TextSize = 12,
		RichText = true,
		TextColor3 = Theme.Text,
		ZIndex = 10,
	})

	local section = setmetatable({
		Tab = self,
		Window = self.Window,
		Name = name,
		Side = side,
		Card = card,
		Header = header,
		_order = 0,
		Elements = {},
	}, Section)
	table.insert(self.Sections, section)
	task.defer(self._updateCanvas)
	return section
end

function Section:_nextOrder()
	self._order = self._order + 1
	return self._order
end

function Section:AddElement(element)
	table.insert(self.Elements, element)
	task.defer(self.Tab._updateCanvas)
	return element
end

local function safe(fn, ...)
	if not fn then
		return
	end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[AcrylicUI] " .. tostring(err))
	end
end

local function makeRow(section, height, tooltipText)
	local row = new("Frame", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Theme.Outline,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		LayoutOrder = section:_nextOrder(),
		ZIndex = 9,
	}, section.Card)
	corner(row, 6)
	row.MouseEnter:Connect(function()
		tween(row, { BackgroundTransparency = 0.965 }, 0.12)
		if tooltipText and tooltipText ~= "" then
			Library:_showTooltip(tooltipText, row)
		end
	end)
	row.MouseLeave:Connect(function()
		tween(row, { BackgroundTransparency = 1 }, 0.12)
		if tooltipText and tooltipText ~= "" then
			Library:_hideTooltip()
		end
	end)
	return row
end

-- elements ----------------------------------------------------------------

function Section:Button(opts)
	opts = opts or {}
	local btn = new("TextButton", {
		Name = "Button_" .. tostring(opts.Name or ""),
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = self:_nextOrder(),
		ZIndex = 9,
	}, self.Card)
	corner(btn, 8)
	stroke(btn, Theme.Accent, 1, 0.55)
	label(btn, {
		Text = opts.Name or "Button",
		Font = Theme.FontMedium,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Text,
		ZIndex = 10,
	})
	btn.MouseEnter:Connect(function()
		tween(btn, { BackgroundTransparency = 0.72 }, 0.12)
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, { BackgroundTransparency = 0.82 }, 0.12)
	end)
	btn.MouseButton1Click:Connect(function()
		safe(opts.Callback)
	end)

	local element = setmetatable({
		Row = btn,
		Name = opts.Name,
		Connections = {},
		Kind = "Button",
	}, Element)
	element:_init(nil, nil, nil)
	element.SetText = function(self, text)
		local lbl = btn:FindFirstChildOfClass("TextLabel")
		if lbl then
			lbl.Text = text
		end
	end
	return self:AddElement(element)
end

function Section:Toggle(opts)
	opts = opts or {}
	local row = makeRow(self, 34, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Toggle",
		TextSize = 13,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -70, 0, 34),
		ZIndex = 10,
	})
	local switch = button(row, {
		Name = "Switch",
		Size = UDim2.fromOffset(38, 20),
		Position = UDim2.new(1, -44, 0.5, -10),
		BackgroundColor3 = Theme.PanelLight,
		ZIndex = 10,
	})
	corner(switch, 10)
	local switchStroke = stroke(switch, Theme.Outline, 1, 0.9)
	local knob = new("Frame", {
		Name = "Knob",
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.fromOffset(2, 2),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		ZIndex = 11,
	}, switch)
	corner(knob, 8)

	local element = setmetatable({
		Row = row,
		Switch = switch,
		Knob = knob,
		NameLabel = name,
		Connections = {},
		Kind = "Toggle",
	}, Element)
	element:_init(opts.Flag, opts.Default == true, opts.Callback)

	element._apply = function(value)
		local on = value == true
		tween(switch, { BackgroundColor3 = on and Theme.Accent or Theme.PanelLight }, 0.16)
		tween(knob, { Position = UDim2.fromOffset(on and 20 or 2, 2) }, 0.16)
	end
	element._apply(element.Value)

	local function flip()
		local value = not element.Value
		element._apply(value)
		element:_fire(value)
	end
	switch.MouseButton1Click:Connect(flip)
	row.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local point = input.Position
		local pos = switch.AbsolutePosition
		local size = switch.AbsoluteSize
		if point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y then
			return
		end
		flip()
	end)
	switch.MouseEnter:Connect(function()
		tween(switchStroke, { Transparency = 0.55, Color = Theme.Accent }, 0.12)
	end)
	switch.MouseLeave:Connect(function()
		tween(switchStroke, { Transparency = 0.9, Color = Theme.Outline }, 0.12)
	end)

	return self:AddElement(element)
end

function Section:Slider(opts)
	opts = opts or {}
	local function make(name, fallback)
		return opts[name] ~= nil and opts[name] or fallback
	end
	local min = make("Min", 0)
	local max = make("Max", 100)
	if max <= min then
		max = min + 1
	end
	local step = make("Step", 1)
	local decimals = make("Decimals", 0)
	local suffix = make("Suffix", "")

	local row = makeRow(self, 52, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Slider",
		TextSize = 13,
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -90, 0, 18),
		ZIndex = 10,
	})
	local valueLabel = label(row, {
		Name = "Value",
		Text = "",
		TextSize = 12,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -86, 0, 4),
		Size = UDim2.fromOffset(80, 18),
		ZIndex = 10,
	})
	local range = new("TextButton", {
		Name = "Range",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, 14),
		Position = UDim2.fromOffset(8, 30),
		ZIndex = 10,
	}, row)
	local track = new("Frame", {
		Name = "Track",
		Size = UDim2.new(1, 0, 0, 6),
		Position = UDim2.new(0, 0, 0.5, -3),
		BackgroundColor3 = Theme.PanelLight,
		BorderSizePixel = 0,
		ZIndex = 10,
	}, range)
	corner(track, 3)
	local trackStroke = stroke(track, Theme.Outline, 1, 0.92)
	local fill = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 11,
	}, track)
	corner(fill, 3)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Theme.Accent, Color3.fromRGB(110, 180, 255)),
	}, fill)
	local knob = new("Frame", {
		Name = "Knob",
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		ZIndex = 12,
	}, range)
	corner(knob, 7)
	stroke(knob, Theme.Accent, 1, 0.2)

	local element = setmetatable({
		Row = row,
		Range = range,
		Track = track,
		Fill = fill,
		Knob = knob,
		NameLabel = name,
		ValueLabel = valueLabel,
		Connections = {},
		Kind = "Slider",
	}, Element)
	element:_init(opts.Flag, roundTo(math.clamp(make("Default", min), min, max), step, decimals), opts.Callback)

	element._apply = function(value)
		value = math.clamp(roundTo(value, step, decimals), min, max)
		element.Value = value
		if element.Flag then
			Library.Flags[element.Flag] = value
		end
		local alpha = (value - min) / (max - min)
		valueLabel.Text = formatNumber(value, decimals) .. suffix
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
	end
	element._apply(element.Value)

	local function setFromInput(input)
		local width = math.max(track.AbsoluteSize.X, 1)
		local alpha = math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1)
		local value = math.clamp(roundTo(min + (max - min) * alpha, step, decimals), min, max)
		element._apply(value)
		element:_fire(value)
	end

	range.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		setFromInput(input)
		local moveConn
		moveConn = UserInputService.InputChanged:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
				setFromInput(inp)
			end
		end)
		local endConn
		endConn = UserInputService.InputEnded:Connect(function(inp)
			if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if moveConn then
				moveConn:Disconnect()
			end
			endConn:Disconnect()
		end)
	end)
	range.MouseEnter:Connect(function()
		tween(trackStroke, { Transparency = 0.5, Color = Theme.Accent }, 0.12)
	end)
	range.MouseLeave:Connect(function()
		tween(trackStroke, { Transparency = 0.92, Color = Theme.Outline }, 0.12)
	end)

	return self:AddElement(element)
end

function Section:Input(opts)
	opts = opts or {}
	local row = makeRow(self, 46, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Input",
		TextSize = 11,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(6, 1),
		Size = UDim2.new(1, -80, 0, 15),
		ZIndex = 10,
	})
	local box = new("TextBox", {
		Name = "Box",
		Size = UDim2.new(1, -12, 0, 24),
		Position = UDim2.fromOffset(6, 18),
		BackgroundColor3 = Theme.PanelLight,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Font = Theme.Font,
		Text = "",
		TextSize = 12,
		TextColor3 = Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		PlaceholderText = opts.Placeholder or "Type here...",
		PlaceholderColor3 = Theme.SubText,
		ClearTextOnFocus = false,
		ZIndex = 10,
	}, row)
	corner(box, 6)
	local boxStroke = stroke(box, Theme.Outline, 1, 0.9)
	padding(box, 8, 8, 0, 0)

	local element = setmetatable({
		Row = row,
		Box = box,
		NameLabel = name,
		Connections = {},
		Kind = "Input",
	}, Element)
	element:_init(opts.Flag, tostring(opts.Default or ""), opts.Callback)

	element._apply = function(value)
		value = tostring(value or "")
		element.Value = value
		if element.Flag then
			Library.Flags[element.Flag] = value
		end
		box.Text = value
	end
	element._apply(element.Value)

	box.Focused:Connect(function()
		tween(boxStroke, { Transparency = 0.4, Color = Theme.Accent }, 0.12)
	end)
	box.FocusLost:Connect(function(enterPressed)
		tween(boxStroke, { Transparency = 0.9, Color = Theme.Outline }, 0.12)
		local text = box.Text
		element._apply(text)
		if enterPressed or opts.EnterOnly == false then
			element:_fire(text)
		end
	end)
	element.Set = function(self, value)
		self.Value = value
		if self.Flag then
			Library.Flags[self.Flag] = value
		end
		self._apply(value)
	end

	return self:AddElement(element)
end

function Section:Label(opts)
	if type(opts) == "string" then
		opts = { Text = opts }
	end
	opts = opts or {}
	local row = label(self.Card, {
		Name = "Label",
		Text = opts.Text or "",
		TextSize = opts.Size or 12,
		TextColor3 = opts.Color or Theme.SubText,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = self:_nextOrder(),
		ZIndex = 9,
	})
	local element = setmetatable({
		Row = row,
		Connections = {},
		Kind = "Label",
	}, Element)
	element:_init(nil, opts.Text, nil)
	element._apply = function(value)
		row.Text = tostring(value or "")
	end
	element.SetText = function(self, text)
		row.Text = tostring(text)
	end
	return self:AddElement(element)
end

function Section:Paragraph(opts)
	opts = opts or {}
	local box = new("Frame", {
		Name = "Paragraph",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.PanelLight,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		LayoutOrder = self:_nextOrder(),
		ZIndex = 9,
	}, self.Card)
	corner(box, 8)
	padding(box, 10, 10, 8, 8)
	listLayout(box, 3)
	if opts.Title then
		label(box, {
			Text = opts.Title,
			Font = Theme.FontMedium,
			TextSize = 12,
			Size = UDim2.new(1, 0, 0, 16),
			ZIndex = 10,
		})
	end
	label(box, {
		Text = opts.Text or "",
		TextSize = 11,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 10,
	})
	local element = setmetatable({
		Row = box,
		Connections = {},
		Kind = "Paragraph",
	}, Element)
	element:_init(nil, nil, nil)
	return self:AddElement(element)
end

function Section:Divider()
	local line = new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.Outline,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		LayoutOrder = self:_nextOrder(),
		ZIndex = 9,
	}, self.Card)
	local element = setmetatable({
		Row = line,
		Connections = {},
		Kind = "Divider",
	}, Element)
	element:_init(nil, nil, nil)
	return self:AddElement(element)
end

-- popups ------------------------------------------------------------------

local function closePopup(win)
	if win.Popup then
		win.Popup:Destroy()
		win.Popup = nil
	end
	if win.PopupScrim then
		win.PopupScrim:Destroy()
		win.PopupScrim = nil
	end
	if win.PopupOnClose then
		safe(win.PopupOnClose)
		win.PopupOnClose = nil
	end
	win.PopupOwner = nil
end

local function openPopup(win, anchor, width, height)
	closePopup(win)
	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
	if viewport.X < width + 16 or viewport.Y < height + 16 then
		viewport = Vector2.new(math.max(viewport.X, width + 16), math.max(viewport.Y, height + 16))
	end
	local x = math.clamp(anchor.AbsolutePosition.X + anchor.AbsoluteSize.X - width, 8, math.max(viewport.X - width - 8, 8))
	local y = anchor.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 6
	if y + height > viewport.Y - 10 then
		y = math.max(anchor.AbsolutePosition.Y - height - 6, 8)
	end
	local scrim = new("TextButton", {
		Name = "AcrylicPopupScrim",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		ZIndex = 400,
	}, win.GUI)
	local popup = new("Frame", {
		Name = "AcrylicPopup",
		Size = UDim2.fromOffset(width, height),
		Position = UDim2.fromOffset(x, y),
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.03,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
		ZIndex = 401,
	}, win.GUI)
	corner(popup, 10)
	stroke(popup, Theme.Outline, 1, 0.82)
	local scale = new("UIScale", { Scale = 0.95 }, popup)
	tween(scale, { Scale = 1 }, 0.14)
	win.Popup = popup
	win.PopupScrim = scrim
	scrim.MouseButton1Click:Connect(function()
		closePopup(win)
	end)
	return popup
end

local function copyTable(source)
	local target = {}
	for key, value in pairs(source or {}) do
		target[key] = value
	end
	return target
end

-- dropdown ----------------------------------------------------------------

function Section:Dropdown(opts)
	opts = opts or {}
	local sectionWindow = self.Window
	local options = {}
	for index, value in ipairs(opts.Options or {}) do
		options[index] = tostring(value)
	end
	local multi = opts.Multi == true

	local row = makeRow(self, 34, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Dropdown",
		TextSize = 13,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -156, 0, 34),
		ZIndex = 10,
	})
	local selector = button(row, {
		Name = "Selector",
		Size = UDim2.fromOffset(136, 24),
		Position = UDim2.new(1, -142, 0.5, -12),
		BackgroundColor3 = Theme.PanelLight,
		BackgroundTransparency = 0.4,
		ZIndex = 10,
	})
	corner(selector, 6)
	local selectorStroke = stroke(selector, Theme.Outline, 1, 0.9)
	local selectedLabel = label(selector, {
		Name = "Selected",
		Text = "Select...",
		TextSize = 12,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -30, 0, 24),
		ZIndex = 11,
	})
	local chevron = label(selector, {
		Name = "Chevron",
		Text = "⌄",
		TextSize = 14,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(1, -24, 0, 0),
		Size = UDim2.fromOffset(18, 24),
		ZIndex = 11,
	})

	local element = setmetatable({
		Row = row,
		Selector = selector,
		SelectedLabel = selectedLabel,
		Chevron = chevron,
		Options = options,
		Multi = multi,
		Connections = {},
		Kind = "Dropdown",
	}, Element)

	local default
	if multi then
		default = copyTable(opts.Default)
	else
		default = opts.Default or options[1] or ""
	end
	element:_init(opts.Flag, default, opts.Callback)

	element._apply = function(value)
		element.Value = value
		if element.Flag then
			Library.Flags[element.Flag] = value
		end
		if multi then
			local picked = {}
			if type(value) == "table" then
				for _, item in pairs(value) do
					if typeof(item) == "string" then
						picked[item] = true
					end
				end
			end
			element._picked = picked
			local names = {}
			for _, option in ipairs(options) do
				if picked[option] then
					table.insert(names, option)
				end
			end
			selectedLabel.Text = trim(#names > 0 and table.concat(names, ", ") or "None", 18)
		else
			element._picked = { [tostring(value or "")] = true }
			selectedLabel.Text = trim(tostring(value or "Select..."), 18)
		end
	end
	element._apply(element.Value)

	element.SetOptions = function(_, newOptions, keepSelection)
		local incoming = {}
		for index, value in ipairs(newOptions or {}) do
			incoming[index] = tostring(value)
		end
		table.clear(options)
		for index, value in ipairs(incoming) do
			options[index] = value
		end
		if sectionWindow.PopupOwner == element then
			closePopup(sectionWindow)
		end
		local current = element.Value
		if multi then
			local picked = {}
			if keepSelection and type(current) == "table" then
				for _, item in pairs(current) do
					if table.find(options, tostring(item)) then
						table.insert(picked, tostring(item))
					end
				end
			end
			element._apply(picked)
		else
			if keepSelection and table.find(options, tostring(current)) then
				element._apply(current)
			else
				element._apply(options[1] or "")
			end
		end
	end

	local function refreshChevron(open)
		tween(chevron, { Rotation = open and 180 or 0 }, 0.14)
		tween(selectorStroke, { Color = open and Theme.Accent or Theme.Outline, Transparency = open and 0.5 or 0.9 }, 0.14)
	end

	local function show()
		local win = self.Window
		local hasSearch = opts.Search ~= false and #options > 7
		local width = math.max(selector.AbsoluteSize.X, 196)
		local height = math.min(#options * 28 + 10 + (hasSearch and 38 or 0), 252)
		local popup = openPopup(win, selector, width, height)
		win.PopupOwner = element
		win.PopupOnClose = function()
			refreshChevron(false)
		end
		refreshChevron(true)

		local listY = 4
		local searchBox = nil
		if hasSearch then
			searchBox = new("TextBox", {
				Name = "Search",
				Size = UDim2.new(1, -12, 0, 26),
				Position = UDim2.fromOffset(6, 6),
				BackgroundColor3 = Theme.PanelLight,
				BackgroundTransparency = 0.4,
				BorderSizePixel = 0,
				Font = Theme.Font,
				Text = "",
				TextSize = 12,
				TextColor3 = Theme.Text,
				TextXAlignment = Enum.TextXAlignment.Left,
				PlaceholderText = "Search...",
				PlaceholderColor3 = Theme.SubText,
				ClearTextOnFocus = false,
				ZIndex = 403,
			}, popup)
			corner(searchBox, 6)
			padding(searchBox, 8, 8, 0, 0)
			listY = 38
		end

		local list = new("ScrollingFrame", {
			Name = "List",
			Size = UDim2.new(1, 0, 1, -listY),
			Position = UDim2.fromOffset(0, listY),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = Theme.Outline,
			ScrollBarImageTransparency = 0.8,
			CanvasSize = UDim2.fromOffset(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 402,
		}, popup)
		padding(list, 4, 6, 2, 6)
		listLayout(list, 2)

		if searchBox then
			searchBox:GetPropertyChangedSignal("Text"):Connect(function()
				local query = string.lower(searchBox.Text)
				for _, child in ipairs(list:GetChildren()) do
					local optionName = child:GetAttribute("AcrylicOption")
					if optionName then
						child.Visible = query == "" or string.find(string.lower(optionName), query, 1, true) ~= nil
					end
				end
			end)
		end

		local optionButtons = {}
		local paints = {}
		for index, option in ipairs(options) do
			local selected = element._picked and element._picked[option]
			local optionButton = new("TextButton", {
				Name = "Option_" .. option,
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundColor3 = Theme.Outline,
				BackgroundTransparency = selected and 0.88 or 1,
				BorderSizePixel = 0,
				LayoutOrder = index,
				ZIndex = 403,
			}, list)
			corner(optionButton, 6)
			optionButton:SetAttribute("AcrylicOption", option)
			optionButtons[index] = optionButton

			local optionLabel = label(optionButton, {
				Name = "OptionLabel",
				Text = option,
				TextSize = 12,
				TextColor3 = selected and Theme.Text or Theme.SubText,
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.new(1, -32, 0, 28),
				ZIndex = 404,
			})
			local check = label(optionButton, {
				Name = "Check",
				Text = selected and "✓" or "",
				TextSize = 12,
				TextColor3 = Theme.Accent,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.new(1, -24, 0, 0),
				Size = UDim2.fromOffset(18, 28),
				ZIndex = 404,
			})

			local function paint()
				local isSelected = element._picked and element._picked[option]
				optionButton.BackgroundTransparency = isSelected and 0.88 or 1
				optionLabel.TextColor3 = isSelected and Theme.Text or Theme.SubText
				check.Text = isSelected and "✓" or ""
			end
			paints[index] = paint

			optionButton.MouseEnter:Connect(function()
				optionButton.BackgroundTransparency = 0.94
			end)
			optionButton.MouseLeave:Connect(paint)
			optionButton.MouseButton1Click:Connect(function()
				if multi then
					local current = copyTable(element._picked)
					if current[option] then
						current[option] = nil
					else
						current[option] = true
					end
					local listValue = {}
					for _, item in ipairs(options) do
						if current[item] then
							table.insert(listValue, item)
						end
					end
					element._apply(listValue)
					element:_fire(listValue)
					for _, repaint in ipairs(paints) do
						repaint()
					end
				else
					element._apply(option)
					element:_fire(option)
					closePopup(win)
				end
			end)
		end
	end

	selector.MouseButton1Click:Connect(function()
		if self.Window.PopupOwner == element then
			closePopup(self.Window)
			return
		end
		show()
	end)
	selector.MouseEnter:Connect(function()
		if self.Window.PopupOwner ~= element then
			tween(selectorStroke, { Color = Theme.Accent, Transparency = 0.6 }, 0.12)
		end
	end)
	selector.MouseLeave:Connect(function()
		if self.Window.PopupOwner ~= element then
			tween(selectorStroke, { Color = Theme.Outline, Transparency = 0.9 }, 0.12)
		end
	end)

	return self:AddElement(element)
end

-- keybind -----------------------------------------------------------------

function Section:Keybind(opts)
	opts = opts or {}
	local mode = opts.Mode == "Hold" and "Hold" or "Toggle"
	local row = makeRow(self, 34, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Keybind",
		TextSize = 13,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -124, 0, 34),
		ZIndex = 10,
	})
	local bind = button(row, {
		Name = "Bind",
		Size = UDim2.fromOffset(104, 24),
		Position = UDim2.new(1, -110, 0.5, -12),
		BackgroundColor3 = Theme.PanelLight,
		BackgroundTransparency = 0.4,
		ZIndex = 10,
	})
	corner(bind, 6)
	local bindStroke = stroke(bind, Theme.Outline, 1, 0.9)
	local bindLabel = label(bind, {
		Name = "Key",
		Text = "None",
		TextSize = 12,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 11,
	})

	local element = setmetatable({
		Row = row,
		Bind = bind,
		BindLabel = bindLabel,
		Mode = mode,
		State = false,
		Listening = false,
		Connections = {},
		Kind = "Keybind",
	}, Element)
	element:_init(opts.Flag, tostring(opts.Default or "None"), opts.Callback)

	local function fireState(state)
		element.State = state
		for _, fn in ipairs(element._callbacks) do
			safe(fn, state)
		end
	end

	local function paint()
		if element.Listening then
			bindLabel.Text = "Press a key..."
			bindLabel.TextColor3 = Theme.Accent
			bindStroke.Transparency = 0.4
			bindStroke.Color = Theme.Accent
		else
			bindLabel.Text = tostring(element.Value or "None")
			bindLabel.TextColor3 = (element.Value == "None" and Theme.SubText) or Theme.Text
			bindStroke.Transparency = 0.9
			bindStroke.Color = Theme.Outline
		end
		if element.Flag then
			Library.Flags[element.Flag] = element.Value
		end
	end

	element._apply = function(value)
		element.Value = tostring(value or "None")
		element.State = false
		element.Listening = false
		if Library._listeningKeybind == element then
			Library._listeningKeybind = nil
		end
		paint()
	end
	element._apply(element.Value)

	local function setListening(value)
		if value then
			local previous = Library._listeningKeybind
			if previous and previous ~= element then
				previous.Listening = false
				if previous._paint then
					previous._paint()
				end
			end
			Library._listeningKeybind = element
		elseif Library._listeningKeybind == element then
			Library._listeningKeybind = nil
		end
		element.Listening = value
		paint()
	end
	element._paint = paint

	element.Set = function(self, value)
		self.Value = tostring(value or "None")
		if self.Flag then
			Library.Flags[self.Flag] = self.Value
		end
		self.State = false
		self.Listening = false
		if Library._listeningKeybind == element then
			Library._listeningKeybind = nil
		end
		paint()
	end

	element.GetState = function()
		return element.State
	end

	bind.MouseButton1Click:Connect(function()
		setListening(not element.Listening)
	end)
	bind.MouseButton2Click:Connect(function()
		setListening(false)
		element:Set("None")
	end)
	bind.MouseEnter:Connect(function()
		if not element.Listening then
			tween(bindStroke, { Color = Theme.Accent, Transparency = 0.6 }, 0.12)
		end
	end)
	bind.MouseLeave:Connect(function()
		if not element.Listening then
			tween(bindStroke, { Color = Theme.Outline, Transparency = 0.9 }, 0.12)
		end
	end)

	element.Connections[#element.Connections + 1] = UserInputService.InputBegan:Connect(function(input)
		if Library._listeningKeybind and Library._listeningKeybind ~= element then
			return
		end
		if element.Listening then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Escape then
					setListening(false)
				else
					setListening(false)
					element:Set(input.KeyCode.Name)
				end
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				setListening(false)
				element:Set("None")
			end
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode.Name ~= element.Value then
			return
		end
		if mode == "Hold" then
			fireState(true)
		else
			fireState(not element.State)
		end
	end)

	element.Connections[#element.Connections + 1] = UserInputService.InputEnded:Connect(function(input)
		if mode == "Hold" and element.State and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == element.Value then
			fireState(false)
		end
	end)

	return self:AddElement(element)
end

-- color picker ------------------------------------------------------------

local function parseHex(text)
	text = string.gsub(tostring(text or ""), "#", "")
	if #text ~= 6 then
		return nil
	end
	local r = tonumber(string.sub(text, 1, 2), 16)
	local g = tonumber(string.sub(text, 3, 4), 16)
	local b = tonumber(string.sub(text, 5, 6), 16)
	if not r or not g or not b then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

function Section:ColorPicker(opts)
	opts = opts or {}
	local row = makeRow(self, 34, opts.Tooltip)
	local name = label(row, {
		Name = "Name",
		Text = opts.Name or "Color",
		TextSize = 13,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -80, 0, 34),
		ZIndex = 10,
	})
	local swatch = button(row, {
		Name = "Swatch",
		Size = UDim2.fromOffset(46, 22),
		Position = UDim2.new(1, -52, 0.5, -11),
		BackgroundColor3 = Theme.Accent,
		ZIndex = 10,
	})
	corner(swatch, 6)
	local swatchStroke = stroke(swatch, Theme.Outline, 1, 0.75)

	local element = setmetatable({
		Row = row,
		Swatch = swatch,
		Connections = {},
		Kind = "ColorPicker",
	}, Element)
	element:_init(opts.Flag, opts.Default or Theme.Accent, opts.Callback)
	element._h, element._s, element._v = Color3.toHSV(element.Value)
	element._widgets = nil

	local function paintWidgets()
		local widgets = element._widgets
		if not widgets then
			return
		end
		local hue = Color3.fromHSV(element._h, 1, 1)
		widgets.base.BackgroundColor3 = hue
		widgets.cursor.Position = UDim2.fromScale(element._s, 1 - element._v)
		widgets.hueCursor.Position = UDim2.fromScale(element._h, 0.5)
		widgets.hex.Text = hexColor(Color3.fromHSV(element._h, element._s, element._v))
	end

	element._apply = function(color)
		if typeof(color) ~= "Color3" then
			color = Theme.Accent
		end
		element._h, element._s, element._v = Color3.toHSV(color)
		element.Value = color
		if element.Flag then
			Library.Flags[element.Flag] = color
		end
		swatch.BackgroundColor3 = color
		if swatchStroke then
			swatchStroke.Color = color
			swatchStroke.Transparency = 0.45
		end
		paintWidgets()
	end
	element._apply(element.Value)

	element._serialize = function(_, color)
		return { R = color.R, G = color.G, B = color.B }
	end
	element._deserialize = function(_, value)
		if typeof(value) == "Color3" then
			return value
		end
		if type(value) == "table" then
			return Color3.new(
				tonumber(value.R or value.r) or 1,
				tonumber(value.G or value.g) or 1,
				tonumber(value.B or value.b) or 1
			)
		end
		return parseHex(value) or Theme.Accent
	end

	local function openPicker()
		local win = self.Window
		local pickConnections = {}
		local popup = openPopup(win, swatch, 212, 216)
		win.PopupOwner = element
		win.PopupOnClose = function()
			element._widgets = nil
			for _, conn in ipairs(pickConnections) do
				conn:Disconnect()
			end
			table.clear(pickConnections)
		end

		local base = new("Frame", {
			Name = "SV",
			Size = UDim2.fromOffset(196, 140),
			Position = UDim2.fromOffset(8, 8),
			BackgroundColor3 = Color3.fromHSV(element._h, 1, 1),
			BorderSizePixel = 0,
			ZIndex = 402,
		}, popup)
		corner(base, 7)
		local white = new("Frame", {
			Name = "White",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			ZIndex = 403,
		}, base)
		corner(white, 7)
		new("UIGradient", {
			Rotation = 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, white)
		local black = new("Frame", {
			Name = "Black",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 404,
		}, base)
		corner(black, 7)
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, black)
		local cursor = new("Frame", {
			Name = "Cursor",
			Size = UDim2.fromOffset(12, 12),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(element._s, 1 - element._v),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 405,
		}, base)
		corner(cursor, 6)
		stroke(cursor, Color3.fromRGB(255, 255, 255), 2, 0.15)

		local svHit = new("TextButton", {
			Name = "SVHit",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(196, 140),
			Position = UDim2.fromOffset(8, 8),
			ZIndex = 406,
		}, popup)

		local hue = new("Frame", {
			Name = "Hue",
			Size = UDim2.fromOffset(196, 14),
			Position = UDim2.fromOffset(8, 156),
			BackgroundColor3 = Color3.fromRGB(255, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 402,
		}, popup)
		corner(hue, 7)
		new("UIGradient", {
			Rotation = 0,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
				ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
				ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
				ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
				ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
				ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
			}),
		}, hue)
		local hueCursor = new("Frame", {
			Name = "HueCursor",
			Size = UDim2.fromOffset(6, 18),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(element._h, 0.5),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			ZIndex = 405,
		}, hue)
		corner(hueCursor, 3)
		stroke(hueCursor, Color3.fromRGB(0, 0, 0), 1, 0.5)
		local hueHit = new("TextButton", {
			Name = "HueHit",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(196, 18),
			Position = UDim2.fromOffset(8, 154),
			ZIndex = 406,
		}, popup)

		local hex = new("TextBox", {
			Name = "Hex",
			Size = UDim2.fromOffset(196, 26),
			Position = UDim2.fromOffset(8, 182),
			BackgroundColor3 = Theme.PanelLight,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			Font = Theme.Font,
			Text = hexColor(Color3.fromHSV(element._h, element._s, element._v)),
			TextSize = 12,
			TextColor3 = Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			PlaceholderText = "#RRGGBB",
			PlaceholderColor3 = Theme.SubText,
			ClearTextOnFocus = false,
			ZIndex = 406,
		}, popup)
		corner(hex, 6)
		padding(hex, 8, 8, 0, 0)

		element._widgets = {
			base = base,
			cursor = cursor,
			hueCursor = hueCursor,
			hex = hex,
		}
		paintWidgets()

		local dragging = nil
		local function updateFromInput(input)
			if dragging == "sv" then
				local width = math.max(base.AbsoluteSize.X, 1)
				local height = math.max(base.AbsoluteSize.Y, 1)
				local s = math.clamp((input.Position.X - base.AbsolutePosition.X) / width, 0, 1)
				local v = 1 - math.clamp((input.Position.Y - base.AbsolutePosition.Y) / height, 0, 1)
				element._s, element._v = s, v
			elseif dragging == "hue" then
				local width = math.max(hue.AbsoluteSize.X, 1)
				local h = math.clamp((input.Position.X - hue.AbsolutePosition.X) / width, 0, 1)
				element._h = h
			else
				return
			end
			local color = Color3.fromHSV(element._h, element._s, element._v)
			element._apply(color)
			element:_fire(color)
		end

		svHit.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			dragging = "sv"
			updateFromInput(input)
		end)
		hueHit.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			dragging = "hue"
			updateFromInput(input)
		end)
		table.insert(pickConnections, UserInputService.InputChanged:Connect(function(input)
			if not dragging then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			updateFromInput(input)
		end))
		table.insert(pickConnections, UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = nil
			end
		end))

		hex.FocusLost:Connect(function(enterPressed)
			local color = parseHex(hex.Text)
			if color then
				element._apply(color)
				element:_fire(color)
			end
			hex.Text = hexColor(Color3.fromHSV(element._h, element._s, element._v))
		end)
	end

	swatch.MouseButton1Click:Connect(function()
		if self.Window.PopupOwner == element then
			closePopup(self.Window)
			return
		end
		openPicker()
	end)
	swatch.MouseEnter:Connect(function()
		tween(swatchStroke, { Transparency = 0.15, Thickness = 2, Color = Theme.Accent }, 0.12)
	end)
	swatch.MouseLeave:Connect(function()
		tween(swatchStroke, { Transparency = 0.45, Thickness = 1, Color = swatch.BackgroundColor3 }, 0.12)
	end)

	return self:AddElement(element)
end

-- notifications ------------------------------------------------------------

local TextService = game:GetService("TextService")

local NotifyColors = {
	Info = Theme.Info,
	Success = Theme.Success,
	Warning = Theme.Warning,
	Error = Theme.Danger,
}

local NotifyIcons = {
	Info = "i",
	Success = "✓",
	Warning = "!",
	Error = "✕",
}

function Library:_ensureNotifyGui()
	local gui = self._notifyScreen
	if gui and gui.Parent then
		return gui
	end
	gui = new("ScreenGui", {
		Name = "AcrylicUI_Notifications",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 1000,
	})
	protect(gui)
	mountGui(gui)
	local layer = new("Frame", {
		Name = "Toasts",
		Size = UDim2.fromOffset(304, 480),
		Position = UDim2.new(1, -18, 0, 18),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, gui)
	new("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	}, layer)
	self._notifyScreen = gui
	self._notifyLayer = layer
	self._notifyOrder = self._notifyOrder or 0
	return gui
end

function Library:Notify(options)
	if type(options) == "string" then
		options = { Title = options }
	end
	options = options or {}
	local kind = options.Kind or options.Type or "Info"
	local color = NotifyColors[kind] or Theme.Info
	local icon = NotifyIcons[kind] or "i"
	self:_ensureNotifyGui()
	self._notifyOrder = (self._notifyOrder or 0) + 1

	local holder = new("CanvasGroup", {
		Name = "Toast",
		Size = UDim2.new(1, 0, 0, 68),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = self._notifyOrder,
		GroupTransparency = 1,
		ZIndex = 2,
	}, self._notifyLayer)

	local panel = new("TextButton", {
		Name = "Panel",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.03,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 2,
	}, holder)
	corner(panel, 10)
	stroke(panel, Theme.Outline, 1, 0.86)
	local accent = new("Frame", {
		Name = "Accent",
		Size = UDim2.new(0, 3, 1, -20),
		Position = UDim2.fromOffset(0, 10),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, panel)
	corner(accent, 2)
	local glyph = label(panel, {
		Name = "Glyph",
		Text = icon,
		Font = Theme.FontBold,
		TextSize = 12,
		TextColor3 = color,
		BackgroundColor3 = color,
		BackgroundTransparency = 0.82,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = 3,
	})
	corner(glyph, 11)
	label(panel, {
		Name = "Title",
		Text = tostring(options.Title or kind),
		Font = Theme.FontMedium,
		TextSize = 13,
		TextColor3 = Theme.Text,
		Position = UDim2.fromOffset(46, 10),
		Size = UDim2.new(1, -58, 0, 18),
		ZIndex = 3,
	})
	label(panel, {
		Name = "Body",
		Text = tostring(options.Text or options.Content or options.Description or ""),
		TextSize = 11,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(46, 28),
		Size = UDim2.new(1, -58, 0, 30),
		ZIndex = 3,
	})

	local scale = new("UIScale", { Scale = 0.94 }, holder)
	tween(holder, { GroupTransparency = 0 }, 0.16)
	tween(scale, { Scale = 1 }, 0.22, Enum.EasingStyle.Back)

	local handle = { _alive = true }
	function handle:Dismiss()
		if not self._alive then
			return
		end
		self._alive = false
		if not holder or not holder.Parent then
			return
		end
		tween(holder, { GroupTransparency = 1 }, 0.14)
		tween(scale, { Scale = 0.94 }, 0.14)
		task.delay(0.16, function()
			if holder and holder.Parent then
				holder:Destroy()
			end
		end)
	end
	panel.MouseButton1Click:Connect(function()
		handle:Dismiss()
	end)

	local duration = options.Duration
	if duration == nil then
		duration = 4
	end
	if duration and duration > 0 then
		task.delay(duration, function()
			handle:Dismiss()
		end)
	end
	return handle
end

Library.Toast = Library.Notify

-- tooltip ------------------------------------------------------------------

function Library:_showTooltip(text, anchor)
	if not text or text == "" or not anchor or not anchor.Parent then
		return
	end
	self:_hideTooltip()
	local gui = anchor:FindFirstAncestorOfClass("ScreenGui")
	if not gui then
		return
	end
	local width = 216
	local textSize = TextService:GetTextSize(tostring(text), 11, Theme.Font, Vector2.new(width - 16, 800))
	local height = math.max(textSize.Y + 16, 30)
	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local x = anchor.AbsolutePosition.X + anchor.AbsoluteSize.X - width
	if x < 8 then
		x = 8
	end
	if x + width > viewport.X - 8 then
		x = math.max(viewport.X - width - 8, 8)
	end
	local y = anchor.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 8
	if y + height > viewport.Y - 8 then
		y = math.max(anchor.AbsolutePosition.Y - height - 8, 8)
	end
	local tip = new("CanvasGroup", {
		Name = "AcrylicTooltip",
		Size = UDim2.fromOffset(width, height),
		Position = UDim2.fromOffset(x, y),
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		ZIndex = 600,
	}, gui)
	corner(tip, 8)
	stroke(tip, Theme.Outline, 1, 0.8)
	padding(tip, 8, 8, 8, 8)
	label(tip, {
		Name = "Text",
		Text = tostring(text),
		TextSize = 11,
		TextColor3 = Theme.Text,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 601,
	})
	self._tooltip = tip
	self._tooltipAnchor = anchor
	tween(tip, { GroupTransparency = 0 }, 0.12)
end

function Library:_hideTooltip()
	local tip = self._tooltip
	self._tooltip = nil
	self._tooltipAnchor = nil
	if not tip then
		return
	end
	if tip.Parent then
		tween(tip, { GroupTransparency = 1 }, 0.1)
		task.delay(0.12, function()
			if tip and tip.Parent then
				tip:Destroy()
			end
		end)
	end
end

-- dialogs ------------------------------------------------------------------

function Library:Dialog(options)
	options = options or {}
	local host = self.Windows[#self.Windows]
	local gui = (host and not host.Closed and host.GUI) or self:_ensureNotifyGui()

	local scrim = new("TextButton", {
		Name = "AcrylicDialogScrim",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 500,
	}, gui)
	local card = new("Frame", {
		Name = "AcrylicDialog",
		Size = UDim2.fromOffset(340, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 501,
	}, gui)
	corner(card, 12)
	stroke(card, Theme.Outline, 1, 0.82)
	padding(card, 16, 16, 14, 16)
	listLayout(card, 8)
	local scale = new("UIScale", { Scale = 0.94 }, card)
	tween(scale, { Scale = 1 }, 0.18, Enum.EasingStyle.Back)

	label(card, {
		Name = "Title",
		Text = tostring(options.Title or "Notice"),
		Font = Theme.FontBold,
		TextSize = 16,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 1,
		ZIndex = 502,
	})
	label(card, {
		Name = "Body",
		Text = tostring(options.Text or options.Content or ""),
		TextSize = 12,
		TextColor3 = Theme.SubText,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = 502,
	})

	local inputBox = nil
	if options.Input then
		inputBox = new("TextBox", {
			Name = "Input",
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = Theme.PanelLight,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Font = Theme.Font,
			Text = tostring(options.Default or ""),
			PlaceholderText = options.Placeholder or "Type here...",
			PlaceholderColor3 = Theme.SubText,
			TextSize = 12,
			TextColor3 = Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
			LayoutOrder = 3,
			ZIndex = 502,
		}, card)
		corner(inputBox, 6)
		padding(inputBox, 8, 8, 0, 0)
	end

	local actions = new("Frame", {
		Name = "Actions",
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = inputBox and 4 or 3,
		ZIndex = 502,
	}, card)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, actions)

	local function makeAction(name, text, accent, order)
		local action = new("TextButton", {
			Name = name,
			Size = UDim2.fromOffset(96, 30),
			BackgroundColor3 = accent and Theme.Accent or Theme.PanelLight,
			BackgroundTransparency = accent and 0.12 or 0.35,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			ZIndex = 503,
		}, actions)
		corner(action, 7)
		if accent then
			stroke(action, Theme.Accent, 1, 0.35)
		end
		label(action, {
			Text = text,
			Font = Theme.FontMedium,
			TextSize = 12,
			TextColor3 = accent and Color3.fromRGB(255, 255, 255) or Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 504,
		})
		action.MouseEnter:Connect(function()
			tween(action, { BackgroundTransparency = accent and 0.02 or 0.22 }, 0.12)
		end)
		action.MouseLeave:Connect(function()
			tween(action, { BackgroundTransparency = accent and 0.12 or 0.35 }, 0.12)
		end)
		return action
	end

	local confirmButton = makeAction("Confirm", options.ConfirmText or "Confirm", true, 2)
	local cancelButton = nil
	if options.Cancel ~= false and options.ShowCancel ~= false then
		cancelButton = makeAction("Cancel", options.CancelText or "Cancel", false, 1)
	end

	local closed = false
	local keyConn = nil
	local handle = {}

	local function close()
		if closed then
			return
		end
		closed = true
		if keyConn then
			keyConn:Disconnect()
			keyConn = nil
		end
		for index, dialog in ipairs(Library._dialogs or {}) do
			if dialog == handle then
				table.remove(Library._dialogs, index)
				break
			end
		end
		tween(scrim, { BackgroundTransparency = 1 }, 0.12)
		tween(scale, { Scale = 0.94 }, 0.12)
		task.delay(0.14, function()
			if scrim and scrim.Parent then
				scrim:Destroy()
			end
			if card and card.Parent then
				card:Destroy()
			end
		end)
	end

	local function confirm()
		local value = inputBox and inputBox.Text or nil
		close()
		safe(options.OnConfirm or options.Callback, value)
	end
	local function cancel()
		close()
		safe(options.OnCancel)
	end

	function handle:Close()
		close()
	end

	confirmButton.MouseButton1Click:Connect(confirm)
	if cancelButton then
		cancelButton.MouseButton1Click:Connect(cancel)
	end
	if options.Dismissable ~= false then
		scrim.MouseButton1Click:Connect(cancel)
	end
	keyConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			cancel()
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			local focused = UserInputService:GetFocusedTextBox()
			if focused and focused ~= inputBox then
				return
			end
			confirm()
		end
	end)

	self._dialogs = self._dialogs or {}
	table.insert(self._dialogs, handle)
	return handle
end

function Library:Prompt(options)
	local copy = {}
	for key, value in pairs(options or {}) do
		copy[key] = value
	end
	copy.Input = true
	return self:Dialog(copy)
end

function Library:Alert(options)
	local copy = {}
	for key, value in pairs(options or {}) do
		copy[key] = value
	end
	copy.Cancel = false
	return self:Dialog(copy)
end

function Window:Notify(options)
	return Library:Notify(options)
end

function Window:Dialog(options)
	return Library:Dialog(options)
end

-- configs ------------------------------------------------------------------

local function configSafeName(name)
	name = tostring(name or "default")
	name = string.gsub(name, "[^%w%-_ ]", "")
	name = string.gsub(name, "^%s*(.-)%s*$", "%1")
	if name == "" then
		name = "default"
	end
	return name
end

function Library:_configPath(name)
	return self._configFolder .. "/" .. configSafeName(name) .. ".json"
end

function Library:_ensureConfigFolder()
	if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
		return true
	end
	local ok, exists = pcall(isfolder, self._configFolder)
	if ok and exists then
		return true
	end
	return pcall(makefolder, self._configFolder)
end

function Library:SaveConfig(name)
	if type(writefile) ~= "function" then
		warn("[AcrylicUI] writefile is unavailable in this executor; config was not saved.")
		return false, "writefile unavailable"
	end
	if not self:_ensureConfigFolder() then
		return false, "config folder unavailable"
	end
	local data = {}
	for flag, element in pairs(self._elements) do
		local ok, encoded = pcall(function()
			return element:_serialize(element.Value)
		end)
		if ok then
			data[flag] = encoded
		else
			warn("[AcrylicUI] failed to serialize flag: " .. tostring(flag))
		end
	end
	local encodedOk, json = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if not encodedOk then
		return false, json
	end
	local writeOk, err = pcall(writefile, self:_configPath(name), json)
	if not writeOk then
		return false, err
	end
	return true, self:_configPath(name)
end

function Library:LoadConfig(name, fireCallbacks)
	if type(readfile) ~= "function" then
		return false, "readfile unavailable"
	end
	local path = self:_configPath(name)
	local readOk, raw = pcall(readfile, path)
	if not readOk or type(raw) ~= "string" then
		return false, "could not read " .. path
	end
	local decodeOk, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not decodeOk or type(data) ~= "table" then
		return false, "invalid config file"
	end
	local applied = 0
	for flag, value in pairs(data) do
		local element = self._elements[flag]
		if element then
			local valueOk, decoded = pcall(function()
				return element:_deserialize(value)
			end)
			if valueOk then
				element:Set(decoded)
				if fireCallbacks and element.Kind ~= "Keybind" then
					element:_fire(element.Value)
				end
				applied = applied + 1
			end
		else
			self.Flags[flag] = value
		end
	end
	return true, applied
end

function Library:ListConfigs()
	local names = {}
	if type(listfiles) ~= "function" then
		return names
	end
	local ok, files = pcall(listfiles, self._configFolder)
	if not ok or type(files) ~= "table" then
		return names
	end
	for _, path in ipairs(files) do
		local file = string.match(path, "([^/\\]+)%.json$")
		if file then
			table.insert(names, file)
		end
	end
	table.sort(names)
	return names
end

function Library:DeleteConfig(name)
	if type(delfile) ~= "function" then
		return false, "delfile unavailable"
	end
	local ok, err = pcall(delfile, self:_configPath(name))
	if not ok then
		return false, err
	end
	return true
end

function Library:ConfigExists(name)
	if type(isfile) == "function" then
		local ok, exists = pcall(isfile, self:_configPath(name))
		if ok then
			return exists == true
		end
	end
	for _, file in ipairs(self:ListConfigs()) do
		if file == configSafeName(name) then
			return true
		end
	end
	return false
end

function Library:SetFlag(flag, value)
	local element = self._elements[flag]
	if element then
		element:Set(value)
	else
		self.Flags[flag] = value
	end
end

function Library:GetFlag(flag)
	return self.Flags[flag]
end

function Library:Unload()
	self:_hideTooltip()
	for index = #(self._dialogs or {}), 1, -1 do
		local dialog = self._dialogs[index]
		if dialog then
			dialog:Close()
		end
	end
	for index = #self.Windows, 1, -1 do
		local win = self.Windows[index]
		if win then
			win:Destroy()
		end
	end
	if self._notifyScreen then
		self._notifyScreen:Destroy()
		self._notifyScreen = nil
		self._notifyLayer = nil
	end
end

Library.GetConfigs = Library.ListConfigs

return Library
