-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestRewards.lua: item/currency/spell reward presentation and explicit reward choice.
local _, QA = ...;
local Rewards = {};
QA:Register("Rewards", Rewards);

-- MARK: Snapshot selected quest rewards without modifying player inventory
function Rewards:Read(questID, dialogue)
    local function Collect()
        local result = { items = {}, money = 0, xp = 0, honor = 0 };
        local function Items(kind, count, getter, linker)
            for index = 1, math.min(100, QA:Number(count)) do
                local lootType;
                if kind == "choice" then
                    if dialogue and GetQuestItemInfoLootType then lootType = GetQuestItemInfoLootType(kind, index);
                    elseif not dialogue and GetQuestLogChoiceInfoLootType then lootType = GetQuestLogChoiceInfoLootType(index); end
                end
                if QA:IsPublic(lootType) and lootType == 1 then
                    local info;
                    if dialogue and C_QuestOffer and C_QuestOffer.GetQuestRewardCurrencyInfo then
                        info = C_QuestOffer.GetQuestRewardCurrencyInfo(kind, index);
                    elseif not dialogue and C_QuestLog.GetQuestRewardCurrencyInfo then
                        info = C_QuestLog.GetQuestRewardCurrencyInfo(questID, index, true);
                    end
                    if info then result.items[#result.items + 1] = { name = QA:Text(info.name, "Currency choice"),
                        icon = info.texture, quantity = QA:Number(info.totalRewardAmount), currencyID = QA:Number(info.currencyID),
                        kind = kind, index = index }; end
                else
                local name, icon, quantity, quality = getter(index);
                if QA:IsPublic(name) and name then
                    local link = linker and linker(kind, index) or nil;
                    result.items[#result.items + 1] = { name = QA:Text(name), icon = icon,
                        quantity = QA:Number(quantity, 1), quality = QA:Number(quality),
                        link = QA:Text(link), kind = kind, index = index };
                end
                end
            end
        end
        if dialogue then
            if GetNumQuestChoices and GetQuestItemInfo then
                Items("choice", GetNumQuestChoices(), function(i) return GetQuestItemInfo("choice", i); end, GetQuestItemLink);
                Items("reward", GetNumQuestRewards(), function(i) return GetQuestItemInfo("reward", i); end, GetQuestItemLink);
            end
            result.money = GetRewardMoney and QA:Number(GetRewardMoney()) or 0;
            result.xp = GetRewardXP and QA:Number(GetRewardXP()) or 0;
            result.honor = GetRewardHonor and QA:Number(GetRewardHonor()) or 0;
        else
            if GetNumQuestLogChoices and GetQuestLogChoiceInfo then
                Items("choice", GetNumQuestLogChoices(questID, true), GetQuestLogChoiceInfo, GetQuestLogItemLink);
                Items("reward", GetNumQuestLogRewards(), GetQuestLogRewardInfo, GetQuestLogItemLink);
            end
            result.money = GetQuestLogRewardMoney and QA:Number(GetQuestLogRewardMoney()) or 0;
            result.xp = GetQuestLogRewardXP and QA:Number(GetQuestLogRewardXP()) or 0;
            result.honor = GetQuestLogRewardHonor and QA:Number(GetQuestLogRewardHonor()) or 0;
        end
        if C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardCurrencies then
            for _, currency in ipairs(C_QuestInfoSystem.GetQuestRewardCurrencies(questID) or {}) do
                result.items[#result.items + 1] = { name = QA:Text(currency.name, "Currency"),
                    icon = currency.texture, quantity = QA:Number(currency.totalRewardAmount),
                    kind = "currency", currencyID = QA:Number(currency.currencyID) };
            end
        end
        if C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardSpells then
            for _, spellID in ipairs(C_QuestInfoSystem.GetQuestRewardSpells(questID) or {}) do
                if QA:IsPublic(spellID) and type(spellID) == "number" then
                    local info = C_QuestInfoSystem.GetQuestRewardSpellInfo(questID, spellID);
                    if info then result.items[#result.items + 1] = { name = QA:Text(info.name, "Spell reward"),
                        icon = info.texture, kind = "spell", spellID = spellID, quantity = 1 }; end
                end
            end
        end
        return result;
    end
    if dialogue then return Collect(); end
    return QA.Data:WithQuest(questID, Collect);
end

-- MARK: Client capability fallback for money text
function Rewards:Money(amount)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then return C_CurrencyInfo.GetCoinTextureString(amount); end
    if GetCoinTextureString then return GetCoinTextureString(amount); end
    if GetMoneyString then return GetMoneyString(amount); end
    return string.format("%dg %ds %dc", math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100);
