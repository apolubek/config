#!/usr/bin/env bash
# Reinstall herdr plugins at pinned revisions
set -euo pipefail

herdr plugin install -y ChmaraX/herdr-nvim --ref 88a68c77fe82476bdfcba39d36c3fa37109f35a8
herdr plugin install -y bojackduy/nvim-herdr-navigation/herdr-vim-navigator --ref 7798a2f027465698cb1a51695327e138319f61f3
