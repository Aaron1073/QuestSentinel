-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestNotifications.lua: category controls, sounds and provider-driven progress notices.
local _, QA = ...;
local Notifications = { previous = {}, recent = {} };
QA:Register("Notifications", Notifications);

function Notifications:Notify(category, questID, detail, options)
    local showNotice = QA.db.notifications and QA.db["notify" .. category];
    options = options or {};
    local quest = QA.Data.byID[questID];
    local title = quest and quest.title or (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID));
    title = QA:Text(title, "Quest #" .. tostring(questID));
    local labels = { Accepted = "Accepted", Progress = "Quest progress", Objective = "Objective complete",
        Ready = "Ready for turn-in", TurnedIn = "Quest completed" };
    local text = options.prepared and detail or ((labels[category] or category) .. ": " .. (detail or title));
    local key = category .. ":" .. questID .. ":" .. text;
    local clock = GetTime and GetTime() or time();
    if self.recent[key] and clock - self.recent[key] < 1 then return; end
    self.recent[key] = clock;
    for id, value in pairs(self.recent) do if clock - value > 10 then self.recent[id] = nil; end end
    if showNotice and QA.db.notificationChat and not options.suppressText then QA:Print(text); end
    if showNotice and QA.db.notificationBanner and UIErrorsFrame and (not options.suppressText or category == "Ready") then
        UIErrorsFrame:AddMessage(text, 1, 0.82, 0, 1);
    end
    if showNotice and options.party and SendChatMessage and IsInGroup and IsInGroup() then
        local channel = IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT"
            or (IsInRaid and IsInRaid() and "RAID" or "PARTY");
        SendChatMessage(text, channel);
    end
    -- MARK: Sound IDs select playback; presets only populate those IDs
    if QA.db.sound then
        local sound;
        if options.customSound then sound = options.sound;
        else
            local slot = ({ Progress = 1, Objective = 2, Ready = 3 })[category];
            if slot and QA.db["progressSound" .. slot .. "Enabled"] then sound = QA.db["progressSound" .. slot]; end
        end
        if sound then QA.Progression:PlayFile(sound); end
    end
end

-- MARK: Provider values determine all progress; no substitute progression engine
function Notifications:Observe(questID)
    local sourceNotifies = QA.Progression.provider and QA.Progression.provider.handlesNotifications;
    local function ObserveOne(id)
        local rows, ready = QA.Progression:GetObjectives(id);
        if not ready then return; end
        local previous = self.previous[id];
        local current = { rows = {}, status = QA.Progression:GetStatus(id) };
        for index, row in ipairs(rows) do
            local text = QA:Text(row.text);
            local complete = QA:IsPublic(row.complete) and row.complete == true;
            current.rows[index] = { text = text, complete = complete };
            if previous and previous.rows[index] then
                local old = previous.rows[index];
                if text ~= old.text or complete ~= old.complete then QA:Emit("QUESTSENTINEL_OBJECTIVE_FLASH", id); end
                if not sourceNotifies then
                    if complete and not old.complete then self:Notify("Objective", id, text);
                    elseif text ~= old.text then self:Notify("Progress", id, text); end
                end
            end
        end
        if previous and current.status == "ready" and previous.status ~= "ready" then
            if not sourceNotifies then self:Notify("Ready", id); end

        end
        self.previous[id] = current;
        if QA.db.removeCompleted and current.status == "ready" and QA.Data:IsTracked(id) then QA.Data:Track(id, false); end
    end
    if questID then ObserveOne(questID);
    else for _, quest in ipairs(QA.Data.quests) do ObserveOne(quest.id); end end
end

function Notifications:Initialize()
    QA:On("QUESTSENTINEL_PROGRESSION_RESET", "Notifications", function() self.previous = {}; end);
    QA:On("QUESTSENTINEL_PROGRESSION_CHANGED", "Notifications", function(id) self:Observe(id); end);
    QA:On("QUEST_REMOVED", "Notifications", function(id) self.previous[id] = nil; end);
    QA:On("QUESTSENTINEL_DATA_CHANGED", "Notifications", function() self:Observe(); end);
    QA:On("QUESTSENTINEL_SETTINGS_CHANGED", "Notifications", function() self:Observe(); end);
end
