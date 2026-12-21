-- The generated samples in docs/addons must load as plain Lua 5.1 and define
-- the globals their addon doc describes. Paths are relative to the repo root,
-- which is where busted runs.

local SAMPLES = {
  ["docs/addons/auctionator.sample.lua"] = { "AUCTIONATOR_PRICE_DATABASE_DECODED", "AUCTIONATOR_VENDOR_PRICE_CACHE" },
  ["docs/addons/foreverledger.sample.lua"] = { "ForeverLedgerDB" },
  ["docs/addons/tsm-appdata.sample.lua"] = { "TSM_APPDATA_BLOCKS", "TSM_APPDATA_DECODED" },
  ["docs/addons/tsm-savedvars.sample.lua"] = { "TSM_ACCOUNTING_CSV", "TSM_DB_KEYS" },
}

describe("addon samples", function()
  for path, globals in pairs(SAMPLES) do
    it(path .. " loads and defines its globals", function()
      local chunk, err = loadfile(path)
      assert.is_nil(err)
      assert.is_function(chunk)
      local env = {}
      setfenv(chunk, env)
      chunk()
      for _, name in ipairs(globals) do
        assert.is_table(env[name], name)
      end
    end)
  end
end)
