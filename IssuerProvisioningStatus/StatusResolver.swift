//
//  StatusResolver.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 09/12/2026.
//

import Foundation
import PassKit

/// Resolves whether card provisioning entries should be offered in Wallet.
///
/// Create a resolver and pass it the last digits of your customer's cards:
///
/// ```swift
/// let resolver = StatusResolver()
/// let status = try resolver.status(for: ["1234", "5678"])
///
/// // true if at least one card can be added to this device
/// status.passEntriesAvailable
///
/// // true if at least one card can be added to Apple Watch
/// status.remotePassEntriesAvailable
/// ```
public final class StatusResolver: Sendable {

    // MARK: - Private

    private let passLibrary: any PassLibrary

    // MARK: - Construction

    public convenience init() {
        self.init(passLibrary: PassKitPassLibrary())
    }

    init(passLibrary: any PassLibrary) {
        self.passLibrary = passLibrary
    }

    // MARK: - Public

    /// Returns the provisioning status for the given cards.
    ///
    /// - Parameter lastDigits: The last digits of the cards to check. If the pass library
    ///   is available, an empty list returns a status with both values `false`. Elements
    ///   must not be empty or contain only whitespace.
    /// - Returns: A status describing whether Wallet entries are available.
    /// - Throws: ``StatusError/passLibraryNotAvailable`` if the pass library
    ///   isn't available, or ``StatusError/lastDigitsContainsEmptyElements`` if
    ///   `lastDigits` contains a blank element.
    public func status(for lastDigits: [String]) throws -> StatusResolver.Status {

        // Check that the library is available
        guard self.passLibrary.isPassLibraryAvailable() else {
            throw StatusError.passLibraryNotAvailable
        }

        // Sanity test: if there is nothing, return now with false for both
        guard !lastDigits.isEmpty else {
            return StatusResolver.Status(passEntriesAvailable: false, remotePassEntriesAvailable: false)
        }

        // Validate data
        try self.validate(lastDigits)

        // We're looking for device passes that match what was passed in
        let secureElementPasses = self.passLibrary
            .secureElementPasses()
            .compactMap {
                $0.secureElementPass
            }
            .filter {
                lastDigits.contains($0.primaryAccountNumberSuffix)
            }

        // 1. Any cards that have not been added
        let passLastDigits = secureElementPasses.map { $0.primaryAccountNumberSuffix }
        let hasLastDigitWithNoMatch = lastDigits.contains { lastDigit in
            !passLastDigits.contains(lastDigit)
        }

        // 2. Has cards that match/correspondence, but are deactivated
        let hasDeactivatedPass = secureElementPasses.contains { pass in
            pass.passActivationState == .deactivated
        }

        // 3. Check apple watch
        let canAddToAppleWatch = secureElementPasses.contains { pass in
            // Other than deactivated and AppleWatch allows
            pass.passActivationState != .deactivated &&
                self.passLibrary.canAddSecureElementPass(primaryAccountIdentifier: pass.primaryAccountIdentifier)
        }

        return Status(
            passEntriesAvailable: hasLastDigitWithNoMatch || hasDeactivatedPass,
            remotePassEntriesAvailable: canAddToAppleWatch
        )
    }

    // MARK: - Private
    
    private func validate(_ lastDigits: [String]) throws {

        // 1. Ensure that list contains no blank entries
        let hasBlankElement = lastDigits.contains { lastDigit in
            lastDigit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        guard !hasBlankElement else {
            throw StatusError.lastDigitsContainsEmptyElements
        }

        // No other checks
    }
}

extension StatusResolver {

    /// The provisioning status of a set of cards.
    public struct Status: Equatable, Sendable {
        /// `true` if at least one of the requested last digits has no matching
        /// pass on this device, or matches a deactivated pass.
        public let passEntriesAvailable: Bool

        /// `true` if at least one of the requested last digits matches a pass on
        /// this device that isn't deactivated and can be added to a paired Apple Watch.
        public let remotePassEntriesAvailable: Bool

        public init(passEntriesAvailable: Bool, remotePassEntriesAvailable: Bool) {
            self.passEntriesAvailable = passEntriesAvailable
            self.remotePassEntriesAvailable = remotePassEntriesAvailable
        }
    }
}

extension StatusResolver {

    /// Errors thrown by ``StatusResolver/status(for:)``.
    public enum StatusError: Error {
        /// The pass library isn't available on this device.
        case passLibraryNotAvailable
        /// `lastDigits` contains an empty or whitespace only element.
        case lastDigitsContainsEmptyElements
    }
}
