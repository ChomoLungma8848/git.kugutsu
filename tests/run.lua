-- Tests for lua/git. Run from the repository root:
--   lua tests/run.lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local failures, count = 0, 0
local function test(name, fn)
  count = count + 1
  local ok, err = pcall(fn)
  if ok then
    print("ok   " .. name)
  else
    failures = failures + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

test("runs on the Lua version embedded in Kugutsu", function()
  assert(_VERSION == "Lua 5.4", _VERSION)
end)

print(string.format("\n%d tests, %d failures", count, failures))
os.exit(failures == 0 and 0 or 1)
