-- QuestSentinel ΓÇö Angry Goose Inc. (AGI)
-- Progression.lua: Aaron's GameTweaks quest progression, adapted to QuestSentinel.
local _, QA = ...;
local Progression = { provider = nil, available = false };
QA:Register("Progression", Progression);

-- MARK: Provider contract
-- A provider supplies GetObjectives(self, questID) -> array, ready.
-- Each objective: { text = string, complete = boolean }.
-- ready=false means no result yet. Never substitute made-up live progress.
-- Optional GetStatus(self, questID) -> "active", "ready", "failed" or nil.
-- Optional Initialize(self, QA). Call QA.Progression:Changed(questID) after updates.
function Progression:SetProvider(provider)
    assert(type(provider) == "table" and type(provider.GetObjectives) == "function",
        "QuestSentinel progression provider requires GetObjectives");
    self.provider = provider;
    self.available = true;
    QA:Emit("QUESTSENTINEL_PROGRESSION_RESET");
    if provider.Initialize then QA:Run("Progression/provider", provider.Initialize, provider, QA); end
    self:Changed();
end

-- MARK: Stable consumer interface
function Progression:GetObjectives(questID)
    if not self.provider then return {}, false; end
    local ok, objectives, ready = pcall(self.provider.GetObjectives, self.provider, questID);
    if not ok then
        QA:Warn("Progression/objectives", "Progression provider failed; see your adapter code.");
        return {}, false;
    end
    if type(objectives) ~= "table" or not QA:IsPublic(ready) or ready ~= true then return {}, false; end
    return objectives, true;
end

function Progression:GetStatus(questID)
    if not self.provider or not self.provider.GetStatus then return nil; end
    local ok, status = pcall(self.provider.GetStatus, self.provider, questID);
    if ok and QA:IsPublic(status) and (status == "active" or status == "ready" or status == "failed") then
        return status;
    end
    return nil;
end

function Progression:Changed(questID)
    QA:Emit("QUESTSENTINEL_PROGRESSION_CHANGED", questID);
end

-- MARK: GameTweaks source adapter ΓÇö no Ace timer, GameTweaks database or L dependency
local Adapter = { handlesNotifications = true, overrides = {} };
Progression.builtin = Adapter;

-- MARK: Extensible objective and UI message patterns (priority order)
Progression.patterns = {
    ui = {
        { pattern = "^(.-):%s*(%d+)%s*/%s*(%d+)$", order = "name_first" },
        { pattern = "^(.-)%s+%((%d+)%s*/%s*(%d+)%)$", order = "name_first" },
        { pattern = "^(.-)%s+(%d+)%s*/%s*(%d+)$", order = "name_first" },
        { pattern = "^(%d+)%s*/%s*(%d+)%s+(.-)$", order = "count_first" },
    },
    board = {
        { pattern = "^(.-):%s*%d+%s*/%s*%d+$" },
        { pattern = "^%d+%s*/%s*%d+%s+(.-)$" },
        { pattern = "^(.-)%s+%(%d+%s*/%s*%d+%)$" },
        { pattern = "^(.-)%s+%d+%s*/%s*%d+$" },
    },
};

function Adapter:FetchRegEx(kind, value, questID)
    if kind == "ui" and QA:IsPublic(value) and type(value) == "string" then
        for _, rule in ipairs(Progression.patterns.ui) do
            local name, done, needed;
            if rule.order == "count_first" then
                done, needed, name = value:match(rule.pattern);
            else
                name, done, needed = value:match(rule.pattern);
            end
            if name then
                name = name:match("^%s*(.-)%s*$");
                if name ~= "" then return name, tonumber(done), tonumber(needed); end
            end
        end
    elseif kind == "board" and C_QuestLog.GetQuestObjectives then
        local objectives = C_QuestLog.GetQuestObjectives(questID);
        local objective = objectives and objectives[value];
        if not objective or not QA:IsPublic(objective.text) or type(objective.text) ~= "string"
            or not QA:IsPublic(objective.type) or not QA:IsPublic(objective.finished)
            or not QA:IsPublic(objective.numFulfilled) or not QA:IsPublic(objective.numRequired) then return; end
        local description = objective.text;
        local name;
        for _, rule in ipairs(Progression.patterns.board) do
            local matched = description:match(rule.pattern);
            if matched then
                matched = matched:match("^%s*(.-)%s*$");
                if matched ~= "" then name = matched; break; end
            end
        end
        name = name or description;
        return description, objective.type, name, objective.numFulfilled, objective.numRequired, objective.finished;
    end
