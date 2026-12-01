#!/usr/bin/env -S bash -euo pipefail

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

set -euo pipefail

cd "${BASH_SOURCE%/*}"

# Check if root
if [ "$(id -u)" != "0" ]; then
  echo "This script must be run as root"
  exit 1
fi

# Get swap file size from CLI
SWAP_SIZE="$1"

# Check if swap size is provided
if [ -z "$SWAP_SIZE" ]; then
  echo "Please provide the swap file size in GB (e.g. 4G)"
  exit 1
fi

# Create swap file
sudo fallocate -l "$SWAP_SIZE" /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile

# Check if activate flag is provided
if [ "$2" = "activate" ]; then
  sudo swapon /swapfile
  echo "Swap file activated"
else
  echo "Swap file created, but not activated. Use 'sudo swapon /swapfile' to activate it."
fi
