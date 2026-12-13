//
//  Pass.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 09/12/2026.
//
import Foundation
import PassKit

/// Protocol aligned to `PKPass`; we use this to facilitate testing
/// as we cannot instantiate our own `PKPass` for testing.
///
/// Note: naming and structure should follow `PKPass` to avoid confusion.
protocol Pass: Sendable {

    /// `nil` if the pass has no Secure Element pass.
    var secureElementPass: (any SecureElementPass)? { get }
}

struct IssuerProvisioningPass: Pass {

    let secureElementPass: (any SecureElementPass)?
}

extension IssuerProvisioningPass {

    init(from pass: PKPass) {

        self.secureElementPass = pass.secureElementPass
            .map(IssuerProvisioningSecureElementPass.init(from:))
    }
}
