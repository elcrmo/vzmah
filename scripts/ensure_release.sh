#!/bin/bash
# Creates the prerelease $1 unless another job already has.
gh release view "$1" > /dev/null 2>&1 && exit 0
gh release create "$1" --prerelease --target "$GITHUB_SHA" --title "Refleksy, $1" \
  --notes "Unsigned IPA for Sideloadly." || gh release view "$1" > /dev/null
