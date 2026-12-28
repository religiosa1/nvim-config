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

  describe("format", function()
    -- format() uses the highlight helpers of snacks, which the bare test init doesn't load
    vim.opt.rtp:append(vim.fn.stdpath("data") .. "/lazy/snacks.nvim")
    require("snacks")

    local item = search.to_item(
      '{"file":"/v/dir/note.md","dir":"dir","name":"note","name_positions":[0],"tags":["tag"],'
        .. '"line":5,"col":0,"positions":[0],"text":"text","text_col":0,"score":1}'
    )

    --- Render the row, and list the pieces of it highlighted as matches
    local function render(filename_first)
      local picker = { opts = { formatters = { file = { filename_first = filename_first } } } }
      local chunks = search.format(item, picker)
      local text, matched = "", {}
      for _, chunk in ipairs(chunks) do
        text = text .. (chunk[1] or "")
      end
      for _, chunk in ipairs(chunks) do
        if chunk.col then
          matched[#matched + 1] = text:sub(chunk.col + 1, chunk.end_col)
        end
      end
      return text, matched
    end

    it("shows the folder before the name by default", function()
      local text, matched = render(false)
      assert.equals("dir/note #tag  text", text)
      assert.same({ "n", "t" }, matched)
    end)

    it("shows the folder last with filename_first", function()
      local text, matched = render(true)
      assert.equals("note #tag  text  dir", text)
      assert.same({ "n", "t" }, matched)
    end)
  end)
end)
