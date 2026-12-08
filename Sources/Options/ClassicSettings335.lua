-- WIM 3.3.5a Native Settings Framework
-- Implements the ModernSettings options/ui contract natively on WoW 3.3.5a
-- without Dragonflight Settings API, NineSliceUtil, or XML mixins.

local WIM = WIM;
local _G = _G;
local CreateFrame = CreateFrame;
local tostring = tostring;
local tonumber = tonumber;
local ipairs = ipairs;
local pairs = pairs;
local string = string;
local table = table;
local type = type;
local math = math;
local select = select;
local pcall = pcall;
local unpack = unpack;
local setmetatable = setmetatable;

local DDM = WIM.libs.DropDownMenu;

-- set namespace
setfenv(1, WIM);

options.categoryMap = options.categoryMap or {};
local CategoryMap = options.categoryMap;

options.creditsText = {
    "Pazza <Bronzebeard-US>\n\n",
    "Soodoqie - WoW 3.3.5a port, Modern Metal UI, W2W & ruRU (https://t.me/sodooqie)\n\nMysticalOS\nHumfras\nSylvaanar\n\nStewarta <Emerald Dream - EU>\n\nAvraelore <Moon Guard - US> - Modern skin & options\n\nAstaldo/RoadBlock <Bronzebeard - EU>\nZeke <Coilfang - US>\nMorphieus <Spinebreaker>\nNachonut <Bronzebeard - US>\n\nChiaki <Frostwolf - EU> - deDE\n"..
    "BlueNyx <bluenyx@gmail.com> - koKR\nStingerSoft <stingersoft@iti.lt> - ruRU\nJunxian <junxian1121@hotmail.com> - zhCN & zhTW\nWoopy <Woopy#1685 - NA> - esES & esMX\n\n\nAstrosloth and Zezerat are noobs! ;-p"
};

function options.DebugSetting(source, key, value)
    if ((debugLevel or 0) >= 2) then
        utils.debug.tPrint("SETTING ["..tostring(source).."] "..tostring(key).." = "..tostring(value));
    end
end

-- ---------------------------------------------------------------------------
-- Shared state & helpers
-- ---------------------------------------------------------------------------

local compat = utils.compat;
local pageBuilders = {};
local allSettings = {};
local extraRefreshers = {};
local allCategories = {};
local categoryById = {};
local nextCategoryId = 0;
local nextSettingId = 0;
local nextDropdownId = 0;

local mainFrame;
local activeCategory;
local activeSearch = "";

local TEMPLATE_HEIGHTS = {
    WIM3SettingsColorPanelTemplate  = 180,
    WIM3SettingsPreviewTemplate     = 96,
    WIM3SettingsFontBrowserTemplate = 310,
    WIM3SettingsFilterListTemplate  = 250,
    WIM3SettingsChannelListTemplate = 216,
    WIM3SettingsChatTypeListTemplate = 308,
    WIM3SettingsBugReportTemplate   = 112,
    WIM3SettingsCreditsTemplate     = 300,
    WIM3SettingsNoteTemplate        = 64,
    WIM3SettingsTabStripTemplate    = 36,
};

local ui = {};
options.ModernUI = ui;

function options.RegisterModernPage(builder)
    table.insert(pageBuilders, builder);
end

function options.RegisterModernRefresh(fn)
    table.insert(extraRefreshers, fn);
end

local function refreshVisiblePanel()
    if (mainFrame and mainFrame:IsShown() and mainFrame.RefreshCurrentView) then
        mainFrame:RefreshCurrentView();
    end
end

function options.NotifyModernSettings()
    for i = 1, #allSettings do
        local s = allSettings[i];
        if (s.NotifyUpdate) then
            s:NotifyUpdate();
        end
    end
    for i = 1, #extraRefreshers do
        extraRefreshers[i]();
    end
    refreshVisiblePanel();
end

-- ---------------------------------------------------------------------------
-- Shared plumbing for custom rows (mirrors ModernSettings.lua contract)
-- ---------------------------------------------------------------------------

options.FRAME_INSET = 8;

function options.SettingsListWidth()
    if (mainFrame and mainFrame.scroll) then
        local w = mainFrame.scroll:GetWidth() or 0;
        if (w > 100) then
            return w;
        end
    end
    return 600;
end

function options.AttachRowHolder(row, holder)
    local previous = row.wimHolder;
    if (previous and previous ~= holder and previous.wimRow == row) then
        previous:Hide();
        previous:ClearAllPoints();
        previous:SetParent(nil);
        previous.wimRow = nil;
    end
    row.wimHolder = holder;
    holder.wimRow = row;
    holder:SetParent(row);
    holder:ClearAllPoints();
    holder:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0);
    holder:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0);
    holder:Show();
end

function options.AddOptionsPlate(frame, previewTag)
    options.AddFramedBackdrop(frame);
    if (frame.backdrop and frame.backdrop.bg) then
        compat.SetColorTexture(frame.backdrop.bg, 0.04, 0.05, 0.07, 0.85);
    end
    if (previewTag and not frame.wimPlateTag) then
        frame.wimPlateTag = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
        frame.wimPlateTag:SetPoint("TOPLEFT", 10, -8);
        frame.wimPlateTag:SetText(_G.PREVIEW or L["Preview"]);
    end
    return false;
end

function options.RowTooltip(owner, title, body)
    if (db and db.showToolTips ~= true) then
        return;
    end
    local tip = _G.GameTooltip;
    if (not tip) then return; end
    tip:SetOwner(owner, "ANCHOR_RIGHT");
    if (title) then
        tip:SetText(title, 1, 0.82, 0, 1, false);
        if (body and body ~= "") then
            tip:AddLine(body, 1, 1, 1, true);
        end
    elseif (body and body ~= "") then
        tip:SetText(body, 1, 1, 1, 1, true);
    end
    tip:Show();
end

function options.HideRowTooltip()
    if (_G.GameTooltip) then
        _G.GameTooltip:Hide();
    end
end

function options.AddBorderedPanel(frame, fill)
    options.AddFramedBackdrop(frame);
    if (fill and frame.backdrop and frame.backdrop.bg) then
        compat.SetColorTexture(frame.backdrop.bg, 0.05, 0.06, 0.09, 0.90);
    end
    return false;
end

local scrollCounter = 0;
function options.MakeScrollPane(border, fallbackName, framed, extraTop)
    scrollCounter = scrollCounter + 1;
    local name = fallbackName or ("WIM3_ClassicOptScroll"..scrollCounter);
    local scroll = CreateFrame("ScrollFrame", name, border, "UIPanelScrollFrameTemplate");
    local pad = 8;
    local left = 6;
    local top = pad + (extraTop or 0);

    scroll.wimLeftInset = left;
    scroll:SetPoint("TOPLEFT", border, "TOPLEFT", left, -top);
    scroll:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -26, pad);
    scroll:EnableMouseWheel(true);
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local sb = _G[self:GetName().."ScrollBar"];
        if (sb) then
            local cur = sb:GetValue() or 0;
            local minV, maxV = sb:GetMinMaxValues();
            local nxt = cur - delta * 24;
            if (nxt < minV) then nxt = minV; end
            if (nxt > maxV) then nxt = maxV; end
            sb:SetValue(nxt);
        end
    end);

    local content = CreateFrame("Frame", nil, scroll);
    content:SetWidth(520);
    content:SetHeight(1);
    scroll:SetScrollChild(content);
    scroll:SetScript("OnSizeChanged", function(self, w)
        if (w and w > 0) then
            content:SetWidth(w);
        end
    end);
    return scroll, content;
end

function options.MakeListHolder(spec)
    spec = spec or {};
    local holder = CreateFrame("Frame");
    holder:Hide();
    local border = CreateFrame("Frame", nil, holder);
    if (spec.anchorBorder) then
        spec.anchorBorder(border, holder);
    else
        border:SetPoint("TOPLEFT", 16, -4);
        border:SetPoint("BOTTOMRIGHT", -16, 4);
    end
    local framed = false;
    if (spec.plate or spec.previewTag) then
        options.AddOptionsPlate(border, spec.previewTag);
    else
        framed = options.AddBorderedPanel(border, true);
    end
    holder.border = border;
    holder.framed = framed;
    if (not spec.noScroll) then
        holder.scroll, holder.content = options.MakeScrollPane(border, spec.scrollName, framed, spec.scrollTop);
    end
    options.RegisterModernRefresh(function()
        if (holder.RefreshList and holder:IsVisible()) then
            holder:RefreshList();
        end
    end);
    return holder;
end

function options.MakeRowStack(holder, rowHeight, frameType, build)
    local content = holder.content;
    local rows = {};
    local stack = { rows = rows };
    function stack.Row(index)
        local row = rows[index];
        if (row) then
            return row;
        end
        row = CreateFrame(frameType or "Frame", nil, content);
        row:SetHeight(rowHeight);
        row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight);
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0);
        build(row, index);
        rows[index] = row;
        return row;
    end
    function stack.Fit(count)
        local w = holder.scroll and holder.scroll:GetWidth() or 0;
        if (w and w > 0) then
            content:SetWidth(w);
        end
        content:SetHeight(math.max(1, count * rowHeight));
        for i = count + 1, #rows do
            rows[i]:Hide();
        end
    end
    return stack;
end

function options.HolderRowInit(getHolder)
    return function(row, data)
        local holder = getHolder(data);
        options.AttachRowHolder(row, holder);
        if (holder.RefreshList) then
            holder:RefreshList();
        end
    end;
end

function options.WrappedHeight(fontString, width)
    if (not fontString) then return 16; end
    local w = (width and width > 40) and width or 460;
    fontString:SetWidth(w);
    local height = fontString:GetStringHeight() or 16;
    fontString:SetWidth(0);
    return height;
end

function options.SkinListRow(button, text)
    local hl = button:CreateTexture(nil, "HIGHLIGHT");
    compat.SetColorTexture(hl, 1, 1, 1, 0.08);
    hl:SetAllPoints();
    button:SetHighlightTexture(hl);

    local selected = button:CreateTexture(nil, "ARTWORK");
    compat.SetColorTexture(selected, 0.90, 0.72, 0.18, 0.22);
    selected:SetAllPoints();
    selected:Hide();

    local restColor = text and { text:GetTextColor() } or { 1, 0.82, 0 };
    button.LockHighlight = function()
        selected:Show();
        if (text) then
            text:SetTextColor(1, 1, 1);
        end
    end;
    button.UnlockHighlight = function()
        selected:Hide();
        if (text) then
            text:SetTextColor(restColor[1], restColor[2], restColor[3]);
        end
    end;
end

function options.StyleStepper(button, direction)
    local file = "Interface\\AddOns\\"..addonTocName.."\\Sources\\Options\\Textures\\"..direction;
    button:SetNormalTexture(file);
    button:SetHighlightTexture(file, "ADD");
end

-- ---------------------------------------------------------------------------
-- Proxy Settings & Initializer Data Model
-- ---------------------------------------------------------------------------

local function resolveTree(dbTree)
    if (type(dbTree) == "function") then
        return dbTree();
    end
    return dbTree;
end

local SettingProto = {};
SettingProto.__index = SettingProto;

function SettingProto:GetVariable()
    return self._variable;
end

function SettingProto:GetValue()
    return self._get();
end

function SettingProto:SetValue(value)
    self._set(value);
    self:NotifyUpdate();
end

function SettingProto:SetValueToDefault()
    self._set(self._default);
    self:NotifyUpdate();
end

function SettingProto:RegisterCallback(fn)
    self._callbacks = self._callbacks or {};
    table.insert(self._callbacks, fn);
end

