-- File: WhisperEngine.lua
-- Author: John Langone (Pazza - Bronzebeard)
-- Description: This module handles whisper behaviors as well as their respective window actions.

--[[
    Extends Modules by adding:
        Module:PostEvent_Whisper(args[...])
        Module:PostEvent_WhisperInform(args[...])
]]


-- imports
local WIM = WIM;
local _G = _G;
local CreateFrame = CreateFrame;
local hooksecurefunc = hooksecurefunc;
local table = table;
local pairs = pairs;
local strupper = strupper;
local gsub = gsub;
local strlen = strlen;
local strsub = strsub;
local string = string;
local IsShiftKeyDown = IsShiftKeyDown;
local select = select;
local unpack = unpack;
local math = math;
local time = time;
local playerRealm = GetRealmName();
local GetPlayerInfoByGUID = GetPlayerInfoByGUID;
local FlashClientIcon = FlashClientIcon;
local ChatFrameUtil = ChatFrameUtil;
local InCombatLockdown = InCombatLockdown;

-- set name space
setfenv(1, WIM);

-- create WIM Module
local WhisperEngine = CreateModule("WhisperEngine", true);

-- declare default settings for whispers.
-- if new global env wasn't set to WIM's namespace, then your module would call as follows:
--      WhisperEngine.db_defaults... or WIM.db_defaults...
db_defaults.pop_rules.whisper = {
        --pop-up rule sets based off of your location
        resting = {
            custom = true,
            onSend = true,
            onReceive = true,
            supress = true,
            autofocus = true,
            keepfocus = true,
        },
        combat = {
            custom = true,
            onSend = false,
            onReceive = false,
            supress = false,
            autofocus = false,
            keepfocus = false,
        },
        pvp = {
            custom = false,
            onSend = true,
            onReceive = true,
            supress = true,
            autofocus = false,
            keepfocus = false,
        },
        arena = {
            custom = true,
            onSend = false,
            onReceive = false,
            supress = false,
            autofocus = false,
            keepfocus = false,
        },
        party = {
            custom = false,
            onSend = true,
            onReceive = true,
            supress = true,
            autofocus = false,
            keepfocus = false,
        },
        raid = {
            custom = false,
            onSend = true,
            onReceive = true,
            supress = true,
            autofocus = false,
            keepfocus = false,
        },
        other = {
            onSend = true,
            onReceive = true,
            supress = true,
            autofocus = false,
            keepfocus = false,
        },
        intercept = true,
		obeyAutoFocusRules = false,
		replyIncludesSent = false,
}

db_defaults.displayColors.wispIn = {
	r=0.5607843137254902,
	g=0.03137254901960784,
	b=0.7607843137254902
    }
db_defaults.displayColors.wispOut = {
        r=1,
	g=0.07843137254901961,
	b=0.9882352941176471
    }
db_defaults.displayColors.BNwispIn = {
	r=0,
	g=0.4862745098039216,
	b=0.6549019607843137,
    }
db_defaults.displayColors.BNwispOut = {
        r=0.1725490196078431,
	g=0.6352941176470588,
	b=1,
    }

local Windows = windows.active.whisper;

local WhisperQueue_Bowl = {}; -- used to recycle tables for queue
local WhisperQueue = {}; -- active event queue
local WhisperQueue_Index = {}; -- a quick reference to an active index

local CF_MessageEventHandler_orig; -- used for a hook of the chat frame. Messaage filter handlers aren't sufficient.

local addToTableUnique = utils.table.addToTableUnique;
local removeFromTable = utils.table.removeFromTable;

local recentSent = {};
local maxRecent = 10;

local alertPushed = false;

local function updateMinimapAlerts()
    local count = 0;
    for _, win in pairs(Windows) do
        -- most windows have nothing unread; only ask the client about the rest.
        if((win.unreadCount or 0) > 0 and not win:IsVisible()) then
            count = count + win.unreadCount;
        end
    end
    if(count == 0 and alertPushed) then
        alertPushed = false;
        MinimapPopAlert(L["Whispers"]);
    elseif(count > 0) then
        alertPushed = true;
        local color = db.displayColors.wispIn;
        MinimapPushAlert(L["Whispers"], utils.color.RGBPercentToHex(color.r, color.g, color.b), count);
--        DisplayTutorial(L["Whisper Received!"], L["You received a whisper which was hidden due to your current activity. You can change how whispers behave in WIM's options by typing"].." |cff69ccf0/wim|r");
    end
end

local CHAT_EVENTS = {
	"CHAT_MSG_WHISPER",
	"CHAT_MSG_WHISPER_INFORM",
	"CHAT_MSG_AFK",
	"CHAT_MSG_DND",
	"CHAT_MSG_SYSTEM",
	-- Battle.net / BattleTag whisper events intentionally disabled for WoW 3.3.5a (personal whispers only).
};

function WhisperEngine:OnEnableWIM()
	for i = 1, #CHAT_EVENTS do
		WhisperEngine:RegisterEvent(CHAT_EVENTS[i]);
	end
	_G.pcall(WhisperEngine.RegisterEvent, WhisperEngine, "PLAYER_REPORT_SUBMITTED");
end

function WhisperEngine:OnEnable ()
	for i = 1, #CHAT_EVENTS do
		if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
			ChatFrameUtil.AddMessageEventFilter(CHAT_EVENTS[i], WhisperEngine.ChatMessageEventFilter);
		else
			_G.ChatFrame_AddMessageEventFilter(CHAT_EVENTS[i], WhisperEngine.ChatMessageEventFilter);
		end
	end

	-- check if whisperMode is set to inline (modern clients only; CVar does not exist in 3.3.5a).
	if not is335a and _G.GetCVar and _G.GetCVar("whisperMode") and _G.GetCVar("whisperMode") ~= "inline" and db.whisperModeChecked ~= true then

		utils.dialog.confirm(
			"WIM: " .. L["It is recommended for whispers to be set to in-line in order to handle their behavior properly."],
			function()
				_G.SetCVar("whisperMode", "inline");
			end,
			L["Set whispers to In-line"],
			_G.LATER or _G.CLOSE
		);

		db.whisperModeChecked = true;
		_WHISPER_MODE_DIALOG_SHOWN = true;
	end
end

function WhisperEngine:OnDisable()
	for i = 1, #CHAT_EVENTS do
		if ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
			ChatFrameUtil.RemoveMessageEventFilter(CHAT_EVENTS[i], WhisperEngine.ChatMessageEventFilter);
		else
			_G.ChatFrame_RemoveMessageEventFilter(CHAT_EVENTS[i], WhisperEngine.ChatMessageEventFilter);
		end
	end
end

local function realmKey(realm)
	return string.lower((string.gsub(realm, "[%s%-]", "")));
end

local function safeName(user)
	-- nil check. For some reason, events get modified by other addons and return nil for user.
	if _G.type(user) ~= "string" or user == "" then
        return ""
    end

	-- check if cross realm or if realm is included and the same as player, then strip realm
	if string.find(user or "", "-") then
		local player, realm = user:match("^(.-)-(.-)$");
		if realm and env.realm and realmKey(realm) == realmKey(env.realm) then
			user = player;
		end
	end

	return string.lower(user or "");
end

local function findWhisperWindowByBNetID(bnID)
	for _, win in pairs(Windows) do
		if(win.isBN and win.bn.id == bnID) then
			return win;
		end
	end
	return nil;
end

