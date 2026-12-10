-- QuestSentinel — Angry Goose Inc. (AGI)
-- UI.lua: shared window, scroll and row controls; no third-party dependencies.
local _, QA = ...;
local UI = { labels = {}, windows = {} };
QA:Register("UI", UI);
local backdrop = {
    bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
    tile = false, edgeSize = 1,
};

-- MARK: Common controls
function UI:Label(parent, text, size)
    local label = parent:CreateFontString(nil, "OVERLAY", size or "GameFontHighlight");
    label:SetText(text or "");
    label:SetJustifyH("LEFT");
    label:SetWordWrap(true);
    self.labels[#self.labels + 1] = { label = label, token = size };
    if QA.Appearance and QA.db then QA.Appearance:Font(label, size); end
    return label;
end

function UI:Button(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate");
    button:SetSize(width or 110, 24);
    button:SetText(text);
    button:SetScript("OnClick", callback);
    return button;
end

function UI:Window(name, title, width, height, key, modern)
    local frame = CreateFrame("Frame", name, UIParent, modern and "ButtonFrameTemplate,BackdropTemplate" or "BackdropTemplate");
    frame.qaModern = modern == true;
    frame:SetSize(width, height);
    frame:SetPoint("CENTER");
    frame:SetFrameStrata("HIGH");
    frame:SetClampedToScreen(true);
    frame:SetMovable(true);
    frame:EnableMouse(true);
    if modern then
        if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame); end
        if frame.Inset then frame.Inset:Hide(); end
    else
        frame:SetBackdrop(backdrop);
        frame:SetBackdropColor(0.035, 0.045, 0.065, 0.97);
        frame:SetBackdropBorderColor(0.45, 0.35, 0.12, 1);
    end
    frame.positionKey = key;
    self.windows[#self.windows + 1] = frame;
    local bar = CreateFrame("Frame", nil, frame);
    bar:SetPoint("TOPLEFT", 1, -1);
    bar:SetPoint("TOPRIGHT", -30, -1);
    bar:SetHeight(34);
    bar:EnableMouse(true);
    bar:RegisterForDrag("LeftButton");
    bar:SetScript("OnDragStart", function()
        if not QA.db.locked and not InCombatLockdown() then frame:StartMoving(); end
    end);
    bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); self:SavePosition(frame); end);
    local heading = modern and frame.TitleContainer and frame.TitleContainer.TitleText;
    if heading then heading:SetText(title);
    else heading = self:Label(bar, title, "GameFontNormalLarge"); heading:SetPoint("LEFT", 14, 0); end
    frame.heading = heading;
    local close = frame.CloseButton or CreateFrame("Button", nil, frame, "UIPanelCloseButton");
    if not frame.CloseButton then close:SetPoint("TOPRIGHT", -1, -1); end
    frame.close = close;
    frame:Hide();
    tinsert(UISpecialFrames, name);
    return frame;
end

-- MARK: QuestGuru-inspired split content inside current Blizzard window chrome
function UI:QuestPane(parent, paper)
    local pane = CreateFrame("Frame", nil, parent, "BackdropTemplate");
    pane:SetBackdrop(backdrop);
    pane:SetBackdropColor(paper and 0.77 or 0.025, paper and 0.66 or 0.03, paper and 0.44 or 0.035, 1);
    pane:SetBackdropBorderColor(0.23, 0.20, 0.14, 1);
    if paper then
        pane.paper = pane:CreateTexture(nil, "BACKGROUND", nil, 1);
        pane.paper:SetPoint("TOPLEFT", 1, -1); pane.paper:SetPoint("BOTTOMRIGHT", -1, 1);
        pane.paper:SetTexture("Interface\\QuestFrame\\QuestBG");
        -- QuestBG occupies only the upper-left region of its texture canvas.
        pane.paper:SetTexCoord(0, 0.5859375, 0, 0.65625);
    end
    return pane;
end

function UI:SavePosition(frame)
    local point, _, relativePoint, x, y = frame:GetPoint();
    QA.char.positions[frame.positionKey] = { point = point, relativePoint = relativePoint, x = x, y = y,
        width = frame:GetWidth(), height = frame:GetHeight() };
end

function UI:RestorePosition(frame)
    local position = QA.char.positions[frame.positionKey];
    if type(position) == "table" and type(position.point) == "string"
        and type(position.relativePoint) == "string" and type(position.x) == "number"
        and type(position.y) == "number" then
        local ok = pcall(function()
            frame:ClearAllPoints();
            frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y);
        end);
        if not ok then frame:ClearAllPoints(); frame:SetPoint("CENTER"); end
    end
    frame:SetScale(QA.db.scale);
