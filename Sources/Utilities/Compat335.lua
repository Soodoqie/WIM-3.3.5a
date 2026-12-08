-- File: Compat335.lua
-- Description: WoW 3.3.5a (Lua 5.1 / Interface 30300) compatibility layer for WIM 3.20.1.
-- Scoped cleanly inside WIM without modifying Blizzard frame metatables or polluting globals.

local WIM = WIM;
local _G = _G;
local type = type;
local pairs = pairs;
local ipairs = ipairs;
local select = select;
local unpack = unpack;
local pcall = pcall;
local tonumber = tonumber;
local tostring = tostring;
local string = string;
local table = table;
local math = math;
local CreateFrame = CreateFrame;
local GetTime = GetTime;

WIM.utils = WIM.utils or {};
WIM.utils.compat = WIM.utils.compat or {};
local compat = WIM.utils.compat;

local interfaceVersion = select(4, _G.GetBuildInfo()) or 30300;
compat.interfaceVersion = interfaceVersion;
compat.is335a = interfaceVersion <= 30300;

--------------------------------------
--         Mouse Focus              --
--------------------------------------
function compat.GetMouseTopFocus()
    if (_G.GetMouseFoci) then
        local foci = _G.GetMouseFoci();
        return foci and foci[1];
    end
    return _G.GetMouseFocus and _G.GetMouseFocus();
end

--------------------------------------
--      Pure OnUpdate Timers        --
--------------------------------------
local timerFrame = CreateFrame("Frame", "WIM_Compat335TimerFrame");
local activeTimers = {};
timerFrame:Hide();

