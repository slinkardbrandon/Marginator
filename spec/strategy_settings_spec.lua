local helper = require("spec.helper")

-- What the Settings page and the slash commands do to MarginatorDB.strategy.
describe("Strategy settings", function()
  local Strategy, saved

  before_each(function()
    Strategy = helper.load().Strategy
    saved = { preset = "peddler", dials = {} }
  end)

  describe("SetPreset", function()
    it("switches the preset and clears the changed dials", function()
      saved.dials.worthOfHour = 50
      assert.is_true(Strategy.SetPreset(saved, "hermit"))
      assert.are.same({ preset = "hermit", dials = {} }, saved)
    end)

    it("leaves everything alone for an unknown preset", function()
      saved.dials.worthOfHour = 50
      assert.is_false(Strategy.SetPreset(saved, "goblin"))
      assert.are.same({ preset = "peddler", dials = { worthOfHour = 50 } }, saved)
    end)
  end)

  describe("SetDial", function()
    it("stores a changed value and clears it again at the preset's own", function()
      assert.is_true(Strategy.SetDial(saved, "worthOfHour", 50))
      assert.are.equal(50, saved.dials.worthOfHour)
      assert.is_true(Strategy.Resolve(saved).custom)
      assert.is_true(Strategy.SetDial(saved, "worthOfHour", 30))
      assert.is_nil(saved.dials.worthOfHour)
      assert.is_false(Strategy.Resolve(saved).custom)
    end)

    it("refuses an unusable value, an unknown dial and the hassle table", function()
      assert.is_false(Strategy.SetDial(saved, "patienceDays", 0))
      assert.is_false(Strategy.SetDial(saved, "goblins", 3))
      assert.is_false(Strategy.SetDial(saved, "hassle", 3))
      assert.are.same({}, saved.dials)
    end)

    it("takes only the listed values for a choice", function()
      assert.is_true(Strategy.SetDial(saved, "goal", "net"))
      assert.are.equal("net", saved.dials.goal)
      assert.is_false(Strategy.SetDial(saved, "goal", "fame"))
      assert.are.equal("net", saved.dials.goal)
    end)

    it("ResetDial goes back to the preset's value", function()
      Strategy.SetDial(saved, "worthOfHour", 50)
      Strategy.ResetDial(saved, "worthOfHour")
      assert.are.equal(30, Strategy.Resolve(saved).worthOfHour)
      assert.is_false(Strategy.Resolve(saved).custom)
    end)
  end)

  describe("SetHassle", function()
    it("adds, changes and removes one recipe's tax", function()
      assert.is_true(Strategy.SetHassle(saved, 17635, 2))
      assert.is_true(Strategy.SetHassle(saved, 17187, 1))
      assert.are.same({ [17635] = 2, [17187] = 1 }, saved.dials.hassle)
      Strategy.SetHassle(saved, 17187, 0)
      Strategy.SetHassle(saved, 17635, 0)
      assert.is_nil(saved.dials.hassle)
    end)

    it("refuses a negative or broken amount", function()
      assert.is_false(Strategy.SetHassle(saved, 17635, -1))
      assert.is_false(Strategy.SetHassle(saved, 17635, 0 / 0))
      assert.is_false(Strategy.SetHassle(saved, nil, 1))
      assert.is_nil(saved.dials.hassle)
    end)
  end)

  describe("DIALS", function()
    it("lists every dial once, with the five main ones in order", function()
      local seen, main = {}, {}
      for _, dial in ipairs(Strategy.DIALS) do
        assert.is_nil(seen[dial.name], dial.name .. " is listed twice")
        seen[dial.name] = true
        assert.is_string(dial.label)
        assert.is_string(dial.help)
        if dial.main then
          main[#main + 1] = dial.name
        end
      end
      for name in pairs(Strategy.PRESETS.classic) do
        assert.is_true(seen[name] == true, name .. " is missing")
      end
      assert.are.same({ "worthOfHour", "patienceDays", "reserve", "maxPicks", "goal" }, main)
    end)

    it("describes every preset", function()
      for _, key in ipairs(Strategy.PRESET_ORDER) do
        assert.is_string(Strategy.PRESET_NOTES[key])
      end
    end)
  end)

  describe("DialText", function()
    it("shows money, time, shares and counts in their own units", function()
      assert.are.equal("30g an hour", Strategy.DialText("worthOfHour", 30))
      assert.are.equal("7 days", Strategy.DialText("patienceDays", 7))
      assert.are.equal("1 day", Strategy.DialText("patienceDays", 1))
      assert.are.equal("15%", Strategy.DialText("reserve", 0.15))
      assert.are.equal("12.5%", Strategy.DialText("reserve", 0.125))
      assert.are.equal("1.5 hours", Strategy.DialText("sellingHours", 1.5))
      assert.are.equal("8", Strategy.DialText("maxPicks", 8))
      assert.are.equal("Gold per hour", Strategy.DialText("goal", "perHour"))
    end)

    it("counts the recipes with a hassle tax", function()
      assert.are.equal("None", Strategy.DialText("hassle", {}))
      assert.are.equal("1 recipe", Strategy.DialText("hassle", { [1] = 2 }))
      assert.are.equal("2 recipes", Strategy.DialText("hassle", { [1] = 2, [2] = 1 }))
    end)
  end)

  describe("ParseDial", function()
    it("reads what DialText shows, with or without the unit", function()
      assert.are.equal(0.15, Strategy.ParseDial("reserve", "15"))
      assert.are.equal(0.15, Strategy.ParseDial("reserve", " 15% "))
      assert.are.equal(45, Strategy.ParseDial("worthOfHour", "45g an hour"))
      assert.are.equal(1.5, Strategy.ParseDial("sellingHours", "1.5"))
    end)

    it("round-trips every numeric value of every preset", function()
      for _, key in ipairs(Strategy.PRESET_ORDER) do
        for _, name in ipairs(Strategy.NumericDials()) do
          local value = Strategy.PRESETS[key][name]
          assert.are.equal(value, Strategy.ParseDial(name, Strategy.DialText(name, value)), key .. " " .. name)
        end
      end
    end)

    it("is nil for text and for a value the dial can't take", function()
      assert.is_nil(Strategy.ParseDial("worthOfHour", ""))
      assert.is_nil(Strategy.ParseDial("worthOfHour", "lots"))
      assert.is_nil(Strategy.ParseDial("worthOfHour", "-5"))
      assert.is_nil(Strategy.ParseDial("maxPicks", "2.5"))
      assert.is_nil(Strategy.ParseDial("reserve", "150"))
      assert.is_nil(Strategy.ParseDial("lookbackDays", "60"))
      assert.is_nil(Strategy.ParseDial("goal", "net"))
    end)
  end)

  describe("StepDial", function()
    it("moves to the next step, also from between two", function()
      assert.are.equal(35, Strategy.StepDial("worthOfHour", 30, 1))
      assert.are.equal(25, Strategy.StepDial("worthOfHour", 30, -1))
      assert.are.equal(35, Strategy.StepDial("worthOfHour", 32, 1))
      assert.are.equal(30, Strategy.StepDial("worthOfHour", 32, -1))
    end)

    it("stops at the dial's limits", function()
      assert.are.equal(0, Strategy.StepDial("worthOfHour", 0, -1))
      assert.are.equal(1, Strategy.StepDial("patienceDays", 1, -1))
      assert.are.equal(1, Strategy.StepDial("reserve", 1, 1))
      assert.are.equal(28, Strategy.StepDial("lookbackDays", 28, 1))
    end)

    it("never goes up on a click down from a typed value below one step", function()
      assert.are.equal(3, Strategy.StepDial("maxQuantity", 3, -1))
      assert.are.equal(0, Strategy.StepDial("positionLimit", 0, -1))
      assert.are.equal(5, Strategy.StepDial("maxQuantity", 3, 1))
    end)

    it("steps back onto the preset's value exactly, so it stops being custom", function()
      for _, key in ipairs(Strategy.PRESET_ORDER) do
        for _, name in ipairs(Strategy.NumericDials()) do
          local value = Strategy.PRESETS[key][name]
          local up = Strategy.StepDial(name, value, 1)
          if up ~= value then
            assert.are.equal(value, Strategy.StepDial(name, up, -1), key .. " " .. name)
          end
          assert.is_true(Strategy.ValidDial(name, up))
        end
      end
    end)

    it("moves a choice to the next value and wraps", function()
      assert.are.equal("perHour", Strategy.StepDial("goal", "net", 1))
      assert.are.equal("net", Strategy.StepDial("goal", "perHour", 1))
      assert.are.equal("perHour", Strategy.StepDial("goal", "net", -1))
    end)
  end)

  describe("DialUsed", function()
    it("is false for the dials the demand model never reads", function()
      local classic = Strategy.Resolve(nil)
      assert.is_false(Strategy.DialUsed(classic, "patienceDays"))
      assert.is_false(Strategy.DialUsed(classic, "positionLimit"))
      assert.is_true(Strategy.DialUsed(classic, "floodDays"))
      assert.is_true(Strategy.DialUsed(classic, "maxQuantity"))

      local peddler = Strategy.Resolve(saved)
      assert.is_true(Strategy.DialUsed(peddler, "patienceDays"))
      assert.is_false(Strategy.DialUsed(peddler, "floodDays"))
      assert.is_true(Strategy.DialUsed(peddler, "marketShare"))
    end)
  end)
end)
