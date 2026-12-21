return {
  {
    "nvim-mini/mini.keymap",
    config = function()
      local keymap = require("mini.keymap")
      keymap.map_multistep("i", "<A-Tab>", { "jump_after_close", "jump_after_tsnode" })
      keymap.map_multistep("i", "<A-S-Tab>", { "jump_before_open", "jump_before_tsnode" })
      -- jump_after_close and jump_before_open are insert only. Unmapped, nvim takes <A-Tab> as <Esc><Tab>, toggling a fold.
      vim.keymap.set({ "n", "x" }, "<A-Tab>", function()
        vim.fn.search([=[[)\]}"'`]]=], "W")
      end, { desc = "Jump to next closing bracket/quote" })
      vim.keymap.set({ "n", "x" }, "<A-S-Tab>", function()
        vim.fn.search([=[[(\[{"'`]]=], "bW")
      end, { desc = "Jump to previous opening bracket/quote" })
    end,
  },
}
