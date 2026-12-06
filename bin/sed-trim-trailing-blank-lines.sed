#!/usr/bin/env -S sed -E -i -f
:a
/^\n*$/{
$d
N
ba
}
