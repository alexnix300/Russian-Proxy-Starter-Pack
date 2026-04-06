#!/bin/bash
# Makes all .command files executable so they can be double-clicked in Finder
cd "$(dirname "$0")"
chmod +x *.command
echo "Done. You can now double-click the .command files."
