#!/bin/sh
set -e
cd "$(dirname "$0")/.."
out=$(mktemp -d)
cc -std=gnu11 -Wall -Wextra -Werror -I../wineps4/port/include wisp_window.c tests/test_window.c -o "$out/test"
"$out/test"
