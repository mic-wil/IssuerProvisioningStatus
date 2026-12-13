//
//  PKIssuerProvisioningExtensionStatus+Extension.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 10/12/2026.
//
import Foundation
import PassKit

extension PKIssuerProvisioningExtensionStatus {

    /// Creates an extension status from a resolved ``StatusResolver/Status``.
    ///
    /// - Parameters:
    ///   - status: The result of ``StatusResolver/status(for:)``.
    ///   - requiresAuthentication: A Boolean value that indicates whether adding a card
    ///   requires an authorization-user-interface extension provided by your app.
    public convenience init(status: StatusResolver.Status, requiresAuthentication: Bool) {
        self.init()

        self.passEntriesAvailable = status.passEntriesAvailable
        self.remotePassEntriesAvailable = status.remotePassEntriesAvailable
        self.requiresAuthentication = requiresAuthentication
    }
}
