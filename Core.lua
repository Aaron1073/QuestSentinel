-- QuestSentinel — Angry Goose Inc. (AGI)
-- Core.lua: lifecycle, settings, events and explicit diagnostics.
local addonName, QA = ...;
QA.name = addonName;
QA.version = "0.8.0-dev";
QA.modules = {};
QA.listeners = {};
QA.errors = {};
QA.defaults = {
    inventory = true, questStarters = true, tracker = true, vendorPrompts = true,
    dialogue = true, notifications = false, sound = false,
    locked = false, scale = 1, trackerLines = 24,
    log = true, navigation = true, mapPins = true, minimapPins = true,
    tomtom = true, arrow = true, replaceLog = true, hideNativeTracker = false,
    replaceDialogue = false, skinNative = false, autoTrack = false, removeCompleted = false,
    showLevels = true, showTypes = true, highlightPlayer = true, highlightNPC = true,
    highlightArea = true, fontSize = 13, font = "default", backgroundAlpha = 0.96,
    showBorder = true, objectiveItems = true, questMaterials = true, usableItems = true,
    notifyAccepted = true, notifyProgress = true, notifyObjective = true,
    notifyReady = true, notifyTurnedIn = true, notificationChat = false,
    notificationBanner = true, soundStyle = "peon", social = false,
    tooltip = true, availablePins = true,
    customizeTracker = false, customizeDialogue = false, dialogueScale = 1, dialogueFontSize = 13,
    trackerAutoMinimize = false, trackerAnchorBottom = false, trackerFont = "default",
    trackerFontSize = 12, trackerScale = 1, trackerAlpha = 0.9,
    colorPlayer = "66ccff", colorNPC = "ffcc33", colorArea = "88dd88",
    progressItem = true, progressMob = true, progressUI = true, progressComplete = false,
    progressAccepted = false, progressParty = true,
    progressItemTemplate = "$qlink: $name $done / $needed",
    progressMobTemplate = "$qlink: $name $done / $needed",
    progressUITemplate = "$qlink: $uitext",
    progressCompleteTemplate = "$qlink: $complete",
    progressStartTemplate = "Accepted: $qlink", progressObjectiveFormat = "",
    progressSound1Enabled = true, progressSound2Enabled = true, progressSound3Enabled = true,
    progressSound1 = "558118", progressSound2 = "558137", progressSound3 = "558132",
};

-- MARK: Diagnostics and safe values
function QA:Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffcc33QuestSentinel:|r " .. tostring(message));
    end
end

function QA:IsPublic(value)
    return not (issecretvalue and issecretvalue(value));
end

function QA:Text(value, fallback)
    if self:IsPublic(value) and type(value) == "string" then return value; end
    return fallback or "";
end

function QA:Number(value, fallback)
    if self:IsPublic(value) and type(value) == "number" then return value; end
    return fallback or 0;
end

function QA:Warn(key, message)
    if self.errors[key] then return; end
    self.errors[key] = message;
    self:Print(message);
end

function QA:Run(label, callback, ...)
    local ok, result = pcall(callback, ...);
    if not ok then self:Warn(label, label .. ": " .. self:Text(result, "operation failed")); end
    return ok, result;
end

-- MARK: Event routing
local events = CreateFrame("Frame");
QA.eventFrame = events;
function QA:On(event, owner, callback)
    if not self.listeners[event] then
        self.listeners[event] = {};
        if event:sub(1, 14) ~= "QUESTSENTINEL_" then
            local ok = pcall(events.RegisterEvent, events, event);
            if not ok then self:Warn(event, "Unsupported event: " .. event); end
        end
    end
    table.insert(self.listeners[event], { owner = owner, callback = callback });
end

function QA:Emit(event, ...)
    for _, listener in ipairs(self.listeners[event] or {}) do
        self:Run(event .. "/" .. listener.owner, listener.callback, ...);
    end
end

function QA:Register(name, module)
    self[name] = module;
    table.insert(self.modules, { name = name, module = module });
end

function QA:RefreshSettings()
    self:Emit("QUESTSENTINEL_SETTINGS_CHANGED");
end

