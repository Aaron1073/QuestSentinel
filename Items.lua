-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestItems.lua: reliable item relationships and hardware-click secure item buttons.
local _, QA = ...;
local Items = { buttons = {}, related = {}, special = {}, requirements = {} };
-- MARK: Verified legacy requirements, including an indirect exchange prerequisite
-- Dry Times (116): classicdb.ch/?quest=116; Thunderbrew (117): classicdb.ch/?quest=117.
-- Entries activate only while the corresponding quest is in the player's live log.
local legacyRequirements = {
    [116] = { [1262] = 1, [1941] = 1, [1942] = 1, [1939] = 1 },
    [117] = { [1274] = 5 },
};
QA:Register("Items", Items);

function Items:ItemID(link)
    if not QA:IsPublic(link) or type(link) ~= "string" then return nil; end
    return tonumber(link:match("item:(%d+)"));
end

function Items:AddRelation(questID, itemID, source)
    if type(questID) ~= "number" or type(itemID) ~= "number" then return; end
    self.related[itemID] = self.related[itemID] or {};
    self.related[itemID][questID] = source;
end

function Items:CaptureRequired()
    if not GetQuestID or not GetNumQuestItems or not GetQuestItemLink then return; end
    local questID = GetQuestID();
    for index = 1, math.min(100, QA:Number(GetNumQuestItems())) do
        local itemID = self:ItemID(GetQuestItemLink("required", index));
        if itemID then self:AddRelation(questID, itemID, "NPC quest requirement"); end
    end
end

function Items:RelatedToActive(itemID)
    for questID in pairs(self.related[itemID] or {}) do if QA.Data.byID[questID] then return true; end end
    return self.requirements[itemID] ~= nil;
end

-- MARK: Merge exact objective IDs, learned requirements and verified dependencies
function Items:Requirements()
    local result = {};
    local function Add(id, count)
        if type(id) == "number" and id > 0 then result[id] = math.max(result[id] or 0, count or 1); end
    end
    for _, quest in ipairs(QA.Data.quests) do
        for id, count in pairs(legacyRequirements[quest.id] or {}) do Add(id, count); end
        local rows, loaded = QA.Progression:GetObjectives(quest.id);
        if loaded then
            for _, row in ipairs(rows) do
                if row.kind == "item" and QA:IsPublic(row.itemID) then Add(row.itemID, QA:Number(row.numNeeded, 1)); end
            end
        end
    end
    if QA.Data.byID[116] then
        local counter = C_Item and C_Item.GetItemCount or GetItemCount;
        local lager = counter and QA:Number(counter(1262, false)) or 0;
        if lager < 1 then Add(1274, 5); end
    end
    return result;
end

-- MARK: Native tracker owns item buttons and cooldowns; this module only records relationships
function Items:Refresh()
    self.special = {};
    self.requirements = self:Requirements();
    for _, quest in ipairs(QA.Data.quests) do
        local link = GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(quest.index);
        local itemID = self:ItemID(link);
        if itemID then self.special[itemID] = true; self:AddRelation(quest.id, itemID, "Quest special item"); end
    end
end

function Items:Initialize()
    self.related = type(QA.char.itemRelations) == "table" and QA.char.itemRelations or {};
    QA.char.itemRelations = self.related;
    QA:On("QUESTSENTINEL_DATA_CHANGED", "Items", function() self:Refresh(); end);
    for _, event in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do
        QA:On(event, "Items", function() self:CaptureRequired(); end);
    end
    QA:On("BAG_UPDATE_DELAYED", "Items", function()
        self.requirements = self:Requirements();
        if QA.Inventory then QA.Inventory:Schedule(); end
    end);
    self:Refresh();
end
