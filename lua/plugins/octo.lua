-- Octo comes from the LazyVim util.octo extra (lazyvim.json); this only tweaks it.
-- PR review: picker is snacks (auto-picked by the extra), review threads/reactions/merge via :Octo.
return {
  "pwntester/octo.nvim",
  optional = true,
  init = function()
    local group = vim.api.nvim_create_augroup("octo_review_extras", { clear = true })
    local function owned_file_jumps(bufnr)
      local owners = require("util.octo_owners")
      vim.keymap.set("n", "]o", function()
        owners.jump(1)
      end, { buffer = bufnr, desc = "Next owned file" })
      vim.keymap.set("n", "[o", function()
        owners.jump(-1)
      end, { buffer = bufnr, desc = "Prev owned file" })
    end

    -- Octo only binds its own named actions, so extra keys go on its buffers here
    vim.api.nvim_create_autocmd("FileType", {
      pattern = "octo_panel",
      group = group,
      callback = function(ev)
        vim.keymap.set("n", "L", function()
          require("octo.mappings").select_entry()
          local layout = require("octo.reviews").get_current_layout()
          if layout then
            layout.file_panel:focus()
          end
        end, { buffer = ev.buf, desc = "Show file diff, keep focus" })
        owned_file_jumps(ev.buf)
        require("util.octo_owners").attach(ev.buf)
      end,
    })
    -- review diff buffers
    vim.api.nvim_create_autocmd("BufEnter", {
      pattern = "octo://*/review/*",
      group = group,
      callback = function(ev)
        owned_file_jumps(ev.buf)
      end,
    })
  end,
  opts = {
    -- The extra turns it on, but the gh token lacks read:project, so Octo errors on every start
    default_to_projects_v2 = false,
    picker_config = {
      snacks = {
        actions = {
          pull_requests = {
            {
              name = "browse",
              desc = "Open PR and browse its files (no pending review)",
              lhs = "<a-v>",
              mode = { "n", "i" },
              fn = function(picker, item)
                picker:close()
                -- the PR buffer stays in this tab, so gT from the files leads back to the description
                vim.cmd.edit(item.file)
                local bufnr = vim.api.nvim_get_current_buf()
                require("util.octo_progress").on_idle(function()
                  if vim.api.nvim_get_current_buf() == bufnr and _G.octo_buffers[bufnr] then
                    require("octo.reviews").browse_review()
                  end
                end)
              end,
            },
          },
        },
      },
    },
  },
  keys = {
    {
      "<localleader>vb",
      function()
        require("octo.reviews").browse_review()
      end,
      ft = "octo",
      desc = "browse PR files (no pending review)",
    },
  },
  config = function(_, opts)
    require("octo").setup(opts)
    require("util.octo_progress").setup()
  end,
}
