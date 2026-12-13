# ``IssuerProvisioningStatus``
 
Work out the status your Apple Pay issuer provisioning extension should report to Wallet.
 
## Overview
 
Give ``StatusResolver`` the last digits of your customer's cards. It compares them with the passes in Wallet and reports whether any card can be added to this device or to a paired Apple Watch.
 
- A card with no matching existing pass, or a matching deactivated one, can be added to this device.
- A card that is already on this device, and not deactivated, is checked to see whether it can be added to Apple Watch.

Use the result in your extension's `status(completion:)` method:
 
```swift
override func status(completion: @escaping (PKIssuerProvisioningExtensionStatus) -> Void) {
    
    let lastDigits: [String] = <#lastDigits#>
    let resolver = StatusResolver()
    do {
        let status = try resolver.status(for: lastDigits)
        
        // You must decide what the value for requiresAuthentication value should be.
        let requiresAuthentication: Bool = <#requiresAuthentication#>
        let extensionStatus = PKIssuerProvisioningExtensionStatus(
            status: status,
            requiresAuthentication: requiresAuthentication
        )
        completion(extensionStatus)
    } catch {
        // Log the error here if you need to.
        // A default status reports nothing available.
        completion(PKIssuerProvisioningExtensionStatus())
    }
}
```
 
Set `requiresAuthentication` to suit your app.
 
### Respond within 100 ms
 
Apple requires `status(completion:)` to call its handler within 100 ms or your extension isn't shown in Wallet. See [Apple's guidance](https://applepaydemo.apple.com/in-app-provisioning-extensions).

To help meet this, consider storing the last digits locally beforehand.
 
### Matching cards
 
Last digits must exactly match the suffix of the pass's primary account number. 

Empty and whitespace only entries are rejected with an error. 

A value in any other wrong format won't match, so the card is reported as available to add.
 
PassKit only returns passes that your app is entitled to access.
 
## Topics
 
### Resolving status
 
- ``StatusResolver``
- ``StatusResolver/status(for:)``
- ``StatusResolver/Status``
 
### Errors
 
- ``StatusResolver/StatusError``
