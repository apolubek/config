return {
  {
    "Isrothy/neominimap.nvim",
    version = "v3.*",
    lazy = false, -- plugin lazy-loads itself
    keys = {
      { "<leader>M", "<cmd>Neominimap Toggle<cr>", desc = "toggle minimap" },
    },
    init = function()
      vim.g.neominimap = {
        auto_enable = true,
        layout = "split", -- own column; float overlays buffer text (diagnostics, typing past its edge)
        -- close_if_last_window must stay off: when closing the minimap fails (it's the last window)
        -- neominimap runs `noau qa!`, discarding unsaved buffers. The QuitPre guard below covers it.
        split = { minimap_width = 20, fix_width = true, direction = "botright", close_if_last_window = false },
        exclude_filetypes = { "help", "bigfile", "snacks_picker_list", "snacks_picker_input", "snacks_layout_box", "alpha", "lazy", "mason" },
        git = { enabled = true, mode = "sign" },
        diagnostic = { enabled = true, mode = "line" },
        search = { enabled = true },
      }

      -- Before :q closes the last editor window, close the minimap so :q runs its normal
      -- last-window checks (E37/E162 on unsaved buffers) instead of leaving a lone minimap.
      vim.api.nvim_create_autocmd("QuitPre", {
        callback = function()
          local is_aux = function(w)
            local ft = vim.bo[vim.api.nvim_win_get_buf(w)].filetype
            return vim.api.nvim_win_get_config(w).relative ~= "" or ft == "neominimap" or ft == "snacks_layout_box"
          end
          local wins = vim.api.nvim_tabpage_list_wins(0)
          local editors = vim.tbl_filter(function(w) return not is_aux(w) end, wins)
          if #editors > 1 or editors[1] ~= vim.api.nvim_get_current_win() then return end
          for _, w in ipairs(wins) do
            if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "neominimap" then pcall(vim.api.nvim_win_close, w, true) end
          end
        end,
      })
    end,
  },
}
