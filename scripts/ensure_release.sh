#!/bin/bash
# Creates the prerelease $1 unless another job already has. The runners' network
# fails now and then, so it tries a few times.
for pause in 5 20 60 0; do
  gh release view "$1" > /dev/null 2>&1 && exit 0
  gh release create "$1" --prerelease --target "$GITHUB_SHA" --title "Refleksy, $1" \
    --notes "Unsigned IPA for Sideloadly." && exit 0
  sleep "$pause"
done
gh release view "$1" > /dev/null
