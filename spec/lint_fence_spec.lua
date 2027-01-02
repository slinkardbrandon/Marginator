-- Each upstream global may only be read inside its own Integrations/ folder.
-- luacheck enforces that through .luacheckrc; these tests make sure the
-- config still says so, that luacheck really flags a leak, and that nobody
-- reads a fenced global through a door luacheck does not watch.
local FENCES = {
  Auctionator = "Integrations/Auctionator/",
  AuctionatorCancellingFrame = "Integrations/Auctionator/",
  TSM_API = "Integrations/TSM/",
  TSM_APPHELPER_LOAD_DATA = "Integrations/TSM/",
  C_TradeSkillUI = "Integrations/Blizzard/",
  BankFrame = "Integrations/Blizzard/",
  C_Container = "Integrations/Blizzard/",
  C_Item = "Integrations/Blizzard/",
  C_AuctionHouse = "Integrations/Blizzard/",
  Item = "Integrations/Blizzard/",
  GetItemCount = "Integrations/Blizzard/",
  Constants = "Integrations/Blizzard/",
  NUM_BAG_SLOTS = "Integrations/Blizzard/",
  GetSpellBaseCooldown = "Integrations/Blizzard/",
  C_Spell = "Integrations/Blizzard/",
  UnitCastingInfo = "Integrations/Blizzard/",
  UnitName = "Integrations/Blizzard/",
  GetRealmName = "Integrations/Blizzard/",
  GetMoney = "Integrations/Blizzard/",
  GetProfessions = "Integrations/Blizzard/",
  GetProfessionInfo = "Integrations/Blizzard/",
  ProfessionsFrame = "Integrations/Blizzard/",
  HideUIPanel = "Integrations/Blizzard/",
  ProfessionsFrameTabSideBar = "Integrations/Blizzard/",
  GetCVarBool = "Integrations/Blizzard/",
  GetInboxInvoiceInfo = "Integrations/Blizzard/",
  GetInboxHeaderInfo = "Integrations/Blizzard/",
  GetInboxItem = "Integrations/Blizzard/",
  GetInboxNumItems = "Integrations/Blizzard/",
  TakeInboxMoney = "Integrations/Blizzard/",
  TakeInboxItem = "Integrations/Blizzard/",
  AutoLootMailItem = "Integrations/Blizzard/",
  AUCTION_EXPIRED_MAIL_SUBJECT = "Integrations/Blizzard/",
}

local SCANNED = { "Static", "Core", "Data", "Integrations", "UI", "Main" }

local function fence()
  return dofile("spec/fence.lua")
end

