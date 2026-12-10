-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestTooltips.lua: quest item/unit context, using observed relations and provider data.
local _, QA = ...;
local Tooltips = {};
QA:Register("Tooltips", Tooltips);

function Tooltips:Append(tooltip, data, kind)
    if not QA.db.tooltip or not data or (tooltip.IsForbidden and tooltip:IsForbidden()) then return; end
    local ids = {};
    if kind == "item" and QA:IsPublic(data.id) and type(data.id) == "number" then
        for questID in pairs(QA.Items.related[data.id] or {}) do if QA.Data.byID[questID] then ids[questID] = true; end end
    end
    local provider = QA.Progression.provider;
    local key = kind == "item" and data.id or data.guid;
    if provider and provider.GetRelatedQuests and QA:IsPublic(key) then
        local ok, related = pcall(provider.GetRelatedQuests, provider, kind, key);
        if ok and type(related) == "table" then
            for _, id in ipairs(related) do if QA:IsPublic(id) and type(id) == "number" and QA.Data.byID[id] then ids[id] = true; end end
        end
    end
    for id in pairs(ids) do
        local quest = QA.Data.byID[id];
        tooltip:AddLine("QuestSentinel: " .. quest.title, 1, 0.82, 0);
        local rows, ready = QA.Progression:GetObjectives(id);
        if ready then for _, row in ipairs(rows) do tooltip:AddLine(QA:Text(row.text), 0.85, 0.85, 0.85, true); end end
    end
    if next(ids) then tooltip:Show(); end
end

function Tooltips:Initialize()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    for kind, dataType in pairs({ item = Enum.TooltipDataType.Item, unit = Enum.TooltipDataType.Unit }) do
        local currentKind = kind;
        if dataType then TooltipDataProcessor.AddTooltipPostCall(dataType, function(tooltip, data)
            QA:Run("Quest tooltip", self.Append, self, tooltip, data, currentKind);
        end); end
    end
    end
    -- External addons get a narrow API, not access to private SavedVariables internals.
    QuestSentinelAPI = {
        version = 1,
        RegisterIntegration = function(name, callbacks) QA.Social:RegisterIntegration(name, callbacks); end,
        RegisterProgressionProvider = function(provider) QA.Progression:SetProvider(provider); end,
        ProgressionChanged = function(questID) QA.Progression:Changed(questID); end,
        AddItemRelation = function(questID, itemID, source) QA.Items:AddRelation(questID, itemID, source or "Addon integration"); end,
        GetTrackedQuests = function()
            local result = {}; for _, quest in ipairs(QA.Data.quests) do if QA.Data:IsTracked(quest.id) then result[#result + 1] = quest.id; end end
            return result;
        end,
        TrackQuest = function(id, enabled) QA.Data:Track(id, enabled); end,
    };
    -- Compatibility for integrations written against the development name.
    if not QuestAgentAPI then QuestAgentAPI = QuestSentinelAPI; end
end
