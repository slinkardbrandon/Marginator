local helper = require("spec.helper")

describe("SkillUp", function()
  local SkillUp

  before_each(function()
    SkillUp = helper.load().SkillUp
  end)

  it("ranks orange over yellow over green, and grey gives nothing", function()
    assert.are.equal(3, SkillUp.Level(0, 8, 75))
    assert.are.equal(2, SkillUp.Level(1, 8, 75))
    assert.are.equal(1, SkillUp.Level(2, 8, 75))
    assert.is_nil(SkillUp.Level(3, 8, 75))
  end)

  it("gives nothing at the cap, even for an orange recipe", function()
    for _, cap in ipairs({ 75, 225, 300 }) do
      assert.is_nil(SkillUp.Level(0, cap, cap))
    end
    assert.are.equal(3, SkillUp.Level(0, 50, 75))
    assert.are.equal(3, SkillUp.Level(0, 225, 300))
  end)

  it("trusts the difficulty when the rank is unknown", function()
    assert.are.equal(3, SkillUp.Level(0, nil, nil))
    assert.are.equal(3, SkillUp.Level(0, 0, 0))
  end)

  it("is nil when the client gave no difficulty", function()
    assert.is_nil(SkillUp.Level(nil, 8, 75))
  end)

  it("Any finds one recipe that can give a point", function()
    assert.is_false(SkillUp.Any(nil))
    assert.is_false(SkillUp.Any({ { recipe = {} } }))
    assert.is_true(SkillUp.Any({ { recipe = {} }, { recipe = { skillUp = 1 } } }))
  end)
end)
