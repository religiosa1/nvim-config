local tags = require("util.obsidian_tags")

describe("obsidian_tags", function()
  --- "|" marks the cursor
  local function partial(lines)
    for row, line in ipairs(lines) do
      local col = line:find("|", 1, true)
      if col then
        lines[row] = line:gsub("|", "")
        return tags.partial_tag(lines, row, col - 1)
      end
    end
  end

  it("finds the partial tag in every tags style", function()
    assert.equals("li", partial { "---", "tags: li|", "---" })
    assert.equals("go", partial { "---", "tags: linux, go|", "---" })
    assert.equals("go", partial { "---", "tags: linux,go|", "---" })
    assert.equals("", partial { "---", "tags: [|]", "---" })
    assert.equals("go", partial { "---", "title: x", "tags: [linux, go|]", "---" })
    assert.equals("sys", partial { "---", "tags:", "  - linux", "  - sys|", "---" })
    assert.equals("", partial { "---", "tags:", "- |", "---" })
  end)

  it("keeps nested, hyphenated and non-latin tags whole", function()
    assert.equals("dev/go-l", partial { "---", "tags: [dev/go-l|]", "---" })
    assert.equals("день", partial { "---", "tags: [день|]", "---" })
  end)

  it("ignores everything outside of the tags value", function()
    assert.is_nil(partial { "tags: li|" })
    assert.is_nil(partial { "---", "title: li|", "---" })
    assert.is_nil(partial { "---", "ta|gs: linux", "---" })
    assert.is_nil(partial { "---", "tags: [linux]|", "---" })
    assert.is_nil(partial { "---", "tags: linux # no|", "---" })
    assert.is_nil(partial { "---", "tags: [linux]", "aliases:", "  - li|", "---" })
    assert.is_nil(partial { "---", "a: b", "---", "tags: li|" })
    assert.is_nil(partial { "---", "a: b", "---", "- li|" })
  end)

  it("collects unique tags, skipping the cursor line and non-tags", function()
    local function symbol(name, path, line, kind)
      local position = { line = line, character = 0 }
      return {
        name = name,
        kind = kind or vim.lsp.protocol.SymbolKind.Constant,
        location = { uri = vim.uri_from_fname(path), range = { start = position, ["end"] = position } },
      }
    end
    local symbols = {
      symbol("#li", "/заметка.md", 1),
      symbol("#linux", "/b.md", 1),
      symbol("#linux", "/c.md", 1),
      symbol("#vim", "/заметка.md", 5),
      symbol("Heading", "/b.md", 3, vim.lsp.protocol.SymbolKind.String),
    }
    assert.same({ "linux", "vim" }, tags.collect_tags(symbols, "/заметка.md", 2))
  end)
end)
