local langmap = require("util.langmap")

return {
  "folke/which-key.nvim",
  config = function(_, opts)
    require("which-key").setup(opts)

    -- which-key reads keys after a prefix (<leader>b…) with getcharstr(),
    -- which bypasses 'langmap', so <leader>и never reached <leader>b.
    -- Insert-like modes keep raw chars: there cyrillic is text, not a command.
    local state = require("which-key.state")
    local getchar = state.getchar
    state.getchar = function()
      local ok, char = getchar()
      if ok and not vim.fn.mode():find("^[icRt]") then
        char = langmap.to_latin(char) or char
      end
      return ok, char
    end
  end,
}
