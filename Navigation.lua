-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestNavigation.lua: verified destinations using Blizzard navigation and optional TomTom.
local _, QA = ...;
local Navigation = {};
QA:Register("Navigation", Navigation);

-- MARK: Coordinates are accepted only from supported APIs or explicit input
function Navigation:Valid(mapID, x, y)
    return QA:IsPublic(mapID) and type(mapID) == "number" and mapID > 0
        and QA:IsPublic(x) and type(x) == "number" and x >= 0 and x <= 1
        and QA:IsPublic(y) and type(y) == "number" and y >= 0 and y <= 1;
end

function Navigation:GetLocation(questID)
    local mapID, x, y;
    if C_QuestLog.GetNextWaypoint then mapID, x, y = C_QuestLog.GetNextWaypoint(questID); end
    if self:Valid(mapID, x, y) then return { mapID = mapID, x = x, y = y, questID = questID, source = "Blizzard waypoint" }; end
    -- A completed objective POI must not be reused as a guessed turn-in destination.
    if QA.Progression:GetStatus(questID) == "ready" then return nil; end
    local map = C_Map and C_Map.GetBestMapForUnit("player");
    if map and C_QuestLog.GetQuestsOnMap then
        for _, point in ipairs(C_QuestLog.GetQuestsOnMap(map) or {}) do
            if QA:IsPublic(point.questID) and point.questID == questID and self:Valid(point.mapID, point.x, point.y) then
                return { mapID = point.mapID, x = point.x, y = point.y, questID = questID, source = "Blizzard quest POI" };
            end
        end
    end
end

function Navigation:ReleaseTomTom()
    if self.tomUID and self.tomOwner and self.tomOwner.RemoveWaypoint then
        QA:Run("Remove QuestSentinel waypoint", self.tomOwner.RemoveWaypoint, self.tomOwner, self.tomUID);
    end
    self.tomUID, self.tomOwner = nil, nil;
end

function Navigation:Apply()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false;
    self.applying = true;
    self:ReleaseTomTom();
    local point = self.target;
    if not QA.db.navigation or not point then self.applying = false; return; end
    if QA.db.tomtom and TomTom and type(TomTom.AddWaypoint) == "function" then
        local ok, uid = QA:Run("TomTom waypoint", TomTom.AddWaypoint, TomTom, point.mapID, point.x, point.y,
            { title = point.title, persistent = false, minimap = QA.db.minimapPins,
                world = QA.db.mapPins, crazy = false, from = "QuestSentinel", source = "QuestSentinel" });
        if ok and uid then
            self.tomUID, self.tomOwner = uid, TomTom;
            if QA.db.arrow and TomTom.SetCrazyArrow then
                QA:Run("TomTom arrow", TomTom.SetCrazyArrow, TomTom, uid, 10, point.title);
            end
        end
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint then
        local waypoint = UiMapPoint.CreateFromCoordinates(point.mapID, point.x, point.y);
        local allowed = not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(point.mapID);
        if allowed then
            QA:Run("Native waypoint", C_Map.SetUserWaypoint, waypoint);
            self.nativePoint = point;
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                QA:Run("Native waypoint tracking", C_SuperTrack.SetSuperTrackedUserWaypoint, true);
            end
        end
    end
    self.applying = false;
    QA:Emit("QUESTSENTINEL_NAVIGATION_CHANGED");
end

function Navigation:SelectQuest(questID)
    if InCombatLockdown() then QA:Print("Select a navigation target after combat."); return; end
    if not QA.db.navigation then QA:Print("Navigation is disabled in settings."); return; end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        local ok = QA:Run("Native quest tracking", C_SuperTrack.SetSuperTrackedQuestID, questID);
        if ok then self.nativeQuestID = questID; end
    end
    local point = self:GetLocation(questID);
    if not point then QA:Print("Blizzard has no coordinates for this quest yet. Native quest tracking remains selected."); return; end
    local quest = QA.Data.byID[questID];
    point.title = quest and quest.title or ("Quest #" .. questID);
    self:SetTarget(point);
end

function Navigation:SetTarget(point)
    if not self:Valid(point.mapID, point.x, point.y) then QA:Print("Invalid waypoint coordinates."); return false; end
    self.target = point; QA.char.navigation = point;
    self.targetState = point.questID and QA.Progression:GetStatus(point.questID) or nil;
    self.applying = true;
    self:Apply(); self.applying = false; return true;
end

