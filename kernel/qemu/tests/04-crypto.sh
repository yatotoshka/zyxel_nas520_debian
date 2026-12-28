#!/bin/sh
set -eu
modprobe chacha20poly1305
modprobe chacha_neon
modprobe poly1305_arm
grep -q '^chacha20poly1305 ' /proc/modules || {
    echo "chacha20poly1305 module not loaded"
    exit 1
}
grep -Eq '^name[[:space:]]*: chacha20$' /proc/crypto || {
    echo "chacha20 algorithm not registered"
    exit 1
}
grep -q 'driver[[:space:]]*: chacha20-arm' /proc/crypto || {
    echo "chacha20 ARM driver not registered"
    exit 1
}
grep -Eq '^name[[:space:]]*: poly1305$' /proc/crypto || {
    echo "poly1305 algorithm not registered"
    exit 1
}
grep -q 'driver[[:space:]]*: poly1305-arm' /proc/crypto || {
    echo "poly1305 ARM driver not registered"
    exit 1
}
echo "crypto ok"
