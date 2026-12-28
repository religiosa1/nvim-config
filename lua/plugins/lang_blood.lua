-- Configuration for Blood language.
-- https://github.com/anomalyco/blood/blob/dev/editors/nvim/README.md
--
-- NOTE: ftplugin/blood.lua, indent/blood.lua, lua/blood/ and queries/blood/ are copies of editors/nvim from
-- that repo (v0.0.25). lazy.nvim can't load a plugin from a subfolder, and the whole repo is 250 MB.

vim.filetype.add {
  extension = { blood = "blood" },
}

vim.api.nvim_create_autocmd("User", {
  pattern = "TSUpdate",
  callback = function()
    require("nvim-treesitter.parsers").blood = {
      install_info = { url = "https://github.com/anomalyco/tree-sitter-blood" },
    }
  end,
})

return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, { "blood" })
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        blood = {
          mason = false,
          -- full path, as nvim may start without ~/.blood/bin in PATH
          cmd = { vim.fn.expand("~/.blood/bin/blood"), "lsp" },
          filetypes = { "blood" },
          -- a workspace wins over the package inside of it
          root_dir = function(bufnr, on_dir)
            local name = vim.api.nvim_buf_get_name(bufnr)
            local root = vim.fs.root(name, "workspace.blood")
              or vim.fs.root(name, "package.blood")
              or vim.fs.root(name, ".git")
            if root then
              on_dir(root)
            end
          end,
        },
      },
    },
  },
}
