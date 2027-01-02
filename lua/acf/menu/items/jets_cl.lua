local ACF = ACF

local NToLbf = 0.224809

local DryColor    = Color(65, 65, 255)
local BurnerColor = Color(255, 65, 65)
local SoundColor  = Color(127, 127, 127)

local function Phrase(Name) return language.GetPhrase("acf.menu.jets." .. Name) end

local function GetSpecs(Jet)
	return ACF.JetSpecs(Jet:Get("Type"), Jet:Get("Bypass"), Jet:Get("Thrust"), Jet:Get("Era"), Jet:Get("Afterburner"), Jet:Get("Compressor"))
end

-- Thrust in newtons, both ways people know it
local function FormatThrust(Newtons)
	return Phrase("thrust"):format(Newtons / 1000, string.Comma(math.Round(Newtons * NToLbf)))
end

local function FormatFuel(Liters)
	return Phrase("fuel"):format(Liters, Liters * ACF.LToGal)
end

local function GetStats(Specs, WantsBurner)
	local Lines = {}
	local Burn  = Specs.Static * Specs.Fuel / 3600 / 0.8 * 60 -- L/min
	local Still = Specs.Type ~= "Ramjet"

	Lines[#Lines + 1] = Phrase(Still and "stats_static" or "stats_ram"):format(FormatThrust(Specs.Static))

	if Specs.Afterburner then
		Lines[#Lines + 1] = Phrase("stats_burner"):format(FormatThrust(Specs.Static * Specs.Boost))
		Lines[#Lines + 1] = Phrase(Specs.Bypass > 0 and "stats_boost" or "stats_boost_turbojet"):format(Specs.Boost, Specs.Bypass)
	elseif WantsBurner then
		Lines[#Lines + 1] = Phrase(Specs.Turbine and "no_burner" or "no_burner_type"):format(ACF.JetBurnerBypass)
	end

	Lines[#Lines + 1] = ""
	Lines[#Lines + 1] = Phrase("stats_fuel"):format(FormatFuel(Burn))

	if Specs.Afterburner then Lines[#Lines + 1] = Phrase("stats_fuel_burner"):format(FormatFuel(Burn * Specs.BurnerFuel), Specs.BurnerFuel) end

	local Area = ACF.JetIntakeArea(Specs)

	Lines[#Lines + 1] = ""
	Lines[#Lines + 1] = Phrase("stats_spool"):format(Specs.Spool)
	Lines[#Lines + 1] = Phrase("stats_intake"):format(Area, Area * 1550)
	Lines[#Lines + 1] = Phrase("stats_size"):format(Specs.Diameter * 39.37, Specs.Length * 39.37)
	Lines[#Lines + 1] = Phrase("stats_mass"):format(ACF.FormatMass(Specs.Mass), string.Comma(math.Round(Specs.Mass * 2.20462)))
	Lines[#Lines + 1] = Phrase("stats_cost"):format(ACF.FormatCost(ACF.JetCost(Specs)))

	return table.concat(Lines, "\n")
end

local function PlotThrust(Graph, Specs)
	local Most = Specs.Turbine and 2 or Specs.Type == "Ramjet" and 3 or 1
	local Peak = 0

	local function GetThrust(Mach, Boost)
		return Specs.Static * ACF.JetLapse(Specs, Mach) * Boost * NToLbf
	end

	for Mach = 0, Most, 0.1 do Peak = math.max(Peak, GetThrust(Mach, Specs.Boost)) end

	Graph:Clear()
	Graph:SetXRange(0, Most)
	Graph:SetXSpacing(Most > 1 and 0.5 or 0.25)
	Graph:SetYRange(0, Peak * 1.15)
	Graph:SetYSpacing(10 ^ math.floor(math.log10(Peak * 0.7)))

	-- One value on each line, or there's no telling which is which
	local Mark = Most > 1 and 1 or 0.5

	local function PlotMark(Name, Boost, Tint)
		local Thrust = GetThrust(Mark, Boost)

		Graph:PlotPoint(Phrase("mark"):format(Phrase(Name), string.Comma(math.Round(Thrust)), Mark), Mark, Thrust, Tint)
	end

	Graph:PlotLimitFunction(Phrase("dry"), 0, Most, DryColor, function(Mach) return GetThrust(Mach, 1) end)
	PlotMark("dry", 1, DryColor)

	if Specs.Afterburner then
		Graph:PlotLimitFunction(Phrase("burner"), 0, Most, BurnerColor, function(Mach) return GetThrust(Mach, Specs.Boost) end)
		PlotMark("burner", Specs.Boost, BurnerColor)
	end

	if Most > 1 then Graph:PlotLimitLine("Mach 1", false, 1, SoundColor) end
end

local Heights = { { "0 ft", 1 }, { "10,000 ft", 0.8 }, { "20,000 ft", 0.64 }, { "30,000 ft", 0.5 }, { "40,000 ft", 0.38 } } -- And how thick the air is there on GMX maps

ACF.Menu.RegisterPage({
	ID       = "acf_jet",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.jets",
	Icon     = "weather_sun",
	Order    = 4,

	Contexts = { Jet = "acf_jet" },

	Actions = {
		{ Bind = "left",  Context = "Jet", Preview = true, Desc = "Spawn a new jet engine, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Jet = Contexts.Jet

		Menu:AddTitle("#acf.menu.jets.settings")
		Menu:AddLabel("#acf.menu.jets.desc")
		Menu:AddPresets(Jet)
		ACF.GhostAircraftPart(Jet)

		ACF.Menu.AddTitledField(Menu, Jet, "Type")

		local TypeDesc = Menu:AddHelp()
		local Drawing  = Menu:AddVisualizer()
		local Width    = Menu:GetWide()

		Drawing:SetSize(Width, Width * 0.42)
		Drawing:SetDrawFunc(function(Panel, W, H) ACF.DrawJet(Panel, W, H, GetSpecs(Jet)) end)

		Menu:AddField(Jet, "Thrust")

		local Bypass     = Menu:AddField(Jet, "Bypass")
		local Burner     = Menu:AddField(Jet, "Afterburner")
		local Compressor = ACF.Menu.AddTitledField(Menu, Jet, "Compressor")

		ACF.Menu.AddTitledField(Menu, Jet, "Era")
		ACF.Menu.AddTitledField(Menu, Jet, "Nozzle")
		ACF.Menu.AddTitledField(Menu, Jet, "Design")

		local Info  = Menu:AddCollapsible("#acf.menu.jets.info", nil, "icon16/monitor_edit.png")
		local Stats = Info:AddLabel()

		Menu:AddTitle("#acf.menu.jets.graph")

		local Graph = Menu:AddGraph()

		Graph:SetSize(Width, Width * 0.5)
		Graph:SetXLabel("#acf.menu.jets.mach")
		Graph:SetYLabel("#acf.menu.jets.lbf")
		Graph:SetFidelity(8)

		local GraphDesc = Menu:AddHelp()
		local High      = Menu:AddCollapsible("#acf.menu.jets.height", false, "icon16/weather_clouds.png")

		High:AddLabel("#acf.menu.jets.height_desc")

		local Table = High:AddTable(4, #Heights + 1)

		Table.SetCellsSize(68, 20)

		for X, Name in ipairs({ "height_ft", "height_air", "dry", "burner" }) do Table.SetCellValue(X, 1, Phrase(Name)) end

		local function Update()
			if not IsValid(Stats) then return end

			local Specs  = GetSpecs(Jet)
			local Type   = Jet:Get("Type")
			local Fanned = Type == "LowBypass" or Type == "HighBypass"

			-- Only what does something for this kind of engine
			Bypass:SetVisible(Fanned)
			Burner:SetVisible(Specs.Turbine or false)
			Compressor:SetShown(Specs.Turbine or false)

			TypeDesc:SetText(Phrase("types." .. Specs.Type))
			Stats:SetText(GetStats(Specs, Jet:Get("Afterburner")))
			GraphDesc:SetText(Phrase("graph_desc_" .. (Specs.Turbine and "turbine" or Specs.Type:lower())))

			PlotThrust(Graph, Specs)

			for Y, Height in ipairs(Heights) do
				local Left = Specs.Static * ACF.JetAltitude(Specs.Turbine, Height[2]) * NToLbf

				Table.SetCellValue(1, Y + 1, Height[1])
				Table.SetCellValue(2, Y + 1, math.Round(Height[2] * 100) .. "%")
				Table.SetCellValue(3, Y + 1, string.Comma(math.Round(Left)))
				Table.SetCellValue(4, Y + 1, Specs.Afterburner and string.Comma(math.Round(Left * Specs.Boost)) or "-")
			end

			Menu:InvalidateLayout()
		end

		-- Picking a type puts the bypass where engines of that kind have it
		local Defaults = { Turbojet = 0, LowBypass = 0.5, HighBypass = 5 }

		Jet:OnChange("JetType", "Type", function()
			local Usual = Defaults[Jet:Get("Type")]
			if Usual then Jet:Set("Bypass", Usual) end
		end)

		Jet:OnChange("JetStats", nil, Update)
		Update()
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_intake",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.intakes",
	Icon     = "weather_clouds",
	Order    = 5,

	Contexts = { Intake = "acf_intake" },

	Actions = {
		{ Bind = "left",  Context = "Intake", Preview = true, Desc = "Spawn a new intake, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select an intake, then a jet engine, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Intake = Contexts.Intake

		Menu:AddTitle("#acf.menu.intakes.settings")
		Menu:AddLabel("#acf.menu.intakes.desc")
		Menu:AddPresets(Intake)
		ACF.GhostAircraftPart(Intake)

		Menu:AddField(Intake, "Shape")
		Menu:AddField(Intake, "Width")
		Menu:AddField(Intake, "Height")
		Menu:AddField(Intake, "Thickness")
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_rocket_engine",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.rocket_engines",
	Icon     = "lightning",
	Order    = 6,

	Contexts = { Rocket = "acf_rocket_engine" },

	Actions = {
		{ Bind = "left",  Context = "Rocket", Preview = true, Desc = "Spawn a new rocket engine, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Rocket = Contexts.Rocket

		Menu:AddTitle("#acf.menu.rocket_engines.settings")
		Menu:AddLabel("#acf.menu.rocket_engines.desc")
		Menu:AddPresets(Rocket)
		ACF.GhostAircraftPart(Rocket)

		Menu:AddField(Rocket, "Type")
		Menu:AddField(Rocket, "Thrust")
		Menu:AddField(Rocket, "BurnTime")
		Menu:AddField(Rocket, "Nozzle")
		Menu:AddField(Rocket, "Design")

		local Stats = Menu:AddLabel()

		local function Update()
			if not IsValid(Stats) then return end

			local S = ACF.RocketSpecs(Rocket:Get("Type"), Rocket:Get("Thrust"), Rocket:Get("BurnTime"))

			Stats:SetText(language.GetPhrase("acf.menu.rocket_engines.stats"):format(S.Propellant, S.Dry, S.Isp, S.Diameter * 39.37, S.Length * 39.37, ACF.FormatCost(ACF.RocketCost(S))))
		end

		Rocket:OnChange("RocketStats", nil, Update)
		Update()
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_puffer",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.puffers",
	Icon     = "weather_rain",
	Order    = 7,

	Contexts = { Puffer = "acf_puffer" },

	Actions = {
		{ Bind = "left",  Context = "Puffer", Preview = true, Desc = "Spawn a new puffer, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select a puffer, then a jet engine, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Puffer = Contexts.Puffer

		Menu:AddTitle("#acf.menu.puffers.settings")
		Menu:AddLabel("#acf.menu.puffers.desc")
		Menu:AddPresets(Puffer)
		ACF.GhostAircraftPart(Puffer)

		Menu:AddField(Puffer, "Share")
		Menu:AddField(Puffer, "TwoWay")
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_burner",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.burners",
	Icon     = "fire",
	Order    = 8,

	Contexts = { Burner = "acf_burner" },

	Actions = {
		{ Bind = "left",  Context = "Burner", Preview = true, Desc = "Spawn a new burner, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Burner = Contexts.Burner

		Menu:AddTitle("#acf.menu.burners.settings")
		Menu:AddLabel("#acf.menu.burners.desc")
		Menu:AddPresets(Burner)
		ACF.GhostAircraftPart(Burner)

		Menu:AddField(Burner, "Power")
	end,
})
