
# IssuerProvisioningStatus

Helps issuer provisioning extensions report whether cards can be added to Wallet on iPhone and Apple Watch.
## Overview

Wallet calls a customer's (banks, card issuers, etc) provisioning extension's `status(completion:)` to decide whether to show the issuer's entry, and for which targets:
 
- `passEntriesAvailable`: at least one card can be added to this device.
- `remotePassEntriesAvailable`: at least one card can be added to a paired Apple Watch.
 
`StatusResolver` works out both values. It compares the given last digits of the customer's cards with the Secure Element passes already in Wallet. PassKit is queried to determine whether matching passes can be added to Apple Watch.

## Requirements

- Build with Xcode 27.2
- iOS deployment target iOS 17.6
  - The library will build against iOS15 (tests require iOS16), which would be the minimum version to release against as many banking apps still support iOS 15 (e.g., BNP, LCL, SG, HSBC UK) however I have only been able to test with iOS17.
## Installation

Open project "IssuerProvisioningStatus". The project has no dependencies.

## Deployment: creating XCFramework

Run `build-xcframework.sh` to build `build/IssuerProvisioningStatus.xcframework` for device and simulator. The project already sets `BUILD_LIBRARY_FOR_DISTRIBUTION=YES` and `SKIP_INSTALL=NO`, (as per Apple's documentation [https://developer.apple.com/documentation/xcode/creating-a-multiplatform-binary-framework-bundle#Set-up-the-project](https://developer.apple.com/documentation/xcode/creating-a-multiplatform-binary-framework-bundle#Set-up-the-project)) which the script assumes are set.
 
The XCFramework is not signed. Before distribution, add a step to the script that signs it with an Apple Distribution or Developer ID certificate (`codesign --timestamp -s "<identity>" IssuerProvisioningStatus.xcframework`), so integrators can check its origin in Xcode.

## Usage

Add framework to project.

```swift
import IssuerProvisioningStatus

override func status(completion: @escaping (PKIssuerProvisioningExtensionStatus) -> Void) {
    let lastDigits: [String] = <#lastDigits#>
    let resolver = StatusResolver()
    do {
        let status = try resolver.status(for: lastDigits)
        completion(PKIssuerProvisioningExtensionStatus(
            status: status,
            requiresAuthentication: <#requiresAuthentication#>
        ))
    } catch {
        // Add own logging here ...
        
        // A default status reports nothing available.
        completion(PKIssuerProvisioningExtensionStatus())
    }
}
```

## Running the Tests

Standard Xcode tests: Xcode > Product > Test (or, Cmd + U) to start tests.
## Design

### Architecture

`StatusResolver` is the public entry point. It contains the logic, as required in the spec.

To facilitate testing, a protocol `PassLibrary` (`PassKitPassLibrary` concrete implementation) was added and it's the seam between the resolver and PassKit. `PassKitPassLibrary` wraps PassKit, and the tests use a mock.

Only `StatusResolver`, `StatusResolver.Status`, `StatusResolver.StatusError` and a convenience initialiser on `PKIssuerProvisioningExtensionStatus` are public. The resolver's injectable initialiser is internal, so the public API stays minimal.

### Mirroring PassKit

`PKPass` and `PKSecureElementPass` can't be created for testing. Therefore, the framework copies their data into internal value types with the same names and structure (`PKPass` -> `Pass`, `PKSecureElementPass` -> `SecureElementPass`). They map directly to Apple's documentation, and anyone extending the library follows one rule: mirror the PassKit type.
 
PassKit types that tests can create, such as `PKSecureElementPass.PassActivationState`, are stored as they are rather than mapped to a custom type. The resolver checks `== .deactivated`, which stays current if Apple were to add a new state.

### Thread Safety

Apple documents `PKPassLibrary` as not thread-safe: an instance must only be used on a single thread.

Unlike some Apple frameworks (e.g. Core Data), it provides no queue to coordinate access. In my implementation `PassKitPassLibrary` is a wrapper to manage access to `PKPassLibrary`; each `PassKitPassLibrary` method call creates its own `PKPassLibrary` and releases it before returning, so no instance can be shared or outlive the call.

This favours safety by construction over instance count: a resolution creates one instance for `passes(of:)` plus one per `canAddSecureElementPass` check. If device measurements showed construction to be costly, the checks could be batched into a single method that uses one local instance.

All types are `Sendable`, without `@unchecked`.

## Behaviour and Assumptions

The spec leaves some cases open; the headings below discuss these.
### Matching Rules

Last digits are compared for exact equality with the pass's `primaryAccountNumberSuffix`.
 
- No matching pass: the card can be added to this device.
- A matching pass that isn't deactivated: the card is on this device, and `canAddSecureElementPass(primaryAccountIdentifier:)` decides whether it can be added to Apple Watch. This covers every state except `.deactivated`, including `.suspended` and `.requiresActivation`.

### Ambiguous Suffixes

Last digits don't provide enough information to reliably identify a card.

For example, a user may have two cards:
- Card 1: suffix: "1234" (identifier = "A0"), active
- Card 2: suffix: "1234" (identifier = "A1"), deactivated

When last digits match both a deactivated pass and one that isn't, they may refer to different cards. The resolver can't tell which card the issuer means, so it reports the card as available rather than hide one that could be added. The implementation and tests treat each matching pass independently.

Matching on `primaryAccountIdentifier` (see Future Considerations) would remove the ambiguity. 

The specification doesn't cover duplicate suffixes. In production I would try to avoid using ambiguous identifiers, however if this was unavoidable, I would confirm the intended behaviour with the author.

### Input Validation

Currently only empty and whitespace-only entries are rejected (`StatusError.lastDigitsContainsEmptyElements`). Apple describes the `primaryAccountNumberSuffix` as:

 "This property’s value is generally the last four or five digits of the primary account number, but can vary by issuer." 

Given that this could potentially be a value of any length stricter rules would be a guess. Any other value is matched exactly.
 
Stricter validation or normalisation (trimming, digits only) would be the subject of further work.

## Performance

Wallet won't show the extension if `status(completion:)` takes more than 100 ms. The tests verify the parts this framework controls:
 
-  Overhead: takes around 1-2 ms locally with 200 passes and 20 cards; the tests allow 5 ms (quickest) and 10 ms (slowest run) to accommodate slow CI.
- Call budget: each call to the `status(for:)` method makes one call to `PKPassLibrary.passes(of:)`, plus at most one `PKPassLibrary.canAddSecureElementPass` request per matching pass that isn't deactivated, stopping at the first that returns `true`.
 
Actual PassKit latency can't be measured without the issuer provisioning entitlement. End-to-end timing needs measuring on a device in the integrating app.

## Out of Scope

Objective-C integration: this was a deliberate decision not to include. However, if there was a business need, introducing it would be relatively straightforward: public methods would be exposed via `@objc` and the return type would need to be converted from a `struct` to a `class` (to inherit from `NSObject`) and errors would be updated accordingly. 

## Future Considerations

- Match on `primaryAccountIdentifier`: this would give a more reliable way for us to know what cards we're checking against. The current implementation is weak as we don't know for sure what card the last digits are for.
- Remote vs Local passes: Apple's sample code ([Apple Pay Demo](https://applepaydemo.apple.com/in-app-provisioning-extensions)) and the specification appear to differ in how they determine provisioning availability for local and remote devices. I have followed the specification for this technical challenge. However, in a production setting, I would discuss these differences with the author of the specification. I'd also test on a real device with real data to verify behaviour.
- Stricter input validation.
- Signing the XCFramework in the build script.
- `StatusResolver` is a final class with no interface which could make it a little harder for our customers to mock/stub in their own tests. As a courtesy, we could create an interface that allows for easier testing. This would need to be discussed as the addition of an interface would be additional code in the library and slightly confusing as the interface is purely for testing.
- Performance with PKPassLibrary: the current implementation assumes that calls to the pass library (or construction of the instance) are fast. Given the importance of performance (response of less than 100 ms), our library needs to be tested on a real device with cards.

## AI Usage

AI (Claude) was used to assist with this library:

- Logic and structure is my own. AI was used to review it, and to augment some of the test cases.
- The DocC documentation (`IssuerProvisioningStatus.md`) was largely written by AI, with human editing.
- The README and code comments are a mix of my own words and AI suggestions.
