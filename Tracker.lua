-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestTracker.lua: optional appearance changes to Blizzard's existing tracker.
local _, QA = ...;
local Tracker = { fonts = setmetatable({}, { __mode = "k" }), frames = setmetatable({}, { __mode = "k" }) };
QA:Register("Tracker", Tracker);

-- MARK: Native ownership: no replacement window, rows, buttons, movement or visibility hooks
function Tracker:GetFrame()
    return ObjectiveTrackerFrame or WatchFrame or QuestWatchFrame or QuestObjectiveTracker;
end

function Tracker:Apply()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false; self.frame = self:GetFrame();
    for frame, original in pairs(self.frames) do
        if frame ~= self.frame then
            frame:SetScale(original.scale); frame:SetAlpha(original.alpha); self.frames[frame] = nil;
        end
    end
    local enabled = QA.db.customizeTracker;
    if enabled and self.frame then
        local frame = self.frame;
        if not self.frames[frame] then self.frames[frame] = { scale = frame:GetScale(), alpha = frame:GetAlpha() }; end
        frame:SetScale(QA.db.trackerScale); frame:SetAlpha(QA.db.trackerAlpha);
        local paths = { sans = "Fonts\\ARIALN.TTF", serif = "Fonts\\MORPHEUS.TTF" };
        local function Visit(parent)
            if parent.GetRegions then
                for _, region in ipairs({ parent:GetRegions() }) do
                    if region.GetObjectType and region:GetObjectType() == "FontString" and region.GetFont then
                        if not self.fonts[region] then self.fonts[region] = { region:GetFont() }; end
                        local original = self.fonts[region];
                        if original[1] then region:SetFont(paths[QA.db.trackerFont] or original[1], QA.db.trackerFontSize, original[3]); end
                    end
                end
            end
            if parent.GetChildren then for _, child in ipairs({ parent:GetChildren() }) do Visit(child); end end
        end
        Visit(frame);
    else
        for frame, original in pairs(self.frames) do frame:SetScale(original.scale); frame:SetAlpha(original.alpha); end
        for label, original in pairs(self.fonts) do if original[1] then label:SetFont(unpack(original)); end end
        self.frames, self.fonts = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" });
    end
end

function Tracker:Render() self:Apply(); end
function Tracker:Toggle()
    if InCombatLockdown() then QA:Print("Toggle the native tracker after combat."); return; end
    local frame = self:GetFrame(); if frame then frame:SetShown(not frame:IsShown()); end
end

function Tracker:Initialize()
    for _, event in ipairs({ "QUESTSENTINEL_SETTINGS_CHANGED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "QUESTSENTINEL_DATA_CHANGED" }) do
        QA:On(event, "Tracker", function() self:Apply(); end);
    end
    self:Apply();
end