end

function Adapter:GetObjectives(questID)
    if not C_QuestLog.GetQuestObjectives then return {}, false; end
    local objectives = C_QuestLog.GetQuestObjectives(questID);
    if type(objectives) ~= "table" then return {}, false; end
    local rows = {};
    for index, objective in ipairs(objectives) do
        local text, kind, name, done, needed, finished = self:FetchRegEx("board", index, questID);
        if not text then return {}, false; end
        local override = self.overrides[questID] and self.overrides[questID][index];
        if override then
            if time() - override.timestamp > 2 or (done == override.done and finished == override.finished) then
                self.overrides[questID][index] = nil;
            else
                done, finished = override.done, override.finished;
                if type(needed) == "number" then
                    if text:match("^%d+%s*/%s*%d+%s+") then text = done .. "/" .. needed .. " " .. name;
                    else text = name .. ": " .. done .. "/" .. needed; end
                end
            end
        end
        rows[#rows + 1] = { text = text, complete = finished == true, kind = kind,
            numDone = done, numNeeded = needed, name = name,
            itemID = kind == "item" and QA:IsPublic(objective.objectID) and QA:Number(objective.objectID) or nil };
        if kind == "item" and QA:IsPublic(objective.objectID) and type(objective.objectID) == "number"
            and objective.objectID > 0 and QA.Items then
            QA.Items:AddRelation(questID, objective.objectID, "Quest objective");
        end
    end
    return rows, true;
end

function Adapter:GetStatus(questID)
    if C_QuestLog.IsFailed then
        local failed = C_QuestLog.IsFailed(questID);
        if not QA:IsPublic(failed) then return nil; end
        if failed then return "failed"; end
    end
    if C_QuestLog.IsComplete then
        local complete = C_QuestLog.IsComplete(questID);
        if not QA:IsPublic(complete) then return nil; end
        if complete then return "ready"; end
    end
    local rows, available = self:GetObjectives(questID);
    if not available then return nil; end
    if #rows > 0 then
        local complete = true;
        for _, row in ipairs(rows) do if not row.complete then complete = false; break; end end
        if complete then return "ready"; end
    end
    return "active";
end

-- MARK: Preserve the supplied announcement tokens, including literal percent signs
function Adapter:Format(template, done, needed, name, title, message, questID, level)
    done, needed = QA:Number(done), QA:Number(needed);
    title, message = QA:Text(title, "Quest #" .. questID), QA:Text(message);
    local color = GetQuestDifficultyColor and GetQuestDifficultyColor(QA:Number(level)) or { r = 1, g = 1, b = 0 };
    local rich = string.format("|cff%02x%02x%02x[%s]|r", color.r * 255, color.g * 255, color.b * 255, title);
    local values = { done = tostring(done), needed = tostring(needed), numleft = tostring(needed - done),
        name = QA:Text(name, "0"), questTitle = title, uitext = message,
        complete = COMPLETE or "Complete", qlink = rich };
    return QA:Text(template):gsub("%$([%a]+)", function(token) return values[token] or ("$" .. token); end);
end

-- MARK: Presets write the same three IDs used by the supplied playback function
Progression.soundSets = {
    { key = "peon", label = "Peasant / Peon (original)", ids = { "558118", "558137", "558132" } },
    { key = "classic", label = "Classic", ids = { "888", "618", "888" } },
    { key = "chimes", label = "Chimes", ids = { "618", "618", "618" } },
    { key = "quiet", label = "Silent", ids = { "", "", "" } },
};
function Progression:SoundSet()
    for _, preset in ipairs(self.soundSets) do
        local match = true;
        for index = 1, 3 do if tostring(QA.db["progressSound" .. index]) ~= preset.ids[index] then match = false; end end
        if match then return preset.key; end
    end
    return "custom";
