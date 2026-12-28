local Obsidian = require("util.obsidian")

return {
  name = "obsidian-search-create",
  dir = vim.fn.stdpath("config"),
  lazy = true,
  init = function()
    require("which-key").add {
      { "<leader>n", group = "Obsidian notes", icon = { icon = "", color = "orange" } },
    }
    -- <leader>nf is only meaningful inside a vault, so bind it buffer-locally
    -- when we enter a buffer that lives in one (keeps it out of the global map).
    vim.api.nvim_create_autocmd("BufEnter", {
      desc = "Enable obsidian notes keymaps",
      group = vim.api.nvim_create_augroup("obsidian_inline", { clear = true }),
      pattern = "*.md",
      callback = function(args)
        if not Obsidian.get_vault(args.buf) then
          return
        end
        vim.keymap.set("n", "<leader>nf", function()
          Obsidian.insert_template()
        end, { buffer = args.buf, desc = "Insert default template" })
        vim.keymap.set("n", "<leader>nF", function()
          Obsidian.pick_and_insert_template()
        end, { buffer = args.buf, desc = "Pick and insert template" })
        -- tags search comes from LSP directly, so it must be attached. It means
        -- that we need to open some note first.
        vim.keymap.set("n", "<leader>nm", function()
          Obsidian.search_tags()
        end, { buffer = args.buf, desc = "Search notes by tag" })
      end,
    })
  end,
  keys = {
    {
      "<leader>no",
      Obsidian.open_note,
      desc = "Find obsidian note",
    },
    {
      "<leader>ns",
      Obsidian.search_note,
      desc = "Search obsidian notes",
    },
    {
      "<leader>ng",
      Obsidian.grep_note,
      desc = "Grep obsidian notes",
    },
    {
      "<leader>ni",
      Obsidian.open_inbox_note,
      desc = "Open inbox note",
    },
    {
      "<leader>nn",
      Obsidian.new_note_in_dir,
      desc = "New obsidian note (pick folder)",
    },
    {
      "<leader>nN",
      Obsidian.new_note,
      desc = "New obsidian note",
    },
    {
      "<leader>nO",
      -- Maybe this also only makes sense inside of a vault, but technically
      -- can work anywhere, so we're not gating it.
      Obsidian.open_in_obsidian,
      desc = "Open in Obsidian",
    },
  },
}
