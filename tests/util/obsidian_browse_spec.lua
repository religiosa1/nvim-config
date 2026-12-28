local browse = require("util.obsidian_browse")

describe("obsidian_browse list", function()
  local root

  before_each(function()
    root = vim.fn.tempname()
    for _, dir in ipairs { "!resources/3d print", "templates", ".obsidian" } do
      vim.fn.mkdir(vim.fs.joinpath(root, dir), "p")
    end
    for _, file in ipairs { "Сеть.md", "alpha.md", "image.png", "!resources/3d print/filament.md" } do
      vim.fn.writefile({}, vim.fs.joinpath(root, file))
    end
  end)

  after_each(function()
    vim.fn.delete(root, "rf")
  end)

  local function names(query)
    return vim.tbl_map(function(item)
      return item.name
    end, browse.list(root, query))
  end

  it("lists folders first, without ignored folders and other files", function()
    assert.same({ "!resources", "alpha", "Сеть" }, names(""))
  end)

  it("ignores case of non-latin names", function()
    assert.same({ "Сеть" }, names("сет"))
    assert.same({ 1, 2, 3, 4 }, browse.list(root, "се")[1].name_positions)
  end)

  it("takes a leading ! literally", function()
    assert.same({ "!resources" }, names("!res"))
  end)

  it("looks into subfolders", function()
    assert.same({ "filament" }, names("!resources/3d print/fil"))
    assert.same({}, names("missing/fil"))
  end)
end)
