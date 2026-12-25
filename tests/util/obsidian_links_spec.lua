local links = require("util.obsidian_links")

describe("obsidian_links", function()
  it("finds the partial link target", function()
    assert.equals("", links.partial_link("[["))
    assert.equals("!3d pr", links.partial_link("see [[!3d pr"))
    assert.equals("note#Head", links.partial_link("[[a]] and [[note#Head"))
    assert.equals("Резерв", links.partial_link("[[Резерв"))
  end)

  it("ignores everything outside of the link target", function()
    assert.is_nil(links.partial_link("plain"))
    assert.is_nil(links.partial_link("[text"))
    assert.is_nil(links.partial_link("[[note]] after"))
    assert.is_nil(links.partial_link("[[note|alias"))
    assert.is_nil(links.partial_link("if [[ -f x"))
  end)

  it("collects unique bang notes only", function()
    local function symbol(path, kind)
      return { name = path, kind = kind, location = { uri = vim.uri_from_fname(path) } }
    end
    local kinds = vim.lsp.protocol.SymbolKind
    local symbols = {
      symbol("/!res/!3d print.md", kinds.File),
      symbol("/!res/!3d print.md", kinds.Key),
      symbol("/other/!3d print.md", kinds.File),
      symbol("/!res/plain.md", kinds.File),
      symbol("/!входящие.md", kinds.File),
    }
    assert.same({ "!3d print", "!входящие" }, links.collect_bang_notes(symbols))
  end)
end)
