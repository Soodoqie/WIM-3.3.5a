-- imports
local WIM = WIM;
local _G = _G;
local math = math;
local StaticPopupDialogs = StaticPopupDialogs;

-- set WIM Namespace
setfenv(1, WIM);

local dialog = {};
utils.dialog = dialog;

local pendingConfirmData = nil;
local pendingCopyData = nil;

local function applyButtonFonts(btn)
    if (not btn) then return; end
    if (not btn._wimOrigFonts) then
        btn._wimOrigFonts = {
            normal = btn.GetNormalFontObject and btn:GetNormalFontObject() or nil,
            highlight = btn.GetHighlightFontObject and btn:GetHighlightFontObject() or nil,
            disabled = btn.GetDisabledFontObject and btn:GetDisabledFontObject() or nil,
        };
    end
    if (btn.SetNormalFontObject and _G.GameFontNormalSmall) then
        btn:SetNormalFontObject(_G.GameFontNormalSmall);
    end
    if (btn.SetHighlightFontObject and _G.GameFontHighlightSmall) then
        btn:SetHighlightFontObject(_G.GameFontHighlightSmall);
    end
    if (btn.SetDisabledFontObject and _G.GameFontDisableSmall) then
        btn:SetDisabledFontObject(_G.GameFontDisableSmall);
    end
    local fs = btn.GetFontString and btn:GetFontString();
    if (fs and fs.SetWordWrap) then
        fs:SetWordWrap(false);
    end
end

local function restoreButtonFonts(btn)
    if (not btn or not btn._wimOrigFonts) then return; end
    local orig = btn._wimOrigFonts;
    if (btn.SetNormalFontObject) then
        btn:SetNormalFontObject(orig.normal or _G.GameFontNormal);
    end
    if (btn.SetHighlightFontObject) then
        btn:SetHighlightFontObject(orig.highlight or _G.GameFontHighlight);
    end
    if (btn.SetDisabledFontObject) then
        btn:SetDisabledFontObject(orig.disabled or _G.GameFontDisable);
    end
    btn._wimOrigFonts = nil;
end

local function measureButtonWidth(btn, minW)
    local tw = 0;
    local fs = btn.GetFontString and btn:GetFontString();
    if (fs and fs.GetStringWidth) then
        tw = fs:GetStringWidth() or 0;
    end
    if (tw <= 0 and btn.GetTextWidth) then
        tw = btn:GetTextWidth() or 0;
    end
    return math.max(minW or 120, math.ceil(tw + 30));
end

