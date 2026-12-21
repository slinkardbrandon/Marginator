local _, ns = ...

-- Pulls reagents out of the character bank. Needs the bank window open and
-- a hardware event, so it only ever runs from a button click.
local Bank = {}
ns.Bank = Bank

function Bank.IsOpen()
  return ns.Integrations.Blizzard.IsBankOpen()
end