end

function UI:Resizable(frame, minWidth, minHeight, onResize)
    frame:SetResizable(true);
    if frame.SetResizeBounds then frame:SetResizeBounds(minWidth, minHeight, 1400, 1000); end
    local grip = CreateFrame("Button", nil, frame);
    grip:SetSize(18, 18);
    grip:SetPoint("BOTTOMRIGHT", -2, 2);
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up");
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight");
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not QA.db.locked and not InCombatLockdown() then frame:StartSizing("BOTTOMRIGHT"); end
    end);
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing(); self:SavePosition(frame);
        if onResize then onResize(); end
    end);
    local position = QA.char.positions[frame.positionKey];
    if type(position) == "table" and type(position.width) == "number" and type(position.height) == "number" then
        frame:SetSize(math.max(minWidth, math.min(1400, position.width)),
            math.max(minHeight, math.min(1000, position.height)));
    end
end

function UI:Search(parent, width, callback)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate");
    edit:SetSize(width, 26);
    edit:SetAutoFocus(false);
    edit:SetMaxLetters(120);
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); end);
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); end);
    edit:SetScript("OnTextChanged", function(self) callback(self:GetText()); end);
    return edit;
end

-- MARK: Pooled scrolling rows
-- MARK: Native option controls; setters run only for user changes
function UI:Dropdown(parent, caption, choices, getValue, setValue)
    local row = CreateFrame("Frame", nil, parent); row:SetSize(550, 58);
    row.caption = self:Label(row, caption, "GameFontNormal"); row.caption:SetPoint("TOPLEFT", 0, 0);
    local modern = DropdownButtonMixin ~= nil;
    self.dropdownSerial = (self.dropdownSerial or 0) + 1;
    local dropdown = CreateFrame(modern and "DropdownButton" or "Frame",
        modern and nil or ("QuestSentinelOptionDropdown" .. self.dropdownSerial), row,
        modern and "WowStyle1DropdownTemplate" or "UIDropDownMenuTemplate");
    row.input, row.choices = dropdown, choices;
    dropdown:SetPoint("TOPLEFT", modern and 0 or -16, -21); dropdown:SetWidth(280);
    row.Select = function(_, value) setValue(value); end;
    if modern then
        dropdown:SetupMenu(function(_, root)
            for _, choice in ipairs(choices) do
                local value = choice.value;
                root:CreateRadio(choice.label, function() return getValue() == value; end, function() row:Select(value); end);
            end
        end);
    elseif UIDropDownMenu_Initialize then
        UIDropDownMenu_SetWidth(dropdown, 260);
        UIDropDownMenu_Initialize(dropdown, function()
            for _, choice in ipairs(choices) do
                local value = choice.value;
                local info = UIDropDownMenu_CreateInfo();
                info.text, info.checked = choice.label, getValue() == value;
                info.func = function() row:Select(value); end; UIDropDownMenu_AddButton(info);
            end
        end);
    end
    row.Refresh = function()
        local label = tostring(getValue());
        for _, choice in ipairs(choices) do if choice.value == getValue() then label = choice.label; end end
        if modern then dropdown:OverrideText(label);
        elseif UIDropDownMenu_SetText then UIDropDownMenu_SetText(dropdown, label); end
    end;
    row:Refresh(); return row;
end

