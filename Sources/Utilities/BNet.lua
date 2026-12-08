-- File: BNet.lua
-- Battle.net / BattleTag messaging is intentionally disabled for WoW 3.3.5a (personal whispers only).
-- Safe no-op stubs are preserved so no caller or plugin can error if it references utils.bnet.

local WIM = WIM;
local utils = WIM.utils;

local bnet = {};
utils.bnet = bnet;

function bnet.GetBNGetFriendInfo()
    return nil;
end

function bnet.GetBNGetFriendInfoByID()
    return nil;
end

function bnet.GetBNFriendNames()
    return nil, nil, nil, nil;
end

function bnet.GetBNetIDFromName()
    return nil;
end

function bnet.GetBNTitleFriendTarget()
    return nil;
end

function bnet.IsBNCharacterNamedFriend()
    return false;
end

function bnet.GetBNGetGameAccountInfoByKName()
    return nil;
end

function bnet.GetBNGetGameAccountInfo()
    return nil;
end
