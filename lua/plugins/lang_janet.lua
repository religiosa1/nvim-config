-- Configuration for janet language.
-- see also ./rainbow.lua
-- https://janet-lang.org/

vim.filetype.add({
  extension = { janet = "janet", jdn = "janet" },
})
vim.keymap.set("x", "<localleader>c", function()
  local region = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = vim.fn.mode() })
  local input = table.concat(region, "\n")
  local output = vim.fn.system("janet -q", input)
  vim.notify(output)
end, { desc = "Run Janet Selection" })

vim.api.nvim_create_autocmd("FileType", {
  pattern = "janet",
  callback = function(ev)
    vim.keymap.set("n", "<localleader>r", function()
      require("util.run").file(ev.buf, { "janet" })
    end, { buffer = ev.buf, desc = "Run current file with janet" })

    vim.keymap.set("n", "<localleader>c", function()
      local output = vim.fn.system("janet -q", ev.buf)
      vim.notify(output)
    end, { buffer = ev.buf, desc = "Run Janet Snippet" })
  end,
})

return {
  {
    "nvim-treesitter/nvim-treesitter",
    ft = "janet",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, { "janet_simple" })
    end,
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        janet = { "janet-format" },
      },
    },
  },
}
