local WIM = WIM;
local utils = WIM.utils;

utils.compat = utils.compat or {}

--------------------------------------
--     Compatibility Functions      --
--------------------------------------

function utils.compat.GetMouseTopFocus()
	-- Interface 11.0+
	if (GetMouseFoci) then
		return GetMouseFoci()[1]

		-- Legacy method
	else
		return GetMouseFocus()
	end
end


---------------------------------------
--- Questie Compatibility Functions ---
---------------------------------------

-- returns true if the link was handled, false otherwise
function utils.compat.Questie_OnHyperlinkClick(link, button)
	if(Questie and Questie.started and IsShiftKeyDown() and ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and button == "LeftButton") then
		if(QuestieLoader and QuestieLoader.CreateModule) then
			local QuestieLink = QuestieLoader:CreateModule("QuestieLink");

			local linkType, questId = string.split(":", link);
			if(linkType and linkType == "questie" and questId) then
				if(Questie.Debug) then
					Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieTooltips:OnHyperlinkClick] [From WIM] Relinking Quest Link to chat:", link);
				end
				questId = tonumber(questId);

				if(questId and QuestieLink and QuestieLink.GetQuestLinkStringById) then
					local questLink = QuestieLink.GetQuestLinkStringById(questId);
					if(questLink and ChatEdit_InsertLink) then
						ChatEdit_InsertLink(questLink);
						return true;
					end
				end
			end
		end
	end

	return false;
end
