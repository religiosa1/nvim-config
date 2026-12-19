#!/bin/sh
# Run all specs under tests/, or the given spec file/directory.
cd "$(dirname "$0")/.." || exit 1
exec nvim --headless --noplugin -u tests/minimal_init.lua \
  -c "PlenaryBustedDirectory ${1:-tests} {minimal_init = 'tests/minimal_init.lua', sequential = true}"