function UI:NumberControl(parent, caption, minimum, maximum, step, getValue, setValue)
    local row = CreateFrame("Frame", nil, parent); row:SetSize(550, 64);
    row.caption = self:Label(row, caption, "GameFontNormal"); row.caption:SetPoint("TOPLEFT", 0, 0);
    row.slider = CreateFrame("Slider", nil, row);
    row.slider:SetPoint("TOPLEFT", 0, -27); row.slider:SetSize(360, 18);
    row.slider:SetOrientation("HORIZONTAL");
    row.slider:EnableMouse(true);
    row.track = row.slider:CreateTexture(nil, "BACKGROUND");
    row.track:SetColorTexture(0.3, 0.25, 0.15, 1); row.track:SetHeight(4);
    row.track:SetPoint("LEFT"); row.track:SetPoint("RIGHT");
    row.thumb = row.slider:CreateTexture(nil, "ARTWORK");
    row.thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal"); row.thumb:SetSize(32, 32);
    row.slider:SetThumbTexture(row.thumb);
    row.slider:SetMinMaxValues(minimum, maximum); row.slider:SetValueStep(step);
    if row.slider.SetObeyStepOnDrag then row.slider:SetObeyStepOnDrag(true); end
    if row.slider.Low then row.slider.Low:SetText(tostring(minimum)); end
    if row.slider.High then row.slider.High:SetText(tostring(maximum)); end
    row.input = CreateFrame("EditBox", nil, row, "InputBoxTemplate");
    row.input:SetPoint("LEFT", row.slider, "RIGHT", 24, 0); row.input:SetSize(80, 24); row.input:SetAutoFocus(false);
    local function Commit(value)
        if not value or value ~= value or value == math.huge or value == -math.huge then row:Refresh(); return; end
        value = math.max(minimum, math.min(maximum, minimum + math.floor((value - minimum) / step + 0.5) * step));
        if math.abs(value - getValue()) > 0.000001 then setValue(value); end
        row:Refresh();
    end
    row.Refresh = function()
        row.syncing = true;
        row.slider:SetValue(getValue()); row.input:SetText(step < 1 and string.format("%.2f", getValue()) or tostring(math.floor(getValue() + 0.5)));
        row.syncing = false;
    end;
    row.slider:SetScript("OnValueChanged", function(_, value) if not row.syncing then Commit(value); end end);
    row.input:SetScript("OnEnterPressed", function(field) local value = tonumber(field:GetText()); field:ClearFocus(); Commit(value); end);
    row.input:SetScript("OnEscapePressed", function(field) field:ClearFocus(); row:Refresh(); end);
    row:Refresh(); return row;
end

function UI:Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate");
    local content = CreateFrame("Frame", nil, scroll);
    content:SetSize(100, 1);
    scroll:SetScrollChild(content);
    scroll.content = content;
    scroll.rows = {};
    scroll:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth(math.max(20, width));
    end);
    return scroll;
end

function UI:Render(scroll, entries)
    local content = scroll.content;
    content:SetWidth(math.max(20, scroll:GetWidth()));
    local y = 0;
    for index, entry in ipairs(entries) do
        local row = scroll.rows[index];
        if not row then
            row = CreateFrame("Button", nil, content);
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp");
            row.label = self:Label(row, "", "GameFontHighlightSmall");
            row.label:SetPoint("TOPLEFT", 9, -7);
            row.label:SetPoint("TOPRIGHT", -9, -7);
            row.label:SetJustifyV("TOP");
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD");
            row.selected = row:CreateTexture(nil, "BACKGROUND");
            row.selected:SetAllPoints();
            row.selected:SetColorTexture(0.8, 0.58, 0.12, 0.15);
            row:SetScript("OnClick", function(self, button)
                local data = self.entry;
                if button == "RightButton" and data.onRight then data.onRight();
                elseif button == "LeftButton" and data.onClick then data.onClick(); end
            end);
            row:SetScript("OnEnter", function(self)
                if not self.entry.tooltip then return; end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
                GameTooltip:SetText(self.entry.tooltip, 1, 0.82, 0, 1, true);
                GameTooltip:Show();
            end);
            row:SetScript("OnLeave", function() GameTooltip:Hide(); end);
            row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate");
            row.check:SetSize(22, 22); row.check:SetPoint("TOPLEFT", 0, -3);
            row.check:SetScript("OnClick", function(self)
                if row.entry.onCheck then row.entry.onCheck(self:GetChecked() == true); end
            end);
            scroll.rows[index] = row;
        end
        row.entry = entry;
        row.check:SetShown(entry.onCheck ~= nil); row.check:SetChecked(entry.checked == true);
        row.label:ClearAllPoints();
        local padding = scroll.qaCompact and 3 or 7;
        row.label:SetPoint("TOPLEFT", entry.onCheck and 26 or 9, -padding);
        row.label:SetPoint("TOPRIGHT", -9, -padding);
        row:ClearAllPoints();
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y);
        row:SetWidth(content:GetWidth());
        row.label:SetText(entry.text);
        row.label:SetTextColor(entry.header and 1 or 0.91, entry.header and 0.8 or 0.91, entry.header and 0.3 or 0.88);
        row:SetHeight(math.max(entry.height or (scroll.qaCompact and 21 or 30), row.label:GetStringHeight() + padding * 2));
        row.selected:SetColorTexture(0.8, 0.58, 0.12, scroll.qaCompact and 0.3 or 0.15);
        row.selected:SetShown(entry.selected == true);
        row:Show();
        y = y + row:GetHeight() + (scroll.qaCompact and 0 or 2);
    end
    for index = #entries + 1, #scroll.rows do scroll.rows[index]:Hide(); end
    content:SetHeight(math.max(1, y));
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, y - scroll:GetHeight())));
end