-- A Battle.net window open for a friend who has a character whisper target
-- becomes that character's window.
local function adoptTitleFriendWindow(bnID, target)
	local bnWin = findWhisperWindowByBNetID(bnID);
	local key = safeName(target);
	if(not bnWin or (Windows[key] and Windows[key] ~= bnWin)) then
		return;
	end
	Windows[safeName(bnWin.theUser)] = nil;
	Windows[key] = bnWin;
	bnWin:Rename(target);
	bnWin.isBN = nil;
	for k in pairs(bnWin.bn) do
		bnWin.bn[k] = nil;
	end
	bnWin:UpdateIcon();
end

local function getWhisperWindowByUser(user, isBN, bnID, fromEvent)
	-- Battle.net / BattleTag whispers are disabled: never open a BNet window.
	if isBN or (_G.type(user) == "string" and (string.find(user, "^|K") or string.find(user, "#", 1, true))) then
		return nil;
	end

	-- Drii: WoW build15050 whisper bug for x-realm server with space.
	local namePart, realmPart = string.match(user or "", "^(.-)%-(.*)$");
	if realmPart then
		user = namePart .. "-" .. string.gsub(realmPart, " ", "");
	end
	user = fromEvent and user or utils.FormatUserName(user);

    if(not user or user == "") then
        -- if invalid user, then return nil;
        return nil;
    end

    local obj = Windows[safeName(user)];
    if(obj and obj.type == "whisper") then
        -- if the whisper window exists, return the object
		-- update name if from event
		obj.user = user
		obj.theUser = user
        return obj;
    else
        -- otherwise, create a new one.
        Windows[safeName(user)] = CreateWhisperWindow(user, function(win)
			win.isBN = nil;
			win.bn = win.bn or {};

			-- check cached player info.
			if (modules.PlayerCache) then
				local info = modules.PlayerCache:GetPlayerInfo(user);
				if (info) then
					modules.PlayerCache:TouchMajor(user);
					local resolvedClass = info.class and constants.classes.GetClassByTag(info.class);
					if (resolvedClass and resolvedClass ~= "") then
						win.class = resolvedClass;
					end
					if (info.level and info.level ~= "" and info.level ~= 0) then
						win.level = info.level;
					end
					if (info.race and info.race ~= "") then
						win.race = info.race;
					end
					if (info.guild and info.guild ~= "") then
						win.guild = info.guild;
					end
					win:UpdateIcon();
					win:UpdateCharDetails();
				end
			end

			if(db.whoLookups or lists.gm[safeName(user)]) then
				win:SendWho(); -- send who request
			end
			win.online = true;
		end);
		return Windows[safeName(user)], true;
    end
end

local function windowDestroyed(self)
    if(IsShiftKeyDown() or self.forceShift) then
        local user = self:GetParent().theUser;
        Windows[safeName(user)].online = nil;
        Windows[safeName(user)].msgSent = nil;
	for k in pairs(Windows[safeName(user)].bn) do
		Windows[safeName(user)].bn[k] = nil;
	end
	Windows[safeName(user)].isBN = nil;
        Windows[safeName(user)] = nil;
    end
end

function WhisperEngine:OnWindowDestroyed(win)
    if(win.type == "whisper") then
        local user = win.theUser;
        Windows[safeName(user)] = nil;
    end
end


function WhisperEngine:OnWindowShow(win)
    updateMinimapAlerts();
end

