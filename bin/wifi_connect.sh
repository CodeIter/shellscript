#!/usr/bin/env -S bash -euo pipefail

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

# Global variables
VERSION="1.0.0"
QUIET=false

# Function to print help message
print_help() {
  echo "Usage: ${BASH_SOURCE##*/} [options]"
  echo
  echo "Description: Connect to WiFi network using wpa_supplicant and dhclient"
  echo
  echo "Options:"
  echo "  -h, --help        Display this help message"
  echo "  -v, --version     Display version number ($VERSION)"
  echo "  -q, --quiet, -s, --silent  Suppress all messages"
  echo
  echo "Environment Variables:"
  echo "  SSID              WiFi network SSID"
  echo "  SSID_PASSWORD     WiFi network password"
  echo "  WIFI_IFNAME_GREP  Pattern to match WiFi interface name"
  echo
  echo "Files:"
  echo "  wifi.env          File containing environment variables"
  echo
  echo "Exit Codes:"
  echo "  0                 Success with internet connectivity"
  echo "  1                 Error"
  echo "  2                 No internet connectivity"
  echo
  echo "See Also:"
  echo "  wpa_supplicant(8), dhclient(8)"
  echo
  echo "Version: $VERSION"
}

# Function to print version number
print_version() {
  echo "$VERSION"
}

# Parse command-line options
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      print_help
      exit 0
      ;;
    -v|--version)
      print_version
      exit 0
      ;;
    -q|--quiet|-s|--silent)
      QUIET=true
      ;;
    *)
      echo "Error: Unknown option $1" >&2
      exit 1
      ;;
  esac
  shift
done

# Check if wifi.env file exists and source it
if [ -f wifi.env ]; then
  if [ $QUIET = false ]; then
    echo "Sourcing environment variables from wifi.env"
  fi
  source wifi.env
fi

# Check if SSID and SSID_PASSWORD are set
if [ -z "${SSID:-}" ] || [ -z "${SSID_PASSWORD:-}" ]; then
  echo "Error: SSID and SSID_PASSWORD must be set" >&2
  exit 1
fi

# Get the name of the wireless interface
INTERFACE=$(ls -1 /sys/class/net/ | grep -E "${WIFI_IFNAME_GREP:-wlan|wlp}")

# Check if INTERFACE is set
if [ -z "$INTERFACE" ]; then
  echo "Error: No wireless interface found" >&2
  exit 1
fi

# Connect to the network using wpa_supplicant
if [ $QUIET = false ]; then
  echo "Connecting to $SSID..."
fi

>&2 echo + wpa_supplicant -B -i $INTERFACE
cat - << EOF | sudo bash -s && ret=0 || ret=$?
  wpa_supplicant -B -i $INTERFACE -c <(wpa_passphrase "$SSID" "$SSID_PASSWORD")
EOF
if [[ $ret -ne 0 ]] ; then
  echo "Error: Failed to connect to $SSID" >&2
  exit 1
fi

# Bring up the network interface using dhclient
if [ $QUIET = false ]; then
  echo "Getting IP address..."
fi

sudo bash -xc "dhclient $INTERFACE" \
|| {
  echo "Error: Failed to get IP address" >&2
  exit 1
}

if [ $QUIET = false ]; then
  echo "Connected to $SSID!"
fi

# Test internet connectivity by pinging Quad9 DNS
if [ $QUIET = false ]; then
  echo "Testing internet connectivity..."
fi
ping -c 1 9.9.9.9 || {
  echo "Warning: No internet connectivity" >&2
  exit 2
}

if [ $QUIET = false ]; then
  echo "Connected to $SSID and internet is reachable!"
fi