function SettingProto:NotifyUpdate()
    if (self._callbacks) then
        local val = self._get();
        for i = 1, #self._callbacks do
            self._callbacks[i](self, val);
        end
    end
end

local function createProxySetting(category, name, defaultVal, getFunc, setFunc)
    nextSettingId = nextSettingId + 1;
    local setting = setmetatable({
        _variable = "WIM335_SETTING_"..nextSettingId,
        _name = name,
        _default = defaultVal,
        _get = getFunc,
        _set = setFunc,
        _category = category,
    }, SettingProto);
    table.insert(allSettings, setting);
    if (category and category._hiddenSettings) then
        table.insert(category._hiddenSettings, setting);
    end
    return setting;
end

local InitProto = {};
InitProto.__index = InitProto;

function InitProto:AddShownPredicate(fn)
    if (type(fn) == "function") then
        self._shownPreds = self._shownPreds or {};
        table.insert(self._shownPreds, fn);
    end
end

function InitProto:AddModifyPredicate(fn)
    if (type(fn) == "function") then
        self._modifyPreds = self._modifyPreds or {};
        table.insert(self._modifyPreds, fn);
    end
end

function InitProto:Indent()
    self._indented = true;
end

local function utf8Lower(s)
    if (type(s) ~= "string") then return ""; end
    -- ASCII A-Z only (avoid C-locale string.lower corrupting UTF-8 lead bytes on ruRU Windows)
    s = string.gsub(s, "([A-Z])", function(ch)
        return string.char(string.byte(ch) + 32);
    end);
    -- Lowercase UTF-8 Cyrillic uppercase (U+0401, U+0410..U+042F) for ruRU search
    s = string.gsub(s, "\208([\129\144-\175])", function(b)
        local c = string.byte(b);
        if (c == 129) then
            return "\209\145";
        elseif (c <= 159) then
            return "\208"..string.char(c + 32);
        else
            return "\209"..string.char(c - 32);
        end
    end);
    return s;
end

function InitProto:AddSearchTags(...)
    self._tags = self._tags or {};
    for i = 1, select("#", ...) do
        local tag = select(i, ...);
        if (type(tag) == "string" and tag ~= "") then
            table.insert(self._tags, utf8Lower(tag));
        end
    end
end

function InitProto:ShouldShow(inSearch)
    if (not self._shownPreds) then
        return true;
    end
    for i = 1, #self._shownPreds do
        if (not self._shownPreds[i](inSearch)) then
            return false;
        end
    end
    return true;
end

function InitProto:CanModify()
    if (not self._modifyPreds) then
        return true;
    end
    for i = 1, #self._modifyPreds do
        if (not self._modifyPreds[i]()) then
            return false;
        end
    end
    return true;
end

function InitProto:MatchesSearch(queryLower)
    if (self.kind == "header" or self.kind == "expandable") then
        return false;
    end
    if (self.name and string.find(utf8Lower(self.name), queryLower, 1, true)) then
        return true;
    end
    if (self.tooltip and string.find(utf8Lower(self.tooltip), queryLower, 1, true)) then
        return true;
    end
    if (self._tags) then
        for i = 1, #self._tags do
            if (string.find(self._tags[i], queryLower, 1, true)) then
                return true;
            end
        end
    end
    return false;
end

function InitProto:ResetToDefault()
    if (self.resetFunc) then
        self.resetFunc();
    elseif (self.setting) then
        self.setting:SetValueToDefault();
    end
end

local function newInit(spec)
    return setmetatable(spec, InitProto);
end

-- ---------------------------------------------------------------------------
-- Category & Layout Model
-- ---------------------------------------------------------------------------

local LayoutProto = {};
LayoutProto.__index = LayoutProto;

function LayoutProto:AddInitializer(init)
    init._category = self._category;
    table.insert(self.initializers, init);
    return init;
end

function LayoutProto:GetInitializers()
    return self.initializers;
end

local CategoryProto = {};
CategoryProto.__index = CategoryProto;

function CategoryProto:GetID()
    return self._id;
end

function CategoryProto:GetLayout()
    return self._layout;
end

function CategoryProto:GetParentCategory()
    return self._parent;
end

function CategoryProto:SetCategoryTutorialInfo(text)
    self._tutorial = text;
end

local function createCategory(parentCategory, name, description)
    nextCategoryId = nextCategoryId + 1;
    local cat = setmetatable({
        _id = nextCategoryId,
        _name = name,
        _description = description,
        _parent = parentCategory,
        _children = {},
        _hiddenSettings = {},
        _expanded = true,
    }, CategoryProto);
    local layout = setmetatable({
        _category = cat,
        initializers = {},
    }, LayoutProto);
    cat._layout = layout;
    if (parentCategory and parentCategory._children) then
        table.insert(parentCategory._children, cat);
    end
    table.insert(allCategories, cat);
    categoryById[cat._id] = cat;
    return cat, layout;
end

-- ---------------------------------------------------------------------------
-- Public `ui.*` Builder API (Full ModernOptions.lua Parity)
-- ---------------------------------------------------------------------------

function ui.Subcategory(parentCategory, name, description)
    return createCategory(parentCategory, name, description);
end

function ui.Header(layout, name, tooltip)
    local init = newInit({
        kind = "header",
        name = name,
        tooltip = tooltip,
    });
    layout:AddInitializer(init);
    return { init = init };
end

function ui.Button(layout, name, buttonText, onClick, tooltip, enabledPredicate, shownPredicate)
    local init = newInit({
        kind = "button",
        name = name,
        buttonText = buttonText or name,
        onClick = onClick,
        tooltip = tooltip,
    });
    if (enabledPredicate) then init:AddModifyPredicate(enabledPredicate); end
    if (shownPredicate) then init:AddShownPredicate(shownPredicate); end
    layout:AddInitializer(init);
    return { init = init };
end

