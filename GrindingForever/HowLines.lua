-- How lines: the one lookup for GF's own "how to do it" line on a quest step.
local _, ns = ...
local HowLines = {}
ns.HowLines = HowLines

-- Returns the line and its level ('sure', 'checked' or 'unchecked'), or nothing when GF has no line.
function HowLines.For(questID)
    local data = ns.HowLineData
    local line = data and type(questID) == 'number' and data.lines[questID]
    if not line then return end
    return line, data.checked[questID] and 'checked' or data.unchecked[questID] and 'unchecked' or 'sure'
end

-- On the parchment step list: "How:" in GF's teal, the line in the step's own ink; unchecked lines paler and marked.
local LABEL = {sure = '|cff057361How:|r ', checked = '|cff057361How:|r ', unchecked = '|cff468273How:|r '}
local UNCHECKED = '|cff573b21%s (unchecked)|r'

local TOOLTIP_LABEL = '|cffe8be46How:|r '
local LONG = 200

-- Inside a dungeon, a quest whose only task is the hand-in (Searching for the Lost Satchel: click Maur Grimtotem's
-- corpse) has its "do it" on the hand-in step (ticket zone-rings 16).
local function handInOnly(step)
    if step.kind ~= 'turnin' or not step.insideStep then return false end
    local data = ns.ForeverQuestData
    local q = data and data.quests and data.quests[step.quest]
    return q ~= nil and not (q.objectives and q.objectives[1])
end

-- Only a quest's own "do it" step gets a How line, and never a quest GF already guides with hand-written steps.
local function stepLine(step, procedures)
    if type(step) ~= 'table' or step.procedure or step.materialBoard then return end
    if step.kind ~= 'objective' and not handInOnly(step) then return end
    if procedures and procedures.Has(step.quest) then return end
    return HowLines.For(step.quest)
end

-- A line over 200 characters is cut to its first sentence; returns nothing when the line stays whole.
local function shortened(line)
    if #line <= LONG then return end
    local stop = line:find('. ', 1, true)
    return stop and line:sub(1, stop) .. ' (more on hover)'
end

-- The How line for a selected step, ready to show on the parchment, or nothing.
function HowLines.Display(step, procedures)
    local line, level = stepLine(step, procedures)
    if not line then return end
    line = shortened(line) or line
    return LABEL[level] .. (level == 'unchecked' and UNCHECKED:format(line) or line)
end

-- The whole line for the step's hover tooltip (dark), only when the step shows a shortened line.
function HowLines.Tooltip(step, procedures)
    local line, level = stepLine(step, procedures)
    if not line or not shortened(line) then return end
    return TOOLTIP_LABEL .. line .. (level == 'unchecked' and ' (unchecked)' or '')
end