end
function Progression:ApplySoundSet(key)
    for _, preset in ipairs(self.soundSets) do
        if preset.key == key then
            for index = 1, 3 do QA.db["progressSound" .. index] = preset.ids[index]; end
        end
    end
    QA.db.soundStyle = key;
end

-- The two IDs are SoundKits in the original code; other numbers are file IDs.
local soundKits = { [888] = true, [618] = true };
function Progression:PlayFile(sound)
    if not QA:IsPublic(sound) then return; end
    local numeric = tonumber(sound);
    if numeric then
        if soundKits[numeric] then PlaySound(numeric, "Master");
        elseif PlaySoundFile then PlaySoundFile(numeric, "Master"); end
    elseif type(sound) == "string" then
        local extension = sound:sub(-4):lower();
        if (extension == ".mp3" or extension == ".ogg") and PlaySoundFile then PlaySoundFile(sound, "Master"); end
    end
end

function Adapter:UIMsg(message)
    if QA.Progression.provider ~= self or not QA:IsPublic(message) or type(message) ~= "string" then return; end
    local uiName, uiDone, uiNeeded = self:FetchRegEx("ui", message);
    local entries = QA:Number(C_QuestLog.GetNumQuestLogEntries());
    for logIndex = 1, entries do
        local info = C_QuestLog.GetInfo(logIndex);
        if info and QA:IsPublic(info.isHeader) and not info.isHeader and QA:IsPublic(info.questID) and info.questID then
            local objectives = C_QuestLog.GetQuestObjectives(info.questID);
            if objectives and #objectives > 0 then
                local matched, allComplete, readyData = false, true, true;
                local matchedDone, matchedNeeded, matchedName, template, sound, category;
                for index = 1, #objectives do
                    local description, kind, name, done, needed, finished = self:FetchRegEx("board", index, info.questID);
                    if not description then readyData = false; break; end
                    local objectiveDone = finished == true;
                    if kind == "item" or kind == "monster" or kind == "object" or kind == "player" or kind == "reputation" then
                        if uiName == name and uiNeeded == needed then
                            matched, matchedDone, matchedNeeded, matchedName = true, uiDone, needed, name;
                            objectiveDone = uiDone == needed;
                            category = objectiveDone and "Objective" or "Progress";
                            if objectiveDone then sound = QA.db.progressSound2Enabled and QA.db.progressSound2;
                            else sound = QA.db.progressSound1Enabled and QA.db.progressSound1; end
                            local normalized = kind == "object" and "item" or kind;
                            if normalized == "item" and QA.db.progressItem then template = QA.db.progressItemTemplate;
                            elseif normalized == "monster" and QA.db.progressMob then template = QA.db.progressMobTemplate;
                            elseif QA.db.progressUI then template = QA.db.progressUITemplate; end
                            self.overrides[info.questID] = self.overrides[info.questID] or {};
                            self.overrides[info.questID][index] = { done = uiDone, finished = objectiveDone, timestamp = time() };
                        end
                    elseif kind == "event" or kind == "log" then
                        local format = QA.db.progressObjectiveFormat;
                        if format == "" then format = ERR_QUEST_OBJECTIVE_COMPLETE_S; end
                        local matches = type(format) == "string" and format:find("%%s")
                            and message == string.format(format, description or name or "");
                        if matches then
                            matched, objectiveDone, matchedDone, matchedNeeded, matchedName = true, true, 1, 1, description;
                            category = "Objective"; sound = QA.db.progressSound2Enabled and QA.db.progressSound2;
                            if QA.db.progressUI then template = QA.db.progressUITemplate; end
                            self.overrides[info.questID] = self.overrides[info.questID] or {};
                            self.overrides[info.questID][index] = { done = 1, finished = true, timestamp = time() };
                        end
                    end
                    if not objectiveDone then allComplete = false; end
                end
                if matched and readyData then
                    if allComplete then
                        category = "Ready";
                        if QA.db.progressSound3Enabled then sound = QA.db.progressSound3; end
                        if QA.db.progressComplete then template = QA.db.progressCompleteTemplate; end
                    end
                    local formatted = template and self:Format(template, matchedDone, matchedNeeded, matchedName,
                        info.title, message, info.questID, info.level);
                    QA.Notifications:Notify(category, info.questID, formatted,
                        { prepared = formatted ~= nil, sound = sound, customSound = true,
                            suppressText = formatted == nil,
                            party = QA.db.progressParty and formatted ~= nil });
                    QA:Emit("QUESTSENTINEL_OBJECTIVE_FLASH", info.questID);
                    QA.Progression:Changed(info.questID);
                    break; -- Preserve the original first-matching-quest behaviour.
                end
            end
        end
    end
