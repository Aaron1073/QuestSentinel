-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestInventory.lua: additive yellow edges on Blizzard bag item buttons.
local _, QA = ...;
local Inventory = { overlays = {}, hooked = {}, pending = false };
QA:Register("Inventory", Inventory);

-- MARK: Native classification plus active objective and prerequisite relationships
function Inventory:Qualifies(bagID, slotID)
    if not QA.db.inventory or not C_Container then return false; end
    local info = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bagID, slotID);
    if info and QA:IsPublic(info.isQuestItem) and info.isQuestItem == true then return true; end
    if info and QA.db.questStarters and QA:IsPublic(info.questID) and type(info.questID) == "number" and info.questID > 0 then
        return true;
    end
    if QA.Items and C_Container.GetContainerItemID then
        local id = C_Container.GetContainerItemID(bagID, slotID);
        if QA:IsPublic(id) and type(id) == "number" then
            if QA.db.usableItems and QA.Items.special[id] then return true; end
            if QA.db.questMaterials then
                if QA.Items.requirements[id] then return true; end
                for questID, source in pairs(QA.Items.related[id] or {}) do
                    if source ~= "Quest special item" and QA.Data.byID[questID] then return true; end
                end
            end
        end
    end
    return false;
end

-- MARK: Texture regions never intercept clicks or change item artwork
function Inventory:Overlay(button)
    local edges = self.overlays[button];
    if edges then return edges; end
    if InCombatLockdown() then self.pending = true; return nil; end
    edges = {};
    for index = 1, 4 do
        local edge = button:CreateTexture(nil, "OVERLAY", nil, 7);
        edge:SetColorTexture(1, 0.82, 0, 1);
        edge:Hide();
        edges[index] = edge;
    end
    edges[1]:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2);
    edges[1]:SetPoint("TOPRIGHT", button, "TOPRIGHT", 2, 2);
    edges[1]:SetHeight(2);
    edges[2]:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", -2, -2);
    edges[2]:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2);
    edges[2]:SetHeight(2);
    edges[3]:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 0);
    edges[3]:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", -2, 0);
    edges[3]:SetWidth(2);
    edges[4]:SetPoint("TOPRIGHT", button, "TOPRIGHT", 2, 0);
    edges[4]:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, 0);
    edges[4]:SetWidth(2);
    self.overlays[button] = edges;
    return edges;
end

function Inventory:UpdateButton(button)
    if not button or not button.GetID then return; end
    local parent = button.GetParent and button:GetParent();
    local bagID = button.GetBagID and button:GetBagID() or (parent and parent.GetID and parent:GetID());
    local slotID = button:GetID();
    if not QA:IsPublic(bagID) or not QA:IsPublic(slotID) or type(bagID) ~= "number" or type(slotID) ~= "number" then return; end
    -- Only carried bags, including the reagent bag; bank and third-party bags are excluded.
    if bagID < 0 or bagID > (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) or slotID < 1 then return; end
    local qualifies = self:Qualifies(bagID, slotID);
    local edges = self.overlays[button];
    if qualifies and not edges then edges = self:Overlay(button); end
    if edges then for _, edge in ipairs(edges) do edge:SetShown(qualifies); end end
end

function Inventory:UpdateFrame(frame)
    if InCombatLockdown() then self.pending = true; return; end
    if not frame then return; end
    -- MARK: Legacy Blizzard containers expose named item buttons instead of an iterator
    if not frame.EnumerateValidItems then
        local name = frame.GetName and frame:GetName();
        if name then
            for index = 1, (MAX_CONTAINER_ITEMS or 40) do self:UpdateButton(_G[name .. "Item" .. index]); end
        end
        return;
    end
    for first, second in frame:EnumerateValidItems() do
        local button = second or first;
        if type(button) == "table" or type(button) == "userdata" then self:UpdateButton(button); end
    end
end

function Inventory:HookFrame(frame)
    if not frame or self.hooked[frame] or not frame.EnumerateValidItems then return; end
    if InCombatLockdown() then self.pending = true; return; end
    self.hooked[frame] = true;
    if frame.UpdateItems then
        hooksecurefunc(frame, "UpdateItems", function(container)
            QA:Run("Inventory repaint", self.UpdateFrame, self, container);
        end);
    end
    frame:HookScript("OnShow", function(container)
        QA:Run("Inventory show", self.UpdateFrame, self, container);
    end);
end

-- MARK: Coalesced refresh, deferred initialization in combat
function Inventory:Refresh()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false;
    -- Clear our own regions first: recycled buttons cannot retain a previous item's edge.
    for _, edges in pairs(self.overlays) do for _, edge in ipairs(edges) do edge:Hide(); end end
    if not QA.db.inventory then return; end
    local found = false;
    local function Visit(frame)
        if not frame then return; end
        found = true; self:HookFrame(frame);
        if frame:IsShown() then self:UpdateFrame(frame); end
    end
    Visit(ContainerFrameCombinedBags);
    local holder = ContainerFrameContainer or UIParent;
    if holder.ContainerFrames then for _, frame in ipairs(holder.ContainerFrames) do Visit(frame); end end
    if ContainerFrameUtil_EnumerateContainerFrames then
        for first, second in ContainerFrameUtil_EnumerateContainerFrames() do
            local frame = second or first;
            if type(frame) == "table" or type(frame) == "userdata" then Visit(frame); end
        end
    end
    for index = 1, (NUM_CONTAINER_FRAMES or 13) do Visit(_G["ContainerFrame" .. index]); end
    if not found then QA:Warn("Bag UI", "Blizzard bag frames not available yet; highlighting will retry when bags load."); end
end

function Inventory:Schedule()
    if self.scheduled then return; end
    self.scheduled = true;
    C_Timer.After(0, function()
        self.scheduled = false;
        QA:Run("Inventory refresh", self.Refresh, self);
    end);
end

function Inventory:Initialize()
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "QUEST_LOG_UPDATE",
        "GET_ITEM_INFO_RECEIVED", "QUESTSENTINEL_DATA_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_LOADED" }) do
        QA:On(event, "Inventory", function() self:Schedule(); end);
    end
    QA:On("PLAYER_REGEN_DISABLED", "Inventory", function()
        -- Avoid stale highlights if Blizzard reuses bag buttons during combat.
        for _, edges in pairs(self.overlays) do for _, edge in ipairs(edges) do edge:Hide(); end end
        self.pending = true;
    end);
    QA:On("QUESTSENTINEL_SETTINGS_CHANGED", "Inventory", function() self:Schedule(); end);
    self:Schedule();
end
