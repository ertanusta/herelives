#!/bin/sh
# Builds herelives for macOS and Linux into dist/, on a Mac with rustup.
set -eu
cd "$(dirname "$0")/.."
rm -rf dist && mkdir dist
# The Linux files need nothing from the system; Rust brings a linker that can make them on a Mac.
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER=rust-lld CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER=rust-lld
# Keeps the builder's folders out of the files.
export RUSTFLAGS="--remap-path-prefix=$HOME=/build"
targets="aarch64-apple-darwin x86_64-apple-darwin aarch64-unknown-linux-musl x86_64-unknown-linux-musl"
rustup target add $targets
cargo build --release --locked $(printf -- '--target %s ' $targets)
for target in $targets; do
  name=$(echo "$target" | sed 's/aarch64/arm64/; s/-apple-darwin/-macos/; s/-unknown-linux-musl/-linux/' | awk -F- '{print $2 "-" $1}')
  tar -czf "dist/herelives-$name.tar.gz" -C "target/$target/release" herelives -C "$PWD" LICENSE README.md
done
(cd dist && shasum -a 256 *.tar.gz > SHA256SUMS && cat SHA256SUMS)