-- MARK: Saved variables and startup
local function Initialize()
    QuestSentinelDB = type(QuestSentinelDB) == "table" and QuestSentinelDB
        or (type(QuestAgentDB) == "table" and QuestAgentDB or {});
    QuestSentinelCharacterDB = type(QuestSentinelCharacterDB) == "table" and QuestSentinelCharacterDB
        or (type(QuestAgentCharacterDB) == "table" and QuestAgentCharacterDB or {});
    local legacyLoaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("QuestAgent");
    if not legacyLoaded then QuestAgentDB, QuestAgentCharacterDB = nil, nil;
    else QA:Warn("Legacy addon", "Disable the old QuestAgent addon while using QuestSentinel."); end
    QA.char = QuestSentinelCharacterDB;
    QA.account = QuestSentinelDB;
    QA.char.settings = type(QA.char.settings) == "table" and QA.char.settings or {};
    -- Preserve numeric sound IDs from older profiles before validating string defaults.
    for _, profile in ipairs({ QA.account, QA.char.settings }) do
        for _, key in ipairs({ "progressSound1", "progressSound2", "progressSound3" }) do
            if type(profile[key]) == "number" then profile[key] = tostring(profile[key]); end
        end
    end
    QA.db = QA.char.characterSettings and QA.char.settings or QA.account;
    for key, value in pairs(QA.defaults) do
        if type(QA.db[key]) ~= type(value) then QA.db[key] = value; end
    end
    QA.db.scale = math.max(0.75, math.min(1.5, QA.db.scale));
    QA.db.trackerLines = math.max(8, math.min(60, math.floor(QA.db.trackerLines)));
    QA.db.fontSize = math.max(9, math.min(24, QA.db.fontSize));
    QA.db.trackerFontSize = math.max(9, math.min(24, QA.db.trackerFontSize));
    QA.db.backgroundAlpha = math.max(0, math.min(1, QA.db.backgroundAlpha));
    QA.char.tracked = type(QA.char.tracked) == "table" and QA.char.tracked or {};
    QA.char.collapsed = type(QA.char.collapsed) == "table" and QA.char.collapsed or {};
    QA.char.history, QA.char.abandoned, QA.char.snapshots = nil, nil, nil;
    QA.account.characters = nil;
    QA.account.history, QA.char.settings.history = nil, nil;
    QA.char.positions = type(QA.char.positions) == "table" and QA.char.positions or {};
    -- MARK: Migrate only retired replacement behaviour and known old factory values
    for _, profile in ipairs({ QA.account, QA.char.settings }) do
        if (profile == QA.account or next(profile)) and not profile.nativeUIVersion then
            profile.hideNativeTracker, profile.replaceDialogue, profile.removeCompleted = false, false, false;
            profile.customizeTracker, profile.customizeDialogue, profile.skinNative = false, false, false;
            if tostring(profile.progressSound1) == "888" and tostring(profile.progressSound2) == "618" and tostring(profile.progressSound3) == "888" then
                profile.progressSound1, profile.progressSound2, profile.progressSound3 = "558118", "558137", "558132";
            end
            for _, key in ipairs({ "progressItemTemplate", "progressMobTemplate" }) do
                if profile[key] == "$qlink: $name $done/$needed" then profile[key] = "$qlink: $name $done / $needed"; end
            end
            profile.nativeUIVersion = 1;
        end
    end
    QA.db.schema = 1;
    for _, entry in ipairs(QA.modules) do
        if entry.module.Initialize then
            QA:Run("Initialize/" .. entry.name, entry.module.Initialize, entry.module);
        end
    end
    QA.ready = true;
    QA:Print(QA.version .. " loaded. /qs opens your quest log.");
end

events:RegisterEvent("ADDON_LOADED");
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" and (...) == addonName then Initialize(); end
    if QA.ready then QA:Emit(event, ...); end
end);

-- MARK: Commands — no Blizzard bindings or functions replaced
SLASH_QUESTSENTINEL1 = "/qs";
SLASH_QUESTSENTINEL2 = "/questsentinel";
SLASH_QUESTSENTINEL3 = "/qa";
SLASH_QUESTSENTINEL4 = "/questagent";
SlashCmdList.QUESTSENTINEL = function(message)
    if not QA.ready then return; end
    local command = (message or ""):lower():match("^%s*(.-)%s*$");
    if command == "settings" then
        QA.Settings:Toggle();
    elseif command == "tracker" then
        QA.Tracker:Toggle();
    elseif command == "lock" then
        QA.db.locked = not QA.db.locked;
        QA:RefreshSettings();
    elseif command == "status" then
        local version, build, _, interface = GetBuildInfo();
        QA:Print("Client " .. QA:Text(version, "unknown") .. " / " .. QA:Text(build, "unknown")
            .. " / Interface " .. tostring(QA:Number(interface)));
        QA:Print("Progression: " .. (QA.Progression.available and "active" or "unavailable")
            .. ". Live quest listing: " .. (C_QuestLog and "available" or "unavailable"));
        QA:Print("TomTom: " .. (TomTom and "detected" or "not installed (built-in navigation available)"));
        local count = 0;
        for key, errorText in pairs(QA.errors) do count = count + 1; QA:Print(key .. " — " .. errorText); end
        QA:Print(tostring(count) .. " diagnostic warning(s).");
    elseif command == "clear" and QA.Navigation then
        QA.Navigation:Clear();
    elseif command == "native" then
        if not InCombatLockdown() and ToggleQuestLog then
            QA.nativeOpening = true;
            QA:Run("Native quest log", ToggleQuestLog);
            QA.nativeOpening = false;
        end
    elseif command == "help" then
        QA:Print("/qs | settings | tracker | lock | status | clear | native | quest <ID>");
    elseif command:match("^quest%s") or command == "quest" then
        QA.Progression:CompletedQuestByID(command:match("^quest%s+(%d+)$"));
    else
        if QA.db.log then QA.Log:Toggle(); else QA:Print("Enable the QuestSentinel log in /qs settings."); end
    end
end;

-- MARK: Bindings are declared separately; native override is reversible and opt-out
BINDING_HEADER_QUESTSENTINEL = "QuestSentinel";
BINDING_NAME_QUESTSENTINEL_TOGGLE = "Toggle QuestSentinel quest log";
BINDING_NAME_QUESTSENTINEL_SETTINGS = "Open QuestSentinel settings";
BINDING_NAME_QUESTSENTINEL_TRACKER = "Toggle Blizzard objective tracker";
