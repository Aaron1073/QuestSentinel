-- QuestSentinel — Angry Goose Inc. (AGI)
-- QuestNative.lua: reversible quest-log bindings and native tracker presentation.
local _, QA = ...;
local Native = {};
QA:Register("Native", Native);

function Native:Apply()
    if InCombatLockdown() then self.pending = true; return; end
    self.pending = false;
    if ClearOverrideBindings then ClearOverrideBindings(self.owner); end
    if QA.db.replaceLog and QA.db.log and SetOverrideBinding and GetBindingKey then
        local first, second = GetBindingKey("TOGGLEQUESTLOG");
        if first then SetOverrideBinding(self.owner, false, first, "QUESTSENTINEL_TOGGLE"); end
        if second then SetOverrideBinding(self.owner, false, second, "QUESTSENTINEL_TOGGLE"); end
    end
    -- Native tracker, timers and NPC windows retain their own visibility and controls.

end

function Native:Initialize()
    self.owner = CreateFrame("Frame", "QuestSentinelBindingOwner");
    for _, event in ipairs({ "UPDATE_BINDINGS", "ADDON_LOADED", "PLAYER_ENTERING_WORLD",
        "PLAYER_REGEN_ENABLED", "QUESTSENTINEL_SETTINGS_CHANGED" }) do
        QA:On(event, "Native", function() self:Apply(); end);
    end
    -- Only the quest-log key is redirected. Other native windows are never suppressed.
    self:Apply();
end
