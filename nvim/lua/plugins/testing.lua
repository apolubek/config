return {
  {
    "andythigpen/nvim-coverage",
    dependencies = "nvim-lua/plenary.nvim",
    cmd = {
      "Coverage",
      "CoverageSummary",
      "CoverageLoad",
      "CoverageShow",
      "CoverageHide",
      "CoverageToggle",
      "CoverageClear",
    },
    config = function()
      require("coverage").setup()
    end,
  },

  {
    "nvim-neotest/neotest",
    lazy = true,
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
      "antoinemadec/FixCursorHold.nvim",
      "nvim-neotest/neotest-jest",
      "marilari88/neotest-vitest",
      "arthur944/neotest-bun",
      "thenbe/neotest-playwright",
    },
    config = function()
      local lib = require("neotest.lib")

      local function read(path)
        local ok, content = pcall(lib.files.read, path)
        if ok then return content end
      end

      local function has_dep(pkg, name)
        return pkg ~= nil and pkg:find('"' .. name .. '"%s*:') ~= nil
      end

      local function imports(content, module)
        return content:find("[\"']" .. vim.pesc(module) .. "[\"']") ~= nil
      end

      -- Playwright specs often import `test` from a local fixtures file, so
      -- also treat anything under the config's testDir as playwright.
      local function in_playwright_dir(path)
        local root = lib.files.match_root_pattern("playwright.config.ts", "playwright.config.js")(path)
        if not root then return false end
        local cfg = read(root .. "/playwright.config.ts") or read(root .. "/playwright.config.js") or ""
        local test_dir = cfg:match("testDir%s*:%s*[\"']%.?/?([^\"']-)/?[\"']")
        return test_dir ~= nil and test_dir ~= "" and vim.startswith(path, root .. "/" .. test_dir .. "/")
      end

      -- JS adapters match *.test/*.spec by filename and several can claim the
      -- same file, so pick exactly one runner per file: imports first, then
      -- playwright testDir, then the nearest package.json, then lockfiles.
      local owners = {}
      local function owner(path)
        local stat = vim.loop.fs_stat(path)
        local mtime = stat and stat.mtime.sec
        local cached = owners[path]
        if cached and cached.mtime == mtime then return cached.name end

        local name
        local content = read(path)
        if content then
          if imports(content, "@playwright/test") then name = "playwright"
          elseif imports(content, "bun:test") then name = "bun"
          elseif imports(content, "vitest") then name = "vitest"
          elseif imports(content, "@jest/globals") then name = "jest"
          elseif in_playwright_dir(path) then name = "playwright"
          else
            local pkg_root = lib.files.match_root_pattern("package.json")(path)
            local pkg = pkg_root and read(pkg_root .. "/package.json")
            if has_dep(pkg, "vitest") then name = "vitest"
            elseif has_dep(pkg, "jest") then name = "jest"
            elseif lib.files.match_root_pattern("bun.lock", "bun.lockb", "bunfig.toml")(path) then name = "bun"
            end
          end
        end

        owners[path] = { mtime = mtime, name = name }
        return name
      end

      local function restrict(adapter, name)
        local is_test_file = adapter.is_test_file
        adapter.is_test_file = function(path)
          return is_test_file(path) and owner(path) == name
        end
        return adapter
      end

      require('neotest').setup {
        adapters = {
          restrict(require("neotest-jest")({
            jestCommand = "npm test --",
            env = { CI = true },
            cwd = function(path)
              return vim.fn.getcwd()
            end,
          }), "jest"),
          restrict(require("neotest-vitest"), "vitest"),
          restrict(require("neotest-bun"), "bun"),
          restrict(require("neotest-playwright").adapter({
            options = {
              persist_project_selection = true,
              enable_dynamic_test_discovery = true,
            },
          }), "playwright"),
        },
        diagnostic = {
          enabled = false
        },
        floating = {
          border = EcoVim.ui.float.border or "rounded",
          max_height = 0.6,
          max_width = 0.6
        },
        highlights = {
          adapter_name = "NeotestAdapterName",
          border = "NeotestBorder",
          dir = "NeotestDir",
          expand_marker = "NeotestExpandMarker",
          failed = "NeotestFailed",
          file = "NeotestFile",
          focused = "NeotestFocused",
          indent = "NeotestIndent",
          namespace = "NeotestNamespace",
          passed = "NeotestPassed",
          running = "NeotestRunning",
          skipped = "NeotestSkipped",
          test = "NeotestTest"
        },
        icons = {
          child_indent = "│",
          child_prefix = "├",
          collapsed = "─",
          expanded = "╮",
          failed = "✖",
          final_child_indent = " ",
          final_child_prefix = "╰",
          non_collapsible = "─",
          passed = "✔",
          running = "",
          skipped = "ﰸ",
          unknown = "?"
        },
        output = {
          enabled = true,
          open_on_run = true,
        },
        run = {
          enabled = true
        },
        status = {
          enabled = true
        },
        strategies = {
          integrated = {
            height = 40,
            width = 120
          }
        },
        summary = {
          enabled = true,
          expand_errors = true,
          follow = true,
          mappings = {
            attach = "a",
            expand = { "<CR>", "<2-LeftMouse>" },
            expand_all = "e",
            jumpto = "i",
            output = "o",
            run = "r",
            short = "O",
            stop = "u"
          }
        }
      }
    end
  }
}
