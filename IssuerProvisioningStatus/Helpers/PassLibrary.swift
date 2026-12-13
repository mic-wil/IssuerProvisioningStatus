//
//  PassLibrary.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 09/12/2026.
//
import Foundation
import PassKit

/// The `PKPassLibrary` operations that `StatusResolver` needs,
/// so that tests can implement their own behaviour.
protocol PassLibrary: Sendable {

    func isPassLibraryAvailable() -> Bool

    func secureElementPasses() -> [any Pass]

    func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool
}

/// Wrapper for PKPassLibrary as it's not thread-safe.
///
/// Quote from Apple's docs (iOS26): "The PKPassLibrary isn’t thread-safe.
/// Use instances of this class only on a single thread."
///
/// So no instance is stored. Each method that needs one creates it
/// and uses it only for the duration of that call.
struct PassKitPassLibrary: Sendable {

}

// MARK: - Implementation of PassLibrary
extension PassKitPassLibrary: PassLibrary {

    func isPassLibraryAvailable() -> Bool {
        return PKPassLibrary.isPassLibraryAvailable()
    }


    func secureElementPasses() -> [any Pass] {
        let passes = PKPassLibrary().passes(of: .secureElement)

        return passes.map { IssuerProvisioningPass(from: $0) }
    }

    func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {

        return PKPassLibrary().canAddSecureElementPass(
            primaryAccountIdentifier: primaryAccountIdentifier
        )
    }
}
