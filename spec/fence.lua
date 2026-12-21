-- Checks behind spec/lint_fence_spec.lua. `fences` maps a fenced global
-- name to the folder it may be read in, e.g. { TSM_API = "Integrations/TSM/" }.
-- Both functions return a list of problem strings; empty means clean.
local fence = {}

local UNDEFINED_CODES = { "111", "112", "113" }
local GLOBAL_OPTIONS = { "globals", "read_globals", "new_globals", "new_read_globals" }

local function startsWith(text, prefix)
  return text:sub(1, #prefix) == prefix
end

-- Names a globals list defines, in array form ({ "X" }) or map form ({ X = {...} }).
local function definedNames(list)
  local found = {}
  if type(list) ~= "table" then
    return found
  end
  for key, value in pairs(list) do
    if type(key) == "number" and type(value) == "string" then
      found[value] = true
    elseif type(key) == "string" then
      found[key] = true
    end
  end
  return found
end

local function stdDefines(std, name)
  if type(std) ~= "table" then
    return false
  end
  for _, option in ipairs(GLOBAL_OPTIONS) do
    if definedNames(std[option])[name] then
      return true
    end
  end
  return false
end

-- Lua pattern match, anchored. A pattern Lua rejects counts as a match, so
-- a malformed ignore is reported rather than trusted.
local function anchored(text, pattern)
  local ok, result = pcall(string.match, text, "^" .. pattern .. "$")
  return not ok or result ~= nil
end

-- True when a luacheck ignore pattern would silence an undefined-global
-- warning about `name`. Patterns are "code", "code/name" or "name"; a code
-- pattern also matches by prefix ("11" covers 113).
local function ignoreCovers(pattern, name)
  if type(pattern) ~= "string" then
    return false
  end
  local code, namePattern = pattern:match("^([^/]*)/(.*)$")
  if not code then
    if pattern:match("^[%d%.]") then
      code, namePattern = pattern, ".*"
    else
      code, namePattern = "", pattern
    end
  end
  local codeHit = false
  for _, undefined in ipairs(UNDEFINED_CODES) do
    local ok, result = pcall(string.match, undefined, "^" .. code)
    if not ok or result then
      codeHit = true
    end
  end
  return codeHit and anchored(name, namePattern ~= "" and namePattern or ".*")
end

-- Problems in one option scope: the top level (key nil) or files[key].
local function checkScope(problems, key, scope, fences)
  local label = key and ("files[\"" .. key .. "\"]") or "top level"
  local exposed = {}
  for name, folder in pairs(fences) do
    if not (key and startsWith(key, folder)) then
      exposed[name] = true
    end
  end

  for _, pattern in ipairs(type(scope.ignore) == "table" and scope.ignore or {}) do
    for name in pairs(exposed) do
      if ignoreCovers(pattern, name) then
        problems[#problems + 1] = label .. " ignores \"" .. pattern .. "\", which hides " .. name
        break
      end
    end
  end

  if scope.allow_defined or scope.allow_defined_top then
    problems[#problems + 1] = label .. " sets allow_defined, which lets any file define a fenced global"
  end

  for name in pairs(fences) do
    if stdDefines(scope.std, name) then
      problems[#problems + 1] = label .. " has an inline std that defines " .. name
      break
    end
  end
end

-- Loopholes in a loaded .luacheckrc table that would let a fenced global be
-- read outside its folder without luacheck noticing.
function fence.checkConfig(config, fences)
  local problems = {}
  checkScope(problems, nil, config, fences)
  for key, scope in pairs(type(config.files) == "table" and config.files or {}) do
    if type(scope) == "table" then
      checkScope(problems, key, scope, fences)
    end
  end
  for stdName, std in pairs(type(config.stds) == "table" and config.stds or {}) do
    for name in pairs(fences) do
      if stdDefines(std, name) then
        problems[#problems + 1] = "stds." .. tostring(stdName) .. " defines " .. name
        break
      end
    end
  end
  return problems
end

-- Ways to read a global that luacheck does not flag. Each captures the name.
local READS = {
  { "_G.", "[^%w_]_G%s*%.%s*([%a_][%w_]*)" },
  { "_G[]", "[^%w_]_G%s*%[%s*[\"']([^\"']*)[\"']%s*%]" },
  { "rawget(_G)", "[^%w_]rawget%s*%(%s*_G%s*,%s*[\"']([^\"']*)[\"']" },
  { "getfenv().", "[^%w_]getfenv%s*%b()%s*%.%s*([%a_][%w_]*)" },
  { "getfenv()[]", "[^%w_]getfenv%s*%b()%s*%[%s*[\"']([^\"']*)[\"']%s*%]" },
}

-- Problems in one source file: a fenced name read through _G, rawget or
-- getfenv outside its folder, or any inline luacheck directive outside
-- Integrations/. Aliasing _G (local G = _G) is out of scope.
function fence.scanSource(path, text, fences)
  local problems = {}
  local padded = "\n" .. text
  for _, read in ipairs(READS) do
    for name in padded:gmatch(read[2]) do
      local folder = fences[name]
      if folder and not startsWith(path, folder) then
        problems[#problems + 1] = path .. " reads " .. name .. " through " .. read[1]
      end
    end
  end
  if not startsWith(path, "Integrations/") and text:find("luacheck:", 1, true) then
    problems[#problems + 1] = path .. " has an inline luacheck directive"
  end
  return problems
end

return fence
