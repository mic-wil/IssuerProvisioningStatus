//
//  PKIssuerProvisioningExtensionStatus+ExtensionTests.swift
//  IssuerProvisioningStatus
//
//  Created by Michael Wilson on 10/12/2026.
//

import Testing
import PassKit

@testable import IssuerProvisioningStatus

/// Tests extension methods of ``PKIssuerProvisioningExtensionStatus``
struct PKIssuerProvisioningExtensionStatusExtensionTests {

    private struct Statuses: Sendable {
        let pass: Bool
        let remote: Bool
        let auth: Bool
    }

    /// Basic tests to ensure that there are no issues
    /// when creating an instance of
    /// ``PKIssuerProvisioningExtensionStatusExtensionTests``.
    @Test(arguments: [
        Statuses(pass: true, remote: true, auth: true),
        Statuses(pass: true, remote: false, auth: false),
        Statuses(pass: true, remote: false, auth: true),
        Statuses(pass: true, remote: true, auth: false),
        Statuses(pass: false, remote: true, auth: true),
        Statuses(pass: false, remote: true, auth: false),
        Statuses(pass: false, remote: false, auth: true),
        Statuses(pass: false, remote: false, auth: false),
    ])
    private func testIssuerProvisioningExtensionStatusHelper(_ arg: Statuses) throws {

        let status = StatusResolver.Status(
            passEntriesAvailable: arg.pass,
            remotePassEntriesAvailable: arg.remote
        )
        let pkIssuerStatus = PKIssuerProvisioningExtensionStatus(
            status: status,
            requiresAuthentication: arg.auth
        )
        #expect(pkIssuerStatus.passEntriesAvailable == arg.pass)
        #expect(pkIssuerStatus.remotePassEntriesAvailable == arg.remote)
        #expect(pkIssuerStatus.requiresAuthentication == arg.auth)
    }
}