timerFrame:SetScript("OnUpdate", function(self, elapsed)
    local now = GetTime();
    local hasAny = false;
    local i = 1;
    while (i <= #activeTimers) do
        local t = activeTimers[i];
        if (t.cancelled) then
            table.remove(activeTimers, i);
        elseif (now >= t.fireAt) then
            if (t.ticker) then
                if (t.iterations) then
                    t.remaining = t.remaining - 1;
                    if (t.remaining <= 0) then
                        t.cancelled = true;
                        table.remove(activeTimers, i);
                    else
                        t.fireAt = now + t.interval;
                        hasAny = true;
                        i = i + 1;
                    end
                else
                    t.fireAt = now + t.interval;
                    hasAny = true;
                    i = i + 1;
                end
                local ok, err = pcall(t.callback, t);
                if (not ok and _G.geterrorhandler) then
                    _G.geterrorhandler()(err);
                end
            else
                t.cancelled = true;
                table.remove(activeTimers, i);
                local ok, err = pcall(t.callback, t);
                if (not ok and _G.geterrorhandler) then
                    _G.geterrorhandler()(err);
                end
            end
        else
            hasAny = true;
            i = i + 1;
        end
    end
    if (not hasAny and #activeTimers == 0) then
        self:Hide();
    end
end);

local function makeTimerHandle(entry)
    function entry:Cancel()
        self.cancelled = true;
    end
    function entry:IsCancelled()
        return self.cancelled and true or false;
    end
    return entry;
end

function compat.After(delay, callback)
    if (type(callback) ~= "function") then return; end
    if (_G.C_Timer and _G.C_Timer.After) then
        _G.C_Timer.After(delay or 0, callback);
        return;
    end
    local d = tonumber(delay) or 0;
    if (d < 0) then d = 0; end
    local entry = makeTimerHandle({
        fireAt = GetTime() + d,
        callback = callback,
        ticker = false,
        cancelled = false,
    });
    table.insert(activeTimers, entry);
    timerFrame:Show();
    return entry;
end

function compat.NewTimer(delay, callback)
    if (type(callback) ~= "function") then return nil; end
    if (_G.C_Timer and _G.C_Timer.NewTimer) then
        return _G.C_Timer.NewTimer(delay or 0, callback);
    end
    return compat.After(delay, callback);
end

function compat.NewTicker(interval, callback, iterations)
    if (type(callback) ~= "function") then return nil; end
    if (_G.C_Timer and _G.C_Timer.NewTicker) then
        return _G.C_Timer.NewTicker(interval or 0.1, callback, iterations);
    end
    local iv = tonumber(interval) or 0.1;
    if (iv < 0.01) then iv = 0.01; end
    local entry = makeTimerHandle({
        fireAt = GetTime() + iv,
        interval = iv,
        callback = callback,
        ticker = true,
        iterations = iterations,
        remaining = iterations,
        cancelled = false,
    });
    table.insert(activeTimers, entry);
    timerFrame:Show();
    return entry;
end

--------------------------------------
--       Widget & UI Helpers        --
--------------------------------------
function compat.SetShown(frame, shown)
    if (not frame) then return; end
    if (shown) then
        frame:Show();
    else
        frame:Hide();
    end
end

function compat.SetEnabled(btn, enabled)
    if (not btn) then return; end
    if (btn.SetEnabled) then
        btn:SetEnabled(enabled and true or false);
    elseif (enabled) then
        btn:Enable();
    else
        btn:Disable();
    end
end

function compat.SetColorTexture(tex, r, g, b, a)
    if (not tex) then return; end
    if (tex.SetColorTexture) then
        tex:SetColorTexture(r, g, b, a);
    else
        tex:SetTexture(r, g, b, a == nil and 1 or a);
    end
end

function compat.SetResizeBounds(frame, minW, minH, maxW, maxH)
    if (not frame) then return; end
    if (frame.SetResizeBounds) then
        frame:SetResizeBounds(minW, minH, maxW, maxH);
    else
        if (frame.SetMinResize and minW and minH) then
            frame:SetMinResize(minW, minH);
        end
        if (frame.SetMaxResize and maxW and maxH) then
            frame:SetMaxResize(maxW, maxH);
        end
    end
end

function compat.GetResizeBounds(frame)
    if (not frame) then return 0, 0; end
    if (frame.GetResizeBounds) then
        return frame:GetResizeBounds();
    elseif (frame.GetMinResize) then
        return frame:GetMinResize();
    end
    return 0, 0;
end

function compat.GetRect(region)
    if (not region) then return nil; end
    if (region.GetRect) then
        return region:GetRect();
    end
    local left = region.GetLeft and region:GetLeft();
    local bottom = region.GetBottom and region:GetBottom();
    local width = region.GetWidth and region:GetWidth();
    local height = region.GetHeight and region:GetHeight();
    if (left and bottom and width and height) then
        return left, bottom, width, height;
    end
    return nil;
end

function compat.SetGradient(tex, orientation, c1, c2)
    if (not tex) then return; end
    if (not compat.is335a and type(c1) == "table" and type(c2) == "table") then
        local ok = pcall(tex.SetGradient, tex, orientation, c1, c2);
        if (ok) then return; end
    end
    local r1, g1, b1, a1;
    local r2, g2, b2, a2;
    if (type(c1) == "table") then
        r1, g1, b1, a1 = c1.r or 1, c1.g or 1, c1.b or 1, c1.a or 1;
        r2, g2, b2, a2 = (c2 and c2.r) or 1, (c2 and c2.g) or 1, (c2 and c2.b) or 1, (c2 and c2.a) or 1;
    else
        r1, g1, b1, a1 = 1, 1, 1, 1;
        r2, g2, b2, a2 = 1, 1, 1, 1;
    end
    if (tex.SetGradientAlpha and (a1 ~= 1 or a2 ~= 1)) then
        tex:SetGradientAlpha(orientation, r1, g1, b1, a1, r2, g2, b2, a2);
    elseif (tex.SetGradient) then
        tex:SetGradient(orientation, r1, g1, b1, r2, g2, b2);
    end
end

function compat.BackdropTemplate()
    return _G.BackdropTemplateMixin and "BackdropTemplate" or nil;
end

function compat.ApplyBackdrop(frame, info)
    if (not frame) then return; end
    if (info) then
        frame.backdropInfo = info;
    end
    if (frame.ApplyBackdrop) then
        frame:ApplyBackdrop();
    elseif (frame.SetBackdrop and frame.backdropInfo) then
        frame:SetBackdrop(frame.backdropInfo);
    end
end

function compat.ClearBackdrop(frame)
    if (not frame) then return; end
    if (frame.ClearBackdrop) then
        frame:ClearBackdrop();
    elseif (frame.SetBackdrop) then
        frame:SetBackdrop(nil);
    end
end

function compat.EnableMouseMotion(frame, enabled)
    if (not frame) then return; end
    if (frame.EnableMouseMotion) then
        frame:EnableMouseMotion(enabled);
    end
end

function compat.SetMouseClickEnabled(frame, enabled)
    if (not frame) then return; end
    if (frame.SetMouseClickEnabled) then
        frame:SetMouseClickEnabled(enabled);
    end
end

function compat.Mixin(obj, ...)
    if (_G.Mixin) then
        return _G.Mixin(obj, ...);
    end
    for i = 1, select("#", ...) do
        local mixin = select(i, ...);
        if (type(mixin) == "table") then
            for k, v in pairs(mixin) do
                obj[k] = v;
            end
        end
    end
    return obj;
end

function compat.CreateFromMixins(...)
    if (_G.CreateFromMixins) then
        return _G.CreateFromMixins(...);
    end
    return compat.Mixin({}, ...);
end

--------------------------------------
--          Sound Helpers           --
--------------------------------------
local SOUNDKIT_TO_335 = {
    [850]  = "igCharacterInfoOpen",
    [851]  = "igCharacterInfoClose",
    [856]  = "igMainMenuOptionCheckBoxOn",
    [857]  = "igMainMenuOptionCheckBoxOff",
    [1115] = "UChatScrollButton",
    [799]  = "igMainMenuOpen",
    [800]  = "igMainMenuClose",
};

function compat.PlaySound(sound)
    if (not sound or not _G.PlaySound) then return; end
    if (compat.is335a and type(sound) == "number") then
        local name = SOUNDKIT_TO_335[sound];
        if (name) then
            pcall(_G.PlaySound, name);
        end
        return;
    end
    pcall(_G.PlaySound, sound);
end

function compat.PlaySoundFile(path, channel)
    if (not path or type(path) ~= "string" or path == "" or not _G.PlaySoundFile) then
        return;
    end
    if (compat.is335a or not channel) then
        pcall(_G.PlaySoundFile, path);
    else
        pcall(_G.PlaySoundFile, path, channel);
    end
end

--------------------------------------
--      Chat / Player / Group API   --
--------------------------------------
function compat.Ambiguate(name, mode)
    if (type(name) ~= "string" or name == "") then
        return name;
    end
    if (_G.Ambiguate) then
        return _G.Ambiguate(name, mode or "none");
    end
    local player, realm = string.match(name, "^(.-)%-(.-)$");
    if (player and realm) then
        local myRealm = _G.GetRealmName and _G.GetRealmName() or "";
        local r1 = string.lower((string.gsub(realm, "[%s%-]", "")));
        local r2 = string.lower((string.gsub(myRealm, "[%s%-]", "")));
        if (mode == "short" or r1 == r2) then
            return player;
        end
    end
    return name;
end

function compat.IsPlayerGUID(guid)
    if (type(guid) ~= "string" or guid == "") then
        return false;
    end
    if (string.find(guid, "^Player%-")) then
        return true;
    end
    -- WoW 3.3.5a player GUIDs are 64-bit hex strings starting with 0x00 (high bits type 0 = player)
    if (string.find(guid, "^0x") or string.find(guid, "^0X")) then
        local prefix = string.sub(guid, 3, 5);
        if (prefix == "000") then
            return true;
        end
        -- Fallback for servers with non-zero realm bits in high word: verify GetPlayerInfoByGUID
        if (_G.GetPlayerInfoByGUID) then
            local ok, _, engClass = pcall(_G.GetPlayerInfoByGUID, guid);
            if (ok and type(engClass) == "string" and engClass ~= "") then
                return true;
            end
        end
    end
    return false;
end

function compat.IsInRaid()
    if (_G.IsInRaid) then
        return _G.IsInRaid();
    end
    return (_G.GetNumRaidMembers and _G.GetNumRaidMembers() or 0) > 0;
end

function compat.IsInGroup()
    if (_G.IsInGroup) then
        return _G.IsInGroup();
    end
    local r = _G.GetNumRaidMembers and _G.GetNumRaidMembers() or 0;
    local p = _G.GetNumPartyMembers and _G.GetNumPartyMembers() or 0;
    return (r > 0) or (p > 0);
end

function compat.GetNumGroupMembers()
    if (_G.GetNumGroupMembers) then
        return _G.GetNumGroupMembers();
    end
    local r = _G.GetNumRaidMembers and _G.GetNumRaidMembers() or 0;
    if (r > 0) then return r; end
    local p = _G.GetNumPartyMembers and _G.GetNumPartyMembers() or 0;
    if (p > 0) then return p + 1; end
    return 0;
end

function compat.GetNumSubgroupMembers()
    if (_G.GetNumSubgroupMembers) then
        return _G.GetNumSubgroupMembers();
    end
    return _G.GetNumPartyMembers and _G.GetNumPartyMembers() or 0;
end

function compat.GuildRoster()
    if (_G.C_GuildInfo and _G.C_GuildInfo.GuildRoster) then
        _G.C_GuildInfo.GuildRoster();
    elseif (_G.GuildRoster) then
        _G.GuildRoster();
    end
end

function compat.GuildControlGetRankFlags(rankIndex)
    if (_G.C_GuildInfo and _G.C_GuildInfo.GuildControlGetRankFlags) then
        return _G.C_GuildInfo.GuildControlGetRankFlags(rankIndex);
    elseif (_G.GuildControlSetRank and _G.GuildControlGetRankFlags) then
        -- 3.3.5a GuildControlSetRank is 1-based, rankIndex from GetGuildRosterInfo is 0-based
        pcall(_G.GuildControlSetRank, (rankIndex or 0) + 1);
        return _G.GuildControlGetRankFlags();
    end
    return true, true, false, false;
end

function compat.IsIgnored(name)
    if (not name or name == "") then return false; end
    if (_G.C_FriendList and _G.C_FriendList.IsIgnored) then
        return _G.C_FriendList.IsIgnored(name);
    elseif (_G.IsIgnored) then
        return _G.IsIgnored(name);
    elseif (_G.GetNumIgnores and _G.GetIgnoreName) then
        local lower = string.lower(name);
        for i = 1, _G.GetNumIgnores() do
            local ign = _G.GetIgnoreName(i);
            if (ign and string.lower(ign) == lower) then
                return true;
            end
        end
    end
    return false;
end

function compat.AddIgnore(name)
    if (not name or name == "") then return; end
    if (_G.C_FriendList and _G.C_FriendList.AddIgnore) then
        _G.C_FriendList.AddIgnore(name);
    elseif (_G.AddIgnore) then
        _G.AddIgnore(name);
    end
end

function compat.AddFriend(name)
    if (not name or name == "") then return; end
    if (_G.C_FriendList and _G.C_FriendList.AddFriend) then
        _G.C_FriendList.AddFriend(name);
    elseif (_G.AddFriend) then
        _G.AddFriend(name);
    end
end

function compat.InviteUnit(name)
    if (not name or name == "") then return; end
    if (_G.C_PartyInfo and _G.C_PartyInfo.InviteUnit) then
        _G.C_PartyInfo.InviteUnit(name);
    elseif (_G.InviteUnit) then
        _G.InviteUnit(name);
    end
end

function compat.GuildInvite(name)
    if (not name or name == "") then return; end
    if (_G.C_GuildInfo and _G.C_GuildInfo.Invite) then
        _G.C_GuildInfo.Invite(name);
    elseif (_G.GuildInvite) then
        _G.GuildInvite(name);
    end
end

function compat.GetNumWhoResults()
    if (_G.C_FriendList and _G.C_FriendList.GetNumWhoResults) then
        return _G.C_FriendList.GetNumWhoResults();
    elseif (_G.GetNumWhoResults) then
        return _G.GetNumWhoResults();
    end
    return 0;
end

function compat.GetWhoInfo(index)
    if (_G.C_FriendList and _G.C_FriendList.GetWhoInfo) then
        return _G.C_FriendList.GetWhoInfo(index);
    elseif (_G.GetWhoInfo) then
        local name, guild, level, race, class, zone, classFileName = _G.GetWhoInfo(index);
        if (not name) then return nil; end
        return {
            fullName = name,
            fullGuildName = guild or "",
            level = level or 0,
            raceStr = race or "",
            classStr = class or "",
            area = zone or "",
            filename = classFileName,
        };
    end
    return nil;
end

function compat.SetWhoToUI(flag)
    if (_G.C_FriendList and _G.C_FriendList.SetWhoToUi) then
        _G.C_FriendList.SetWhoToUi(flag and true or false);
    elseif (_G.SetWhoToUI) then
        _G.SetWhoToUI(flag and 1 or 0);
    end
end

function compat.SendWho(query)
    if (_G.C_FriendList and _G.C_FriendList.SendWho) then
        _G.C_FriendList.SendWho(query);
    elseif (_G.SendWho) then
        _G.SendWho(query);
    end
end

function compat.DeactivateChat(editBox)
    if (not editBox) then return; end
    if (_G.ChatFrameUtil and _G.ChatFrameUtil.DeactivateChat) then
        _G.ChatFrameUtil.DeactivateChat(editBox);
    elseif (_G.ChatEdit_DeactivateChat) then
        pcall(_G.ChatEdit_DeactivateChat, editBox);
    elseif (editBox.ClearFocus) then
        editBox:ClearFocus();
    end
end

function compat.OpenChat(text)
    if (_G.ChatFrameUtil and _G.ChatFrameUtil.OpenChat) then
        _G.ChatFrameUtil.OpenChat(text);
    elseif (_G.ChatEdit_OpenChat) then
        _G.ChatEdit_OpenChat(text);
    elseif (_G.ChatFrame_OpenChat) then
        _G.ChatFrame_OpenChat(text);
    end
end

function compat.GetFriendInfoByName(name)
    if (not name or name == "") then return nil; end
    if (_G.C_FriendList and _G.C_FriendList.GetFriendInfo) then
        return _G.C_FriendList.GetFriendInfo(name);
    elseif (_G.GetNumFriends and _G.GetFriendInfo) then
        local lower = string.lower(name);
        for i = 1, _G.GetNumFriends() do
            local fname, level, class, area, connected, status, notes = _G.GetFriendInfo(i);
            if (fname and string.lower(fname) == lower) then
                return {
                    name = fname,
                    level = level,
                    className = class,
                    area = area,
                    connected = connected,
                    notes = notes,
                };
            end
        end
    end
    return nil;
end

function compat.GetBattlegroundLabel()
    return _G.INSTANCE_CHAT or _G.BATTLEGROUND or "Battleground";
end

function compat.GetBattlegroundLeaderLabel()
    return _G.INSTANCE_CHAT_LEADER or _G.BATTLEGROUND_LEADER or "Battleground Leader";
end

--------------------------------------
--  Lightweight 3.3.5a NineSlice    --
--------------------------------------
local nineSliceLayouts = {};

function compat.AddNineSliceLayout(name, layout)
    if (type(name) == "string" and type(layout) == "table") then
        nineSliceLayouts[name] = layout;
    end
    if (not compat.is335a and _G.NineSliceUtil and _G.NineSliceUtil.AddLayout) then
        _G.NineSliceUtil.AddLayout(name, layout);
    end
end

function compat.GetNineSliceLayout(name)
    if (compat.is335a) then
        return nineSliceLayouts[name];
    end
    if (_G.NineSliceUtil and _G.NineSliceUtil.GetLayout) then
        local res = _G.NineSliceUtil.GetLayout(name);
        if (res) then return res; end
    end
    return nineSliceLayouts[name];
end

local PIECE_SETUP = {
    TopLeftCorner     = { point = "TOPLEFT" },
    TopRightCorner    = { point = "TOPRIGHT" },
    BottomLeftCorner  = { point = "BOTTOMLEFT" },
    BottomRightCorner = { point = "BOTTOMRIGHT" },
    TopEdge           = { point = "TOPLEFT", relA = "TopLeftCorner", relPointA = "TOPRIGHT", pointB = "TOPRIGHT", relB = "TopRightCorner", relPointB = "TOPLEFT", tileHorizontal = true },
    BottomEdge        = { point = "BOTTOMLEFT", relA = "BottomLeftCorner", relPointA = "BOTTOMRIGHT", pointB = "BOTTOMRIGHT", relB = "BottomRightCorner", relPointB = "BOTTOMLEFT", tileHorizontal = true },
    LeftEdge          = { point = "TOPLEFT", relA = "TopLeftCorner", relPointA = "BOTTOMLEFT", pointB = "BOTTOMLEFT", relB = "BottomLeftCorner", relPointB = "TOPLEFT", tileVertical = true },
    RightEdge         = { point = "TOPRIGHT", relA = "TopRightCorner", relPointA = "BOTTOMRIGHT", pointB = "BOTTOMRIGHT", relB = "BottomRightCorner", relPointB = "TOPRIGHT", tileVertical = true },
};

local PIECE_ORDER = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
};

function compat.ApplyNineSliceByName(container, layoutName)
    if (not container or type(layoutName) ~= "string") then
        return false;
    end
    if (not compat.is335a and _G.NineSliceUtil and _G.NineSliceUtil.ApplyLayoutByName) then
        local ok = pcall(_G.NineSliceUtil.ApplyLayoutByName, container, layoutName);
        if (ok) then return true; end
    end

    -- Built-in crisp recessed border for InsetFrameTemplate on 3.3.5a
    if (layoutName == "InsetFrameTemplate") then
        if (not container._wimInsetBorder) then
            local function edge()
                local tex = container:CreateTexture(nil, "BORDER");
                compat.SetColorTexture(tex, 0.25, 0.25, 0.30, 0.85);
                return tex;
            end
            local top, bottom, left, right = edge(), edge(), edge(), edge();
            top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1);
            bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1);
            left:SetPoint("TOPLEFT", 0, -1); left:SetPoint("BOTTOMLEFT", 0, 1); left:SetWidth(1);
            right:SetPoint("TOPRIGHT", 0, -1); right:SetPoint("BOTTOMRIGHT", 0, 1); right:SetWidth(1);
            container._wimInsetBorder = { top, bottom, left, right };
        end
        return true;
    end

    local layout = nineSliceLayouts[layoutName];
    if (not layout) then
        return false;
    end

    local setupFn = layout.setupPieceVisualsFunction;
    local getFallback = WIM.utils.skin and WIM.utils.skin.getAtlasFallbackInfo;
    for i = 1, #PIECE_ORDER do
        local key = PIECE_ORDER[i];
        local pieceLayout = layout[key];
        local setupInfo = PIECE_SETUP[key];
        if (pieceLayout and setupInfo) then
            local piece = container[key];
            if (not piece) then
                piece = container:CreateTexture(nil, pieceLayout.layer or "OVERLAY");
                container[key] = piece;
            else
                piece:SetDrawLayer(pieceLayout.layer or "OVERLAY");
            end
            local atlasName = pieceLayout.atlas;
            local info = compat.is335a and atlasName and getFallback and getFallback(atlasName);
            if (info and info.path) then
                -- Clear texture before switching atlas sub-region so WoW 3.3.5a
                -- never retains cached texture/UV state from a prior layout.
                if (piece._wimAtlas ~= atlasName) then
                    piece:SetTexture(nil);
                end
                local isTiled = (info.tilesHorizontally or info.tilesVertically
                    or setupInfo.tileHorizontal or setupInfo.tileVertical) and true or false;
                if (isTiled and piece.SetHorizTile) then
                    piece:SetTexture(info.path, true);
                else
                    piece:SetTexture(info.path);
                end
                if (info.texture_coord) then
                    local left, right, top, bottom = unpack(info.texture_coord);
                    local pieceMirrored = pieceLayout.mirrorLayout;
                    if (pieceMirrored == nil) then
                        pieceMirrored = layout.mirrorLayout;
                    end
                    if (pieceMirrored) then
                        if (setupInfo.mirrorHorizontal) then
                            left, right = right, left;
                        end
                        if (setupInfo.mirrorVertical) then
                            top, bottom = bottom, top;
                        end
                    end
                    piece:SetTexCoord(left, right, top, bottom);
                else
                    piece:SetTexCoord(0, 1, 0, 1);
                end
                if (info.size) then
                    piece:SetWidth(info.size[1]);
                    piece:SetHeight(info.size[2]);
                end
                if (piece.SetHorizTile) then
                    piece:SetHorizTile((info.tilesHorizontally or setupInfo.tileHorizontal) and true or false);
                end
                if (piece.SetVertTile) then
                    piece:SetVertTile((info.tilesVertically or setupInfo.tileVertical) and true or false);
                end
                piece._wimAtlas = atlasName;
            elseif (setupFn) then
                setupFn(container, piece, setupInfo, pieceLayout, nil, layout);
                piece._wimAtlas = atlasName;
            elseif (WIM.utils.skin and WIM.utils.skin.applyTexture) then
                WIM.utils.skin.applyTexture(piece, atlasName or pieceLayout.texture);
                piece._wimAtlas = atlasName;
            end
            piece:ClearAllPoints();
            if (setupInfo.relA) then
                local a = container[setupInfo.relA];
                local b = container[setupInfo.relB];
                if (a and b) then
                    piece:SetPoint(setupInfo.point, a, setupInfo.relPointA, pieceLayout.x or 0, pieceLayout.y or 0);
                    piece:SetPoint(setupInfo.pointB, b, setupInfo.relPointB, pieceLayout.x1 or 0, pieceLayout.y1 or 0);
                end
            else
                piece:SetPoint(setupInfo.point, container, setupInfo.point, pieceLayout.x or 0, pieceLayout.y or 0);
            end
            piece:Show();
        end
    end
    container._wimNineSliceLayout = layoutName;
    return true;
end

-- Expose commonly referenced helpers inside WIM namespace as well
WIM.is335a = compat.is335a;
WIM.Ambiguate = compat.Ambiguate;
