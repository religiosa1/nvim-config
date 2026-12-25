-- Configuration for OpenSCAD files.

vim.api.nvim_create_autocmd("FileType", {
  pattern = "openscad",
  callback = function(ev)
    -- openscad-lsp's formatter has odd, mostly unconfigurable style; <leader>cf still runs it
    vim.b[ev.buf].autoformat = false

    vim.keymap.set("n", "<localleader>r", function()
      local run = require("util.run")
      run.file(ev.buf, { "openscad" }, run.detached)
    end, { buffer = ev.buf, desc = "Open current file in OpenSCAD" })
  end,
})

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- https://github.com/Leathong/openscad-LSP
        openscad_lsp = {},
      },
    },
  },
}
