#!/bin/bash

cd "${BASH_SOURCE%/*}"

me="${BASH_SOURCE##*/}"

if [ "$#" -ne 1 ]; then
    echo -e "USAGE:\n$me <file name>"
    exit
fi

FILE=$1
if [ ! -f $FILE ]; then
    echo "File not found!"
    exit 1
fi

res=`curl -s -F "file=@$FILE" "https://f.sed.lol/files"`
echo $res