local splitMessage, splitMessageLinks = {}, {};
function SendSplitMessage(PRIORITY, HEADER, theMsg, CHANNEL, EXTRA, to)
	-- ignore completely empty messages
    if _G.type(theMsg) ~= "string" or theMsg == "" then
        return
    end

    -- for whisper-style channels we *must* have a target
    if (CHANNEL == "BN_WHISPER") then
        -- Battle.net whispers disabled
        return
    end
    if (CHANNEL == "WHISPER")
       and (_G.type(to) ~= "string" or to == "") then
        -- no valid target, don't try to send or open windows
        return
    end

    local messageLimit = 255;
	-- seperate escape sequences when chained without spaces
	theMsg = string.gsub(theMsg, "|r|c", "|r |c");
	theMsg = string.gsub(theMsg, "|t|T", "|t |T");
	theMsg = string.gsub(theMsg, "|h|H", "|h |H");

	-- parse out links as to not split them incorrectly.
	theMsg, results = string.gsub(theMsg, "(|H[^|]+|h.-|h|r)", function(theLink)
		table.insert(splitMessageLinks, theLink);
		return "\001\002"..utils.paddString(#splitMessageLinks, "0", string.len(theLink)-4).."\003\004";
	end);

	-- A word longer than the limit cannot fit in any chunk; the
	-- reconstruction below never breaks a word, so such a word went out
	-- as one oversized message. Break it at the limit so each slice is
	-- sent as its own message. Links are already reduced to short
	-- placeholders above and stay whole.
	theMsg = string.gsub(theMsg, "%S+", function(word)
		if(string.len(word) <= messageLimit) then
			return nil;
		end
		local parts = {};
		for s=1, string.len(word), messageLimit do
			table.insert(parts, string.sub(word, s, s + messageLimit - 1));
		end
		return table.concat(parts, " ");
	end);

	-- split up each word.
	utils.SplitToTable(theMsg, "%s", splitMessage);

	--reconstruct message into chunks of no more than 255 characters.
	local chunks = {};
	local chunk = "";
	for i=1, #splitMessage + 1 do
		-- The chunk carries a trailing space per word, so equality means
		-- the content fits the limit exactly once that space is trimmed.
		if(splitMessage[i] and string.len(chunk) + string.len(splitMessage[i]) <= messageLimit) then
			chunk = chunk..splitMessage[i].." ";
		else
			chunk = string.gsub(chunk, "%s+$", "");
			-- reinsert links of necessary
			chunk = string.gsub(chunk, "\001\002%d+\003\004", function(link)
				local index = _G.tonumber(string.match(link, "(%d+)"));
				return splitMessageLinks[index] or link;
			end);
			if(chunk ~= "") then
				table.insert(chunks, chunk);
			end
			chunk = (splitMessage[i] or "").." ";
		end
	end

	local function send(text)
		if InChatMessagingLockdown() then
			LockdownNotice();
			return;
		end

		(_G.C_ChatInfo and _G.C_ChatInfo.SendChatMessage or _G.SendChatMessage)(text, CHANNEL, EXTRA, to);
	end

	-- A long burst can trip the server's chat throttle, so messages
	-- past the second go out paced. Two kinds of send must stay
	-- synchronous: with Gopher (Emote Splitter) loaded its own queue
	-- paces and confirms everything, and the protected types (say and
	-- yell in the open world, channels) are only accepted inside the
	-- keypress that sent them -- a deferred send would be dropped, a
	-- synchronous burst goes through.
	local protected = (((CHANNEL == "SAY" or CHANNEL == "YELL")
		and not _G.IsInInstance()) or CHANNEL == "CHANNEL");
	if(_G.LibGopher or protected) then
		for i=1, #chunks do
			send(chunks[i]);
		end
	else
		for i=1, #chunks do
			if(i <= 2) then
				send(chunks[i]);
			else
				local text = chunks[i];
				utils.compat.After(0.25 * (i - 2), function()
					send(text);
				end);
			end
		end
	end

	-- clean up
	for k, _ in pairs(splitMessage) do
		splitMessage[k] = nil;
	end
	for k, _ in pairs(splitMessageLinks) do
		splitMessageLinks[k] = nil;
	end
end


RegisterWidgetTrigger("msg_box", "whisper", "OnEnterPressed", function(self)
        local obj = self:GetParent();
        local msg = PreSendFilterText(self:GetText());

		-- do not send if in chat messaging lockdown (12.0.0+)
		if InChatMessagingLockdown() then
			LockdownNotice();
			return;
		end

		if(msg ~= "") then
            Windows[safeName(obj.theUser)].msgSent = true;
            SendSplitMessage("ALERT", "WIM", msg, "WHISPER", nil, obj.theUser);
        end

        self:SetText("");
    end);

--------------------------------------
--		  Tell & Told Targets       --
--------------------------------------
local lastTellTarget, lastTellTargetUpdated = nil, time();
local lastToldTarget, lastToldTargetUpdated = nil, time();

local function setLastTellTarget(name, chatType, ...)
	if (lastTellTarget ~= nil) then
		if lastTellTarget[1] == name and lastTellTarget[2] == chatType then
			lastTellTargetUpdated = time();
			return;
		end
	end

	lastTellTarget = { name, chatType, ... };
	lastTellTargetUpdated = time();
end

local function setLastToldTarget(name, chatType, ...)
	if (lastToldTarget ~= nil) then
		if lastToldTarget[1] == name and lastToldTarget[2] == chatType then
			lastToldTargetUpdated = time();
			return;
		end
	end

	lastToldTarget = { name, chatType, ... };
	lastToldTargetUpdated = time();
end

function GetLastWhisperTarget (sent)
	local target, chatType, extra = unpack(sent and lastToldTarget or lastTellTarget or {});
	if target and chatType == "WHISPER" then
		return target, chatType, extra;
	end
	return nil;
end

function GetLastWhisperWindow (sent)
	local target, chatType, extra = GetLastWhisperTarget(sent)
	if target then
		local win = getWhisperWindowByUser(target, false, nil);
		if win then
			win.widgets.msg_box.setText = 1;
			win:Pop(true); -- force popup
			if (not InCombatLockdown()) then
				win.widgets.msg_box:SetFocus();
			end
		end
		return win;
	end
	return nil;
end

--------------------------------------
--          Event Handlers          --
--------------------------------------

local CMS_PATTERNS = {
	PLAYER_NOT_FOUND 	= _G.ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("%%s", "(.+)"),
	CHAT_IGNORED 		= _G.CHAT_IGNORED:gsub("%%s", "(.+)"),
	FRIEND_ONLINE 		= _G.ERR_FRIEND_ONLINE_SS:gsub("%[", "%%["):gsub("%]", "%%]"):gsub("%%s", "(.+)"),
	FRIEND_OFFLINE 		= _G.ERR_FRIEND_OFFLINE_S:gsub("%%s", "(.+)")
};

function WhisperEngine.ChatMessageEventFilter (frame, event, ...)
	-- check if message or sender is secret, if so, do not process
	if HasAnySecretValues(...) or not db or not db.enabled then
		return false
	end

	-- Never filter or suppress Battle.net events
	if (event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" or event == "CHAT_MSG_BN_INLINE_TOAST_ALERT") then
		return false
	end

	-- Process all events except for CHAT_MSG_SYSTEM
	if (event ~= "CHAT_MSG_SYSTEM") then
		local ignore, block = (IgnoreOrBlockEvent or function () end)(event, ...)

		if (not frame._isWIM and not ignore and not block) then
			-- execute appropriate supression rules
			if(GetPopRuleSet("whisper").supress) then
				local _, senderName = ...;
				local win = Windows[safeName(senderName)];
				if(WindowWillShow("whisper", win)) then
					return true
				end
			end
		elseif (frame._isWIM and ignore or block) then
			return true
		end

	-- Processes CHAT_MSG_SYSTEM events
	elseif (event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_BN_INLINE_TOAST_ALERT") then
		local msg, arg2 = ...;
		local toastAlert = event == "CHAT_MSG_BN_INLINE_TOAST_ALERT";

		local ruleSet = GetPopRuleSet("whisper");

		-- handle toast alerts separately
		if (toastAlert) then
			if (not frame._isWIM and (msg == "FRIEND_ONLINE" or msg == "FRIEND_OFFLINE")) then
				local user = arg2;
				local win = Windows[safeName(user)];
				if (win and win:IsShown() and ruleSet.supress) then
					return true
				end
			end
		elseif (not frame._isWIM) then
			-- if not a toast alert, continue with normal processing
			for check, pattern in pairs(CMS_PATTERNS) do
				local user = utils.FormatUserName(string.match(msg, pattern));
				if (user) then
					local win = Windows[safeName(user)];

					if (win) then
						-- error message
						if 'PLAYER_NOT_FOUND' == check or 'CHAT_IGNORED' == check then
							if(win:IsShown() and ruleSet.supress or not win.msgSent) then
								return true;
							end

						-- system message
						elseif 'FRIEND_ONLINE' == check or 'FRIEND_OFFLINE' == check then
							if(win:IsShown() and ruleSet.supress) then
								return true;
							end
						end
					end
					-- no need to check remaining patterns
					break;
				end
			end
		end

	end

	return false
end

-- compatibility function for processing message event filters
local function processMessageEventFilters(win, event, ...)
	local frame = win;

	-- if win is a WIM window, get its chat display frame
	if win and win.widgets and win.widgets.chat_display then
		-- ensure the chat display frame is the correct one
		frame = win.widgets.chat_display
	end
	-- if ChatFrameUtil is available, use its method for processing message event filters
	if (ChatFrameUtil and ChatFrameUtil.ProcessMessageEventFilters) then
		return ChatFrameUtil.ProcessMessageEventFilters(frame, event, ...);
	end

	local arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17 = ...;
	local chatFilters = _G.ChatFrame_GetMessageEventFilters(event);
	local filter = false;

	if ( chatFilters ) then
		local newarg1, newarg2, newarg3, newarg4, newarg5, newarg6, newarg7, newarg8, newarg9, newarg10, newarg11, newarg12, newarg13, newarg14;
		for _, filterFunc in pairs(chatFilters) do
			filter, newarg1, newarg2, newarg3, newarg4, newarg5, newarg6, newarg7, newarg8, newarg9, newarg10, newarg11, newarg12, newarg13, newarg14 = filterFunc(frame, event, ...);
			if ( filter ) then
				return true;
			elseif ( newarg1 ) then
				local _;
				arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14 = newarg1, newarg2, newarg3, newarg4, newarg5, newarg6, newarg7, newarg8, newarg9, newarg10, newarg11, newarg12, newarg13, newarg14;
			end
		end
	end

	return false, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17;
end
WhisperEngine.processMessageEventFilters = processMessageEventFilters; -- make accessible to other modules

-- Fill in a whisper window's missing class and race from the other player's GUID.
-- Both directions carry it: CHAT_MSG_WHISPER sends the sender's GUID and
-- CHAT_MSG_WHISPER_INFORM the recipient's, so a conversation you start with
-- someone outside your group and guild still learns their class.
local function learnFromGUID(win, guid)
    if (not utils.compat.IsPlayerGUID(guid)) then
        return;
    end
    if ((win.class and win.class ~= "") and win.race) then
        return;
    end
    if (not GetPlayerInfoByGUID) then
        return;
    end
    local ok, class, _, race = _G.pcall(GetPlayerInfoByGUID, guid);
    if (not ok or (not class and not race)) then
        return;
    end
    win.WhoCallback({
        Name = win.theUser,
        Online = true,
        Guild = win.guild,
        Class = class or win.class,
        Level = win.level,
        Race = race or win.race,
        Zone = win.location
    });
end

-- Player info was cached, if there's a window for that player, update it with the new info.
function WhisperEngine:OnPlayerInfoCached(player, info)
	if (not player or not info) then return; end
	local obj = Windows[safeName(player)];
	if (obj and obj.type == "whisper") then
		if (modules.PlayerCache) then
			modules.PlayerCache:TouchMajor(player);
		end
		local resolvedClass = info.class and constants.classes.GetClassByTag(info.class);
		if (resolvedClass and resolvedClass ~= "") then
			obj.class = resolvedClass;
		end
		if (info.level and info.level ~= "" and info.level ~= 0) then
			obj.level = info.level;
		end
		if (info.race and info.race ~= "") then
			obj.race = info.race;
		end
		if (info.guild and info.guild ~= "") then
			obj.guild = info.guild;
		end
		obj:UpdateIcon();
		obj:UpdateCharDetails();
	end
end

function WhisperEngine:CHAT_MSG_WHISPER(...)
	-- check if sender is secret, if so, do not process
	if HasAnySecretValues(...) then
		self:DeferEvent("CHAT_MSG_WHISPER", ...);
		return;
	end

	local arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17 = ...;

	arg2 = utils.compat.Ambiguate(arg2, "none")

	local win, isNew = getWhisperWindowByUser(arg2, nil, nil, true);
	if not win then return end

	local filter, _;
	filter, arg1, _, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17 = processMessageEventFilters(win, 'CHAT_MSG_WHISPER', ...);
	if (filter) then
		if (isNew) then
			win:close();
		end
		return true;
	end

    local color = WIM.db.displayColors.wispIn; -- color contains .r, .g & .b

    win.unreadCount = win.unreadCount and (win.unreadCount + 1) or 1;
    win:AddEventMessage(color.r, color.g, color.b, "CHAT_MSG_WHISPER", arg1, arg2, select(3, ...));
    win:Pop("in");

	setLastTellTarget(arg2, "WHISPER");

    win.online = true;
    updateMinimapAlerts();
    win.wimLastChat = _G.time(); -- last message either way, for the launcher menu's idle rule

    -- get missing data available from C_PlayerInfo
    learnFromGUID(win, arg12);

	-- emulate blizzards flash client icon behavior.
	if FlashClientIcon then
		FlashClientIcon();
	end

    CallModuleFunction("PostEvent_Whisper", arg1, arg2, select(3, ...));
end

function WhisperEngine:CHAT_MSG_WHISPER_INFORM(...)
	if HasAnySecretValues(...) then
		self:DeferEvent("CHAT_MSG_WHISPER_INFORM", ...);
		return;
	end

    local arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17 = ...;

	arg2 = utils.compat.Ambiguate(arg2, "none")

	local win, isNew = getWhisperWindowByUser(arg2, nil, nil, true);
	if not win then return end

	local filter, _;
	filter, arg1, _, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14, arg15, arg16, arg17 = processMessageEventFilters(win, 'CHAT_MSG_WHISPER_INFORM', ...);
	if (filter) then
		if (isNew) then
			win:close();
		end
		return true;
	end

    local color = db.displayColors.wispOut; -- color contains .r, .g & .b

    win:AddEventMessage(color.r, color.g, color.b, "CHAT_MSG_WHISPER_INFORM", arg1, arg2, select(3, ...));
    win.unreadCount = 0; -- having replied  to conversation implies the messages have been read.
    win:Pop("out");

	setLastToldTarget(arg2, "WHISPER");

    win.online = true;
    win.msgSent = false;
    updateMinimapAlerts();
    win.wimLastChat = _G.time(); -- last message either way, for the launcher menu's idle rule

    -- the recipient's GUID: lets a conversation you started learn their class.
    learnFromGUID(win, arg12);

    CallModuleFunction("PostEvent_WhisperInform", arg1, arg2, select(3, ...));
    addToTableUnique(recentSent, arg1);
	if(#recentSent > maxRecent) then
		table.remove(recentSent, 1);
	end
end

-- Battle.net / BattleTag whispers intentionally disabled for WoW 3.3.5a (personal whispers only).
function WhisperEngine:CHAT_MSG_BN_WHISPER_INFORM(...)
	return;
end

function WhisperEngine:CHAT_MSG_BN_WHISPER(...)
	return;
end

function WhisperEngine:CHAT_MSG_AFK(...)
	-- check if sender is secret, if so, do not process
	if HasAnySecretValues(...) then
		self:DeferEvent("CHAT_MSG_AFK", ...);
		return;
	end

    local color = db.displayColors.wispIn; -- color contains .r, .g & .b
    local win = Windows[safeName(select(2, ...))];

    if(win) then

        win:AddEventMessage(color.r, color.g, color.b, "CHAT_MSG_AFK", ...);
        win:Pop("out");
        win.online = true;

		setLastTellTarget(select(2, ...), "WHISPER");
    end
end

function WhisperEngine:CHAT_MSG_DND(...)
	-- check if sender is secret, if so, do not process
	if HasAnySecretValues(...) then
		self:DeferEvent("CHAT_MSG_DND", ...);
		return;
	end

    local color = db.displayColors.wispIn; -- color contains .r, .g & .b
    local win = Windows[safeName(select(2, ...))];
    if(win) then
        win:AddEventMessage(color.r, color.g, color.b, "CHAT_MSG_DND", ...);
        win:Pop("out");
        win.online = true;

		setLastTellTarget(select(2, ...), "WHISPER");
    end
end

local CMS_SLUG = {};
function WhisperEngine:CHAT_MSG_SYSTEM(...)
	-- check if sender is secret, if so, do not process
	if HasAnySecretValues(...) then
		self:DeferEvent("CHAT_MSG_SYSTEM", ...);
		return;
	end

	local msg = ...;

	for check, pattern in pairs(CMS_PATTERNS) do
		local user = utils.FormatUserName(string.match(msg, pattern));
		if (user) then
			local win = Windows[safeName(user)];

			if (win) then
				-- error message
				if 'PLAYER_NOT_FOUND' == check or 'CHAT_IGNORED' == check then
					if win.online then
						win:AddMessage(msg, db.displayColors.errorMsg.r, db.displayColors.errorMsg.g, db.displayColors.errorMsg.b);
						win.online = false;
					end

				-- system message
				elseif 'FRIEND_ONLINE' == check or 'FRIEND_OFFLINE' == check then
					if 'FRIEND_ONLINE' == check then
						msg = user.." "..(_G.BN_TOAST_ONLINE or L["has come online."])
						win.online = true;
					else
						msg = user.." "..(_G.BN_TOAST_OFFLINE or L["has gone offline."])
						win.online = false;
					end
					win:AddMessage(msg, db.displayColors.sysMsg.r, db.displayColors.sysMsg.g, db.displayColors.sysMsg.b);
				end
			end
			-- no need to check remaining patterns
			break;
		end
	end
end

function WhisperEngine:CHAT_MSG_BN_INLINE_TOAST_ALERT(...)
	return;
end

function WhisperEngine:PLAYER_REPORT_SUBMITTED(guid)
	if HasAnySecretValues(guid) or _G.type(guid) ~= "string" then
		return;
	end
	local ok, _, _, _, _, _, name, realm = _G.pcall(_G.GetPlayerInfoByGUID, guid);
	if not ok or _G.type(name) ~= "string" or name == "" then
		return;
	end
	local fullName = (_G.type(realm) == "string" and realm ~= "") and (name.."-"..realm) or name;
	local win = Windows[safeName(fullName)] or Windows[safeName(name)];
	if win and win.widgets and win.widgets.chat_display and win.widgets.chat_display.Clear then
		win.widgets.chat_display:Clear();
	end
end

--------------------------------------
--          Whisper Related Hooks   --
--------------------------------------

-- hook SendChatMessage to track sent messages
hooksecurefunc((_G.C_ChatInfo and _G.C_ChatInfo.SendChatMessage) and _G.C_ChatInfo or _G, "SendChatMessage", function(...)
	if HasAnySecretValues(...) then
		return;
	end

	if(select(2, ...) == "WHISPER") then
		local win = Windows[safeName(utils.FormatUserName(select(4, ...))) or "NIL"];
		if(win) then
			win.msgSent = true;
		end
	end
end);

local prevChatType, prevTellTarget;
local function editBoxUpdateHeader(self, internalCall)
	local chatType, tellTarget = self:GetAttribute("chatType"),  self:GetAttribute("tellTarget");

	if HasAnySecretValues(chatType, tellTarget) or not db or not db.enabled then
		prevChatType, prevTellTarget = nil, nil;
		return;
	end

	-- prevent duplicates
	if internalCall or (prevChatType == chatType and prevTellTarget == tellTarget) then
		return;
	end
	prevChatType, prevTellTarget = chatType, tellTarget;

	if (chatType == "WHISPER") then
		local target = tellTarget and utils.compat.Ambiguate(tellTarget, "none");

		-- Handle the whisper interception. Skipped during combat:
		-- SetAttribute and ChatEdit_UpdateHeader on Blizzard's secure
		-- EditBox are forbidden then.
		if (not InChatMessagingLockdown() and not InCombatLockdown() and target and not target:find("^|K") and db and db.enabled) then
			if (db.pop_rules.whisper.intercept) then
				local win = getWhisperWindowByUser(target, false, nil);
				if win then
					win.widgets.msg_box.setText = 1;
					win:Pop(true); -- force popup
					win.widgets.msg_box:SetFocus();

					if self:GetAttribute("chatType") and self:GetAttribute("chatType"):find("WHISPER") then
						self:SetAttribute("chatType", "SAY");
						self:SetAttribute("tellTarget", nil);
						(self.UpdateHeader or _G.ChatEdit_UpdateHeader)( self, true );
					end

					if _G.ChatFrameEditBoxMixin and _G.ChatFrameEditBoxMixin.OnEscapePressed then
						_G.ChatFrameEditBoxMixin.OnEscapePressed(self)
					elseif _G.ChatEdit_OnEscapePressed then
						_G.ChatEdit_OnEscapePressed(self);
					end

					win.widgets.msg_box:SetFocus();
				end
			end
		end
	end

end

-- When a default chat edit box holds a secret tell target (Battle.net whispers in
-- 12.x), moving focus away from it from addon code runs Blizzard's
-- Deactivate -> ResetChatType -> UpdateHeader in WIM-tainted execution. The header
-- FontString then has secret geometry and UpdateHeader errors with "attempt to
-- perform arithmetic on a secret number value" on its header width check.
-- In that case leave the reply to the default edit box instead of stealing focus.
local function editBoxHasSecretTarget (editBox)
	return editBox and editBox.GetTellTarget and HasAnySecretValues(editBox:GetTellTarget()) or false;
end

local function defaultEditBoxHasSecretTarget ()
	local active = ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow();
	return editBoxHasSecretTarget(active) or editBoxHasSecretTarget(_G.LAST_ACTIVE_CHAT_EDIT_BOX);
end

-- ReplyTell and ReplyTell2 hooking
local function replyTellHook (reTell, msg)
	if (not InChatMessagingLockdown() and not InCombatLockdown() and db and db.enabled) then
		local _tellTarget, _chatType = unpack(reTell and lastToldTarget or lastTellTarget or {});

		if (HasAnySecretValues(_tellTarget, _chatType) or defaultEditBoxHasSecretTarget()) then
			return;
		end

		local target, chatType = GetLastWhisperTarget(reTell);

		if target and chatType then
			if (db.pop_rules.whisper.intercept) then
				if GetLastWhisperWindow(reTell) and _G.LAST_ACTIVE_CHAT_EDIT_BOX and _G.LAST_ACTIVE_CHAT_EDIT_BOX.widgetName ~= "msg_box" then
					(_G.ChatFrameEditBoxMixin and _G.ChatFrameEditBoxMixin.OnEscapePressed or _G.ChatEdit_OnEscapePressed)(_G.LAST_ACTIVE_CHAT_EDIT_BOX)
				end
			end
		end
	end
end

-- Battle.net SendBNetTell hook disabled in WoW 3.3.5a build (personal whispers only).

-- ChatEditBoxMixin hooking
if ChatFrameUtil and ChatFrameUtil.ActivateChat then
	-- each time a chat edit box is activated, check if it is hooked accordingly.
	hooksecurefunc(ChatFrameUtil, "ActivateChat", function(editBox)

		-- first check that the editBox is not WIM's msg_box, if it is, then do nothing.
		if(editBox._WIM_WhisperEngine_Hooked or editBox.widgetName == "msg_box") then
			return;
		end

		hooksecurefunc(editBox, "UpdateHeader", editBoxUpdateHeader);
		hooksecurefunc(editBox, "ProcessChatType", function(self, msg, index, send)
			if index == "REPLY" then
				replyTellHook(
					db.pop_rules.whisper.replyIncludesSent and lastToldTargetUpdated > lastTellTargetUpdated,
					msg
				)
			end
		end);

		-- mark it as hooked
		editBox._WIM_WhisperEngine_Hooked = true;
	end);

	-- Battle.net SendBNetTell hook intentionally omitted (personal whispers only).
else
	-- build list of reply commands
	local replyCommands = {};
	local function buildReplyCommandList()
		local i, cmd = 1, _G["SLASH_REPLY"..1];
		while cmd do
			replyCommands[strupper(cmd)] = true;
			i = i + 1;
			cmd = _G["SLASH_REPLY"..i];
		end
	end
	buildReplyCommandList();

	-- fallback to hooking all edit boxes on update header, this is less efficient but ensures compatibility with older clients.
	if _G.ChatEdit_UpdateHeader then
		hooksecurefunc("ChatEdit_UpdateHeader", editBoxUpdateHeader);
	end
	if _G.ChatEdit_HandleChatType then
		hooksecurefunc(
			_G, "ChatEdit_HandleChatType",
			function(editBox, msg, command, send)
				command = replyCommands[strupper(command)] and "REPLY" or strupper(command);
				if command == "REPLY" then
					replyTellHook(
						db.pop_rules.whisper.replyIncludesSent and lastToldTargetUpdated > lastTellTargetUpdated,
						msg
					)
					return true;
				end
			end
		)
	end
end


-- ReplyTell: LastTellTarget
hooksecurefunc(
	(ChatFrameUtil and ChatFrameUtil.ReplyTell) and ChatFrameUtil or _G,
	(ChatFrameUtil and ChatFrameUtil.ReplyTell) and "ReplyTell" or "ChatFrame_ReplyTell",
	function()
		replyTellHook()
	end
)

-- ReplyTell2: LastToldTarget
hooksecurefunc(
	(ChatFrameUtil and ChatFrameUtil.ReplyTell2) and ChatFrameUtil or _G,
	(ChatFrameUtil and ChatFrameUtil.ReplyTell2) and "ReplyTell2" or "ChatFrame_ReplyTell2",
	function()
		replyTellHook(true)
	end
)



-- global reference
GetWhisperWindowByUser = getWhisperWindowByUser;





-- define context menu
local info = {};
info.text = "MENU_MSGBOX";
local msgBoxMenu = AddContextMenu(info.text, info);
        info = {};
        info.text = WIM.L["Recently Sent Messages"];
        info.notCheckable = true;
        msgBoxMenu:AddSubItem(AddContextMenu("RECENT_LIST", info), 1);
        local recentMenu = GetContextMenu("RECENT_LIST");
        if(recentMenu.menuTable) then
                for k, _ in pairs(recentMenu.menuTable) do
                        recentMenu.menuTable[k] = nil;
                end
        end
        for i=1, maxRecent do
            info = GetContextMenu("RECENT_LIST"..i) or {};
            info.txt = " ";
            info.hidden = true;
            info.notCheckable = true;
            recentMenu:AddSubItem(AddContextMenu("RECENT_LIST"..i, info));
        end

local function recentMenuClick(self)
        libs.DropDownMenu.CloseDropDownMenus();
        if(MSG_CONTEXT_MENU_EDITBOX) then
                if(_G.IsShiftKeyDown()) then
                        MSG_CONTEXT_MENU_EDITBOX:Insert(self.value);
                else
                        MSG_CONTEXT_MENU_EDITBOX:SetText(self.value);
                end
        end
end

RegisterWidgetTrigger("msg_box", "whisper,chat,w2w", "OnMouseDown", function(self)
                if(#recentSent == 0) then
                        local item = GetContextMenu("RECENT_LIST1");
                        item.text = "|cff808080 - "..L["None"].." - |r";
                        item.notClickable = true;
                        item.hidden = nil;
                        return;
                end
                for i=maxRecent, 1, -1 do
                        local item = GetContextMenu("RECENT_LIST"..(10-i+1));
                        item.notClickable = nil;
                        if(recentSent[i]) then
                                item.text = recentSent[i];
                                item.value = recentSent[i];
                                item.func = recentMenuClick;
                                item.hidden = nil;
                        else
                                item.hidden = true;
                        end
                end
        end);




-- This is a core module and must always be loaded...
WhisperEngine.canDisable = false;

------------------------------------------------------------------------
--  W2W Typing Indicator & Handshake (WoW 3.3.5a)
--  Embedded in WhisperEngine.lua so /reload loads it immediately without
--  requiring a full WoW client restart.
--  Wire-compatible with WIM 3.3.7 (Protocol v1: !TYPING:1/0, !SERVICES:Typing),
--  WIM W2W Protocol v2 (!3:, !4:, !2:...), and legacy WIM 2.x (IS_TYPING#TRUE/FALSE).
------------------------------------------------------------------------
do
	local type = _G.type;
	local pcall = _G.pcall;
	local tostring = _G.tostring;
	local GetTime = _G.GetTime;

	local W2WTyping = CreateModule("W2WTyping", true);

	db_defaults.w2w = db_defaults.w2w or {};
	if (db_defaults.w2w.shareTyping == nil) then
		db_defaults.w2w.shareTyping = true;
	end
	if (db_defaults.disableAddonMessages == nil) then
		db_defaults.disableAddonMessages = false;
	end

	local TYPING_HEARTBEAT_SEC = 2.5;
	local TYPING_TIMEOUT_SEC = 6.0;
	local w2wDebug = false;

	local addonFrame = _G.CreateFrame("Frame", "WIM_W2WTypingFrame");

	if (_G.C_ChatInfo and _G.C_ChatInfo.RegisterAddonMessagePrefix) then
		pcall(_G.C_ChatInfo.RegisterAddonMessagePrefix, "WIM");
	elseif (_G.RegisterAddonMessagePrefix) then
		pcall(_G.RegisterAddonMessagePrefix, "WIM");
	end

	local function w2wLog(msg)
		if (w2wDebug and _G.DEFAULT_CHAT_FRAME) then
			_G.DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0[WIM W2W]|r "..tostring(msg));
		end
	end

	local function utf8Lower(str)
		if (type(str) ~= "string" or str == "") then return ""; end
		str = string.lower(str);
		str = string.gsub(str, "\208\129", "\209\145"); -- Ё -> ё
		str = string.gsub(str, "\208([\144-\175])", function(b)
			local code = string.byte(b);
			if (code <= 159) then
				return "\208"..string.char(code + 32); -- А-П -> а-п
			else
				return "\209"..string.char(code - 32); -- Р-Я -> р-я
			end
		end);
		return str;
	end

	local function findWhisperWindow(from)
		if (type(from) ~= "string" or from == "") then
			return nil;
		end
		local clean = utils.compat and utils.compat.Ambiguate and utils.compat.Ambiguate(from, "none") or from;
		local win = Windows[safeName(clean)] or Windows[safeName(from)];
		if (win) then
			return win;
		end
		local targetLower = utf8Lower(clean);
		for _, w in pairs(Windows) do
			if (w and w.theUser) then
				local wClean = utils.compat and utils.compat.Ambiguate and utils.compat.Ambiguate(w.theUser, "none") or w.theUser;
				if (utf8Lower(wClean) == targetLower) then
					return w;
				end
			end
		end
		return nil;
	end

	local function getW2WTable(win)
		if (not win.w2w) then
			win.w2w = {};
		end
		return win.w2w;
	end

	local function isSelf(target)
		if (type(target) ~= "string" or target == "") then return true; end
		local me = env and env.character;
		if (not me or me == "") then return false; end
		local clean = utils.compat and utils.compat.Ambiguate and utils.compat.Ambiguate(target, "none") or target;
		return utf8Lower(clean) == utf8Lower(me);
	end

	local function canSendToTarget(target, win)
		if (not (db and db.enabled and W2WTyping.enabled)) then return false; end
		if (db.disableAddonMessages) then return false; end
		if (not (db.w2w and db.w2w.shareTyping)) then return false; end
		if (type(target) ~= "string" or target == "") then return false; end
		if ((win and win.isBN) or string.find(target, "^|K") or string.find(target, "#", 1, true)) then return false; end
		if ((win and win.isGM) or (IsGM and IsGM(target))) then return false; end
		if (isSelf(target)) then return false; end
		return true;
	end

	local function sendAddonPacket(target, payload)
		local ok, err;
		if (_G.ChatThrottleLib and _G.ChatThrottleLib.SendAddonMessage) then
			ok, err = pcall(_G.ChatThrottleLib.SendAddonMessage, _G.ChatThrottleLib, "NORMAL", "WIM", payload, "WHISPER", target);
		elseif (_G.C_ChatInfo and _G.C_ChatInfo.SendAddonMessage) then
			ok, err = pcall(_G.C_ChatInfo.SendAddonMessage, "WIM", payload, "WHISPER", target);
		elseif (_G.SendAddonMessage) then
			ok, err = pcall(_G.SendAddonMessage, "WIM", payload, "WHISPER", target);
		else
			ok, err = false, "no SendAddonMessage API";
		end
		w2wLog("OUT -> "..tostring(target).." ["..tostring(payload).."] ok="..tostring(ok)..(err and (" err="..tostring(err)) or ""));
	end

	local function sendTypingSignal(target, win, isTyping)
		if (not canSendToTarget(target, win)) then return; end
		local proto = win and win.w2w and win.w2w.protocol or 1;
		if (proto == 2) then
			sendAddonPacket(target, isTyping and "!3:" or "!4:");
		else
			sendAddonPacket(target, isTyping and "!TYPING:1" or "!TYPING:0");
		end
	end

	local function sendServicesPacket(target, win, forceResponse)
		if (not canSendToTarget(target, win)) then return; end
		local tbl = win and getW2WTable(win);
		local proto = tbl and tbl.protocol or 1;
		if (proto == 2) then
			local ver = (version or "3.20.2")..":0";
			sendAddonPacket(target, "!2:"..(forceResponse and "1" or "0")..","..ver..",1");
		else
			sendAddonPacket(target, "!SERVICES:Typing");
		end
		if (tbl) then
			tbl.sentServices = true;
		end
	end

	local function updateModernTypingText(win, active)
		local chrome = win and win.wimChrome;
		local typingText = chrome and chrome.input and chrome.input.typingText;
		if (not typingText) then return; end
		if (active and chrome:IsShown()) then
			local name = utils.GetReadableName and utils.GetReadableName(win.theUser) or (win.theUser or "");
			typingText:SetText(_G.format(L["%s is typing..."], name));
			typingText:Show();
		else
			typingText:SetText("");
			typingText:Hide();
		end
	end

	local function createWidget_W2W()
		local button = _G.CreateFrame("Button");
		button:Hide();
		button.active = false;
		local function applyTint(self)
			local skin = GetSelectedSkin and GetSelectedSkin();
			local wSkin = skin and skin.message_window and skin.message_window.widgets and skin.message_window.widgets.w2w;
			local tint = wSkin and wSkin.tint;
			local nt = self:GetNormalTexture();
			local pt = self:GetPushedTexture();
			local ht = self:GetHighlightTexture();
			local r, g, b, a = 1, 1, 1, 1;
			if (tint) then
				r, g, b, a = tint[1] or 1, tint[2] or 1, tint[3] or 1, tint[4] or 1;
			end
			if (nt and nt.SetVertexColor) then nt:SetVertexColor(r, g, b, a); end
			if (pt and pt.SetVertexColor) then pt:SetVertexColor(r, g, b, a); end
			if (ht and ht.SetVertexColor) then ht:SetVertexColor(r, g, b, a); end
		end
		button.SetActive = function(self, active)
			self.active = active and true or false;
			if (self.active) then
				local win = self.parentWindow;
				if (win and win.wimChrome and win.wimChrome:IsShown()) then
					self:SetFrameLevel(win:GetFrameLevel() + 4);
				end
				applyTint(self);
				self:Show();
			else
				self:Hide();
			end
		end;
		button.SetDefaults = function(self) self:SetActive(false); end;
		button.UpdateSkin = function(self) applyTint(self); end;
		button.UpdateProps = function(self)
			if (self.active) then applyTint(self); self:Show(); else self:Hide(); end
		end;
		button:SetScript("OnEnter", function(self)
			if (self.active and db and db.showToolTips == true and self.parentWindow) then
				local tbl = self.parentWindow.w2w or {};
				_G.GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT");
				_G.GameTooltip:SetText((tbl.version and tbl.version ~= "") and ("WIM v"..tbl.version) or "WIM");
				_G.GameTooltip:Show();
			end
		end);
		button:SetScript("OnLeave", function() _G.GameTooltip:Hide(); end);
		return button;
	end

	local function createWidget_Chatting()
		local button = _G.CreateFrame("Button");
		button:Hide();
		button.active = false;
		button.lastActive = 0;
		button.pulseT = 0;
		button.SetActive = function(self, active)
			self.active = active and true or false;
			local win = self.parentWindow;
			if (self.active) then
				self.lastActive = GetTime();
				self.pulseT = 0;
				if (win and win.wimChrome and win.wimChrome:IsShown()) then
					self:SetFrameLevel(win:GetFrameLevel() + 4);
				end
				self:SetAlpha(1);
				self:Show();
			else
				self.lastActive = 0;
				self:SetAlpha(1);
				self:Hide();
			end
			updateModernTypingText(win, self.active);
		end;
		button.SetDefaults = function(self) self:SetActive(false); end;
		button.UpdateProps = function(self)
			if (self.active) then self:Show(); else self:Hide(); end
			updateModernTypingText(self.parentWindow, self.active);
		end;
		button.UpdateSkin = function(self)
			updateModernTypingText(self.parentWindow, self.active);
		end;
		button:SetScript("OnUpdate", function(self, elapsed)
			if (not self.active) then
				self:Hide();
				return;
			end
			if (GetTime() - (self.lastActive or 0) > TYPING_TIMEOUT_SEC) then
				self:SetActive(false);
				return;
			end
			self.pulseT = (self.pulseT or 0) + elapsed;
			self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(self.pulseT * 3.5)));
		end);
		button:SetScript("OnEnter", function(self)
			if (self.active and db and db.showToolTips == true and self.parentWindow) then
				_G.GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT");
				local name = utils.GetReadableName and utils.GetReadableName(self.parentWindow.theUser) or (self.parentWindow.theUser or "");
				_G.GameTooltip:SetText(_G.format(L["%s is typing..."], name));
				_G.GameTooltip:Show();
			end
		end);
		button:SetScript("OnLeave", function() _G.GameTooltip:Hide(); end);
		return button;
	end

	local function stopOutgoingTyping(win)
		if (not win or win.type ~= "whisper") then return; end
		local tbl = getW2WTable(win);
		if (tbl.outgoingTyping) then
			tbl.outgoingTyping = false;
			tbl.lastKeyPress = 0;
			sendTypingSignal(win.theUser, win, false);
		end
	end

	RegisterWidgetTrigger("msg_box", "whisper", "OnTextChanged", function(self)
		local win = self.parentWindow;
		if (not win or win.type ~= "whisper") then return; end
		local text = self:GetText() or "";
		local trimmed = string.trim(text);
		local tbl = getW2WTable(win);
		if (trimmed == "" or string.sub(trimmed, 1, 1) == "/") then
			stopOutgoingTyping(win);
			return;
		end
		local now = GetTime();
		if (not tbl.outgoingTyping or (now - (tbl.lastKeyPress or 0)) >= TYPING_HEARTBEAT_SEC) then
			tbl.outgoingTyping = true;
			tbl.lastKeyPress = now;
			sendTypingSignal(win.theUser, win, true);
		end
	end);

	RegisterWidgetTrigger("msg_box", "whisper", "OnEditFocusLost", function(self)
		stopOutgoingTyping(self.parentWindow);
	end);

	RegisterWidgetTrigger("msg_box", "whisper", "OnHide", function(self)
		stopOutgoingTyping(self.parentWindow);
	end);

	RegisterWidgetTrigger("msg_box", "whisper", "OnEnterPressed", function(self)
		local win = self.parentWindow;
		if (win and win.w2w) then
			win.w2w.outgoingTyping = false;
			win.w2w.lastKeyPress = 0;
		end
	end);

	if (_G.ChatEdit_OnTextChanged) then
		hooksecurefunc("ChatEdit_OnTextChanged", function(self)
			if (not self or self.widgetName == "msg_box" or not self.GetAttribute) then return; end
			local chatType = self:GetAttribute("chatType");
			local tellTarget = self:GetAttribute("tellTarget");
			if (chatType == "WHISPER" and type(tellTarget) == "string" and tellTarget ~= "") then
				local text = self:GetText() or "";
				local trimmed = string.trim(text);
				if (trimmed == "" or string.sub(trimmed, 1, 1) == "/") then
					if (self._wimTypingTarget) then
						local oldTarget = self._wimTypingTarget;
						self._wimTypingTarget = nil;
						self._wimLastKeyPress = 0;
						sendTypingSignal(oldTarget, findWhisperWindow(oldTarget), false);
					end
				else
					local now = GetTime();
					if (self._wimTypingTarget ~= tellTarget or (now - (self._wimLastKeyPress or 0)) >= TYPING_HEARTBEAT_SEC) then
						self._wimTypingTarget = tellTarget;
						self._wimLastKeyPress = now;
						sendTypingSignal(tellTarget, findWhisperWindow(tellTarget), true);
					end
				end
			elseif (self._wimTypingTarget) then
				local oldTarget = self._wimTypingTarget;
				self._wimTypingTarget = nil;
				self._wimLastKeyPress = 0;
				sendTypingSignal(oldTarget, findWhisperWindow(oldTarget), false);
			end
		end);
	end

	function W2WTyping:CHAT_MSG_ADDON(prefix, data, channel, sender)
		if (type(prefix) ~= "string" or type(data) ~= "string" or type(sender) ~= "string") then return; end
		if (prefix ~= "WIM" and prefix ~= "WIM_W2W") then return; end
		if (not (db and db.enabled and self.enabled)) then return; end
		if (isSelf(sender)) then return; end

		w2wLog("IN <- "..sender.." ("..tostring(channel)..") ["..prefix.."] "..data);

		local win = findWhisperWindow(sender);
		if (not win) then
			w2wLog("  (no open whisper window for '"..sender.."')");
			return;
		end
		local tbl = getW2WTable(win);

		if (data == "IS_TYPING#TRUE" or data == "IS_TYPING#FALSE") then
			tbl.w2w = true;
			if (win.widgets and win.widgets.w2w and not win.widgets.w2w.active) then
				win.widgets.w2w:SetActive(true);
			end
			if (win.widgets and win.widgets.chatting) then
				win.widgets.chatting:SetActive(data == "IS_TYPING#TRUE");
			end
			return;
		end

		local body = string.match(data, "^!(.*)$");
		if (not body) then return; end
		local cmd, payload = string.match(body, "^(%w+):(.*)$");
		if (not cmd) then return; end
		cmd = string.upper(cmd);

		if (cmd == "TYPING") then
			tbl.w2w = true;
			tbl.protocol = tbl.protocol or 1;
			if (win.widgets and win.widgets.w2w and not win.widgets.w2w.active) then
				win.widgets.w2w:SetActive(true);
			end
			if (win.widgets and win.widgets.chatting) then
				win.widgets.chatting:SetActive(payload == "1");
			end
		elseif (cmd == "3" or cmd == "TYPING_START") then
			tbl.w2w = true;
			tbl.protocol = 2;
			if (win.widgets and win.widgets.w2w and not win.widgets.w2w.active) then
				win.widgets.w2w:SetActive(true);
			end
			if (win.widgets and win.widgets.chatting) then
				win.widgets.chatting:SetActive(true);
			end
		elseif (cmd == "4" or cmd == "TYPING_STOP") then
			if (win.widgets and win.widgets.chatting) then
				win.widgets.chatting:SetActive(false);
			end
		elseif (cmd == "SERVICES") then
			tbl.w2w = true;
			tbl.protocol = 1;
			tbl.services = payload;
			if (win.widgets and win.widgets.w2w) then
				win.widgets.w2w:SetActive(true);
			end
			if (not tbl.sentServices) then
				sendServicesPacket(win.theUser, win, false);
			end
		elseif (cmd == "2") then
			local forceResponse, ver, serviceData = string.match(payload, "^([01]),([^,]+),(.*)$");
			if (ver) then
				tbl.w2w = true;
				tbl.protocol = 2;
				tbl.version = string.match(ver, "^([^:]+)") or ver;
				tbl.services = serviceData;
				if (win.widgets and win.widgets.w2w) then
					win.widgets.w2w:SetActive(true);
				end
				if (forceResponse == "1") then
					sendServicesPacket(win.theUser, win, false);
				end
			end
		elseif (cmd == "NEGOTIATE" or cmd == "1") then
			local ver = string.match(payload, "^([^:]+)");
			if (ver and ver ~= "") then
				tbl.version = ver;
			end
		end
	end

	function W2WTyping:PostEvent_Whisper(msg, sender)
		local win = findWhisperWindow(sender);
		if (win and win.widgets and win.widgets.chatting and win.widgets.chatting.active) then
			win.widgets.chatting:SetActive(false);
		end
	end

	function W2WTyping:OnWindowCreated(win)
		if (win and win.type == "whisper") then
			sendServicesPacket(win.theUser, win, true);
		end
	end

	function W2WTyping:OnWindowDestroyed(win)
		if (not win) then return; end
		stopOutgoingTyping(win);
		if (win.widgets) then
			if (win.widgets.chatting) then win.widgets.chatting:SetActive(false); end
			if (win.widgets.w2w) then win.widgets.w2w:SetActive(false); end
		end
		if (win.w2w) then
			for k in pairs(win.w2w) do
				win.w2w[k] = nil;
			end
		end
	end

	addonFrame:SetScript("OnEvent", function(self, event, ...)
		if (event == "CHAT_MSG_ADDON") then
			W2WTyping:CHAT_MSG_ADDON(...);
		end
	end);

	function W2WTyping:OnEnable()
		RegisterWidget("w2w", createWidget_W2W);
		RegisterWidget("chatting", createWidget_Chatting);
		addonFrame:RegisterEvent("CHAT_MSG_ADDON");
	end

	function W2WTyping:OnDisable()
		addonFrame:UnregisterEvent("CHAT_MSG_ADDON");
		for widget in Widgets("chatting") do
			widget:SetActive(false);
		end
		for widget in Widgets("w2w") do
			widget:SetActive(false);
		end
	end

	if (RegisterSlashCommand) then
		RegisterSlashCommand("w2wdebug", function()
			w2wDebug = not w2wDebug;
			if (_G.DEFAULT_CHAT_FRAME) then
				_G.DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0[WIM W2W]|r Debug "
					..(w2wDebug and "ON" or "OFF")
					.." (enabled="..tostring(W2WTyping.enabled)
					..", shareTyping="..tostring(db and db.w2w and db.w2w.shareTyping)
					..", disableAddonMessages="..tostring(db and db.disableAddonMessages)..")");
			end
		end, "Toggle W2W typing packet debug log.");

		RegisterSlashCommand("w2wtest", function()
			local count = 0;
			for _, win in pairs(Windows) do
				if (win and win:IsVisible() and win.widgets) then
					if (win.widgets.w2w) then win.widgets.w2w:SetActive(true); end
					if (win.widgets.chatting) then win.widgets.chatting:SetActive(true); end
					count = count + 1;
				end
			end
			if (_G.DEFAULT_CHAT_FRAME) then
				_G.DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0[WIM W2W]|r Test indicator shown on "..count.." open whisper window(s) for 6s.");
			end
		end, "Preview W2W typing indicator on open whisper windows.");
	end
end
