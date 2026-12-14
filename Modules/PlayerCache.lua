local WIM = WIM;
local _G = _G;
local CallModuleFunctionAll = WIM.CallModuleFunctionAll;
local compat = WIM.utils.compat;
local Ambiguate = compat.Ambiguate;
local type = type;
local pairs = pairs;
local select = select;
local pcall = pcall;
local time = time;
local math_max = math.max;
local string_find = string.find;
local string_gsub = string.gsub;

local PlayerCache = WIM.CreateModule("PlayerCache", true);

local CACHE_TTL_MINOR = 60 * 60; -- 1 hour in seconds
local CACHE_TTL_MAJOR = 60 * 60 * 24 * 7; -- 1 week in seconds
local CACHE_TIMER_INTERVAL = 60; -- 1 minute in seconds

local function normalizePlayerKey(player)
	if (type(player) ~= "string" or player == "") then
		return nil;
	end
	if (string_find(player, "^|K") or string_find(player, "#", 1, true)) then
		return nil;
	end
	player = Ambiguate(player, "none");
	if (type(player) ~= "string" or player == "") then
		return nil;
	end
	return player;
end

local function normalizeNonEmpty(val)
	if (type(val) == "string" and val ~= "") then
		return val;
	end
	return nil;
end

local function normalizeLevel(level)
	if (type(level) == "number" and level > 0) then
		return level;
	end
	return nil;
end

-- get player info from tooltip
local function getPlayerInfoFromTooltip(tooltip)
	if (not tooltip or not tooltip.GetUnit) then
		return nil;
	end
	local _, unit = tooltip:GetUnit();

	if (WIM.IsSecretValue(unit)) then
		return nil;
	end

	-- STAGE 1: Strict NPC & Hostility Filters
	-- Must exist, must be a player, must be controlled by a human, and must be friendly
	if (not unit
		or not _G.UnitIsPlayer(unit)
		or (_G.UnitPlayerControlled and not _G.UnitPlayerControlled(unit))
		or (_G.UnitIsFriend and not _G.UnitIsFriend("player", unit))) then
		return nil;
	end

	-- STAGE 2: Data Extraction (Locale-Agnostic)
	local name, realm = _G.UnitName(unit);
	if (not name or name == "") then
		return nil;
	end
	local fullName = name;
	if (realm and realm ~= "") then
		if (WIM.isForever) then
			fullName = name .. " " .. realm;
		else
			fullName = name .. "-" .. string_gsub(realm, "%s+", "");
		end
	end

	-- 2nd return is the locale-independent token (e.g., "WARRIOR", "MAGE")
	local _, classFile = _G.UnitClass(unit);
	local level = normalizeLevel(_G.UnitLevel(unit));
	local guildName = _G.GetGuildInfo and normalizeNonEmpty(_G.GetGuildInfo(unit)) or nil;
	local race = normalizeNonEmpty(_G.UnitRace(unit));

	return {
		name = fullName,
		class = normalizeNonEmpty(classFile),
		level = level,
		guild = guildName,
		race = race,
	};
end

-- hook tooltips on both the modern and classic/3.3.5a clients
local tooltipsHooked = false;
local function hookTooltips()
	if (tooltipsHooked) then
		return;
	end
	tooltipsHooked = true;

	if (_G.TooltipDataProcessor and _G.Enum and _G.Enum.TooltipDataType) then
		-- Modern / Retail Client
		_G.TooltipDataProcessor.AddTooltipPostCall(_G.Enum.TooltipDataType.Unit, function(tooltip)
			local data = getPlayerInfoFromTooltip(tooltip);
			if (data) then
				PlayerCache:CachePlayerInfo(data.name, data);
			end
		end);
	elseif (_G.GameTooltip) then
		-- Classic / 3.3.5a Client
		local function OnClassicTooltip(tooltip)
			local data = getPlayerInfoFromTooltip(tooltip);
			if (data) then
				PlayerCache:CachePlayerInfo(data.name, data);
			end
		end

		if (_G.GameTooltip:GetScript("OnTooltipSetUnit")) then
			_G.GameTooltip:HookScript("OnTooltipSetUnit", OnClassicTooltip);
		else
			_G.GameTooltip:SetScript("OnTooltipSetUnit", OnClassicTooltip);
		end
	end
end


function PlayerCache:OnInitialized()
	-- generate player cache table
	WIM.env.cache = WIM.env.cache or {};
	WIM.env.cache.playerCache = WIM.env.cache.playerCache or {};

	-- deserialize cache data
	self.cache = WIM.utils.table.deserializeBlob(WIM.env.cache.playerCache[WIM.env.realm]) or {};

	-- clean cache and set up periodic cleaning
	self:CleanCache();
	if (not self.cleanTicker) then
		self.cleanTicker = compat.NewTicker(CACHE_TIMER_INTERVAL, function()
			self:CleanCache();
		end);
	end

	-- set hooks
	hookTooltips();

	-- Register chat events to collect player info from chat messages
	self:RegisterEvent("CHAT_MSG_CHANNEL");
	self:RegisterEvent("CHAT_MSG_SAY");
	self:RegisterEvent("CHAT_MSG_YELL");
	self:RegisterEvent("CHAT_MSG_WHISPER");
	self:RegisterEvent("WHO_LIST_UPDATE");
	self:RegisterEvent("PLAYER_LOGOUT");