function ui.Checkbox(category, name, default, dbTree, varName, tooltip, valChanged)
    local setting = createProxySetting(category, name, default and true or false,
        function()
            local tree = resolveTree(dbTree);
            return tree and tree[varName] and true or false;
        end,
        function(value)
            value = value and true or false;
            local tree = resolveTree(dbTree);
            if (tree) then tree[varName] = value; end
            options.DebugSetting("335a", varName, value);
            if (valChanged) then valChanged(value); end
        end);
    local init = newInit({
        kind = "checkbox",
        name = name,
        tooltip = tooltip,
        setting = setting,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.CustomCheckbox(category, name, default, getFunc, setFunc, tooltip)
    local setting = createProxySetting(category, name, default and true or false,
        function() return getFunc() and true or false; end,
        function(value)
            value = value and true or false;
            setFunc(value);
            options.DebugSetting("335a", name, value);
        end);
    local init = newInit({
        kind = "checkbox",
        name = name,
        tooltip = tooltip,
        setting = setting,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.HiddenSetting(category, name, default, getFunc, setFunc)
    return createProxySetting(category, name, default and true or false,
        function() return getFunc() and true or false; end,
        function(value)
            setFunc(value and true or false);
        end);
end

function ui.Slider(category, name, default, minValue, maxValue, step, dbTree, varName, tooltip, valChanged, label)
    local setting = createProxySetting(category, name, default,
        function()
            local tree = resolveTree(dbTree);
            local v = tree and tree[varName];
            if (v == nil) then return default; end
            return v;
        end,
        function(value)
            local tree = resolveTree(dbTree);
            if (tree) then tree[varName] = value; end
            options.DebugSetting("335a", varName, value);
            if (valChanged) then valChanged(value); end
        end);
    local init = newInit({
        kind = "slider",
        name = name,
        tooltip = tooltip,
        setting = setting,
        minValue = minValue or 0,
        maxValue = maxValue or 100,
        step = step or 1,
        formatter = label or function(v) return tostring(v); end,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.SliderRow(category, name, tooltip, dbTree, enableKey, default, sliderName, sliderTooltip, sliderDbTree, sliderKey, sliderDefault, minVal, maxVal, onChange)
    local useSlider = createProxySetting(category, name, default and true or false,
        function()
            local tree = resolveTree(dbTree);
            return tree and tree[enableKey] and true or false;
        end,
        function(value)
            value = value and true or false;
            local tree = resolveTree(dbTree);
            if (tree) then tree[enableKey] = value; end
            options.DebugSetting("335a", enableKey, value);
            if (onChange) then onChange(value); end
        end);
    local sliderValue = createProxySetting(category, sliderName, sliderDefault,
        function()
            local tree = resolveTree(sliderDbTree);
            local v = tree and tree[sliderKey];
            if (v == nil) then return sliderDefault; end
            return v;
        end,
        function(value)
            local tree = resolveTree(sliderDbTree);
            if (tree) then tree[sliderKey] = value; end
            options.DebugSetting("335a", sliderKey, value);
            if (onChange) then onChange(value); end
        end);
    local init = newInit({
        kind = "sliderRow",
        name = name,
        tooltip = tooltip,
        setting = useSlider,
        sliderSetting = sliderValue,
        sliderName = sliderName,
        sliderTooltip = sliderTooltip,
        minValue = minVal or 0,
        maxValue = maxVal or 100,
        step = 1,
        formatter = function(v) return tostring(math.floor(v + 0.5)).."%"; end,
        resetFunc = function()
            useSlider:SetValueToDefault();
            sliderValue:SetValueToDefault();
        end,
    });
    category:GetLayout():AddInitializer(init);
    return { useSlider = useSlider, sliderValue = sliderValue, setting = useSlider, init = init };
end

function ui.Dropdown(category, name, default, items, dbTree, varName, tooltip, valChanged)
    local setting = createProxySetting(category, name, default,
        function()
            local tree = resolveTree(dbTree);
            local v = tree and tree[varName];
            if (v == nil) then return default; end
            return v;
        end,
        function(value)
            local tree = resolveTree(dbTree);
            if (tree) then tree[varName] = value; end
            options.DebugSetting("335a", varName, value);
            if (valChanged) then valChanged(value); end
        end);
    local init = newInit({
        kind = "dropdown",
        name = name,
        tooltip = tooltip,
        setting = setting,
        items = items,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.CustomDropdown(category, name, default, items, getFunc, setFunc, tooltip)
    local setting = createProxySetting(category, name, default,
        function() return getFunc(); end,
        function(value)
            setFunc(value);
            options.DebugSetting("335a", name, value);
        end);
    local init = newInit({
        kind = "dropdown",
        name = name,
        tooltip = tooltip,
        setting = setting,
        items = items,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.MultiDropdown(category, name, items, dbTree, varName, tooltip, noneText, valChanged, defaultFields)
    local function fieldTable()
        local tree = resolveTree(dbTree);
        local fields = tree[varName];
        if (type(fields) ~= "table") then
            fields = {};
            tree[varName] = fields;
        end
        return fields;
    end
    local function resetFields()
        local fields = fieldTable();
        local defs = defaultFields or {};
        for i = 1, #items do
            local key = items[i].key;
            fields[key] = defs[key] and true or nil;
        end
        if (valChanged) then valChanged(); end
    end
    local setting = createProxySetting(category, name, defaultFields or {},
        function() return fieldTable(); end,
        function() resetFields(); end);
    local init = newInit({
        kind = "multiDropdown",
        name = name,
        tooltip = tooltip,
        setting = setting,
        items = items,
        noneText = noneText or L["None"],
        fieldTable = fieldTable,
        valChanged = valChanged,
        resetFunc = resetFields,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.SoundDropdown(category, name, default, items, dbTree, varName, tooltip, previewFunc)
    local setting = createProxySetting(category, name, default or "",
        function()
            local tree = resolveTree(dbTree);
            local v = tree and tree[varName];
            if (v == nil) then return default or ""; end
            return v;
        end,
        function(value)
            local tree = resolveTree(dbTree);
            if (tree) then tree[varName] = value; end
            options.DebugSetting("335a", varName, value);
        end);
    local init = newInit({
        kind = "soundDropdown",
        name = name,
        tooltip = tooltip,
        setting = setting,
        items = items,
        previewFunc = previewFunc,
    });
    category:GetLayout():AddInitializer(init);
    return { setting = setting, init = init };
end

function ui.SoundRow(category, name, tooltip, dbTree, flagKey, flagDefault, soundKey, soundDefault, items, previewFunc)
    local flagSetting = createProxySetting(category, name, flagDefault and true or false,
        function()
            local tree = resolveTree(dbTree);
            return tree and tree[flagKey] and true or false;
        end,
        function(value)
            value = value and true or false;
            local tree = resolveTree(dbTree);
            if (tree) then tree[flagKey] = value; end
            options.DebugSetting("335a", flagKey, value);
        end);
    local soundSetting = createProxySetting(category, name, soundDefault or "",
        function()
            local tree = resolveTree(dbTree);
            local v = tree and tree[soundKey];
            if (v == nil) then return soundDefault or ""; end
            return v;
        end,
        function(value)
            local tree = resolveTree(dbTree);
            if (tree) then tree[soundKey] = value; end
            options.DebugSetting("335a", soundKey, value);
        end);
    local init = newInit({
        kind = "soundRow",
        name = name,
        tooltip = tooltip,
        setting = flagSetting,
        soundSetting = soundSetting,
        items = items,
        previewFunc = previewFunc,
        resetFunc = function()
            flagSetting:SetValueToDefault();
            soundSetting:SetValueToDefault();
        end,
    });
    init:AddSearchTags(name, L["Sound"]);
    category:GetLayout():AddInitializer(init);
    return { setting = flagSetting, soundSetting = soundSetting, init = init };
end

function ui.Expandable(layout, name, tooltip, nested, homeCategory)
    local init = newInit({
        kind = "expandable",
        name = name,
        tooltip = tooltip,
        expanded = false,
        nested = nested and true or nil,
    });
    layout:AddInitializer(init);
    local section = {};
    section.IsExpanded = function(inSearch)
        if (inSearch) then return true; end
        return init.expanded and true or false;
    end;
    section.SetExpanded = function(exp)
        init.expanded = exp and true or false;
    end;
    section.Add = function(control)
        local target = control and (control.init or control);
        if (target and target.AddShownPredicate) then
            target:AddShownPredicate(section.IsExpanded);
        end
        return control;
    end;
    return section;
end

function ui.Custom(layout, template, data)
    data = data or {};
    local init = newInit({
        kind = "custom",
        template = template,
        data = data,
        resetFunc = data.resetDefaults,
    });
    if (data.searchTags) then
        init:AddSearchTags(unpack(data.searchTags));
    end
    layout:AddInitializer(init);
    return init;
end

function ui.DependsOn(child, parent, predicate)
    if (not child or not child.init) then return; end
    child.init:Indent();
    child.init:AddModifyPredicate(predicate or function()
        return parent and parent.setting and parent.setting:GetValue() == true;
    end);
    if (parent and parent.setting and parent.setting.RegisterCallback) then
        parent.setting:RegisterCallback(function()
            refreshVisiblePanel();
        end);
    end
end

function ui.Tags(control, ...)
    if (control and control.init and control.init.AddSearchTags) then
        control.init:AddSearchTags(...);
    end
    return control;
end

-- ---------------------------------------------------------------------------
-- Root Page Extras (Bug Report & Credits Holders)
-- ---------------------------------------------------------------------------

local bugReportHolder;
local function fitButton(btn, minW, height)
    if (not btn) then return; end
    if (btn.SetNormalFontObject and _G.GameFontNormalSmall) then
        btn:SetNormalFontObject(_G.GameFontNormalSmall);
    end
    if (btn.SetHighlightFontObject and _G.GameFontHighlightSmall) then
        btn:SetHighlightFontObject(_G.GameFontHighlightSmall);
    end
    if (btn.SetDisabledFontObject and _G.GameFontDisableSmall) then
        btn:SetDisabledFontObject(_G.GameFontDisableSmall);
    end
    local tw = 0;
    local fs = btn.GetFontString and btn:GetFontString();
    if (fs and fs.GetStringWidth) then
        tw = fs:GetStringWidth() or 0;
    end
    if (tw <= 0 and btn.GetTextWidth) then
        tw = btn:GetTextWidth() or 0;
    end
    btn:SetSize(math.max(minW or 100, math.ceil(tw + 28)), height or 24);
end

-- Retail-style dark chamfered action button built from dropdown_textholder.tga
local function createModernButton(parent, text, minW, height)
    local btn = CreateFrame("Button", nil, parent);
    local tex = "Interface\\AddOns\\"..addonTocName.."\\Skins\\Modern\\dropdown_textholder.tga";
    local l = btn:CreateTexture(nil, "BACKGROUND");
    l:SetTexture(tex); l:SetTexCoord(10/128, 26/128, 12/128, 66/128);
    l:SetSize(10, height or 24); l:SetPoint("LEFT", btn, "LEFT", 0, 0);
    local r = btn:CreateTexture(nil, "BACKGROUND");
    r:SetTexture(tex); r:SetTexCoord(82/128, 98/128, 12/128, 66/128);
    r:SetSize(10, height or 24); r:SetPoint("RIGHT", btn, "RIGHT", 0, 0);
    local m = btn:CreateTexture(nil, "BACKGROUND");
    m:SetTexture(tex); m:SetTexCoord(26/128, 82/128, 12/128, 66/128);
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0);

    local hl = btn:CreateTexture(nil, "HIGHLIGHT");
    compat.SetColorTexture(hl, 1.0, 0.84, 0.30, 0.14);
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2);
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2);
    btn:SetHighlightTexture(hl, "BLEND");

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0);
    if (btn.SetFontString) then btn:SetFontString(fs); end
    btn:SetText(text or "");
    fitButton(btn, minW or 100, height or 24);
    btn:HookScript("OnMouseDown", function(self)
        if (self.IsEnabled and not self:IsEnabled()) then return; end
        fs:SetPoint("CENTER", self, "CENTER", 1, -1);
    end);
    btn:HookScript("OnMouseUp", function(self)
        fs:SetPoint("CENTER", self, "CENTER", 0, 0);
    end);
    return btn;
end

-- Retail-style crisp 18x18 dark recessed checkbox with warm-gold check & hover edge
local function createModernCheckbox(parent)
    local cb = CreateFrame("CheckButton", nil, parent);
    cb:SetSize(18, 18);

    local bg = cb:CreateTexture(nil, "BACKGROUND");
    compat.SetColorTexture(bg, 0.035, 0.042, 0.06, 0.96);
    bg:SetAllPoints(cb);

    local function edge()
        local e = cb:CreateTexture(nil, "BORDER");
        compat.SetColorTexture(e, 0.42, 0.40, 0.34, 0.90);
        return e;
    end
    local et, eb, el, er = edge(), edge(), edge(), edge();
    et:SetPoint("TOPLEFT"); et:SetPoint("TOPRIGHT"); et:SetHeight(1);
    eb:SetPoint("BOTTOMLEFT"); eb:SetPoint("BOTTOMRIGHT"); eb:SetHeight(1);
    el:SetPoint("TOPLEFT", 0, -1); el:SetPoint("BOTTOMLEFT", 0, 1); el:SetWidth(1);
    er:SetPoint("TOPRIGHT", 0, -1); er:SetPoint("BOTTOMRIGHT", 0, 1); er:SetWidth(1);
    local edges = { et, eb, el, er };

    local hl = cb:CreateTexture(nil, "HIGHLIGHT");
    compat.SetColorTexture(hl, 1.0, 0.85, 0.30, 0.14);
    hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1);
    cb:SetHighlightTexture(hl, "BLEND");

    local chk = cb:CreateTexture(nil, "OVERLAY");
    chk:SetTexture("Interface\\Buttons\\UI-CheckBox-Check");
    chk:SetPoint("CENTER", cb, "CENTER", 1, 1);
    chk:SetSize(22, 22);
    chk:SetVertexColor(1.0, 0.85, 0.25, 1.0);
    if (cb.SetCheckedTexture) then
        cb:SetCheckedTexture(chk);
    end

    cb:HookScript("OnEnter", function()
        for i = 1, 4 do compat.SetColorTexture(edges[i], 0.88, 0.74, 0.30, 0.98); end
    end);
    cb:HookScript("OnLeave", function()
        for i = 1, 4 do compat.SetColorTexture(edges[i], 0.42, 0.40, 0.34, 0.90); end
    end);
    return cb;
end

-- Retail-style slim recessed dark slider with warm-gold fill bar & circular gold thumb
local function createModernSlider(parent, width, minVal, maxVal, step)
    local slider = CreateFrame("Slider", nil, parent);
    slider:SetOrientation("HORIZONTAL");
    slider:SetSize(width or 175, 16);
    slider:SetMinMaxValues(minVal, maxVal);
    slider:SetValueStep(step or 1);

    local track = slider:CreateTexture(nil, "BACKGROUND");
    compat.SetColorTexture(track, 0.03, 0.038, 0.055, 0.95);
    track:SetHeight(6);
    track:SetPoint("LEFT", slider, "LEFT", 0, 0);
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0);

    local borderTop = slider:CreateTexture(nil, "BORDER");
    compat.SetColorTexture(borderTop, 0.34, 0.36, 0.42, 0.85);
    borderTop:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0);
    borderTop:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, 0);
    borderTop:SetHeight(1);

    local borderBot = slider:CreateTexture(nil, "BORDER");
    compat.SetColorTexture(borderBot, 0.34, 0.36, 0.42, 0.85);
    borderBot:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0);
    borderBot:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 0, 0);
    borderBot:SetHeight(1);

    local fill = slider:CreateTexture(nil, "ARTWORK");
    compat.SetColorTexture(fill, 0.82, 0.66, 0.22, 0.90);
    fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1);
    fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1);
    fill:SetWidth(1);
    slider._wimFill = fill;

    local thumb = slider:CreateTexture(nil, "OVERLAY");
    thumb:SetTexture("Interface\\AddOns\\"..addonTocName.."\\Sources\\Options\\Textures\\blipClear");
    thumb:SetSize(13, 13);
    thumb:SetVertexColor(0.95, 0.80, 0.34, 1.0);
    slider:SetThumbTexture(thumb);

    slider._updateFill = function(self, val)
        local lo, hi = self:GetMinMaxValues();
        local span = (hi or 1) - (lo or 0);
        local pct = (span > 0) and math.min(1, math.max(0, ((val or lo or 0) - (lo or 0)) / span)) or 0;
        local w = math.max(1, math.floor(((self:GetWidth() or width or 175) - 2) * pct));
        fill:SetWidth(w);
    end;
    return slider;
end

