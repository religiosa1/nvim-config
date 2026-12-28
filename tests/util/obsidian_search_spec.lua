local search = require("util.obsidian_search")

describe("obsidian_search", function()
  it("converts a result to a picker item", function()
    local item = search.to_item(
      '{"file":"/v/Сеть.md","dir":"","name":"Сеть","name_positions":[0,1],"tags":[],'
        .. '"line":5,"col":7,"positions":[7,8],"text":"про роутер","text_col":0,"score":1}'
    )
    assert.equals("/v/Сеть.md", item.file)
    assert.same({ 5, 7 }, item.pos)
    assert.same({ 8, 9 }, item.positions)
  end)

  it("leaves out positions when only the name matched", function()
    local item = search.to_item(
      '{"file":"/v/a.md","dir":"","name":"a","name_positions":[0],"tags":[],'
        .. '"line":1,"col":0,"positions":[],"text":"","text_col":0,"score":1}'
    )
    assert.is_nil(item.positions)
  end)
end)
