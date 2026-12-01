#!/usr/bin/env -S bash -xeuo pipefail

# --crtimes (-N)
# --chown= --copy-as=
# --out-format=
# --write-batch= --only-write-batch= --read-batch=
#  -pogEAX
#--update, -u             skip files that are newer on the receiver

rsync -carvihltu -US --specials --force --stats --progress "${@}"
