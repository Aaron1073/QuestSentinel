-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestData.lua: live quest catalogue and explicit tracking.
local _, QA = ...;
local Data = { quests = {}, byID = {}, refreshPending = false };
QA:Register("Data", Data);

-- MARK: Observed metadata (coordinates are the player's interaction position)
function Data:Observation()
    local result = { timestamp = time(), level = UnitLevel("player") };
    if UnitExists("npc") then result.npc = QA:Text(UnitName("npc")); end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local mapID = C_Map.GetBestMapForUnit("player");
        if QA:IsPublic(mapID) and mapID then
            local position = C_Map.GetPlayerMapPosition(mapID, "player");
            if position then
                result.mapID = mapID;
                result.x, result.y = position:GetXY();
            end
        end
    end
    return result;
end

-- MARK: Event-driven catalogue
function Data:ScheduleRefresh()
    if self.refreshPending then return; end
    self.refreshPending = true;
    C_Timer.After(0.1, function()
        self.refreshPending = false;
        QA:Run("Quest catalogue", self.Refresh, self);
    end);
end

function Data:Refresh()
    if not C_QuestLog or not C_QuestLog.GetInfo then
        QA:Warn("Quest API", "Retail quest APIs unavailable; quest catalogue cannot load.");
        return;
    end
    local quests, byID = {}, {};
    local group = "Other quests";
    local entries = QA:Number(C_QuestLog.GetNumQuestLogEntries());
    for index = 1, entries do
        local info = C_QuestLog.GetInfo(index);
        if info and QA:IsPublic(info.isHeader) then
            if info.isHeader then
                group = QA:Text(info.title, "Other quests");
            elseif QA:IsPublic(info.questID) and type(info.questID) == "number" and info.questID > 0
                and QA:IsPublic(info.isHidden) and not info.isHidden then
                local quest = {
                    id = info.questID, title = QA:Text(info.title, "Loading quest…"),
                    level = QA:Number(info.level), group = group, index = index,
                };
                quest.difficulty = QA:Number(info.difficultyLevel, quest.level);
                quest.groupSize = QA:Number(info.suggestedGroup);
                quest.frequency = QA:Number(info.frequency);
                if C_QuestLog.GetQuestTagInfo then
                    local tag = C_QuestLog.GetQuestTagInfo(quest.id);
                    if tag then quest.tag = QA:Text(tag.tagName); quest.tagID = QA:Number(tag.tagID); end
                end
                quests[#quests + 1] = quest;
                byID[quest.id] = quest;
            end
        end
    end
    self.quests, self.byID = quests, byID;
    QA:Emit("QUESTSENTINEL_DATA_CHANGED");
end

-- MARK: Blizzard's watch list is authoritative, including external tracking changes
function Data:IsTracked(questID)
    if C_QuestLog and C_QuestLog.GetQuestWatchType then
        local watch = C_QuestLog.GetQuestWatchType(questID); return QA:IsPublic(watch) and type(watch) == "number";
    end
    if C_QuestLog and C_QuestLog.GetNumQuestWatches and C_QuestLog.GetQuestIDForQuestWatchIndex then
        for index = 1, QA:Number(C_QuestLog.GetNumQuestWatches()) do
            local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index);
            if QA:IsPublic(id) and id == questID then return true; end
        end
        return false;
    end
    local quest = self.byID[questID];
    if IsQuestWatched and quest then local watch = IsQuestWatched(quest.index); return QA:IsPublic(watch) and (watch == true or watch == 1); end
    return QA.char.tracked[questID] == true;
end

function Data:Track(questID, enabled, batch)
    local quest = self.byID[questID]; if not quest then return; end
    if InCombatLockdown() then QA:Print("Change quest tracking after combat."); return; end
    if C_QuestLog and C_QuestLog.AddQuestWatch and C_QuestLog.RemoveQuestWatch then
        if enabled then C_QuestLog.AddQuestWatch(questID, Enum and Enum.QuestWatchType and Enum.QuestWatchType.Manual or 1);
        else C_QuestLog.RemoveQuestWatch(questID); end
    elseif AddQuestWatch and RemoveQuestWatch then
        if enabled then AddQuestWatch(quest.index); else RemoveQuestWatch(quest.index); end
    else QA:Print("Quest tracking is unavailable on this client."); return; end
    QA.char.tracked[questID] = enabled and true or nil;
    if not batch then QA:Emit("QUESTSENTINEL_DATA_CHANGED"); end
end

function Data:TrackGroup(group, enabled)
    if InCombatLockdown() then QA:Print("Change quest tracking after combat."); return; end
    for _, quest in ipairs(self.quests) do if quest.group == group then self:Track(quest.id, enabled, true); end end
    QA:Emit("QUESTSENTINEL_DATA_CHANGED");
end

-- MARK: Native UI and navigation are only invoked by user clicks
function Data:OpenNative(questID)
    if InCombatLockdown() then QA:Print("Open Blizzard quest details after combat."); return; end
    if QuestMapFrame_OpenToQuestDetails then
        QA:Run("Blizzard quest details", QuestMapFrame_OpenToQuestDetails, questID);
    else
        QA:Print("Blizzard quest details are unavailable on this client.");
    end
end

function Data:Navigate(questID)
    if QA.Navigation then return QA.Navigation:SelectQuest(questID); end
    if InCombatLockdown() then QA:Print("Select quest navigation after combat."); return; end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        QA:Run("Quest navigation", C_SuperTrack.SetSuperTrackedQuestID, questID);
    else QA:Print("Native quest navigation is unavailable."); end
end

-- MARK: Turn-ins clear live quest state
function Data:RecordTurnIn(questID)
    if not QA:IsPublic(questID) or type(questID) ~= "number" then return; end
    QA.char.tracked[questID] = nil;
    if QA.char.accepted then QA.char.accepted[questID] = nil; end
    if QA.Notifications then QA.Notifications:Notify("TurnedIn", questID); end
    QA:Emit("QUESTSENTINEL_DATA_CHANGED");
    self:ScheduleRefresh();
end
function Data:Initialize()
    QA.char.accepted = type(QA.char.accepted) == "table" and QA.char.accepted or {};
    QA:On("PLAYER_ENTERING_WORLD", "Data", function() self:ScheduleRefresh(); end);
    QA:On("QUEST_LOG_UPDATE", "Data", function() self:ScheduleRefresh(); end);
    QA:On("QUEST_WATCH_LIST_CHANGED", "Data", function() self:ScheduleRefresh(); end);
    QA:On("QUEST_ACCEPTED", "Data", function(questID)
        if QA:IsPublic(questID) and type(questID) == "number" then
            QA.char.accepted[questID] = self:Observation();
            -- Blizzard handles acceptance-based watching using its own autoQuestWatch setting.
            if QA.Notifications and not (QA.Progression.provider and QA.Progression.provider.handlesNotifications) then
                QA.Notifications:Notify("Accepted", questID);
            end
        end
        self:ScheduleRefresh();
    end);
    QA:On("QUEST_TURNED_IN", "Data", function(...) self:RecordTurnIn(...); end);
    self:ScheduleRefresh();
end

-- MARK: Shared selection scope always restores the caller's quest selection
function Data:WithQuest(questID, callback)
    if InCombatLockdown() then return nil; end
    local previous = C_QuestLog.GetSelectedQuest();
    local results = { pcall(function() C_QuestLog.SetSelectedQuest(questID); return callback(); end) };
    if QA:IsPublic(previous) and type(previous) == "number" then
        QA:Run("Restore selected quest", C_QuestLog.SetSelectedQuest, previous);
    end
    if not results[1] then QA:Warn("Quest data read", QA:Text(results[2], "Quest data unavailable")); return nil; end
    table.remove(results, 1);
    return unpack(results);
end

function Data:Share(questID)
    if InCombatLockdown() then QA:Print("Share this quest after combat."); return; end
    if not QuestLogPushQuest then QA:Print("Quest sharing is unavailable."); return; end
    self:WithQuest(questID, function()
        if GetQuestLogPushable and not GetQuestLogPushable() then QA:Print("This quest cannot be shared."); return; end
        QuestLogPushQuest();
    end);
end

function Data:Abandon(questID)
    if InCombatLockdown() then QA:Print("Abandon this quest after combat."); return; end
    if not self.byID[questID] then return; end
    self:WithQuest(questID, function()
        if C_QuestLog and C_QuestLog.SetAbandonQuest then
            C_QuestLog.SetAbandonQuest();
        elseif SetAbandonQuest then
            SetAbandonQuest();
        else
            return;
        end
        if StaticPopup_Show then StaticPopup_Show("ABANDON_QUEST"); end
    end);
end
