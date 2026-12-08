-- WoW 3.3.5a native UIDropDownMenu adapter for WIM.
-- Registers LibDropDownMenu via LibStub and proxies dynamically to Blizzard's
-- built-in UIDropDownMenu globals so level-1/2/3 menus and live globals stay in sync.

local MAJOR, MINOR = "LibDropDownMenu", 9999;
local DDM = LibStub:NewLibrary(MAJOR, MINOR);
if (not DDM) then
    DDM = LibStub:GetLibrary(MAJOR);
end

local _G = _G;
local CreateFrame = CreateFrame;

-- Keep live references to Blizzard's UIDROPDOWNMENU_* globals (including the
-- mixed-case UIDropDownMenu_MENU_LEVEL spelling used by Filters.lua).
local ALIAS_MAP = {
    UIDropDownMenu_MENU_LEVEL = "UIDROPDOWNMENU_MENU_LEVEL",
};

local LIVE_GLOBALS = {
    UIDROPDOWNMENU_MENU_LEVEL = true,
    UIDROPDOWNMENU_MENU_VALUE = true,
    UIDROPDOWNMENU_OPEN_MENU = true,
    UIDROPDOWNMENU_INIT_MENU = true,
};

function DDM.Create_DropDownMenuButton(name, parent)
    return CreateFrame("Button", name, parent, "UIDropDownMenuButtonTemplate");
end

function DDM.Create_DropDownMenuList(name, parent)
    return CreateFrame("Button", name, parent, "UIDropDownListTemplate");
end

function DDM.Create_DropDownMenu(name, parent)
    return CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate");
end

setmetatable(DDM, {
    __index = function(_, k)
        local realKey = ALIAS_MAP[k] or k;
        return _G[realKey];
    end,
    __newindex = function(t, k, v)
        local realKey = ALIAS_MAP[k] or k;
        if (LIVE_GLOBALS[realKey]) then
            _G[realKey] = v;
        else
            rawset(t, k, v);
        end
    end,
});
