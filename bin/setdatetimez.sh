#!/usr/bin/env -S bash -euo pipefail

# @author Muhammad Amin Boubaker (https://github.com/codeiter)
# @license MIT

set -euo pipefail

cd "${BASH_SOURCE%/*}"

# Global variables
VERSION="2.0.0"

# Help function
help() {
  echo "Usage: $0 [-h|--help] [-v|--version] [-f|--format <datetime format>] [-z|--tz|--timezone <tz str path or basename>] <date> <time>"
  echo "Description: This script sets the system date and time. The script uses the date -s method to set the system date and time, allowing for customization of the date and time format, as well as the timezone."
  echo "Options:"
  echo "  -h, --help            Display this help message."
  echo "  -v, --version         Display the version number."
  echo "  -f, --format <format> Specify the datetime format."
  echo "  -z, --tz, --timezone <tz> Specify the timezone."
  echo "Arguments:"
  echo "  <date>                The date in the format 'YYYY-MM-DD'."
  echo "  <time>                The time in the format 'HH:MM:SS'."
  echo "Environment Variables:"
  echo "  DATETIME_FORMAT       Specify the default datetime format."
  echo "  TZ                    Specify the default timezone."
  echo "Exit Codes:"
  echo "  0                     Success."
  echo "  1                     Error."
  echo "Files and Directories:"
  echo "  /usr/share/zoneinfo/  Directory containing timezone files."
  echo "See Also:"
  echo "  date(1)               Display or set the system date and time."
}

# Parse command line arguments
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      help
      exit 0
      ;;
    -v|--version)
      echo "$VERSION"
      exit 0
      ;;
    -f|--format)
      if [ "$2" = "" ]; then
        echo "Error: Format is required."
        exit 1
      fi
      DATETIME_FORMAT="$2"
      shift
      ;;
    -f=*|--format=*)
      DATETIME_FORMAT="${1#*=}"
      ;;
    -z|--tz|--timezone)
      if [ "$2" = "" ]; then
        echo "Error: Timezone is required."
        exit 1
      fi
      TIMEZONE="$2"
      shift
      ;;
    -z=*|--tz=*|--timezone=*)
      TIMEZONE="${1#*=}"
      ;;
    *)
      DATE="$1"
      TIME="$2"
      ;;
  esac
  shift
done

# Check if date and time are provided
if [ -z "$DATE" ] || [ -z "$TIME" ]; then
  echo "Error: Date and time are required."
  exit 1
fi

# Set default datetime format if not provided
if [ -z "$DATETIME_FORMAT" ]; then
  DATETIME_FORMAT=${DATETIME_FORMAT:-%Y-%m-%d %H:%M:%S}
fi

# Set default timezone if not provided
if [ -z "$TIMEZONE" ]; then
  TIMEZONE=${TZ:-/usr/share/zoneinfo/UTC}
fi

# Set date and time
sudo date -s "$(date -d "$DATE $TIME" +"$DATETIME_FORMAT")"

# Set timezone
sudo ln -sf $TIMEZONE /etc/localtime

# Set hardware clock
sudo hwclock -w

# Print date and time
echo "Date and time: $(date)"
