#!/usr/bin/env bash

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

cd "${BASH_SOURCE%/*}"

# Global variables
VERSION="3.0.0"

# Function to print help message
print_help() {
  echo "Usage: ${BASH_SOURCE##*/} [options] <x_percentage> <y_percentage>"
  echo "Calculates the screen x, y position in pixels based on a percentage of the screen size"
  echo "Options:"
  echo "  -h, --help          Print this help message"
  echo "  -v, --version       Print the version number ($VERSION)"
  echo "  -s, --scale <scale> Set the scale for bc (default: 3)"
  echo "  -f, --format <fmt>  Set the output format (default: '%xx%y %s %s')"
  echo "  <x_percentage>      The x position as a percentage (e.g., 90%)"
  echo "  <y_percentage>      The y position as a percentage (e.g., 90%)"
}

# Function to calculate screen position
screen_position() {
  local percentage_x="$1"
  local percentage_y="$2"
  local scale="$3"
  local format="$4"

  # Remove the '%' symbol from the percentages
  percentage_x="${percentage_x%%\%}"
  percentage_y="${percentage_y%%\%}"

  # Get the screen resolution
  local screen_width=$(xdpyinfo | grep 'dimensions:' | awk '{print $2}' | cut -d'x' -f1)
  local screen_height=$(xdpyinfo | grep 'dimensions:' | awk '{print $2}' | cut -d'x' -f2)

  # Calculate the x, y position in pixels
  local x_position=$(echo "scale=$scale; $screen_width * ($percentage_x / 100)" | bc)
  local y_position=$(echo "scale=$scale; $screen_height * ($percentage_y / 100)" | bc)

  x_position=$(printf "%.f" "${x_position}")
  y_position=$(printf "%.f" "${y_position}")

  format="${format//%x/$x_position}"
  format="${format//%y/$y_position}"

  printf -- "$format" "$x_position" "$y_position"

}

# Check if xdpyinfo command is available
if ! command -v xdpyinfo &> /dev/null; then
  echo "Error: xdpyinfo command is not available"
  exit 1
fi

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    -h|--help)
      print_help
      exit 0
      ;;
    -v|--version)
      echo "$VERSION"
      exit 0
      ;;
    -s|--scale)
      if [ "$2" -gt 0 ]; then
        scale="$2"
      else
        echo "Error: Scale must be greater than 0"
        exit 1
      fi
      shift 2
      ;;
    -f|--format)
      format="$2"
      shift 2
      ;;
    *)
      if [[ $# -lt 2 ]]; then
        echo "Error: Please provide both x and y percentages"
        exit 1
      fi
      screen_position "$1" "$2" "${scale:-3}" "${format:-%xx%y %s %s}"
      exit 0
      ;;
  esac
done

# If no arguments are provided, print help message
print_help
exit 0
