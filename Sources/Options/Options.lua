-- imports
local WIM = WIM;
local _G = _G;

-- set namespace
setfenv(1, WIM);

options = {}; -- reference to the options interface

-- Hairline backdrop shared by the History Viewer, the filter editor and
-- the options plates.
function options.AddFramedBackdrop(obj)
    obj.backdrop = {};
    obj.backdrop.top = obj:CreateTexture(nil, "BACKGROUND");
    utils.compat.SetColorTexture(obj.backdrop.top, 1, 1, 1, .25);
    obj.backdrop.top:SetPoint("TOPLEFT",-1 , 1);
    obj.backdrop.top:SetPoint("TOPRIGHT",1 , 1);
    obj.backdrop.top:SetHeight(1);
    obj.backdrop.bottom = obj:CreateTexture(nil, "BACKGROUND");
    utils.compat.SetColorTexture(obj.backdrop.bottom, 1, 1, 1, .25);
    obj.backdrop.bottom:SetPoint("BOTTOMLEFT",-1 , -1);
    obj.backdrop.bottom:SetPoint("BOTTOMRIGHT",1 , -1);
    obj.backdrop.bottom:SetHeight(1);
    obj.backdrop.left = obj:CreateTexture(nil, "BACKGROUND");
    utils.compat.SetColorTexture(obj.backdrop.left, 1, 1, 1, .25);
    obj.backdrop.left:SetPoint("TOPLEFT", obj.backdrop.top, "BOTTOMLEFT" ,0 , 0);
    obj.backdrop.left:SetPoint("BOTTOMLEFT", obj.backdrop.bottom, "TOPLEFT" ,0 , 0);
    obj.backdrop.left:SetWidth(1);
    obj.backdrop.right = obj:CreateTexture(nil, "BACKGROUND");
    utils.compat.SetColorTexture(obj.backdrop.right, 1, 1, 1, .25);
    obj.backdrop.right:SetPoint("TOPRIGHT", obj.backdrop.top, "BOTTOMRIGHT" ,0 , 0);
    obj.backdrop.right:SetPoint("BOTTOMRIGHT", obj.backdrop.bottom, "TOPRIGHT" ,0 , 0);
    obj.backdrop.right:SetWidth(1);
    obj.backdrop.bg = obj:CreateTexture(nil, "BACKGROUND");
    utils.compat.SetColorTexture(obj.backdrop.bg, 0, 0, 0, .25);
    obj.backdrop.bg:SetAllPoints();
end

-- WIM.ShowOptions(categoryKeyOrId)
-- Single entry point used by /wim, the key binding and the minimap menu:
-- opens WIM's options window on 3.3.5a or native Settings on retail.
function ShowOptions(categoryKeyOrId)
    local targetId = categoryKeyOrId;
    if (_G.type(targetId) == "string" and options.categoryMap and options.categoryMap[targetId]) then
        targetId = options.categoryMap[targetId];
    end
    if (options.OpenCategory335) then
        options.OpenCategory335(targetId or options.modernCategoryID);
        return;
    end
    if(not options.modernCategoryID or not (_G.Settings and _G.Settings.OpenToCategory)) then
        _G.DEFAULT_CHAT_FRAME:AddMessage(L["WIM: the options UI is not available on this client."]);
        return;
    end
    local openId = targetId or options.modernCategoryID;
    if(_G.InCombatLockdown()) then
        if(options._pendingModernOpen) then
            options._pendingModernOpen = nil;
            _G.DEFAULT_CHAT_FRAME:AddMessage(L["WIM: queued options open canceled."]);
            return;
        end
        options._pendingModernOpen = openId;
        if(not options._modernOpenWaiter) then
            local waiter = _G.CreateFrame("Frame");
            options._modernOpenWaiter = waiter;
            waiter:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED");
                if(options._pendingModernOpen) then
                    local pending = options._pendingModernOpen;
                    options._pendingModernOpen = nil;
                    _G.Settings.OpenToCategory(pending);
                end
            end);
        end
        options._modernOpenWaiter:RegisterEvent("PLAYER_REGEN_ENABLED");
        _G.DEFAULT_CHAT_FRAME:AddMessage(
            "WIM: the game's Settings panel cannot be opened during combat - it will open when combat ends.");
        return;
    end
    options._pendingModernOpen = nil;
    _G.Settings.OpenToCategory(openId);
end

RegisterSlashCommand("options", ShowOptions, L["Display WIM's options."]);

function WIM.Reset ()
	_G.StaticPopupDialogs["WIM_RESET_DEFAULTS"] = {
		preferredIndex = _G.STATICPOPUP_NUMDIALOGS,
		text = L["Resetting WIM will clear all of your settings!"].."\n"..L["A reset will reload your user interface."].."\n"..L["Do you want to continue?"],
		button1 = _G.YES,
		button2 = _G.NO,
		OnAccept = function()
			_G.WIM3_Data = nil;
			_G.ReloadUI();
		end,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1
	};
	WIM.utils.dialog.create("WIM_RESET_DEFAULTS");
end

RegisterSlashCommand("reset", WIM.Reset, L["Reset all options to default."]);
