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

-- LazyVim lints on open, save and InsertLeave only, so normal mode edits (undo, dd, p) leave stale warnings behind.
vim.api.nvim_create_autocmd("TextChanged", {
  pattern = "*.scad",
  callback = function()
    require("lint").try_lint("openscad")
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
  {
    -- openscad-lsp only reports syntax errors; openscad itself also catches unknown variables, bad arguments, etc.
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = { openscad = { "openscad" } },
      linters = {
        openscad = function()
          return {
            cmd = "openscad",
            stdin = true,
            -- csg export evaluates the model without rendering its geometry
            args = { "-o", "/dev/null", "--export-format", "csg", "-" },
            -- relative use/include/import paths resolve against cwd when reading stdin
            cwd = vim.fs.dirname(vim.api.nvim_buf_get_name(0)),
            stream = "stderr",
            ignore_exitcode = true,
            -- <stdin> skips messages from used libraries; [WED] skips TRACE lines
            parser = require("lint.parser").from_pattern(
              "^([WED]%u+): (.+) in file <stdin>, line (%d+)$",
              { "severity", "message", "lnum" },
              { WARNING = vim.diagnostic.severity.WARN, DEPRECATED = vim.diagnostic.severity.WARN },
              { source = "openscad" }
            ),
          }
        end,
      },
    },
  },
}
