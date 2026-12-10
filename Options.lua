-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestSettings.lua: persistent module switches and window configuration.
local _, QA = ...;
local Settings = { checks = {} };
QA:Register("Settings", Settings);

-- MARK: Settings UI
function Settings:Sync()
    for key, check in pairs(self.checks) do
        local value = QA.db[key] == true;
        if key == "autoTrack" and GetCVarBool then value = GetCVarBool("autoQuestWatch"); end
        check:SetChecked(value);
    end
    if self.profile then self.profile:Refresh(); end
    local signature = table.concat({ tostring(QA.db.progressSound1), tostring(QA.db.progressSound2), tostring(QA.db.progressSound3) }, "|");
    if self.soundProfile ~= QA.db or self.soundSignature ~= signature then
        QA.db.soundStyle = QA.Progression:SoundSet(); self.soundProfile, self.soundSignature = QA.db, signature;
    end
    for _, control in ipairs(self.values or {}) do control:Refresh(); end
    for _, field in ipairs(self.textFields or {}) do
        if not field.HasFocus or not field:HasFocus() then field:SetText(QA.db[field.key] or ""); end
    end
end

function Settings:Color(key)
    local previous = QA.db[key];
    if not ColorPickerFrame or not ColorPickerFrame.SetupColorPickerAndShow then
        QA:Print("The native colour picker is unavailable on this client."); return;
    end
    local hex = previous:match("^%x%x%x%x%x%x$") and previous or "ffcc33";
    ColorPickerFrame:SetupColorPickerAndShow({ r = tonumber(hex:sub(1, 2), 16) / 255,
        g = tonumber(hex:sub(3, 4), 16) / 255, b = tonumber(hex:sub(5, 6), 16) / 255,
        swatchFunc = function()
            local r, g, b = ColorPickerFrame:GetColorRGB();
            QA.db[key] = string.format("%02x%02x%02x", r * 255, g * 255, b * 255); QA:RefreshSettings();
        end,
        cancelFunc = function() QA.db[key] = previous; QA:RefreshSettings(); end });
end

