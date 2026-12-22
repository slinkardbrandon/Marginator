local helper = require("spec.helper")

-- The .toc and the folder manifests decide what the game loads. These tests
-- keep them in step with the files on disk.
local TOC = "Marginator.toc"
local FOLDERS = { "Static", "Core", "Data", "Integrations", "UI", "Main" }

local function listFiles(pattern)
  local existing = {}
  for _, folder in ipairs(FOLDERS) do
    local probe = io.open(folder .. "/.", "r")
    if probe then
      probe:close()
      existing[#existing + 1] = folder
    end
  end
  local found = {}
  local pipe = assert(io.popen("find " .. table.concat(existing, " ") .. " -type f -name '" .. pattern .. "'"))
  for line in pipe:lines() do
    found[#found + 1] = line
  end
  pipe:close()
  table.sort(found)
  return found
end

-- Every manifest reachable from the .toc, ignoring load conditions, and how
-- many times each .lua path is listed across them.
local function walk()
  local manifests, scripts = {}, {}
  local function visit(path)
    manifests[path] = true
    for _, entry in ipairs(helper.readManifest(path)) do
      if entry.kind == "Include" then
        visit(entry.path)
      else
        scripts[entry.path] = (scripts[entry.path] or 0) + 1
      end
    end
  end
  for _, line in ipairs(helper.readToc(TOC)) do
    if line.path:match("%.xml$") then
      visit(line.path)
    end
  end
  return manifests, scripts
end

describe("manifests", function()
  it("list every addon .lua file exactly once", function()
    local _, scripts = walk()
    for _, path in ipairs(listFiles("*.lua")) do
      assert.equal(1, scripts[path], path .. " should be listed in exactly one manifest")
    end
  end)

  it("list only files that exist", function()
    local _, scripts = walk()
    for path in pairs(scripts) do
      local file = io.open(path, "r")
      assert.is_not_nil(file, path .. " is listed but missing")
      file:close()
    end
  end)

  it("are all reachable from the .toc", function()
    local manifests = walk()
    local onDisk = listFiles("Manifest.xml")
    assert.is_true(#onDisk > 0)
    for _, path in ipairs(onDisk) do
      assert.is_true(manifests[path] == true, path .. " is not reachable from " .. TOC)
    end
  end)

  it("gate every variant line with AllowLoadGameType", function()
    local variantLines = 0
    for _, line in ipairs(helper.readToc(TOC)) do
      if line.path:match("/Forever/") or line.path:match("/Retail/") then
        variantLines = variantLines + 1
        assert.is_true(line.allow ~= nil and #line.allow > 0, line.path .. " has no AllowLoadGameType")
      end
    end
    assert.is_true(variantLines > 0, "no .toc line points into a variant folder")
  end)
end)
