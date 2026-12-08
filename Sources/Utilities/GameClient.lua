local WIM = WIM;
local utils = WIM.utils;

local interfaceVersion = select(4, GetBuildInfo()) or 30300;

WIM.isModernApi = interfaceVersion >= 90001;
WIM.isForever = interfaceVersion >= 16000 and interfaceVersion < 20000;
WIM.is335a = interfaceVersion <= 30300;

utils.client = utils.client or {};

function utils.client.GetInterfaceVersion()
    return interfaceVersion;
end

function utils.client.GetTags()
    local tags = {};

    if (WIM.is335a) then
        table.insert(tags, "WotLK");
        table.insert(tags, "3.3.5a");
        return tags;
    end

    local projectID = WOW_PROJECT_ID;
    if (WIM.isForever or (WOW_PROJECT_CAMELOT and projectID == WOW_PROJECT_CAMELOT)) then
        table.insert(tags, "Forever");
    elseif (WOW_PROJECT_MAINLINE and projectID == WOW_PROJECT_MAINLINE) then
        table.insert(tags, "Retail");
    elseif (WOW_PROJECT_CLASSIC and projectID == WOW_PROJECT_CLASSIC) then
        table.insert(tags, "Classic");
    elseif (WOW_PROJECT_BURNING_CRUSADE_CLASSIC and projectID and projectID >= WOW_PROJECT_BURNING_CRUSADE_CLASSIC) then
        table.insert(tags, "Classic+");
    end

    local rules = C_GameRules;
    local gameRules = Enum and Enum.GameRule;
    if (type(rules) == "table" and type(rules.IsGameRuleActive) == "function" and type(gameRules) == "table") then
        if (gameRules.HardcoreRuleset ~= nil and rules.IsGameRuleActive(gameRules.HardcoreRuleset)) then
            table.insert(tags, "Hardcore");
        elseif (gameRules.PvPRuleset ~= nil and rules.IsGameRuleActive(gameRules.PvPRuleset)) then
            if (gameRules.RoleplayRuleset ~= nil and rules.IsGameRuleActive(gameRules.RoleplayRuleset)) then
                table.insert(tags, "RP-Pvp");
            else
                table.insert(tags, "PvP");
            end
        elseif (gameRules.RoleplayRuleset ~= nil and rules.IsGameRuleActive(gameRules.RoleplayRuleset)) then
            table.insert(tags, "RP");
        end
    end

    if (IsTestBuild and IsTestBuild()) then
        table.insert(tags, "PTR");
    end

    return tags;
end
