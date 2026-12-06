#!/usr/bin/env -S sed -E -i -f
s/\x1B\[[0-9;]*[A-Za-z]//g
