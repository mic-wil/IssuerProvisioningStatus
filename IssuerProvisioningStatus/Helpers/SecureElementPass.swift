//
//  SecureElementPass.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 09/12/2026.
//
import Foundation
import PassKit

/// Protocol aligned to `PKSecureElementPass`; we use this to facilitate
/// testing as we cannot instantiate our own `PKSecureElementPass` during
/// testing.
///
/// Note: naming and structure should follow `PKSecureElementPass`
/// to avoid confusion.
protocol SecureElementPass: Sendable {

    var primaryAccountNumberSuffix: String { get }
    var primaryAccountIdentifier: String { get }
    var passActivationState: PKSecureElementPass.PassActivationState { get }
}

struct IssuerProvisioningSecureElementPass: SecureElementPass {

    // Mapped directly from member variables
    let primaryAccountNumberSuffix: String
    let primaryAccountIdentifier: String
    let passActivationState: PKSecureElementPass.PassActivationState
}

extension IssuerProvisioningSecureElementPass {

    init(from pass: PKSecureElementPass) {
        // direct mapping
        self.primaryAccountNumberSuffix = pass.primaryAccountNumberSuffix
        self.primaryAccountIdentifier = pass.primaryAccountIdentifier
        self.passActivationState = pass.passActivationState
    }
}