end

function Adapter:GetRelatedQuests(kind, key)
    local wanted = kind == "item" and key or (type(key) == "string" and tonumber(key:match("^[^-]+-[^-]+-[^-]+-[^-]+-[^-]+-(%d+)")));
    local result = {};
    if not wanted then return result; end
    for _, quest in ipairs(QA.Data.quests) do
        for _, objective in ipairs(C_QuestLog.GetQuestObjectives(quest.id) or {}) do
            if QA:IsPublic(objective.objectID) and objective.objectID == wanted and QA:IsPublic(objective.type)
                and ((kind == "item" and objective.type == "item") or (kind == "unit" and objective.type == "monster")) then
                result[#result + 1] = quest.id; break;
            end
        end
    end
    return result;
end

-- MARK: Completion lookup replaces the unavailable QuestEventListener dependency
function Progression:CompletedQuestByID(questID)
    questID = tonumber(questID);
    if not questID or questID <= 0 or questID ~= math.floor(questID) then QA:Print("Usage: /qs quest <questID>"); return; end
    local function Report()
        local status = C_QuestLog.IsQuestFlaggedCompleted(questID);
        if not QA:IsPublic(status) then QA:Print("Quest completion state is currently restricted."); return; end
        local title = QA:Text(C_QuestLog.GetTitleForQuestID(questID), "Quest #" .. questID);
        local link = GetQuestLink and GetQuestLink(questID);
        link = QA:Text(link, title);
        QA:Print("Quest: " .. link .. " ΓÇö " .. (status and "|cff00ff00Complete!|r" or "|cffff0000Incomplete!|r"));
    end
    if not C_QuestLog.IsQuestFlaggedCompleted then QA:Print("Quest completion lookup is unavailable."); return; end
    self.lookups = self.lookups or {};
    local title = C_QuestLog.GetTitleForQuestID(questID);
    if title or not C_QuestLog.RequestLoadQuestByID then Report(); return; end
    self.lookups[questID] = Report;
    C_QuestLog.RequestLoadQuestByID(questID);
    C_Timer.After(2, function()
        if self.lookups[questID] == Report then self.lookups[questID] = nil; Report(); end
    end);
end

function Progression:Initialize()
    self:SetProvider(Adapter);
    local pending = false;
    local function Refresh()
        if self.provider ~= Adapter or pending then return; end
        pending = true;
        C_Timer.After(0.05, function() pending = false; self:Changed(); end);
    end
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "PLAYER_ENTERING_WORLD", "QUESTSENTINEL_DATA_CHANGED" }) do
        QA:On(event, "Progression", Refresh);
    end
    QA:On("UI_INFO_MESSAGE", "Progression", function(_, message) Adapter:UIMsg(message); Refresh(); end);
    QA:On("QUEST_ACCEPTED", "Progression", function(questID)
        if self.provider ~= Adapter or not QA:IsPublic(questID) or type(questID) ~= "number" then return; end
        C_Timer.After(1, function()
            if self.provider ~= Adapter or not QA.db.progressAccepted then return; end
            local title = C_QuestLog.GetTitleForQuestID(questID);
            local quest = QA.Data.byID[questID];
            local text = Adapter:Format(QA.db.progressStartTemplate, nil, nil, nil, title, tostring(questID), questID, quest and quest.level);
            QA.Notifications:Notify("Accepted", questID, text, { prepared = true, party = QA.db.progressParty });
        end);
    end);
    QA:On("QUEST_REMOVED", "Progression", function(id) Adapter.overrides[id] = nil; end);
    QA:On("QUEST_DATA_LOAD_RESULT", "Progression", function(id)
        local callback = self.lookups and self.lookups[id];
        if callback then self.lookups[id] = nil; callback(); end
    end);
end
