-- Wild: On-screen error text
local ADDON_NAME, Wild = ...

local previousAlpha

function Wild.UpdateErrorText()
    local frame = UIErrorsFrame
    if not frame then return end

    -- Change visibility without blocking Blizzard's message handlers or sounds.
    if Wild.IsFeatureEnabled("hideerrors") then
        if previousAlpha == nil then
            previousAlpha = frame:GetAlpha()
            frame:SetAlpha(0)
        end
    elseif previousAlpha ~= nil then
        frame:Clear()
        frame:SetAlpha(previousAlpha)
        previousAlpha = nil
    end
end
