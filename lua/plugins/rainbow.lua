return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      vim.list_extend(opts.ensure_installed, { "commonlisp" })
    end,
  },
  {
    "HiPhish/rainbow-delimiters.nvim",
    lazy = false,
    init = function()
      vim.g.rainbow_delimiters = {
        condition = function(bufnr)
          local ft = vim.bo[bufnr].filetype
          return ft == "janet" or ft == "lisp"
        end,
        -- outermost level uncoloured, then rainbow order, so nesting depth can be named by colour
        highlight = {
          "@punctuation.bracket",
          "RainbowDelimiterRed",
          "RainbowDelimiterOrange",
          "RainbowDelimiterYellow",
          "RainbowDelimiterGreen",
          "RainbowDelimiterCyan",
          "RainbowDelimiterBlue",
          "RainbowDelimiterViolet",
        },
      }
      -- plugin's Cyan is actually grey; re-set on ColorScheme since `:colorscheme` clears it
      local function set_cyan()
        vim.api.nvim_set_hl(0, "RainbowDelimiterCyan", { fg = "#56b6c2" })
      end
      set_cyan()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = set_cyan })
    end,
    keys = {
      {
        "<leader>uP",
        function()
          local rd = require("rainbow-delimiters")
          local buf = vim.api.nvim_get_current_buf()
          rd.toggle(buf)
          local state = rd.is_enabled(buf) and "enabled" or "disabled"
          Snacks.notify.info("Rainbow delimiters " .. state, { title = "Toggle" })
        end,
        desc = "Toggle Rainbow Delimiters",
      },
    },
  },
}
