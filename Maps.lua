-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestMaps.lua: map/minimap pins from Blizzard POIs, never guessed quest coordinates.
local _, QA = ...;
local Maps = { worldPins = {}, miniPins = {}, points = {} };
QA:Register("Maps", Maps);

-- MARK: Automatic overlays exclude group instances and finished objectives
function Maps:Eligible(questID, available)
    local tag = C_QuestLog.GetQuestTagInfo and C_QuestLog.GetQuestTagInfo(questID);
    local tagID = tag and QA:Number(tag.tagID);
    if tagID == 81 or tagID == 62 or tagID == 88 or tagID == 89 then return false; end
    if not available then
        local state = QA.Progression:GetStatus(questID);
        if state == "ready" or state == "failed" then return false; end
        if C_QuestLog.IsComplete then
            local complete = C_QuestLog.IsComplete(questID);
            if QA:IsPublic(complete) and complete then return false; end
        end
    end
    return true;
end

function Maps:Read(mapID)
    local points = {};
    if not mapID or not C_QuestLog.GetQuestsOnMap then return points; end
    for _, info in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
        if QA:IsPublic(info.questID) and QA.Navigation:Valid(info.mapID, info.x, info.y) then
            local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(info.questID);
            local starts = QA:IsPublic(info.isQuestStart) and info.isQuestStart == true;
            if self:Eligible(info.questID, starts) then points[#points + 1] = { questID = info.questID, mapID = info.mapID, x = info.x, y = info.y,
                title = QA:Text(title, "Quest #" .. info.questID), available = starts, source = "Blizzard quest POI" }; end
        end
    end
    return points;
end

function Maps:GetAvailable()
    local result = {};
    local map = C_Map and C_Map.GetBestMapForUnit("player");
    for _, point in ipairs(self:Read(map)) do if point.available then result[#result + 1] = point; end end
    return result;
end

function Maps:Pin(parent, pool, index)
    local pin = pool[index];
    if not pin then
        pin = CreateFrame("Button", nil, parent); pin:SetSize(20, 20);
        pin.icon = pin:CreateTexture(nil, "OVERLAY"); pin.icon:SetAllPoints();
        pin.icon:SetTexture("Interface\\MINIMAP\\TRACKING\\QuestBlob");
        pin.text = QA.UI:Label(pin, "!", "GameFontNormalLarge"); pin.text:SetPoint("CENTER");
        pin:SetScript("OnClick", function(self)
            if InCombatLockdown() then return; end
            QA.Navigation:SetTarget(self.point);
        end);
        pin:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
            GameTooltip:SetText(self.point.title, 1, 0.82, 0);
            GameTooltip:AddLine(self.point.available and "Available quest · click to navigate" or "Quest objective · click to navigate", 1, 1, 1);
            GameTooltip:Show();
        end);
        pin:SetScript("OnLeave", function() GameTooltip:Hide(); end);
        pool[index] = pin;
    end
    return pin;
end

function Maps:Refresh()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false;
    for _, pin in ipairs(self.worldPins) do pin:Hide(); end
    for _, pin in ipairs(self.miniPins) do pin:Hide(); end
    if not QA.db.navigation then self.runner:Hide(); return; end
    local currentMap = C_Map and C_Map.GetBestMapForUnit("player");
    self.points = self:Read(currentMap);
    local world = WorldMapFrame;
    local child = world and world.ScrollContainer and world.ScrollContainer.Child;
    if QA.db.mapPins and world and world:IsShown() and child and world.GetMapID then
        local mapID = world:GetMapID(); local count = 0;
        for _, point in ipairs(self:Read(mapID)) do
            if point.mapID == mapID and (not point.available or QA.db.availablePins) then
                count = count + 1; local pin = self:Pin(child, self.worldPins, count);
                pin.point = point; pin:ClearAllPoints();
                pin:SetPoint("CENTER", child, "TOPLEFT", point.x * child:GetWidth(), -point.y * child:GetHeight());
                pin.text:SetText(point.available and "!" or "?"); pin:Show();
            end
        end
    end
    self.runner:SetShown(self.moving and QA.db.minimapPins and Minimap ~= nil and #self.points > 0);
    self:UpdateMinimap();
end

-- MARK: Only moving map icons need a throttled visual update
function Maps:UpdateMinimap()
    if not QA.db.navigation or not QA.db.minimapPins or InCombatLockdown() or not Minimap or not C_Minimap or not C_Minimap.GetViewRadius then return; end
    local radius = QA:Number(C_Minimap.GetViewRadius());
    if radius <= 0 then return; end
    local count = 0;
    local facing = GetPlayerFacing and GetPlayerFacing() or 0;
    if not QA:IsPublic(facing) then return; end
    local rotating = C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("rotateMinimap");
    if not QA:IsPublic(rotating) or not rotating then facing = 0; end
    for _, point in ipairs(self.points) do
        if not point.available or QA.db.availablePins then
            local dx, dy = QA.Navigation:Vector(point);
            if dx and dx * dx + dy * dy <= radius * radius then
                count = count + 1; local pin = self:Pin(Minimap, self.miniPins, count);
                local sx = -dy * math.cos(facing) + dx * math.sin(facing);
                local sy = dx * math.cos(facing) + dy * math.sin(facing);
                pin.point = point; pin:ClearAllPoints();
                pin:SetPoint("CENTER", Minimap, "CENTER", sx / radius * Minimap:GetWidth() / 2,
                    sy / radius * Minimap:GetHeight() / 2);
                pin.text:SetText(point.available and "!" or "?"); pin:Show();
            end
        end
    end
    for i = count + 1, #self.miniPins do self.miniPins[i]:Hide(); end
end

function Maps:AttachWorldMap()
    if self.hooked or not WorldMapFrame or InCombatLockdown() then return; end
    self.hooked = true;
    WorldMapFrame:HookScript("OnShow", function() self:Refresh(); end);
    if WorldMapFrame.SetMapID then hooksecurefunc(WorldMapFrame, "SetMapID", function() self:Refresh(); end); end
    local child = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child;
    if child then child:HookScript("OnSizeChanged", function() self:Refresh(); end); end
end

function Maps:Initialize()
    self.runner = CreateFrame("Frame");
    local elapsed = 0;
    self.runner:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta; if elapsed < 0.5 then return; end
        elapsed = 0; QA:Run("Minimap quest pins", self.UpdateMinimap, self);
    end);
    self.runner:Hide();
    QA:On("PLAYER_STARTED_MOVING", "Maps", function() self.moving = true; self:Refresh(); end);
    QA:On("PLAYER_STOPPED_MOVING", "Maps", function()
        self.moving = false; self.runner:Hide(); self:UpdateMinimap();
    end);
    QA:On("MINIMAP_UPDATE_ZOOM", "Maps", function() self:Refresh(); end);
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_POI_UPDATE",
        "QUESTSENTINEL_DATA_CHANGED", "QUESTSENTINEL_SETTINGS_CHANGED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED" }) do
        QA:On(event, "Maps", function() self:AttachWorldMap(); self:Refresh(); end);
    end
    QA:On("PLAYER_REGEN_DISABLED", "Maps", function()
        for _, pin in ipairs(self.worldPins) do pin:Hide(); end
        for _, pin in ipairs(self.miniPins) do pin:Hide(); end
        self.pending = true;
    end);
    self:AttachWorldMap(); self:Refresh();
end
