#!/usr/bin/env bash
# Regression checks for the NAS520 DTB.
set -euo pipefail
dtb="${1:?usage: check-dts.sh path/to/zyxel-nas520.dtb}"
[[ -r "$dtb" ]] || { echo "DTB not readable: $dtb" >&2; exit 1; }
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
dtc -I dtb -O dts -q -o "$tmp" "$dtb"

required_tokens=(
    '"zyxel,nas520"'
    '"mindspeed,comcerto-2000"'
    '"mindspeed,comcerto-2000-pfe"'
    '"mindspeed,comcerto-2000-nand"'
    '"zyxel,nas-control"'
    '"zyxel,nas-pwms"'
    '"zyxel,nas-leds"'
    '"zyxel,nas542-pwm5-buzzer"'
    '"zyxel,nas542-mcu-watchdog-restart"'
)
failed=0
for s in "${required_tokens[@]}"; do
    if ! grep -Fq "$s" "$tmp"; then
        echo "MISSING DTS token: $s" >&2
        failed=1
    fi
done
# Check expected known nodes exist by name (warning only for optional layout changes).
for s in 'buzzer@90458000' 'pwmset' 'pwm@90458000' 'i2c@9049c000' 'nand@' 'pfe@'; do
    if ! grep -Fq "$s" "$tmp"; then
        echo "WARN: expected DTS node not found: $s" >&2
    fi
done
if [[ "$failed" -ne 0 ]]; then
    echo "DTS regression check failed" >&2
    exit 1
fi
echo "DTS checks passed ($dtb)"