function Settings:Page(name)
    self.page = name;
    for _, control in ipairs(self.controls) do control:SetShown(control.page == name); end
    self.scroll.content:SetHeight(self.heights[name] or 500);
    self.scroll:SetVerticalScroll(0); self:Sync();
    self.pageTitle:SetText(name);
    local entries = {};
    for _, category in ipairs(self.categories) do
        local key = category;
        entries[#entries + 1] = { text = category, selected = category == name, onClick = function() self:Page(key); end };
    end
    QA.UI:Render(self.categoryScroll, entries);
    self.messageHelp:SetShown(name == "Alerts");
end

function Settings:Initialize()
    self.frame = QA.UI:Window("QuestSentinelSettingsFrame", "QuestSentinel — Options", 1000, 640, "settings", true);
    QA.UI:RestorePosition(self.frame);
    self.controls, self.heights, self.values, self.textFields = {}, {}, {}, {};
    -- MARK: Reuse the journal's category/detail split for options
    self.categories = {};
    self.leftPane = QA.UI:QuestPane(self.frame, false);
    self.leftPane:SetPoint("TOPLEFT", 14, -48); self.leftPane:SetPoint("BOTTOMLEFT", 14, 58); self.leftPane:SetWidth(200);
    self.categoryScroll = QA.UI:Scroll(self.leftPane);
    self.categoryScroll:SetPoint("TOPLEFT", 6, -10); self.categoryScroll:SetPoint("BOTTOMRIGHT", -28, 10);
    self.rightPane = QA.UI:QuestPane(self.frame, false);
    self.rightPane:SetPoint("TOPLEFT", self.leftPane, "TOPRIGHT", 12, 0);
    self.rightPane:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -14, 58);
    self.pageTitle = QA.UI:Label(self.rightPane, "", "GameFontNormalLarge");
    self.pageTitle:SetPoint("TOPLEFT", 14, -12);
    self.messageHelp = QA.UI:Button(self.rightPane, "Message help", 115, function() self.scroll:SetVerticalScroll(self.helpY or 0); end);
    self.messageHelp:SetPoint("TOPRIGHT", -12, -8);
    self.scroll = QA.UI:Scroll(self.rightPane);
    self.scroll:SetPoint("TOPLEFT", 6, -44); self.scroll:SetPoint("BOTTOMRIGHT", -29, 12);
    local pages = {
        { "Modules", { { "log", "Quest log" }, 
            { "locked", "Lock quest-log and options windows" },
            { "replaceLog", "Use QuestSentinel for the quest-log key binding" },
            { "customizeTracker", "Apply appearance options to Blizzard's tracker" },
            { "customizeDialogue", "Apply appearance options to Blizzard's NPC windows" },
            { "dialogue", "Enhance Blizzard quest text with levels, highlights and NPC coordinates" },
            { "autoTrack", "Blizzard automatically watches new quests" },
            { "removeCompleted", "Automatically untrack quests with completed objectives (optional)" } } },
        { "Display", { { "showLevels", "Show quest levels" }, { "showTypes", "Show quest type tags" },
            { "showBorder", "Window borders" }, { "highlightPlayer", "Highlight player name in quest text" },
            { "highlightNPC", "Highlight current NPC name" }, { "highlightArea", "Highlight the current area name" } } },
        { "Navigation", { { "navigation", "Enable quest navigation" }, { "tomtom", "Use TomTom when installed" },
            { "arrow", "Use TomTom arrow when installed" }, { "mapPins", "World-map quest pins" },
            { "minimapPins", "Minimap quest pins" }, { "availablePins", "Show available quest locations supplied by Blizzard" } } },
        { "Inventory", { { "inventory", "Yellow quest-item highlights" }, { "questStarters", "Highlight quest-starting items" },
            { "questMaterials", "Highlight active quest materials and known prerequisites" },
            { "usableItems", "Highlight quest-use items" },
            { "tooltip", "Quest context in item and unit tooltips" },
            { "vendorPrompts", "Prompt when a vendor stocks required quest items" } } },
        { "Alerts", { { "notifications", "Enable quest announcements" }, { "notificationChat", "Print notifications to chat" },
            { "notificationBanner", "Show on-screen notifications" }, { "notifyAccepted", "Quest accepted" },
            { "notifyProgress", "Objective progress (provider)" }, { "notifyObjective", "Objective completed (provider)" },
            { "notifyReady", "Ready for turn-in (provider)" }, { "notifyTurnedIn", "Quest turned in" },
            { "sound", "Play quest progress sounds" },
            { "progressItem", "Item announcement template" }, { "progressMob", "Mob announcement template" },
            { "progressUI", "Other objective announcement template" },
            { "progressComplete", "Quest-ready announcement template" }, { "progressAccepted", "Delayed acceptance announcements" },
            { "progressParty", "Send progression announcements to the current group" },
            { "progressSound1Enabled", "Progress sound" }, { "progressSound2Enabled", "Objective-complete sound" },
            { "progressSound3Enabled", "All-objectives-complete sound" } } },
        { "Integration", { { "social", "Exchange quest presence with party/guild QuestSentinel users" } } },
    };
    for pageIndex, page in ipairs(pages) do
        local pageName = page[1];
        self.categories[#self.categories + 1] = pageName;
        for index, option in ipairs(page[2]) do
        local key = option[1];
        local check = CreateFrame("CheckButton", nil, self.scroll.content, "UICheckButtonTemplate");
        check:SetSize(26, 26);
        check:SetPoint("TOPLEFT", 8, -8 - (index - 1) * 34);
        local label = QA.UI:Label(check, option[2]);
        label:SetPoint("LEFT", check, "RIGHT", 5, 0); label:SetWidth(520);
        check:SetScript("OnClick", function(self)
            if key == "autoTrack" then
                if SetCVar then SetCVar("autoQuestWatch", self:GetChecked() and "1" or "0"); end
            else QA.db[key] = self:GetChecked() == true; end
            QA:RefreshSettings();
        end);
        self.checks[key] = check;
        check.page = pageName; self.controls[#self.controls + 1] = check;
        end
        self.heights[pageName] = #page[2] * 34 + 20;
    end
    -- MARK: Choice dropdowns and continuous numeric controls
    local function AddValue(page, key, caption, choices, minimum, maximum, step, factor)
        local control;
        local function Get() return QA.db[key] * (factor or 1); end
        local function Set(value) QA.db[key] = value / (factor or 1); QA:RefreshSettings(); end
        if choices then
            control = QA.UI:Dropdown(self.scroll.content, caption, choices, function() return QA.db[key]; end, function(value)
                if key == "soundStyle" then QA.Progression:ApplySoundSet(value);
                else QA.db[key] = value; end
                QA:RefreshSettings();
            end);
        else control = QA.UI:NumberControl(self.scroll.content, caption, minimum, maximum, step, Get, Set); end
        control.key, control.page = key, page; control:SetPoint("TOPLEFT", 16, -self.heights[page]);
        self.heights[page] = self.heights[page] + control:GetHeight() + 8;
        self.controls[#self.controls + 1] = control; self.values[#self.values + 1] = control;
    end
    local fonts = { { value = "default", label = "Default" }, { value = "sans", label = "Sans serif" }, { value = "serif", label = "Serif" } };
    AddValue("Display", "font", "Quest-log font", fonts);
    AddValue("Display", "fontSize", "Quest-log font size", nil, 9, 24, 1);
    AddValue("Display", "scale", "Window scale (%)", nil, 75, 150, 1, 100);
    AddValue("Display", "backgroundAlpha", "Window opacity (%)", nil, 0, 100, 1, 100);
    AddValue("Display", "trackerFont", "Tracker font", fonts);
    AddValue("Display", "trackerFontSize", "Tracker font size", nil, 9, 24, 1);
    AddValue("Display", "trackerScale", "Tracker scale (%)", nil, 75, 150, 1, 100);
    AddValue("Display", "trackerAlpha", "Blizzard tracker opacity (%)", nil, 0, 100, 1, 100);
    AddValue("Display", "dialogueScale", "Blizzard NPC window scale (%)", nil, 75, 150, 1, 100);
    AddValue("Display", "dialogueFontSize", "Blizzard quest text size", nil, 9, 24, 1);
    local presets = {};
    for _, preset in ipairs(QA.Progression.soundSets) do presets[#presets + 1] = { value = preset.key, label = preset.label }; end
    presets[#presets + 1] = { value = "custom", label = "Custom" };
    AddValue("Alerts", "soundStyle", "Sound set", presets);
    for _, option in ipairs({
        { "progressItemTemplate", "Item text" }, { "progressMobTemplate", "Mob text" },
        { "progressUITemplate", "Other objective text" }, { "progressCompleteTemplate", "Quest-ready text" },
        { "progressStartTemplate", "Accepted text" }, { "progressObjectiveFormat", "Event completion format (blank = Blizzard)" },
        { "progressSound1", "Progress sound ID or .ogg/.mp3 path" },
        { "progressSound2", "Objective-complete sound ID or path" },
        { "progressSound3", "All-objectives-complete sound ID or path" },
    }) do
        local key = option[1];
        local field = CreateFrame("EditBox", nil, self.scroll.content, "InputBoxTemplate");
        field:SetSize(540, 25); field:SetAutoFocus(false); field:SetMaxLetters(600);
        local heading = QA.UI:Label(self.scroll.content, option[2] .. " (Enter to save)", "GameFontDisableSmall");
        heading:SetPoint("TOPLEFT", 16, -self.heights.Alerts);
        field:SetPoint("TOPLEFT", 21, -self.heights.Alerts - 20);
        field.key, field.page, heading.page = key, "Alerts", "Alerts";
        field:SetScript("OnEnterPressed", function(self)
            local value = self:GetText();
            if key:match("^progressSound[123]$") then
                value = value:match("^%s*(.-)%s*$");
                local number = tonumber(value);
                if number and number > 0 and number == math.floor(number) then value = string.format("%d", number);
                elseif value ~= "" and not value:lower():match("%.ogg$") and not value:lower():match("%.mp3$") then
                    QA:Print("Enter a positive sound ID, an .ogg/.mp3 path, or leave the field blank for silence."); return;
                end
            end
            QA.db[key] = value; self:ClearFocus(); QA:RefreshSettings();
        end);
        field:SetScript("OnEscapePressed", function(self) self:SetText(QA.db[key]); self:ClearFocus(); end);
        self.textFields[#self.textFields + 1] = field;
        self.controls[#self.controls + 1] = heading; self.controls[#self.controls + 1] = field;
        self.heights.Alerts = self.heights.Alerts + 60;
    end
    -- MARK: Announcement help and an explicit sound check
    self.helpY = self.heights.Alerts;
    local help = QA.UI:Label(self.scroll.content,
        "Announcement placeholders\n\n"
        .. "$qlink — quest title with difficulty colour\n$questTitle — plain quest title\n"
        .. "$name — objective name\n$done — current count\n$needed — required count\n$numleft — remaining count\n"
        .. "$uitext — Blizzard's original progress message\n$complete — localized Complete text\n\n"
        .. "Example: $qlink: $name $done / $needed ($numleft left)\n"
        .. "Example output: [Gather supplies]: Supplies 2 / 5 (3 left)\n\n"
        .. "Accepted messages have no objective counts. Unknown placeholders remain unchanged. "
        .. "Press Enter to save each message. Group announcements require the group-sharing option.\n\n"
        .. "Sound sets fill in all three sound IDs. Editing an ID selects Custom when it no longer matches a set. "
        .. "Sounds require Play quest progress sounds and the relevant progress sound checkbox. "
        .. "888 and 618 are SoundKit IDs; other numbers are sound file IDs. Full .ogg/.mp3 paths also work. "
        .. "Sounds use WoW's Master channel, which must be enabled.", "GameFontHighlight");
    help:SetWidth(540); help:SetPoint("TOPLEFT", 16, -self.helpY); help.page = "Alerts";
    self.controls[#self.controls + 1] = help;
    self.heights.Alerts = self.helpY + help:GetStringHeight() + 24;
    local testSound = QA.UI:Button(self.scroll.content, "Test progress sound", 180, function()
        if QA.db.sound then QA.Progression:PlayFile(QA.db.progressSound1);
        else QA:Print("Enable notification sounds first."); end
    end);
    testSound:SetPoint("TOPLEFT", 16, -self.heights.Alerts); testSound.page = "Alerts";
    self.controls[#self.controls + 1] = testSound; self.heights.Alerts = self.heights.Alerts + 40;
    for _, option in ipairs({ { "colorPlayer", "Player highlight color" }, { "colorNPC", "NPC highlight color" }, { "colorArea", "Area highlight color" } }) do
        local key = option[1];
        local button = QA.UI:Button(self.scroll.content, option[2], 310, function() self:Color(key); end);
        button.page = "Display"; button:SetPoint("TOPLEFT", 15, -self.heights.Display);
        self.heights.Display = self.heights.Display + 34; self.controls[#self.controls + 1] = button;
    end
    local note = QA.UI:Label(self.scroll.content,
        "TomTom is optional. The built-in arrow and Blizzard navigation work independently.\n\n"
        .. "Party/guild sharing is opt-in and exchanges quest IDs only.\n\n"
        .. "QuestSentinelAPI provides callbacks for compatible addon bridges. The built-in progression module uses your GameTweaks code.", "GameFontDisableSmall");
    note:SetPoint("TOPLEFT", 15, -70); note:SetWidth(555); note.page = "Integration";
    self.controls[#self.controls + 1] = note; self.heights.Integration = 300;
    local status = QA.UI:Button(self.frame, "Print diagnostics", 145, function() SlashCmdList.QUESTSENTINEL("status"); end);
    status:SetPoint("BOTTOMLEFT", 24, 18);
    local log = QA.UI:Button(self.frame, "Quest log", 110, function() QA.Log.frame:Show(); end);
    log:SetPoint("LEFT", status, "RIGHT", 10, 0);
    self.profile = QA.UI:Dropdown(self.frame, "Profile", { { value = "account", label = "Account" }, { value = "character", label = "Character" } },
        function() return QA.char.characterSettings and "character" or "account"; end, function(scope)
        if InCombatLockdown() then QA:Print("Switch profiles after combat."); return; end
        QA.char.characterSettings = scope == "character";
        if QA.char.characterSettings and not next(QA.char.settings) then
            QA.char.settings.nativeUIVersion = 1;
            for key, value in pairs(QA.defaults) do
                if QA.db[key] ~= nil then QA.char.settings[key] = QA.db[key]; else QA.char.settings[key] = value; end
            end
        end
        QA.db = QA.char.characterSettings and QA.char.settings or QA.account;
        for key, value in pairs(QA.defaults) do if type(QA.db[key]) ~= type(value) then QA.db[key] = value; end end
        QA:RefreshSettings();
    end);
    self.profile:SetSize(280, 54); self.profile.input:SetWidth(170);
    self.profile:SetPoint("BOTTOMRIGHT", -24, 6);
    QA.UI:Resizable(self.frame, 900, 520);
    -- MARK: Options and quest content are mutually exclusive, with a return path
    self.frame:SetScript("OnShow", function()
        self.returnToLog = QA.Log.frame:IsShown(); QA.Log.frame:Hide(); self:Sync();
    end);
    self.frame:SetScript("OnHide", function()
        local restore = self.returnToLog; self.returnToLog = false;
        if restore and QA.db.log then QA.Log.frame:Show(); end
    end);
    QA:On("QUESTSENTINEL_SETTINGS_CHANGED", "Settings", function()
        self.frame:SetScale(QA.db.scale); self:Sync();
    end);
    self:Page("Modules");
end

function Settings:Toggle()
    self.frame:SetShown(not self.frame:IsShown());
end