local function ensureBugReportHolder()
    if (not bugReportHolder) then
        local holder = CreateFrame("Frame");
        holder:Hide();
        local panel = CreateFrame("Frame", nil, holder);
        panel:SetPoint("TOPLEFT", 16, -2);
        panel:SetPoint("BOTTOMRIGHT", -16, 2);
        options.AddBorderedPanel(panel, true);

        local icon = panel:CreateTexture(nil, "ARTWORK");
        icon:SetSize(32, 32);
        icon:SetPoint("TOPLEFT", 14, -14);
        icon:SetTexture("Interface\\AddOns\\"..addonTocName.."\\Skins\\Default\\minimap");

        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
        title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2);
        title:SetText(L["WIM 3.20.1 - WoW 3.3.5a Port"]);

        local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5);
        body:SetPoint("RIGHT", panel, "RIGHT", -14, 0);
        body:SetJustifyH("LEFT");
        body:SetText(L["Adapted for WoW 3.3.5a (WotLK) by Soodoqie: Modern & Compact UI, W2W typing indicator, Enter focus routing, ElvUI compatibility, and ruRU localization. Click any button below to copy the link (Ctrl+C)."]);

        local bugBtn = createModernButton(panel, L["Report Bug (GitHub)"], 148, 24);
        bugBtn:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 12);
        bugBtn:SetScript("OnClick", function()
            compat.PlaySound(856);
            if (ReportBug) then ReportBug(); end
        end);

        local tgBtn = createModernButton(panel, L["Telegram (@sodooqie)"], 148, 24);
        tgBtn:SetPoint("LEFT", bugBtn, "RIGHT", 8, 0);
        tgBtn:SetScript("OnClick", function()
            compat.PlaySound(856);
            if (OpenTelegramLink) then OpenTelegramLink(); end
        end);

        local repoBtn = createModernButton(panel, L["GitHub Releases"], 128, 24);
        repoBtn:SetPoint("LEFT", tgBtn, "RIGHT", 8, 0);
        repoBtn:SetScript("OnClick", function()
            compat.PlaySound(856);
            if (OpenGitHubRepo) then OpenGitHubRepo(); end
        end);

        holder.wimTitle = title;
        holder.wimBody = body;
        holder.wimBugBtn = bugBtn;
        holder.wimTgBtn = tgBtn;
        holder.wimRepoBtn = repoBtn;
        bugReportHolder = holder;
    end
    return bugReportHolder;
end

local function bugReportRowInit(row)
    options.AttachRowHolder(row, ensureBugReportHolder());
end

local function bugReportExtent()
    local holder = ensureBugReportHolder();
    local bodyH = options.WrappedHeight(holder.wimBody, options.SettingsListWidth() - 108);
    return math.max(126, math.ceil(26 + (holder.wimTitle:GetStringHeight() or 16) + bodyH + 50));
end

local creditsHolder;
local function ensureCreditsHolder()
    if (not creditsHolder) then
        local holder = CreateFrame("Frame");
        holder:Hide();
        local ct = options.creditsText or {};

        local created = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal");
        created:SetPoint("TOPLEFT", 16, -6);
        created:SetText(L["Created By:"]);

        local createdText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
        createdText:SetPoint("TOPLEFT", created, "BOTTOMLEFT", 0, -4);
        createdText:SetPoint("RIGHT", holder, "RIGHT", -16, 0);
        createdText:SetJustifyH("LEFT");
        createdText:SetText(ct[1] or "");

        local thanks = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal");
        thanks:SetPoint("TOPLEFT", createdText, "BOTTOMLEFT", 0, -8);
        thanks:SetText(L["Special Thanks:"]);

        local thanksText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
        thanksText:SetPoint("TOPLEFT", thanks, "BOTTOMLEFT", 0, -4);
        thanksText:SetPoint("RIGHT", holder, "RIGHT", -16, 0);
        thanksText:SetJustifyH("LEFT");
        thanksText:SetText(ct[2] or "");

        holder.wimCreated = created;
        holder.wimCreatedText = createdText;
        holder.wimThanks = thanks;
        holder.wimThanksText = thanksText;
        creditsHolder = holder;
    end
    return creditsHolder;
end

local function creditsRowInit(row)
    options.AttachRowHolder(row, ensureCreditsHolder());
end

local function creditsExtent()
    local holder = ensureCreditsHolder();
    local w = options.SettingsListWidth() - 40;
    local h = 12 + (holder.wimCreated:GetStringHeight() or 14)
        + options.WrappedHeight(holder.wimCreatedText, w) + 12
        + (holder.wimThanks:GetStringHeight() or 14)
        + options.WrappedHeight(holder.wimThanksText, w) + 24;
    return math.max(180, math.ceil(h));
end

-- ---------------------------------------------------------------------------
-- Row Widget Builders (Rendered inside the right-hand ScrollFrame)
-- ---------------------------------------------------------------------------

local function attachRowTooltip(region, title, tooltip)
    if (not tooltip or tooltip == "") then return; end
    region:SetScript("OnEnter", function(self)
        options.RowTooltip(self, title, tooltip);
    end);
    region:SetScript("OnLeave", options.HideRowTooltip);
end

local function resolveItems(items)
    if (type(items) == "function") then
        return items() or {};
    end
    return items or {};
end

local function findItemLabel(list, value)
    for i = 1, #list do
        if (list[i].value == value) then
            return list[i].text;
        end
    end
    return tostring(value or "");
end

local function utf8Truncate(str, maxChars)
    if (type(str) ~= "string" or str == "" or not maxChars or maxChars < 4) then
        return str or "";
    end
    local len = #str;
    local i = 1;
    local chars = 0;
    local cutEnd = 0;
    local keepChars = maxChars - 3;
    while (i <= len) do
        local b = string.byte(str, i);
        local step = 1;
        if (b >= 240) then
            step = 4;
        elseif (b >= 224) then
            step = 3;
        elseif (b >= 192) then
            step = 2;
        end
        local nextI = i + step;
        if (nextI - 1 > len) then
            break;
        end
        chars = chars + 1;
        if (chars <= keepChars) then
            cutEnd = nextI - 1;
        end
        if (chars > maxChars) then
            local prefix = string.sub(str, 1, cutEnd);
            prefix = string.gsub(prefix, "[%s,]+$", "");
            return prefix.."...";
        end
        i = nextI;
    end
    return str;
end

