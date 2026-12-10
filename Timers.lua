-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestTimers.lua: real quest deadlines supplied by the client; never inferred completion.
local _, QA = ...;
local Timers = { deadlines = {} };
QA:Register("Timers", Timers);

-- MARK: Deadlines use the monotonic client clock, not saved timestamps
function Timers:Refresh()
    local current, clock = {}, GetTime();
    for _, quest in ipairs(QA.Data.quests) do
        local total, elapsed, remaining;
        if C_QuestLog and C_QuestLog.GetTimeAllowed then
            total, elapsed = C_QuestLog.GetTimeAllowed(quest.id);
            if QA:IsPublic(total) and QA:IsPublic(elapsed) and type(total) == "number" and type(elapsed) == "number"
                and total > 0 and elapsed >= 0 then remaining = math.max(0, total - elapsed); end
        elseif GetQuestLogTimeLeft then
            remaining = QA.Data:WithQuest(quest.id, function() return GetQuestLogTimeLeft(); end);
        end
        if QA:IsPublic(remaining) and type(remaining) == "number" and remaining >= 0 then
            current[quest.id] = clock + remaining;
        end
    end
    self.deadlines = current;
    if next(current) then
        self.frame:SetScript("OnUpdate", function(_, elapsed)
            self.accumulated = (self.accumulated or 0) + elapsed;
            if self.accumulated >= 1 then
                self.accumulated = 0; QA:Emit("QUESTSENTINEL_TIMERS_CHANGED");
                for _, deadline in pairs(self.deadlines) do if deadline > GetTime() then return; end end
                self.frame:SetScript("OnUpdate", nil);
            end
        end);
    else self.frame:SetScript("OnUpdate", nil); end
    QA:Emit("QUESTSENTINEL_TIMERS_CHANGED");
end

function Timers:Remaining(questID)
    local deadline = self.deadlines[questID];
    if deadline then return math.max(0, math.ceil(deadline - GetTime())); end
end

function Timers:Text(questID)
    local seconds = self:Remaining(questID);
    if seconds == nil then return ""; end
    local value;
    if seconds >= 3600 then value = string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60);
    else value = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60); end
    return (seconds <= 60 and "|cffff5555" or "|cffffcc33") .. "Time left: " .. value .. "|r";
end

function Timers:Initialize()
    self.frame = CreateFrame("Frame", "QuestSentinelTimerClock");
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUESTSENTINEL_DATA_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        QA:On(event, "Timers", function()
            if self.pending then return; end
            self.pending = true;
            C_Timer.After(0, function() self.pending = false; self:Refresh(); end);
        end);
    end
    for _, event in ipairs({ "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
        QA:On(event, "Timers", function(id)
            self.deadlines[id] = nil;
            if not next(self.deadlines) then self.frame:SetScript("OnUpdate", nil); end
            QA:Emit("QUESTSENTINEL_TIMERS_CHANGED");
        end);
    end
end
