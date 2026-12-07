--!strict

local SaveData = {}

export type Fields = { [string]: any }
export type Record = {
	LegacyImported: boolean,
	Player: Fields,
}

function SaveData.ImportLegacy(record: Record, raw: unknown): boolean
	if record.LegacyImported then
		return true
	end
	if raw ~= nil and typeof(raw) ~= "table" then
		return false
	end

	local data = if typeof(raw) == "table" then table.clone(raw :: Fields) else {}
	if typeof(data.ClassSkills) ~= "table" and typeof(data.ClassSkillLevels) == "table" then
		data.ClassSkills = table.clone(data.ClassSkillLevels)
	end
	record.Player = data
	record.LegacyImported = true
	return true
end

function SaveData.Merge(data: Fields, changes: Fields)
	for key, value in changes do
		local previous = data[key]
		if typeof(previous) == "table" and typeof(value) == "table" then
			local merged = table.clone(previous)
			for field, item in value do
				merged[field] = item
			end
			data[key] = merged
		else
			data[key] = value
		end
	end
end

return SaveData