end

function Rewards:Summary(rewards)
    if not rewards then return "Rewards are not available yet."; end
    local result = {};
    if rewards.money > 0 then result[#result + 1] = self:Money(rewards.money); end
    if rewards.xp > 0 then result[#result + 1] = rewards.xp .. " XP"; end
    if rewards.honor > 0 then result[#result + 1] = rewards.honor .. " Honor"; end
    return #result > 0 and table.concat(result, " · ") or "Item, currency or other quest rewards:";
end

-- MARK: Reusable reward cards with original artwork and tooltips
function Rewards:Render(parent, rewards, y, onChoose)
    parent.qaRewards = parent.qaRewards or {};
    local columns = parent.qaRewardColumns == 2 and parent:GetWidth() >= 360 and 2 or 1;
    local cardWidth = math.max(120, (parent:GetWidth() - 20 - (columns - 1) * 8) / columns);
    local startY = y;
    local count = 0;
    for _, item in ipairs(rewards and rewards.items or {}) do
        count = count + 1;
        local button = parent.qaRewards[count];
        if not button then
            button = CreateFrame("Button", nil, parent);
            button:SetHeight(50);
            button.background = button:CreateTexture(nil, "BACKGROUND"); button.background:SetAllPoints();
            button.icon = button:CreateTexture(nil, "ARTWORK");
            button.icon:SetSize(36, 36); button.icon:SetPoint("LEFT", 5, 0);
            button.border = button:CreateTexture(nil, "OVERLAY");
            button.border:SetPoint("TOPLEFT", button.icon, "TOPLEFT", -1, 1);
            button.border:SetPoint("BOTTOMRIGHT", button.icon, "BOTTOMRIGHT", 1, -1);
            button.border:SetTexture("Interface\\Common\\WhiteIconFrame");
            button.count = QA.UI:Label(button, "", "GameFontNormalSmall");
            button.count:SetPoint("BOTTOMRIGHT", button.icon, "BOTTOMRIGHT", 1, -1);
            button.label = QA.UI:Label(button, "", "GameFontHighlightSmall");
            button.label:SetPoint("LEFT", button.icon, "RIGHT", 8, 0);
            button.label:SetPoint("RIGHT", -8, 0);
            if button.label.SetMaxLines then button.label:SetMaxLines(2); end
            button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD");
            button:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
                local data = self.item;
                if data.link and data.link ~= "" then GameTooltip:SetHyperlink(data.link);
                elseif data.spellID and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(data.spellID);
                elseif data.currencyID and GameTooltip.SetCurrencyByID then GameTooltip:SetCurrencyByID(data.currencyID);
                else GameTooltip:SetText(data.name); end
                GameTooltip:Show();
            end);
            button:SetScript("OnLeave", function() GameTooltip:Hide(); end);
            button:SetScript("OnClick", function(self)
                if self.item.link and HandleModifiedItemClick and HandleModifiedItemClick(self.item.link) then return; end
                if self.item.kind == "choice" and self.onChoose then self.onChoose(self.item.index); end
            end);
            parent.qaRewards[count] = button;
        end
        button.item, button.onChoose = item, onChoose;
        local column = (count - 1) % columns;
        local row = math.floor((count - 1) / columns);
        button:ClearAllPoints(); button:SetPoint("TOPLEFT", 8 + column * (cardWidth + 8), -startY - row * 54);
        button:SetWidth(cardWidth);
        button.background:SetColorTexture(0.35, 0.23, 0.10, parent.qaPaper and 0.16 or 0.3);
        button.label:SetTextColor(parent.qaPaper and 0.18 or 0.95, parent.qaPaper and 0.13 or 0.9, parent.qaPaper and 0.08 or 0.75);
        button.count:SetText(item.quantity > 1 and tostring(item.quantity) or "");
        local quality = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality or 1];
        if quality then button.border:SetVertexColor(quality.r, quality.g, quality.b);
        else button.border:SetVertexColor(0.5, 0.45, 0.3); end
        button.icon:SetTexture(QA:IsPublic(item.icon) and item.icon or "Interface\\Icons\\INV_Misc_QuestionMark");
        local chosen = onChoose and QA.Dialogue.choice == item.index and item.kind == "choice";
        button.label:SetText((item.kind == "choice" and (chosen and (parent.qaPaper and "|cff226b32[Selected]|r " or "|cff66ff88[Selected]|r ") or "Choose: ") or "")
            .. item.name);
        button:Show();
    end
    for i = count + 1, #parent.qaRewards do parent.qaRewards[i]:Hide(); end
    return startY + math.ceil(count / columns) * 54;
end