function Navigation:Clear()
    -- MARK: Cancel pending creation immediately; defer protected native cleanup in combat
    if InCombatLockdown() then
        self.target, QA.char.navigation, self.pending = nil, nil, false;
        self.clearPending = true; return;
    end
    self.clearPending = false;
    self.applying = true;
    self:ReleaseTomTom(); self.target = nil; QA.char.navigation = nil;
    if self.nativePoint and not InCombatLockdown() and C_Map.GetUserWaypoint and C_Map.ClearUserWaypoint then
        local current = C_Map.GetUserWaypoint();
        if current and current.uiMapID == self.nativePoint.mapID and current.position then
            local x, y = current.position:GetXY();
            if self:Valid(current.uiMapID, x, y) and math.abs(x - self.nativePoint.x) < 0.00001
                and math.abs(y - self.nativePoint.y) < 0.00001 then C_Map.ClearUserWaypoint(); end
        end
    end
    if self.nativeQuestID and C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.SetSuperTrackedQuestID then
        local id = C_SuperTrack.GetSuperTrackedQuestID();
        if QA:IsPublic(id) and id == self.nativeQuestID then C_SuperTrack.SetSuperTrackedQuestID(0); end
    end
    self.nativeQuestID = nil;
    self.nativePoint = nil; self.pending = false; self.applying = false; QA:Emit("QUESTSENTINEL_NAVIGATION_CHANGED");
end

-- MARK: World-vector conversion does not fabricate inter-continent distances
function Navigation:Vector(point)
    if not C_Map.GetWorldPosFromMapPos or not CreateVector2D then return nil; end
    local mapID = C_Map.GetBestMapForUnit("player");
    if not mapID then return nil; end
    local position = C_Map.GetPlayerMapPosition(mapID, "player");
    if not position then return nil; end
    local continent, player = C_Map.GetWorldPosFromMapPos(mapID, position);
    local destinationContinent, destination = C_Map.GetWorldPosFromMapPos(point.mapID, CreateVector2D(point.x, point.y));
    if not QA:IsPublic(continent) or not QA:IsPublic(destinationContinent)
        or not player or not destination or continent ~= destinationContinent then return nil; end
    local px, py = player:GetXY(); local tx, ty = destination:GetXY();
    if not QA:IsPublic(px) or not QA:IsPublic(py) or not QA:IsPublic(tx) or not QA:IsPublic(ty) then return nil; end
    return tx - px, ty - py;
end

-- MARK: Navigation uses existing native/TomTom displays; there is no custom arrow window
-- MARK: A player-cleared target stays cleared; refreshes never choose a new quest
function Navigation:CheckDismissal()
    if self.applying or not self.target then return; end
    if self.nativePoint and C_Map and C_Map.GetUserWaypoint then
        local current = C_Map.GetUserWaypoint();
        if not current or not current.position then self:Clear(); return; end
        local x, y = current.position:GetXY();
        if not self:Valid(current.uiMapID, x, y) or current.uiMapID ~= self.nativePoint.mapID
            or math.abs(x - self.nativePoint.x) > 0.00001 or math.abs(y - self.nativePoint.y) > 0.00001 then
            self:Clear(); return;
        end
    end
    if C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint and self.nativePoint then
        local tracking = C_SuperTrack.IsSuperTrackingUserWaypoint();
        if QA:IsPublic(tracking) and not tracking then self:Clear(); end
    end
end

function Navigation:Initialize()
    self.enabled = QA.db.navigation;
    QA:On("QUESTSENTINEL_SETTINGS_CHANGED", "Navigation", function()
        if not QA.db.navigation then self:Clear(); end
        self.enabled = QA.db.navigation;
    end);
    QA:On("PLAYER_REGEN_ENABLED", "Navigation", function() if self.clearPending then self:Clear(); elseif self.pending then self:Apply(); end end);
    for _, event in ipairs({ "USER_WAYPOINT_UPDATED", "SUPER_TRACKING_CHANGED" }) do
        QA:On(event, "Navigation", function()
            if not self.applying then self:CheckDismissal(); end
        end);
    end
    QA:On("QUESTSENTINEL_DATA_CHANGED", "Navigation", function()
        if not self.target or not self.target.questID then return; end
        local id = self.target.questID;
        local state = QA.Progression:GetStatus(id);
        if not QA.Data.byID[id] or state == "failed" or state ~= self.targetState then
            self:Clear(); return;
        end
        self:CheckDismissal();
        -- Updated objectives require a fresh explicit selection; never repin on data refresh.
    end);
    -- A saved coordinate is not authorization to recreate a dismissed waypoint on login.
    QA.char.navigation = nil;
end