end

function PlayerCache:CachePlayerInfo(player, info)
	if (type(info) ~= "table") then
		return;
	end
	player = normalizePlayerKey(player);
	if (not player) then
		return;
	end

	self.cache = self.cache or {};

	local level = normalizeLevel(info.level);
	local class = normalizeNonEmpty(info.class);
	local race = normalizeNonEmpty(info.race);
	local guild = normalizeNonEmpty(info.guild);

	if (not level and not class and not race and not guild) then
		return;
	end

	local _level, _class, _race, _guild;
	local entry = self.cache[player];
	local now = time();

	if (entry) then
		-- update existing cache entry
		_level = entry[1];
		_class = entry[2];
		_race = entry[3];
		_guild = entry[4];

		entry[1] = level or _level;
		entry[2] = class or _class;
		entry[3] = race or _race;
		entry[4] = guild or _guild;
		entry.ttl = math_max(entry.ttl or 0, now + CACHE_TTL_MINOR);
	else
		entry = {
			level,
			class,
			race,
			guild,
			ttl = now + CACHE_TTL_MINOR,
		};
		self.cache[player] = entry;
	end

	-- if any of the stored player info has changed, notify other modules
	if (entry[1] ~= _level or entry[2] ~= _class or entry[3] ~= _race or entry[4] ~= _guild) then
		CallModuleFunctionAll("OnPlayerInfoCached", player, {
			level = entry[1],
			class = entry[2],
			race = entry[3],
			guild = entry[4],
		});
	end
end

function PlayerCache:GetPlayerInfo(player)
	if (not self.cache) then
		return nil;
	end
	player = normalizePlayerKey(player);
	local entry = player and self.cache[player];
	if (not entry) then
		return nil;
	end

	return {
		level = entry[1],
		class = entry[2],
		race = entry[3],
		guild = entry[4],
	};
end

function PlayerCache:TouchMinor(player)
	if (not self.cache) then return; end
	player = normalizePlayerKey(player);
	if (player and self.cache[player]) then
		self.cache[player].ttl = math_max(self.cache[player].ttl or 0, time() + CACHE_TTL_MINOR);
	end
end

function PlayerCache:TouchMajor(player)
	if (not self.cache) then return; end
	player = normalizePlayerKey(player);
	if (player and self.cache[player]) then
		self.cache[player].ttl = time() + CACHE_TTL_MAJOR;
	end
end

function PlayerCache:CleanCache()
	if (not self.cache) then return; end
	local now = time();
	for player, data in pairs(self.cache) do
		if (type(data) ~= "table" or (data.ttl and data.ttl < now)) then
			self.cache[player] = nil;
			WIM.dPrint("Removed expired cache for player: " .. player);
		end
	end
end

-- listen to chat message events to collect player info from chat messages
local function chatMessageHandler(self, ...)
	local _, player = ...;
	local guid = select(12, ...);

	if (WIM.HasAnySecretValues(...) or not compat.IsPlayerGUID(guid) or not _G.GetPlayerInfoByGUID) then
		return;
	end

	local ok, _, class, race, _, _, _, _, level = pcall(_G.GetPlayerInfoByGUID, guid);
	if (not ok or (not class and not race and not level)) then
		return;
	end

	self:CachePlayerInfo(player, {
		level = level,
		class = class,
		race = race,
	});
end

PlayerCache.CHAT_MSG_CHANNEL = chatMessageHandler;
PlayerCache.CHAT_MSG_SAY = chatMessageHandler;
PlayerCache.CHAT_MSG_YELL = chatMessageHandler;
PlayerCache.CHAT_MSG_WHISPER = chatMessageHandler;

-- listen to WHO_LIST_UPDATE event to collect player info from who list
function PlayerCache:WHO_LIST_UPDATE()
	local num = compat.GetNumWhoResults();
	for i = 1, num do
		local info = compat.GetWhoInfo(i);

		if (info and info.fullName) then
			local classTag = normalizeNonEmpty(info.filename);
			if (not classTag and info.classStr and WIM.constants and WIM.constants.classes) then
				local entry = WIM.constants.classes[info.classStr];
				if (type(entry) == "table" and entry.tag) then
					classTag = entry.tag;
				end
			end
			self:CachePlayerInfo(info.fullName, {
				level = normalizeLevel(info.level),
				class = classTag,
				race = normalizeNonEmpty(info.raceStr),
				guild = normalizeNonEmpty(info.fullGuildName),
			});
		end
	end
end

function PlayerCache:PLAYER_LOGOUT()
	if (not self.cache or not WIM.env or not WIM.env.cache or not WIM.env.realm) then
		return;
	end
	WIM.env.cache.playerCache = WIM.env.cache.playerCache or {};
	-- serialize cache data and save
	WIM.env.cache.playerCache[WIM.env.realm] = WIM.utils.table.serialize(self.cache);
end

-- This module will always remain running.
PlayerCache.canDisable = false;
PlayerCache:Enable();
