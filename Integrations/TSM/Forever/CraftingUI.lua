local _, ns = ...

-- TSM's own crafting window, which can cover the default one.
local Adapter = ns.Integrations.TSM

-- Calls callback(shown, frame) each time TSM's crafting window shows or
-- hides. True if registered. TSM allows one callback per tag and throws on a
-- second, which returns false.
function Adapter.OnCraftingUI(callback)
  local api = TSM_API
  if type(api) ~= "table" or type(api.RegisterUICallback) ~= "function" then
    return false
  end
  return (pcall(api.RegisterUICallback, "CRAFTING", "Marginator", callback))
end
