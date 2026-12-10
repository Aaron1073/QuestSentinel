-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestDialogue.lua: opt-in appearance settings on Blizzard's original NPC frames.
local _, QA = ...;
local Dialogue = { scales = setmetatable({}, { __mode = "k" }), fonts = setmetatable({}, { __mode = "k" }) };
QA:Register("Dialogue", Dialogue);
Dialogue.texts = setmetatable({}, { __mode = "k" });

-- MARK: Change native text only; retain Blizzard's buttons, layout and event handlers
function Dialogue:SetText(label, transform)
    if not label or not label.GetText or not label.SetText then return; end
    local text = label:GetText();
    if not QA:IsPublic(text) or type(text) ~= "string" then return; end
    local saved = self.texts[label];
    if saved and text == saved.applied then text = saved.original; end
    local applied = transform(text);
    self.texts[label] = { original = text, applied = applied };
    label:SetText(applied);
end

function Dialogue:Title(text, level)
    if not QA.db.showLevels or not level or level == 0 then return text; end
    local prefix = "[" .. (level == -1 and "*" or level) .. "] ";
    local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level);
    if color and color.r then
        prefix = string.format("|cff%02x%02x%02x%s|r", color.r * 255, color.g * 255, color.b * 255, prefix);
    end
    return prefix .. text;
end

function Dialogue:EnhanceText()
    if not QA.db.dialogue then
        for label, saved in pairs(self.texts) do
            if label:GetText() == saved.applied then label:SetText(saved.original); end
        end
        self.texts = setmetatable({}, { __mode = "k" }); return;
    end
    local id = GetQuestID and GetQuestID();
    local quest = QA:IsPublic(id) and QA.Data.byID[id];
    local level = quest and quest.level or (GetQuestLevel and QA:Number(GetQuestLevel()));
    if not level and QA:IsPublic(id) and type(id) == "number" and id > 0 and C_QuestLog.GetQuestDifficultyLevel then
        level = QA:Number(C_QuestLog.GetQuestDifficultyLevel(id));
    end
    for _, name in ipairs({ "QuestInfoTitleHeader", "QuestProgressTitleText" }) do
        self:SetText(_G[name], function(text) return self:Title(text, level); end);
    end
    for _, name in ipairs({ "QuestInfoDescriptionText", "QuestInfoObjectivesText", "QuestProgressText", "QuestGreetingText" }) do
        self:SetText(_G[name], function(text) return QA.Appearance:Highlight(text); end);
    end
    local observation = QA.Data:Observation();
    if observation.npc and QA:IsPublic(observation.x) and QA:IsPublic(observation.y)
        and type(observation.x) == "number" and type(observation.y) == "number" then
        local line = QA.Appearance:Highlight(observation.npc) .. string.format(" (%.1f, %.1f)", observation.x * 100, observation.y * 100);
        local label = QuestFrameProgressPanel and QuestFrameProgressPanel:IsShown() and QuestProgressText or QuestInfoDescriptionText;
        if label and label.IsShown and label:IsShown() then
            self:SetText(label, function(text) return QA.Appearance:Highlight(text) .. "\n\n" .. line; end);
        end
    end
    local active = GetNumActiveQuests and QA:Number(GetNumActiveQuests()) or 0;
    local available = GetNumAvailableQuests and QA:Number(GetNumAvailableQuests()) or 0;
    for index = 1, active + available do
        local questLevel = index <= active and GetActiveLevel and GetActiveLevel(index)
            or (GetAvailableLevel and GetAvailableLevel(index - active));
        self:SetText(_G["QuestTitleButton" .. index], function(text) return self:Title(text, QA:Number(questLevel)); end);
    end
end

-- MARK: Original parents, scripts, actions, rewards, gossip and visibility remain native
function Dialogue:Apply()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false;
    self:EnhanceText();
    if QA.db.customizeDialogue then
        for _, name in ipairs({ "QuestFrame", "GossipFrame" }) do
            local frame = _G[name];
            if frame then
                if self.scales[frame] == nil then self.scales[frame] = frame:GetScale(); end
                frame:SetScale(QA.db.dialogueScale);
            end
        end
        for _, name in ipairs({ "QuestInfoDescriptionText", "QuestInfoObjectivesText", "QuestProgressText", "QuestInfoRewardText", "QuestGreetingText" }) do
            local label = _G[name];
            if label and label.GetFont then
                if not self.fonts[label] then self.fonts[label] = { label:GetFont() }; end
                local original = self.fonts[label];
                if original[1] then label:SetFont(original[1], QA.db.dialogueFontSize, original[3]); end
            end
        end
    else
        for frame, scale in pairs(self.scales) do frame:SetScale(scale); end
        for label, font in pairs(self.fonts) do if font[1] then label:SetFont(unpack(font)); end end
        self.scales, self.fonts = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" });
    end
end

-- MARK: Refresh after Blizzard has rendered text, including delayed UI module loads
function Dialogue:HookText()
    if self.textHooked or not QuestInfo_Display or not hooksecurefunc then return; end
    self.textHooked = true;
    hooksecurefunc("QuestInfo_Display", function() if not InCombatLockdown() then self:EnhanceText(); end end);
end

function Dialogue:Initialize()
    self:HookText();
    for _, event in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "GOSSIP_SHOW", "QUEST_GREETING", "ADDON_LOADED", "QUESTSENTINEL_SETTINGS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        QA:On(event, "Dialogue", function()
            C_Timer.After(0, function() self:HookText(); self:Apply(); end);
        end);
    end
end