local function startsWith(text, prefix)
  return text:sub(1, #prefix) == prefix
end

-- Runs .luacheckrc the way luacheck does: `files` makes its own entries.
local function loadConfig()
  local chunk = assert(loadfile(".luacheckrc"))
  local files = setmetatable({}, {
    __index = function(t, key)
      t[key] = {}
      return t[key]
    end,
  })
  local env = { files = files, stds = {} }
  setfenv(chunk, env)
  chunk()
  setmetatable(files, nil)
  return env
end

local function readAll(path)
  local file = assert(io.open(path, "r"))
  local text = file:read("*a")
  file:close()
  return text
end

local function luaFiles()
  local found = {}
  local pipe = assert(io.popen("find " .. table.concat(SCANNED, " ") .. " -type f -name '*.lua'"))
  for line in pipe:lines() do
    found[#found + 1] = line
  end
  pipe:close()
  return found
end

-- True when luacheck reports reading `name` as undefined in a file at `path`.
local function flagged(name, path)
  local command = "luacheck --config .luacheckrc --formatter plain --codes --filename " .. path .. " -"
  local tmp = os.tmpname()
  local file = assert(io.open(tmp, "w"))
  file:write("local x = " .. name .. "\nreturn x\n")
  file:close()
  local pipe = assert(io.popen(command .. " < " .. tmp))
  local output = pipe:read("*a")
  pipe:close()
  os.remove(tmp)
  return output:find("W113", 1, true) ~= nil and output:find("'" .. name .. "'", 1, true) ~= nil, output
end

describe("lint fences", function()
  describe("static config", function()
    local config = loadConfig()

    local function names(list)
      local found = {}
      for key, value in pairs(list or {}) do
        if type(key) == "number" then
          found[value] = true
        else
          found[key] = true
        end
      end
      return found
    end

    it("keeps fenced names out of the top-level globals", function()
      for name in pairs(FENCES) do
        for _, option in ipairs({ "globals", "read_globals", "new_globals", "new_read_globals" }) do
          assert.is_nil(names(config[option])[name], name .. " is in top-level " .. option)
        end
      end
    end)

    it("lists fenced names only for files in their own folder", function()
      local seen = {}
      for key, options in pairs(config.files) do
        for name, folder in pairs(FENCES) do
          for _, option in ipairs({ "globals", "read_globals", "new_globals", "new_read_globals" }) do
            if names(options[option])[name] then
              seen[name] = true
              assert.is_true(startsWith(key, folder), "files[\"" .. key .. "\"] lists " .. name)
            end
          end
        end
      end
      for name in pairs(FENCES) do
        assert.is_true(seen[name], name .. " is not granted to its own folder")
      end
    end)

    it("has no loopholes", function()
      assert.same({}, fence().checkConfig(config, FENCES))
    end)
  end)

  describe("luacheck probe", function()
    for name, folder in pairs(FENCES) do
      local other = folder == "Integrations/TSM/" and "Integrations/Auctionator/Forever/Leak.lua"
        or "Integrations/TSM/Forever/Leak.lua"
      for _, path in ipairs({ "Core/Leak.lua", "Data/Leak.lua", "UI/Leak.lua", "Main/Leak.lua", other }) do
        it("flags " .. name .. " in " .. path, function()
          local hit, output = flagged(name, path)
          assert.is_true(hit, output)
        end)
      end

      it("allows " .. name .. " in its own folder", function()
        local hit, output = flagged(name, folder .. "Forever/Leak.lua")
        assert.is_false(hit, output)
      end)
    end
  end)

  describe("checkConfig", function()
    local function problems(config)
      return #fence().checkConfig(config, FENCES)
    end

    it("passes a clean config", function()
      assert.equal(0, problems({
        read_globals = { "time" },
        files = { ["Integrations/TSM/**/*.lua"] = { read_globals = { "TSM_API" } } },
      }))
    end)

    it("flags a files override that ignores undefined reads", function()
      assert.equal(1, problems({ files = { ["Core/**/*.lua"] = { ignore = { "113" } } } }))
    end)

    it("flags a files override that ignores undefined writes", function()
      assert.equal(1, problems({ files = { ["Data/Market"] = { ignore = { "111" } } } }))
    end)

    it("flags a files override that ignores undefined fields", function()
      assert.equal(1, problems({ files = { ["UI"] = { ignore = { "112" } } } }))
    end)

    it("flags a files override that ignores a pattern covering 113", function()
      assert.equal(1, problems({ files = { ["UI"] = { ignore = { "11" } } } }))
    end)

    it("flags an ignore in another upstream's folder", function()
      assert.equal(1, problems({ files = { ["Integrations/TSM/**/*.lua"] = { ignore = { "113/Auctionator" } } } }))
    end)

    it("flags a top-level ignore", function()
      assert.equal(1, problems({ ignore = { "113" } }))
    end)

    it("flags allow_defined_top in a files override", function()
      assert.equal(1, problems({ files = { ["Core"] = { allow_defined_top = true } } }))
    end)

    it("flags a custom std that defines a fenced name", function()
      assert.equal(1, problems({ stds = { wow = { read_globals = { "Auctionator" } } } }))
    end)

    it("flags a custom std defined in map form", function()
      assert.equal(1, problems({ stds = { wow = { globals = { TSM_API = { fields = {} } } } } }))
    end)

    it("flags an inline std table in a files override", function()
      assert.equal(1, problems({ files = { ["Core"] = { std = { read_globals = { "TSM_APPHELPER_LOAD_DATA" } } } } }))
    end)
  end)

  describe("scanSource", function()
    local function problems(path, text)
      return #fence().scanSource(path, text, FENCES)
    end

    it("passes clean source", function()
      assert.equal(0, problems("Data/Prices.lua", "local a = ns.Integrations.Auctionator\nreturn a\n"))
    end)

    it("flags _G.Name", function()
      assert.equal(1, problems("Data/X.lua", "local a = _G.Auctionator"))
    end)

    it("flags _G[\"Name\"]", function()
      assert.equal(1, problems("Data/X.lua", "local a = _G[\"TSM_API\"]"))
    end)

    it("flags _G['Name']", function()
      assert.equal(1, problems("Core/X.lua", "local a = _G['TSM_API']"))
    end)

    it("flags spaced _G [ \"Name\" ]", function()
      assert.equal(1, problems("UI/X.lua", "local a = _G [ \"Auctionator\" ]"))
    end)

    it("flags spaced _G . Name", function()
      assert.equal(1, problems("UI/X.lua", "local a = _G . Auctionator"))
    end)

    it("flags rawget(_G, \"Name\")", function()
      assert.equal(1, problems("Main/X.lua", "local a = rawget(_G, \"TSM_APPHELPER_LOAD_DATA\")"))
    end)

    it("flags rawget(_G, 'Name')", function()
      assert.equal(1, problems("Main/X.lua", "local a = rawget( _G , 'Auctionator' )"))
    end)

    it("flags getfenv().Name", function()
      assert.equal(1, problems("Data/X.lua", "local a = getfenv(1).Auctionator"))
    end)

    it("flags getfenv()[\"Name\"]", function()
      assert.equal(1, problems("Data/X.lua", "local a = getfenv()[\"TSM_API\"]"))
    end)

    it("flags a fenced name in another upstream's folder", function()
      assert.equal(1, problems("Integrations/TSM/Forever/X.lua", "local a = _G.Auctionator"))
    end)

    it("allows a fenced name in its own folder", function()
      assert.equal(0, problems("Integrations/Auctionator/Forever/X.lua", "local a = _G.Auctionator"))
    end)

    it("matches whole identifiers only", function()
      assert.equal(0, problems("Data/X.lua", "local a = _G.AuctionatorFoo\nlocal b = _G[\"TSM_API_X\"]"))
    end)

    it("flags an inline luacheck directive outside Integrations", function()
      assert.equal(1, problems("Data/X.lua", "local a = 1 -- luacheck: ignore"))
    end)

    it("allows an inline luacheck directive inside Integrations", function()
      assert.equal(0, problems("Integrations/TSM/Forever/X.lua", "local a = 1 -- luacheck: ignore"))
    end)
  end)

  it("finds nothing in the real tree", function()
    local found = {}
    for _, path in ipairs(luaFiles()) do
      for _, problem in ipairs(fence().scanSource(path, readAll(path), FENCES)) do
        found[#found + 1] = problem
      end
    end
    assert.same({}, found)
  end)
end)
