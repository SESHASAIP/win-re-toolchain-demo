#!/bin/sh
x86_64-w64-mingw32-gcc -O1 -o licensecheck_symbols.exe licensecheck.c -lws2_32 -ladvapi32 -lshell32
x86_64-w64-mingw32-strip -o licensecheck.exe licensecheck_symbols.exe
