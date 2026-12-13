#!/bin/bash

set -e

# Run relative to the script's location
cd "$(dirname "$0")"

# Remove previous build artifacts
rm -rf ./build
mkdir -p ./build

# Build for device
xcodebuild archive \
  -scheme IssuerProvisioningStatus \
  -destination "generic/platform=iOS" \
  -archivePath ./build/IssuerProvisioningStatus-iOS

# Build for simulator
xcodebuild archive \
  -scheme IssuerProvisioningStatus \
  -destination "generic/platform=iOS Simulator" \
  -archivePath ./build/IssuerProvisioningStatus-Simulator
  
# Combine to create XCFramework
xcodebuild -create-xcframework \
  -framework ./build/IssuerProvisioningStatus-iOS.xcarchive/Products/Library/Frameworks/IssuerProvisioningStatus.framework \
  -framework ./build/IssuerProvisioningStatus-Simulator.xcarchive/Products/Library/Frameworks/IssuerProvisioningStatus.framework \
  -output ./build/IssuerProvisioningStatus.xcframework