-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestAppearance.lua: fonts, text emphasis, difficulty tags and native skinning.
local _, QA = ...;
local Appearance = {};
QA:Register("Appearance", Appearance);
local fonts = { default = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", sans = "Fonts\\ARIALN.TTF", serif = "Fonts\\MORPHEUS.TTF" };

function Appearance:Font(label, token)
    if not label.SetFont then return; end
    local offset = token == "GameFontNormalLarge" and 4 or (token and token:find("Small", 1, true) and -2 or 0);
    local parent = label.GetParent and label:GetParent();
    local tracker = false;
    for _ = 1, 10 do
        if not parent then break; end
        if parent.positionKey == "tracker" then tracker = true; break; end
        parent = parent.GetParent and parent:GetParent();
    end
    label:SetFont(fonts[tracker and QA.db.trackerFont or QA.db.font] or fonts.default,
        math.max(9, (tracker and QA.db.trackerFontSize or QA.db.fontSize) + offset), "");
end

function Appearance:Highlight(text)
    text = QA:Text(text);
    local player = QA:Text(UnitName("player"));
    local npc = UnitExists("npc") and QA:Text(UnitName("npc")) or "";
    local area = GetRealZoneText and QA:Text(GetRealZoneText()) or "";
    local words = { { player, QA.db.highlightPlayer, QA.db.colorPlayer or "66ccff" },
        { npc, QA.db.highlightNPC, QA.db.colorNPC or "ffcc33" },
        { area, QA.db.highlightArea, QA.db.colorArea or "88dd88" } };
    table.sort(words, function(a, b) return #a[1] > #b[1]; end);
    for _, word in ipairs(words) do
        if word[2] and word[1] ~= "" then
            local color = word[3]; if not color:match("^%x%x%x%x%x%x$") then color = "ffcc33"; end
            local pattern = word[1]:gsub("(%W)", "%%%1");
            text = text:gsub(pattern, function(match) return "|cff" .. color .. match .. "|r"; end);
        end
    end
    return text;
end

function Appearance:QuestTitle(quest)
    local title = quest.title;
    if QA.Data.byID[quest.id] then
        if QuestUtils_DecorateQuestText then title = QuestUtils_DecorateQuestText(quest.id, title, false); end
        local state = QA.Progression:GetStatus(quest.id);
        if state == "ready" then title = "|TInterface\\GossipFrame\\ActiveQuestIcon:14|t " .. title;
        elseif state == "failed" then title = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t " .. title; end
    end
    local level = QA.db.showLevels and quest.level and quest.level > 0 and ("[" .. quest.level .. "] ") or "";
    local tag = "";
    if QA.db.showTypes then
        if quest.frequency == 2 then tag = "[Y] ";
        elseif quest.groupSize and quest.groupSize > 1 then tag = "[G" .. quest.groupSize .. "] ";
        elseif quest.tagID == 81 then tag = "[D] ";
        elseif quest.tag and quest.tag ~= "" then tag = "[" .. quest.tag .. "] "; end
    end
    if GetQuestDifficultyColor and quest.level and quest.level > 0 then
        local color = GetQuestDifficultyColor(quest.difficulty or quest.level);
        if color and color.r then
            return string.format("|cff%02x%02x%02x%s%s%s|r", color.r * 255, color.g * 255, color.b * 255, level, tag, title);
        end
    end
    return level .. tag .. title;
end

function Appearance:Apply()
    for _, entry in ipairs(QA.UI.labels or {}) do self:Font(entry.label, entry.token); end
    for _, frame in ipairs(QA.UI.windows or {}) do
        if not InCombatLockdown() or not frame.IsProtected or not frame:IsProtected() then
        local tracker = frame.positionKey == "tracker";
        if not frame.qaModern then
            frame:SetBackdropColor(0.035, 0.045, 0.065, tracker and QA.db.trackerAlpha or QA.db.backgroundAlpha);
            frame:SetBackdropBorderColor(0.45, 0.35, 0.12, QA.db.showBorder and 1 or 0);
        end
        frame:SetScale(tracker and QA.db.trackerScale or QA.db.scale);
        end
    end

end

function Appearance:Initialize()
    QA:On("QUESTSENTINEL_SETTINGS_CHANGED", "Appearance", function() self:Apply(); QA:Emit("QUESTSENTINEL_DATA_CHANGED"); end);
    QA:On("ADDON_LOADED", "Appearance", function() self:Apply(); end);
    QA:On("PLAYER_REGEN_ENABLED", "Appearance", function() self:Apply(); end);
    self:Apply();
end
