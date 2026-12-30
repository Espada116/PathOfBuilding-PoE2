#!/bin/sh
# Builds "Better Builder.exe" in the main folder
cd "$(dirname "$0")" || exit 1
x86_64-w64-mingw32-windres launcher.rc -O coff -o launcher.res &&
x86_64-w64-mingw32-gcc -Os -s -Wall -municode -mwindows -static launcher.c launcher.res -o "../Better Builder.exe" &&
rm launcher.res