-- ---------------------------------------------------------------------------
-- Native Modern Dark Dropdown (dropdown_textholder + dropdown_arrow + dropdown_menu_bg)
-- ---------------------------------------------------------------------------
local closeModernDropdown;
local createDropdownWidget;
do
    local MODERN_TEX = "Interface\\AddOns\\"..addonTocName.."\\Skins\\Modern\\";
    local TEX_HOLDER = MODERN_TEX.."dropdown_textholder.tga";
    local TEX_MENU_BG = MODERN_TEX.."dropdown_menu_bg.tga";
    local TEX_ARROW_NORMAL = MODERN_TEX.."dropdown_arrow.tga";
    local TEX_ARROW_HOVER = MODERN_TEX.."dropdown_arrow_hover.tga";
    local TEX_ARROW_PRESSED = MODERN_TEX.."dropdown_arrow_pressed.tga";
    local TEX_ARROW_OPEN = MODERN_TEX.."dropdown_arrow_open.tga";
    local TEX_ARROW_DISABLED = MODERN_TEX.."dropdown_arrow_disabled.tga";
    local TEX_CHECK = "Interface\\Buttons\\UI-CheckBox-Check";

    local MAX_VISIBLE_ROWS = 14;
    local MENU_ROW_HEIGHT = 22;
    local MENU_PAD_X = 8;
    local MENU_PAD_Y = 8;

    local menuFrame;
    local catcherFrame;
    local activeAnchor;

    local function updateArrowVisual(dd)
        if (not dd or not dd._arrow) then return; end
        local isOpen = (menuFrame and menuFrame:IsShown() and activeAnchor == dd);
        if (dd._disabled) then
            dd._arrow:SetTexture(TEX_ARROW_DISABLED);
        elseif (dd._pressed) then
            dd._arrow:SetTexture(TEX_ARROW_PRESSED);
        elseif (isOpen) then
            dd._arrow:SetTexture(TEX_ARROW_OPEN);
        elseif (dd._hovered) then
            dd._arrow:SetTexture(TEX_ARROW_HOVER);
        else
            dd._arrow:SetTexture(TEX_ARROW_NORMAL);
        end
    end

    local function buildNineSliceMenuBg(host)
        local plate = CreateFrame("Frame", nil, host);
        plate:SetFrameLevel(host:GetFrameLevel());
        plate:SetPoint("TOPLEFT", host, "TOPLEFT", -6, 6);
        plate:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 6, -6);

        local ART = 136 / 256;
        local MARGIN = 44 / 256;
        local drawn = 20;
        local function piece(l, r, t, b)
            local tex = plate:CreateTexture(nil, "BACKGROUND");
            tex:SetTexture(TEX_MENU_BG);
            tex:SetTexCoord(l, r, t, b);
            tex:SetAlpha(0.97);
            return tex;
        end
        local tl = piece(0, MARGIN, 0, MARGIN);
        tl:SetSize(drawn, drawn); tl:SetPoint("TOPLEFT");
        local tr = piece(ART - MARGIN, ART, 0, MARGIN);
        tr:SetSize(drawn, drawn); tr:SetPoint("TOPRIGHT");
        local bl = piece(0, MARGIN, ART - MARGIN, ART);
        bl:SetSize(drawn, drawn); bl:SetPoint("BOTTOMLEFT");
        local br = piece(ART - MARGIN, ART, ART - MARGIN, ART);
        br:SetSize(drawn, drawn); br:SetPoint("BOTTOMRIGHT");
        local top = piece(MARGIN, ART - MARGIN, 0, MARGIN);
        top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT");
        local bottom = piece(MARGIN, ART - MARGIN, ART - MARGIN, ART);
        bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT");
        local left = piece(0, MARGIN, MARGIN, ART - MARGIN);
        left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT");
        local right = piece(ART - MARGIN, ART, MARGIN, ART - MARGIN);
        right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT");
        local center = piece(MARGIN, ART - MARGIN, MARGIN, ART - MARGIN);
        center:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); center:SetPoint("BOTTOMRIGHT", br, "TOPLEFT");
        return plate;
    end

    closeModernDropdown = function()
        local prev = activeAnchor;
        activeAnchor = nil;
        if (menuFrame and menuFrame:IsShown()) then
            menuFrame:Hide();
        end
        if (catcherFrame and catcherFrame:IsShown()) then
            catcherFrame:Hide();
        end
        if (prev) then
            updateArrowVisual(prev);
        end
    end

    local function ensureModernDropdownMenu()
        if (menuFrame) then
            return menuFrame;
        end

        catcherFrame = CreateFrame("Button", "WIM3_ModernDropdownCatcher", _G.UIParent);
        catcherFrame:SetAllPoints(_G.UIParent);
        catcherFrame:SetFrameStrata("FULLSCREEN_DIALOG");
        catcherFrame:SetFrameLevel(98);
        catcherFrame:EnableMouse(true);
        catcherFrame:RegisterForClicks("LeftButtonDown", "RightButtonDown", "MiddleButtonDown");
        catcherFrame:SetScript("OnClick", function()
            closeModernDropdown();
        end);
        catcherFrame:Hide();

        menuFrame = CreateFrame("Frame", "WIM3_ModernDropdownMenu", _G.UIParent);
        menuFrame:SetFrameStrata("FULLSCREEN_DIALOG");
        menuFrame:SetFrameLevel(100);
        menuFrame:SetClampedToScreen(true);
        menuFrame:EnableMouse(true);
        menuFrame:EnableMouseWheel(true);
        menuFrame:Hide();
        menuFrame._plate = buildNineSliceMenuBg(menuFrame);
        menuFrame._rows = {};
        menuFrame._items = {};
        menuFrame._offset = 0;

        -- Minimal vertical scroll indicator shown only when #items > MAX_VISIBLE_ROWS
        local scrollTrack = menuFrame:CreateTexture(nil, "ARTWORK");
        compat.SetColorTexture(scrollTrack, 0.25, 0.25, 0.30, 0.40);
        scrollTrack:SetWidth(3);
        scrollTrack:SetPoint("TOPRIGHT", menuFrame, "TOPRIGHT", -5, -MENU_PAD_Y);
        scrollTrack:SetPoint("BOTTOMRIGHT", menuFrame, "BOTTOMRIGHT", -5, MENU_PAD_Y);
        scrollTrack:Hide();
        menuFrame._scrollTrack = scrollTrack;

        local scrollThumb = menuFrame:CreateTexture(nil, "OVERLAY");
        compat.SetColorTexture(scrollThumb, 0.85, 0.72, 0.30, 0.85);
        scrollThumb:SetWidth(3);
        scrollThumb:Hide();
        menuFrame._scrollThumb = scrollThumb;

        local function getRow(idx)
            local row = menuFrame._rows[idx];
            if (row) then return row; end
            row = CreateFrame("Button", nil, menuFrame);
            row:SetHeight(MENU_ROW_HEIGHT);
            row:SetFrameLevel(menuFrame:GetFrameLevel() + 2);

            local hl = row:CreateTexture(nil, "HIGHLIGHT");
            compat.SetColorTexture(hl, 1.0, 0.82, 0.25, 0.20);
            hl:SetAllPoints(row);
            row:SetHighlightTexture(hl, "BLEND");

            local box = row:CreateTexture(nil, "ARTWORK");
            compat.SetColorTexture(box, 0.08, 0.09, 0.12, 0.90);
            box:SetSize(12, 12);
            box:SetPoint("LEFT", row, "LEFT", 5, 0);
            box:Hide();
            row._checkBox = box;

            local chk = row:CreateTexture(nil, "OVERLAY");
            chk:SetTexture(TEX_CHECK);
            chk:SetSize(15, 15);
            chk:SetPoint("LEFT", row, "LEFT", 3, 0);
            chk:Hide();
            row._check = chk;

            local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
            text:SetPoint("LEFT", row, "LEFT", 21, 0);
            text:SetPoint("RIGHT", row, "RIGHT", -10, 0);
            text:SetJustifyH("LEFT");
            if (text.SetWordWrap) then text:SetWordWrap(false); end
            row._text = text;

            row:SetScript("OnEnter", function(self)
                if (self._item and self._item.tooltip) then
                    options.RowTooltip(self, self._item.text, self._item.tooltip);
                end
            end);
            row:SetScript("OnLeave", options.HideRowTooltip);
            row:SetScript("OnClick", function(self)
                local dd = activeAnchor;
                local item = self._item;
                if (not dd or not item) then return; end
                compat.PlaySound(856);
                if (dd._isMulti) then
                    local fields = dd._multiTable();
                    fields[item.key] = (not fields[item.key]) and true or nil;
                    options.DebugSetting("335a", item.key, fields[item.key] and true or false);
                    if (dd._onMultiChanged) then dd._onMultiChanged(); end
                    dd._refreshText();
                    refreshVisiblePanel();
                    menuFrame:_renderRows();
                else
                    dd._setVal(item.value);
                    dd._refreshText();
                    refreshVisiblePanel();
                    closeModernDropdown();
                end
            end);

            menuFrame._rows[idx] = row;
            return row;
        end

        function menuFrame:_renderRows()
            local dd = activeAnchor;
            local list = self._items or {};
            local total = #list;
            local visible = math.min(total, MAX_VISIBLE_ROWS);
            local maxOffset = math.max(0, total - visible);
            if (self._offset > maxOffset) then self._offset = maxOffset; end
            if (self._offset < 0) then self._offset = 0; end

            local isMulti = dd and dd._isMulti;
            local fields = isMulti and dd._multiTable() or nil;
            local curVal = (dd and not isMulti) and dd._getVal() or nil;
            local rightPad = (total > MAX_VISIBLE_ROWS) and -12 or -MENU_PAD_X;

            for i = 1, visible do
                local item = list[i + self._offset];
                local row = getRow(i);
                row._item = item;
                row:ClearAllPoints();
                row:SetPoint("TOPLEFT", self, "TOPLEFT", MENU_PAD_X, -(MENU_PAD_Y + (i - 1) * MENU_ROW_HEIGHT));
                row:SetPoint("RIGHT", self, "RIGHT", rightPad, 0);
                row._text:SetText(item.text or "");

                local checked = isMulti and (fields and fields[item.key] and true or false)
                    or (item.value == curVal);
                compat.SetShown(row._checkBox, isMulti and true or false);
                compat.SetShown(row._check, checked);
                if (checked) then
                    row._check:SetVertexColor(1.0, 0.85, 0.25, 1.0);
                    row._text:SetTextColor(1.0, 0.86, 0.35);
                else
                    row._text:SetTextColor(0.92, 0.92, 0.94);
                end
                row:Show();
            end
            for i = visible + 1, #self._rows do
                self._rows[i]:Hide();
            end

            if (total > MAX_VISIBLE_ROWS) then
                self._scrollTrack:Show();
                local trackH = visible * MENU_ROW_HEIGHT;
                local thumbH = math.max(20, math.floor(trackH * (visible / total)));
                local travel = math.max(1, trackH - thumbH);
                local thumbY = math.floor(travel * (self._offset / math.max(1, maxOffset)));
                self._scrollThumb:ClearAllPoints();
                self._scrollThumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", -5, -(MENU_PAD_Y + thumbY));
                self._scrollThumb:SetHeight(thumbH);
                self._scrollThumb:Show();
            else
                self._scrollTrack:Hide();
                self._scrollThumb:Hide();
            end
        end

        menuFrame:SetScript("OnMouseWheel", function(self, delta)
            local total = #(self._items or {});
            if (total <= MAX_VISIBLE_ROWS) then return; end
            self._offset = self._offset - (delta > 0 and 2 or -2);
            self:_renderRows();
        end);

        menuFrame:SetScript("OnHide", function()
            options.HideRowTooltip();
            if (catcherFrame and catcherFrame:IsShown()) then
                catcherFrame:Hide();
            end
            local prev = activeAnchor;
            activeAnchor = nil;
            if (prev) then
                updateArrowVisual(prev);
            end
        end);

        return menuFrame;
    end

    local function openModernDropdown(dd)
        local menu = ensureModernDropdownMenu();
        if (menu:IsShown() and activeAnchor == dd) then
            closeModernDropdown();
            return;
        end
        if (activeAnchor and activeAnchor ~= dd) then
            local prev = activeAnchor;
            activeAnchor = nil;
            updateArrowVisual(prev);
        end

        local list = resolveItems(dd._getItems);
        if (#list == 0) then
            closeModernDropdown();
            return;
        end

        activeAnchor = dd;
        menu._items = list;
        menu._offset = 0;

        -- Compute crisp width from button width & longest item text
        local measure = menu._measureFS;
        if (not measure) then
            measure = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
            measure:Hide();
            menu._measureFS = measure;
        end
        local maxW = dd:GetWidth() or 200;
        for i = 1, #list do
            measure:SetText(list[i].text or "");
            local tw = (measure:GetStringWidth() or 0) + 46;
            if (tw > maxW) then maxW = tw; end
        end
        if (maxW > 360) then maxW = 360; end

        local visible = math.min(#list, MAX_VISIBLE_ROWS);
        local h = visible * MENU_ROW_HEIGHT + MENU_PAD_Y * 2;
        menu:SetSize(math.ceil(maxW), h);
        menu:ClearAllPoints();
        local ddBottom = dd.GetBottom and dd:GetBottom();
        if (ddBottom and ddBottom < h + 24) then
            menu:SetPoint("BOTTOMLEFT", dd, "TOPLEFT", 0, 2);
        else
            menu:SetPoint("TOPLEFT", dd, "BOTTOMLEFT", 0, -2);
        end

        catcherFrame:Show();
        menu:Show();
        menu:Raise();
        menu:_renderRows();
        updateArrowVisual(dd);
    end

    createDropdownWidget = function(parent, width, getItems, getVal, setVal, isMulti, multiNone, multiTable, onMultiChanged)
        nextDropdownId = nextDropdownId + 1;
        local ddWidth = width or 210;
        local maxChars = (ddWidth >= 200 and 24) or (ddWidth >= 140 and 18) or 14;

        local dd = CreateFrame("Button", "WIM335_OptDD_"..nextDropdownId, parent);
        dd:SetSize(ddWidth, 24);
        dd._getItems = getItems;
        dd._getVal = getVal;
        dd._setVal = setVal;
        dd._isMulti = isMulti and true or false;
        dd._multiNone = multiNone;
        dd._multiTable = multiTable;
        dd._onMultiChanged = onMultiChanged;
        dd._disabled = false;

        -- 3-slice dark chamfered holder from dropdown_textholder.tga (128x128)
        local leftCap = dd:CreateTexture(nil, "BACKGROUND");
        leftCap:SetTexture(TEX_HOLDER);
        leftCap:SetTexCoord(10/128, 26/128, 12/128, 66/128);
        leftCap:SetSize(10, 24);
        leftCap:SetPoint("LEFT", dd, "LEFT", 0, 0);

        local rightCap = dd:CreateTexture(nil, "BACKGROUND");
        rightCap:SetTexture(TEX_HOLDER);
        rightCap:SetTexCoord(82/128, 98/128, 12/128, 66/128);
        rightCap:SetSize(10, 24);
        rightCap:SetPoint("RIGHT", dd, "RIGHT", 0, 0);

        local midFill = dd:CreateTexture(nil, "BACKGROUND");
        midFill:SetTexture(TEX_HOLDER);
        midFill:SetTexCoord(26/128, 82/128, 12/128, 66/128);
        midFill:SetPoint("TOPLEFT", leftCap, "TOPRIGHT", 0, 0);
        midFill:SetPoint("BOTTOMRIGHT", rightCap, "BOTTOMLEFT", 0, 0);

        local hoverGlow = dd:CreateTexture(nil, "HIGHLIGHT");
        compat.SetColorTexture(hoverGlow, 1.0, 0.85, 0.35, 0.08);
        hoverGlow:SetPoint("TOPLEFT", dd, "TOPLEFT", 2, -2);
        hoverGlow:SetPoint("BOTTOMRIGHT", dd, "BOTTOMRIGHT", -2, 2);
        dd:SetHighlightTexture(hoverGlow, "BLEND");

        local arrow = dd:CreateTexture(nil, "ARTWORK");
        arrow:SetTexture(TEX_ARROW_NORMAL);
        arrow:SetTexCoord(2/64, 53/64, 2/64, 51/64);
        arrow:SetSize(20, 20);
        arrow:SetPoint("RIGHT", dd, "RIGHT", -2, 0);
        dd._arrow = arrow;

        local text = dd:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
        text:SetPoint("LEFT", dd, "LEFT", 10, 0);
        text:SetPoint("RIGHT", arrow, "LEFT", -4, 0);
        text:SetJustifyH("LEFT");
        if (text.SetWordWrap) then text:SetWordWrap(false); end
        dd._text = text;

        dd._refreshText = function()
            local list = resolveItems(getItems);
            if (isMulti) then
                local fields = multiTable();
                local chosen = {};
                for i = 1, #list do
                    if (fields[list[i].key]) then
                        table.insert(chosen, list[i].text);
                    end
                end
                local txt = (#chosen > 0) and table.concat(chosen, ", ") or (multiNone or L["None"]);
                text:SetText(utf8Truncate(txt, maxChars));
            else
                local cur = getVal();
                text:SetText(utf8Truncate(findItemLabel(list, cur), maxChars));
            end
        end;

        dd._setEnabled = function(enabled)
            dd._disabled = not enabled;
            compat.SetEnabled(dd, enabled);
            dd:SetAlpha(enabled and 1 or 0.45);
            if (not enabled and activeAnchor == dd) then
                closeModernDropdown();
            end
            updateArrowVisual(dd);
        end;

        dd:SetScript("OnEnter", function(self)
            self._hovered = true;
            updateArrowVisual(self);
        end);
        dd:SetScript("OnLeave", function(self)
            self._hovered = false;
            self._pressed = false;
            updateArrowVisual(self);
        end);
        dd:SetScript("OnMouseDown", function(self)
            if (self._disabled) then return; end
            self._pressed = true;
            updateArrowVisual(self);
        end);
        dd:SetScript("OnMouseUp", function(self)
            self._pressed = false;
            updateArrowVisual(self);
        end);
        dd:SetScript("OnClick", function(self)
            if (self._disabled) then return; end
            compat.PlaySound(856);
            openModernDropdown(self);
        end);

        dd._refreshText();
        return dd;
    end
end

local function createPreviewButton(parent, onClick)
    local btn = createModernButton(parent, _G.PREVIEW or L["Preview"], 84, 24);
    btn:SetScript("OnClick", function()
        compat.PlaySound(856);
        if (onClick) then onClick(); end
    end);
    return btn;
end

local RowBuilders = {};

function RowBuilders.header(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(28);
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    fs:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 6);
    fs:SetPoint("RIGHT", row, "RIGHT", -12, 0);
    fs:SetJustifyH("LEFT");
    fs:SetText(init.name or "");
    local line = row:CreateTexture(nil, "ARTWORK");
    compat.SetColorTexture(line, 0.85, 0.72, 0.30, 0.35);
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 2);
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 2);
    line:SetHeight(1);
    attachRowTooltip(row, init.name, init.tooltip);
    row._refresh = function() end;
    return row;
end

function RowBuilders.expandable(parent, init)
    local row = CreateFrame("Button", nil, parent);
    row:SetHeight(28);
    local bg = row:CreateTexture(nil, "BACKGROUND");
    compat.SetColorTexture(bg, 0.14, 0.16, 0.22, 0.85);
    bg:SetPoint("TOPLEFT", 12, -2);
    bg:SetPoint("BOTTOMRIGHT", -12, 2);
    local hl = row:CreateTexture(nil, "HIGHLIGHT");
    compat.SetColorTexture(hl, 1, 1, 1, 0.08);
    hl:SetPoint("TOPLEFT", 12, -2);
    hl:SetPoint("BOTTOMRIGHT", -12, 2);
    local ind = row:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    ind:SetPoint("LEFT", row, "LEFT", 20, 0);
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    label:SetPoint("LEFT", ind, "RIGHT", 6, 0);
    label:SetText(init.name or "");
    row:SetScript("OnClick", function()
        compat.PlaySound(856);
        init.expanded = not init.expanded;
        refreshVisiblePanel();
    end);
    attachRowTooltip(row, init.name, init.tooltip);
    row._refresh = function()
        ind:SetText(init.expanded and "[-]" or "[+]");
    end;
    return row;
end

function RowBuilders.checkbox(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(28);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local cb = createModernCheckbox(row);
    cb:SetPoint("LEFT", row, "CENTER", -10, 0);
    cb:SetScript("OnClick", function(self)
        compat.PlaySound(856);
        init.setting:SetValue(self:GetChecked() and true or false);
        refreshVisiblePanel();
    end);

    attachRowTooltip(row, init.name, init.tooltip);
    attachRowTooltip(cb, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        cb:SetChecked(init.setting:GetValue() and true or false);
        compat.SetEnabled(cb, enabled);
        cb:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.button(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(30);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local btn = createModernButton(row, init.buttonText or init.name or "", 124, 24);
    btn:SetPoint("LEFT", row, "CENTER", -10, 0);
    btn:SetScript("OnClick", function(self)
        compat.PlaySound(856);
        if (init.onClick) then init.onClick(self); end
        refreshVisiblePanel();
    end);

    attachRowTooltip(row, init.name, init.tooltip);
    attachRowTooltip(btn, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        compat.SetEnabled(btn, enabled);
        btn:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.slider(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local slider = createModernSlider(row, 175, init.minValue, init.maxValue, init.step or 1);
    slider:SetPoint("LEFT", row, "CENTER", -10, 0);

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    valText:SetPoint("LEFT", slider, "RIGHT", 10, 0);
    valText:SetWidth(60);
    valText:SetJustifyH("LEFT");

    local syncing = false;
    slider:SetScript("OnValueChanged", function(self, value)
        local step = init.step or 1;
        value = math.floor((value / step) + 0.5) * step;
        valText:SetText(init.formatter(value));
        self:_updateFill(value);
        if (syncing) then return; end
        if (init.setting:GetValue() ~= value) then
            init.setting:SetValue(value);
        end
    end);

    attachRowTooltip(row, init.name, init.tooltip);
    attachRowTooltip(slider, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        local cur = init.setting:GetValue() or init.minValue;
        syncing = true;
        slider:SetValue(cur);
        syncing = false;
        slider:_updateFill(cur);
        valText:SetText(init.formatter(cur));
        compat.SetEnabled(slider, enabled);
        slider:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
        valText:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.sliderRow(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local cb = createModernCheckbox(row);
    cb:SetPoint("LEFT", row, "CENTER", -10, 0);

    local slider = createModernSlider(row, 148, init.minValue, init.maxValue, init.step or 1);
    slider:SetPoint("LEFT", cb, "RIGHT", 10, 0);

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    valText:SetPoint("LEFT", slider, "RIGHT", 8, 0);
    valText:SetWidth(50);
    valText:SetJustifyH("LEFT");

    local syncing = false;
    cb:SetScript("OnClick", function(self)
        compat.PlaySound(856);
        init.setting:SetValue(self:GetChecked() and true or false);
        refreshVisiblePanel();
    end);
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5);
        valText:SetText(init.formatter(value));
        self:_updateFill(value);
        if (syncing) then return; end
        if (init.sliderSetting:GetValue() ~= value) then
            init.sliderSetting:SetValue(value);
        end
    end);

    attachRowTooltip(row, init.name, init.tooltip);
    attachRowTooltip(cb, init.name, init.tooltip);
    attachRowTooltip(slider, init.sliderName, init.sliderTooltip or init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        local checked = init.setting:GetValue() and true or false;
        local cur = init.sliderSetting:GetValue() or init.minValue;
        cb:SetChecked(checked);
        compat.SetEnabled(cb, enabled);
        cb:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
        syncing = true;
        slider:SetValue(cur);
        syncing = false;
        slider:_updateFill(cur);
        valText:SetText(init.formatter(cur));
        local sEnabled = enabled and checked;
        compat.SetEnabled(slider, sEnabled);
        slider:SetAlpha(sEnabled and 1 or 0.45);
        valText:SetAlpha(sEnabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.dropdown(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local dd = createDropdownWidget(row, 215, init.items,
        function() return init.setting:GetValue(); end,
        function(v) init.setting:SetValue(v); end,
        false);
    dd:SetPoint("LEFT", row, "CENTER", -10, 0);

    attachRowTooltip(row, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        dd._refreshText();
        dd._setEnabled(enabled);
        label:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.multiDropdown(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local dd = createDropdownWidget(row, 215, init.items, nil, nil,
        true, init.noneText, init.fieldTable, init.valChanged);
    dd:SetPoint("LEFT", row, "CENTER", -10, 0);

    attachRowTooltip(row, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        dd._refreshText();
        dd._setEnabled(enabled);
        label:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.soundDropdown(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local dd = createDropdownWidget(row, 155, init.items,
        function() return init.setting:GetValue(); end,
        function(v) init.setting:SetValue(v); end,
        false);
    dd:SetPoint("LEFT", row, "CENTER", -10, 0);

    local preview = createPreviewButton(row, function()
        if (init.previewFunc) then
            init.previewFunc(init.setting:GetValue());
        end
    end);
    preview:SetPoint("LEFT", dd, "RIGHT", 6, 0);

    attachRowTooltip(row, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        dd._refreshText();
        dd._setEnabled(enabled);
        compat.SetEnabled(preview, enabled);
        preview:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.soundRow(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    row:SetHeight(32);
    row:EnableMouse(true);
    local leftX = init._indented and 34 or 16;
    local label = row:CreateFontString(nil, "OVERLAY", init._indented and "GameFontHighlightSmall" or "GameFontHighlight");
    label:SetPoint("LEFT", row, "LEFT", leftX, 0);
    label:SetPoint("RIGHT", row, "CENTER", -18, 0);
    label:SetJustifyH("LEFT");
    label:SetText(init.name or "");

    local cb = createModernCheckbox(row);
    cb:SetPoint("LEFT", row, "CENTER", -10, 0);
    cb:SetScript("OnClick", function(self)
        compat.PlaySound(856);
        init.setting:SetValue(self:GetChecked() and true or false);
        refreshVisiblePanel();
    end);

    local dd = createDropdownWidget(row, 130, init.items,
        function() return init.soundSetting:GetValue(); end,
        function(v) init.soundSetting:SetValue(v); end,
        false);
    dd:SetPoint("LEFT", cb, "RIGHT", 10, 0);

    local preview = createPreviewButton(row, function()
        if (init.previewFunc) then
            init.previewFunc(init.soundSetting:GetValue());
        end
    end);
    preview:SetPoint("LEFT", dd, "RIGHT", 6, 0);

    attachRowTooltip(row, init.name, init.tooltip);
    attachRowTooltip(cb, init.name, init.tooltip);

    row._refresh = function()
        local enabled = init:CanModify();
        local checked = init.setting:GetValue() and true or false;
        cb:SetChecked(checked);
        compat.SetEnabled(cb, enabled);
        cb:SetAlpha(enabled and 1 or 0.45);
        label:SetAlpha(enabled and 1 or 0.45);
        dd._refreshText();
        local sEnabled = enabled and checked;
        dd._setEnabled(sEnabled);
        compat.SetEnabled(preview, sEnabled);
        preview:SetAlpha(sEnabled and 1 or 0.45);
    end;
    return row;
end

function RowBuilders.custom(parent, init)
    local row = CreateFrame("Frame", nil, parent);
    local data = init.data or {};
    local function computeExtent()
        if (data.getExtent) then
            local ok, h = pcall(data.getExtent);
            if (ok and type(h) == "number" and h > 0) then
                return h;
            end
        end
        if (type(data.extent) == "number" and data.extent > 0) then
            return data.extent;
        end
        return TEMPLATE_HEIGHTS[init.template] or 140;
    end
    row:SetHeight(computeExtent());
    row._refresh = function()
        row:SetHeight(computeExtent());
        if (data.onInit) then
            data.onInit(row, data);
        end
    end;
    return row;
end

-- ---------------------------------------------------------------------------
-- Reset Category / Reset WIM Popup
-- ---------------------------------------------------------------------------

local function resetActiveCategory()
    if (not activeCategory) then return; end
    local layout = activeCategory:GetLayout();
    local inits = layout and layout:GetInitializers() or {};
    for i = 1, #inits do
        inits[i]:ResetToDefault();
    end
    for i = 1, #activeCategory._hiddenSettings do
        activeCategory._hiddenSettings[i]:SetValueToDefault();
    end
    options.NotifyModernSettings();
end

_G.StaticPopupDialogs["WIM_SETTINGS_APPLY_DEFAULTS"] = {
    preferredIndex = _G.STATICPOPUP_NUMDIALOGS,
    text = L["Do you want to reset WIM or just the settings in this category?"],
    button1 = L["Reset WIM"],
    button3 = _G.CURRENT_SETTINGS or L["Current Category"],
    button2 = _G.CANCEL,
    OnAccept = function()
        WIM.Reset();
    end,
    OnAlt = function()
        resetActiveCategory();
    end,
    OnCancel = function() end,
    timeout = 0,
    hideOnEscape = 1,
    whileDead = 1,
};

-- ---------------------------------------------------------------------------
-- Main 3.3.5a Options Window (WIM3_OptionsFrame)
-- ---------------------------------------------------------------------------

local function collectCategoryInitializers(cat)
    local list = {};
    local own = cat:GetLayout():GetInitializers();
    for i = 1, #own do
        table.insert(list, own[i]);
    end
    -- Folder overview: if a folder has no own initializers, mirror its children under headers
    if (#own == 0 and #cat._children > 0) then
        for c = 1, #cat._children do
            local child = cat._children[c];
            local childInits = child:GetLayout():GetInitializers();
            if (#childInits > 0) then
                if (not child._folderHeaderInit) then
                    child._folderHeaderInit = newInit({
                        kind = "header",
                        name = child._name,
                        tooltip = child._description,
                    });
                end
                table.insert(list, child._folderHeaderInit);
                for j = 1, #childInits do
                    table.insert(list, childInits[j]);
                end
            end
        end
    end
    return list;
end

local function collectSearchInitializers(queryLower)
    local list = {};
    for c = 1, #allCategories do
        local cat = allCategories[c];
        local inits = cat:GetLayout():GetInitializers();
        local matched = {};
        for i = 1, #inits do
            local init = inits[i];
            if (init:ShouldShow(true) and init:MatchesSearch(queryLower)) then
                table.insert(matched, init);
            end
        end
        if (#matched > 0) then
            local title = cat._parent and cat._parent._parent
                and (cat._parent._name.." > "..cat._name)
                or cat._name;
            local header = newInit({ kind = "header", name = title });
            table.insert(list, header);
            for i = 1, #matched do
                table.insert(list, matched[i]);
            end
        end
    end
    return list;
end

local function ensureOptionsFrame()
    if (mainFrame) then
        return mainFrame;
    end

    local f = CreateFrame("Frame", "WIM3_OptionsFrame", _G.UIParent);
    f:SetSize(860, 595);
    f:SetPoint("CENTER");
    f:SetFrameStrata("DIALOG");
    if (f.SetToplevel) then
        f:SetToplevel(true);
    end
    f:SetFrameLevel(30);
    f:SetClampedToScreen(true);
    f:SetMovable(true);
    f:EnableMouse(true);
    f:RegisterForDrag("LeftButton");
    f:SetScript("OnDragStart", function(self)
        closeModernDropdown();
        self:Raise();
        self:StartMoving();
    end);
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
    f:SetScript("OnMouseDown", function(self)
        closeModernDropdown();
        self:Raise();
    end);
    f:Hide();

    local baseLevel = f:GetFrameLevel();

    -- Native Retail Modern Metal 9-slice frame (WIMModernSkinStandardFrame)
    local borderHost = CreateFrame("Frame", nil, f);
    borderHost:SetAllPoints(f);
    borderHost:SetFrameLevel(baseLevel + 2);
    f.borderHost = borderHost;

    local hasMetalChrome = compat.ApplyNineSliceByName
        and compat.ApplyNineSliceByName(borderHost, "WIMModernSkinStandardFrame");

    if (hasMetalChrome) then
        local panelBg = f:CreateTexture(nil, "BACKGROUND");
        compat.SetColorTexture(panelBg, 0.06, 0.07, 0.095, 0.98);
        panelBg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -18);
        panelBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 3);
        f.panelBg = panelBg;
    else
        options.AddFramedBackdrop(f);
        compat.SetColorTexture(f.backdrop.bg, 0.07, 0.08, 0.11, 0.98);
        compat.SetColorTexture(f.backdrop.top, 0.45, 0.39, 0.25, 0.90);
        compat.SetColorTexture(f.backdrop.bottom, 0.45, 0.39, 0.25, 0.90);
        compat.SetColorTexture(f.backdrop.left, 0.45, 0.39, 0.25, 0.90);
        compat.SetColorTexture(f.backdrop.right, 0.45, 0.39, 0.25, 0.90);
    end

    -- Top title bar (sits over the sculpted metal title band when active)
    local headerBar = CreateFrame("Frame", nil, f);
    headerBar:SetFrameLevel(baseLevel + 3);
    if (hasMetalChrome) then
        headerBar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, 0);
        headerBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -28, 0);
        headerBar:SetHeight(23);
    else
        headerBar:SetPoint("TOPLEFT", 1, -1);
        headerBar:SetPoint("TOPRIGHT", -1, -1);
        headerBar:SetHeight(34);
        local headerBg = headerBar:CreateTexture(nil, "BACKGROUND");
        compat.SetColorTexture(headerBg, 0.11, 0.12, 0.16, 0.98);
        headerBg:SetAllPoints();
        local headerSep = headerBar:CreateTexture(nil, "ARTWORK");
        compat.SetColorTexture(headerSep, 0.80, 0.66, 0.25, 0.45);
        headerSep:SetPoint("BOTTOMLEFT");
        headerSep:SetPoint("BOTTOMRIGHT");
        headerSep:SetHeight(1);
    end

    local titleText = headerBar:CreateFontString(nil, "OVERLAY", hasMetalChrome and "GameFontNormal" or "GameFontNormalLarge");
    if (hasMetalChrome) then
        titleText:SetPoint("CENTER", headerBar, "CENTER", -22, 0);
    else
        titleText:SetPoint("LEFT", 14, 0);
    end
    titleText:SetText("WIM");

    local verText = headerBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    verText:SetPoint("LEFT", titleText, "RIGHT", 8, 0);
    verText:SetText(GetDisplayVersion and GetDisplayVersion() or version);

    local closeBtn;
    if (hasMetalChrome and utils.skin and utils.skin.applyNormalTexture) then
        closeBtn = CreateFrame("Button", nil, f);
        closeBtn:SetFrameLevel(baseLevel + 4);
        closeBtn:SetSize(23, 24);
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 0);
        utils.skin.applyNormalTexture(closeBtn, "RedButton-Exit2x");
        utils.skin.applyPushedTexture(closeBtn, "RedButton-Exit-Pressed2x");
        utils.skin.applyHighlightTexture(closeBtn, "RedButton-Highlight2x", "ADD");
    else
        closeBtn = CreateFrame("Button", nil, headerBar, "UIPanelCloseButton");
        closeBtn:SetPoint("TOPRIGHT", -2, -1);
    end
    closeBtn:SetScript("OnClick", function() f:Hide(); end);
    f.closeBtn = closeBtn;

    -- Left sidebar (search + category tree)
    local topInset = hasMetalChrome and -24 or -35;
    local sideInset = hasMetalChrome and 5 or 1;
    local bottomInset = hasMetalChrome and 6 or 1;

    local sidebar = CreateFrame("Frame", nil, f);
    sidebar:SetFrameLevel(baseLevel + 3);
    sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", sideInset, topInset);
    sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", sideInset, bottomInset);
    sidebar:SetWidth(210);
    local sideBg = sidebar:CreateTexture(nil, "BACKGROUND");
    compat.SetColorTexture(sideBg, 0.04, 0.046, 0.065, 0.96);
    sideBg:SetAllPoints();
    local sideSep = sidebar:CreateTexture(nil, "ARTWORK");
    compat.SetColorTexture(sideSep, 0.42, 0.37, 0.25, 0.55);
    sideSep:SetPoint("TOPRIGHT");
    sideSep:SetPoint("BOTTOMRIGHT");
    sideSep:SetWidth(1);

    -- Search box inside sidebar (Retail chamfered capsule + gold focus glow)
    local searchWrap = CreateFrame("Frame", nil, sidebar);
    searchWrap:SetPoint("TOPLEFT", 10, -10);
    searchWrap:SetPoint("TOPRIGHT", -10, -10);
    searchWrap:SetHeight(24);
    local searchCapsule = ApplyModernCapsule335 and ApplyModernCapsule335(searchWrap, 0, 0, 0, 0);
    if (not searchCapsule) then
        options.AddFramedBackdrop(searchWrap);
        compat.SetColorTexture(searchWrap.backdrop.bg, 0.025, 0.032, 0.05, 0.96);
    end

    local searchBox = CreateFrame("EditBox", nil, searchWrap);
    searchBox:SetFrameLevel(searchWrap:GetFrameLevel() + 2);
    searchBox:SetPoint("TOPLEFT", 8, -2);
    searchBox:SetPoint("BOTTOMRIGHT", -20, 2);
    searchBox:SetFontObject(_G.ChatFontSmall);
    searchBox:SetAutoFocus(false);
    searchBox:SetScript("OnEditFocusGained", function()
        if (searchCapsule) then searchCapsule:SetFocusGlow(true); end
    end);
    searchBox:SetScript("OnEditFocusLost", function()
        if (searchCapsule) then searchCapsule:SetFocusGlow(false); end
    end);

    local searchPlaceholder = searchWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
    searchPlaceholder:SetPoint("LEFT", 8, 0);
    searchPlaceholder:SetText(L["Search WIM Settings"]);

    local searchClear = CreateFrame("Button", nil, searchWrap);
    searchClear:SetSize(16, 16);
    searchClear:SetPoint("RIGHT", -3, 0);
    searchClear:SetNormalTexture("Interface\\AddOns\\"..addonTocName.."\\Modules\\Textures\\xNormal");
    searchClear:SetPushedTexture("Interface\\AddOns\\"..addonTocName.."\\Modules\\Textures\\xPressed");
    searchClear:Hide();
    searchClear:SetScript("OnClick", function()
        searchBox:SetText("");
        searchBox:ClearFocus();
    end);

    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus(); end);
    searchBox:SetScript("OnTextChanged", function(self)
        local txt = string.trim(self:GetText() or "");
        activeSearch = utf8Lower(txt);
        compat.SetShown(searchPlaceholder, txt == "");
        compat.SetShown(searchClear, txt ~= "");
        f:RefreshCurrentView();
    end);
    f.searchBox = searchBox;

    -- Category list container
    local navScroll, navContent = options.MakeScrollPane(sidebar, "WIM3_OptNavScroll", false, 34);
    navScroll:ClearAllPoints();
    navScroll:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 4, -42);
    navScroll:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -24, 8);
    f.navButtons = {};

    -- Right content header
    local contentHeader = CreateFrame("Frame", nil, f);
    contentHeader:SetFrameLevel(baseLevel + 3);
    contentHeader:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 10, -4);
    contentHeader:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, topInset - 4);
    contentHeader:SetHeight(42);

    local pageTitle = contentHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
    pageTitle:SetPoint("TOPLEFT", 4, -2);
    pageTitle:SetJustifyH("LEFT");
    f.pageTitle = pageTitle;

    local pageDesc = contentHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
    pageDesc:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", 0, -2);
    pageDesc:SetPoint("RIGHT", contentHeader, "RIGHT", -115, 0);
    pageDesc:SetJustifyH("LEFT");
    pageDesc:SetTextColor(0.70, 0.72, 0.76);
    f.pageDesc = pageDesc;

    local defaultsBtn = createModernButton(contentHeader, _G.DEFAULTS or L["Defaults"], 112, 24);
    defaultsBtn:SetPoint("TOPRIGHT", 0, -4);
    defaultsBtn:SetScript("OnClick", function()
        compat.PlaySound(856);
        closeModernDropdown();
        utils.dialog.create("WIM_SETTINGS_APPLY_DEFAULTS");
    end);
    f.defaultsBtn = defaultsBtn;

    local contentSep = contentHeader:CreateTexture(nil, "ARTWORK");
    compat.SetColorTexture(contentSep, 0.85, 0.72, 0.30, 0.30);
    contentSep:SetPoint("BOTTOMLEFT", 0, 0);
    contentSep:SetPoint("BOTTOMRIGHT", 0, 0);
    contentSep:SetHeight(1);

    -- Right scrollable settings list inside recessed dark well
    local contentWrap = CreateFrame("Frame", nil, f);
    contentWrap:SetFrameLevel(baseLevel + 3);
    contentWrap:SetPoint("TOPLEFT", contentHeader, "BOTTOMLEFT", 0, -4);
    contentWrap:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, bottomInset + 2);
    options.AddFramedBackdrop(contentWrap);
    compat.SetColorTexture(contentWrap.backdrop.bg, 0.035, 0.04, 0.055, 0.78);
    compat.SetColorTexture(contentWrap.backdrop.top, 0.24, 0.25, 0.30, 0.80);
    compat.SetColorTexture(contentWrap.backdrop.bottom, 0.24, 0.25, 0.30, 0.80);
    compat.SetColorTexture(contentWrap.backdrop.left, 0.24, 0.25, 0.30, 0.80);
    compat.SetColorTexture(contentWrap.backdrop.right, 0.24, 0.25, 0.30, 0.80);

    local scroll, scrollContent = options.MakeScrollPane(contentWrap, "WIM3_OptContentScroll", false, 0);
    scroll:ClearAllPoints();
    scroll:SetPoint("TOPLEFT", contentWrap, "TOPLEFT", 2, -4);
    scroll:SetPoint("BOTTOMRIGHT", contentWrap, "BOTTOMRIGHT", -24, 4);
    scroll:HookScript("OnVerticalScroll", closeModernDropdown);
    f.scroll = scroll;
    f.scrollContent = scrollContent;
    f.rowCache = {};
    f.activeRows = {};

    local noResults = scrollContent:CreateFontString(nil, "OVERLAY", "GameFontDisable");
    noResults:SetPoint("TOPLEFT", 16, -16);
    noResults:SetText(_G.SETTINGS_SEARCH_NOTHING_FOUND or L["No results found!"]);
    noResults:Hide();
    f.noResults = noResults;

    local function rebuildNav()
        local rows = {};
        local function visit(cat, depth)
            table.insert(rows, { cat = cat, depth = depth });
            if (cat._expanded and cat._children) then
                for i = 1, #cat._children do
                    visit(cat._children[i], depth + 1);
                end
            end
        end
        if (options.modernCategory) then
            visit(options.modernCategory, 0);
        end

        for i = 1, #rows do
            local entry = rows[i];
            local btn = f.navButtons[i];
            if (not btn) then
                btn = CreateFrame("Button", nil, navContent);
                btn:SetHeight(22);
                btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
                btn.text:SetPoint("LEFT", 8, 0);
                btn.text:SetPoint("RIGHT", -6, 0);
                btn.text:SetJustifyH("LEFT");
                options.SkinListRow(btn, btn.text);
                f.navButtons[i] = btn;
            end
            btn:ClearAllPoints();
            btn:SetPoint("TOPLEFT", navContent, "TOPLEFT", 2, -(i - 1) * 23);
            btn:SetPoint("RIGHT", navContent, "RIGHT", -2, 0);
            local indent = entry.depth * 12;
            btn.text:ClearAllPoints();
            btn.text:SetPoint("LEFT", 8 + indent, 0);
            btn.text:SetPoint("RIGHT", -6, 0);
            local prefix = "";
            if (entry.depth > 0 and #entry.cat._children > 0) then
                prefix = entry.cat._expanded and "- " or "+ ";
            end
            btn.text:SetText(prefix..(entry.cat._name or ""));
            if (entry.depth <= 1) then
                btn.text:SetFontObject(_G.GameFontNormalSmall);
            else
                btn.text:SetFontObject(_G.GameFontHighlightSmall);
            end
            btn.cat = entry.cat;
            btn:SetScript("OnClick", function(self)
                compat.PlaySound(856);
                closeModernDropdown();
                if (activeSearch ~= "") then
                    searchBox:SetText("");
                end
                activeCategory = self.cat;
                if (self.cat._parent and #self.cat._children > 0) then
                    self.cat._expanded = true;
                end
                f:RefreshCurrentView(true);
            end);
            if (entry.cat == activeCategory and activeSearch == "") then
                btn:LockHighlight();
            else
                btn:UnlockHighlight();
            end
            btn:Show();
        end
        for i = #rows + 1, #f.navButtons do
            f.navButtons[i]:Hide();
        end
        navContent:SetWidth(math.max(150, (navScroll:GetWidth() or 175)));
        navContent:SetHeight(math.max(1, #rows * 23 + 8));
    end

    function f:RefreshCurrentView(resetScroll)
        if (not activeCategory) then
            activeCategory = options.modernCategory;
        end
        if (not activeCategory) then
            return;
        end

        rebuildNav();

        -- Hide previously shown rows
        for i = 1, #f.activeRows do
            f.activeRows[i]:Hide();
        end
        f.activeRows = {};

        local inSearch = (activeSearch ~= "");
        local list;
        if (inSearch) then
            f.pageTitle:SetText(_G.SETTINGS_SEARCH_RESULTS or L["Search"]);
            f.pageDesc:SetText("");
            f.defaultsBtn:Hide();
            list = collectSearchInitializers(activeSearch);
        else
            local title = activeCategory._name or "WIM";
            if (activeCategory._parent and activeCategory._parent ~= options.modernCategory) then
                title = activeCategory._parent._name.." > "..title;
            end
            f.pageTitle:SetText(title);
            f.pageDesc:SetText(activeCategory._description or activeCategory._tutorial or "");
            f.defaultsBtn:Show();
            list = collectCategoryInitializers(activeCategory);
        end

        local cw = scroll:GetWidth();
        if (not cw or cw < 200) then cw = 590; end
        scrollContent:SetWidth(cw);

        local y = 4;
        local shownCount = 0;
        for i = 1, #list do
            local init = list[i];
            if (init:ShouldShow(inSearch)) then
                local row = f.rowCache[init];
                if (not row) then
                    local builder = RowBuilders[init.kind];
                    if (builder) then
                        row = builder(scrollContent, init);
                        f.rowCache[init] = row;
                    end
                end
                if (row) then
                    row:SetParent(scrollContent);
                    row:ClearAllPoints();
                    row:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -y);
                    row:SetPoint("RIGHT", scrollContent, "RIGHT", 0, 0);
                    row:Show();
                    if (row._refresh) then
                        row._refresh();
                    end
                    y = y + (row:GetHeight() or 28) + 2;
                    shownCount = shownCount + 1;
                    table.insert(f.activeRows, row);
                end
            end
        end

        compat.SetShown(f.noResults, shownCount == 0);
        scrollContent:SetHeight(math.max(1, y + 12));

        if (resetScroll) then
            scroll:SetVerticalScroll(0);
            local sb = _G[scroll:GetName().."ScrollBar"];
            if (sb) then sb:SetValue(0); end
        end
    end

    f:SetScript("OnShow", function(self)
        compat.PlaySound(850);
        self:Raise();
        self:RefreshCurrentView(false);
    end);
    f:SetScript("OnHide", function()
        compat.PlaySound(851);
        closeModernDropdown();
        options.HideRowTooltip();
    end);

    table.insert(_G.UISpecialFrames, f:GetName());
    mainFrame = f;
    return f;
end

function options.OpenCategory335(categoryId)
    local f = ensureOptionsFrame();
    if (categoryId and categoryById[categoryId]) then
        activeCategory = categoryById[categoryId];
    elseif (not activeCategory) then
        activeCategory = options.modernCategory;
    end
    if (f.searchBox and f.searchBox:GetText() ~= "") then
        f.searchBox:SetText("");
    end
    f:Show();
    f:Raise();
    f:RefreshCurrentView(true);
end

-- ---------------------------------------------------------------------------
-- Blizzard Interface Options Stub Panel (Esc -> Interface -> AddOns -> WIM)
-- ---------------------------------------------------------------------------

local function registerInterfaceStub()
    if (not _G.InterfaceOptions_AddCategory) then return; end
    local panel = CreateFrame("Frame", "WIM3_InterfaceOptionsStub", _G.UIParent);
    panel.name = "WIM";
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge");
    title:SetPoint("TOPLEFT", 16, -16);
    title:SetText("WIM (WoW Instant Messenger)");
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall");
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8);
    sub:SetText((L["Version"] or "Version")..": "..(GetDisplayVersion and GetDisplayVersion() or version));
    local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate");
    btn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -16);
    btn:SetText(L["Display WIM's options."] or "Open WIM Options");
    fitButton(btn, 190, 26);
    btn:SetScript("OnClick", function()
        if (_G.InterfaceOptionsFrame and _G.InterfaceOptionsFrame:IsShown()) then
            _G.InterfaceOptionsFrame:Hide();
        end
        ShowOptions();
    end);
    _G.InterfaceOptions_AddCategory(panel);
end

-- ---------------------------------------------------------------------------
-- Root Registration on VARIABLES_LOADED / PLAYER_LOGIN
-- ---------------------------------------------------------------------------

local function registerCategory()
    if (options.modernCategory) then
        return;
    end
    if (MigrateOptions) then
        MigrateOptions();
    end

    local category, layout = createCategory(nil, "WIM", nil);
    options.modernCategory = category;
    options.modernCategoryID = category:GetID();
    CategoryMap["Main"] = category:GetID();
    category:SetCategoryTutorialInfo(L["Version"]..": "..GetDisplayVersion());

    ui.Checkbox(category, L["Enable WIM"], true, db, "enabled", nil,
        function(value) SetEnabled(value); end);

    ui.Header(layout, L["Launcher"]);
    local minimap = ui.Checkbox(category, L["Minimap Button"],
        true, modules.MinimapIcon, "enabled", nil,
        function(value) EnableModule("MinimapIcon", value); end);
    local minimapOnHover = ui.Checkbox(category, L["Open on Hover"],
        false, db.minimap, "openOnHover",
        L["Open the conversation menu when you hover over the minimap button."],
        function() modules.MinimapIcon:OnEnable(); end);
    ui.DependsOn(minimapOnHover, minimap);
    local minimapFree = ui.Checkbox(category, L["Unlock Minimap Button"],
        false, db.minimap, "free",
        L["The button can then be dragged anywhere on the screen."],
        function() modules.MinimapIcon:OnEnable(); end);
    ui.DependsOn(minimapFree, minimap);
    ui.Checkbox(category, L["Right-Click Opens Unread"],
        false, db.minimap, "rightClickNew",
        L["Applies to the minimap button, the addon compartment entry, and data broker launchers."]);

    ui.Header(layout, L["Miscellaneous"]);
    ui.Checkbox(category, L["Show WIM Tooltips"], db_defaults.showToolTips,
        db, "showToolTips",
        L["Shows help tooltips on WIM's windows, lists, and the custom rows of these options."]);
    ui.Checkbox(category, L["Redirect Slash Commands"], db_defaults.redirectSlashCommands,
        db, "redirectSlashCommands",
        L["Redirect slash commands to the game's chat box in order to avoid certain protected actions from being blocked."]);

    ui.Header(layout, L["Report a Bug"]);
    ui.Custom(layout, "WIM3SettingsBugReportTemplate",
        { onInit = bugReportRowInit, getExtent = bugReportExtent });

    ui.Header(layout, L["Credits"]);
    ui.Custom(layout, "WIM3SettingsCreditsTemplate",
        { onInit = creditsRowInit, getExtent = creditsExtent });

    for i = 1, math.min(#pageBuilders, 20) do
        pageBuilders[i](category, ui);
    end

    registerInterfaceStub();
    dPrint("Classic 3.3.5a Settings registered (id "..tostring(options.modernCategoryID)..").");
end

local initFrame = CreateFrame("Frame");
initFrame:RegisterEvent("VARIABLES_LOADED");
initFrame:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event);
    if (event == "VARIABLES_LOADED" and not db) then
        self:RegisterEvent("PLAYER_LOGIN");
        return;
    end
    registerCategory();
end);