local function stylePopupFrame(self)
    if (not self) then return; end
    local name = self.GetName and self:GetName();
    local textFS = self.text or (name and _G[name.."Text"]);
    local b1 = self.button1 or (name and _G[name.."Button1"]);
    local b2 = self.button2 or (name and _G[name.."Button2"]);
    local b3 = self.button3 or (name and _G[name.."Button3"]);
    local editBox = self.wideEditBox or self.editBox or self.EditBox
        or (name and (_G[name.."WideEditBox"] or _G[name.."EditBox"]));

    -- Apply crisp, proportionate fonts (restored in OnHide so shared Blizzard popups stay untouched)
    if (textFS and textFS.GetFont and textFS.SetFont) then
        if (not textFS._wimOrigFont) then
            local fPath, fSize, fFlags = textFS:GetFont();
            textFS._wimOrigFont = { fPath, fSize, fFlags };
            textFS._wimOrigSpacing = textFS.GetSpacing and textFS:GetSpacing() or 0;
        end
        local fPath, fSize, fFlags = textFS._wimOrigFont[1], textFS._wimOrigFont[2], textFS._wimOrigFont[3];
        if (fPath) then
            textFS:SetFont(fPath, math.min(fSize or 12, 12), fFlags or "");
        end
        if (textFS.SetSpacing) then
            textFS:SetSpacing(2);
        end
    end

    local shownButtons = {};
    local allButtons = { b1, b2, b3 };
    for i = 1, #allButtons do
        local b = allButtons[i];
        if (b and b:IsShown()) then
            applyButtonFonts(b);
            b:SetHeight(22);
            shownButtons[#shownButtons + 1] = b;
        end
    end

    local gap = 12;
    local totalBtnW = 0;
    if (#shownButtons == 2) then
        local w1 = measureButtonWidth(shownButtons[1], 124);
        local w2 = measureButtonWidth(shownButtons[2], 124);
        if (math.abs(w1 - w2) <= 44) then
            local commonW = math.max(w1, w2);
            w1, w2 = commonW, commonW;
        end
        shownButtons[1]:SetWidth(w1);
        shownButtons[2]:SetWidth(w2);
        totalBtnW = w1 + gap + w2;
    elseif (#shownButtons == 1) then
        local w1 = measureButtonWidth(shownButtons[1], 128);
        shownButtons[1]:SetWidth(w1);
        totalBtnW = w1;
    elseif (#shownButtons == 3) then
        for i = 1, 3 do
            local wi = measureButtonWidth(shownButtons[i], 104);
            shownButtons[i]:SetWidth(wi);
            totalBtnW = totalBtnW + wi + (i > 1 and gap or 0);
        end
    end

    local editW = (editBox and editBox:IsShown()) and ((editBox.GetWidth and editBox:GetWidth() or 320) + 48) or 0;
    local dlgW = math.max(360, totalBtnW + 52, editW);
    if (self.SetWidth) then
        self:SetWidth(dlgW);
    end

    if (textFS and textFS.SetWidth) then
        textFS:SetWidth(dlgW - 48);
    end

    -- Re-anchor buttons symmetrically centered along the bottom edge
    if (#shownButtons == 1) then
        shownButtons[1]:ClearAllPoints();
        shownButtons[1]:SetPoint("BOTTOM", self, "BOTTOM", 0, 16);
    elseif (#shownButtons >= 2) then
        shownButtons[1]:ClearAllPoints();
        shownButtons[1]:SetPoint("BOTTOMLEFT", self, "BOTTOM", -math.floor(totalBtnW / 2), 16);
        for i = 2, #shownButtons do
            shownButtons[i]:ClearAllPoints();
            shownButtons[i]:SetPoint("LEFT", shownButtons[i - 1], "RIGHT", gap, 0);
        end
    end

    local textH = 40;
    if (textFS) then
        textH = (textFS.GetStringHeight and textFS:GetStringHeight()) or (textFS.GetHeight and textFS:GetHeight()) or 40;
        if (textH <= 0) then textH = 40; end
    end
    local extraH = (editBox and editBox:IsShown()) and 38 or 0;
    if (self.SetHeight) then
        self:SetHeight(math.max(114, math.ceil(textH + extraH + 76)));
    end
end

local function restorePopupFrame(self)
    if (not self) then return; end
    local name = self.GetName and self:GetName();
    local textFS = self.text or (name and _G[name.."Text"]);
    if (textFS and textFS._wimOrigFont) then
        local orig = textFS._wimOrigFont;
        if (orig[1] and textFS.SetFont) then
            textFS:SetFont(orig[1], orig[2] or 12, orig[3] or "");
        end
        if (textFS.SetSpacing) then
            textFS:SetSpacing(textFS._wimOrigSpacing or 0);
        end
        textFS._wimOrigFont = nil;
        textFS._wimOrigSpacing = nil;
    end
    restoreButtonFonts(self.button1 or (name and _G[name.."Button1"]));
    restoreButtonFonts(self.button2 or (name and _G[name.."Button2"]));
    restoreButtonFonts(self.button3 or (name and _G[name.."Button3"]));
end

StaticPopupDialogs["WIM_GENERIC_CONFIRMATION"] = {
    text = "%s",
    button1 = _G.YES,
    button2 = _G.NO,
    OnShow = function(self)
        local data = self.data or pendingConfirmData;
        if (data) then
            self.data = data;
            local name = self.GetName and self:GetName();
            local b1 = self.button1 or (name and _G[name.."Button1"]);
            local b2 = self.button2 or (name and _G[name.."Button2"]);
            if (b1 and data.acceptText) then b1:SetText(data.acceptText); end
            if (b2 and data.cancelText) then b2:SetText(data.cancelText); end
        end
        stylePopupFrame(self);
    end,
    OnAccept = function(self)
        local data = self.data or pendingConfirmData;
        pendingConfirmData = nil;
        if (data and data.callback) then
            data.callback();
        end
    end,
    OnCancel = function()
        pendingConfirmData = nil;
    end,
    OnHide = function(self)
        restorePopupFrame(self);
        pendingConfirmData = nil;
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
};

StaticPopupDialogs["WIM_COPY_DIALOG"] = {
    text = "%s",
    button1 = _G.CLOSE,
    hasEditBox = 1,
    hasWideEditBox = 1,
    editBoxWidth = 350,
    OnShow = function(self)
        local data = self.data or pendingCopyData;
        if (data) then
            self.data = data;
        end
        local name = self:GetName();
        local _self = self;
        local editBox = self.wideEditBox or self.editBox or self.EditBox
            or (name and (_G[name.."WideEditBox"] or _G[name.."EditBox"]));
        if (editBox) then
            editBox:SetScript("OnKeyDown", function(_, key)
                if (key == "C" and _G.IsControlKeyDown()) then
                    utils.compat.After(0, function()
                        _self:Hide();
                    end);
                end
            end);
            editBox:SetScript("OnUpdate", function(eb)
                eb:HighlightText();
            end);
            editBox:SetText((data and data.value) or "");
            editBox:HighlightText();
            editBox:SetFocus();
        end
        stylePopupFrame(self);
    end,
    OnHide = function(self)
        local name = self:GetName();
        local editBox = self.wideEditBox or self.editBox or self.EditBox
            or (name and (_G[name.."WideEditBox"] or _G[name.."EditBox"]));
        if (editBox) then
            editBox:SetScript("OnKeyDown", nil);
            editBox:SetScript("OnUpdate", nil);
        end
        restorePopupFrame(self);
        pendingCopyData = nil;
    end,
    EditBoxOnTextChanged = function(self)
        local parent = self:GetParent();
        local data = (parent and parent.data) or pendingCopyData;
        local val = (data and data.value) or "";
        if (self:GetText() ~= val) then
            self:SetText(val);
            self:HighlightText();
        end
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide();
    end,
    EditBoxOnEnterPressed = function(self)
        self:GetParent():Hide();
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
};

function dialog.create(which, text_arg1, text_arg2, data)
    local d = _G.StaticPopup_Show(which, text_arg1, text_arg2);
    if (d) then
        if (data ~= nil) then
            d.data = data;
        end
        -- Re-apply after StaticPopup_Resize runs at the end of StaticPopup_Show
        if (which == "WIM_GENERIC_CONFIRMATION" or which == "WIM_COPY_DIALOG") then
            stylePopupFrame(d);
        end
    end
    return d;
end

function dialog.confirm(text, callback, acceptText, cancelText)
    local b1Text = acceptText or _G.YES;
    local b2Text = cancelText or _G.NO;
    pendingConfirmData = {
        text = text or "",
        acceptText = b1Text,
        cancelText = b2Text,
        callback = callback or function() end,
    };
    -- Update dialog metadata BEFORE StaticPopup_Show so Blizzard measures the real labels
    local info = StaticPopupDialogs["WIM_GENERIC_CONFIRMATION"];
    info.button1 = b1Text;
    info.button2 = b2Text;
    local d = _G.StaticPopup_Show("WIM_GENERIC_CONFIRMATION", text or "");
    if (d) then
        d.data = pendingConfirmData;
        -- Apply final clean font/button layout after StaticPopup_Resize completes
        stylePopupFrame(d);
    end
    return d;
end

function dialog.copy(value, text)
    local msg = text or L["Press Ctrl+C to copy to clipboard."];
    pendingCopyData = {
        value = value or "",
        text = msg,
    };
    local d = _G.StaticPopup_Show("WIM_COPY_DIALOG", msg);
    if (d) then
        d.data = pendingCopyData;
        stylePopupFrame(d);
    end
    return d;
end
